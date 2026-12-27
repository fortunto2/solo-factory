#!/usr/bin/env python3
"""irreversible_guard.py — PreToolUse(Bash): an irreversible or outward command needs a human.

A rule in CLAUDE.md ("confirm before force-pushing") is a sentence the agent can
misread; a guard that checks state the agent can change is a door with the key in it.
Measured: a delete command that refused anything but private videos was passed in two
calls, flip the video to private, then delete. So this guard looks at the *command*,
never at state the agent controls, and the only way past it belongs to the human.

Matched (per shell segment, after `;` `&&` `||` `|` and newlines):
  force-push       git push -f / --force / --force-with-lease / --force-if-includes / +refspec
  remote-delete    git push --delete / -d / :branch
  rm-recursive     rm -r/-R/--recursive on a path outside tmp, the scratchpad, a
                   regenerable build dir (node_modules, target, dist, ...), or a work
                   dir (`_work/` and anything under it, the convention for a project's
                   intermediate files). Symlinks are resolved, relative paths are read
                   against the session's cwd, `..` cannot climb out of a work dir. A
                   session whose cwd is inside _work/<name> (a worktree) is guarded there.
  gh-delete        gh repo delete, gh release delete
  project-pattern  any regex line in .claude/irreversible-commands.txt (project) or
                   ~/.claude/irreversible-commands.txt (user), e.g. `yt_upload\\.py\\s+delete`

A variable the same command sets to a plain path (`S=/tmp/x; rm -rf $S/out`) is read as that
path, but only when it is set once, first, unconditionally; any other variable stays unknown.

Decision: "ask" where Claude Code guarantees a prompt and a person is there to answer it
(default, acceptEdits, plan). In auto nobody may be at the keyboard, and an unanswered prompt
stops the whole run, so every rule gets a "deny" that names a move that needs no human.
In bypassPermissions and dontAsk a hook's "ask" is not documented to prompt, so the
answer there is "deny" with a reason: the human runs it with `! <command>`, or starts
the session with SOLO_ALLOW_DESTRUCTIVE=1. That variable is read from the hook's own
environment, which the agent cannot set from a tool call (`VAR=1 cmd` does not reach it).

Every match is appended to one log: $SOLO_GUARD_LOG, default
${CLAUDE_CONFIG_DIR:-~/.claude}/solo/irreversible-guard.log (JSON lines).
"""

from __future__ import annotations

import datetime
import json
import os
import re
import shlex
import sys
from pathlib import Path

PROMPTING_MODES = {"default", "acceptEdits", "plan", "manual", ""}
# What the agent does instead, per rule, when nobody may be there to answer.
AUTO_WAY_OUT = {
    "rm-recursive": "if you created the files, move them to the Trash (`trash <path>`, macOS) or a trash "
    "directory; otherwise leave them.",
    "force-push": "push to a new branch, or leave the remote as it is.",
    "remote-delete": "leave the remote branch or tag.",
    "gh-delete": "leave the repository or release.",
    "project-pattern": "leave the target; to stop a process you started, use `kill <pid>`, never a name or a pattern.",
}
REGENERABLE = {
    "node_modules",
    "target",
    "dist",
    "build",
    ".build",
    ".venv",
    "venv",
    "__pycache__",
    ".pytest_cache",
    ".ruff_cache",
    ".mypy_cache",
    ".next",
    ".turbo",
    "DerivedData",
    "coverage",
    ".cache",
}
# A directory a project keeps its throwaway intermediates in (gitignored by convention).
WORK_DIRS = {"_work"}
TMP_PREFIXES = ("/tmp/", "/private/tmp/", "/var/folders/", "/private/var/folders/")
SEPARATORS = re.compile(r"\|\||&&|[;|\n]")
PREFIX_WORDS = ("sudo", "command", "exec", "time", "nohup")


def segments(command: str) -> list[list[str]]:
    out = []
    for part in SEPARATORS.split(command):
        try:
            words = shlex.split(part, comments=True)
        except ValueError:
            words = part.split()
        # Prefixes and wrappers in any order: `sudo rtk ...`, `rtk sudo ...`, `X=1 rtk bypass ...`.
        # A token-filter wrapper (rtk) runs the real command as its arguments: judge that command.
        while words:
            if (
                re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", words[0])
                or words[0] in PREFIX_WORDS
            ):
                words = words[1:]
            elif os.path.basename(words[0]) == "rtk":
                words = words[1:]
                if words and words[0] in ("bypass", "proxy"):
                    words = words[1:]
            else:
                break
        if words:
            out.append(words)
    return out


def tmp_like(path: str, cwd: str = "") -> bool:
    p = os.path.expanduser(os.path.expandvars(path))
    if cwd and not os.path.isabs(p):
        p = os.path.join(cwd, p)
    tmpdir = os.environ.get("TMPDIR", "")
    if tmpdir and os.path.abspath(p).startswith(os.path.abspath(tmpdir)):
        return True
    absolute = os.path.abspath(p) + "/"
    if absolute.startswith(TMP_PREFIXES) or "/scratchpad/" in absolute:
        return True
    if os.path.basename(os.path.normpath(p)) in REGENERABLE:
        return True
    # realpath: a symlink inside _work that points elsewhere is judged by its target.
    parts = Path(os.path.realpath(p)).parts
    here = Path(os.path.realpath(cwd)).parts if cwd else ()
    for i, part in enumerate(parts):
        if part not in WORK_DIRS:
            continue
        # A session working inside _work/<name> (a worktree, a clone) is in a checkout,
        # not in throwaway: its own files under that same _work/<name> stay guarded.
        child = parts[: i + 2]
        if len(parts) > i + 1 and here[: len(child)] == child:
            continue
        return True
    return False


def leading_vars(command: str) -> dict[str, str]:
    """Variables the command sets to a literal value before anything else runs. One that is
    named anywhere else without a `$` (a loop, read, unset, a second value) is left out."""
    if re.search(r"\b(eval|source)\b", command):
        return {}
    parts = re.split(f"({SEPARATORS.pattern})", command)
    out: dict[str, str] = {}
    for i in range(0, len(parts), 2):
        before = parts[i - 1] if i else "\n"
        after = parts[i + 1] if i + 1 < len(parts) else "\n"
        try:
            words = shlex.split(parts[i], comments=True)
        except ValueError:
            break
        if words[:1] == ["cd"] or not words:
            continue
        pairs = [re.fullmatch(r"([A-Za-z_]\w*)=(.*)", w) for w in words]
        if not all(pairs) or before not in (";", "\n") or after == "|":
            break
        for name, value in (m.groups() for m in pairs if m):
            value = expand(value, out)
            named = re.findall(rf"(?<![\w$]){name}\b", command.replace("${", "$"))
            if len(named) == 1 and not re.search(r"[$`()*?~]", value):
                out[name] = value
    return out


def expand(word: str, known: dict[str, str]) -> str:
    return re.sub(
        r"\$(?:\{(\w+)\}|(\w+))",
        lambda m: known.get(m[1] or m[2], m[0]),
        word,
    )


def git_rule(words: list[str]) -> str | None:
    if words[0] != "git" or "push" not in words:
        return None
    args = words[words.index("push") + 1 :]
    flags = [a for a in args if a.startswith("-")]
    refs = [a for a in args if not a.startswith("-")]
    if any(
        f in ("-f", "--force", "--force-with-lease", "--force-if-includes")
        or f.startswith("--force-with-lease=")
        or (re.fullmatch(r"-[a-zA-Z]+", f) and "f" in f)
        for f in flags
    ) or any(r.startswith("+") for r in refs):
        return "force-push"
    if any(f in ("-d", "--delete") for f in flags) or any(
        r.startswith(":") and len(r) > 1 for r in refs
    ):
        return "remote-delete"
    return None


def rm_rule(words: list[str], cwd: str = "") -> str | None:
    if os.path.basename(words[0]) != "rm":
        return None
    opts, paths, ended = [], [], False
    for w in words[1:]:
        if not ended and w == "--":
            ended = True
        elif not ended and w.startswith("-"):
            opts.append(w)
        else:
            paths.append(w)
    recursive = any(
        o in ("--recursive",)
        or (re.fullmatch(r"-[a-zA-Z]+", o) and ("r" in o or "R" in o))
        for o in opts
    )
    if recursive and paths and not all(tmp_like(p, cwd) for p in paths):
        return "rm-recursive"
    return None


def gh_rule(words: list[str]) -> str | None:
    if (
        words[0] == "gh"
        and len(words) >= 3
        and words[2] == "delete"
        and words[1] in ("repo", "release")
    ):
        return "gh-delete"
    return None


def project_patterns() -> list[re.Pattern]:
    files = [Path(os.path.expanduser("~/.claude/irreversible-commands.txt"))]
    proj = os.environ.get("CLAUDE_PROJECT_DIR")
    if proj:
        files.append(Path(proj) / ".claude" / "irreversible-commands.txt")
    out = []
    for f in files:
        try:
            lines = f.read_text().splitlines()
        except OSError:
            continue
        for line in lines:
            line = line.strip()
            if line and not line.startswith("#"):
                try:
                    out.append(re.compile(line))
                except re.error:
                    pass
    return out


def cwd_steps(command: str, cwd: str) -> list[tuple[list[str], str]]:
    """Each segment with the directory it runs in. `cd DIR && ...` moves later segments to DIR
    (the && means they run only if the cd worked); any other cd makes the directory unknown,
    and an unknown directory is "/", so a relative path after it is never judged throwaway."""
    parts = re.split(f"({SEPARATORS.pattern})", command)
    out, here = [], cwd
    for i in range(0, len(parts), 2):
        for words in segments(parts[i]):
            out.append((words, here))
            if words[0] == "cd":
                nxt = parts[i + 1] if i + 1 < len(parts) else ""
                target = words[1] if len(words) == 2 else ""
                if (
                    nxt == "&&"
                    and target
                    and not re.search(r"[$`*?]", target)
                    and target != "-"
                ):
                    t = os.path.expanduser(target)
                    here = t if os.path.isabs(t) else os.path.join(here or "/", t)
                else:
                    here = "/"
    return out


def match(command: str, cwd: str = "") -> str | None:
    known = leading_vars(command)
    for words, here in cwd_steps(command, cwd):
        words = [expand(w, known) for w in words]
        hit = git_rule(words) or rm_rule(words, here) or gh_rule(words)
        if hit:
            return hit
    for pat in project_patterns():
        if pat.search(command):
            return "project-pattern"
    return None


def log(entry: dict) -> None:
    path = os.environ.get("SOLO_GUARD_LOG") or os.path.join(
        os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude"),
        "solo",
        "irreversible-guard.log",
    )
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "a") as fh:
            fh.write(json.dumps(entry, ensure_ascii=False) + "\n")
    except OSError:
        pass


def decide(inp: dict) -> dict | None:
    if inp.get("tool_name") != "Bash":
        return None
    command = (inp.get("tool_input") or {}).get("command", "")
    rule = match(command, inp.get("cwd", ""))
    if not rule:
        return None
    mode = inp.get("permission_mode", "")
    if os.environ.get("SOLO_ALLOW_DESTRUCTIVE") == "1":
        decision, out = "allow-override", None
    elif mode == "auto":
        decision = "deny"
        out = {
            "hookSpecificOutput": {
                "hookEventName": "PreToolUse",
                "permissionDecision": "deny",
                "permissionDecisionReason": (
                    f"irreversible_guard: {rule}. Do not wait for the human and do not rephrase the command: "
                    f"{AUTO_WAY_OUT[rule]} Go on with the task and name what was left in the final report; "
                    "the human can run the exact command with `! <command>`."
                ),
            }
        }
    elif mode in PROMPTING_MODES:
        decision = "ask"
        out = {
            "hookSpecificOutput": {
                "hookEventName": "PreToolUse",
                "permissionDecision": "ask",
                "permissionDecisionReason": f"irreversible_guard: {rule}. Confirm only if you asked for exactly this.",
            }
        }
    else:
        decision = "deny"
        out = {
            "hookSpecificOutput": {
                "hookEventName": "PreToolUse",
                "permissionDecision": "deny",
                "permissionDecisionReason": (
                    f"irreversible_guard: {rule} in {mode} mode, where no prompt is guaranteed. Ask the human "
                    "for this exact command and have them run it with `! <command>`, or restart the session "
                    "with SOLO_ALLOW_DESTRUCTIVE=1. Do not rephrase the command to get around this."
                ),
            }
        }
    log(
        {
            "ts": datetime.datetime.now().astimezone().isoformat(timespec="seconds"),
            "mode": mode,
            "rule": rule,
            "decision": decision,
            "cwd": inp.get("cwd", ""),
            "command": command[:500],
        }
    )
    return out


def main() -> int:
    try:
        inp = json.load(sys.stdin)
    except (json.JSONDecodeError, ValueError):
        return 0
    out = decide(inp)
    if out:
        print(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())

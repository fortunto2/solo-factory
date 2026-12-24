#!/usr/bin/env python3
"""approve_tool.py — PreToolUse: a tool call that reaches people waits for the human's yes.

An MCP server can send an email, start a broadcast, delete a contact. The agent may prepare
and request such a call; only the person at the Mac lets it go (rules/harness-sensors.md,
"Outbound to people"). Which tools count is a list the user keeps, not this file:

  ~/.claude/approve-tools.txt                 (user)
  $CLAUDE_PROJECT_DIR/.claude/approve-tools.txt (project)

one regex per line over the tool name, optionally followed by a level:

  mcp__mailroom__(send_email|send_broadcast|send_reply)   red
  mcp__mailroom__delete_.*                                red

A line starting with `bash:` is searched in a Bash command instead, so the same action
through a CLI or curl waits too:

  bash:mailroom\.mjs\s+(send|import)\b                    yellow

A call that matches opens ~/.solo/bin/approve (tools/approve: the facts, the text, Touch ID)
and is allowed only on a yes; a no, a timeout, or no window possible denies it with the
reason and his comment. Without a list, or for a tool not on it, this hook says nothing.

Standing exceptions (a scheduled job that mails the same people every week, "yes, always" for
one recipient) are policies, not a gap in the list:

  ~/.claude/approve-policies.json, $CLAUDE_PROJECT_DIR/.claude/approve-policies.json
  {"policies": [{"id": "weekly-report", "match": "bash:report\\.py\\s+send\\b",
                 "to": ["boss@example.com"], "per_day": 1, "cwd": "~/work/reports",
                 "why": "the Monday report", "granted": "2026-12-05"}]}

A call that matches a policy runs without the window when every recipient it names is in
`to` ("*" = any), it runs from under `cwd` (if set), the policy's `per_day` (default 20) is
not used up, and the call is not red (a policy covers red only with "red": true). Uses are
logged to ~/.solo/approve-policy.jsonl. "Yes, always" in the window writes such a policy for
the recipients of that call; it is offered only when the call names its recipients and is not
red. Editing the list or the policies (Edit/Write, or a shell command that writes them) opens
the window too, so a rule cannot be loosened without his finger. So does ~/.solo/approve.json,
which names the command that may answer from his phone (tools/approve/README.md, "remote").

`--wait N` (hooks.json) is how long an answer may take. It must stay under the hook's own
timeout there: a hook killed by its timeout has denied nothing. A session that loaded the old
hooks.json calls this without the flag and keeps the old, shorter wait.
"""

from __future__ import annotations

import base64
import datetime as dt
import glob
import html
import json
import os
import re
import subprocess
import sys
from email import message_from_bytes
from email import policy as email_policy
from pathlib import Path

APPROVE = Path(os.environ.get("SOLO_APPROVE_BIN") or Path.home() / ".solo/bin/approve")
LEVELS = {"green", "yellow", "red"}
# What a person reads first, in this order; everything else goes to the minor rows.
HEAD = (
    "to",
    "recipients",
    "email",
    "contact",
    "segment_id",
    "segment",
    "audience_id",
    "audience",
)
BADGE = (
    "from",
    "subject",
    "scheduled_at",
    "at",
    "send_at",
    "brand",
    "broadcast_id",
    "template",
)
BODY = ("text", "body", "markdown", "content", "html", "message")
POLICIES = Path.home() / ".claude/approve-policies.json"
USES = Path.home() / ".solo/approve-policy.jsonl"
# The files that decide what needs a finger: changing them needs one too.
RULES = (
    "approve-tools.txt",
    "approve-policies.json",
    "send-approvals.yaml",
    "approve.json",
)
RULES_RE = re.compile(
    "|".join(re.escape(n) + r"(?!l)" for n in RULES)
)  # not the .jsonl logs
WAIT = 170  # seconds; hooks.json passes --wait where the hook's own timeout is longer
WRITES = re.compile(
    r"((?<![0-9&])>>?\s*(?!/dev/null|&)|\bsed\s+-i|\btee\b|\bmv\b|\bcp\b|\brm\b|\bln\b|\bpython3?\b|\bperl\b|\btruncate\b|\bchmod\b)"
)
EDITS = ("Edit", "Write", "MultiEdit", "NotebookEdit")
EMAIL = re.compile(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+")


def patterns() -> list[tuple[re.Pattern, str | None, bool]]:
    """(regex, level, is_bash)."""
    out = []
    files = [Path.home() / ".claude/approve-tools.txt"]
    if os.environ.get("CLAUDE_PROJECT_DIR"):
        files.append(
            Path(os.environ["CLAUDE_PROJECT_DIR"]) / ".claude/approve-tools.txt"
        )
    for f in files:
        if not f.is_file():
            continue
        for line in f.read_text().splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split()
            lvl = parts[-1] if len(parts) > 1 and parts[-1] in LEVELS else None
            rx = " ".join(parts[:-1]) if lvl else line
            bash = rx.startswith("bash:")
            try:
                out.append((re.compile(rx.removeprefix("bash:")), lvl, bash))
            except re.error:
                continue
    return out


def short(v, n: int = 160) -> str:
    s = v if isinstance(v, str) else json.dumps(v, ensure_ascii=False)
    return s if len(s) <= n else s[: n - 1] + "…"


def window_args(tool: str, inp: dict, lvl: str | None) -> tuple[list[str], str]:
    server, _, name = tool.removeprefix("mcp__").partition("__")
    kind = "delete" if re.search(r"delete|remove|purge|cancel", name) else "send"
    args = ["--title", f"{server}: {name}?", "--kind", kind,
            "--hint", "Агент хочет вызвать инструмент. Приложите палец или нажмите «Да»."]  # fmt: skip
    if lvl:
        args += ["--level", lvl]
    args += ["--meta", f"!Инструмент={tool}"]
    for k in HEAD:
        if inp.get(k) not in (None, "", []):
            args += ["--meta", f"!{k}={short(inp[k])}"]
    for k in BADGE:
        if inp.get(k) not in (None, "", []):
            args += ["--meta", f"#{k}={short(inp[k], 60)}"]
    body_key = next(
        (k for k in BODY if isinstance(inp.get(k), str) and inp[k].strip()), None
    )
    for k, v in inp.items():
        if (
            k not in HEAD
            and k not in BADGE
            and k != body_key
            and v not in (None, "", [])
        ):
            args += ["--meta", f"~{k}={short(v)}"]
    if body_key:
        body = inp[body_key]
        if body_key == "html":
            body = html.unescape(re.sub(r"<[^>]+>", " ", body))
            body = re.sub(r"[ \t]+", " ", re.sub(r"\n\s*\n+", "\n\n", body)).strip()
    else:
        body = json.dumps(inp, ensure_ascii=False, indent=2)
    return args, body


TEXT_FILE = re.compile(
    r"(?:^|[\s='\"])((?:~|\.{0,2}/)?[\w./*~-]+\.(?:txt|md|eml))(?=$|[\s'\";|&)])"
)
RAW = re.compile(r"\"raw\"\s*:\s*\"([A-Za-z0-9_\-+/=]{20,})\"")
FLAG = re.compile(
    r"--(?:body|text|message)[ =](?:'([^']*)'|\"((?:[^\"\\]|\\.)*)\")", re.S
)


def outgoing(cmd: str, cwd: str) -> list[tuple[str, str]]:
    """What a shell command sends to people, as (source, text): the files it reads
    (.txt/.md/.eml, globs too), a --body/--text/--message flag, a base64 RFC 822 "raw".
    The command alone shows the script, not the words a person will read."""
    found: list[tuple[str, str]] = []
    bases = [cwd] + [
        os.path.join(cwd, os.path.expanduser(d))
        for d in re.findall(r"\bcd\s+([^\s;&|]+)", cmd)
    ]
    seen: set[str] = set()
    for tok in TEXT_FILE.findall(cmd):
        for base in bases:
            hits = [
                h
                for h in sorted(glob.glob(os.path.join(base, os.path.expanduser(tok))))
                if os.path.isfile(h)
            ]
            for h in hits[:5]:
                real = os.path.realpath(h)
                if real in seen:
                    continue
                seen.add(real)
                try:
                    found.append((h, Path(h).read_text(errors="replace")[:6000]))
                except OSError:
                    pass
            if len(hits) > 5:
                found.append(
                    (tok, f"… и ещё {len(hits) - 5} файл(ов) по этому шаблону")
                )
            if hits:
                break
    for a, b in FLAG.findall(cmd):
        found.append(("--body", a or b.replace('\\"', '"').replace("\\n", "\n")))
    for raw in RAW.findall(cmd):
        try:
            m = message_from_bytes(
                base64.urlsafe_b64decode(raw + "=" * (-len(raw) % 4)),
                policy=email_policy.default,
            )
            part = m.get_body(preferencelist=("plain", "html"))
            head = "".join(f"{k}: {m[k]}\n" for k in ("To", "Subject") if m[k])
            found.append(("raw", head + "\n" + (part.get_content() if part else "")))
        except (ValueError, TypeError, AttributeError, LookupError):
            continue
    return found


def recipients(tool: str, inp: dict) -> list[str]:
    """Who the call reaches, as far as it says: HEAD fields of an MCP call, the email
    addresses in a shell command. Empty means unknown, and unknown never matches a policy."""
    if tool == "Bash":
        found = EMAIL.findall(inp.get("command") or "")
    else:
        found = []
        for k in HEAD:
            v = inp.get(k)
            for item in v if isinstance(v, list) else [v]:
                if isinstance(item, str):
                    found += [x for x in re.split(r"[,;\s]+", item) if x]
                elif item is not None:
                    found.append(json.dumps(item))
    return sorted({x.strip("<>\"'").lower() for x in found})


def load_policies() -> list[dict]:
    files = [POLICIES]
    if os.environ.get("CLAUDE_PROJECT_DIR"):
        files.append(
            Path(os.environ["CLAUDE_PROJECT_DIR"]) / ".claude/approve-policies.json"
        )
    out = []
    for f in files:
        try:
            out += [
                p
                for p in json.loads(f.read_text()).get("policies", [])
                if isinstance(p, dict)
            ]
        except (OSError, ValueError, AttributeError):
            continue
    return out


def used_today(pid: str) -> int:
    today = dt.date.today().isoformat()
    try:
        lines = USES.read_text().splitlines()
    except OSError:
        return 0
    n = 0
    for ln in lines:
        try:
            u = json.loads(ln)
        except ValueError:
            continue
        n += u.get("policy") == pid and str(u.get("at", "")).startswith(today)
    return n


def policy_for(tool: str, inp: dict, lvl: str | None, cwd: str) -> dict | None:
    """The first policy that lets this call through without the window, or None."""
    who = recipients(tool, inp)
    target = inp.get("command") or "" if tool == "Bash" else tool
    for p in load_policies():
        rx = str(p.get("match") or "")
        bash = rx.startswith("bash:")
        if bash != (tool == "Bash"):
            continue
        try:
            r = re.compile(rx.removeprefix("bash:"))
        except re.error:
            continue
        if not (r.search(target) if bash else r.fullmatch(target)):
            continue
        if lvl == "red" and p.get("red") is not True:
            continue
        to = p.get("to")
        if to != "*" and not (
            who and isinstance(to, list) and set(who) <= {str(x).lower() for x in to}
        ):
            continue
        if p.get("cwd") and not (cwd + "/").startswith(
            os.path.expanduser(str(p["cwd"])).rstrip("/") + "/"
        ):
            continue
        if used_today(str(p.get("id"))) >= int(p.get("per_day", 20)):
            continue
        return p
    return None


def log_use(p: dict, tool: str, who: list[str]) -> None:
    USES.parent.mkdir(parents=True, exist_ok=True)
    with USES.open("a") as f:
        f.write(json.dumps({"at": dt.datetime.now().isoformat(timespec="seconds"), "policy": p.get("id"),
                            "tool": tool, "to": who}, ensure_ascii=False) + "\n")  # fmt: skip


def grant(rule: str, who: list[str], how: str, comment: str) -> str:
    """'Yes, always' from the window: a policy for this rule and these recipients."""
    target = POLICIES.resolve() if POLICIES.is_symlink() else POLICIES
    try:
        data = json.loads(target.read_text())
    except (OSError, ValueError):
        data = {}
    pols = data.setdefault("policies", [])
    pid = f"always-{dt.date.today():%Y%m%d}-{len(pols) + 1}"
    pols.append({"id": pid, "match": rule, "to": who, "per_day": 20,
                 "why": comment or "«Да, всегда» в окне", "granted": f"{dt.date.today()} {how}"})  # fmt: skip
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
    return pid


def rule_change(tool: str, inp: dict) -> str | None:
    """The text of a change to a file that decides what needs a finger, or None."""
    if tool in EDITS:
        path = str(inp.get("file_path") or inp.get("notebook_path") or "")
        if Path(path).name not in RULES:
            return None
        if "content" in inp:
            return f"{path}\n\n{inp['content']}"
        edits = inp.get("edits") or [inp]
        return path + "".join(
            f"\n\n− {e.get('old_string', '')}\n+ {e.get('new_string', '')}"
            for e in edits
        )
    if tool == "Bash":
        cmd = inp.get("command") or ""
        if RULES_RE.search(cmd) and WRITES.search(cmd):
            return cmd
    return None


def decide(word: str, reason: str) -> None:
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse",
                                             "permissionDecision": word, "permissionDecisionReason": reason}}))  # fmt: skip


def wait_s(argv: list[str]) -> int:
    """--wait N, or the short wait that fits every hooks.json."""
    try:
        return max(30, int(argv[argv.index("--wait") + 1]))
    except (ValueError, IndexError):
        return WAIT


def ask(args: list[str], body: str) -> tuple[int, dict] | str:
    """Run the window; (exit code, answer) or why there is no answer. The window closes itself
    a little before we would kill it, so its log and the phone's card end cleanly."""
    wait = wait_s(sys.argv)
    try:
        r = subprocess.run([str(APPROVE), *args, "--timeout", str(wait - 8)], input=body, capture_output=True,
                           text=True, timeout=wait, check=False)  # fmt: skip
        return r.returncode, json.loads(r.stdout.strip().splitlines()[-1])
    except (subprocess.TimeoutExpired, ValueError, IndexError, OSError) as e:
        return type(e).__name__


def find_rule(tool: str, inp: dict) -> tuple[str, str | None] | None:
    """(the list line's regex as written, level) for a listed call, else None."""
    cmd = inp.get("command") or ""
    for rx, lvl, bash in patterns():
        if bash and tool == "Bash" and rx.search(cmd):
            return "bash:" + rx.pattern, lvl
        if not bash and tool != "Bash" and rx.fullmatch(tool):
            return rx.pattern, lvl
    return None


def main() -> None:
    try:
        ev = json.load(sys.stdin)
    except ValueError:
        return
    tool = ev.get("tool_name") or ""
    inp = ev.get("tool_input") or {}
    change = rule_change(tool, inp)
    hit = None if change else find_rule(tool, inp)
    if not change and not hit:
        return
    who = recipients(tool, inp)
    lvl = "red" if change or hit is None else hit[1]
    if hit and (p := policy_for(tool, inp, lvl, ev.get("cwd") or os.getcwd())):
        log_use(p, tool, who)
        decide(
            "allow",
            f"policy {p.get('id')} covers {tool} to {', '.join(who) or 'any'} ({p.get('why', '')})",
        )
        return
    if not APPROVE.exists():
        decide("deny", f"{tool} needs his yes in the approval window, and {APPROVE} is missing "
                       "(solo-factory: make approve-install). Ask him in the chat instead.")  # fmt: skip
        return
    hint = "Агент хочет {}. Приложите палец или нажмите «Да»."
    common = [
        "--action",
        "Да, сейчас",
        "--cancel",
        "Нет",
        "--comment-hint",
        "Комментарий агенту (необязательно)",
    ]
    if change:
        args = ["--title", "Агент меняет правила отправки?", "--kind", "send", "--level", "red",
                "--hint", hint.format("изменить список или политики подтверждения"), *common]  # fmt: skip
        body = change
    elif tool == "Bash":
        args = ["--title", "Команда в терминале?", "--kind", "send",
                "--hint", hint.format("выполнить команду, которая уходит людям"), *common,
                "--meta", f"!Правило={hit[0] if hit else ''}", "--meta", f"~Описание={short(inp.get('description') or '')}"]  # fmt: skip
        args += ["--level", lvl] if lvl else []
        if who:
            args += ["--meta", "!Кому=" + short(", ".join(who), 120)]
        if m := re.search(
            r"""(?:subject|--subject)\W{1,6}([^"'\\,}]{1,120})""",
            inp.get("command") or "",
        ):
            args += ["--meta", "#Тема=" + m.group(1).strip()]
        cmd = inp.get("command") or ""
        texts = outgoing(cmd, ev.get("cwd") or os.getcwd())
        if texts and not who:
            who = sorted({x.lower() for _, t in texts for x in EMAIL.findall(t[:400])})
            if who:
                args += ["--meta", "!Кому=" + short(", ".join(who), 120)]
        if texts:
            args += [
                "--meta",
                "~Текст из=" + short(", ".join(s for s, _ in texts), 120),
            ]
            body = "\n\n".join(
                f"── {s} ──\n{t.strip()}" if len(texts) > 1 else t.strip()
                for s, t in texts
            )
        else:
            body = "(текста письма в команде не видно, ниже сама команда)"
        body += "\n\n──── команда ────\n" + cmd
    else:
        args, body = window_args(tool, inp, lvl)
        args += common
    if ev.get("session_id"):
        args += ["--meta", f"~Сессия={ev['session_id']}"]
    if hit and who and lvl != "red":
        args += ["--always", "Да, всегда для " + short(", ".join(who), 40)]
    got = ask(args, body)
    if isinstance(got, str):
        decide("deny", f"the approval window gave no answer ({got}): not called")
        return
    code, out = got
    said = f" His comment: {out['comment']}" if out.get("comment") else ""
    if code != 0 or out.get("approved") is not True:
        decide(
            "deny",
            f"he did not approve {tool} in the window ({out.get('how')}): not called.{said}",
        )
        return
    extra = ""
    if out.get("scope") == "always" and hit and who and lvl != "red":
        extra = f" Saved as policy {grant(hit[0], who, str(out.get('how')), out.get('comment') or '')}."
    decide(
        "allow", f"he approved {tool} in the window ({out.get('how')}).{extra}{said}"
    )


if __name__ == "__main__":
    main()

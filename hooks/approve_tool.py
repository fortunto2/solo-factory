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
"""

from __future__ import annotations

import html
import json
import os
import re
import subprocess
import sys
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
    args = ["--title", f"{server}: {name}?", "--action", "Да", "--cancel", "Нет",
            "--hint", "Агент хочет вызвать инструмент. После «Да» приложите палец.",
            "--comment-hint", "Комментарий агенту (необязательно)", "--kind", kind]  # fmt: skip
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


def decide(word: str, reason: str) -> None:
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse",
                                             "permissionDecision": word, "permissionDecisionReason": reason}}))  # fmt: skip


def main() -> None:
    try:
        ev = json.load(sys.stdin)
    except ValueError:
        return
    tool = ev.get("tool_name") or ""
    inp = ev.get("tool_input") or {}
    if tool == "Bash":
        cmd = inp.get("command") or ""
        hit = next(
            ((rx, lvl) for rx, lvl, bash in patterns() if bash and rx.search(cmd)), None
        )
    else:
        hit = next(
            (
                (rx, lvl)
                for rx, lvl, bash in patterns()
                if not bash and rx.fullmatch(tool)
            ),
            None,
        )
    if not hit:
        return
    if not APPROVE.exists():
        decide("deny", f"{tool} needs his yes in the approval window, and {APPROVE} is missing "
                       "(solo-factory: make approve-install). Ask him in the chat instead.")  # fmt: skip
        return
    if tool == "Bash":
        args = ["--title", "Команда в терминале?", "--action", "Да", "--cancel", "Нет", "--kind", "send",
                "--hint", "Агент хочет выполнить команду, которая уходит людям. После «Да» приложите палец.",
                "--comment-hint", "Комментарий агенту (необязательно)", "--meta", f"!Правило={hit[0].pattern}",
                "--meta", f"~Описание={short(inp.get('description') or '')}"] + (["--level", hit[1]] if hit[1] else [])  # fmt: skip
        body = inp.get("command") or ""
    else:
        args, body = window_args(tool, inp, hit[1])
    try:
        r = subprocess.run(
            [str(APPROVE), *args],
            input=body,
            capture_output=True,
            text=True,
            timeout=170,
            check=False,
        )
        out = json.loads(r.stdout.strip().splitlines()[-1])
    except (subprocess.TimeoutExpired, ValueError, IndexError, OSError) as e:
        decide(
            "deny",
            f"the approval window gave no answer ({type(e).__name__}): not called",
        )
        return
    said = f" His comment: {out['comment']}" if out.get("comment") else ""
    if r.returncode == 0 and out.get("approved") is True:
        decide("allow", f"he approved {tool} in the window ({out.get('how')}).{said}")
    else:
        decide(
            "deny",
            f"he did not approve {tool} in the window ({out.get('how')}): not called.{said}",
        )


if __name__ == "__main__":
    main()

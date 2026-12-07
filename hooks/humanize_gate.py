#!/usr/bin/env python3
"""humanize_gate.py: PreToolUse. Mail to a person does not leave with AI tells in it.

/solo:humanize is a skill, and a skill runs only when the agent remembers it. This hook is the
part that cannot be forgotten: before a message is sent or drafted it reads the text and
denies the call when it finds the patterns the skill removes (em dashes, stock phrases,
sycophantic openers), with the lines to fix. The agent rewrites and calls again.

What it reads:
  Bash   `gws* gmail users messages send|drafts create|drafts update`: the base64url `raw`
         in the --json body. `gws* gmail users drafts send` with an id: it fetches that draft
         with the same binary and reads it (the send is the gate that cannot be skipped).
  MCP    a tool whose name says send/reply/draft/broadcast: the string fields body, text,
         content, message, html (tags stripped).
Quoted lines ("> ...") and everything after a "-- " signature line are not the author's text
and are skipped. A draft it cannot fetch is reported as unchecked, never passed silently.
Bypass, a decision and not a habit: SOLO_HUMANIZE=off in the session environment.
"""

from __future__ import annotations

import base64
import email
import json
import os
import re
import subprocess
import sys
from email import policy

MAIL_CMD = re.compile(
    r"\b(gws[\w-]*)\b.*\bgmail\b.*\busers\b.*\b(messages\s+send|drafts\s+(create|update|send))\b",
    re.S,
)
MCP_SEND = re.compile(r"^mcp__.*(send|reply|draft|broadcast)", re.I)
FIELDS = ("body", "text", "content", "message", "html", "plain", "markdown")

# Each entry: (label, regex). Kept to phrases that are filler in any email; see the skill's catalog.
STOCK = [
    (
        "stock phrase",
        r"\bit'?s worth noting\b|\bworth mentioning\b|\bat the end of the day\b|\bin today'?s (world|landscape)\b",
    ),
    (
        "stock phrase",
        r"\blet'?s dive in\b|\bwithout further ado\b|\bI hope this (email|message) finds you well\b",
    ),
    (
        "inflation",
        r"\b(game[- ]changer|revolutionary|cutting[- ]edge|seamless(ly)?|leverag(e|ing)|robust|empower(s|ing)?|unlock(s|ing)?)\b",
    ),
    (
        "performed authenticity",
        r"\b(to be honest|let me be frank|honestly|the truth is)\b",
    ),
    (
        "sycophancy",
        r"\b(great question|fantastic idea|I'?d be happy to help|absolutely!)",
    ),
    ("throat-clearing", r"\b(here'?s the thing|let me be clear)\b"),
    (
        "filler (ru)",
        r"(стоит отметить|важно отметить|в целом,|давайте разберёмся|не секрет, что)",
    ),
]


def author_text(text: str) -> str:
    out = []
    for line in text.splitlines():
        if line.rstrip() == "--":
            break
        if line.lstrip().startswith(">") or re.match(r"^On .+ wrote:$", line.strip()):
            continue
        out.append(line)
    return "\n".join(out)


def lint(text: str) -> list[str]:
    text = author_text(re.sub(r"<[^>]+>", " ", text))
    hits = []
    words = max(1, len(text.split()))
    dashes = text.count("—")
    if dashes > words // 500:
        hits.append(
            f"em dash x{dashes} in {words} words (max {words // 500}): use a comma, colon or period"
        )
    for label, rx in STOCK:
        for m in re.finditer(rx, text, re.I):
            line = next(ln for ln in text.splitlines() if m.group(0) in ln)
            hits.append(f'{label}: "{m.group(0)}" in: {line.strip()[:120]}')
    return hits


def body_of_raw(raw: str) -> str:
    msg = email.message_from_bytes(
        base64.urlsafe_b64decode(raw + "=" * (-len(raw) % 4)), policy=policy.default
    )
    part = msg.get_body(preferencelist=("plain", "html"))
    return part.get_content() if part else ""


def raws_in(cmd: str) -> list[str]:
    return re.findall(r'"raw"\s*:\s*"([A-Za-z0-9_\-=]+)"', cmd)


def fetch_draft(binary: str, cmd: str) -> str | None:
    m = re.search(r'"id"\s*:\s*"([\w-]+)"', cmd)
    if not m:
        return None
    try:
        r = subprocess.run(
            [
                binary,
                "gmail",
                "users",
                "drafts",
                "get",
                "--params",
                json.dumps({"userId": "me", "id": m.group(1), "format": "raw"}),
            ],
            capture_output=True,
            text=True,
            timeout=20,
            check=False,
        )
        d = json.loads(r.stdout[r.stdout.index("{") :])
        return body_of_raw(d["message"]["raw"])
    except (OSError, ValueError, KeyError, subprocess.TimeoutExpired):
        return None


def texts(event: dict) -> tuple[list[str], str | None]:
    """The texts to lint, and a note when a message could not be read."""
    tool, inp = event.get("tool_name", ""), event.get("tool_input") or {}
    if tool == "Bash":
        cmd = inp.get("command", "")
        m = MAIL_CMD.search(cmd)
        if not m:
            return [], None
        found = [body_of_raw(r) for r in raws_in(cmd)]
        if m.group(2).startswith("drafts") and "send" in m.group(2):
            body = fetch_draft(m.group(1), cmd)
            if body is None:
                return (
                    found,
                    "humanize_gate: could not read the draft before sending, so its text is UNCHECKED",
                )
            found.append(body)
        return found, None
    if MCP_SEND.search(tool):
        return [
            v for k, v in inp.items() if k.lower() in FIELDS and isinstance(v, str)
        ], None
    return [], None


def main() -> None:
    if os.environ.get("SOLO_HUMANIZE", "").lower() == "off":
        return
    try:
        event = json.load(sys.stdin)
    except ValueError:
        return
    found, note = texts(event)
    hits = [h for t in found for h in lint(t)]
    if hits:
        reason = (
            "humanize_gate: this message has AI writing tells. Fix them (/solo:humanize), then call again.\n- "
            + "\n- ".join(hits)
        )
        print(
            json.dumps(
                {
                    "hookSpecificOutput": {
                        "hookEventName": "PreToolUse",
                        "permissionDecision": "deny",
                        "permissionDecisionReason": reason,
                    }
                }
            )
        )
    elif note:
        print(
            json.dumps(
                {
                    "hookSpecificOutput": {
                        "hookEventName": "PreToolUse",
                        "additionalContext": note,
                    }
                }
            )
        )


if __name__ == "__main__":
    main()

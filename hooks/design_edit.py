#!/usr/bin/env python3
"""design_edit.py: PostToolUse(Edit|Write|MultiEdit). The design harness, paid only when UI is touched.

On an edit of a UI file (.astro .tsx .jsx .vue .svelte .css .swift .kt) it says at most one short line,
at most once per session per repository and kind:
- the repository has a UI and no design system, or no gate: design-check.sh's warning;
- a NEW page file (untracked) in a project with DESIGN.md: draw it on the project's canvas first,
  with the canvas link from `design-canvas: <url>` in CLAUDE.md or DESIGN.md.
A session that never touches UI pays nothing; a session that edits forty components pays one line.
Advises, never blocks; silent on any error, since a hook must not break the write it follows.
"""

import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

UI = re.compile(r"\.(astro|tsx|jsx|vue|svelte|css|swift|kt)$")
PAGE = re.compile(
    r"(/src/pages/.+\.(astro|mdx?|tsx|jsx|vue|svelte)$)"
    r"|(/app/(.+/)?page\.(tsx|jsx)$)"
    r"|(/pages/.+\.(tsx|jsx)$)"
    r"|(/routes/.+\.(tsx|svelte)$)"
    r"|(Screen\.swift$)"
)
CANVAS = re.compile(r"design-canvas:\s*(\S+)")
CHECK = Path(__file__).with_name("design-check.sh")


def clean_env() -> dict:
    """The environment without the variables that point git at another repository."""
    return {
        k: v
        for k, v in os.environ.items()
        if k not in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE")
    }


def git(cwd: Path, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["git", "-C", str(cwd), *args],
        capture_output=True,
        text=True,
        timeout=3,
        env=clean_env(),
    )


def once(sid: str, key: str) -> bool:
    """True the first time this session meets `key`, False after."""
    seen = Path(tempfile.gettempdir()) / f"solo-design-edit-{sid}"
    said = seen.read_text().splitlines() if seen.exists() else []
    if key in said:
        return False
    with seen.open("a") as fh:
        fh.write(key + "\n")
    return True


def system_warning(root: Path) -> str:
    r = subprocess.run(
        ["bash", str(CHECK)],
        cwd=root,
        capture_output=True,
        text=True,
        timeout=4,
        env=clean_env(),
    )
    out = r.stdout.strip()
    return " ".join(json.loads(out)["design_system"]["warnings"]) if out else ""


def canvas_line(root: Path, name: str) -> str:
    canvas = ""
    for doc in ("CLAUDE.md", "DESIGN.md"):
        p = root / doc
        if p.is_file() and (m := CANVAS.search(p.read_text(errors="ignore"))):
            canvas = m.group(1)
            break
    where = (
        canvas
        or "the project's canvas (none yet: make one, put design-canvas: <url> in CLAUDE.md)"
    )
    return f"NEW PAGE {name}: draw it on {where} first, an artboard titled with its route, approved, then code. rules/design.md"


def main() -> None:
    data = json.load(sys.stdin)
    path = (data.get("tool_input") or {}).get("file_path") or ""
    if not path or not UI.search(path) or "/node_modules/" in path:
        return
    f = Path(path)
    top = git(f.parent, "rev-parse", "--show-toplevel")
    if top.returncode:
        return
    root = Path(top.stdout.strip())
    sid = re.sub(r"[^A-Za-z0-9_-]", "", data.get("session_id") or "nosession")
    msg = ""
    if once(sid, f"system {root}"):
        msg = system_warning(root)
    has_design = (root / "DESIGN.md").is_file()
    if (
        not msg
        and has_design
        and PAGE.search(path)
        and git(root, "ls-files", "--error-unmatch", str(f)).returncode
    ):
        if once(sid, f"page {root}"):
            msg = canvas_line(root, f.name)
    if msg:
        print(
            json.dumps(
                {
                    "hookSpecificOutput": {
                        "hookEventName": "PostToolUse",
                        "additionalContext": msg,
                    }
                }
            )
        )


if __name__ == "__main__":
    try:
        main()
    except Exception:  # noqa: BLE001 - a hook must never break the write it follows
        pass

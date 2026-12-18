#!/usr/bin/env python3
"""orca-peer: talk to an agent session running in another Orca instance on this machine.

Several Orca apps can run side by side, one per profile (say, a personal one and one per
client). Each keeps its own data directory under ~/Library/Application Support/orca*, and
an agent's own `orca` CLI and SendMessage only see their own instance. The CLI itself works
against any instance once ORCA_USER_DATA_PATH points at that instance's directory, so this
script is a thin wrapper over it: find the instances, list their terminals, send a message
that carries a reply address, read the answer.

Stdlib only; a glue script around one CLI, no hot loop.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

SUPPORT = Path.home() / "Library" / "Application Support"
APPS = Path("/Applications")
SELF = Path(__file__).resolve()


def instances() -> dict[str, Path]:
    """Instance name -> data dir. 'orca' is 'default'; 'orca-acme' is 'acme'."""
    out = {}
    for d in sorted(SUPPORT.glob("orca*")):
        if not (
            d / "agent-hooks"
        ).is_dir():  # every Orca data dir has one; other orca* dirs do not
            continue
        name = "default" if d.name == "orca" else d.name.removeprefix("orca-")
        out[name] = d
    return out


def cli() -> str:
    """Any Orca app's bundled CLI works against any instance's data dir."""
    own = os.environ.get("ORCA_CLI_BIN_DIR")
    if own and (Path(own) / "orca").exists():
        return str(Path(own) / "orca")
    for app in sorted(APPS.glob("Orca*.app")):
        b = app / "Contents" / "Resources" / "bin" / "orca"
        if b.exists():
            return str(b)
    sys.exit("orca-peer: no Orca app with a bundled CLI in /Applications")


def me() -> tuple[str, str]:
    """(instance name, terminal handle) of the calling session, if it runs inside Orca."""
    data = os.environ.get("ORCA_USER_DATA_PATH", "")
    name = next((n for n, d in instances().items() if str(d) == data.rstrip("/")), "")
    handle = os.environ.get("ORCA_TERMINAL_HANDLE", "")
    if not (name and handle):
        return name, handle
    # The env handle can be stale: a session that ran `orca terminal create` may carry the
    # new tab's handle, and handles are reused once a task closes. Trust it only when that
    # terminal runs in the caller's own worktree; otherwise take the one terminal that does.
    top = (
        subprocess.run(
            ["git", "rev-parse", "--show-toplevel"],
            capture_output=True,
            text=True,
            # a hook or worktree may export these; they would answer for another repo
            env={
                k: v
                for k, v in os.environ.items()
                if k not in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE")
            },
        ).stdout.strip()
        or os.getcwd()
    )
    ts = terminals(name)
    if any(t["handle"] == handle and t.get("worktreePath") == top for t in ts):
        return name, handle
    here = [t for t in ts if t.get("connected") and t.get("worktreePath") == top]
    fixed = here[0]["handle"] if len(here) == 1 else ""
    print(
        f"orca-peer: ORCA_TERMINAL_HANDLE {handle} does not run in {top}; "
        + (
            f"replying via {fixed}"
            if fixed
            else f"{len(here)} terminals here, pass --reply-to"
        ),
        file=sys.stderr,
    )
    return name, fixed


def orca(instance: str, *args: str) -> dict:
    inst = instances()
    if instance not in inst:
        sys.exit(f"orca-peer: no instance '{instance}'; have: {', '.join(inst)}")
    # a clean env: the caller's own ORCA_* variables would point the CLI back at its own instance
    env = {
        "HOME": str(Path.home()),
        "PATH": "/usr/bin:/bin",
        "ORCA_USER_DATA_PATH": str(inst[instance]),
    }
    r = subprocess.run(
        [cli(), *args, "--json"], env=env, capture_output=True, text=True
    )
    try:
        return json.loads(r.stdout)
    except json.JSONDecodeError:
        sys.exit(f"orca-peer: {r.stderr.strip() or r.stdout.strip()}")


def terminals(instance: str) -> list[dict]:
    res = orca(instance, "terminal", "list")
    return (res.get("result") or {}).get("terminals", [])


def resolve(instance: str, who: str) -> dict:
    """A handle, or a title (exact, then unique substring, case-insensitive)."""
    ts = [t for t in terminals(instance) if t.get("connected")]
    for t in ts:
        if who in (t["handle"], t.get("title")):
            return t
    hits = [t for t in ts if who.lower() in (t.get("title") or "").lower()]
    if len(hits) == 1:
        return hits[0]
    names = ", ".join(repr(t.get("title")) for t in (hits or ts))
    sys.exit(
        f"orca-peer: '{who}' matches {len(hits)} live terminals in {instance}: {names}"
    )


def cmd_list(a):
    inst = instances()
    mine, handle = me()
    for name in inst if not a.instance else [a.instance]:
        print(f"== {name}{'  (this session)' if name == mine else ''}  {inst[name]}")
        for t in terminals(name):
            if t.get("connected") or a.all:
                star = " *" if t["handle"] == handle else ""
                print(
                    f"  {t['handle']}  {t.get('title', '')[:60]}  {t.get('worktreePath', '')}{star}"
                )


def where(instance: str, handle: str) -> str:
    """The worktree a terminal runs in: the guard that a handle still means the same session."""
    return next(
        (
            t.get("worktreePath", "")
            for t in terminals(instance)
            if t["handle"] == handle
        ),
        "",
    )


def cmd_send(a):
    t = resolve(a.instance, a.to)
    # A handle is reused once its task closes, so a reply address can outlive its session:
    # refuse when the terminal now runs somewhere else than the address said.
    if a.expect_worktree and t.get("worktreePath", "") != a.expect_worktree:
        live = "\n".join(
            f"  {x['handle']}  {x.get('title', '')[:50]}  {x.get('worktreePath', '')}"
            for x in terminals(a.instance)
            if x.get("connected")
        )
        sys.exit(
            f"orca-peer: {t['handle']} now runs in {t.get('worktreePath') or '?'}, not "
            f"{a.expect_worktree}: the session that wrote has closed. Live terminals in "
            f"{a.instance}:\n{live}"
        )
    mine, handle = me()
    reply_to = (
        a.reply_to or handle
    )  # a worker names its lead, whose terminal outlives it
    text = a.text if a.text != "-" else sys.stdin.read()
    if mine and reply_to and not a.no_reply:
        wt = where(mine, reply_to)
        guard = f" --expect-worktree '{wt}'" if wt else ""
        text = (
            f"[orca-peer from {mine}/{handle or reply_to}] {text.strip()}\n"
            f'Reply with: python3 {SELF} send {mine} {reply_to}{guard} "<answer>"'
        )
    res = orca(
        a.instance,
        "terminal",
        "send",
        "--terminal",
        t["handle"],
        "--text",
        text,
        "--enter",
        "--wait-submit",
        str(a.wait),
    )
    ok = res.get("ok")
    print(
        f"{'sent' if ok else 'FAILED'} -> {a.instance}/{t.get('title')} ({t['handle']})"
    )
    if not ok:
        print(json.dumps(res.get("error", res))[:400])
        sys.exit(1)


def cmd_read(a):
    t = resolve(a.instance, a.to)
    res = orca(
        a.instance,
        "terminal",
        "read",
        "--terminal",
        t["handle"],
        "--limit",
        str(a.lines),
    )
    tail = ((res.get("result") or {}).get("terminal") or {}).get("tail") or []
    print("\n".join(tail))


def main():
    p = argparse.ArgumentParser(prog="orca-peer", description=__doc__.splitlines()[0])
    s = p.add_subparsers(dest="cmd", required=True)
    x = s.add_parser("list", help="instances and their live terminals")
    x.add_argument("instance", nargs="?")
    x.add_argument("--all", action="store_true", help="include disconnected terminals")
    x.set_defaults(f=cmd_list)
    x = s.add_parser(
        "send", help="type a message into a peer session, with a reply address"
    )
    x.add_argument("instance")
    x.add_argument("to", help="terminal handle or title")
    x.add_argument("text", help="message, or - for stdin")
    x.add_argument(
        "--wait", type=int, default=20, help="seconds to wait for the turn to start"
    )
    x.add_argument(
        "--no-reply", action="store_true", help="do not append the reply address"
    )
    x.add_argument(
        "--reply-to",
        "--from",
        dest="reply_to",
        default="",
        help="handle replies go to (a worker passes its lead's); default: this terminal",
    )
    x.add_argument(
        "--expect-worktree",
        default="",
        help="refuse unless the target terminal runs in this worktree (set in reply lines)",
    )
    x.set_defaults(f=cmd_send)
    x = s.add_parser("read", help="last lines of a peer terminal")
    x.add_argument("instance")
    x.add_argument("to")
    x.add_argument("--lines", type=int, default=40)
    x.set_defaults(f=cmd_read)
    a = p.parse_args()
    a.f(a)


if __name__ == "__main__":
    main()

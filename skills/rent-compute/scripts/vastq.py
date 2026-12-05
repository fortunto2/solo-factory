#!/usr/bin/env python3
"""vastq: one job queue over all rented boxes, so many agents share a few machines without oversubscribing.

Each box runs task-spooler (`tsp`) with a slot budget; a job asks for N threads and waits for them.
`submit --box auto` puts the job on the box with the most free slots. Benchmarks ask for an exclusive
budget (`--threads` = the box's slots) so their timings are not polluted by neighbours.

  vastq.py init LABEL [--slots N]        install tsp, set the slot budget (default: box threads - 2)
  vastq.py submit [--box LABEL|auto] [--threads N] [--name NAME] -- CMD...
                                         queue CMD (runs in /root/w); prints LABEL:JOBID
  vastq.py ls                            queue of every box: running, queued, free slots
  vastq.py out LABEL JOBID [--lines 20]  tail of a job's output
  vastq.py wait LABEL JOBID              block until the job ends, print its exit code

Jobs started outside the queue are invisible to it: lower --slots to leave room for them.
"""

import argparse
import shlex
import subprocess
import sys

from vastbox import (  # ty: ignore[import-not-found]  # sibling script, run from this dir
    STATE,
    load,
    ssh_base,
)


def sh(label: str, cmd: str, check: bool = True) -> str:
    r = subprocess.run(
        [*ssh_base(load(label)), cmd], capture_output=True, text=True, check=False
    )
    if check and r.returncode != 0:
        sys.exit(f"{label}: {cmd!r} failed: {r.stderr.strip()}")
    return r.stdout


def boxes() -> list[str]:
    return sorted(p.stem for p in STATE.glob("*.json"))


def state(label: str) -> dict:
    """Slots, threads in use and queued, from `tsp -l` (one ssh call)."""
    # tsp -l does not show the slots a job holds; `tsp -i` does ("Slots required: N"), one ssh call for all
    probe = (
        "echo S=$(tsp -S); tsp -l | while read -r id st rest; do case $id in *[!0-9]*|'') continue;; esac; "
        "n=$(tsp -i $id 2>/dev/null | sed -n 's/^Slots required: *//p'); echo \"$id $st ${n:-1} $rest\"; done"
    )
    out = sh(label, probe, check=False)
    slots, run, queued, rows = 0, 0, 0, []
    for line in out.splitlines():
        if line.startswith("S="):
            slots = int(line[2:] or 0)
            continue
        f = line.split()
        if len(f) < 3 or not f[0].isdigit():
            continue
        rows.append(line)
        if f[1] == "running":
            run += int(f[2])
        elif f[1] in ("queued", "allocating"):
            queued += int(f[2])
    return {
        "slots": slots,
        "run": run,
        "queued": queued,
        "free": slots - run - queued,
        "rows": rows,
    }


def cmd_init(a: argparse.Namespace) -> None:
    slots = a.slots or max(1, int(load(a.label).get("threads", 2)) - 2)
    sh(
        a.label,
        f"command -v tsp >/dev/null || (apt-get install -y -q task-spooler || (apt-get update -q && apt-get install -y -q task-spooler)) >/dev/null 2>&1; tsp -S {slots}",
    )
    print(f"{a.label}: tsp with {slots} slots")


def cmd_submit(a: argparse.Namespace) -> None:
    label = a.box
    if label == "auto":
        free = {b: state(b)["free"] for b in boxes()}
        label = max(free, key=lambda b: free[b])
    cmd = " ".join(a.command[1:] if a.command[:1] == ["--"] else a.command)
    name = f"-L {shlex.quote(a.name)} " if a.name else ""
    jid = sh(
        label,
        f"mkdir -p /root/w && cd /root/w && tsp -N {a.threads} {name}sh -c {shlex.quote(cmd)}",
    ).strip()
    print(f"{label}:{jid}")


def cmd_ls(_: argparse.Namespace) -> None:
    for b in boxes():
        s = state(b)
        print(
            f"== {b}: slots {s['slots']}, running {s['run']}, queued {s['queued']}, free {s['free']}"
        )
        for r in s["rows"]:
            print("  " + r)


def cmd_out(a: argparse.Namespace) -> None:
    print(sh(a.label, f'tail -n {a.lines} "$(tsp -o {a.jobid})"'), end="")


def cmd_wait(a: argparse.Namespace) -> None:
    print(
        sh(
            a.label,
            f"tsp -w {a.jobid} >/dev/null 2>&1; tsp -i {a.jobid} | grep -i 'exit status' || true",
        ).strip()
    )


def main() -> None:
    p = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    s = p.add_subparsers(dest="cmd", required=True)
    x = s.add_parser("init")
    x.add_argument("label")
    x.add_argument("--slots", type=int, default=0)
    x.set_defaults(f=cmd_init)
    x = s.add_parser("submit")
    x.add_argument("--box", default="auto")
    x.add_argument("--threads", type=int, default=1)
    x.add_argument("--name", default="")
    x.add_argument("command", nargs=argparse.REMAINDER)
    x.set_defaults(f=cmd_submit)
    s.add_parser("ls").set_defaults(f=cmd_ls)
    x = s.add_parser("out")
    x.add_argument("label")
    x.add_argument("jobid")
    x.add_argument("--lines", type=int, default=20)
    x.set_defaults(f=cmd_out)
    x = s.add_parser("wait")
    x.add_argument("label")
    x.add_argument("jobid")
    x.set_defaults(f=cmd_wait)
    a = p.parse_args()
    a.f(a)


if __name__ == "__main__":
    main()

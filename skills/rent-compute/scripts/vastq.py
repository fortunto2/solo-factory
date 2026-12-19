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
  vastq.py top                           per box: CPU busy % of its thread quota, memory, load, heaviest commands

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


# One ssh call per box. CPU busy is measured over 2 s from /proc/stat and scaled to the threads the box was
# rented with (a container sees the host's CPUs); memory from the cgroup limit when there is one.
TOP_PROBE = r"""
read -r _ u n s i w q sq st _ < /proc/stat; sleep 2; read -r _ u2 n2 s2 i2 w2 q2 sq2 st2 _ < /proc/stat
busy=$(( (u2+n2+s2+q2+sq2+st2) - (u+n+s+q+sq+st) )); idle=$(( (i2+w2) - (i+w) ))
echo "cpu $busy $idle $(nproc) $(cut -d' ' -f1 /proc/loadavg)"
lim=$(cat /sys/fs/cgroup/memory.max 2>/dev/null || cat /sys/fs/cgroup/memory/memory.limit_in_bytes 2>/dev/null)
cur=$(cat /sys/fs/cgroup/memory.current 2>/dev/null || cat /sys/fs/cgroup/memory/memory.usage_in_bytes 2>/dev/null)
echo "mem ${lim:-0} ${cur:-0} $(awk '/MemTotal/{t=$2}/MemAvailable/{a=$2}END{print t*1024, a*1024}' /proc/meminfo)"
ps -eo pcpu=,rss=,comm= | awk '{c[$3]+=$1; r[$3]+=$2; k[$3]++} END{for (x in c) printf "proc %s %.0f %.0f %d\n", x, c[x], r[x]*1024, k[x]}'
"""


def cmd_top(_: argparse.Namespace) -> None:
    for b in boxes():
        quota = float(load(b).get("threads", 0))
        out = sh(b, TOP_PROBE, check=False)
        procs = []
        cpu = mem = (
            "no answer"  # a box that is down or unreachable must not stop the listing
        )
        for line in out.splitlines():
            f = line.split()
            if f[:1] == ["cpu"]:
                busy, idle, ncpu, la = int(f[1]), int(f[2]), int(f[3]), f[4]
                frac = busy / max(
                    1, busy + idle
                )  # share of the host CPUs seen by /proc/stat
                used = frac * ncpu
                q = quota or ncpu
                cpu = (
                    f"CPU {used:.0f}/{q:.0f} threads ({100 * used / q:.0f}%), load {la}"
                )
            elif f[:1] == ["mem"]:
                lim, cur, tot, avail = (int(x) if x.isdigit() else 0 for x in f[1:5])
                cap = lim if 0 < lim < tot else tot
                usedm = cur if 0 < lim < tot else tot - avail
                mem = f"mem {usedm / 2**30:.0f}/{cap / 2**30:.0f} GB ({100 * usedm / max(1, cap):.0f}%)"
            elif f[:1] == ["proc"]:
                procs.append((float(f[2]), int(f[3]), f[1], int(f[4])))
        print(f"== {b}: {cpu}; {mem}")
        for pc, rss, name, k in sorted(procs, reverse=True)[:5]:
            if pc >= 50 or rss >= 2**30:
                print(
                    f"   {name:<16} x{k:<3} {pc / 100:5.1f} threads  {rss / 2**30:6.1f} GB"
                )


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
    s.add_parser("top").set_defaults(f=cmd_top)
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

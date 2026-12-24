#!/usr/bin/env python3
"""vastbox: rent, use and drop Vast.ai CPU boxes by label, on top of the `vastai` CLI.

  vastbox.py pick [--min-threads 64] [--top 8]       rank offers by threads x CPU generation / $
  vastbox.py up LABEL [--offer ID|auto] [--max-dph 1.2] [--bootstrap setup.sh]
  vastbox.py ls                                       my boxes, price, credit
  vastbox.py ssh LABEL [CMD...]                       shell or one command
  vastbox.py push LABEL LOCAL [REMOTE]                rsync up   (default /root/w/)
  vastbox.py pull LABEL REMOTE [LOCAL]                rsync down (default ./)
  vastbox.py down LABEL --yes                         destroy (irreversible: pull first)
  vastbox.py stop|start LABEL                         pause / resume (a stopped box bills disk only)
  vastbox.py run LABEL CMD                            run CMD in tmux; writes /root/w/.done when it ends
  vastbox.py watch LABEL --pull REMOTE [--local DIR] --then stop|down [--every 600]
                                                      poll; when .done appears, pull, then stop or destroy
  vastbox.py deadman LABEL HOURS                      (re)arm the dead-man timer on a running box
  vastbox.py log                                      the ledger: every rental with its running hours and cost;
                                                      a run still open in the ledger ends at its dead-man timer,
                                                      and when a box is gone with no timer to end it, the hours
                                                      are a floor (">=") and the row says "end unknown"
  vastbox.py deals [--min-threads 128] [--max 1.0] [--bid]
                                                      offers under $MAX per 1000 Gold-6138-equivalent thread-hours (on-demand,
                                                      or the minimum bid of interruptible ones); silent when
                                                      none, so a scheduler can alert on any output; each
                                                      run appends the cheapest to prices.jsonl

`up --max-hours H` arms a dead-man timer on the box: it stops itself after H hours through the
instance's own API key, so a forgotten box cannot burn the credit.
State: ~/.cache/vastbox/<label>.json. Ledger: VASTBOX_LEDGER or ~/.cache/vastbox/ledger.jsonl. SSH key: ~/.ssh/vast_ed25519 (VASTBOX_KEY overrides).
Connects with -F /dev/null -o IdentitiesOnly=yes, so a full ssh-agent cannot trip
"Too many authentication failures". The GPU on a rental is ignored: we rent its CPU.
"""

import argparse
import json
import os
import subprocess
import sys
import time
from pathlib import Path
from typing import Any, cast

STATE = Path.home() / ".cache" / "vastbox"
LEDGER = Path(os.environ.get("VASTBOX_LEDGER", str(STATE / "ledger.jsonl")))
API = "https://console.vast.ai/api/v0/instances"
KEY = os.environ.get("VASTBOX_KEY", str(Path.home() / ".ssh" / "vast_ed25519"))
# Rough per-thread speed relative to a 2017 Xeon Gold; good enough to rank offers.
GEN = [
    ("Xeon Phi", 0.25),
    ("EPYC 9", 2.0),
    ("Ryzen 9 7", 2.0),
    ("EPYC 7", 1.4),
    ("Threadripper", 1.7),
    ("Ryzen", 1.6),
    ("Platinum 8", 1.0),
    ("Gold 6", 1.0),
    ("E5-", 0.75),
    ("E7-", 0.7),
]


# A JSON record from the vastai CLI: its fields vary by command, so values stay Any.
Record = dict[str, Any]


def _vast_json(*args: str) -> object:
    out = subprocess.run(
        ["vastai", *args, "--raw"], capture_output=True, text=True, check=True
    ).stdout
    return json.loads(out)


def vast_one(*args: str) -> Record:
    """A command that answers with one object (show instance, show user, create)."""
    d = _vast_json(*args)
    if not isinstance(d, dict):
        raise SystemExit(
            f"vastai {' '.join(args)}: expected an object, got {type(d).__name__}"
        )
    return cast(Record, d)  # shape checked above; JSON keys are str


def vast_list(*args: str) -> list[Record]:
    """A command that answers with a list of objects (search offers, show instances)."""
    d = _vast_json(*args)
    if not isinstance(d, list) or not all(isinstance(x, dict) for x in d):
        raise SystemExit(f"vastai {' '.join(args)}: expected a list of objects")
    return cast(list[Record], d)  # shape checked above


def speed(name: str | None) -> float:
    return next((f for k, f in GEN if k in (name or "")), 1.0)


def offers(min_threads: int, max_dph: float) -> list[dict]:
    q = (
        f"verified=true rentable=true cpu_cores_effective>={min_threads} cpu_ram>=32 "
        f"reliability>=0.98 disk_space>=40 dph_total<={max_dph}"
    )
    rows = vast_list("search", "offers", q, "-o", "dph_total", "--limit", "60")
    for o in rows:
        o["score"] = (
            o["cpu_cores_effective"] * speed(o.get("cpu_name")) / o["dph_total"]
        )
    return sorted(rows, key=lambda o: -o["score"])


def show(rows: list[dict], top: int) -> None:
    for o in rows[:top]:
        ram = o["cpu_ram"] * o["cpu_cores_effective"] / max(o["cpu_cores"], 1) / 1000
        print(
            f"{o['id']:>10}  ${o['dph_total']:.3f}/h  {int(o['cpu_cores_effective']):>4} thr  "
            f"{ram:5.0f} GB  score {o['score']:5.0f}  {(o.get('cpu_name') or '')[:26]:26}  {o.get('geolocation')}"
        )


def ledger(event: str, b: dict, **extra: object) -> None:
    LEDGER.parent.mkdir(parents=True, exist_ok=True)
    row = {
        "t": time.strftime("%Y-%m-%dT%H:%M:%S"),
        "event": event,
        "label": b.get("label"),
        "id": b.get("id"),
        "dph": b.get("dph"),
        "threads": b.get("threads"),
        "cpu": b.get("cpu"),
        **extra,
    }
    with LEDGER.open("a") as f:
        f.write(json.dumps(row) + "\n")


DEADMAN = """#!/bin/sh
# Stops this instance through its own API key after the given seconds (vastbox dead-man).
eval "$(tr '\\0' '\\n' < /proc/1/environ | grep -E '^CONTAINER_(ID|API_KEY)=' | sed 's/^/export /')"
sleep "$1"
curl -s -X PUT "%s/$CONTAINER_ID/" -H "Authorization: Bearer $CONTAINER_API_KEY" \\
  -H "Content-Type: application/json" -d '{"state":"stopped"}'
"""


def arm_deadman(b: dict, hours: float) -> None:
    script = DEADMAN % API
    subprocess.run(
        [
            *ssh_base(b),
            "cat > /root/deadman.sh && chmod +x /root/deadman.sh && pkill -x deadman.sh; "
            f"nohup /root/deadman.sh {int(hours * 3600)} > /root/deadman.log 2>&1 &",
        ],
        input=script,
        text=True,
        check=True,
    )
    print(f"dead-man timer: the box stops itself in {hours} h")


def save(label: str, d: dict) -> None:
    STATE.mkdir(parents=True, exist_ok=True)
    (STATE / f"{label}.json").write_text(json.dumps(d, indent=1))


def load(label: str) -> dict:
    p = STATE / f"{label}.json"
    if not p.exists():
        sys.exit(f"no box '{label}' (see: vastbox.py ls)")
    return json.loads(p.read_text())


def ssh_base(b: dict) -> list[str]:
    return [
        "ssh",
        "-F",
        "/dev/null",
        "-o",
        "IdentitiesOnly=yes",
        "-i",
        KEY,
        "-o",
        "StrictHostKeyChecking=accept-new",
        "-o",
        "ServerAliveInterval=30",
        "-o",
        "LogLevel=ERROR",
        "-p",
        str(b["port"]),
        f"root@{b['ip']}",
    ]


def wait_running(iid: int, timeout: int = 600) -> dict:
    t0 = time.time()
    while time.time() - t0 < timeout:
        d = vast_one("show", "instance", str(iid))
        p = (d.get("ports") or {}).get("22/tcp")
        if d.get("actual_status") == "running" and p:
            return {
                "id": iid,
                "ip": d["public_ipaddr"],
                "port": int(p[0]["HostPort"]),
                "dph": d["dph_total"],
                "threads": d["cpu_cores_effective"],
                "cpu": d.get("cpu_name"),
            }
        time.sleep(10)
    sys.exit(
        f"instance {iid} not running after {timeout}s: destroy it with `vastai destroy instance {iid}`"
    )


def cmd_up(a: argparse.Namespace) -> None:
    if (STATE / f"{a.label}.json").exists():
        sys.exit(f"box '{a.label}' exists; `down` it or pick another label")
    oid = a.offer
    if oid == "auto":
        rows = offers(a.min_threads, a.max_dph)
        if not rows:
            sys.exit("no offer matches")
        show(rows, 3)
        oid = str(rows[0]["id"])
    r = vast_one(
        "create",
        "instance",
        oid,
        "--image",
        a.image,
        "--disk",
        str(a.disk),
        "--ssh",
        "--direct",
        "--label",
        a.label,
    )
    iid = r["new_contract"]
    print(f"rented offer {oid} as instance {iid}, waiting for ssh...")
    b = wait_running(iid)
    b["label"] = a.label
    save(a.label, b)
    for _ in range(12):  # sshd and key propagation lag a few seconds behind "running"
        if subprocess.run([*ssh_base(b), "true"], capture_output=True).returncode == 0:
            break
        time.sleep(5)
    ledger("up", b, offer=oid, max_hours=a.max_hours)
    if a.max_hours:
        arm_deadman(b, a.max_hours)
    print(
        f"up: {b['threads']:.0f} threads {b['cpu']} ${b['dph']:.3f}/h  ssh -p {b['port']} root@{b['ip']}"
    )
    if a.bootstrap:
        with open(a.bootstrap) as f:
            subprocess.run([*ssh_base(b), "bash -s"], stdin=f, check=True)


def cmd_ls(_: argparse.Namespace) -> None:
    u = vast_one("show", "user")
    print(f"credit ${u.get('credit', 0):.2f}")
    for d in vast_list("show", "instances"):
        print(
            f"{d['id']:>10}  {d.get('label') or '-':16} {d.get('actual_status'):9} ${d['dph_total']:.3f}/h  "
            f"{d.get('cpu_cores_effective', 0):.0f} thr  {(d.get('cpu_name') or '')[:24]}"
        )


def cmd_ssh(a: argparse.Namespace) -> None:
    b = load(a.label)
    os.execvp("ssh", [*ssh_base(b), *a.cmd])


def rsync(b: dict, src: str, dst: str) -> None:
    e = " ".join(ssh_base(b)[:-1])
    subprocess.run(["rsync", "-az", "--info=progress2", "-e", e, src, dst], check=True)


def cmd_push(a: argparse.Namespace) -> None:
    b = load(a.label)
    rsync(b, a.local, f"root@{b['ip']}:{a.remote}")


def cmd_pull(a: argparse.Namespace) -> None:
    b = load(a.label)
    rsync(b, f"root@{b['ip']}:{a.remote}", a.local)


def cmd_down(a: argparse.Namespace) -> None:
    b = load(a.label)
    if not a.yes:
        sys.exit(
            f"destroying {b['id']} deletes its disk. Pull results first, then add --yes"
        )
    # -y: newer vastai CLIs prompt, and a prompt on a non-tty stdin aborts yet exits 0
    subprocess.run(["vastai", "destroy", "instance", str(b["id"]), "-y"], check=True)
    if any(i.get("id") == b["id"] for i in vast_list("show", "instances")):
        sys.exit(
            f"destroy of {b['id']} did not take: the instance is still listed and billing"
        )
    ledger("down", b)
    (STATE / f"{a.label}.json").unlink()
    print(f"destroyed {b['id']} ({a.label})")


def cmd_stop(a: argparse.Namespace) -> None:
    b = load(a.label)
    subprocess.run(
        ["vastai", "stop" if a.cmd == "stop" else "start", "instance", str(b["id"])],
        check=True,
    )
    if a.cmd == "start":
        b.update(
            {k: v for k, v in wait_running(b["id"]).items() if k in ("ip", "port")}
        )
        save(a.label, b)
    ledger(a.cmd, b)


def cmd_run(a: argparse.Namespace) -> None:
    b = load(a.label)
    job = " ".join(a.command).replace("'", "'\\''")
    inner = f"cd /root/w && ( {job} ); echo $? > /root/w/.done"
    subprocess.run(
        [*ssh_base(b), f"rm -f /root/w/.done; tmux new -d -s {a.label} '{inner}'"],
        check=True,
    )
    ledger("run", b, cmd=" ".join(a.command))
    print(f"running in tmux session {a.label}; marker /root/w/.done")


def cmd_watch(a: argparse.Namespace) -> None:
    b = load(a.label)
    while True:
        r = subprocess.run(
            [*ssh_base(b), "cat /root/w/.done 2>/dev/null"],
            capture_output=True,
            text=True,
        )
        if r.returncode == 0 and r.stdout.strip():
            break
        time.sleep(a.every)
    print(f"job ended with exit {r.stdout.strip()}; pulling {a.pull}")
    rsync(b, f"root@{b['ip']}:{a.pull}", a.local)
    if not any(Path(a.local).iterdir()):
        sys.exit("pull produced nothing; box left running")
    ledger("pulled", b, src=a.pull, dst=a.local)
    if a.then == "down":
        a.yes = True
        cmd_down(a)
    else:
        a.cmd = "stop"
        cmd_stop(a)


def cmd_deals(a: argparse.Namespace) -> None:
    # cpu_ram>=32 drops GPU-less placeholder listings that show 0 GB RAM at $0.01/h.
    q = (
        f"verified=true rentable=true cpu_cores_effective>={a.min_threads} cpu_ram>=32 "
        f"reliability>=0.97 disk_space>=20"
    )
    args = [
        "search",
        "offers",
        q,
        "-o",
        "min_bid" if a.bid else "dph_total",
        "--limit",
        "300",
    ]
    rows = vast_list(*args, *(["--type", "bid"] if a.bid else []))
    price = "min_bid" if a.bid else "dph_total"
    for o in rows:
        o["kthr"] = (
            1000
            * (o.get(price) or 1e9)
            / o["cpu_cores_effective"]
            / speed(o.get("cpu_name"))
        )
    rows.sort(key=lambda o: o["kthr"])
    if rows:
        best = rows[0]
        with (STATE / "prices.jsonl").open("a") as f:
            f.write(
                json.dumps(
                    {
                        "t": time.strftime("%Y-%m-%dT%H:%M:%S"),
                        "bid": a.bid,
                        "kthr": round(best["kthr"], 3),
                        "id": best["id"],
                        "cpu": best.get("cpu_name"),
                        "threads": best["cpu_cores_effective"],
                    }
                )
                + "\n"
            )
    for o in rows:
        if o["kthr"] > a.max:
            break
        ram = o["cpu_ram"] * o["cpu_cores_effective"] / max(o["cpu_cores"], 1) / 1000
        print(
            f"DEAL {o['id']}  ${o['kthr']:.2f}/1000 thr-h  ${o.get(price):.3f}/h  "
            f"{int(o['cpu_cores_effective'])} thr  {ram:.0f} GB  {(o.get('cpu_name') or '')[:24]}  "
            f"{o.get('geolocation')}{'  (interruptible)' if a.bid else ''}"
        )


def running_time(rows: list[Record], now: float, live: bool) -> tuple[float, str]:
    """Seconds one box ran, from its ledger rows in order, and how its last run ended."""
    total = 0.0
    began: float | None = None  # start of the open run
    timer: float | None = None  # when the dead-man stops the open run
    seen = 0.0  # last moment the open run is known to have been up
    state = ""
    for r in rows:
        t = time.mktime(time.strptime(r["t"], "%Y-%m-%dT%H:%M:%S"))
        over_ssh = r["event"] in ("run", "pulled", "deadman")  # proves the box is up
        if began is not None and timer is not None and timer <= t:
            if over_ssh:  # the timer did not stop it
                timer = None
            else:
                total, began, state = total + timer - began, None, "deadman"
                timer = None
        if over_ssh or r["event"] in ("up", "start"):
            began, seen = t if began is None else began, t
            hours = r.get("max_hours") or r.get("hours")
            timer = t + hours * 3600 if hours else timer
        elif r["event"] in ("stop", "down"):
            if began is not None:
                total += t - began
            began, timer, state = None, None, r["event"]
    if began is None:
        return total, state
    if live:
        return total + now - began, "LIVE"
    if timer is not None and timer <= now:
        return total + timer - began, "deadman"
    return total + seen - began, "end unknown"


def cmd_log(_: argparse.Namespace) -> None:
    if not LEDGER.exists():
        sys.exit("no rentals yet")
    rows = [json.loads(x) for x in LEDGER.read_text().splitlines() if x.strip()]
    ups = {r["id"]: r for r in rows if r["event"] == "up"}
    # A stopped box stays listed; one with no status yet is starting, so it counts as live.
    live = {
        o["id"]
        for o in vast_list("show", "instances")
        if o.get("actual_status") not in ("exited", "stopped")
    }
    for iid, u in ups.items():
        s, state = running_time(
            [r for r in rows if r["id"] == iid], time.time(), iid in live
        )
        h = s / 3600
        about = ">=" if state == "end unknown" else "~"
        print(
            f"{u['t'][:16]}  {u['label']:14} {iid:>10}  {u.get('threads') or 0:.0f} thr  ${u['dph'] or 0:.3f}/h  "
            f"{about:>2}{h:7.2f} h  {about:>2}${h * (u['dph'] or 0):6.2f}  {state}"
        )


def main() -> None:
    p = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    s = p.add_subparsers(dest="cmd", required=True)
    x = s.add_parser("pick")
    x.add_argument("--min-threads", type=int, default=64)
    x.add_argument("--max-dph", type=float, default=2.0)
    x.add_argument("--top", type=int, default=8)
    x.set_defaults(f=lambda a: show(offers(a.min_threads, a.max_dph), a.top))
    x = s.add_parser("up")
    x.add_argument("label")
    x.add_argument("--offer", default="auto")
    x.add_argument("--min-threads", type=int, default=64)
    x.add_argument("--max-dph", type=float, default=1.2)
    x.add_argument("--image", default="ubuntu:24.04")
    x.add_argument("--disk", type=int, default=40)
    x.add_argument(
        "--bootstrap", help="local shell script run on the box once it is up"
    )
    x.add_argument(
        "--max-hours",
        type=float,
        help="dead-man: the box stops itself after this many hours",
    )
    x.set_defaults(f=cmd_up)
    s.add_parser("ls").set_defaults(f=cmd_ls)
    x = s.add_parser("ssh")
    x.add_argument("label")
    x.add_argument("cmd", nargs=argparse.REMAINDER)
    x.set_defaults(f=cmd_ssh)
    x = s.add_parser("push")
    x.add_argument("label")
    x.add_argument("local")
    x.add_argument("remote", nargs="?", default="/root/w/")
    x.set_defaults(f=cmd_push)
    x = s.add_parser("pull")
    x.add_argument("label")
    x.add_argument("remote")
    x.add_argument("local", nargs="?", default="./")
    x.set_defaults(f=cmd_pull)
    x = s.add_parser("down")
    x.add_argument("label")
    x.add_argument("--yes", action="store_true")
    x.set_defaults(f=cmd_down)
    for name in ("stop", "start"):
        x = s.add_parser(name)
        x.add_argument("label")
        x.set_defaults(f=cmd_stop)
    x = s.add_parser("run")
    x.add_argument("label")
    x.add_argument("command", nargs=argparse.REMAINDER)
    x.set_defaults(f=cmd_run)
    x = s.add_parser("watch")
    x.add_argument("label")
    x.add_argument("--pull", required=True)
    x.add_argument("--local", default="./")
    x.add_argument("--then", choices=["stop", "down"], default="stop")
    x.add_argument("--every", type=int, default=600)
    x.set_defaults(f=cmd_watch)
    s.add_parser("log").set_defaults(f=cmd_log)
    x = s.add_parser("deals")
    x.add_argument("--min-threads", type=int, default=128)
    x.add_argument("--max", type=float, default=1.0, help="$ per 1000 thread-hours")
    x.add_argument(
        "--bid", action="store_true", help="interruptible: price by minimum bid"
    )
    x.set_defaults(f=cmd_deals)
    x = s.add_parser("deadman")
    x.add_argument("label")
    x.add_argument("hours", type=float)
    x.set_defaults(
        f=lambda a: (
            arm_deadman(load(a.label), a.hours),
            ledger("deadman", load(a.label), hours=a.hours),
        )
    )
    a = p.parse_args()
    a.f(a)


if __name__ == "__main__":
    main()

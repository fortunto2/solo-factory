#!/usr/bin/env python3
"""vastbox: rent, use and drop Vast.ai CPU boxes by label, on top of the `vastai` CLI.

  vastbox.py pick [--min-threads 64] [--top 8]       rank offers by threads x CPU generation / $
  vastbox.py up LABEL [--offer ID|auto] [--max-dph 1.2] [--bootstrap setup.sh]
  vastbox.py ls                                       my boxes, price, credit
  vastbox.py ssh LABEL [CMD...]                       shell or one command
  vastbox.py push LABEL LOCAL [REMOTE]                rsync up   (default /root/w/)
  vastbox.py pull LABEL REMOTE [LOCAL]                rsync down (default ./)
  vastbox.py down LABEL --yes                         destroy (irreversible: pull first)

State: ~/.cache/vastbox/<label>.json. SSH key: ~/.ssh/vast_ed25519 (VASTBOX_KEY overrides).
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

STATE = Path.home() / ".cache" / "vastbox"
KEY = os.environ.get("VASTBOX_KEY", str(Path.home() / ".ssh" / "vast_ed25519"))
# Rough per-thread speed relative to a 2017 Xeon Gold; good enough to rank offers.
GEN = [("EPYC 9", 2.0), ("Ryzen 9 7", 2.0), ("EPYC 7", 1.4), ("Threadripper", 1.7), ("Ryzen", 1.6),
       ("Platinum 8", 1.0), ("Gold 6", 1.0), ("E5-", 0.75), ("E7-", 0.7)]


def vast(*args: str) -> object:
    out = subprocess.run(["vastai", *args, "--raw"], capture_output=True, text=True, check=True).stdout
    return json.loads(out)


def speed(name: str) -> float:
    return next((f for k, f in GEN if k in (name or "")), 1.0)


def offers(min_threads: int, max_dph: float) -> list[dict]:
    q = (f"verified=true rentable=true cpu_cores_effective>={min_threads} cpu_ram>=32 "
         f"reliability>=0.98 disk_space>=40 dph_total<={max_dph}")
    rows = vast("search", "offers", q, "-o", "dph_total", "--limit", "60")
    for o in rows:
        o["score"] = o["cpu_cores_effective"] * speed(o.get("cpu_name")) / o["dph_total"]
    return sorted(rows, key=lambda o: -o["score"])


def show(rows: list[dict], top: int) -> None:
    for o in rows[:top]:
        ram = o["cpu_ram"] * o["cpu_cores_effective"] / max(o["cpu_cores"], 1) / 1000
        print(f"{o['id']:>10}  ${o['dph_total']:.3f}/h  {int(o['cpu_cores_effective']):>4} thr  "
              f"{ram:5.0f} GB  score {o['score']:5.0f}  {(o.get('cpu_name') or '')[:26]:26}  {o.get('geolocation')}")


def save(label: str, d: dict) -> None:
    STATE.mkdir(parents=True, exist_ok=True)
    (STATE / f"{label}.json").write_text(json.dumps(d, indent=1))


def load(label: str) -> dict:
    p = STATE / f"{label}.json"
    if not p.exists():
        sys.exit(f"no box '{label}' (see: vastbox.py ls)")
    return json.loads(p.read_text())


def ssh_base(b: dict) -> list[str]:
    return ["ssh", "-F", "/dev/null", "-o", "IdentitiesOnly=yes", "-i", KEY, "-o", "StrictHostKeyChecking=accept-new",
            "-o", "ServerAliveInterval=30", "-o", "LogLevel=ERROR", "-p", str(b["port"]), f"root@{b['ip']}"]


def wait_running(iid: int, timeout: int = 600) -> dict:
    t0 = time.time()
    while time.time() - t0 < timeout:
        d = vast("show", "instance", str(iid))
        p = (d.get("ports") or {}).get("22/tcp")
        if d.get("actual_status") == "running" and p:
            return {"id": iid, "ip": d["public_ipaddr"], "port": int(p[0]["HostPort"]), "dph": d["dph_total"],
                    "threads": d["cpu_cores_effective"], "cpu": d.get("cpu_name")}
        time.sleep(10)
    sys.exit(f"instance {iid} not running after {timeout}s: destroy it with `vastai destroy instance {iid}`")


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
    r = vast("create", "instance", oid, "--image", a.image, "--disk", str(a.disk), "--ssh", "--direct", "--label", a.label)
    iid = r["new_contract"]
    print(f"rented offer {oid} as instance {iid}, waiting for ssh...")
    b = wait_running(iid)
    b["label"] = a.label
    save(a.label, b)
    for _ in range(12):  # sshd and key propagation lag a few seconds behind "running"
        if subprocess.run([*ssh_base(b), "true"], capture_output=True).returncode == 0:
            break
        time.sleep(5)
    print(f"up: {b['threads']:.0f} threads {b['cpu']} ${b['dph']:.3f}/h  ssh -p {b['port']} root@{b['ip']}")
    if a.bootstrap:
        with open(a.bootstrap) as f:
            subprocess.run([*ssh_base(b), "bash -s"], stdin=f, check=True)


def cmd_ls(_: argparse.Namespace) -> None:
    u = vast("show", "user")
    print(f"credit ${u.get('credit', 0):.2f}")
    for d in vast("show", "instances"):
        print(f"{d['id']:>10}  {d.get('label') or '-':16} {d.get('actual_status'):9} ${d['dph_total']:.3f}/h  "
              f"{d.get('cpu_cores_effective', 0):.0f} thr  {(d.get('cpu_name') or '')[:24]}")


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
        sys.exit(f"destroying {b['id']} deletes its disk. Pull results first, then add --yes")
    subprocess.run(["vastai", "destroy", "instance", str(b["id"])], check=True)
    (STATE / f"{a.label}.json").unlink()
    print(f"destroyed {b['id']} ({a.label})")


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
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
    x.add_argument("--bootstrap", help="local shell script run on the box once it is up")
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
    a = p.parse_args()
    a.f(a)


if __name__ == "__main__":
    main()

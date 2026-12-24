"""`vastbox.py log` over planted ledgers, with a stand-in for the vastai CLI: no network, no account."""

import json
import os
import subprocess
import sys
import time
from pathlib import Path

VASTBOX = Path(__file__).resolve().parent.parent / "scripts" / "vastbox.py"
HOUR = 3600


def log_line(tmp_path: Path, events: list[tuple], instances: list[dict]) -> str:
    """The one row `log` prints for box 7 at $1/h. An event is (hours ago, name, extra fields)."""
    now = time.time()
    ledger = tmp_path / "ledger.jsonl"
    with ledger.open("w") as f:
        for ago, event, *extra in events:
            stamp = time.strftime("%Y-%m-%dT%H:%M:%S", time.localtime(now - ago * HOUR))
            row = {"t": stamp, "event": event, "label": "job", "id": 7, "dph": 1.0}
            f.write(json.dumps(row | (extra[0] if extra else {})) + "\n")
    cli = tmp_path / "vastai"
    cli.write_text(f"#!{sys.executable}\nprint({json.dumps(instances)!r})\n")
    cli.chmod(0o755)
    env = os.environ | {
        "PATH": f"{tmp_path}:{os.environ['PATH']}",
        "VASTBOX_LEDGER": str(ledger),
    }
    r = subprocess.run(
        [sys.executable, str(VASTBOX), "log"], env=env, capture_output=True, text=True
    )
    assert r.returncode == 0, r.stderr
    (line,) = r.stdout.splitlines()
    return line


def test_a_restarted_box_is_charged_for_every_run(tmp_path):
    line = log_line(
        tmp_path, [(20, "up"), (18, "stop"), (10, "start"), (5, "down")], []
    )
    assert "~   7.00 h" in line and "~$  7.00" in line
    assert line.endswith("down")


def test_a_gone_box_is_charged_up_to_its_timer(tmp_path):
    line = log_line(tmp_path, [(500, "up", {"max_hours": 12})], [])
    assert "~  12.00 h" in line
    assert line.endswith("deadman")


def test_a_timer_armed_later_replaces_the_first(tmp_path):
    events = [
        (500, "up", {"max_hours": 12}),
        (490, "deadman", {"hours": 20}),
        (300, "start"),
        (299, "stop"),
    ]
    assert "~  31.00 h" in log_line(tmp_path, events, [])


def test_a_gone_box_without_a_timer_is_unknown_not_charged_to_now(tmp_path):
    events = [(500, "up"), (498, "stop"), (400, "start")]
    line = log_line(tmp_path, events, [])
    assert ">=   2.00 h" in line
    assert line.endswith("end unknown")


def test_a_running_box_is_live_even_past_its_timer(tmp_path):
    line = log_line(
        tmp_path,
        [(30, "up", {"max_hours": 12})],
        [{"id": 7, "actual_status": "running"}],
    )
    assert "~  30.00 h" in line
    assert line.endswith("LIVE")


def test_work_after_the_timer_proves_the_timer_did_not_stop_the_box(tmp_path):
    events = [(15, "up", {"max_hours": 12}), (1, "run", {"cmd": "job"})]
    line = log_line(tmp_path, events, [{"id": 7, "actual_status": "running"}])
    assert "~  15.00 h" in line
    assert line.endswith("LIVE")
    line = log_line(tmp_path, events, [])
    assert ">=  14.00 h" in line
    assert line.endswith("end unknown")


def test_a_box_its_timer_stopped_is_listed_but_not_live(tmp_path):
    line = log_line(
        tmp_path,
        [(30, "up", {"max_hours": 12})],
        [{"id": 7, "actual_status": "exited"}],
    )
    assert "~  12.00 h" in line
    assert line.endswith("deadman")

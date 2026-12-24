"""The template is a script people copy and edit, so the test does the same: a copy with its paths filled in."""

import json
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

TEMPLATE = Path(__file__).resolve().parent.parent / "scripts" / "render_template.py"
BEATS = {
    "bpm": 120.0,
    "beats": [i * 0.5 for i in range(17)],
    "downbeats": [0.0, 2.0, 4.0, 6.0],
    "sections": [
        {"start": 0.0, "end": 4.0, "label": "verse", "mean_energy": 0.4},
        {"start": 4.0, "end": 8.0, "label": "chorus", "mean_energy": 0.8},
    ],
}
# Records its arguments; `-version` answers with the banner of the version under test.
FAKE_FFMPEG = """#!{python}
import sys
from pathlib import Path
if "-version" in sys.argv:
    print("ffmpeg version {version} Copyright (c) the FFmpeg developers")
else:
    Path({log!r}).write_text("\\n".join(sys.argv[1:]))
    Path(sys.argv[-1]).write_bytes(b"mp4")
"""


def copy_template(work: Path, video: Path, audio: Path) -> Path:
    text = TEMPLATE.read_text()
    for placeholder, real in (
        ("/path/to/source-video.mov", video),
        ("/path/to/audio-track.mp3", audio),
    ):
        assert placeholder in text
        text = text.replace(placeholder, str(real))
    (work / "beats.json").write_text(json.dumps(BEATS))
    script = work / "render.py"
    script.write_text(text)
    return script


def run_with_fake(work: Path, monkeypatch, version: str) -> list[str]:
    log = work / "args.txt"
    fake = work / "bin" / "ffmpeg"
    fake.parent.mkdir()
    fake.write_text(
        FAKE_FFMPEG.format(python=sys.executable, version=version, log=str(log))
    )
    fake.chmod(0o755)
    monkeypatch.setenv("PATH", str(fake.parent), prepend=":")
    script = copy_template(work, work / "v.mov", work / "a.mp3")
    r = subprocess.run([sys.executable, str(script)], capture_output=True, text=True)
    assert r.returncode == 0, r.stderr
    return log.read_text().splitlines()


def test_cuts_tile_the_whole_track(tmp_path, monkeypatch):
    args = run_with_fake(tmp_path, monkeypatch, "9.0.2")
    # Joined cuts with no gap add up to the last section's end.
    assert float(args[args.index("-t") + 1]) == pytest.approx(8.0)
    filters = (tmp_path / "filter.txt").read_text()
    n = filters.count("setpts=PTS-STARTPTS")
    assert n > 10
    assert f"concat=n={n}:v=1:a=0[vout]" in filters

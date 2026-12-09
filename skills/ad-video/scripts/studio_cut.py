#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# ///
"""Cut lists <-> Life2Film Studio films, every cut on a beat, one film per hook (an A/B arm each).

Ad masters ship silent (the footage's own sound is lifted); music is a lane added once it is cleared.

A cut list is one shot per line: `source|start s|seconds|slow-down|caption[|place]` (`#` lines are comments; place
`top` asks the vertical render to put the caption up, for a shot whose product sits low). Each shot
keeps its start and is cut to a whole number of beats, rounded DOWN so it never runs past the window it was picked
in (a window kept inside one scene must not grow into the next), and a shot the source cuts inside is refused.
Cut points are placed on the nearest frame to their
beat, counted from the film's start, so they do not drift at 25 fps. Shots in a row with the same caption share one
caption line.

  studio_cut.py film shots.cuts out.otio [--bpm 100] [--fps 25] [--hook 3] [--sources DIR]
      [--music track.wav --music-from 12.4]
  studio_cut.py arms shots.cuts out-dir --hooks 1,3,6 [--bpm 100]     # one film per opening shot
  studio_cut.py cuts film.otio > arm.cuts      # back from a film edited in the window, for a branded render

The film plays and is edited in the Studio window (reorder, trim, swap a hook); `studio-cli film <otio> --preset
vertical` writes a review copy. With `--music`, the track goes on a music lane from `--music-from` (put that on a
downbeat) and the film reports the tempo Studio hears, so the grid can be rebuilt at the track's BPM.
Needs Life2Film Studio's `studio-cli` (env STUDIO_CLI, else the app bundle, else PATH).
"""

import argparse
import json
import math
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

APP_CLI = "/Applications/Life2Film Studio.app/Contents/MacOS/studio-cli"


def cli() -> str:
    for c in (os.environ.get("STUDIO_CLI"), APP_CLI, shutil.which("studio-cli")):
        if c and Path(c).exists():
            return c
    sys.exit("studio-cli not found: set STUDIO_CLI to Life2Film Studio's studio-cli")


def run(*args: str) -> str:
    r = subprocess.run([cli(), *args], capture_output=True, text=True, check=False)
    if r.returncode != 0 or r.stdout.startswith("refused"):
        sys.exit(f"studio-cli {' '.join(args[:3])}: {(r.stdout + r.stderr).strip()}")
    return r.stdout


def revision(film: Path) -> str:
    # inspect exits 1 while any piece would not play (a silent file's sound piece does not): the revision is still there.
    out = subprocess.run(
        [cli(), "inspect", str(film)], capture_output=True, text=True, check=False
    ).stdout
    m = re.search(r"revision ([0-9a-f]+)", out)
    if not m:
        sys.exit(f"no revision in the inspect of {film}")
    return m.group(1)


def edit(film: Path, *words: str) -> None:
    run("edit", str(film), revision(film), *words)


def read_cuts(path: Path, sources: Path | None) -> list[dict]:
    shots = []
    for n, line in enumerate(path.read_text().splitlines(), 1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        parts = line.split("|")
        if len(parts) not in (5, 6):
            sys.exit(
                f"{path}:{n}: want source|start|seconds|slow-down|caption[|place], got {line!r}"
            )
        src, start, secs, slow, cap, place = (parts + [""])[:6]
        p = Path(src).expanduser()
        if not p.is_absolute():
            p = (sources or path.parent) / p
        shots.append(
            {
                "source": p.resolve(),
                "start": float(start),
                "seconds": float(secs),
                "slow": float(slow),
                "caption": cap.strip(),
                "place": place.strip(),
            }
        )
    if not shots:
        sys.exit(f"{path}: no shots")
    return shots


def cuts_inside(source: Path, start: float, length: float) -> list[float]:
    """Source times of picture cuts inside a window (ffmpeg scene score over 0.1; a fast camera move can read as one).

    The scan starts half a second early: the first frames after a seek score as a scene change on long-GOP 4K
    sources (measured 2026-11-30 on the Oslo Opera film: a "cut" 0.04-0.07 s after every start tried, none in a
    continuous scan), which refused every window of such a file."""
    pre = min(0.5, start)
    r = subprocess.run(
        [
            "ffmpeg",
            "-v",
            "info",
            "-ss",
            f"{start - pre:.3f}",
            "-t",
            f"{length + pre:.3f}",
            "-i",
            str(source),
            "-an",
            "-vf",
            "select='gt(scene,0.1)',showinfo",
            "-f",
            "null",
            "-",
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    times = (float(t) - pre for t in re.findall(r"pts_time:([\d.]+)", r.stderr))
    return [round(start + t, 3) for t in times if 0.04 < t < length - 0.04]


def on_beats(
    shots: list[dict], bpm: float, fps: float
) -> list[tuple[dict, float, float]]:
    """(shot, film start, film length) with every cut on the frame nearest its beat, lengths whole beats rounded down.

    `seconds` is footage; a shot slowed by `slow` fills seconds * slow of film."""
    beat = 60 / bpm
    out, beats_so_far = [], 0
    for s in shots:
        window = s["seconds"] * s["slow"]
        beats = max(1, math.floor(window / beat + 1e-6))
        at = round(beats_so_far * beat * fps) / fps
        end = round((beats_so_far + beats) * beat * fps) / fps
        inside = cuts_inside(s["source"], s["start"], (end - at) / s["slow"])
        if inside:
            sys.exit(
                f"{s['source'].name} @{s['start']}: the source cuts at {inside} inside this shot ({(end - at):.2f} s on "
                f"the grid, {window:.2f} s asked); a flash of the next scene would play. Move the start or pick another window"
            )
        out.append((s, at, end - at))
        beats_so_far += beats
    return out


def build(
    shots: list[dict],
    film: Path,
    bpm: float,
    fps: float,
    music: Path | None,
    music_from: float,
) -> None:
    film.unlink(missing_ok=True)
    run("new", str(film))
    laid = on_beats(shots, bpm, fps)
    for i, (s, at, length) in enumerate(laid):
        # A slowed shot plays length seconds of film from length / slow seconds of footage.
        # A caption place (`top`: the product sits low in this shot) rides in the shot's name, so it survives the window.
        name = f"shot{i + 1}" + (f" @{s['place']}" if s["place"] else "")
        edit(
            film,
            "insert",
            f"{at:.6f}",
            f"{length / s['slow']:.6f}",
            f"{s['start']:.6f}",
            str(s["source"]),
            name,
        )
        if s["slow"] != 1:
            edit(film, "speed", "0", str(i), f"{1 / s['slow']:.6f}")
    # The sources' own sound goes: a master is silent until its music is cleared (footage can carry a licensed bed).
    for i in reversed(range(len(laid))):
        edit(film, "lift", "1", str(i), "unlinked")
    edit(film, "lane", "Captions")
    lane = next(
        int(m.group(1))
        for m in re.finditer(r"^subtitle (\d+)", run("tracks", str(film)), re.MULTILINE)
    )
    i = 0
    while i < len(laid):
        j = i
        while j + 1 < len(laid) and laid[j + 1][0]["caption"] == laid[i][0]["caption"]:
            j += 1
        if laid[i][0]["caption"]:
            edit(
                film,
                "say",
                str(lane),
                f"{laid[i][1]:.6f}",
                f"{laid[j][1] + laid[j][2] - laid[i][1]:.6f}",
                laid[i][0]["caption"],
            )
        i = j + 1
    total = laid[-1][1] + laid[-1][2]
    if music:
        edit(
            film,
            "overlay",
            "music",
            "0",
            f"{total:.6f}",
            f"{music_from:.6f}",
            str(music.resolve()),
            "music",
        )
        heard = re.search(r"([\d.]+) BPM", run("sound", str(film)))
        if heard and abs(float(heard.group(1)) - bpm) > 1:
            print(
                f"  the track plays at {heard.group(1)} BPM, the grid is {bpm}: rebuild with --bpm {heard.group(1)}",
                file=sys.stderr,
            )
    print(
        f"{film}: {len(laid)} shots, {total:.2f} s, {bpm:g} BPM ({60 / bpm:.3f} s a beat), hook: {laid[0][0]['source'].name} "
        f"@{laid[0][0]['start']}"
    )


def hooked(shots: list[dict], hook: int) -> list[dict]:
    """Shot `hook` opens the film; the captions stay where they were, so every arm says the same thing in the same order."""
    if not 1 <= hook <= len(shots):
        sys.exit(f"--hook {hook}: the list has {len(shots)} shots")
    order = [shots[hook - 1]] + shots[: hook - 1] + shots[hook:]
    return [{**s, "caption": shots[i]["caption"]} for i, s in enumerate(order)]


def seconds(t: dict) -> float:
    return t["value"] / t["rate"]


def to_cuts(film: Path) -> None:
    d = json.loads(film.read_text())
    tracks = d["tracks"]["children"]
    video = next(t for t in tracks if t.get("kind") == "Video")
    subs = []  # (film start, film end, text): a track's items follow one another, so a line's place is the sum before it
    for t in (t for t in tracks if t.get("kind") == "Subtitle"):
        pos = 0.0
        for c in t["children"]:
            d = seconds(c["source_range"]["duration"])
            if c.get("OTIO_SCHEMA", "").startswith("Clip"):
                subs.append(
                    (pos, pos + d, c.get("metadata", {}).get("va", {}).get("text", ""))
                )
            pos += d
    lines, at = [], 0.0
    for c in video["children"]:
        if c.get("OTIO_SCHEMA", "").startswith("Gap"):
            at += seconds(c["source_range"]["duration"])
            print(
                f"# gap of {seconds(c['source_range']['duration']):.2f} s left out",
                file=sys.stderr,
            )
            continue
        if not c.get("OTIO_SCHEMA", "").startswith("Clip") or c.get("enabled") is False:
            continue
        ref = c["media_references"][
            c.get("active_media_reference_key", "DEFAULT_MEDIA")
        ]
        src = re.sub(r"^file://", "", ref.get("target_url", ""))
        start, dur = (
            seconds(c["source_range"]["start_time"]),
            seconds(c["source_range"]["duration"]),
        )
        scale = next(
            (
                e.get("time_scalar", 1)
                for e in c.get("effects", [])
                if "TimeWarp" in e.get("OTIO_SCHEMA", "")
            ),
            1,
        )
        length = dur / scale
        mid = at + length / 2
        cap = next((text for a, b, text in subs if a <= mid < b), "")
        place = re.search(r" @(\w+)$", c.get("name") or "")
        lines.append(
            f"{src}|{start:.3f}|{dur:.3f}|{1 / scale:g}|{cap}"
            + (f"|{place.group(1)}" if place else "")
        )
        at += length
    print("\n".join(lines))


def main() -> None:
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("film", "arms"):
        p = sub.add_parser(name)
        p.add_argument("cuts", type=Path)
        p.add_argument("out", type=Path)
        p.add_argument("--bpm", type=float, default=100)
        p.add_argument("--fps", type=float, default=25)
        p.add_argument("--music", type=Path)
        p.add_argument("--music-from", type=float, default=0)
        p.add_argument(
            "--sources",
            type=Path,
            help="folder of the bare file names in the list (default: the list's own)",
        )
        if name == "film":
            p.add_argument("--hook", type=int, default=1)
        else:
            p.add_argument(
                "--hooks", required=True, help="shot numbers, 1-based: 1,3,6"
            )
    sub.add_parser("cuts").add_argument("film", type=Path)
    a = ap.parse_args()
    if a.cmd == "cuts":
        to_cuts(a.film)
        return
    shots = read_cuts(a.cuts, a.sources)
    if a.cmd == "film":
        build(hooked(shots, a.hook), a.out, a.bpm, a.fps, a.music, a.music_from)
        return
    a.out.mkdir(parents=True, exist_ok=True)
    for h in (int(x) for x in a.hooks.split(",")):
        build(
            hooked(shots, h),
            a.out / f"{a.cuts.stem}-hook{h}.otio",
            a.bpm,
            a.fps,
            a.music,
            a.music_from,
        )


if __name__ == "__main__":
    main()

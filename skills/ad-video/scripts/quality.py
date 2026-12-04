#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy", "pillow", "opencv-python-headless"]
# ///
"""Picture quality of an ad still, a video frame or an image-model edit: measured, not judged.

Two ways an ad picture fails, and only the first is measurable here:
  smeared   a frame grabbed mid-movement, a missed focus, a soft upscale
  unclear   sharp, but nobody scrolling can tell what it shows (needs a judge: see references/quality-gate.md)

  quality.py still <img> [--region x0,y0,x1,y1]           # one picture
  region in fractions (default: whole)
  quality.py frames <video> <from s> <to s> [--step 0.04]  # frames of a span, crispest first: pick a clean grab
  quality.py compare <source> <edited> [--region ...]      # did an image model keep the picture's structure

Readings (all on the region only: measure an ad's photo area, not its caption band, whose letters are the
sharpest thing on the canvas):
  edge_width  mean width in px, at 720 px height, of the strong edges in the crispest eighth of a 6x6 grid
              (Marziliano et al. 2002). Narrow = crisp. THE sharpness reading: grain and sensor noise do not
              make it better, a clean denoised edit does not make it worse. Starting line: 4.5 px.
  focus       Crete-Roffet blur of the crispest eighth of the grid, 0 sharp .. 1 smeared. Fooled by grain and
              noise (they read as sharp): use it only to rank frames of ONE clip, where grain is constant.
  contrast    RMS contrast of luma (0..0.5)
  flat_share: share of an 8x8 grid with almost no edges (empty space)
  clip_hi     share of pixels at 250+ (blown), clip_lo at 5 or less (crushed)

compare aligns the edit onto the source first (SIFT + RANSAC homography: image models shift and rescale a
little), then correlates edge maps at 512 px (edge_corr, 1.0 = same structure) and the layout at 64 px
(layout_diff). A relight lowers edge_corr by itself; it cannot tell a relight from a redraw, so still look at
every logo, lettering and screen at 100%.
"""

import argparse
import json
import subprocess
import tempfile
from pathlib import Path

import cv2  # ty: ignore[import-not-found]  # uv inline dep
import numpy as np  # ty: ignore[import-not-found]  # uv inline dep
from PIL import Image  # ty: ignore[import-not-found]  # uv inline dep

FOCUS_HEIGHT = 720
GRID = 6
EDGE_STEP = 0.12  # luma climb (0..1) that makes a step an edge; grain stays under it
FLAT_GRADIENT = 0.006


def gray(img: Image.Image) -> np.ndarray:
    """BT.709 luma 0..1 in floating point: an 8-bit grey image puts flat steps inside soft edges and splits them."""
    rgb = np.asarray(img.convert("RGB"), dtype=np.float32) / 255.0
    return (rgb[..., 0] * 0.2126 + rgb[..., 1] * 0.7152 + rgb[..., 2] * 0.0722).astype(
        np.float64
    )


def at_height(f: np.ndarray, height: int = FOCUS_HEIGHT) -> np.ndarray:
    """Area-average a luma array down to `height` on whole-pixel bounds; never upscale (an upscale invents
    softness). Whole-pixel bounds on purpose: a fractional-area resize smooths more and widens every edge."""
    h, w = f.shape
    if h <= height:
        return f
    nh, nw = height, max(1, w * height // h)
    ys, xs = (np.arange(nh + 1) * h) // nh, (np.arange(nw + 1) * w) // nw
    cy = np.vstack([np.zeros((1, w)), np.cumsum(f, axis=0)])
    rows = (cy[ys[1:]] - cy[ys[:-1]]) / (ys[1:] - ys[:-1])[:, None]
    cx = np.hstack([np.zeros((nh, 1)), np.cumsum(rows, axis=1)])
    return (cx[:, xs[1:]] - cx[:, xs[:-1]]) / (xs[1:] - xs[:-1])[None, :]


def tiles(f: np.ndarray, grid: int = GRID) -> list[np.ndarray]:
    th, tw = f.shape[0] // grid, f.shape[1] // grid
    return [
        f[r * th : (r + 1) * th, c * tw : (c + 1) * tw]
        for r in range(grid)
        for c in range(grid)
    ]


def crete_roffet_blur(f: np.ndarray) -> float:
    """0 (sharp) .. 1 (smeared): how little neighbour-to-neighbour variation a 9-tap box blur removes."""
    k = np.ones(9) / 9.0
    b_ver = np.apply_along_axis(lambda c: np.convolve(c, k, mode="same"), 0, f)
    b_hor = np.apply_along_axis(lambda r: np.convolve(r, k, mode="same"), 1, f)
    d_f_ver, d_f_hor = np.abs(np.diff(f, axis=0)), np.abs(np.diff(f, axis=1))
    d_b_ver, d_b_hor = np.abs(np.diff(b_ver, axis=0)), np.abs(np.diff(b_hor, axis=1))
    v_ver, v_hor = np.maximum(0, d_f_ver - d_b_ver), np.maximum(0, d_f_hor - d_b_hor)
    s_f_ver, s_f_hor = d_f_ver.sum(), d_f_hor.sum()
    if s_f_ver == 0 or s_f_hor == 0:
        return 1.0
    return float(
        max((s_f_ver - v_ver.sum()) / s_f_ver, (s_f_hor - v_hor.sum()) / s_f_hor)
    )


def line_edge_widths(lines: np.ndarray) -> list[float]:
    """Widths of strong edges along each row of `lines` (Marziliano 2002): a monotone run counts when it holds a
    steep point (central difference >= EDGE_STEP/4 in the run's direction), climbs >= EDGE_STEP between its two
    extremes and does not touch the line's ends. Width = samples between the extremes."""
    out: list[float] = []
    n = lines.shape[1]
    if n < 4:
        return out
    for row in lines:
        d = np.diff(row)
        s = np.sign(d)
        c = row[2:] - row[:-2]  # central difference at samples 1..n-2
        cs = np.sign(c)
        big = np.abs(c) >= EDGE_STEP / 4
        steep = np.zeros(len(d), dtype=bool)
        steep[1:] |= big & (cs == s[1:])  # sample j = diff index j, via d[j-1] + d[j]
        steep[:-1] |= big & (cs == s[:-1])  # sample j + 1, via d[j] + d[j+1]
        starts = np.r_[0, np.flatnonzero(np.diff(s) != 0) + 1]
        ends = np.r_[starts[1:], len(d)]
        amp = np.add.reduceat(d, starts)
        has_steep = np.maximum.reduceat(steep.astype(np.int8), starts) > 0
        keep = (
            (s[starts] != 0)
            & has_steep
            & (np.abs(amp) >= EDGE_STEP)
            & (starts > 0)
            & (ends < n - 1)
        )
        out.extend((ends[keep] - starts[keep]).tolist())
    return out


def edge_width_of(f: np.ndarray) -> float | None:
    w = line_edge_widths(f) + line_edge_widths(f.T)
    return float(np.mean(w)) if w else None


def edge_width(img: Image.Image) -> float:
    widths = sorted(
        w for t in tiles(at_height(gray(img))) if (w := edge_width_of(t)) is not None
    )
    if not widths:
        return 0.0
    n = max(1, min(len(widths), GRID * GRID // 8))
    return float(np.mean(widths[:n]))


def focus_blur(img: Image.Image) -> float:
    best = sorted(crete_roffet_blur(t) for t in tiles(at_height(gray(img))))
    n = max(1, len(best) // 8)
    return float(np.mean(best[:n]))


def flat_share(f: np.ndarray) -> float:
    grads = [
        np.abs(np.diff(t, axis=1)).mean() + np.abs(np.diff(t, axis=0)).mean()
        for t in tiles(f, 8)
    ]
    return float(np.mean([g < FLAT_GRADIENT for g in grads]))


def crop(img: Image.Image, region: tuple[float, float, float, float]) -> Image.Image:
    w, h = img.size
    return img.crop(
        (int(region[0] * w), int(region[1] * h), int(region[2] * w), int(region[3] * h))
    )


def measure(
    img: Image.Image, region: tuple[float, float, float, float] = (0, 0, 1, 1)
) -> dict:
    c = crop(img.convert("RGB"), region)
    g = gray(c)
    return {
        "edge_width": round(edge_width(c), 2),
        "focus": round(focus_blur(c), 3),
        "contrast": round(float(g.std()), 3),
        "flat_share": round(flat_share(g), 2),
        "clip_hi": round(float((g >= 250 / 255).mean()), 3),
        "clip_lo": round(float((g <= 5 / 255).mean()), 3),
    }


def sobel(f: np.ndarray) -> np.ndarray:
    gx = (
        (f[1:-1, 2:] - f[1:-1, :-2]) * 2
        + (f[:-2, 2:] - f[:-2, :-2])
        + (f[2:, 2:] - f[2:, :-2])
    )
    gy = (
        (f[2:, 1:-1] - f[:-2, 1:-1]) * 2
        + (f[2:, :-2] - f[:-2, :-2])
        + (f[2:, 2:] - f[:-2, 2:])
    )
    return np.hypot(gx, gy)


def register(
    fixed: np.ndarray,
    moving: np.ndarray,
    moving_mask: np.ndarray | None = None,
    work: int = 2048,
) -> tuple[np.ndarray, int, float]:
    """Homography taking `moving` pixels onto `fixed` pixels (gray uint8): SIFT, ratio test, RANSAC.
    Returns the matrix, the inlier count and the median inlier error in `fixed` pixels."""
    sf, sm = work / fixed.shape[1], work / moving.shape[1]
    gf = cv2.resize(fixed, None, fx=sf, fy=sf, interpolation=cv2.INTER_AREA)
    gm = cv2.resize(moving, None, fx=sm, fy=sm, interpolation=cv2.INTER_AREA)
    mm = (
        None
        if moving_mask is None
        else cv2.resize(
            moving_mask, (gm.shape[1], gm.shape[0]), interpolation=cv2.INTER_NEAREST
        )
    )
    sift = cv2.SIFT.create(nfeatures=8000)
    km, dm = sift.detectAndCompute(gm, mm)
    kf, df = sift.detectAndCompute(gf, None)
    pairs = cv2.BFMatcher().knnMatch(dm, df, k=2)
    good = [
        m
        for m, n in (p for p in pairs if len(p) == 2)
        if m.distance < 0.75 * n.distance
    ]
    if len(good) < 12:
        raise SystemExit(
            f"only {len(good)} feature matches: the pictures differ too much to align"
        )
    pm = np.array([km[m.queryIdx].pt for m in good], dtype=np.float32) / sm
    pf = np.array([kf[m.trainIdx].pt for m in good], dtype=np.float32) / sf
    h, inl = cv2.findHomography(pm, pf, cv2.RANSAC, 4.0)
    if h is None or inl is None or int(inl.sum()) < 12:
        raise SystemExit("no stable homography between the pictures")
    keep = inl.ravel() == 1
    err = np.linalg.norm(
        cv2.perspectiveTransform(pm[keep].reshape(-1, 1, 2), h).reshape(-1, 2)
        - pf[keep],
        axis=1,
    )
    return h, int(keep.sum()), float(np.median(err))


def compare(
    src: Image.Image, edited: Image.Image, region: tuple[float, float, float, float]
) -> dict:
    a_rgb, b_rgb = np.asarray(src.convert("RGB")), np.asarray(edited.convert("RGB"))
    h, inliers, err = register(
        cv2.cvtColor(a_rgb, cv2.COLOR_RGB2GRAY), cv2.cvtColor(b_rgb, cv2.COLOR_RGB2GRAY)
    )
    b_on_a = cv2.warpPerspective(
        b_rgb, h, (a_rgb.shape[1], a_rgb.shape[0]), flags=cv2.INTER_AREA
    )
    a, b = crop(Image.fromarray(a_rgb), region), crop(Image.fromarray(b_on_a), region)
    size = (512, max(1, 512 * a.height // a.width))
    ea, eb = (
        sobel(gray(a.resize(size, Image.Resampling.BOX))),
        sobel(gray(b.resize(size, Image.Resampling.BOX))),
    )
    la, lb = (
        gray(a.resize((64, 64), Image.Resampling.BOX)),
        gray(b.resize((64, 64), Image.Resampling.BOX)),
    )
    return {
        "edge_corr": round(float(np.corrcoef(ea.ravel(), eb.ravel())[0, 1]), 3),
        "layout_diff": round(float(np.abs(la - lb).mean()), 3),
        "aligned_inliers": inliers,
        "align_err_px": round(err, 2),
    }


def parse_region(text: str) -> tuple[float, float, float, float]:
    x0, y0, x1, y1 = (float(v) for v in text.split(","))
    return x0, y0, x1, y1


def main() -> None:
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("still")
    s.add_argument("img")
    s.add_argument("--region", default="0,0,1,1")
    fr = sub.add_parser("frames")
    fr.add_argument("video")
    fr.add_argument("start", type=float)
    fr.add_argument("end", type=float)
    fr.add_argument("--step", type=float, default=0.04)
    fr.add_argument("--region", default="0,0,1,1")
    c = sub.add_parser("compare")
    c.add_argument("source")
    c.add_argument("edited")
    c.add_argument("--region", default="0,0,1,1")
    a = ap.parse_args()
    if a.cmd == "still":
        print(
            json.dumps(
                {
                    "file": Path(a.img).name,
                    **measure(Image.open(a.img), parse_region(a.region)),
                }
            )
        )
        return
    if a.cmd == "compare":
        print(
            json.dumps(
                {
                    "file": Path(a.edited).name,
                    **compare(
                        Image.open(a.source),
                        Image.open(a.edited),
                        parse_region(a.region),
                    ),
                }
            )
        )
        return
    fps = subprocess.run(
        [
            "ffprobe",
            "-v",
            "error",
            "-select_streams",
            "v:0",
            "-show_entries",
            "stream=r_frame_rate",
            "-of",
            "csv=p=0",
            a.video,
        ],
        capture_output=True,
        text=True,
        check=True,
    ).stdout.strip()
    num, den = (float(v) for v in fps.split("/"))
    every = max(1, round(a.step * num / den))  # keep every Nth native frame
    rows = []
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(
            [
                "ffmpeg",
                "-v",
                "error",
                "-ss",
                f"{a.start:.3f}",
                "-to",
                f"{a.end:.3f}",
                "-i",
                a.video,
                "-vf",
                f"select='not(mod(n,{every}))'",
                "-fps_mode",
                "passthrough",
                "-frame_pts",
                "1",
                str(Path(tmp) / "%06d.png"),
            ],
            check=True,
        )
        for out in sorted(Path(tmp).glob("*.png")):
            t = (
                a.start + int(out.stem) * den / num
            )  # -frame_pts names files by pts in 1/fps after -ss
            rows.append(
                {"t": round(t, 3), **measure(Image.open(out), parse_region(a.region))}
            )
    for r in sorted(rows, key=lambda r: (r["edge_width"] or 99, r["focus"])):
        print(json.dumps(r))


if __name__ == "__main__":
    main()

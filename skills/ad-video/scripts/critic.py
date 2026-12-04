#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow", "certifi"]
# ///
"""A visual critic for generated or rendered ad shots, so a person is not the first to see what is wrong.

Run it on every clip a video model or a render returns, before anyone else looks. It cuts frames, builds a
contact sheet and sends it (plus the product reference, if given) to a vision model with a rubric: does the first
second stop a thumb, does it look rich and technological, is the product part of the scene or pasted on, any
generator slop, is the product faithful, does the motion read in one direction. It answers with scores, the frames
that fail, concrete fixes and a rewritten prompt. Loop: generate -> critic -> fix -> generate, until it passes or
the budget ends; show people only what passed, with the critic's log.

  OPENROUTER_API_KEY=... critic.py <clip.mp4 | still.jpg> --brief "what this shot must do" [--prompt "the prompt
      that made it"] [--reference product.jpg] [--style "juicy, technological"] [--frames 8]
      [--model anthropic/claude-sonnet-5.5] [--out critic.json]

Exit 0 on pass, 1 on fail (so a script can loop on it).
"""

import argparse
import base64
import io
import json
import os
import re
import ssl
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request
from pathlib import Path

import certifi  # ty: ignore[import-not-found]  # uv inline dep
from PIL import Image  # ty: ignore[import-not-found]  # uv inline dep

# A python.org build ships no CA bundle (CERTIFICATE_VERIFY_FAILED); certifi's works everywhere.
TLS = ssl.create_default_context(cafile=certifi.where())

RUBRIC = """You are a demanding creative director reviewing one shot of a paid social ad (Meta Reels, YouTube Shorts)
before it goes to the client. The client's target: a "wow" ad, {style}; striking but never AI slop.
Brief for this shot: {brief}
{prompt_line}
Image 1 is a contact sheet of the shot, frames in time order, numbered on the sheet. {ref_line}

Score each 1-5 (5 = excellent) and be harsh; a 4 means you would ship it:
- hook: would a scrolling viewer stop in the first second? Is there ONE striking visual element?
- style: does it look {style}: rich contrast and colour, light, depth, cinematic grade, precise tech feel?
- integration: is the product part of the scene (perspective along the scene's lines, matching light and colour,
  motion blur, shadows or reflections, scale) or does it look pasted on top?
- slop: 5 = none. Look for warped or melting geometry, garbled text or logos, flicker, objects morphing, wrong
  physics, plastic CG look, blockout placeholders (grey boxes standing in for real objects).
- fidelity: is the product the same object as in the reference (shape, logo, lettering, colours)? 3 if no reference.
- direction: does the motion read in one consistent screen direction, and can a viewer tell what is happening?

House rules your fixes must respect: the product is never generated or redrawn (it comes from its 3D model or real
footage and is pasted back); video models redraw whatever light touches, so light sweeps, glows and flares go
BEHIND or AROUND the product, never across it; 3D close-ups only of simple faces, ports and cables are real
footage; one screen direction for the whole film; shots 0.6-1.2 s on a beat grid.

Return ONLY JSON:
{{"scores": {{"hook": n, "style": n, "integration": n, "slop": n, "fidelity": n, "direction": n}},
 "verdict": "pass" | "fail",
 "worst_frames": [frame numbers],
 "problems": ["specific, visible, with frame numbers"],
 "fixes": ["concrete change to the prompt, keyframes, render or edit, most important first"],
 "revised_prompt": "a better prompt for the video model, camera and motion only on the product, effects behind it",
 "wow_idea": "one striking but honest visual element this shot could use"}}
verdict is pass only if every score is 4 or more."""


def frames_of(path: Path, n: int) -> list[Image.Image]:
    if path.suffix.lower() in (".jpg", ".jpeg", ".png", ".webp"):
        return [Image.open(path).convert("RGB")]
    dur = float(
        subprocess.run(
            [
                "ffprobe",
                "-v",
                "error",
                "-show_entries",
                "format=duration",
                "-of",
                "csv=p=0",
                str(path),
            ],
            capture_output=True,
            text=True,
            check=True,
        ).stdout.strip()
    )
    out = []
    with tempfile.TemporaryDirectory() as tmp:
        for i in range(n):
            t = dur * (i + 0.5) / n
            f = Path(tmp) / f"{i}.png"
            subprocess.run(
                [
                    "ffmpeg",
                    "-v",
                    "error",
                    "-y",
                    "-ss",
                    f"{t:.3f}",
                    "-i",
                    str(path),
                    "-frames:v",
                    "1",
                    str(f),
                ],
                check=True,
            )
            out.append(Image.open(f).convert("RGB"))
    return out


def sheet(frames: list[Image.Image], width: int = 1800) -> Image.Image:
    from PIL import ImageDraw

    cols = min(4, len(frames))
    rows = (len(frames) + cols - 1) // cols
    cw = width // cols
    ch = round(cw * frames[0].height / frames[0].width)
    out = Image.new("RGB", (cw * cols, ch * rows), "black")
    d = ImageDraw.Draw(out)
    for i, f in enumerate(frames):
        x, y = (i % cols) * cw, (i // cols) * ch
        out.paste(f.resize((cw, ch)), (x, y))
        d.rectangle([x, y, x + 44, y + 30], fill="black")
        d.text((x + 8, y + 8), str(i + 1), fill="white")
    return out


def data_url(img: Image.Image, max_side: int = 1800) -> str:
    img = img.copy()
    img.thumbnail((max_side, max_side))
    buf = io.BytesIO()
    img.save(buf, "JPEG", quality=88)
    return "data:image/jpeg;base64," + base64.b64encode(buf.getvalue()).decode()


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("media")
    ap.add_argument("--brief", required=True)
    ap.add_argument("--prompt", default="")
    ap.add_argument("--reference")
    ap.add_argument("--style", default="juicy and technological")
    ap.add_argument("--frames", type=int, default=8)
    ap.add_argument("--model", default="anthropic/claude-sonnet-5.5")
    ap.add_argument("--out")
    a = ap.parse_args()
    key = os.environ.get("OPENROUTER_API_KEY")
    if not key:
        sys.exit("OPENROUTER_API_KEY is not set")
    content: list[dict] = [
        {
            "type": "text",
            "text": RUBRIC.format(
                style=a.style,
                brief=a.brief,
                prompt_line=f"The prompt that produced it: {a.prompt}"
                if a.prompt
                else "",
                ref_line="Image 2 is the real product for reference."
                if a.reference
                else "No product reference given.",
            ),
        }
    ]
    content.append(
        {
            "type": "image_url",
            "image_url": {"url": data_url(sheet(frames_of(Path(a.media), a.frames)))},
        }
    )
    if a.reference:
        content.append(
            {
                "type": "image_url",
                "image_url": {
                    "url": data_url(Image.open(a.reference).convert("RGB"), 1200)
                },
            }
        )
    body = {
        "model": a.model,
        "messages": [{"role": "user", "content": content}],
        "temperature": 0.2,
    }
    req = urllib.request.Request(
        "https://openrouter.ai/api/v1/chat/completions",
        data=json.dumps(body).encode(),
        headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, context=TLS, timeout=300) as r:
            resp = json.load(r)
    except urllib.error.HTTPError as err:
        sys.exit(f"{err.code}: {err.read().decode(errors='replace')[:600]}")
    except (urllib.error.URLError, OSError) as err:
        sys.exit(f"network: {err}")
    text = resp["choices"][0]["message"].get("content") or ""
    m = re.search(r"\{.*\}", text, re.S)
    if not m:
        sys.exit(f"no JSON in the answer: {text[:400]}")
    result = json.loads(m.group(0))
    scores = result.get("scores", {})
    result["verdict"] = "pass" if scores and min(scores.values()) >= 4 else "fail"
    result["media"] = a.media
    result["model"] = a.model
    result["cost"] = (resp.get("usage") or {}).get("cost")
    out = json.dumps(result, indent=1, ensure_ascii=False)
    if a.out:
        Path(a.out).write_text(out)
    print(out)
    sys.exit(0 if result["verdict"] == "pass" else 1)


if __name__ == "__main__":
    main()

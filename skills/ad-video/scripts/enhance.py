#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow", "certifi"]
# ///
"""Restore or relight one of YOUR photos or video frames with an image model, keeping the product as it is.

The model may change clarity, light and surroundings, never the product. Every output then goes through
`quality.py compare <source> <output>` and a look at every logo, lettering and screen at 100%. Small text on a
screen gets rewritten by every model tried so far: put the real screen back with `screen_paste.py`.

  OPENROUTER_API_KEY=... enhance.py <image> <out.png> [--preset restore|night] [--keep "<what must not change>"]
                         [--accent "#22c55e"] [--model google/gemini-nano-banana-2.1] [--size 2K|4K]
                         [--prompt-extra "..."]

  restore  sharp, clean micro-contrast, natural highlights
  light and scene unchanged
  night    darker moody surroundings, the product's own screen/LEDs as the light, glossy dark desk, rim light
"""

import argparse
import base64
import io
import json
import os
import ssl
import sys
import urllib.error
import urllib.request
from pathlib import Path

import certifi  # ty: ignore[import-not-found]  # uv inline dep
from PIL import Image  # ty: ignore[import-not-found]  # uv inline dep

# A python.org build ships no CA bundle (CERTIFICATE_VERIFY_FAILED); certifi's works everywhere.
TLS = ssl.create_default_context(cafile=certifi.where())

KEEP = (
    "Keep the product exactly as it is: the same shape and proportions, every logo and lettering, the labels, "
    "the ports, the screen and what it shows, the hands, the camera angle and the framing. Do not add, remove, "
    "move or redesign anything on the product. No new text."
)
PRESETS = {
    "restore": (
        "This is a frame from our own product video. Restore it into a crisp, high-end product photograph: "
        "remove the motion blur and softness so the product's edges, logo, lettering, labels and ports are "
        "tack sharp, with clean micro-contrast and natural specular highlights on glass and metal edges. "
        "Keep the light and the scene as they are."
    ),
    "night": (
        "This is a frame from our own product video. Make it a premium product shot with some wow, sharp "
        "throughout: remove the blur, darken the surroundings to a moody evening studio, let the product's own "
        "screen and lights be the main light, add crisp specular highlights on glass and metal edges, a soft "
        "reflection of its lights in a glossy dark desk surface, and a thin rim light in {accent} along the "
        "far edge of the product."
    ),
}


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("image")
    ap.add_argument("out")
    ap.add_argument("--preset", choices=sorted(PRESETS), default="restore")
    ap.add_argument(
        "--keep",
        default=KEEP,
        help="what must not change; name the product, its logo and lettering",
    )
    ap.add_argument(
        "--accent",
        default="a brand colour",
        help="rim light colour for the night preset",
    )
    ap.add_argument(
        "--model", default="google/gemini-nano-banana-2.1"
    )  # 4K out; gemini-3-pro-image: 2K max
    ap.add_argument("--size", default="4K")
    ap.add_argument("--prompt-extra", default="")
    a = ap.parse_args()
    key = os.environ.get("OPENROUTER_API_KEY")
    if not key:
        sys.exit("OPENROUTER_API_KEY is not set")
    img = Image.open(a.image).convert("RGB")
    w, h = img.size
    buf = io.BytesIO()
    img.save(buf, "JPEG", quality=93)
    ratio = min(
        ["1:1", "4:5", "5:4", "3:2", "2:3", "16:9", "9:16"],
        key=lambda r: abs(int(r.split(":")[0]) / int(r.split(":")[1]) - w / h),
    )
    prompt = " ".join(
        [PRESETS[a.preset].format(accent=a.accent), a.keep, a.prompt_extra]
    ).strip()
    body = {
        "model": a.model,
        "modalities": ["image", "text"],
        "image_config": {"aspect_ratio": ratio, "image_size": a.size},
        "messages": [
            {
                "role": "user",
                "content": [
                    {"type": "text", "text": prompt},
                    {
                        "type": "image_url",
                        "image_url": {
                            "url": "data:image/jpeg;base64,"
                            + base64.b64encode(buf.getvalue()).decode()
                        },
                    },
                ],
            }
        ],
    }
    req = urllib.request.Request(
        "https://openrouter.ai/api/v1/chat/completions",
        data=json.dumps(body).encode(),
        headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, context=TLS, timeout=600) as r:
            resp = json.load(r)
    except urllib.error.HTTPError as err:
        sys.exit(f"{err.code}: {err.read().decode(errors='replace')[:600]}")
    msg = resp["choices"][0]["message"]
    images = msg.get("images") or []
    if not images:
        sys.exit(f"no image returned: {str(msg.get('content'))[:300]}")
    Path(a.out).write_bytes(
        base64.b64decode(images[0]["image_url"]["url"].split(",", 1)[1])
    )
    usage = resp.get("usage") or {}
    print(
        json.dumps(
            {
                "out": a.out,
                "model": a.model,
                "preset": a.preset,
                "aspect": ratio,
                "size": Image.open(a.out).size,
                "cost": usage.get("cost"),
            }
        )
    )


if __name__ == "__main__":
    main()

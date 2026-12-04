#!/usr/bin/env python3
"""One Seedance 2.5 image-to-video job on OpenRouter: submit, poll, download, record the cost. Stdlib only.

    OPENROUTER_API_KEY=... seedance.py <out dir> --first first.jpg [--last last.jpg] --prompt "..." \
        [--size 1280x720] [--duration 5] [--seed 7] [--model bytedance/seedance-2.5]

Writes <out>/request.json (images elided), status.json (with usage.cost), clip.mp4. The key comes from the
environment or --env-file (a KEY=value file); it is never printed. Price measured 2026-11: 2.5 bills
W x H x 24 fps x s / 1024 video tokens, $0.0000107 each below 1080p ($1.165 for 1280x720, 5 s) and
$0.0000117 at 1080p. Rules for prompts that keep the product intact: references/seedance.md.
"""

import argparse
import base64
import json
import os
import sys
import time
import urllib.request

API = "https://openrouter.ai/api/v1/videos"
ENV_FILE = ""  # set from --env-file


def key():
    if os.environ.get("OPENROUTER_API_KEY"):
        return os.environ["OPENROUTER_API_KEY"]
    if not ENV_FILE:
        sys.exit("OPENROUTER_API_KEY is not set (or pass --env-file)")
    with open(ENV_FILE) as fh:
        for line in fh:
            if line.startswith("OPENROUTER_API_KEY="):
                return line.split("=", 1)[1].strip().strip('"').strip("'")
    sys.exit("OPENROUTER_API_KEY not found")


def call(url, body=None, raw=False):
    req = urllib.request.Request(
        url,
        data=json.dumps(body).encode() if body else None,
        method="POST" if body else "GET",
        headers={
            "Authorization": f"Bearer {key()}",
            "Content-Type": "application/json",
        },
    )
    with urllib.request.urlopen(req, timeout=120) as r:
        data = r.read()
    return data if raw else json.loads(data)


def frame(path, kind):
    with open(path, "rb") as fh:
        b64 = base64.b64encode(fh.read()).decode()
    mime = "image/png" if path.endswith(".png") else "image/jpeg"
    return {
        "type": "image_url",
        "image_url": {"url": f"data:{mime};base64,{b64}"},
        "frame_type": kind,
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--first", required=True)
    ap.add_argument("--last")
    ap.add_argument("--prompt", required=True)
    ap.add_argument("--size", default="1280x720")
    ap.add_argument("--duration", type=int, default=5)
    ap.add_argument("--seed", type=int, default=7)
    ap.add_argument("--model", default="bytedance/seedance-2.5")
    ap.add_argument("--env-file", default="")
    a = ap.parse_args()
    global ENV_FILE
    ENV_FILE = a.env_file
    os.makedirs(a.out, exist_ok=True)
    frames = [frame(a.first, "first_frame")] + (
        [frame(a.last, "last_frame")] if a.last else []
    )
    body = {
        "model": a.model,
        "prompt": a.prompt,
        "duration": a.duration,
        "size": a.size,
        "generate_audio": False,
        "seed": a.seed,
        "frame_images": frames,
        "provider": {"options": {"byteplus": {"watermark": False}}},
    }
    shown = dict(
        body,
        frame_images=[
            {"frame_type": f["frame_type"], "file": p}
            for f, p in zip(frames, [a.first, a.last], strict=False)
        ],
    )
    with open(os.path.join(a.out, "request.json"), "w") as fh:
        json.dump(shown, fh, indent=1)
    job = call(API, body)
    jid = job["id"]
    print("submitted", jid, flush=True)
    for _ in range(80):
        time.sleep(15)
        st = call(f"{API}/{jid}")
        if st["status"] in ("completed", "failed", "cancelled", "expired"):
            break
    with open(os.path.join(a.out, "status.json"), "w") as fh:
        json.dump(st, fh, indent=1)
    if st["status"] != "completed":
        sys.exit(f"job {jid} ended {st['status']}: {st.get('error')}")
    with open(os.path.join(a.out, "clip.mp4"), "wb") as fh:
        fh.write(call(f"{API}/{jid}/content", raw=True))
    print("done", jid, "cost", (st.get("usage") or {}).get("cost"))


if __name__ == "__main__":
    main()

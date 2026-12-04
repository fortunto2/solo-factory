#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy", "pillow", "opencv-python-headless"]
# ///
"""Put the real screen back into an image-model edit of your own frame.

Image models asked to sharpen or relight a product keep its body and lettering but rewrite small text on its
screen ("Program" became "Mrogram", "slide03" became "slide05"). The screen is your interface, so it comes
from the source frame: features inside the screen area are matched to the edit (quality.register), the
homography maps the source screen onto the edit (the model also shifts and rescales a little), and the warped
screen is feathered in. Measured: 56-59 inliers, about 1 px residual on a 4K frame.

  screen_paste.py <source> <edited> <out> --quad x,y,x,y,x,y,x,y [--sharpen 1.0] [--debug dbg.jpg]
--quad is the screen in SOURCE pixels (top-left, top-right, bottom-right, bottom-left); a little bezel inside it
is fine. Draw a coordinate grid over the source once to read the corners off.
"""

import argparse
import json

import cv2  # ty: ignore[import-not-found]  # uv inline dep
import numpy as np  # ty: ignore[import-not-found]  # uv inline dep


def parse_quad(text: str) -> np.ndarray:
    v = [float(t) for t in text.split(",")]
    return np.array(v, dtype=np.float32).reshape(4, 2)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("source")
    ap.add_argument("edited")
    ap.add_argument("out")
    ap.add_argument("--quad", required=True)
    ap.add_argument(
        "--sharpen",
        type=float,
        default=1.0,
        help="unsharp amount on the pasted screen (0 = none)",
    )
    ap.add_argument("--debug")
    a = ap.parse_args()
    src, dst = cv2.imread(a.source), cv2.imread(a.edited)
    if src is None or dst is None:
        raise SystemExit("cannot read the source or the edited picture")
    from quality import register  # ty: ignore[import-not-found]  # sibling file

    quad = parse_quad(a.quad)
    gs, gd = (
        cv2.cvtColor(src, cv2.COLOR_BGR2GRAY),
        cv2.cvtColor(dst, cv2.COLOR_BGR2GRAY),
    )
    mask = np.zeros(gs.shape, np.uint8)
    cv2.fillPoly(mask, [np.round(quad).astype(np.int32)], 255)
    h, inliers, err = register(gd, gs, mask)  # source screen -> edit
    size = (dst.shape[1], dst.shape[0])
    warped = cv2.warpPerspective(src, h, size, flags=cv2.INTER_CUBIC)
    if a.sharpen > 0:
        blur = cv2.GaussianBlur(warped, (0, 0), 2.0)
        warped = cv2.addWeighted(warped, 1 + a.sharpen, blur, -a.sharpen, 0)
    q_dst = cv2.perspectiveTransform(quad.reshape(1, 4, 2), h).reshape(4, 2)
    m = np.zeros((dst.shape[0], dst.shape[1]), np.uint8)
    cv2.fillPoly(m, [np.round(q_dst).astype(np.int32)], 255)
    feather = max(3, dst.shape[1] // 600)
    m = cv2.GaussianBlur(
        cv2.erode(m, np.ones((2 * feather + 1,) * 2, np.uint8)), (0, 0), feather
    )
    alpha = (m.astype(np.float32) / 255)[..., None]
    out = (
        (warped.astype(np.float32) * alpha + dst.astype(np.float32) * (1 - alpha))
        .clip(0, 255)
        .astype(np.uint8)
    )
    cv2.imwrite(a.out, out)
    if a.debug:
        dbg = out.copy()
        cv2.polylines(
            dbg,
            [np.round(q_dst).astype(np.int32)],
            True,
            (0, 0, 255),
            max(3, dst.shape[1] // 500),
        )
        cv2.imwrite(
            a.debug, cv2.resize(dbg, (1200, round(1200 * dst.shape[0] / dst.shape[1])))
        )
    print(
        json.dumps(
            {
                "out": a.out,
                "inliers": inliers,
                "residual_px_median": round(err, 2),
                "quad_dst": np.round(q_dst).astype(int).tolist(),
            }
        )
    )


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Turn the green-screen source illustrations into transparent PNG sprites.

Reads  art_src/*_raw.png  ->  writes  project/assets/sprites/<name>.png
Also writes  project/assets/sprites/sprites.json  with per-sprite metadata
(image size, opaque content bounding box, suggested foot anchor line).
"""
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "art_src")
DST = os.path.join(ROOT, "project", "assets", "sprites")


def chroma_to_alpha(img: Image.Image) -> Image.Image:
    img = img.convert("RGB")
    a = np.asarray(img).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    # The background is near pure #00FF00. "Greenness" = how much g beats r and b.
    greenness = g - np.maximum(r, b)
    # Fully transparent above 70, fully opaque below 30 (smooth ramp in between)
    alpha = np.clip((70.0 - greenness) / 40.0, 0.0, 1.0)
    # De-spill: where partially transparent, pull green down toward neutral so
    # the anti-aliased edge around the paper does not glow green.
    spill = np.clip(greenness / 255.0, 0.0, 1.0) * (alpha < 1.0)
    g = g - spill * 110.0
    a[..., 1] = g
    out = np.dstack([a, alpha * 255.0]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def main() -> int:
    os.makedirs(DST, exist_ok=True)
    meta = {}
    files = sorted(f for f in os.listdir(SRC) if f.endswith("_raw.png"))
    if not files:
        print("no raw images found", file=sys.stderr)
        return 1
    for f in files:
        name = f[: -len("_raw.png")]
        im = Image.open(os.path.join(SRC, f))
        rgba = chroma_to_alpha(im)

        # Crop to the opaque (paper) bounding box with a small transparent margin.
        arr = np.asarray(rgba)
        mask = arr[..., 3] > 24
        ys, xs = np.where(mask)
        if len(xs) == 0:
            print("empty mask for", f, file=sys.stderr)
            continue
        pad = 10
        x0, x1 = max(int(xs.min()) - pad, 0), min(int(xs.max()) + pad + 1, rgba.width)
        y0, y1 = max(int(ys.min()) - pad, 0), min(int(ys.max()) + pad + 1, rgba.height)
        cropped = rgba.crop((x0, y0, x1, y1))

        # Resize so the long side is 512 (web friendly) while keeping proportions.
        scale = 512.0 / max(cropped.size)
        if scale < 1.0:
            cropped = cropped.resize(
                (max(1, int(cropped.width * scale)), max(1, int(cropped.height * scale))),
                Image.LANCZOS,
            )

        outp = os.path.join(DST, name + ".png")
        cropped.save(outp, optimize=True)

        # Content bbox (where the drawing itself is, inside the paper) measured
        # on the paper-cropped image. We treat anything reasonably dark or
        # saturated as "ink" and anything near-white as paper.
        a2 = np.asarray(cropped).astype(np.float32)
        rgb, al = a2[..., :3], a2[..., 3]
        lum = rgb.mean(axis=2)
        sat = rgb.max(axis=2) - rgb.min(axis=2)
        ink = (al > 64) & ((lum < 190) | (sat > 40))
        iy, ix = np.where(ink)
        if len(ix):
            content = {
                "x0": int(ix.min()) / cropped.width,
                "x1": int(ix.max()) / cropped.width,
                "y0": int(iy.min()) / cropped.height,
                "y1": int(iy.max()) / cropped.height,
            }
        else:
            content = {"x0": 0.0, "x1": 1.0, "y0": 0.0, "y1": 1.0}

        meta[name] = {
            "width": cropped.width,
            "height": cropped.height,
            "content": content,
        }
        print(f"{name:14s} {cropped.width}x{cropped.height}  content x[{content['x0']:.2f},{content['x1']:.2f}] y[{content['y0']:.2f},{content['y1']:.2f}]")

    with open(os.path.join(DST, "sprites.json"), "w") as fh:
        json.dump(meta, fh, indent=2)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

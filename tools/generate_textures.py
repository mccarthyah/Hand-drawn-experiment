#!/usr/bin/env python3
"""Procedurally draw the hand-drawn world textures for The Paper Valley.

Outputs (project/assets/textures/):
  ground.png           2048x2048  sketchbook-paper ground with a winding path, grass, flowers, pebbles
  hills_panorama.png   4096x512   tileable pencil hills panorama (wraps around a cylinder)
  ui_strip.png          800x140   torn paper strip for in-game UI captions
  ../icon.png            256x256  app icon (drawn sun on a torn paper scrap)

The ground uses the SAME world->uv mapping as scripts/main.gd:
  u = (x + 40) / 80 ; v = (z + 40) / 80
and the SAME set of path control points, so walkers follow the drawn path.
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "project", "assets", "textures")

SEPIA = (86, 68, 50)
INK = (66, 52, 40)
CREAM = (244, 236, 217)
PATH_FILL = (232, 214, 176)
PATH_CORE = (240, 228, 198)

WORLD = 80.0          # ground spans [-40, 40] in x and z
TEX = 2048

# Must match PATH_POINTS in project/scripts/main.gd  (x, z).
# The two extra outer points let the drawn path run off the edge of the
# ground; walkers only use t in [PATH_T_MIN, PATH_T_MAX] (= the inner points).
PATH_POINTS = [
    (-46.0, 8.0), (-26.0, 5.5), (-17.0, 2.2), (-8.0, 4.4), (1.0, 1.2),
    (10.0, 3.8), (19.0, 1.6), (26.0, 3.4), (46.0, 4.5),
]


# ----------------------------------------------------------------------------
# helpers
# ----------------------------------------------------------------------------

def w2t(x, z):
    """World (x, z) on the ground plane -> texture pixel (px, py)."""
    return ((x + WORLD * 0.5) / WORLD * TEX, (z + WORLD * 0.5) / WORLD * TEX)


def low_noise(size, grid, rng):
    n = rng.random((grid, grid)).astype(np.float32)
    img = Image.fromarray((n * 255).astype(np.uint8))
    img = img.resize((size, size), Image.BICUBIC)
    return np.asarray(img).astype(np.float32) / 255.0


def cr(p0, p1, p2, p3, u):
    u2 = u * u
    u3 = u2 * u
    out = []
    for a, b, c, d in zip(p0, p1, p2, p3):
        out.append(0.5 * ((2.0 * b) + (-a + c) * u + (2.0 * a - 5.0 * b + 4.0 * c - d) * u2
                          + (-a + 3.0 * b - 3.0 * c + d) * u3))
    return tuple(out)


def path_world(t):
    pts = PATH_POINTS
    n = len(pts) - 1
    ft = max(0.0, min(1.0, t)) * n
    i = min(int(ft), n - 1)
    u = ft - i
    p0 = pts[max(i - 1, 0)]
    p1 = pts[i]
    p2 = pts[i + 1]
    p3 = pts[min(i + 2, n)]
    r = cr(p0, p1, p2, p3, u)
    return (float(r[0]), float(r[1]))


def wobble(points, amp, seg, rng):
    out = []
    for i in range(len(points) - 1):
        x0, y0 = points[i]
        x1, y1 = points[i + 1]
        d = math.hypot(x1 - x0, y1 - y0)
        n = max(1, int(d / seg))
        nx, ny = -(y1 - y0) / (d + 1e-9), (x1 - x0) / (d + 1e-9)
        for k in range(n):
            u = k / n
            o = rng.uniform(-amp, amp)
            out.append((x0 + (x1 - x0) * u + nx * o, y0 + (y1 - y0) * u + ny * o))
    out.append(points[-1])
    return out


def sketch_line(dr, pts, color, width=3, passes=2, amp=1.4, alpha=170, seg=18, rng=random):
    for p in range(passes):
        j = wobble(pts, amp * (0.55 + 0.55 * p), seg, rng)
        a = int(alpha * (0.72 + 0.28 * rng.random()))
        dr.line(j, fill=color + (a,), width=max(1, width - p), joint="curve")


def quad_pts(p0, p1, p2, steps=6):
    out = []
    for i in range(steps + 1):
        u = i / steps
        x = (1 - u) ** 2 * p0[0] + 2 * (1 - u) * u * p1[0] + u * u * p2[0]
        y = (1 - u) ** 2 * p0[1] + 2 * (1 - u) * u * p1[1] + u * u * p2[1]
        out.append((x, y))
    return out


def tuft(dr, x, y, s, rng):
    cols = [(110, 124, 74), (126, 138, 92), (146, 142, 94), (96, 112, 70), (134, 122, 82)]
    col = rng.choice(cols)
    for _ in range(rng.randint(3, 6)):
        ang = rng.uniform(-0.75, 0.75)
        length = s * rng.uniform(0.65, 1.25)
        bx = x + rng.uniform(-0.16, 0.16) * s
        by = y
        dx = ang * length
        c = (bx + dx * 0.22, by - length * 0.55)
        e = (bx + dx, by - length * rng.uniform(0.85, 1.15))
        pts = quad_pts((bx, by), c, e)
        dr.line(pts, fill=col + (rng.randint(150, 220),), width=max(2, int(s * 0.06)), joint="curve")


def flower(dr, x, y, s, rng):
    petals = [(252, 248, 238), (242, 207, 92), (233, 150, 150), (214, 160, 210), (250, 232, 150)]
    col = rng.choice(petals)
    h = s * rng.uniform(0.8, 1.3)
    dr.line([(x, y), (x + rng.uniform(-3, 3), y - h)], fill=(104, 118, 72, 190), width=2)
    cx, cy = x, y - h
    r = s * 0.14
    for k in range(5):
        a = k * (2 * math.pi / 5) + rng.uniform(0, 1)
        px, py = cx + math.cos(a) * r, cy + math.sin(a) * r
        dr.ellipse([px - r, py - r, px + r, py + r], fill=col + (235,), outline=SEPIA + (150,))
    dr.ellipse([cx - r * 0.45, cy - r * 0.45, cx + r * 0.45, cy + r * 0.45], fill=(222, 170, 70, 240))


def pebble(dr, x, y, s, rng):
    w = s * rng.uniform(0.6, 1.1)
    h = w * rng.uniform(0.5, 0.8)
    pts = []
    for k in range(9):
        a = k * (2 * math.pi / 8)
        rr = 1.0 + rng.uniform(-0.18, 0.18)
        pts.append((x + math.cos(a) * w * rr, y + math.sin(a) * h * rr))
    dr.polygon(pts, fill=(214, 204, 188, 150))
    dr.line(pts + [pts[0]], fill=SEPIA + (150,), width=2, joint="curve")


# ----------------------------------------------------------------------------
# ground
# ----------------------------------------------------------------------------

def make_ground():
    rng = random.Random(11)
    nprng = np.random.default_rng(11)

    cream = np.array(CREAM, dtype=np.float32)
    blotch = low_noise(TEX, 18, nprng)
    fine = low_noise(TEX, 140, nprng)
    grain = nprng.normal(0.0, 1.0, (TEX, TEX)).astype(np.float32)
    shade = (blotch - 0.5) * 17.0 + (fine - 0.5) * 9.0 + grain * 3.0
    arr = np.clip(cream[None, None, :] + shade[..., None], 0, 255).astype(np.uint8)
    img = Image.fromarray(arr, "RGB").convert("RGBA")
    dr = ImageDraw.Draw(img, "RGBA")

    # --- paper fibers ------------------------------------------------------
    for _ in range(2600):
        x, y = rng.uniform(0, TEX), rng.uniform(0, TEX)
        a = rng.uniform(0, math.pi)
        ln = rng.uniform(4, 16)
        col = rng.choice([(226, 216, 196), (250, 244, 228), (214, 202, 180)])
        dr.line([(x, y), (x + math.cos(a) * ln, y + math.sin(a) * ln)], fill=col + (70,), width=1)

    # --- soft pencil terrain scribbles ---------------------------------------
    for _ in range(16):
        cx, cy = rng.uniform(0, TEX), rng.uniform(0, TEX)
        r = rng.uniform(180, 420)
        a0 = rng.uniform(0, math.pi)
        pts = [(cx + math.cos(a0 + k * 0.12) * r, cy + math.sin(a0 + k * 0.12) * r * 0.55) for k in range(9)]
        sketch_line(dr, pts, SEPIA, width=3, passes=1, amp=3.0, alpha=22, seg=40, rng=rng)

    # --- the path -----------------------------------------------------------
    n = 520
    samples = [path_world(i / (n - 1)) for i in range(n)]
    left, right, core_l, core_r = [], [], [], []
    for i, (x, z) in enumerate(samples):
        x2, z2 = samples[min(i + 1, n - 1)]
        x1, z1 = samples[max(i - 1, 0)]
        tx, tz = x2 - x1, z2 - z1
        ln = math.hypot(tx, tz) + 1e-9
        nx, nz = -tz / ln, tx / ln
        w = 2.05 + 0.30 * math.sin(i * 0.085) + 0.22 * math.sin(i * 0.027 + 1.7)
        left.append(w2t(x + nx * w, z + nz * w))
        right.append(w2t(x - nx * w, z - nz * w))
        wc = w * 0.45
        core_l.append(w2t(x + nx * wc, z + nz * wc))
        core_r.append(w2t(x - nx * wc, z - nz * wc))

    dr.polygon(left + right[::-1], fill=PATH_FILL + (255,))
    dr.polygon(core_l + core_r[::-1], fill=PATH_CORE + (170,))

    # path edge sketch strokes (two passes each side)
    sketch_line(dr, left[::3], SEPIA, width=3, passes=2, amp=1.8, alpha=150, seg=20, rng=rng)
    sketch_line(dr, right[::3], SEPIA, width=3, passes=2, amp=1.8, alpha=150, seg=20, rng=rng)

    # hatched ticks across the path, here and there
    for i in range(10, n - 10, 17):
        if rng.random() < 0.55:
            a = left[i]
            b = right[i]
            for u in (0.25, 0.5, 0.75):
                if rng.random() < 0.6:
                    px = a[0] + (b[0] - a[0]) * u + rng.uniform(-4, 4)
                    py = a[1] + (b[1] - a[1]) * u + rng.uniform(-4, 4)
                    dr.line([(px, py), (px + rng.uniform(-10, 10), py + rng.uniform(-14, -4))],
                            fill=SEPIA + (55,), width=2)

    # --- grass, flowers, pebbles --------------------------------------------
    def dist_to_path(x, z):
        best = 1e9
        for i in range(0, n, 6):
            dx = x - samples[i][0]
            dz = z - samples[i][1]
            d = dx * dx + dz * dz
            if d < best:
                best = d
        return math.sqrt(best)

    placed = 0
    tries = 0
    while placed < 330 and tries < 4000:
        tries += 1
        x = rng.uniform(-39, 39)
        z = rng.uniform(-38, 39)
        d = dist_to_path(x, z)
        if d < 2.5:
            continue
        px, py = w2t(x, z)
        s = 22.0 + (1.0 - min(d / 26.0, 1.0)) * 10.0 + rng.uniform(-4, 4)
        tuft(dr, px, py, s, rng)
        placed += 1

    for _ in range(120):
        x = rng.uniform(-39, 39)
        z = rng.uniform(-38, 39)
        if dist_to_path(x, z) < 2.7:
            continue
        px, py = w2t(x, z)
        flower(dr, px, py, 30 + rng.uniform(-6, 8), rng)

    for _ in range(70):
        t = rng.uniform(0.0, 1.0)
        cx, cz = path_world(t)
        ang = rng.uniform(0, 2 * math.pi)
        rr = rng.uniform(2.1, 3.6)
        px, py = w2t(cx + math.cos(ang) * rr, cz + math.sin(ang) * rr * 0.8)
        pebble(dr, px, py, 9 + rng.uniform(-3, 5), rng)

    img = img.convert("RGB")
    outp = os.path.join(OUT, "ground.png")
    img.save(outp, optimize=True)
    print("wrote", outp, img.size)


# ----------------------------------------------------------------------------
# panorama
# ----------------------------------------------------------------------------

def make_panorama():
    W, H = 4096, 512
    rng = random.Random(23)
    xs = np.arange(W, dtype=np.float32)
    ys_grid = np.arange(H, dtype=np.float32)[:, None]

    pano = Image.new("RGBA", (W, H), (0, 0, 0, 0))

    def curve(base, comps):
        y = np.full(W, base, np.float32)
        for k, a, ph in comps:
            y += a * np.sin(2 * np.pi * k * xs / W + ph)
        return y

    def layer(base, comps, fill_rgb, fill_a, outline_w, outline_a, hatch_a=0.0, hatch_depth=150):
        nonlocal pano
        ys = curve(base, comps)
        lay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(lay, "RGBA")
        ridge = [(x, float(ys[x])) for x in range(0, W, 4)]
        pts = [(0, H)] + ridge + [(W, H)]
        d.polygon(pts, fill=fill_rgb + (fill_a,))
        if hatch_a > 0:
            hatch = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            hd = ImageDraw.Draw(hatch)
            for x0 in range(-H, W, 11):
                hd.line([(x0, 0), (x0 + H, H)], fill=SEPIA + (int(255 * hatch_a),), width=2)
            m = np.zeros((H, W), np.uint8)
            lo = ys[None, :]
            hi = np.minimum(ys + hatch_depth, H)[None, :]
            m[(ys_grid >= lo) & (ys_grid <= hi)] = 255
            hatch.putalpha(ImageChops.multiply(hatch.getchannel("A"), Image.fromarray(m, "L")))
            lay = Image.alpha_composite(lay, hatch)
            d = ImageDraw.Draw(lay, "RGBA")
        for off in (-W, 0, W):
            pts2 = [(x + off, y) for x, y in ridge]
            sketch_line(d, pts2, SEPIA, width=outline_w + 1, passes=2, amp=1.7, alpha=outline_a, seg=26, rng=rng)
        return lay, ys

    # farthest ridge
    lay, ys0 = layer(118, [(1, 18, 0.4), (3, 14, 1.9), (7, 6, 0.7)], (228, 226, 206), 200, 1, 95)
    pano = Image.alpha_composite(pano, lay)

    # far ridge
    lay, ys1 = layer(158, [(2, 26, 0.3), (5, 10, 1.1), (11, 4, 2.2)], (217, 218, 194), 228, 2, 130)
    pano = Image.alpha_composite(pano, lay)

    # mid hills with trees
    lay, ys2 = layer(238, [(3, 40, 1.0), (7, 14, 0.4), (13, 5, 2.0)], (203, 207, 168), 242, 2, 175, hatch_a=0.20)
    d = ImageDraw.Draw(lay, "RGBA")
    for _ in range(46):
        x = rng.randrange(W)
        y = float(ys2[x]) + rng.uniform(2, 12)
        s = rng.uniform(0.8, 1.5)
        for off in (-W, 0, W):
            cx = x + off
            dr_h = 12 * s
            d.line([(cx, y), (cx + rng.uniform(-2, 2), y - dr_h)], fill=(120, 96, 66, 220), width=max(2, int(3 * s)))
            r = 9 * s
            cy = y - dr_h - r * 0.6
            blob = [(cx + math.cos(a) * r * rng.uniform(0.85, 1.15), cy + math.sin(a) * r * rng.uniform(0.85, 1.15) * 0.9)
                    for a in [0, 0.8, 1.6, 2.4, 3.2, 4.0, 4.8, 5.6]]
            d.polygon(blob, fill=(158, 172, 120, 235))
            d.line(blob + [blob[0]], fill=SEPIA + (185,), width=2, joint="curve")
    pano = Image.alpha_composite(pano, lay)

    # near hills
    lay, ys3 = layer(332, [(4, 34, 2.3), (9, 12, 0.2), (17, 5, 1.3)], (183, 192, 146), 248, 3, 195, hatch_a=0.26)
    d = ImageDraw.Draw(lay, "RGBA")
    for _ in range(240):
        x = rng.randrange(W)
        y = float(ys3[x]) + rng.uniform(4, 90)
        s = rng.uniform(14, 26)
        for off in (-W, 0, W):
            tuft(d, x + off, y, s, rng)
    pano = Image.alpha_composite(pano, lay)

    # foreground ground strip
    lay, ys4 = layer(414, [(6, 7, 0.5), (14, 3, 1.2)], (240, 231, 209), 255, 2, 160)
    d = ImageDraw.Draw(lay, "RGBA")
    for _ in range(300):
        x = rng.randrange(W)
        y = rng.uniform(float(ys4[x]) + 6, H - 4)
        s = rng.uniform(22, 34)
        for off in (-W, 0, W):
            tuft(d, x + off, y, s, rng)
    for _ in range(60):
        x = rng.randrange(W)
        y = rng.uniform(float(ys4[x]) + 14, H - 8)
        for off in (-W, 0, W):
            flower(d, x + off, y, rng.uniform(24, 34), rng)
    pano = Image.alpha_composite(pano, lay)

    # birds
    d = ImageDraw.Draw(pano, "RGBA")
    for _ in range(16):
        bx = rng.randrange(W)
        by = rng.uniform(40, 120)
        s = rng.uniform(7, 13)
        for off in (-W, 0, W):
            x = bx + off
            d.line([(x - s, by), (x, by + s * 0.55), (x + s, by)], fill=SEPIA + (130,), width=2, joint="curve")

    outp = os.path.join(OUT, "hills_panorama.png")
    pano.save(outp, optimize=True)
    print("wrote", outp, pano.size)


# ----------------------------------------------------------------------------
# UI paper strip + icon
# ----------------------------------------------------------------------------

def make_ui_strip():
    W, H = 800, 140
    rng = random.Random(31)
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img, "RGBA")

    def torn_edge(y0, direction):
        pts = []
        x = 0
        y = y0
        while x < W:
            pts.append((x, y))
            x += rng.uniform(7, 18)
            y += rng.uniform(-5, 5) * direction
            y = max(3, min(H - 3, y))
        pts.append((W, y))
        return pts

    top = torn_edge(rng.uniform(13, 18), 1)
    bot = torn_edge(rng.uniform(H - 18, H - 13), 1)
    poly = top + bot[::-1]

    # soft drop shadow first
    sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(sh).polygon([(x, y + 5) for x, y in poly], fill=(40, 30, 20, 90))
    sh = sh.filter(ImageFilter.GaussianBlur(5))
    img = Image.alpha_composite(img, sh)
    d = ImageDraw.Draw(img, "RGBA")

    d.polygon(poly, fill=(247, 240, 224, 255))
    # subtle crumple facets
    for _ in range(6):
        x0 = rng.uniform(0, W)
        w = rng.uniform(120, 320)
        d.polygon([(x0, 30), (x0 + w, 22), (x0 + w + 40, H - 30), (x0 - 20, H - 26)],
                  fill=(rng.choice([(255, 252, 242), (232, 222, 202)]) + (rng.randint(10, 26),)))
    # torn edge pencil outlines
    sketch_line(d, top, SEPIA, width=3, passes=2, amp=1.2, alpha=165, seg=14, rng=rng)
    sketch_line(d, bot, SEPIA, width=3, passes=2, amp=1.2, alpha=165, seg=14, rng=rng)
    # tiny staple / tape hint
    d.rectangle([26, 10, 74, 30], fill=(230, 214, 170, 160), outline=SEPIA + (110,))

    outp = os.path.join(OUT, "ui_strip.png")
    img.save(outp, optimize=True)
    print("wrote", outp, img.size)


def make_icon():
    S = 256
    rng = random.Random(41)
    img = Image.new("RGBA", (S, S), CREAM + (255,))
    d = ImageDraw.Draw(img, "RGBA")
    # torn scrap
    top = [(0, rng.uniform(14, 26))]
    x = 0
    y = top[0][1]
    while x < S:
        x += rng.uniform(10, 22)
        y = max(6, min(40, y + rng.uniform(-6, 6)))
        top.append((min(x, S), y))
    bot = [(x, S - y) for x, y in top]
    poly = top + bot[::-1]
    d.polygon(poly, fill=(248, 241, 226, 255))
    sketch_line(d, top, SEPIA, width=3, passes=2, amp=1.2, alpha=160, seg=14, rng=rng)
    sketch_line(d, bot, SEPIA, width=3, passes=2, amp=1.2, alpha=160, seg=14, rng=rng)

    sun_path = os.path.join(ROOT, "project", "assets", "sprites", "prop_sun.png")
    if os.path.exists(sun_path):
        sun = Image.open(sun_path).convert("RGBA")
        sun.thumbnail((200, 200), Image.LANCZOS)
        img.alpha_composite(sun, ((S - sun.width) // 2, (S - sun.height) // 2 - 2))
    outp = os.path.join(ROOT, "project", "icon.png")
    img.save(outp, optimize=True)
    print("wrote", outp, img.size)


def main():
    os.makedirs(OUT, exist_ok=True)
    make_ground()
    make_panorama()
    make_ui_strip()
    make_icon()


if __name__ == "__main__":
    main()

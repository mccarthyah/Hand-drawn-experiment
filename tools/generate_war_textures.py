#!/usr/bin/env python3
"""Hand-drawn textures for TRENCH PAINT (the WW1 paintball gallery).

Outputs:
  project/assets/textures/trench_ground.png   2048x2048  churned no-man's-land paper:
                                                          duckboard tracks, shell craters,
                                                          wire marks, dry grass, poppies
  project/assets/textures/war_panorama.png    4096x512   tileable shattered-treeline panorama
                                                          (wraps around the sky cylinder)
  project/assets/sprites/splat_a.png          256x256    paint splats (white; tinted at runtime)
  project/assets/sprites/splat_b.png          256x256
  project/assets/sprites/splat_c.png          256x256
  project/assets/sprites/splat_dot.png         64x64     the paintball itself

The ground uses the same world->uv mapping as scripts/paintball.gd:
  u = (x + 40) / 80 ; v = (z + 40) / 80
so a prop placed at world (x, z) stands on the matching drawn feature.
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX_OUT = os.path.join(ROOT, "project", "assets", "textures")
SPR_OUT = os.path.join(ROOT, "project", "assets", "sprites")

SEPIA = (84, 66, 48)
INK = (62, 50, 38)
MUD = (132, 112, 84)
MUD_DARK = (104, 86, 62)
DUCK = (196, 168, 124)
DUCK_EDGE = (92, 70, 46)
CREAM = (226, 214, 188)          # churned khaki paper (darker than the valley sheet)
POPPY = (196, 62, 48)

WORLD = 80.0


# ----------------------------------------------------------------------------
# small drawing helpers (hand-drawn wobble, sketch strokes)
# ----------------------------------------------------------------------------

def cr(p0, p1, p2, p3, u):
    u2 = u * u
    u3 = u2 * u
    out = []
    for a, b, c, d in zip(p0, p1, p2, p3):
        out.append(0.5 * ((2.0 * b) + (-a + c) * u + (2.0 * a - 5.0 * b + 4.0 * c - d) * u2
                          + (-a + 3.0 * b - 3.0 * c + d) * u3))
    return tuple(out)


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
        out.append(((1 - u) ** 2 * p0[0] + 2 * (1 - u) * u * p1[0] + u * u * p2[0],
                    (1 - u) ** 2 * p0[1] + 2 * (1 - u) * u * p1[1] + u * u * p2[1]))
    return out


def dry_tuft(dr, x, y, s, rng):
    cols = [(150, 142, 96), (166, 152, 104), (138, 132, 88), (120, 118, 80)]
    col = rng.choice(cols)
    for _ in range(rng.randint(3, 6)):
        ang = rng.uniform(-0.8, 0.8)
        length = s * rng.uniform(0.6, 1.25)
        bx = x + rng.uniform(-0.16, 0.16) * s
        by = y
        c = (bx + ang * length * 0.22, by - length * 0.55)
        e = (bx + ang * length, by - length * rng.uniform(0.85, 1.15))
        pts = quad_pts((bx, by), c, e)
        dr.line(pts, fill=col + (rng.randint(130, 205),), width=max(2, int(s * 0.055)), joint="curve")


def poppy(dr, x, y, s, rng):
    h = s * rng.uniform(0.9, 1.4)
    dr.line([(x, y), (x + rng.uniform(-3, 3), y - h)], fill=(108, 116, 72, 190), width=2)
    cx, cy = x, y - h
    r = s * 0.16
    for k in range(4):
        a = k * (math.pi / 2) + rng.uniform(0, 1)
        px, py = cx + math.cos(a) * r * 0.8, cy + math.sin(a) * r * 0.8
        dr.ellipse([px - r, py - r, px + r, py + r], fill=POPPY + (rng.randint(215, 245),))
    dr.ellipse([cx - r * 0.3, cy - r * 0.3, cx + r * 0.3, cy + r * 0.3], fill=(46, 34, 30, 235))


def chip(dr, x, y, s, rng):
    w = s * rng.uniform(0.5, 1.2)
    h = w * rng.uniform(0.35, 0.7)
    ang = rng.uniform(0, math.pi)
    pts = []
    for k in range(5):
        a = ang + k * (2 * math.pi / 5)
        rr = 0.75 + rng.uniform(-0.2, 0.25)
        pts.append((x + math.cos(a) * w * rr, y + math.sin(a) * h * rr))
    dr.polygon(pts, fill=(198, 184, 156, 170))
    dr.line(pts + [pts[0]], fill=SEPIA + (140,), width=2, joint="curve")


def low_noise(size, grid, rng):
    n = rng.random((grid, grid)).astype(np.float32)
    img = Image.fromarray((n * 255).astype(np.uint8))
    img = img.resize((size, size), Image.BICUBIC)
    return np.asarray(img).astype(np.float32) / 255.0


# ----------------------------------------------------------------------------
# ground: no-man's-land
# ----------------------------------------------------------------------------

def make_ground():
    T = 2048
    rng = random.Random(1914)
    nprng = np.random.default_rng(1914)

    def w2t(x, z):
        return ((x + WORLD * 0.5) / WORLD * T, (z + WORLD * 0.5) / WORLD * T)

    def s(metres):
        """world metres -> texture pixels"""
        return metres / WORLD * T

    base = np.array(CREAM, dtype=np.float32)
    blotch = low_noise(T, 16, nprng)
    blotch2 = low_noise(T, 48, nprng)
    fine = low_noise(T, 128, nprng)
    grain = nprng.normal(0.0, 1.0, (T, T)).astype(np.float32)
    shade = (blotch - 0.5) * 26.0 + (blotch2 - 0.5) * 14.0 + (fine - 0.5) * 10.0 + grain * 2.6
    arr = np.clip(base[None, None, :] + shade[..., None], 0, 255).astype(np.uint8)
    # Keep the sheet as RGB: ImageDraw only alpha-blends RGBA fills when the
    # target image has no alpha channel of its own.
    img = Image.fromarray(arr, "RGB")
    dr = ImageDraw.Draw(img, "RGBA")

    # paper fibres
    for _ in range(4200):
        x, y = rng.uniform(0, T), rng.uniform(0, T)
        a = rng.uniform(0, math.pi)
        ln = rng.uniform(5, 20)
        col = rng.choice([(208, 194, 168), (238, 228, 206), (192, 176, 148)])
        dr.line([(x, y), (x + math.cos(a) * ln, y + math.sin(a) * ln)], fill=col + (70,), width=1)

    # damp mud patches (soft dark washes)
    mud = Image.new("RGBA", (T, T), (0, 0, 0, 0))
    md = ImageDraw.Draw(mud, "RGBA")
    for _ in range(60):
        cx, cy = rng.uniform(0, T), rng.uniform(0, T)
        rx, ry = rng.uniform(60, 260), rng.uniform(40, 170)
        md.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=MUD_DARK + (rng.randint(26, 54),))
    mud = mud.filter(ImageFilter.GaussianBlur(26))
    img = Image.alpha_composite(img.convert("RGBA"), mud).convert("RGB")
    dr = ImageDraw.Draw(img, "RGBA")

    # ---- duckboard tracks ---------------------------------------------------
    def slat(cx, cz, half_w, half_d, along_x):
        """one plank, world coords (metres)"""
        jitter = rng.uniform(-0.03, 0.03)
        pts = []
        corners = [(-half_w, -half_d), (half_w, -half_d), (half_w, half_d), (-half_w, half_d)]
        for k, (ox, oz) in enumerate(corners):
            px, py = w2t(cx + ox + rng.uniform(-0.03, 0.03) + jitter * (k % 2),
                         cz + oz + rng.uniform(-0.03, 0.03))
            pts.append((px, py))
        dr.polygon(pts, fill=DUCK + (rng.randint(225, 252),))
        shade_c = (150, 120, 80, rng.randint(70, 110))
        if along_x:
            dr.line([pts[3], pts[0]], fill=shade_c, width=max(2, int(s(0.05))))
        else:
            dr.line([pts[0], pts[1]], fill=shade_c, width=max(2, int(s(0.05))))
        dr.line(pts + [pts[0]], fill=DUCK_EDGE + (rng.randint(170, 215),), width=max(2, int(s(0.045))), joint="curve")

    # main track north from the trench gap (x in [-1.35, 1.35], z from 22 down to -1)
    z = 22.0
    while z > -1.0:
        slat(rng.uniform(-0.06, 0.06), z, 1.32, 0.21, False)
        z -= 0.40
    # trench walkway along x (z in [11.55, 13.15], x from -21 to 21)
    x = -21.0
    while x < 21.0:
        slat(x, 12.35 + rng.uniform(-0.05, 0.05), 0.20, 0.80, True)
        x += 0.42
    # side tracks to the two dugouts
    for bx in (-17.2, 17.2):
        z = 12.3
        while z > 10.3:
            slat(bx + rng.uniform(-0.1, 0.1), z, 0.62, 0.18, False)
            z -= 0.40

    # ---- shell craters -------------------------------------------------------
    craters = [(-8.0, -14.0, 2.6), (7.0, -16.0, 3.0), (0.5, -21.5, 2.2), (-16.0, -22.0, 2.8),
               (15.0, -27.0, 2.4), (-24.0, -12.0, 2.0), (24.0, -14.0, 2.6), (-3.5, -9.0, 1.6),
               (11.0, -8.0, 1.8), (-13.0, -3.0, 1.5), (4.0, -3.0, 1.7), (20.0, 4.0, 2.2),
               (-22.0, 3.0, 2.0), (13.0, 17.5, 1.8), (-11.0, 20.0, 2.0), (25.0, 22.0, 1.6),
               (-27.0, -24.0, 2.2), (3.0, -31.0, 2.4), (-11.0, 28.0, 1.7), (28.0, -2.0, 1.9)]
    for (cx, cz, r) in craters:
        px, py = w2t(cx, cz)
        rx, ry = s(r) * rng.uniform(0.95, 1.15), s(r) * rng.uniform(0.72, 0.95)
        # outer sloped rim wash
        dr.ellipse([px - rx, py - ry, px + rx, py + ry], fill=(168, 148, 116, 92))
        # inner bowl
        dr.ellipse([px - rx * 0.72, py - ry * 0.72, px + rx * 0.72, py + ry * 0.72], fill=MUD + (108,))
        dr.ellipse([px - rx * 0.40, py - ry * 0.40 + ry * 0.12, px + rx * 0.40, py + ry * 0.40 + ry * 0.12],
                   fill=MUD_DARK + (140,))
        # rim sketch rings (two passes)
        for k in range(2):
            pts = []
            n = 28
            for i in range(n + 1):
                a = i / n * 2 * math.pi
                rr = 1.0 + rng.uniform(-0.06, 0.06)
                pts.append((px + math.cos(a) * rx * (1.0 - 0.18 * k) * rr,
                            py + math.sin(a) * ry * (1.0 - 0.18 * k) * rr))
            sketch_line(dr, pts, SEPIA, width=3, passes=1, amp=2.2, alpha=120 - 30 * k, seg=26, rng=rng)
        # radial hatch ticks down the inner wall
        for _ in range(rng.randint(7, 12)):
            a = rng.uniform(0, 2 * math.pi)
            r0 = rng.uniform(0.42, 0.62)
            r1 = r0 + rng.uniform(0.16, 0.3)
            dr.line([(px + math.cos(a) * rx * r0, py + math.sin(a) * ry * r0),
                     (px + math.cos(a) * rx * r1, py + math.sin(a) * ry * r1)],
                    fill=SEPIA + (rng.randint(70, 120),), width=2)

    # ---- shadow wash under the parapet and dugouts ---------------------------
    for (x0, x1) in [(-11.9, -1.7), (1.7, 11.9)]:
        a = w2t(x0, 10.1)
        b = w2t(x1, 11.7)
        dr.rectangle([a[0], a[1], b[0], b[1]], fill=(110, 90, 64, 60))
    for bx in (-17.2, 17.2):
        a = w2t(bx - 2.6, 10.05)
        b = w2t(bx + 2.6, 11.85)
        dr.rectangle([a[0], a[1], b[0], b[1]], fill=(96, 78, 56, 70))
    # a soft dark furrow along the whole trench floor
    a = w2t(-26.0, 11.1)
    b = w2t(26.0, 13.7)
    dr.rectangle([a[0], a[1], b[0], b[1]], fill=(120, 100, 72, 30))

    # ---- barbed-wire ground marks -------------------------------------------
    def wire_marks(x0, x1, z, rng):
        n = int((x1 - x0) / 0.55)
        pts = []
        for i in range(n + 1):
            xx = x0 + (x1 - x0) * i / n
            pts.append(w2t(xx, z + 0.18 * math.sin(i * 1.7 + rng.uniform(0, 0.6))))
        sketch_line(dr, pts, SEPIA, width=2, passes=2, amp=3.0, alpha=90, seg=20, rng=rng)
        for i in range(0, n + 1, 4):
            xx = x0 + (x1 - x0) * i / n
            p = w2t(xx, z)
            d = s(0.16)
            dr.line([(p[0] - d, p[1] - d), (p[0] + d, p[1] + d)], fill=SEPIA + (120,), width=2)
            dr.line([(p[0] - d, p[1] + d), (p[0] + d, p[1] - d)], fill=SEPIA + (120,), width=2)

    wire_marks(-16.0, -6.6, 5.5, rng)
    wire_marks(6.6, 16.0, 5.5, rng)
    wire_marks(-20.0, -9.4, -8.0, rng)
    wire_marks(9.4, 20.0, -8.0, rng)

    # ---- scorched marks -----------------------------------------------------
    for _ in range(14):
        cx, cz = rng.uniform(-36, 36), rng.uniform(-36, 36)
        px, py = w2t(cx, cz)
        rr = s(rng.uniform(0.7, 1.8))
        dr.ellipse([px - rr, py - rr * 0.7, px + rr, py + rr * 0.7], fill=(92, 78, 60, rng.randint(20, 36)))

    # ---- dry grass, poppies, chips -----------------------------------------
    for _ in range(190):
        cx, cz = rng.uniform(-39, 39), rng.uniform(-38, 39)
        px, py = w2t(cx, cz)
        s_px = s(0.55) + rng.uniform(-4, 6)
        dry_tuft(dr, px, py, s_px, rng)
    for _ in range(56):
        cx, cz = rng.uniform(-39, 39), rng.uniform(-38, 39)
        px, py = w2t(cx, cz)
        poppy(dr, px, py, s(0.75) + rng.uniform(-4, 6), rng)
    for _ in range(160):
        cx, cz = rng.uniform(-39, 39), rng.uniform(-38, 39)
        px, py = w2t(cx, cz)
        chip(dr, px, py, s(0.3) + rng.uniform(-2, 3), rng)

    # faint grid of pencil cross-bracing scribbles to break the flatness
    for _ in range(34):
        cx, cy = rng.uniform(0, T), rng.uniform(0, T)
        r = rng.uniform(140, 380)
        a0 = rng.uniform(0, math.pi)
        pts = [(cx + math.cos(a0 + k * 0.14) * r * (1 - k * 0.06), cy + math.sin(a0 + k * 0.14) * r * 0.5) for k in range(8)]
        sketch_line(dr, pts, SEPIA, width=3, passes=1, amp=3.0, alpha=26, seg=40, rng=rng)

    outp = os.path.join(TEX_OUT, "trench_ground.png")
    img.save(outp, optimize=True)
    print("wrote", outp, img.size)


# ----------------------------------------------------------------------------
# panorama: shattered treeline, ruin, smoke
# ----------------------------------------------------------------------------

def make_panorama():
    W, H = 4096, 512
    rng = random.Random(1917)
    xs = np.arange(W, dtype=np.float32)
    ys_grid = np.arange(H, dtype=np.float32)[:, None]
    pano = Image.new("RGBA", (W, H), (0, 0, 0, 0))

    def curve(base, comps):
        y = np.full(W, base, np.float32)
        for k, a, ph in comps:
            y += a * np.sin(2 * np.pi * k * xs / W + ph)
        return y

    def layer(base, comps, fill_rgb, fill_a, outline_w, outline_a, hatch_a=0.0, hatch_depth=150, hatch_step=11):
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
            for x0 in range(-H, W + H, hatch_step):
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

    def broken_tree(d, cx, base_y, h, rng, col=(150, 138, 112)):
        """a shattered WW1 trunk silhouette: jagged top, a couple of stubs"""
        w = max(2.0, h * 0.085)
        lean = rng.uniform(-0.12, 0.12) * h
        top_y = base_y - h
        tx = cx + lean
        # trunk body
        d.polygon([(cx - w, base_y), (cx + w, base_y), (tx + w * 0.45, top_y + h * 0.18),
                   (tx, top_y), (tx - w * 0.5, top_y + h * 0.2)], fill=col + (242,))
        # jagged splinter at the top
        for k in range(rng.randint(2, 4)):
            sx = tx + rng.uniform(-w * 0.7, w * 0.7)
            sh = h * rng.uniform(0.06, 0.16)
            d.line([(sx, top_y + h * 0.2), (sx + rng.uniform(-w, w), top_y - sh)], fill=col + (242,),
                   width=max(2, int(w * 0.5)))
        # broken side branches
        for k in range(rng.randint(1, 3)):
            by = base_y - h * rng.uniform(0.35, 0.8)
            bx = cx + lean * (base_y - by) / h
            bl = h * rng.uniform(0.12, 0.3)
            dirx = rng.choice([-1, 1])
            d.line([(bx, by), (bx + dirx * bl, by - bl * rng.uniform(0.3, 0.7))], fill=col + (235,),
                   width=max(2, int(w * 0.55)))
            # twig at the end
            d.line([(bx + dirx * bl, by - bl * 0.45),
                    (bx + dirx * bl * 1.15, by - bl * rng.uniform(0.65, 0.95))],
                   fill=col + (225,), width=2)
        # ink edge
        d.line([(cx - w, base_y), (cx + w, base_y)], fill=SEPIA + (200,), width=2)

    def smoke_plume(d, cx, base_y, h, rng, alpha=110):
        """a curling pencil smoke column"""
        x = cx
        y = base_y
        w = h * 0.10
        pts_l, pts_r = [], []
        n = 14
        for i in range(n + 1):
            u = i / n
            drift = h * 0.35 * u * u * (1 if cx < W * 0.5 else -1)
            cx_i = x + drift + rng.uniform(-1, 1) * w * (0.4 + u)
            cy_i = y - h * u
            ww = w * (0.5 + 1.6 * u)
            pts_l.append((cx_i - ww, cy_i))
            pts_r.append((cx_i + ww, cy_i))
        d.polygon(pts_l + pts_r[::-1], fill=(196, 190, 176, alpha))
        for i in range(0, n, 2):
            d.line([pts_l[i], pts_r[i]], fill=SEPIA + (28,), width=2)

    # ---- farthest ridge (pale grey-olive) ----
    lay, ys0 = layer(112, [(1, 16, 0.4), (3, 13, 1.9), (7, 6, 0.7)], (224, 220, 202), 205, 1, 95)
    pano = Image.alpha_composite(pano, lay)

    # ---- far ridge with a ruined farm and a church spire ----
    lay, ys1 = layer(156, [(2, 24, 0.3), (5, 10, 1.1), (11, 4, 2.2)], (212, 208, 186), 232, 2, 130)
    d = ImageDraw.Draw(lay, "RGBA")
    for _ in range(5):
        bx = rng.randrange(W)
        by = float(ys1[bx]) + 4
        # ruined gable
        w = rng.uniform(26, 54)
        h = rng.uniform(18, 40)
        d.polygon([(bx - w, by), (bx - w, by - h * 0.6), (bx - w * 0.25, by - h),
                   (bx + w * 0.15, by - h * 0.55), (bx + w, by - h * 0.72), (bx + w, by)],
                  fill=(176, 166, 140, 240))
        d.line([(bx - w, by), (bx - w, by - h * 0.6), (bx - w * 0.25, by - h),
                (bx + w * 0.15, by - h * 0.55), (bx + w, by - h * 0.72), (bx + w, by)],
               fill=SEPIA + (190,), width=2, joint="curve")
        # broken roof beam sticking out
        d.line([(bx - w * 0.2, by - h * 0.9), (bx + w * 0.3, by - h * 1.25)], fill=SEPIA + (190,), width=2)
    for _ in range(2):
        bx = rng.randrange(W)
        by = float(ys1[bx]) + 4
        h = rng.uniform(52, 78)
        d.polygon([(bx - 7, by), (bx - 7, by - h * 0.55), (bx, by - h), (bx + 7, by - h * 0.55), (bx + 7, by)],
                  fill=(170, 160, 134, 240))
        d.line([(bx - 7, by), (bx - 7, by - h * 0.55), (bx, by - h), (bx + 7, by - h * 0.55), (bx + 7, by)],
               fill=SEPIA + (190,), width=2, joint="curve")
    pano = Image.alpha_composite(pano, lay)

    # ---- mid shattered treeline with smoke ----
    lay, ys2 = layer(238, [(3, 38, 1.0), (7, 13, 0.4), (13, 5, 2.0)], (198, 194, 162), 248, 2, 175, hatch_a=0.18)
    d = ImageDraw.Draw(lay, "RGBA")
    for _ in range(46):
        x = rng.randrange(W)
        y = float(ys2[x]) + rng.uniform(3, 16)
        h = rng.uniform(34, 96)
        for off in (-W, 0, W):
            broken_tree(d, x + off, y, h, rng, col=(158, 148, 120))
    pano = Image.alpha_composite(pano, lay)

    # smoke plumes rising from behind the treeline (drawn before near bank so
    # the bank overlaps their feet)
    smoke = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(smoke, "RGBA")
    for k in range(5):
        bx = int(W * (0.08 + 0.2 * k) + rng.uniform(-90, 90)) % W
        by = float(ys2[bx % W]) + 8
        for off in (-W, 0, W):
            smoke_plume(sd, bx + off, by, rng.uniform(150, 230), rng)
    smoke = smoke.filter(ImageFilter.GaussianBlur(1.2))
    pano = Image.alpha_composite(pano, smoke)

    # ---- near bank with wire posts ----
    lay, ys3 = layer(330, [(4, 30, 2.3), (9, 11, 0.2), (17, 4, 1.3)], (184, 172, 140), 250, 3, 195, hatch_a=0.22)
    d = ImageDraw.Draw(lay, "RGBA")
    # wire posts and a sagging line of wire coils along the bank
    prev = None
    for _ in range(120):
        x = rng.randrange(W)
        y = float(ys3[x]) + rng.uniform(2, 26)
        ph = rng.uniform(16, 30)
        for off in (-W, 0, W):
            px = x + off
            d.line([(px, y), (px + rng.uniform(-2, 2), y - ph)], fill=(112, 88, 60, 235), width=3)
            d.line([(px - 5, y - ph * 0.72), (px + 5, y - ph * 0.78)], fill=(112, 88, 60, 220), width=2)
            if prev is not None:
                pts = []
                for i in range(13):
                    u = i / 12
                    xx = px + (prev[0] - px) * u
                    b0 = y * (1 - u) + prev[1] * u
                    pts.append((xx, b0 - ph * 0.55 + math.sin(u * math.pi * 4) * 5))
                d.line(pts, fill=SEPIA + (120,), width=2, joint="curve")
            prev = (px, y)
    pano = Image.alpha_composite(pano, lay)

    # ---- foreground strip (opaque, matches the ground sheet tone) ----
    lay, ys4 = layer(424, [(6, 6, 0.5), (14, 3, 1.2)], (222, 210, 184), 255, 2, 160)
    d = ImageDraw.Draw(lay, "RGBA")
    for _ in range(260):
        x = rng.randrange(W)
        y = rng.uniform(float(ys4[x]) + 6, H - 4)
        s_px = rng.uniform(16, 30)
        for off in (-W, 0, W):
            dry_tuft(d, x + off, y, s_px, rng)
    for _ in range(40):
        x = rng.randrange(W)
        y = rng.uniform(float(ys4[x]) + 12, H - 8)
        for off in (-W, 0, W):
            poppy(d, x + off, y, rng.uniform(18, 28), rng)
    # a few crater rims along the foreground
    for _ in range(14):
        x = rng.randrange(W)
        y = rng.uniform(float(ys4[x]) + 30, H - 20)
        rx, ry = rng.uniform(30, 70), rng.uniform(8, 16)
        for off in (-W, 0, W):
            cx = x + off
            d.ellipse([cx - rx, y - ry, cx + rx, y + ry], fill=(146, 128, 100, 90))
            d.ellipse([cx - rx * 0.6, y - ry * 0.5, cx + rx * 0.6, y + ry * 0.6], fill=(112, 94, 70, 110))
    pano = Image.alpha_composite(pano, lay)

    # smoke birds? no: a few crows gliding over the ridge
    d = ImageDraw.Draw(pano, "RGBA")
    for _ in range(14):
        bx = rng.randrange(W)
        by = rng.uniform(40, 130)
        sz = rng.uniform(6, 12)
        for off in (-W, 0, W):
            x = bx + off
            d.line([(x - sz, by), (x, by + sz * 0.5), (x + sz, by)], fill=SEPIA + (140,), width=2, joint="curve")

    outp = os.path.join(TEX_OUT, "war_panorama.png")
    pano.save(outp, optimize=True)
    print("wrote", outp, pano.size)


# ----------------------------------------------------------------------------
# paint splats (white; tinted by modulate at runtime)
# ----------------------------------------------------------------------------

def make_splats():
    rng = random.Random(77)
    for idx, name in enumerate(["splat_a", "splat_b", "splat_c"]):
        S = 256
        img = Image.new("RGBA", (S, S), (255, 255, 255, 0))
        d = ImageDraw.Draw(img, "RGBA")
        cx, cy = S / 2, S / 2

        def blob(ccx, ccy, r, irregular=0.35, fill=(255, 255, 255, 235)):
            pts = []
            n = 26
            ph1, ph2 = rng.uniform(0, 6.28), rng.uniform(0, 6.28)
            for i in range(n):
                a = i / n * 2 * math.pi
                rr = r * (1.0 + irregular * (0.6 * math.sin(3 * a + ph1) + 0.4 * math.sin(5 * a + ph2)))
                pts.append((ccx + math.cos(a) * rr, ccy + math.sin(a) * rr))
            d.polygon(pts, fill=fill)

        # main blob + lobes
        blob(cx, cy, S * 0.26, 0.32)
        for _ in range(rng.randint(5, 8)):
            a = rng.uniform(0, 2 * math.pi)
            dist = S * rng.uniform(0.16, 0.30)
            rr = S * rng.uniform(0.05, 0.13)
            blob(cx + math.cos(a) * dist, cy + math.sin(a) * dist, rr, 0.3, fill=(255, 255, 255, 225))
        # satellite droplets
        for _ in range(rng.randint(10, 16)):
            a = rng.uniform(0, 2 * math.pi)
            dist = S * rng.uniform(0.26, 0.46)
            rr = S * rng.uniform(0.012, 0.045)
            px, py = cx + math.cos(a) * dist, cy + math.sin(a) * dist
            d.ellipse([px - rr, py - rr, px + rr, py + rr], fill=(255, 255, 255, 235))
            if rng.random() < 0.5:
                d.line([(cx + math.cos(a) * dist * 0.5, cy + math.sin(a) * dist * 0.5), (px, py)],
                       fill=(255, 255, 255, 150), width=max(2, int(rr * 0.8)))
        outp = os.path.join(SPR_OUT, name + ".png")
        img = img.filter(ImageFilter.GaussianBlur(0.6))
        img.save(outp, optimize=True)
        print("wrote", outp, img.size)

    # the paintball itself: a soft round dot
    S = 64
    img = Image.new("RGBA", (S, S), (255, 255, 255, 0))
    d = ImageDraw.Draw(img, "RGBA")
    d.ellipse([4, 4, S - 4, S - 4], fill=(255, 255, 255, 255))
    d.ellipse([16, 12, 34, 28], fill=(255, 255, 255, 255))
    # highlight as a slightly brighter core is invisible on white; keep it solid
    outp = os.path.join(SPR_OUT, "splat_dot.png")
    img.save(outp, optimize=True)
    print("wrote", outp, img.size)


def main():
    os.makedirs(TEX_OUT, exist_ok=True)
    os.makedirs(SPR_OUT, exist_ok=True)
    make_ground()
    make_panorama()
    make_splats()


if __name__ == "__main__":
    main()

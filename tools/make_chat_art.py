#!/usr/bin/env python3
"""The chat window's own art (Guide/art/*.blp), drawn here from scratch.

frame   128x128, nine-slice with 40 px corners: dark stone, a double gold line
        and a small leaf in each corner
bubble  32x32, nine-slice with 12 px corners: a white rounded box, tinted in Lua
line    32x32, the same box as an outline only
dot, close, gear   32x32 white glyphs, tinted in Lua

Run with a Python that has numpy and Pillow (the monitor's venv)."""
import math
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(__file__))
import blp  # noqa: E402

OUT = os.path.join(os.path.dirname(__file__), "..", "Guide", "art")
S = 8
GOLD, PALE, STONE = (201, 161, 74), (232, 202, 126), (20, 22, 28)


def down(img, size):
    # premultiplied, so edges do not darken
    import numpy as np
    a = np.asarray(img, float)
    al = a[..., 3:] / 255
    pre = np.concatenate([a[..., :3] * al, al], -1).reshape(size, S, size, S, 4).mean((1, 3))
    rgb = np.where(pre[..., 3:] > 0, pre[..., :3] / np.maximum(pre[..., 3:], 1e-6), a[::S, ::S, :3])
    return Image.fromarray(np.concatenate([rgb, pre[..., 3:] * 255], -1).round().clip(0, 255).astype("uint8"), "RGBA")


def frame():
    n = 128
    im = Image.new("RGBA", (n * S, n * S), STONE + (0,))
    d = ImageDraw.Draw(im)
    box = lambda i, r, **k: d.rounded_rectangle((i * S, i * S, (n - i) * S - 1, (n - i) * S - 1), r * S, **k)
    box(0, 9, fill=(5, 5, 7, 255))
    box(1.2, 8, fill=GOLD + (255,))
    box(3.2, 6.5, fill=STONE + (247,))
    box(6.5, 4, fill=(120, 98, 50, 255))
    box(7.5, 3.4, fill=STONE + (247,))
    # one corner, then mirrored
    c = im.crop((0, 0, 40 * S, 40 * S))
    d = ImageDraw.Draw(c)
    leaf = []
    for t in [i / 40 for i in range(41)]:          # from the corner out along the top and back
        leaf.append((11 + 17 * t, 11 + 5.5 * math.sin(math.pi * t) * (1 - .35 * t) - 1 * t))
    leaf2 = [(y, x) for x, y in leaf]
    for shape in (leaf, leaf2):
        d.polygon([(x * S, y * S) for x, y in shape], fill=GOLD + (255,))
    d.ellipse((9.2 * S, 9.2 * S, 15.2 * S, 15.2 * S), fill=PALE + (255,))
    d.ellipse((1.5 * S, 1.5 * S, 11 * S, 11 * S), fill=GOLD + (255,))
    d.ellipse((3 * S, 3 * S, 9.5 * S, 9.5 * S), fill=STONE + (255,))
    d.ellipse((4.6 * S, 4.6 * S, 7.9 * S, 7.9 * S), fill=PALE + (255,))
    w = n * S
    for fx in (0, 1):
        for fy in (0, 1):
            q = c
            if fx: q = q.transpose(Image.FLIP_LEFT_RIGHT)
            if fy: q = q.transpose(Image.FLIP_TOP_BOTTOM)
            im.paste(q, (w - q.width if fx else 0, w - q.height if fy else 0))
    return down(im, n)


def white(draw, n=32):
    im = Image.new("RGBA", (n * S, n * S), (255, 255, 255, 0))
    draw(ImageDraw.Draw(im))
    return down(im, n)


W, NONE = (255,) * 4, (255, 255, 255, 0)


def bubble(d): d.rounded_rectangle((0, 0, 32 * S - 1, 32 * S - 1), 9 * S, fill=W)


def line(d): d.rounded_rectangle((0, 0, 32 * S - 1, 32 * S - 1), 9 * S, outline=W, width=int(1.4 * S))


def dot(d): d.ellipse((S, S, 31 * S, 31 * S), fill=W)


def close(d):
    for a, b in (((8, 8), (24, 24)), ((24, 8), (8, 24))):
        d.line((a[0] * S, a[1] * S, b[0] * S, b[1] * S), fill=W, width=int(3.4 * S))
        for x, y in (a, b):
            d.ellipse(((x - 1.7) * S, (y - 1.7) * S, (x + 1.7) * S, (y + 1.7) * S), fill=W)


def gear(d):
    for k in range(8):
        a = k * math.pi / 4
        pts = []
        for r, w in ((8, 3.3), (13, 2.3), (13, -2.3), (8, -3.3)):
            pts.append(((16 + r * math.cos(a) - w * math.sin(a)) * S, (16 + r * math.sin(a) + w * math.cos(a)) * S))
        d.polygon(pts, fill=W)
    d.ellipse((6.5 * S, 6.5 * S, 25.5 * S, 25.5 * S), fill=W)
    d.ellipse((12 * S, 12 * S, 20 * S, 20 * S), fill=NONE)


os.makedirs(OUT, exist_ok=True)
art = {"frame": frame(), **{f.__name__: white(f) for f in (bubble, line, dot, close, gear)}}
for name, im in art.items():
    blp.save_alpha(im, os.path.join(OUT, name + ".blp"))
    if len(sys.argv) > 1:
        # read back from the BLP: what the game will see
        back = Image.open(os.path.join(OUT, name + ".blp")).convert("RGBA")
        back.save(os.path.join(sys.argv[1], name + ".png"))
        print(name, back.size)

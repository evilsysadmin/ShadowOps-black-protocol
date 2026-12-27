#!/usr/bin/env python3
"""Paints the pictures that hang on the walls, as one atlas of six canvases.

Original art drawn by code: each scene is blocked in with flat shapes and then
worked over with short brush strokes that follow its forms. Run from anywhere:
    python3 tools/build_paintings.py
"""
import math
import random
from pathlib import Path

import cv2
import numpy as np

W, H = 256, 164
OUT = Path(__file__).resolve().parent.parent / "assets" / "textures" / "paintings.png"


def bgr(r, g, b):
    return (b, g, r)


def sky(top, bottom):
    ramp = np.linspace(0.0, 1.0, H)[:, None, None]
    img = np.array(bgr(*top), float)[None, None] * (1 - ramp) + np.array(bgr(*bottom), float)[None, None] * ramp
    return np.repeat(img, W, axis=1).astype(np.uint8)


def poly(img, points, tint):
    cv2.fillPoly(img, [np.array(points, np.int32)], bgr(*tint), cv2.LINE_AA)


def disc(img, x, y, r, tint, ry=None):
    cv2.ellipse(img, (int(x), int(y)), (int(r), int(ry or r)), 0, 0, 360, bgr(*tint), -1, cv2.LINE_AA)


def harbour(rng):
    img = sky((22, 34, 62), (112, 128, 150))
    disc(img, 190, 40, 17, (238, 232, 200))
    poly(img, [(0, 96), (60, 72), (130, 90), (200, 70), (256, 86), (256, 100), (0, 100)], (30, 38, 58))
    img[100:] = sky((48, 70, 96), (12, 22, 40))[:H - 100]
    for i in range(26):
        y = 104 + i * 2 + rng.randint(0, 2)
        cv2.line(img, (190 - rng.randint(4, 22), y), (190 + rng.randint(4, 22), y), bgr(220, 214, 176), 1, cv2.LINE_AA)
    for x, s in ((62, 1.0), (116, 0.7)):
        poly(img, [(x - 26 * s, 118), (x + 30 * s, 118), (x + 20 * s, 128), (x - 18 * s, 128)], (14, 14, 22))
        cv2.line(img, (x, 118), (x, int(118 - 58 * s)), bgr(16, 14, 20), 2, cv2.LINE_AA)
        poly(img, [(x + 2, 118 - 54 * s), (x + 24 * s, 110), (x + 2, 112)], (168, 146, 118))
    return img


def hills(rng):
    img = sky((84, 110, 148), (236, 172, 104))
    disc(img, 74, 70, 20, (252, 222, 150))
    poly(img, [(0, 92), (52, 62), (108, 88), (170, 54), (256, 90), (256, 164), (0, 164)], (108, 88, 104))
    poly(img, [(0, 112), (70, 86), (150, 114), (214, 92), (256, 106), (256, 164), (0, 164)], (86, 96, 62))
    poly(img, [(0, 134), (96, 112), (180, 140), (256, 126), (256, 164), (0, 164)], (150, 118, 56))
    for x, h in ((182, 66), (196, 50), (212, 40)):
        disc(img, x, 118 - h / 2, 6 + h / 16, (30, 52, 34), h / 2)
    poly(img, [(30, 118), (30, 104), (43, 95), (56, 104), (56, 118)], (206, 178, 140))
    poly(img, [(27, 105), (43, 93), (59, 105)], (138, 60, 40))
    return img


def portrait(rng):
    img = sky((44, 26, 22), (20, 14, 16))
    disc(img, 150, 60, 92, (74, 46, 32), 70)
    poly(img, [(62, 164), (80, 112), (112, 94), (144, 94), (178, 112), (196, 164)], (24, 24, 34))
    poly(img, [(112, 96), (128, 134), (144, 96)], (214, 204, 186))
    poly(img, [(124, 104), (128, 150), (133, 104)], (122, 30, 34))
    disc(img, 128, 66, 23, (188, 134, 100), 29)
    disc(img, 119, 66, 13, (130, 86, 70), 26)
    disc(img, 134, 62, 14, (210, 158, 118), 22)
    poly(img, [(104, 58), (108, 34), (132, 28), (152, 42), (152, 58), (140, 44), (114, 46)], (34, 22, 18))
    for x in (119, 138):
        disc(img, x, 62, 3, (48, 28, 22), 2)
    cv2.line(img, (129, 64), (132, 76), bgr(128, 80, 60), 2, cv2.LINE_AA)
    cv2.line(img, (121, 83), (137, 82), bgr(118, 56, 50), 2, cv2.LINE_AA)
    return img


def still_life(rng):
    img = sky((34, 44, 40), (64, 60, 44))
    poly(img, [(0, 112), (256, 108), (256, 164), (0, 164)], (108, 68, 38))
    poly(img, [(24, 112), (150, 110), (168, 164), (6, 164)], (216, 208, 188))
    poly(img, [(168, 116), (168, 56), (178, 42), (178, 20), (190, 20), (190, 42), (200, 56), (200, 116)], (28, 70, 46))
    cv2.line(img, (174, 58), (174, 110), bgr(150, 190, 150), 3, cv2.LINE_AA)
    disc(img, 92, 108, 52, (120, 86, 48), 17)
    for x, y, r, tint in ((66, 92, 16, (178, 44, 36)), (94, 86, 18, (214, 150, 40)), (120, 94, 15, (156, 36, 42)), (88, 100, 13, (190, 176, 60))):
        disc(img, x, y, r, tint)
        disc(img, x - r / 3, y - r / 3, r / 3, tuple(min(255, c + 60) for c in tint))
    disc(img, 224, 126, 13, (176, 60, 34))
    return img


def regatta(rng):
    img = sky((138, 178, 204), (222, 214, 190))
    for x, y, r in ((46, 30, 24), (70, 36, 18), (200, 26, 30), (176, 36, 16)):
        disc(img, x, y, r, (238, 232, 220), r * 0.45)
    img[104:] = sky((52, 116, 132), (14, 58, 82))[:H - 104]
    for x, y, s, tint in ((72, 118, 1.0, (236, 230, 214)), (150, 108, 0.62, (196, 66, 44)), (208, 112, 0.78, (232, 196, 92))):
        poly(img, [(x, y - 80 * s), (x, y - 6), (x + 36 * s, y - 8)], tint)
        poly(img, [(x - 4, y - 66 * s), (x - 4, y - 6), (x - 28 * s, y - 8)], (222, 220, 208))
        poly(img, [(x - 32 * s, y), (x + 40 * s, y), (x + 28 * s, y + 9 * s), (x - 22 * s, y + 9 * s)], (58, 30, 24))
        cv2.line(img, (int(x - 20 * s), int(y + 18 * s)), (int(x + 26 * s), int(y + 18 * s)), bgr(200, 214, 214), 1, cv2.LINE_AA)
    return img


def city(rng):
    img = sky((18, 20, 48), (146, 74, 78))
    for depth, (tint, base, low, high) in enumerate((((60, 40, 66), 122, 34, 76), ((30, 24, 44), 140, 30, 66), ((12, 12, 22), 164, 26, 58))):
        x = -rng.randint(0, 14)
        while x < W:
            w, h = rng.randint(18, 34), rng.randint(low, high)
            poly(img, [(x, base - h), (x + w, base - h), (x + w, H), (x, H)], tint)
            for wy in range(base - h + 6, base - 6, 9):
                for wx in range(x + 4, x + w - 4, 7):
                    if rng.random() < 0.16 + depth * 0.04:
                        cv2.rectangle(img, (wx, wy), (wx + 2, wy + 3), bgr(246, 196, 104), -1)
            x += w + rng.randint(0, 4)
    return img


def brush(img, rng):
    """Short strokes of the underpainting's own colour, laid along its edges."""
    base = cv2.GaussianBlur(img, (0, 0), 0.6)
    grey = cv2.GaussianBlur(cv2.cvtColor(img, cv2.COLOR_BGR2GRAY).astype(np.float32), (0, 0), 2.0)
    gx, gy = cv2.Sobel(grey, cv2.CV_32F, 1, 0), cv2.Sobel(grey, cv2.CV_32F, 0, 1)
    out = base.copy()
    for length, thick, count in ((11.0, 4, 1500), (6.0, 2, 2600)):
        for _ in range(count):
            x, y = rng.randrange(W), rng.randrange(H)
            strength = math.hypot(gx[y, x], gy[y, x])
            angle = math.atan2(gy[y, x], gx[y, x]) + math.pi / 2 if strength > 4.0 else rng.uniform(-0.35, 0.35)
            dx, dy = math.cos(angle) * length / 2, math.sin(angle) * length / 2
            shade = rng.uniform(0.9, 1.1)
            tint = tuple(float(min(255.0, c * shade)) for c in base[y, x])
            cv2.line(out, (int(x - dx), int(y - dy)), (int(x + dx), int(y + dy)), tint, thick, cv2.LINE_AA)
    # Where the drawing is fine, let the underpainting show through again.
    edges = cv2.GaussianBlur(cv2.Canny(img, 60, 140), (0, 0), 1.2).astype(np.float32)[..., None] / 255.0
    out = (out * (1 - 0.75 * edges) + img * (0.75 * edges)).astype(np.float32)
    # Canvas weave and old varnish.
    weave = np.random.default_rng(rng.randrange(1 << 30)).normal(0.0, 3.0, (H, W)).astype(np.float32)
    weave = cv2.GaussianBlur(weave, (0, 0), 0.5)[..., None]
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    vignette = 1.0 - 0.28 * (((xx / W - 0.5) * 2) ** 2 + ((yy / H - 0.5) * 2) ** 2) / 2
    return np.clip((out + weave) * vignette[..., None], 0, 255).astype(np.uint8)


def main():
    rng = random.Random(1961)
    canvases = [brush(scene(rng), rng) for scene in (harbour, hills, portrait, still_life, regatta, city)]
    atlas = np.vstack([np.hstack(canvases[:3]), np.hstack(canvases[3:])])
    OUT.parent.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(OUT), atlas, [cv2.IMWRITE_PNG_COMPRESSION, 9])
    print(OUT, atlas.shape, OUT.stat().st_size)


if __name__ == "__main__":
    main()

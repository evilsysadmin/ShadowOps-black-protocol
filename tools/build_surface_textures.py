#!/usr/bin/env python3
"""Generates the tileable surface textures in assets/textures/ (256 px, RGBA).

RGB is a near-neutral albedo pattern (the palette colour tints it in the engine);
A is a height map, from which the engine derives the normal map at load. One file
per surface keeps the budget small: edit a recipe below, rerun, reimport.

    python3 tools/build_surface_textures.py [name ...]
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, zoom

SIZE = 256
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures")


def rng(name, salt=0):
    return np.random.default_rng(abs(hash(("bp", name, salt))) % (2**32) if False else sum(ord(c) * (i + 7) for i, c in enumerate(name)) + salt)


def noise(r, cells_x, cells_y=None):
    """Tileable value noise with smooth interpolation, 0..1."""
    cells_y = cells_y or cells_x
    grid = r.random((cells_y, cells_x))
    # grid_mode treats each cell as a sample, so the wrap is exact: the tile is seamless
    big = zoom(grid, (SIZE / cells_y, SIZE / cells_x), order=3, mode="grid-wrap", grid_mode=True)
    return (big - big.min()) / max(1e-6, big.max() - big.min())


def fbm(r, base, octaves=4, stretch=(1, 1)):
    total = np.zeros((SIZE, SIZE))
    amp, norm = 1.0, 0.0
    for o in range(octaves):
        total += amp * noise(r, max(2, int(base * stretch[0]) * 2 ** o), max(2, int(base * stretch[1]) * 2 ** o))
        norm += amp
        amp *= 0.5
    total /= norm
    return (total - total.min()) / max(1e-6, total.max() - total.min())


def speckle(r, sigma=0.6):
    return gaussian_filter(r.random((SIZE, SIZE)), sigma, mode="wrap")


def grid_lines(count_x, count_y, width, offset_rows=False):
    """1 inside a joint, 0 inside a cell. Optionally a running bond."""
    y, x = (np.mgrid[0:SIZE, 0:SIZE] + 0.5) / SIZE
    row = np.floor(y * count_y)
    cell_h = 1.0 / count_y
    xs = x * count_x + (0.5 * (row % 2) if offset_rows else 0.0)
    fx = xs - np.floor(xs)
    fy = (y / cell_h) - row
    jx = np.minimum(fx, 1 - fx) * (1.0 / count_x) * SIZE
    jy = np.minimum(fy, 1 - fy) * cell_h * SIZE
    edge = np.minimum(jx, jy)
    return np.clip(1.0 - edge / width, 0.0, 1.0), xs, row


def cell_ids(count_x, count_y, offset_rows=False):
    y, x = (np.mgrid[0:SIZE, 0:SIZE] + 0.5) / SIZE
    row = np.floor(y * count_y)
    xs = x * count_x + (0.5 * (row % 2) if offset_rows else 0.0)
    col = np.floor(xs) % count_x
    return (row * 31 + col * 17).astype(int)


def per_cell(r, ids, spread):
    table = r.random(ids.max() + 1) * spread
    return table[ids]


def pack(albedo, height, name):
    a = np.clip(albedo, 0.0, 1.0)
    h = np.clip(height, 0.0, 1.0)
    rgba = np.stack([a, a, a, h], axis=-1)
    Image.fromarray((rgba * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".png"))


# --- recipes ---------------------------------------------------------------

def wood_planks(name):
    """Floorboards / panelling: long grain, plank joints, per-plank tone."""
    r = rng(name)
    planks = 4
    ids = cell_ids(planks, 1)
    tone = 0.80 + per_cell(r, ids, 0.18)
    y, x = (np.mgrid[0:SIZE, 0:SIZE] + 0.5) / SIZE
    warp = fbm(r, 3, 2) * 0.35
    grain = np.sin((x * planks * 13.0 + warp * 7.0 + noise(r, 4) * 3.0) * np.pi) * 0.5 + 0.5
    grain = 0.55 * grain + 0.45 * fbm(r, 2, 4, stretch=(6, 1))
    pores = speckle(r, 0.5)
    joint, _, _ = grid_lines(planks, 1, 1.6)
    # boards run the length of the tile, with an end butt at a different height per plank
    cut = np.zeros((SIZE, SIZE))
    for p in range(0):
        at = int(r.random() * SIZE)
        x0, x1 = int(p * SIZE / planks), int((p + 1) * SIZE / planks)
        cut[max(0, at - 1):at + 1, x0:x1] = 1.0
    albedo = tone * (0.62 + 0.38 * grain) * (0.94 + 0.08 * pores)
    albedo = albedo * (1.0 - 0.55 * np.maximum(joint, cut))
    height = 0.55 + 0.25 * grain - 0.55 * np.maximum(joint, cut)
    pack(albedo * 1.12, height, name)


def brick(name):
    r = rng(name)
    cx, cy = 4, 12
    mortar, xs, row = grid_lines(cx, cy, 1.5, offset_rows=True)
    ids = cell_ids(cx, cy, offset_rows=True)
    tone = 0.62 + per_cell(r, ids, 0.40)
    fine = fbm(r, 8, 3)
    pits = speckle(r, 0.7)
    brick_face = tone * (0.80 + 0.30 * fine) * (0.92 + 0.12 * pits)
    albedo = brick_face * (1.0 - mortar) + 0.74 * mortar * (0.85 + 0.2 * pits)
    height = 0.8 * (1.0 - mortar) + 0.25 * mortar + 0.12 * fine
    pack(albedo, height, name)


def concrete(name):
    r = rng(name)
    base = 0.78 + 0.18 * fbm(r, 3, 4)
    stains = fbm(r, 2, 3, stretch=(1, 3))
    albedo = base * (0.9 + 0.1 * speckle(r, 0.6)) * (1.0 - 0.18 * np.clip(stains - 0.55, 0, 1) * 2.2)
    holes = (speckle(r, 0.8) > 0.66).astype(float)
    albedo *= 1.0 - 0.25 * holes
    # a shallow control joint across the tile
    joint, _, _ = grid_lines(1, 1, 1.4)
    albedo *= 1.0 - 0.35 * joint
    height = 0.55 + 0.3 * fbm(r, 6, 3) - 0.25 * holes - 0.4 * joint
    pack(albedo, height, name)


def paving(name):
    """Stone setts / slabs with joints."""
    r = rng(name)
    cx, cy = 3, 3
    joint, _, _ = grid_lines(cx, cy, 2.0, offset_rows=True)
    ids = cell_ids(cx, cy, offset_rows=True)
    tone = 0.74 + per_cell(r, ids, 0.22)
    surface = 0.84 + 0.16 * fbm(r, 7, 4)
    albedo = tone * surface * (0.93 + 0.09 * speckle(r, 0.6))
    albedo = albedo * (1.0 - 0.6 * joint)
    height = 0.7 + 0.15 * fbm(r, 5, 3) - 0.6 * joint
    pack(albedo, height, name)


def asphalt(name):
    r = rng(name)
    grit = speckle(r, 0.55)
    coarse = (speckle(r, 1.2) > 0.58).astype(float)
    base = 0.72 + 0.22 * fbm(r, 3, 4)
    albedo = base * (0.82 + 0.3 * grit) + 0.12 * coarse
    crack = 0.0
    height = 0.55 + 0.3 * grit + 0.15 * coarse - 0.5 * crack
    pack(albedo, height, name)


def marble(name):
    r = rng(name)
    cx = cy = 2
    joint, _, _ = grid_lines(cx, cy, 1.1)
    ids = cell_ids(cx, cy)
    y, x = (np.mgrid[0:SIZE, 0:SIZE] + 0.5) / SIZE
    warp = fbm(r, 3, 4) * 3.0
    veins = np.abs(np.sin((x * 3.0 + y * 2.0 + warp) * np.pi))
    veins = np.clip(1.0 - veins * 14.0, 0.0, 1.0) * 0.45
    fine = np.abs(np.sin((x * 7.0 - y * 5.0 + fbm(r, 5, 3) * 4.0) * np.pi))
    fine = np.clip(1.0 - fine * 24.0, 0.0, 1.0) * 0.2
    tone = 0.86 + per_cell(r, ids, 0.12)
    cloud = 0.9 + 0.1 * fbm(r, 4, 3)
    albedo = tone * cloud * (1.0 - veins * 0.55 - fine * 0.4)
    albedo *= 1.0 - 0.7 * joint
    pack(albedo, 0.75 - 0.35 * joint + 0.03 * fbm(r, 8, 2), name)


def carpet(name):
    """Fine pile with a woven diamond lattice."""
    r = rng(name)
    y, x = (np.mgrid[0:SIZE, 0:SIZE] + 0.5) / SIZE
    diamond = np.abs(((x * 4.0) % 1.0) - 0.5) + np.abs(((y * 4.0) % 1.0) - 0.5)
    lattice = np.clip(1.0 - np.abs(diamond - 0.5) / 0.05, 0.0, 1.0)
    inner = np.clip(1.0 - np.abs(diamond - 0.24) / 0.035, 0.0, 1.0)
    pile = 0.78 + 0.22 * speckle(r, 0.45)
    wear = 0.92 + 0.08 * fbm(r, 3, 3)
    albedo = pile * wear * (1.0 + 0.22 * lattice + 0.14 * inner)
    pack(albedo * 0.9, 0.5 + 0.35 * speckle(r, 0.5) + 0.1 * lattice, name)


def felt(name):
    r = rng(name)
    fibre = 0.82 + 0.18 * speckle(r, 0.4)
    nap = fbm(r, 3, 3, stretch=(2, 1))
    pack(fibre * (0.92 + 0.08 * nap), 0.5 + 0.3 * speckle(r, 0.5), name)


def metal(name):
    """Brushed steel: streaks along x, a few scuffs."""
    r = rng(name)
    # Faint grain: on a tall column, strong horizontal streaks read as stripes.
    streaks = fbm(r, 2, 3, stretch=(1, 12))
    fine = fbm(r, 3, 2, stretch=(1, 6))
    scuff = np.clip((speckle(r, 1.4) - 0.62) * 5.0, 0, 1)
    albedo = 0.84 + 0.07 * streaks + 0.03 * fine - 0.2 * scuff
    pack(albedo, 0.55 + 0.06 * streaks - 0.25 * scuff, name)


def corrugated(name):
    """Vertical sheet-metal ridges, weathered."""
    r = rng(name)
    y, x = (np.mgrid[0:SIZE, 0:SIZE] + 0.5) / SIZE
    ridge = np.sin(x * 16 * 2 * np.pi) * 0.5 + 0.5
    grime = fbm(r, 2, 4, stretch=(4, 1))
    rust = np.clip((fbm(r, 3, 3) - 0.62) * 4.0, 0, 1) * grime
    albedo = (0.62 + 0.36 * ridge) * (0.88 + 0.14 * speckle(r, 0.7)) * (1.0 - 0.22 * grime) * (1.0 - 0.25 * rust)
    pack(albedo * 1.05, 0.2 + 0.7 * ridge, name)


def plaster(name):
    r = rng(name)
    soft = 0.74 + 0.26 * fbm(r, 2, 4)
    trowel = fbm(r, 3, 3, stretch=(2, 1)) - 0.5
    # Damp and dirt run down a wall: long vertical streaks, mostly faint, a few darker.
    streak = fbm(r, 2, 3, stretch=(8, 1))
    stain = np.clip((streak - 0.55) * 2.2, 0.0, 1.0)
    albedo = soft * (1.0 + 0.18 * trowel) * (1.0 - 0.16 * stain) * (0.93 + 0.08 * speckle(r, 0.6))
    pack(albedo, 0.5 + 0.28 * fbm(r, 12, 3) + 0.1 * trowel, name)


def tile(name):
    r = rng(name)
    c = 4
    joint, _, _ = grid_lines(c, c, 1.5)
    ids = cell_ids(c, c)
    tone = 0.9 + per_cell(r, ids, 0.08)
    gloss = 0.95 + 0.05 * fbm(r, 3, 2)
    albedo = tone * gloss * (1.0 - 0.55 * joint)
    pack(albedo, 0.8 - 0.65 * joint, name)


def wallpaper(name):
    """Tall damask stripe with a repeating lozenge."""
    r = rng(name)
    y, x = (np.mgrid[0:SIZE, 0:SIZE] + 0.5) / SIZE
    stripe = np.sin(x * 8 * 2 * np.pi) * 0.5 + 0.5
    cell = np.abs(((x * 4.0) % 1.0) - 0.5) + np.abs(((y * 8.0) % 1.0) - 0.5)
    lozenge = np.clip(1.0 - np.abs(cell - 0.27) / 0.05, 0, 1)
    texture = 0.78 + 0.1 * stripe + 0.16 * lozenge + 0.06 * speckle(r, 0.5)
    pack(texture, 0.5 + 0.3 * lozenge + 0.1 * stripe, name)


def cardboard(name):
    r = rng(name)
    y, x = (np.mgrid[0:SIZE, 0:SIZE] + 0.5) / SIZE
    flute = np.sin(y * 24 * 2 * np.pi) * 0.5 + 0.5
    fibre = fbm(r, 2, 3, stretch=(30, 1))
    pack(0.78 + 0.1 * flute + 0.12 * fibre, 0.5 + 0.25 * flute, name)


def turf(name):
    r = rng(name)
    patches = fbm(r, 3, 4)                 # trodden and lush patches, about a metre across
    clumps = fbm(rng(name, 1), 24, 2)      # clumps of blades
    blades = speckle(rng(name, 2), 0.7)
    blades = (blades - blades.min()) / (blades.max() - blades.min())
    albedo = 0.60 + 0.34 * patches + 0.22 * (clumps - 0.5) + 0.20 * (blades - 0.5)
    pack(albedo, 0.55 * clumps + 0.45 * blades, name)


def linen(name):
    r = rng(name)
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    weave = ((x // 2 + y // 2) % 2).astype(float)
    slub = fbm(r, 2, 3, stretch=(1, 30)) * 0.5 + fbm(r, 2, 3, stretch=(30, 1)) * 0.5
    pack(0.8 + 0.1 * weave + 0.12 * slub, 0.5 + 0.3 * weave, name)


def limewash(name):
    """Brick under thick old paint: the courses show as relief more than as tone."""
    r = rng(name)
    mortar, _, _ = grid_lines(4, 12, 2.6, offset_rows=True)
    mortar = gaussian_filter(mortar, 1.4, mode="wrap")
    ids = cell_ids(4, 12, offset_rows=True)
    blotch = fbm(rng(name, 1), 3, 4)
    drips = fbm(rng(name, 2), 3, 3, stretch=(6, 1))
    brush = fbm(rng(name, 3), 24, 2)
    peeled = np.clip((fbm(rng(name, 4), 9, 4) - 0.80) * 7.0, 0.0, 1.0)
    albedo = 0.92 + 0.07 * blotch - 0.06 * np.clip(drips - 0.55, 0, 1) * 2.0 + 0.04 * (brush - 0.5) + per_cell(r, ids, 0.035)
    albedo = albedo * (1.0 - 0.10 * mortar) * (1.0 - 0.14 * peeled)
    height = 0.62 - 0.30 * mortar - 0.18 * peeled + 0.10 * brush
    pack(albedo, height, name)


RECIPES = {f.__name__: f for f in [
    wood_planks, brick, concrete, paving, asphalt, marble, carpet, felt, metal,
    corrugated, plaster, tile, wallpaper, cardboard, linen, turf, limewash]}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    wanted = sys.argv[1:] or list(RECIPES)
    for key in wanted:
        RECIPES[key](key)
        print("wrote", key)

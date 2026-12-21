#!/usr/bin/env python3
"""Draws the locker's gear and supply sprites (assets/ui/gear_icons/*.png).

Run by hand after changing a drawing:  python3 tools/build_gear_icons.py
The game only reads the PNGs. Needs cairocffi (pip install cairocffi).
Each sprite is 320 x 240, transparent, lit from the top left, in the muted
palette of the field HUD so the shelf reads as one set.
"""
import math
import os
import cairocffi as cairo

W, H = 320, 240
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "ui", "gear_icons")


def new():
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
    return surface, cairo.Context(surface)


def rgb(h, k=1.0, a=1.0):
    h = h.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    return (min(1, r * k), min(1, g * k), min(1, b * k), a)


def shade(ctx, x0, y0, x1, y1, base, light=1.35, dark=0.62):
    g = cairo.LinearGradient(x0, y0, x1, y1)
    g.add_color_stop_rgba(0.0, *rgb(base, light))
    g.add_color_stop_rgba(0.55, *rgb(base, 1.0))
    g.add_color_stop_rgba(1.0, *rgb(base, dark))
    ctx.set_source(g)


def smooth(ctx, pts, closed=True, r=10):
    """A polygon with rounded corners."""
    n = len(pts)
    ctx.new_path()
    for i in range(n):
        p0, p1, p2 = pts[i - 1], pts[i], pts[(i + 1) % n]
        v1 = (p0[0] - p1[0], p0[1] - p1[1])
        v2 = (p2[0] - p1[0], p2[1] - p1[1])
        l1, l2 = math.hypot(*v1) or 1, math.hypot(*v2) or 1
        k = min(r, l1 / 2, l2 / 2)
        a = (p1[0] + v1[0] / l1 * k, p1[1] + v1[1] / l1 * k)
        b = (p1[0] + v2[0] / l2 * k, p1[1] + v2[1] / l2 * k)
        if i == 0:
            ctx.move_to(*a)
        else:
            ctx.line_to(*a)
        ctx.curve_to(p1[0], p1[1], p1[0], p1[1], *b)
    if closed:
        ctx.close_path()


def body(ctx, pts, base, r=10, edge="#0c1214", width=2.5, light=1.35, dark=0.6):
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    smooth(ctx, pts, True, r)
    shade(ctx, min(xs), min(ys), max(xs), max(ys), base, light, dark)
    ctx.fill_preserve()
    ctx.set_source_rgba(*rgb(edge))
    ctx.set_line_width(width)
    ctx.set_line_join(cairo.LINE_JOIN_ROUND)
    ctx.stroke()


def rect(ctx, x, y, w, h, base, r=6, edge="#0c1214", width=2.0, light=1.3, dark=0.62):
    body(ctx, [(x, y), (x + w, y), (x + w, y + h), (x, y + h)], base, r, edge, width, light, dark)


def line(ctx, pts, color, width=1.5, alpha=1.0, dash=None):
    ctx.set_source_rgba(*rgb(color, 1.0, alpha))
    ctx.set_line_width(width)
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    if dash:
        ctx.set_dash(dash)
    ctx.move_to(*pts[0])
    for p in pts[1:]:
        ctx.line_to(*p)
    ctx.stroke()
    ctx.set_dash([])


def ground(ctx, cx, cy, rx, ry):
    """A soft contact shadow under the item."""
    ctx.save()
    ctx.translate(cx, cy)
    ctx.scale(rx, ry)
    g = cairo.RadialGradient(0, 0, 0, 0, 0, 1)
    g.add_color_stop_rgba(0, 0, 0, 0, 0.55)
    g.add_color_stop_rgba(1, 0, 0, 0, 0.0)
    ctx.set_source(g)
    ctx.arc(0, 0, 1, 0, 2 * math.pi)
    ctx.fill()
    ctx.restore()


def gloss(ctx, pts, alpha=0.18):
    ctx.set_source_rgba(1, 1, 1, alpha)
    ctx.set_line_width(2.2)
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    ctx.move_to(*pts[0])
    for p in pts[1:]:
        ctx.line_to(*p)
    ctx.stroke()


def save(surface, name):
    os.makedirs(OUT, exist_ok=True)
    surface.write_to_png(os.path.join(OUT, name + ".png"))
    print("wrote", name)


# ---------------------------------------------------------------- soft vest
def vest():
    s, c = new()
    ground(c, 160, 222, 100, 11)
    base = "#4b5440"
    # back panel peeking out at the shoulders and neck
    body(c, [(112, 26), (208, 26), (196, 52), (124, 52)], "#2f3629", 8)
    # the main shell: shoulders, armholes, hem
    shell = [(86, 28), (128, 22), (160, 58), (192, 22), (234, 28), (246, 76), (232, 104),
             (240, 214), (80, 214), (88, 104), (74, 76)]
    body(c, shell, base, 16)
    # armour plate panel
    body(c, [(108, 86), (212, 86), (206, 190), (114, 190)], "#394032", 12, width=2.0)
    # webbing rows (MOLLE)
    for y in range(98, 184, 14):
        line(c, [(116, y), (204, y)], "#1b2018", 2.4, 0.8, [8, 5])
        line(c, [(116, y - 3)], "#7b8668", 1.0, 0.0)
    # chest pouches
    rect(c, 96, 128, 44, 46, "#59634a", 6)
    rect(c, 180, 128, 44, 46, "#59634a", 6)
    for px in (96, 180):
        line(c, [(px + 4, 140), (px + 40, 140)], "#262c20", 2)
        rect(c, px + 16, 136, 12, 8, "#262c20", 2, edge="#262c20", width=0.5)
    # zip and neck
    line(c, [(160, 58), (160, 212)], "#161a12", 3)
    for y in range(66, 208, 10):
        line(c, [(156, y), (164, y)], "#8d9680", 1.6, 0.55)
    # shoulder straps with velcro tabs
    rect(c, 98, 30, 28, 22, "#303729", 4)
    rect(c, 194, 30, 28, 22, "#303729", 4)
    # side adjusters
    for sx in (84, 236):
        rect(c, sx - 4, 150, 14, 16, "#1f251b", 3)
        line(c, [(sx - 2, 155), (sx + 8, 155)], "#a9b394", 1.4, 0.7)
        line(c, [(sx - 2, 161), (sx + 8, 161)], "#a9b394", 1.4, 0.7)
    gloss(c, [(94, 40), (118, 32)], 0.22)
    gloss(c, [(86, 108), (88, 190)], 0.12)
    save(s, "soft_vest")


# -------------------------------------------------------------------- boots
def boots():
    s, c = new()
    ground(c, 160, 214, 112, 11)
    # sole, with a lip and a heel block
    body(c, [(58, 176), (84, 176), (88, 198), (262, 198), (276, 186), (278, 176), (270, 166), (58, 166)],
         "#16191b", 8, light=1.8, dark=0.6)
    for x in range(100, 262, 12):
        line(c, [(x, 193), (x + 1, 197)], "#0a0c0d", 2.2, 0.9)
    line(c, [(64, 198), (84, 198)], "#0a0c0d", 2.2)
    # upper: shaft + vamp
    upper = [(82, 40), (150, 40), (154, 98), (200, 112), (252, 126), (270, 150), (268, 176), (66, 176), (70, 100)]
    body(c, upper, "#2c3134", 14, light=1.5)
    # toe cap
    body(c, [(214, 118), (252, 128), (270, 152), (268, 176), (206, 176), (214, 144)], "#23272a", 12, light=1.4)
    # collar and pull tab
    body(c, [(80, 38), (152, 38), (150, 60), (84, 60)], "#1c1f21", 6)
    rect(c, 90, 22, 14, 26, "#505760", 4)
    # tongue and laces
    for i, (x, y) in enumerate([(160, 70), (170, 84), (182, 98), (196, 108), (212, 116)]):
        line(c, [(x, y), (x + 18, y + 6)], "#9aa0a6", 3.2, 0.9)
        c.set_source_rgba(*rgb("#0c1214"))
        c.arc(x, y, 2.4, 0, 6.3)
        c.fill()
    # stitching
    line(c, [(76, 150), (206, 150), (262, 168)], "#6a7076", 1.4, 0.8, [5, 4])
    line(c, [(78, 92), (146, 92)], "#6a7076", 1.4, 0.7, [5, 4])
    gloss(c, [(92, 52), (92, 140)], 0.12)
    gloss(c, [(214, 124), (246, 134)], 0.2)
    save(s, "soft_boots")


# ------------------------------------------------------------------- gloves
def glove(c, ox, oy, mirror, base):
    c.save()
    c.translate(ox, oy)
    if mirror:
        c.scale(-1, 1)
    # cuff, palm, four fingers, thumb
    body(c, [(-34, 190), (34, 190), (38, 150), (-38, 150)], "#262b2d", 8)
    body(c, [(-40, 156), (40, 156), (44, 96), (-44, 96)], base, 14)
    for i, (fx, top, wd) in enumerate([(-36, 26, 17), (-13, 12, 18), (11, 18, 18), (33, 40, 15)]):
        body(c, [(fx - wd / 2, 108), (fx + wd / 2, 108), (fx + wd / 2 - 1, top + 6), (fx, top), (fx - wd / 2 + 1, top + 6)],
             base, 7, width=2.0)
        line(c, [(fx - 3, 86), (fx - 3, 70)], "#000000", 1.0, 0.25)
    body(c, [(-42, 138), (-44, 112), (-72, 92), (-82, 106), (-68, 142)], base, 8, width=2.0)
    # knuckle seam, wrist strap
    line(c, [(-40, 110), (-12, 104), (14, 106), (40, 112)], "#0a0c0d", 1.6, 0.8)
    rect(c, -38, 160, 76, 14, "#1a1e1f", 3, width=1.6)
    rect(c, 8, 158, 22, 18, "#4a5258", 3, width=1.6)
    gloss(c, [(-30, 120), (-30, 150)], 0.16)
    c.restore()


def gloves():
    s, c = new()
    ground(c, 160, 222, 96, 10)
    glove(c, 118, 12, False, "#2b3033")
    c.save()
    c.translate(36, 0)
    glove(c, 140, 18, True, "#34393c")
    c.restore()
    save(s, "shooting_gloves")


# -------------------------------------------------------------- rounds (box)
def brass(c, x, y, r=7):
    g = cairo.RadialGradient(x - r * 0.35, y - r * 0.35, 1, x, y, r)
    g.add_color_stop_rgba(0, *rgb("#f0d070"))
    g.add_color_stop_rgba(0.6, *rgb("#b88a2a"))
    g.add_color_stop_rgba(1, *rgb("#5c4210"))
    c.set_source(g)
    c.arc(x, y, r, 0, 2 * math.pi)
    c.fill_preserve()
    c.set_source_rgba(*rgb("#2a1c04"))
    c.set_line_width(1.2)
    c.stroke()
    c.set_source_rgba(*rgb("#6a4a10"))
    c.arc(x, y, r * 0.42, 0, 2 * math.pi)
    c.fill()


def rounds():
    s, c = new()
    ground(c, 160, 214, 104, 11)
    # open top, seen from a little above
    body(c, [(60, 92), (260, 92), (240, 62), (80, 62)], "#2a2118", 4, light=1.0, dark=0.8)
    for row, y in enumerate((70, 82)):
        for i in range(9):
            brass(c, 90 + i * 17 + (row % 2) * 8, y, 6.5)
    # front and right faces
    body(c, [(60, 92), (260, 92), (260, 200), (60, 200)], "#8a6e44", 6, light=1.25, dark=0.7)
    body(c, [(260, 92), (284, 74), (284, 182), (260, 200)], "#5b4829", 4, light=1.0, dark=0.7)
    # label
    rect(c, 82, 114, 156, 64, "#d9d0b8", 3, edge="#3b2f1c", width=1.6, light=1.1, dark=0.85)
    rect(c, 82, 114, 156, 14, "#8f2b22", 2, edge="#3b2f1c", width=1.2, light=1.2, dark=0.8)
    c.select_font_face("DejaVu Sans", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
    c.set_source_rgba(*rgb("#1c1a14"))
    c.set_font_size(26)
    c.move_to(94, 160)
    c.show_text("9 mm")
    c.set_font_size(11)
    c.move_to(176, 156)
    c.show_text("50 RDS")
    for i, x in enumerate((176, 190, 206, 218)):
        c.set_source_rgba(*rgb("#1c1a14", 1, 0.8))
        c.rectangle(x, 163, 8 if i % 2 == 0 else 4, 9)
        c.fill()
    gloss(c, [(66, 98), (66, 190)], 0.16)
    save(s, "rounds_box")


# ----------------------------------------------------------- field dressing
def dressing():
    s, c = new()
    ground(c, 160, 204, 100, 10)
    body(c, [(52, 74), (268, 74), (268, 190), (52, 190)], "#6f7a52", 14, light=1.3)
    # sealed edge with a serrated tear strip
    for x in range(58, 264, 10):
        line(c, [(x, 74), (x + 5, 86), (x + 10, 74)], "#2a3022", 1.6, 0.9)
    line(c, [(60, 92), (260, 92)], "#2a3022", 1.5, 0.7)
    line(c, [(60, 176), (260, 176)], "#2a3022", 1.5, 0.7)
    # a red cross on a white disc
    c.set_source_rgba(*rgb("#e8e4d4"))
    c.arc(160, 132, 34, 0, 2 * math.pi)
    c.fill_preserve()
    c.set_source_rgba(*rgb("#2a3022"))
    c.set_line_width(2)
    c.stroke()
    c.set_source_rgba(*rgb("#b02a22"))
    c.rectangle(150, 112, 20, 40)
    c.rectangle(140, 122, 40, 20)
    c.fill()
    c.select_font_face("DejaVu Sans", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
    c.set_source_rgba(*rgb("#d6dbc4", 1, 0.85))
    c.set_font_size(11)
    c.move_to(66, 170)
    c.show_text("FIELD DRESSING")
    c.move_to(214, 170)
    c.show_text("STERILE")
    gloss(c, [(60, 100), (60, 170)], 0.14)
    save(s, "dressing")


# --------------------------------------------------------------- noisemaker
def lure():
    s, c = new()
    ground(c, 160, 208, 92, 10)
    # main body
    body(c, [(70, 70), (250, 70), (250, 190), (70, 190)], "#35393c", 16, light=1.5)
    # speaker grille
    rect(c, 90, 90, 100, 82, "#15181a", 8, width=1.6)
    for gy in range(100, 168, 12):
        for gx in range(100, 184, 12):
            c.set_source_rgba(*rgb("#5d656b"))
            c.arc(gx, gy, 3.2, 0, 2 * math.pi)
            c.fill()
    # controls: a dial, a switch, a lamp
    c.set_source_rgba(*rgb("#7f878d"))
    c.arc(220, 112, 17, 0, 2 * math.pi)
    c.fill_preserve()
    c.set_source_rgba(*rgb("#0c1214"))
    c.set_line_width(2)
    c.stroke()
    line(c, [(220, 112), (228, 100)], "#101315", 3)
    rect(c, 206, 142, 28, 14, "#202427", 4, width=1.6)
    rect(c, 216, 144, 10, 10, "#aeb4b8", 3, width=1)
    g = cairo.RadialGradient(222, 174, 1, 222, 174, 12)
    g.add_color_stop_rgba(0, *rgb("#ffd27a"))
    g.add_color_stop_rgba(1, *rgb("#8a4a0c", 1, 0.0))
    c.set_source(g)
    c.arc(222, 174, 12, 0, 2 * math.pi)
    c.fill()
    c.set_source_rgba(*rgb("#ffcf70"))
    c.arc(222, 174, 4.2, 0, 2 * math.pi)
    c.fill()
    # antenna
    line(c, [(236, 70), (258, 30)], "#101315", 5)
    c.set_source_rgba(*rgb("#a1a9ae"))
    c.arc(258, 30, 5, 0, 2 * math.pi)
    c.fill()
    # hazard stripe
    c.save()
    smooth(c, [(70, 176), (250, 176), (250, 190), (70, 190)], True, 6)
    c.clip()
    for x in range(40, 280, 24):
        c.set_source_rgba(*rgb("#d8a228"))
        c.move_to(x, 190)
        c.line_to(x + 12, 190)
        c.line_to(x + 24, 176)
        c.line_to(x + 12, 176)
        c.close_path()
        c.fill()
    c.restore()
    gloss(c, [(78, 84), (78, 160)], 0.16)
    save(s, "lure")


if __name__ == "__main__":
    vest()
    boots()
    gloves()
    rounds()
    dressing()
    lure()

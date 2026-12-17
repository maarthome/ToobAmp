#!/usr/bin/env python3
"""Draw the MOD GUI screenshot/thumbnail for TooB ML.

The MOD GUI itself is HTML+CSS; mod-ui additionally wants a still image of the
plugin face for the plugin store and the pedalboard. This redraws the same
layout with cairo so the two stay in step.

    python3 tools/modgui/make_toob_ml_images.py src/ToobAmp.lv2/modgui

Needs cairocffi and cairosvg (pip install cairocffi cairosvg).
"""
import io
import math
import os
import sys

import cairocffi as cairo
import cairosvg

W, H = 645, 536
HERE = os.path.dirname(os.path.abspath(__file__))
LOGO_SVG = os.path.join(HERE, "..", "..", "src", "resources", "ToobMLLogo.svg")
# rendered at 2x (512 x 72) and drawn at half size, so it stays sharp
LOGO = cairo.ImageSurface.create_from_png(
    io.BytesIO(cairosvg.svg2png(url=LOGO_SVG, output_width=512)))
PANEL = (0x1c / 255,) * 3
RING = (0xc9 / 255,) * 3
TEXT = (0xed / 255,) * 3
LABEL = (0xb4 / 255,) * 3
LINE = (0x4a / 255,) * 3
GROUP = (0x5f / 255,) * 3
GREEN = (0x35 / 255, 0xcc / 255, 0x38 / 255)


def rounded(ctx, x, y, w, h, r):
    ctx.new_sub_path()
    ctx.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    ctx.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    ctx.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    ctx.close_path()


def text(ctx, s, cx, y, size, color, weight=cairo.FONT_WEIGHT_NORMAL):
    ctx.select_font_face("sans-serif", cairo.FONT_SLANT_NORMAL, weight)
    ctx.set_font_size(size)
    ext = ctx.text_extents(s)
    ctx.set_source_rgb(*color)
    ctx.move_to(cx - ext[2] / 2 - ext[0], y)
    ctx.show_text(s)


def knob(ctx, cx, cy, angle_deg):
    """Ring with a slot and pointer, as the HTML GUI draws it."""
    s = 60.0 / 64.0
    ctx.save()
    ctx.new_path()
    ctx.translate(cx, cy)
    ctx.rotate(math.radians(angle_deg))
    ctx.set_line_width(9 * s)
    ctx.set_source_rgb(*RING)
    ctx.new_path()
    ctx.arc(0, 0, 21 * s, 0, 2 * math.pi)
    ctx.stroke()
    # slot punched out in the panel colour
    ctx.set_line_width(10 * s)
    ctx.set_source_rgb(*PANEL)
    ctx.move_to(0, 0)
    ctx.line_to(0, -28 * s)
    ctx.stroke()
    # pointer
    ctx.set_line_width(4 * s)
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    ctx.set_source_rgb(0xcf / 255, 0xcf / 255, 0xcf / 255)
    ctx.move_to(0, 2 * s)
    ctx.line_to(0, -21 * s)
    ctx.stroke()
    ctx.restore()


def cell(ctx, left, top, label, value, angle):
    cx = left + 50
    text(ctx, label, cx, top + 10, 10, LABEL)
    knob(ctx, cx, top + 16 + 30, angle)
    ctx.set_source_rgb(*LINE)
    ctx.set_line_width(1)
    ctx.move_to(left + 7, top + 16 + 60 + 27.5)
    ctx.line_to(left + 93, top + 16 + 60 + 27.5)
    ctx.stroke()
    text(ctx, value, cx, top + 16 + 60 + 24, 13, TEXT)


def group(ctx, x, y, w, h, title):
    ctx.set_source_rgb(*GROUP)
    ctx.set_line_width(1)
    rounded(ctx, x + 0.5, y + 0.5, w, h, 6)
    ctx.stroke()
    ctx.select_font_face("sans-serif", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
    ctx.set_font_size(9)
    tw = ctx.text_extents(title)[2]
    ctx.set_source_rgb(*PANEL)
    ctx.rectangle(x + 11, y - 6, tw + 12, 12)
    ctx.fill()
    text(ctx, title, x + 17 + tw / 2, y + 3, 9, LABEL)


def draw(ctx):
    ctx.set_source_rgb(*PANEL)
    ctx.rectangle(0, 0, W, H)
    ctx.fill()

    cell(ctx, 62, 14, "TRIM", "0.00dB", 0)
    cell(ctx, 376, 14, "GAIN", "3.00", -45)
    cell(ctx, 480, 14, "MASTER", "0.00dB", 0)

    # input meter
    ctx.set_source_rgb(0x0a / 255, 0x0a / 255, 0x0a / 255)
    ctx.rectangle(174, 30, 12, 84)
    ctx.fill()
    ctx.set_source_rgb(*GREEN)
    ctx.rectangle(176, 98, 8, 14)
    ctx.fill()

    # model selector
    text(ctx, "MODEL", 285, 24, 10, LABEL)
    ctx.set_source_rgb(*LINE)
    ctx.set_line_width(1)
    ctx.move_to(198, 70.5)
    ctx.line_to(372, 70.5)
    ctx.stroke()
    ctx.select_font_face("sans-serif", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
    ctx.set_font_size(14)
    ctx.set_source_rgb(*TEXT)
    ctx.move_to(206, 66)
    ctx.show_text("BluesJR")
    text(ctx, "\u2022\u2022\u2022", 360, 66, 14, (0xcf / 255,) * 3)

    group(ctx, 80, 142, 478, 146, "EQ")
    cell(ctx, 92, 152, "BASS", "0.50", 0)
    cell(ctx, 188, 152, "MID", "0.50", 0)
    cell(ctx, 284, 152, "TREBLE", "0.50", 0)

    # frequency response plot
    ctx.set_source_rgb(0, 0, 0)
    ctx.rectangle(378, 155, 160, 95)
    ctx.fill()
    ctx.set_source_rgb(0x2d / 255, 0x2d / 255, 0x2d / 255)
    ctx.set_line_width(1)
    for x in range(382, 538, 7):
        ctx.move_to(x + 0.5, 155)
        ctx.line_to(x + 0.5, 250)
    ctx.stroke()
    ctx.set_source_rgb(*GREEN)
    ctx.set_line_width(2)
    ctx.move_to(378, 202)
    ctx.line_to(538, 202)
    ctx.stroke()

    group(ctx, 170, 312, 302, 148, "TRANSFORMER SAG")
    cell(ctx, 178, 322, "SAG OUT", "0.00", -135)
    cell(ctx, 274, 322, "SAG FEEDBACK", "0.00", -135)
    cell(ctx, 370, 322, "SAGF", "13.0hz", -45)

    # footer
    ctx.set_source_rgb(0x12 / 255, 0x12 / 255, 0x12 / 255)
    ctx.rectangle(0, H - 48, W, 48)
    ctx.fill()
    ctx.set_source_rgb(0x2e / 255, 0x2e / 255, 0x2e / 255)
    ctx.set_line_width(1)
    ctx.move_to(0, H - 48.5)
    ctx.line_to(W, H - 48.5)
    ctx.stroke()
    # the real TooB ML logo (mark + wordmark, left half of the SVG) and the credit
    ctx.save()
    ctx.rectangle(14, H - 48 + 6, 128, 36)
    ctx.clip()
    ctx.translate(14, H - 48 + 6)
    ctx.scale(0.5, 0.5)
    ctx.set_source_surface(LOGO, 0, 0)
    ctx.paint()
    ctx.restore()
    ctx.select_font_face("sans-serif", cairo.FONT_SLANT_ITALIC, cairo.FONT_WEIGHT_NORMAL)
    ctx.set_font_size(14)
    ctx.set_source_rgb(*LABEL)
    ctx.move_to(134, H - 48 + 13 + 15)
    ctx.show_text(": made by Robin Davies")


def render(path, width, height):
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, width, height)
    ctx = cairo.Context(surface)
    ctx.scale(width / W, height / H)
    draw(ctx)
    surface.write_to_png(path)
    print("wrote", path, "%dx%d" % (width, height))


if __name__ == "__main__":
    outdir = sys.argv[1] if len(sys.argv) > 1 else "."
    render(outdir + "/screenshot-toob-ml.png", W, H)
    render(outdir + "/thumbnail-toob-ml.png", W // 2, H // 2)

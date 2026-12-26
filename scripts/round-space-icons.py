#!/usr/bin/env python3
"""Draws the rounder space icons: resources/fonts/IoniconsRounded.ttf from resources/fonts/Ionicons.ttf.

Settings ▸ Design ▸ Sidebar ▸ Space icons offers Arc's shapes (Ionicons, as they are) and rounder ones. The rounder
font holds the glyphs SpaceIconGlyph lists, at the same characters, with their corners softened: each outline is
smoothed along its length, by an amount that follows how thick the shape is, so thin strokes keep their form.

    pip install fonttools numpy
    scripts/round-space-icons.py            # writes the font
"""
import os
import re

import numpy as np
from fontTools import subset
from fontTools.pens.basePen import BasePen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(ROOT, "resources/fonts/Ionicons.ttf")
OUT = os.path.join(ROOT, "resources/fonts/IoniconsRounded.ttf")
TABLE = os.path.join(ROOT, "Packages/CraCore/Sources/CraCore/SpaceIconGlyph.swift")
STEP = 1.0      # spacing of the points an outline is smoothed at, in font units (512 to the em)
SOFTEST = 40.0  # the most an outline is smoothed by
SHARE = 0.30    # of the shape's thickness
# Shapes whose detail the usual amount would lose, by their name in Ionicons, and their part of that amount.
GENTLER = dict.fromkeys(["lock-closed", "settings", "flower", "medical", "gift", "planet", "school", "briefcase", "trophy",
                         "leaf", "baseball", "search", "umbrella", "cloud", "globe", "key", "shirt", "medal"], 0.5)


class Outline(BasePen):
    """A glyph's contours as dense closed polylines."""
    def __init__(self, glyphs):
        super().__init__(glyphs)
        self.contours = []

    def _moveTo(self, p):
        self.contours.append([p])

    def _lineTo(self, p):
        self.contours[-1].append(p)

    def _curveToOne(self, a, b, c):
        p = self._getCurrentPoint()
        for t in np.linspace(0, 1, 25)[1:]:
            u = 1 - t
            self.contours[-1].append(tuple(u**3 * p[i] + 3*u*u*t * a[i] + 3*u*t*t * b[i] + t**3 * c[i] for i in (0, 1)))


def even(points):
    """The closed line through the points, as points one STEP apart."""
    p = np.array(points, float)
    p = p[np.r_[True, np.hypot(*(p[1:] - p[:-1]).T) > 1e-6]]
    p = np.vstack([p, p[:1]])
    along = np.r_[0, np.cumsum(np.hypot(*(p[1:] - p[:-1]).T))]
    n = max(16, int(along[-1] / STEP))
    at = np.linspace(0, along[-1], n, endpoint=False)
    return np.c_[np.interp(at, along, p[:, 0]), np.interp(at, along, p[:, 1])], along[-1]


def area(p):
    q = np.roll(p, -1, 0)
    return float((p[:, 0] * q[:, 1] - q[:, 0] * p[:, 1]).sum() / 2)


def softened(points, share, softest):
    p, length = even(points)
    sigma = min(softest, share * 2 * abs(area(p)) / length) if length else 0
    z = np.fft.fft(p[:, 0] + 1j * p[:, 1])
    f = np.fft.fftfreq(len(p), length / len(p))
    z = np.fft.ifft(z * np.exp(-2 * (np.pi * sigma * f) ** 2))
    return np.c_[z.real, z.imag]


def quadratic(p, pen):
    """Draws a smooth closed line with TrueType curves: a control point each few units, the points between implied."""
    n = max(12, int(len(p) * STEP / 7))
    at = (np.arange(n) * len(p) / n).astype(int)
    on = p[at]
    # Implied points sit halfway between controls; pushing each control out by the line's bend keeps the curve on it.
    control = on + (on - (np.roll(on, 1, 0) + np.roll(on, -1, 0)) / 2) / 4
    pen.qCurveTo(*[tuple(int(round(v)) for v in c) for c in control], None)


def listed():
    """Name and character of each glyph SpaceIconGlyph draws."""
    src = open(TABLE, encoding="utf-8").read()
    return {name: int(code, 16) for name, code in re.findall(r'\("([\w-]+)", "\\u\{(\w+)\}"\)', src)}


def main():
    wanted = listed()
    font = TTFont(SOURCE, recalcTimestamp=False)
    options = subset.Options(layout_features=[], name_IDs=["*"], notdef_outline=True, glyph_names=False)
    cut = subset.Subsetter(options)
    cut.populate(unicodes=wanted.values())
    cut.subset(font)
    glyphs, cmap = font.getGlyphSet(), font.getBestCmap()
    drawn = {}
    for name, code in wanted.items():
        outline = Outline(glyphs)
        glyphs[cmap[code]].draw(outline)
        pen = TTGlyphPen(None)
        for contour in outline.contours:
            if abs(area(np.array(contour, float))) < 2:
                continue  # a stray point the source font left
            quadratic(softened(contour, SHARE * GENTLER.get(name, 1), SOFTEST * GENTLER.get(name, 1)), pen)
            pen.closePath()
        drawn[cmap[code]] = pen.glyph()
    for glyph, shape in drawn.items():
        font["glyf"][glyph] = shape
        shape.recalcBounds(font["glyf"])
        font["hmtx"][glyph] = (font["hmtx"][glyph][0], shape.xMin)
    for record in font["name"].names:
        if record.nameID in (1, 3, 4, 6):
            record.string = "ioniconsrounded"
    font.save(OUT)
    print(f"{len(wanted)} glyphs, {os.path.getsize(OUT)} bytes")


if __name__ == "__main__":
    main()

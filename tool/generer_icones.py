"""Dessine les icônes de KATCHI d'après la planche « Concept A » et les range
dans une police.

    pip install shapely fonttools
    python3 tool/generer_icones.py

Écrit `assets/fonts/KatchiIcones.ttf` et
`lib/design_system/katchi_icons.dart`. Grille de 24, axe vertical vers le bas.
"""

import math
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from shapely import affinity
from shapely.geometry import LineString, Point, Polygon
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

ROOT = Path(__file__).resolve().parent.parent
UNIT = 100  # points par case de la grille
STROKE = 2.0


def line(*points, w=STROKE, closed=False):
    """Trait aux bouts et aux angles ronds."""
    points = list(points)
    if closed:
        points.append(points[0])
        return Polygon(points).exterior.buffer(w / 2, 24)
    return LineString(points).buffer(w / 2, 24)


def dot(x, y, r):
    return Point(x, y).buffer(r, 32)


def box(x0, y0, x1, y1, r=0.0):
    r = max(r, 0.01)
    return Polygon(
        [(x0 + r, y0 + r), (x1 - r, y0 + r), (x1 - r, y1 - r), (x0 + r, y1 - r)]
    ).buffer(r, 24)


def soft(points, r):
    """Polygone plein aux angles arrondis."""
    shape = Polygon(points)
    return shape.buffer(-r, 24).buffer(r, 24)


def arc_points(cx, cy, r, start, end, n=60):
    """Angles en degrés, 0 à droite, dans le sens des aiguilles."""
    return [
        (
            cx + r * math.cos(math.radians(start + (end - start) * i / n)),
            cy + r * math.sin(math.radians(start + (end - start) * i / n)),
        )
        for i in range(n + 1)
    ]


def arc(cx, cy, r, start, end, w=STROKE):
    return line(*arc_points(cx, cy, r, start, end), w=w)


def ring(cx, cy, r, w=STROKE):
    return dot(cx, cy, r + w / 2).difference(dot(cx, cy, r - w / 2))


def union(*shapes):
    return unary_union(shapes)


def bezier(p0, p1, p2, p3, n=30):
    return [
        tuple(
            (1 - t) ** 3 * a
            + 3 * (1 - t) ** 2 * t * b
            + 3 * (1 - t) * t**2 * c
            + t**3 * d
            for a, b, c, d in zip(p0, p1, p2, p3)
        )
        for t in (i / n for i in range(n + 1))
    ]


# --- Menu -----------------------------------------------------------------

accueil = union(
    line((2.9, 11.6), (12, 3.6), (21.1, 11.6)),
    line((5.3, 10), (5.3, 20.2), (9.4, 20.2), (9.4, 15.2), (10.6, 13.9),
         (13.4, 13.9), (14.6, 15.2), (14.6, 20.2), (18.7, 20.2), (18.7, 10)),
)
envoyer = union(
    line((4.2, 4.6), (20.6, 12), (4.2, 19.4), (6.9, 12), closed=True),
    line((6.9, 12), (12.4, 12)),
)
recevoir = union(
    line((12, 3.4), (12, 14.6)),
    line((7.2, 10.2), (12, 15), (16.8, 10.2)),
    line((3.8, 17), (3.8, 20.2), (20.2, 20.2), (20.2, 17)),
)
transferts = union(
    line((4.2, 11), (4.2, 8.2), (19.8, 8.2)),
    line((16.6, 5), (19.8, 8.2), (16.6, 11.4)),
    line((19.8, 13), (19.8, 15.8), (4.2, 15.8)),
    line((7.4, 12.6), (4.2, 15.8), (7.4, 19)),
)
appareils = union(
    line((18.6, 5.2), *arc_points(5.2, 6.8, 1.6, 270, 180), (3.6, 17.8),
         (11.4, 17.8)),
    box(14.2, 8.6, 21.4, 19.6, 1.9).difference(box(16.2, 10.8, 19.4, 17.2, 0.7)),
)


def gear():
    outer = []
    for i in range(360):
        a = math.radians(i)
        # Six lobes ronds, dont un en haut.
        k = math.cos(6 * (a - math.pi / 2))
        r = 7.75 + 1.25 * math.copysign(abs(k) ** 0.8, k)
        outer.append((12 + r * math.cos(a), 12 + r * math.sin(a)))
    return Polygon(outer).exterior.buffer(1.0, 24)


reglages = union(gear(), ring(12, 12, 2.7, 1.9))

# --- Grands boutons --------------------------------------------------------

avion = soft(
    [(1.6, 10.9), (21.9, 2.0), (18.2, 21.6), (12.1, 18.2), (9.2, 22.4),
     (7.9, 15.6)], 0.75,
).difference(
    Polygon([(17.8, 6.4), (6.2, 14.6), (7.6, 17.4)])
)
fleche_bac = union(
    box(10.2, 2.2, 13.8, 15.6, 0.9),
    line((6.3, 9.6), (12, 15.0), (17.7, 9.6), w=3.0),
    soft([(5.6, 9.2), (18.4, 9.2), (12, 16.4)], 0.2)
    .intersection(box(9.6, 9, 14.4, 17)),
    line((3.9, 18.2), (3.9, 20.6), (20.1, 20.6), (20.1, 18.2), w=2.5),
)

# --- Types de fichiers -----------------------------------------------------

photo = union(
    box(2.6, 3.6, 21.4, 20.4, 2.6).difference(box(4.8, 5.8, 19.2, 18.2, 0.7)),
    soft([(3.6, 15.6), (8.6, 11.0), (12.1, 14.3), (15.8, 10.8), (20.4, 15.4),
          (20.4, 19.4), (3.6, 19.4)], 0.35),
    dot(8.1, 8.7, 1.45),
)
video = box(2.6, 3.6, 21.4, 20.4, 2.6).difference(
    soft([(9.2, 7.6), (16.6, 12), (9.2, 16.4)], 0.5)
)
applis = union(
    box(3, 3, 11.2, 11.2, 2.1),
    box(12.8, 3, 21, 11.2, 3.6),
    box(3, 12.8, 11.2, 21, 2.1),
    box(12.8, 12.8, 21, 21, 2.1),
)
musique = union(
    affinity.rotate(affinity.scale(dot(6.2, 18.4, 1), 3.2, 2.75), -12),
    affinity.rotate(affinity.scale(dot(17.3, 16.6, 1), 3.2, 2.75), -12),
    box(7.4, 5.4, 9.4, 18.6, 0.4),
    box(18.5, 3.6, 20.5, 16.8, 0.4),
    soft([(7.4, 4.9), (20.5, 2.4), (20.5, 6.5), (7.4, 9.0)], 0.35),
)
page = soft([(4.2, 2.4), (13.9, 2.4), (20.2, 8.4), (20.2, 21.6), (4.2, 21.6)], 1.6)
document = page.difference(
    line((11.9, 5.2), (11.9, 9.7), (17.4, 9.7), w=1.5)
)
dossier = soft(
    [(2.4, 4.2), (9.6, 4.2), (11.9, 6.6), (21.6, 6.6), (21.6, 20.2), (2.4, 20.2)],
    1.7,
)
dossier_devant = box(2.4, 8.6, 21.6, 20.2, 1.9)
dossier_filet = box(4.0, 8.2, 20.0, 9.1, 0.4)

page_coupee = soft(
    [(2.6, 2.6), (15.6, 2.6), (21.4, 8.0), (21.4, 21.4), (2.6, 21.4)], 1.9)
carre = box(2.4, 2.4, 21.6, 21.6, 2.9)


def letters():
    w = 1.35
    y0, y1 = 10.6, 16.6
    p = union(line((5.7, y1), (5.7, y0), (7.4, y0), w=w),
              line(*arc_points(7.4, y0 + 1.7, 1.7, -90, 90), (5.7, y0 + 3.4), w=w))
    d = union(line((11.0, y0), (11.0, y1), w=w),
              line((11.0, y0), *arc_points(11.4, 13.6, 3.0, -90, 90)[0:1],
                   *[(11.4 + (x - 11.4) * 0.75, y)
                     for x, y in arc_points(11.4, 13.6, 3.0, -90, 90)],
                   (11.0, y1), w=w))
    f = union(line((16.4, y1), (16.4, y0), (19.0, y0), w=w),
              line((16.4, 13.5), (18.6, 13.5), w=w))
    return union(p, d, f)


pdf = page_coupee.difference(letters())
presentation = carre.difference(union(
    soft([(5.4, 15.9), (8.9, 8.6), (11.4, 11.8), (14.0, 9.0), (18.6, 15.9)], 0.3),
    dot(12.3, 7.2, 1.45),
    box(5.4, 17.1, 18.6, 18.5, 0.6),
))
tableau = carre.difference(union(
    *[box(x, y, x + 5.4, y + 3.0, 0.5)
      for x in (6.0, 12.6) for y in (6.4, 10.5, 14.6)]
))

# --- Appareils -------------------------------------------------------------

telephone = box(5.6, 1.8, 18.4, 22.2, 2.6).difference(
    union(box(7.8, 5.0, 16.2, 17.2, 0.5), dot(12, 19.7, 1.0))
)
ordinateur = union(
    box(3.9, 4.0, 20.1, 17.2, 2.1).difference(box(6.1, 6.2, 17.9, 15.2, 0.5)),
    box(1.0, 16.4, 23.0, 19.6, 1.5).difference(box(11.0, 17.3, 13.0, 18.1, 0.4)),
)
antenne = union(
    arc(12, 11.0, 10.2, 143, 217, 1.9),
    arc(12, 11.0, 10.2, -37, 37, 1.9),
    arc(12, 11.4, 6.2, 140, 400, 1.9),
    arc(12, 11.8, 2.5, 150, 390, 1.9),
    box(10.6, 13.0, 13.4, 21.8, 1.4),
)

# --- Transferts ------------------------------------------------------------

bas = union(line((12, 4.6), (12, 18.4), w=2.9),
            line((6.4, 12.9), (12, 18.6), (17.6, 12.9), w=2.9))
haut = affinity.rotate(bas, 180, origin=(12, 12))
recu = union(line((12, 3.2), (12, 15.6), w=2.3),
             line((6.6, 10.4), (12, 15.8), (17.4, 10.4), w=2.3),
             line((6.6, 20.4), (17.4, 20.4), w=2.3))
envoye = union(line((5.4, 18.6), (17.8, 6.2), w=2.5),
               line((8.0, 5.8), (18.2, 5.8), (18.2, 16.0), w=2.5))
en_cours = arc(12, 12, 7.2, 32, 328, 3.0)
horloge = union(ring(12, 12, 8.6, 2.3), line((12, 7.4), (12, 12.2), (15.2, 14), w=2.0))
actualiser = union(
    arc(12, 12, 7.8, 12, 318, 2.5),
    soft([(20.9, 2.6), (20.9, 10.2), (13.4, 10.2)], 0.45),
)

# --- Réglages --------------------------------------------------------------

son = union(
    soft([(2.4, 8.4), (6.2, 8.4), (12.2, 3.8), (12.2, 20.2), (6.2, 15.6),
          (2.4, 15.6)], 0.8),
    arc(11.6, 12, 4.4, -46, 46, 1.9),
    arc(11.6, 12, 8.6, -48, 48, 1.9),
)
_palette = Polygon(
    bezier((12, 2.9), (17.4, 2.9), (21.3, 6.7), (21.3, 11.0))
    + bezier((21.3, 11.0), (21.3, 14.2), (18.8, 15.4), (16.4, 15.4))
    + bezier((16.4, 15.4), (13.6, 15.4), (13.7, 17.4), (14.4, 18.4))
    + bezier((14.4, 18.4), (15.2, 19.8), (14.2, 21.1), (12, 21.1))
    + bezier((12, 21.1), (6.9, 21.1), (2.9, 17.0), (2.9, 12.0))
    + bezier((2.9, 12.0), (2.9, 7.0), (6.9, 2.9), (12, 2.9))
)
palette = union(
    _palette.exterior.buffer(1.0, 24),
    dot(7.1, 13.0, 1.35), dot(8.6, 8.4, 1.35), dot(13.2, 7.0, 1.35),
    dot(17.2, 10.2, 1.35),
)
bluetooth = line((6.6, 7.4), (17.0, 16.6), (12, 21.0), (12, 3.0), (17.0, 7.4),
                 (6.6, 16.6), w=2.1)
_bouclier = (
    [(12, 2.9)]
    + bezier((12, 2.9), (14.2, 4.7), (16.6, 5.3), (19.6, 5.3))
    + bezier((19.6, 5.3), (20.0, 12.6), (18.4, 18.0), (12, 21.2))
    + bezier((12, 21.2), (5.6, 18.0), (4.0, 12.6), (4.4, 5.3))
    + bezier((4.4, 5.3), (7.4, 5.3), (9.8, 4.7), (12, 2.9))
)
bouclier = union(
    Polygon(_bouclier).exterior.buffer(1.05, 24),
    line((8.5, 12.0), (11.1, 14.6), (15.7, 9.7), w=2.0),
)
cadenas = union(
    box(4.0, 9.6, 20.0, 21.6, 2.0).difference(box(6.1, 11.7, 17.9, 19.5, 0.5)),
    line((7.8, 10.4), *arc_points(12, 7.6, 4.2, 180, 360), (16.2, 10.4), w=2.1),
    box(10.7, 13.7, 13.3, 17.3, 1.1),
)
info = union(ring(12, 12, 9.2, 2.3), dot(12, 7.9, 1.35),
             box(10.75, 10.6, 13.25, 17.0, 1.0))

# --- Commandes -------------------------------------------------------------


def tile(x, y):
    return box(x, y, x + 7.2, y + 7.2, 1.7).difference(
        box(x + 2.1, y + 2.1, x + 5.1, y + 5.1, 0.6))


vignettes = union(tile(3.6, 3.6), tile(13.2, 3.6), tile(3.6, 13.2), tile(13.2, 13.2))
liste = union(*[
    union(box(2.8, y - 1.2, 5.9, y + 1.2, 1.0), box(7.6, y - 1.2, 21.2, y + 1.2, 0.8))
    for y in (6.0, 12.0, 18.0)
])
pile = union(
    line((12, 2.9), (20.8, 7.3), (12, 11.7), (3.2, 7.3), closed=True, w=1.9),
    line((3.2, 7.3), (3.2, 16.7), (12, 21.1), (20.8, 16.7), (20.8, 7.3), w=1.9),
    line((3.2, 12.0), (12, 16.4), (20.8, 12.0), w=1.9),
)
arret = box(4.4, 4.4, 19.6, 19.6, 2.2)
chevron = line((9.0, 5.6), (15.6, 12), (9.0, 18.4), w=2.3)
suite = union(line((4.4, 12), (19.4, 12), w=2.1),
              line((13.2, 5.8), (19.6, 12), (13.2, 18.2), w=2.1))
chercher = union(ring(10.6, 10.6, 6.6, 2.1), line((15.6, 15.6), (20.6, 20.6), w=2.3))
coche = line((5.0, 12.6), (9.8, 17.4), (19.2, 7.2), w=2.7)

NAMES = [
    "accueil", "envoyer", "recevoir", "transferts", "appareils", "reglages",
    "avion", "fleche_bac", "photo", "video", "applis", "musique", "document",
    "dossier", "dossier_devant", "dossier_filet", "page_coupee", "carre",
    "pdf", "presentation", "tableau", "telephone", "ordinateur", "antenne",
    "bas", "haut", "recu", "envoye", "en_cours", "horloge", "actualiser", "son",
    "palette", "bluetooth", "bouclier", "cadenas", "info", "vignettes", "liste",
    "pile", "arret", "chevron", "suite", "chercher", "coche",
]


def camel(name):
    first, *rest = name.split("_")
    return first + "".join(part.capitalize() for part in rest)


def glyph(shape):
    pen = TTGlyphPen(None)
    shape = shape.simplify(0.012)
    for part in getattr(shape, "geoms", [shape]):
        part = orient(part, 1)
        for points in (part.exterior, *part.interiors):
            points = [(round(x * UNIT), round((24 - y) * UNIT))
                      for x, y in list(points.coords)[:-1]]
            pen.moveTo(points[0])
            for point in points[1:]:
                pen.lineTo(point)
            pen.closePath()
    return pen.glyph()


def main():
    em = 24 * UNIT
    shapes = {name: globals()[name] for name in NAMES}
    fb = FontBuilder(em, isTTF=True)
    fb.setupGlyphOrder([".notdef", *NAMES])
    fb.setupCharacterMap({0xE000 + i: name for i, name in enumerate(NAMES)})
    fb.setupGlyf({".notdef": TTGlyphPen(None).glyph(),
                  **{name: glyph(shape) for name, shape in shapes.items()}})
    fb.setupHorizontalMetrics({name: (em, 0) for name in [".notdef", *NAMES]})
    glyf = fb.font["glyf"]
    fb.setupHorizontalMetrics({
        name: (em, getattr(glyf[name], "xMin", 0) or 0)
        for name in [".notdef", *NAMES]
    })
    fb.setupHorizontalHeader(ascent=em, descent=0)
    fb.setupNameTable({"familyName": "KatchiIcones", "styleName": "Regular"})
    fb.setupOS2(sTypoAscender=em, sTypoDescender=0, usWinAscent=em, usWinDescent=0)
    fb.setupPost()
    # Même fichier à chaque passage.
    fb.font["head"].created = fb.font["head"].modified = 3881260800
    fb.font.recalcTimestamp = False
    fb.save(ROOT / "assets/fonts/KatchiIcones.ttf")

    lines = [
        "// Écrit par tool/generer_icones.py. Ne pas modifier à la main.",
        "import 'package:material_ui/material_ui.dart';",
        "",
        "/// Icônes de la planche « Concept A », redessinées en tracés.",
        "abstract final class KatchiIcons {",
        *[
            f"  static const {camel(name)} = "
            f"IconData({0xE000 + i:#06x}, fontFamily: 'KatchiIcones');"
            for i, name in enumerate(NAMES)
        ],
        "}",
        "",
    ]
    (ROOT / "lib/design_system/katchi_icons.dart").write_text("\n".join(lines))


if __name__ == "__main__":
    main()

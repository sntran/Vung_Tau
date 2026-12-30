#!/usr/bin/env python3
"""Writes the drawings of the goods that the vehicles carry (plan 0037, step 6, R20).

    python tools/world/loads.py               # data/world/drawings/ID.json of each load
    python tools/world/drawings.py sync       # then the orders in data/world/orders.json

Each load is a drawing of World (docs/world-models.md, way 3) of few flat shapes. Its origin is
under its center, and the front is +y. tools/world/wide_level.py puts the loads on the vehicles
in different ways ("loads" in data/world/wide_level.json), with the straps that hold them.
The material "paint" is white: an arrangement gives its color.

No load has a name, a brand, or a logo.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from vehicles import APPROVED, DRAWINGS, box, size, tube  # noqa: E402

USES = "Plan 0037, R20: the goods on a xích lô, a xe ba gác, a xe lam, or a mini truck."
MEMORY = "The large loads that the small vehicles of the town carried (my memory, plan 0037, section 3e and R20)."


def cylinder(radius, length, at, material, sides=8, axis=(0, 0, 1)):
    return {"cylinder": {"radius": radius, "length": length}, "sides": sides, "material": material, "at": list(at), "axis": list(axis)}


def lathe(profile, material, sides=8, at=(0, 0, 0), axis=(0, 0, 1)):
    return {"lathe": {"profile": [list(p) for p in profile]}, "sides": sides, "material": material, "at": list(at), "axis": list(axis)}


def loft(rows, material, sides=8, x=0.0):
    return {"loft": {"rows": [list(r) for r in rows], "x": x}, "sides": sides, "material": material}


def load(ID, what, shapes, sizes, **colors):
    # A role of World for each color: the paint keeps its name, the others are part_02, part_03, ...
    roles = {"paint": "paint"} | {name: f"part_{i + 2:02d}" for i, name in enumerate(colors)}
    shapes = [shape | {"material": roles[shape["material"]]} for shape in shapes]
    used = {shape["material"] for shape in shapes}
    materials = {roles[name]: {"color": color, "roughness": 0.8, "metalness": 0.0} for name, color in ({"paint": "#ffffff"} | colors).items() if roles[name] in used}
    order = {"name": ID, "kind": "prop", "sources": [MEMORY, "No name and no brand on the model."], "materials": materials,
             "parts": {"goods": {"shapes": shapes}}, "nodes": [{"name": "goods", "part": "goods"}]}
    return {"id": ID, "what": what, "way": "drawing", "order": {"blueprint": "drawing", "options": {"drawing": order}}, "sources": [],
            "sizes": {k: size(v) for k, v in zip(("width", "length", "height"), sizes)}, "looks": [], "status": "Check",
            "approved": APPROVED, "levels": ["far"], "impostor": False, "raw": True, "uses": USES}


def wardrobe():
    """A wardrobe of two doors, one with a mirror."""
    shapes = [box((-0.55, -0.25, 0.0), (0.55, 0.23, 0.08), "dark"), box((-0.55, -0.25, 0.08), (0.55, 0.23, 1.78), "wood"),
              box((-0.57, -0.27, 1.78), (0.57, 0.27, 1.82), "edge"), box((-0.53, 0.23, 0.1), (-0.008, 0.25, 1.76), "door"),
              box((0.008, 0.23, 0.1), (0.53, 0.25, 1.76), "door"), box((0.08, 0.25, 0.35), (0.46, 0.256, 1.6), "mirror"),
              box((-0.06, 0.25, 0.86), (-0.035, 0.275, 1.0), "dark"), box((0.035, 0.25, 0.86), (0.06, 0.275, 1.0), "dark")]
    return load("hang_tu_ao", "Tủ áo: a wardrobe of two doors", shapes, (1.14, 0.54, 1.82), wood="#6e4a2f", edge="#573820", door="#7d5637", mirror="#a9b8bd", dark="#2f221a")


def mattress():
    """A foam mattress that lies flat, in a cloth with stripes."""
    shapes = [box((-0.5, -0.95, 0.0), (0.5, 0.95, 0.16), "cloth", round=0.06)]
    shapes += [box((-0.505, y - 0.045, -0.004), (0.505, y + 0.045, 0.164), "stripe") for y in (-0.72, -0.36, 0.0, 0.36, 0.72)]
    return load("hang_nem", "Nệm: a foam mattress", shapes, (1.01, 1.9, 0.17), cloth="#c7cbd0", stripe="#6f86a8")


def refrigerator():
    """A refrigerator of two doors with no name."""
    shapes = [box((-0.28, -0.3, 0.0), (0.28, 0.24, 1.48), "back"), box((-0.29, 0.24, 0.05), (0.29, 0.3, 0.98), "door"),
              box((-0.29, 0.24, 1.0), (0.29, 0.3, 1.47), "door"), box((-0.25, 0.3, 0.7), (-0.225, 0.33, 0.95), "dark"),
              box((-0.25, 0.3, 1.03), (-0.225, 0.33, 1.22), "dark"), box((-0.22, -0.33, 0.25), (0.22, -0.3, 1.3), "dark")]
    return load("hang_tu_lanh", "Tủ lạnh: a refrigerator", shapes, (0.58, 0.66, 1.48), back="#b9bfc0", door="#d5d9d8", dark="#3b3e40")


def pipes():
    """A bundle of plastic pipes of 3.9 m, with a red cloth at the back end."""
    r, shapes = 0.055, []
    places = [(-0.165, r), (-0.055, r), (0.055, r), (0.165, r), (-0.11, r * 2.75), (0.0, r * 2.75), (0.11, r * 2.75), (-0.055, r * 4.5), (0.055, r * 4.5)]
    for i, (x, z) in enumerate(places):
        shift = 0.05 * ((i * 7) % 5 - 2)
        shapes.append(cylinder(r, 3.9, (x, -1.95 + shift, z), "blue" if i in (1, 5, 8) else "grey", 6, (0, 1, 0)))
        shapes.append(cylinder(r * 0.78, 3.904, (x, -1.952 + shift, z), "hole", 5, (0, 1, 0)))
    for y in (-1.2, 0.0, 1.2):
        shapes.append({"tube": {"line": [[-0.225, y, 0.0], [-0.225, y, 0.1], [-0.12, y, 0.3], [0.12, y, 0.3], [0.225, y, 0.1], [0.225, y, 0.0]], "radius": 0.008},
                       "sides": 3, "material": "rope"})
    shapes.append({"rings": {"rings": [[[-0.1, -2.0, 0.26], [0.12, -2.0, 0.28], [0.12, -1.98, 0.28], [-0.1, -1.98, 0.26]],
                                       [[-0.13, -2.05, 0.02], [0.1, -2.06, 0.0], [0.1, -2.04, 0.0], [-0.13, -2.03, 0.02]]]}, "material": "cloth"})
    return load("hang_ong_nuoc", "Ống nước: long plastic pipes in a bundle", shapes, (0.45, 4.1, 0.31), grey="#a3a8a8", blue="#4e7fa6", hole="#2f3335", rope="#c9a54a", cloth="#b8322a")


def sack():
    """A sack of rice that lies flat."""
    shapes = [loft([[-0.37, 0.05, 0.12, 0.15, 3], [-0.28, 0.0, 0.17, 0.215, 3], [0.0, 0.0, 0.19, 0.23, 3], [0.28, 0.0, 0.17, 0.215, 3], [0.37, 0.05, 0.12, 0.15, 3]], "cloth", 10),
              loft([[-0.075, -0.003, 0.194, 0.234, 3], [0.075, -0.003, 0.194, 0.234, 3]], "paint", 10)]
    return load("hang_bao_gao", "Bao gạo: a sack of rice", shapes, (0.47, 0.74, 0.19), cloth="#d9d3bf")


def crates():
    """Three plastic crates one over the other, with the bottles in the top one."""
    shapes = []
    for i in range(3):
        z = 0.27 * i
        shapes += [box((-0.21, -0.15, z), (0.21, 0.15, z + 0.262), "paint")]
        shapes += [box((-0.14, -0.153, z + 0.1), (0.14, 0.153, z + 0.2), "dark"), box((-0.213, -0.09, z + 0.1), (0.213, 0.09, z + 0.2), "dark")]
    shapes.append(box((-0.19, -0.13, 0.79), (0.19, 0.13, 0.805), "dark"))
    for x in (-0.14, -0.047, 0.047, 0.14):
        for y in (-0.075, 0.075):
            shapes.append(box((x - 0.022, y - 0.022, 0.8), (x + 0.022, y + 0.022, 0.87), "glass"))
    return load("hang_ket_nuoc", "Két chai: three crates of bottles in a stack", shapes, (0.43, 0.31, 0.91), dark="#33302c", glass="#4c5b2c")


def gas_bottle():
    """A gas bottle for a kitchen, with its collar."""
    shapes = [lathe([[0.0, 0.0], [0.125, 0.0], [0.125, 0.04], [0.15, 0.07], [0.15, 0.4], [0.11, 0.475], [0.0, 0.5]], "paint", 10),
              lathe([[0.085, 0.47], [0.095, 0.58]], "paint", 8), cylinder(0.03, 0.1, (0, 0, 0.48), "metal", 5)]
    return load("hang_binh_ga", "Bình ga: a gas bottle for a kitchen", shapes, (0.3, 0.3, 0.58), metal="#8d8a80")


def fish_basket():
    """A plastic basket with fish on ice."""
    shapes = [lathe([[0.0, 0.0], [0.24, 0.0], [0.31, 0.3], [0.325, 0.3], [0.325, 0.325], [0.29, 0.325], [0.28, 0.27]], "paint", 12),
              lathe([[0.29, 0.285], [0.15, 0.35], [0.0, 0.365]], "ice", 12)]
    for i, (x, y, turn) in enumerate(((-0.12, 0.05, 20), (0.0, -0.1, 65), (0.1, 0.09, -30), (0.03, 0.02, 100), (-0.08, -0.13, -15))):
        a = math.radians(turn)
        c, s = math.cos(a), math.sin(a)

        def at(along, side, up, x=x, y=y, c=c, s=s, i=i):
            return [x + along * s + side * c, y + along * c - side * s, 0.35 + 0.012 * (i % 3) + up]
        shapes.append({"rings": {"rings": [[at(-0.13, -0.03, 0.02), at(-0.13, 0.03, 0.02), at(-0.13, 0.03, 0.028), at(-0.13, -0.03, 0.028)],
                                           [at(-0.085, -0.008, 0.01), at(-0.085, 0.008, 0.01), at(-0.085, 0.008, 0.03), at(-0.085, -0.008, 0.03)],
                                           [at(0.02, -0.035, 0.0), at(0.02, 0.035, 0.0), at(0.02, 0.02, 0.045), at(0.02, -0.02, 0.045)],
                                           [at(0.13, -0.006, 0.012), at(0.13, 0.006, 0.012), at(0.13, 0.006, 0.025), at(0.13, -0.006, 0.025)]]},
                       "material": "fish" if i % 2 else "fish_dark"})
    return load("hang_ro_ca", "Rổ cá: a basket of fish on ice", shapes, (0.65, 0.65, 0.4), ice="#dfe7ea", fish="#a9b2b4", fish_dark="#66747c")


def vegetables():
    """Bundles of green vegetables in a low pile."""
    shapes = []
    for i, (x, z, way) in enumerate(((-0.23, 0.11, 1), (0.0, 0.11, -1), (0.23, 0.11, 1), (-0.12, 0.29, -1), (0.12, 0.29, 1))):
        profile = [[0.0, -0.3], [0.055, -0.29], [0.05, -0.1], [0.125, 0.2], [0.07, 0.34], [0.0, 0.35]]
        shapes.append(lathe(profile, "leaf" if i % 3 else "leaf_dark", 6, (x, 0.0, z), (0, way, 0)))
        shapes.append(lathe([[0.058, -0.17], [0.058, -0.12]], "tie", 6, (x, 0.0, z), (0, way, 0)))
    return load("hang_rau", "Bó rau: bundles of green vegetables", shapes, (0.71, 0.7, 0.42), leaf="#4a692f", leaf_dark="#39542a", tie="#c8b98a")


def foam_box():
    """A white foam box with its lid and a tape around it."""
    shapes = [box((-0.29, -0.2, 0.0), (0.29, 0.2, 0.27), "foam"), box((-0.305, -0.215, 0.27), (0.305, 0.215, 0.35), "foam"),
              box((-0.03, -0.218, -0.001), (0.03, 0.218, 0.353), "tape")]
    return load("hang_thung_xop", "Thùng xốp: a white foam box", shapes, (0.61, 0.44, 0.35), foam="#dcdeda", tape="#b99a63")


def chairs():
    """Fourteen plastic chairs, one in the other."""
    shapes = [box((x - 0.018, y - 0.018, 0.0), (x + 0.018, y + 0.018, 0.4), "paint") for x in (-0.19, 0.19) for y in (-0.19, 0.19)]
    for i in range(14):
        z = 0.4 + 0.055 * i
        shapes.append(box((-0.21, -0.21, z), (0.21, 0.21, z + 0.022), "paint" if i % 2 == 0 else "shade"))
        shapes.append({"rings": {"rings": [[[-0.2, -0.21, z], [0.2, -0.21, z], [0.2, -0.185, z], [-0.2, -0.185, z]],
                                           [[-0.18, -0.29, z + 0.38], [0.18, -0.29, z + 0.38], [0.18, -0.272, z + 0.38], [-0.18, -0.272, z + 0.38]]]},
                       "material": "paint" if i % 2 == 0 else "shade"})
    return load("hang_ghe_nhua", "Ghế nhựa: a high stack of plastic chairs", shapes, (0.42, 0.5, 1.5), shade="#c9c9c9")


def chicken_cage():
    """A low cage of bamboo with two chickens."""
    w, d, h = 0.42, 0.26, 0.3
    shapes = [box((-w, -d, 0.0), (w, d, 0.02), "bamboo"), *[box((-w, y - 0.012, h - 0.02), (w, y + 0.012, h), "bamboo") for y in (-d, -0.09, 0.09, d)]]
    shapes += [box((x - 0.012, -d, h - 0.02), (x + 0.012, d, h), "bamboo") for x in (-w, w)]
    shapes += [tube([[x, y, 0.01], [x, y, h - 0.01]], 0.007, "bamboo", 3) for y in (-d, d) for x in (-0.42, -0.21, 0.0, 0.21, 0.42)]
    shapes += [tube([[x, y, 0.01], [x, y, h - 0.01]], 0.007, "bamboo", 3) for x in (-w, w) for y in (-0.1, 0.1)]
    for x, y, way in ((-0.18, 0.03, 1), (0.16, -0.04, -1)):
        color = "hen" if way > 0 else "hen_dark"
        shapes.append(loft([[y - way * 0.13, 0.16, 0.19, 0.012, 2], [y - way * 0.05, 0.05, 0.18, 0.06, 2], [y + way * 0.05, 0.05, 0.17, 0.06, 2],
                            [y + way * 0.09, 0.13, 0.25, 0.028, 2], [y + way * 0.13, 0.21, 0.23, 0.008, 2]], color, 6, x))
        shapes.append(box((x - 0.006, y + way * 0.09 - 0.02, 0.245), (x + 0.006, y + way * 0.09 + 0.02, 0.27), "comb"))
    return load("hang_long_ga", "Lồng gà: a cage with chickens", shapes, (0.86, 0.54, 0.3), bamboo="#a98d5a", hen="#9a5a2c", hen_dark="#4d3324", comb="#a8231f")


def egg_trays():
    """Six paper trays of eggs, one on the other, with the eggs of the top tray."""
    shapes = [box((-0.15, -0.15, 0.0), (0.15, 0.15, 0.02), "paper")]
    for i in range(6):
        z = 0.02 + 0.0758 * i
        shapes.append(box((-0.135, -0.135, z), (0.135, 0.135, z + 0.055), "egg" if i % 3 else "egg_white"))
        shapes.append(box((-0.15, -0.15, z + 0.055), (0.15, 0.15, z + 0.0758), "paper"))
    for x in (-0.1, -0.035, 0.035, 0.1):
        for y in (-0.1, -0.035, 0.035, 0.1):
            shapes.append(lathe([[0.022, 0.0], [0.02, 0.022], [0.0, 0.04]], "egg" if (x > 0) == (y > 0) else "egg_white", 4, (x, y, 0.475)))
    return load("hang_khay_trung", "Khay trứng: paper trays of eggs", shapes, (0.3, 0.3, 0.52), paper="#8f8779", egg="#c79a72", egg_white="#ddd5c4")


def glass_sheet():
    """A sheet of glass that stands on its long edge, with two stickers of paper."""
    shapes = [box((-0.004, -0.55, 0.0), (0.004, 0.55, 0.85), "glass"), box((-0.0055, -0.55, 0.0), (0.0055, 0.55, 0.012), "edge"),
              box((-0.0055, -0.55, 0.838), (0.0055, 0.55, 0.85), "edge"), box((-0.0055, -0.55, 0.0), (0.0055, -0.538, 0.85), "edge"),
              box((-0.0055, 0.538, 0.0), (0.0055, 0.55, 0.85), "edge"), box((-0.0052, -0.07, 0.36), (0.0052, 0.07, 0.46), "paper"),
              {"rings": {"rings": [[[-0.0052, -0.4, 0.2], [0.0052, -0.4, 0.2], [0.0052, -0.34, 0.2], [-0.0052, -0.34, 0.2]],
                                   [[-0.0052, 0.05, 0.75], [0.0052, 0.05, 0.75], [0.0052, 0.11, 0.75], [-0.0052, 0.11, 0.75]]]}, "material": "shine"}]
    return load("hang_kinh", "Tấm kính: a sheet of glass", shapes, (0.02, 1.1, 0.85), glass="#9db8b8", edge="#3f6d62", paper="#d8d2bf", shine="#c6d6d6")


def balloons():
    """A bundle of balloons on their strings."""
    shapes, colors = [], ("red", "yellow", "blue", "pink", "green")
    places = [(0.0, 0.0, 1.02), (0.2, 0.05, 0.92), (-0.2, 0.03, 0.95), (0.05, 0.22, 0.9), (-0.03, -0.22, 0.92), (0.17, -0.16, 1.12), (-0.17, 0.17, 1.14),
              (0.12, 0.16, 1.24), (-0.14, -0.13, 1.22), (0.0, 0.02, 1.38), (0.22, 0.0, 0.7), (-0.18, -0.12, 0.7)]
    for i, (x, y, z) in enumerate(places):
        r = 0.13
        shapes.append(lathe([[0.0, -r * 1.1], [r * 0.7, -r * 0.62], [r, r * 0.12], [r * 0.68, r * 0.78], [0.0, r]], colors[i % 5], 9, (x, y, z)))
        if i % 2 == 0:
            shapes.append(tube([[0.0, 0.0, 0.0], [x, y, z - r]], 0.003, "string", 3))
    return load("hang_bong_bong", "Bong bóng: a bundle of balloons", shapes, (0.7, 0.7, 1.51), red="#b5302b", yellow="#d3a22f", blue="#2f62a3", pink="#c9698a", green="#3c8452", string="#cfcabb")


def baskets():
    """Bamboo baskets of two sizes, one in the other."""
    shapes = []
    for i in range(6):
        z = 0.09 * i
        shapes.append(lathe([[0.0, z], [0.2, z], [0.3, z + 0.2], [0.315, z + 0.2], [0.315, z + 0.222], [0.285, z + 0.222], [0.19, z + 0.03]], "bamboo" if i % 2 else "bamboo_dark", 10))
    for i in range(5):
        z = 0.68 + 0.05 * i
        shapes.append(lathe([[0.0, z], [0.14, z], [0.22, z + 0.12], [0.235, z + 0.12], [0.235, z + 0.14], [0.2, z + 0.14]], "bamboo_dark" if i % 2 else "bamboo", 8))
    return load("hang_ro_tre", "Rổ tre: bamboo baskets, one in the other", shapes, (0.63, 0.63, 1.02), bamboo="#b0925a", bamboo_dark="#8d7040")


def suitcase():
    """A suitcase that stands on its wheels, with its long handle out."""
    shapes = [box((-0.2, -0.13, 0.05), (0.2, 0.13, 0.64), "paint", round=0.05), box((-0.203, -0.006, 0.06), (0.203, 0.006, 0.63), "dark"),
              box((-0.06, -0.012, 0.64), (0.06, 0.012, 0.665), "dark")]
    shapes += [box((x - 0.016, y - 0.02, 0.0), (x + 0.016, y + 0.02, 0.05), "dark") for x in (-0.15, 0.15) for y in (-0.08, 0.08)]
    shapes += [box((x - 0.17, 0.13, 0.12), (x + 0.17, 0.134, 0.13), "dark") for x in (0.0,)]
    shapes += [tube([[-0.09, -0.115, 0.6], [-0.09, -0.115, 0.97], [0.09, -0.115, 0.97], [0.09, -0.115, 0.6]], 0.009, "metal", 4)]
    return load("hanh_ly_vali", "Vali: a suitcase on wheels", shapes, (0.41, 0.26, 0.98), dark="#26282b", metal="#9a9c9d")


def travel_bag():
    """A soft travel bag with two handles, and a plastic bag of fruit beside it."""
    shapes = [loft([[-0.27, 0.03, 0.22, 0.1, 3], [-0.2, 0.0, 0.29, 0.14, 3], [0.2, 0.0, 0.29, 0.14, 3], [0.27, 0.03, 0.22, 0.1, 3]], "paint", 10),
              tube([[0.05, -0.12, 0.24], [0.06, -0.08, 0.38], [0.06, 0.08, 0.38], [0.05, 0.12, 0.24]], 0.012, "strap", 4),
              tube([[-0.05, -0.12, 0.24], [-0.06, -0.08, 0.37], [-0.06, 0.08, 0.37], [-0.05, 0.12, 0.24]], 0.012, "strap", 4),
              lathe([[0.0, 0.0], [0.09, 0.01], [0.11, 0.1], [0.06, 0.2], [0.02, 0.24], [0.035, 0.3]], "plastic", 7, (0.27, 0.05, 0.0))]
    return load("hanh_ly_tui", "Túi du lịch: a travel bag, and a plastic bag", shapes, (0.52, 0.54, 0.39), strap="#3a332c", plastic="#b8423a")


def dog():
    """A small brown dog that stands, with its mouth open to the wind."""
    def leg(y, x):
        return tube([[x, y, 0.0], [x, y - 0.012, 0.13], [x * 0.95, y, 0.24]], 0.018, "fur", 4)
    shapes = [loft([[-0.24, 0.24, 0.35, 0.05, 2], [-0.18, 0.2, 0.39, 0.075, 2], [0.02, 0.19, 0.39, 0.075, 2], [0.14, 0.17, 0.41, 0.085, 2], [0.2, 0.25, 0.45, 0.06, 2]], "fur", 8),
              loft([[0.14, 0.32, 0.44, 0.055, 2], [0.2, 0.38, 0.54, 0.055, 2], [0.23, 0.42, 0.57, 0.05, 2]], "fur", 6),
              loft([[0.17, 0.46, 0.58, 0.05, 2], [0.24, 0.45, 0.6, 0.062, 2], [0.29, 0.46, 0.57, 0.05, 2], [0.32, 0.47, 0.535, 0.03, 2], [0.4, 0.475, 0.52, 0.02, 2]], "fur", 7),
              box((-0.012, 0.395, 0.498), (0.012, 0.41, 0.52), "dark"), box((-0.012, 0.29, 0.437), (0.012, 0.385, 0.447), "tongue"),
              box((-0.02, 0.27, 0.452), (0.02, 0.37, 0.463), "fur")]
    for x in (-0.034, 0.034):
        shapes += [leg(0.15, x), leg(-0.18, x), box((x - 0.007, 0.305, 0.545), (x + 0.007, 0.32, 0.557), "dark"),
                   {"rings": {"rings": [[[x * 1.4 - 0.018, 0.2, 0.585], [x * 1.4 + 0.018, 0.2, 0.585], [x * 1.4 + 0.018, 0.225, 0.585], [x * 1.4 - 0.018, 0.225, 0.585]],
                                        [[x * 1.55 - 0.003, 0.19, 0.66], [x * 1.55 + 0.003, 0.19, 0.66], [x * 1.55 + 0.003, 0.2, 0.66], [x * 1.55 - 0.003, 0.2, 0.66]]]}, "material": "fur_dark"}]
    shapes.append(tube([[0.0, -0.23, 0.33], [0.0, -0.3, 0.4], [0.0, -0.29, 0.5], [0.0, -0.23, 0.52]], 0.016, "fur_dark", 4))
    return load("hang_con_cho", "Con chó: a small dog that rides with its owner", shapes, (0.17, 0.72, 0.66), fur="#9a6a3c", fur_dark="#5f3f26", dark="#1d1714", tongue="#b85a5a")


MADE = [wardrobe, mattress, refrigerator, pipes, sack, crates, gas_bottle, fish_basket, vegetables, foam_box, chairs, chicken_cage,
        egg_trays, glass_sheet, balloons, baskets, dog, suitcase, travel_bag]


def main(argv=None) -> int:
    names = set(argv if argv is not None else sys.argv[1:])
    for make in MADE:
        made = make()
        if names and made["id"] not in names:
            continue
        text = json.dumps(json.loads(json.dumps(made), parse_float=lambda x: round(float(x), 4)), ensure_ascii=False, indent="\t") + "\n"
        (DRAWINGS / f"{made['id']}.json").write_text(text, encoding="utf-8")
        print(made["id"])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

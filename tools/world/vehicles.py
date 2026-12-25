#!/usr/bin/env python3
"""Writes the drawings of the vehicles of the traffic (plan 0037, step 4, R12).

    python tools/world/vehicles.py            # data/world/drawings/ID.json of each vehicle
    python tools/world/drawings.py sync       # then the orders in data/world/orders.json

Each vehicle is a drawing of World (docs/world-models.md, way 3): a body, and each wheel
in a node of its own with a joint, so that the game turns it. The front is +y, the origin
is on the ground at the center. The bodies of the cars, the truck, and the van are
sculptures with a picture (the windows, the doors, the lamps, and the driver are in the
picture, so the mesh needs few triangles). The open vehicles (xích lô, xe ba gác, xe lam,
the tourist car, and the bicycle) are tubes, boxes, and lofts.

The metal of the picture is the mask of the paint: 1 where the game gives the color of
the vehicle, 0 in the other places (shaders/vehicle.gdshader).
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DRAWINGS = ROOT / "data" / "world" / "drawings"
#: The owner approved the values with the status Check (plan 0037, section 0).
APPROVED = "2026-12-24, plan 0037"

SIDE = {"axis": [1, 0, 0], "up": [0, 0, 1]}      # an outline [y, z]
FRONT = {"axis": [0, 1, 0], "up": [0, 0, 1]}     # an outline [-x, z]
GLASS, BLACK, DARK = "#182028", "#17181a", "#2a2b2d"
LAMP, RED, PLATE, CHROME = "#e6ebee", "#a01016", "#f1f1ec", "#aeb2b5"


# --- The sculptures --------------------------------------------------------------

def edit(shape, size, at=(0, 0, 0), color="#ffffff", paint=False, **more):
    e = {"shape": shape, "size": size, "at": list(at), "material": "part_01", "color": color,
         "metal": 1.0 if paint else 0.0, "roughness": more.pop("roughness", 0.35 if paint else 0.7)}
    e.update(more)
    return e


def side(outline, half, **more):
    return edit("extrude", {"outline": outline, "depth": 2 * half, **({"smooth": more.pop("smooth")} if "smooth" in more else {})},
                **SIDE, **more)


def on_side(outline, x, color, **more):
    """A paint on the two sides of the body: an outline [y, z]."""
    return edit("extrude", {"outline": outline, "depth": 0.5}, at=(x + 0.05, 0, 0), color=color, mode="paint", mirror="x",
                blend=more.pop("blend", 0.008), **SIDE, **more)


def on_front(outline, y, color, depth=0.9, **more):
    """A paint on the front or the back: an outline [x, z], from y - depth / 2 to y + depth / 2."""
    return edit("extrude", {"outline": [[-x, z] for x, z in outline], "depth": depth}, at=(0, y, 0), color=color, mode="paint",
                blend=more.pop("blend", 0.008), **FRONT, **more)


def both(outline):
    """The outline [x, z] of the right side, with its mirror."""
    return outline + [[-x, z] for x, z in reversed(outline)]


def seam(y0, z0, y1, z1, x, half=0.007):
    """A line on the two sides: the edge of a door."""
    long = math.hypot(y1 - y0, z1 - z0)
    ny, nz = -(z1 - z0) / long * half, (y1 - y0) / long * half
    return on_side([[y0 - ny, z0 - nz], [y1 - ny, z1 - nz], [y1 + ny, z1 + nz], [y0 + ny, z0 + nz]], x, "#55575a", blend=0.004)


def driver(x, y, z, shirt="#5b6f86"):
    """The driver behind the glass of the front: the shoulders and the head."""
    return [edit("ellipsoid", [0.2, 0.35, 0.14], (x, y, z - 0.21), shirt, mode="paint", blend=0.02, opacity=0.8),
            edit("ellipsoid", [0.085, 0.35, 0.11], (x, y, z), "#8a6248", mode="paint", blend=0.015, opacity=0.85),
            edit("ellipsoid", [0.09, 0.35, 0.05], (x, y, z + 0.09), "#1c1815", mode="paint", blend=0.015, opacity=0.9)]


def lamps(front_y, front_z, back_y, back_z, x, wide=0.17, high=0.07, back_wide=0.07, back_high=0.13):
    return [edit("ellipsoid", [wide * 1.14, 0.3, high * 1.25], (x, front_y, front_z), DARK, mode="paint", mirror="x", blend=0.008),
            edit("ellipsoid", [wide, 0.3, high], (x, front_y, front_z), LAMP, mode="paint", mirror="x", blend=0.008, glow=0.15, roughness=0.1),
            edit("round_box", [back_wide, 0.25, back_high, 0.03], (x, back_y, back_z), RED, mode="paint", mirror="x", blend=0.008, glow=0.15,
                 roughness=0.2)]


def plates(front_y, front_z, back_y, back_z):
    return [edit("box", [0.2, 0.12, 0.05], (0, front_y, front_z), PLATE, mode="paint", blend=0.004),
            edit("box", [0.16, 0.12, 0.09], (0, back_y, back_z), PLATE, mode="paint", blend=0.004)]


def wheel_houses(axles, radius, x):
    return [edit("cylinder", [radius * 1.2, 0.16], (x, y, radius * 1.04), BLACK, axis=[1, 0, 0], mirror="x", mode="subtract", blend=0.015,
                 roughness=0.95) for y in axles]


def body(edits, near=4000, mid=1650, far=460, picture=512):
    return {"sculpt": {"edits": edits, "dirt": 0.3, "wear": 0.05, "cells": {"near": 0.028, "mid": 0.032, "far": 0.05},
                       "budget": {"near": near, "mid": mid, "far": far}, "bake": {"near": 512, "mid": picture, "far": 256}}}


# --- The parts of flat shapes ----------------------------------------------------

def box(a, b, material, **more):
    return {"box": {"from": list(a), "to": list(b)}, "material": material, **more}


def tube(line, radius, material, sides=5):
    return {"tube": {"line": [list(p) for p in line], "radius": radius}, "sides": sides, "material": material}


def mirrored(line):
    return [line, [[-x, y, z] for x, y, z in line]]


def tubes(line, radius, material, sides=5):
    return [tube(l, radius, material, sides) for l in mirrored(line)]


def car_wheel(radius, wide, hub="#b4b7ba"):
    """A tire and its disc: the axle is the x of the model, z of the lathe."""
    r, w = radius, wide / 2.0
    return {"shapes": [
        {"lathe": {"profile": [[r * 0.62, w * 0.9], [r * 0.93, w], [r, w * 0.6], [r, -w * 0.6], [r * 0.93, -w], [r * 0.62, -w * 0.9]]}, "ring": True, "sides": 28,
         "material": "tire", "axis": [1, 0, 0]},
        {"lathe": {"profile": [[r * 0.64, -w * 0.9], [r * 0.5, -w * 0.5], [r * 0.2, -w * 0.75], [0.0, -w * 0.75]]}, "sides": 20, "material": "rim", "axis": [1, 0, 0]},
        {"lathe": {"profile": [[0.0, w * 0.75], [r * 0.2, w * 0.75], [r * 0.5, w * 0.5], [r * 0.64, w * 0.9]]}, "sides": 20, "material": "rim", "axis": [1, 0, 0]}]}


def spoke_wheel(radius, tire, spokes=10):
    """A thin tire on spokes. A spoke is a flat strip."""
    r = radius
    shapes = [{"lathe": {"profile": [[r, 0.0], [r - tire, -tire], [r - 2 * tire, 0.0], [r - tire, tire]]}, "ring": True, "sides": 32, "material": "tire",
               "axis": [1, 0, 0]},
              {"cylinder": {"radius": 0.03, "length": 0.09}, "sides": 6, "material": "metal", "at": [-0.045, 0, 0], "axis": [1, 0, 0]}]
    for i in range(spokes):
        a = math.tau * i / spokes
        c, s = math.cos(a), math.sin(a)
        reach = r - 1.6 * tire
        shapes.append(tube([[0.0, 0.03 * c, 0.03 * s], [0.0, reach * c, reach * s]], 0.0035, "metal", 3))
    return {"shapes": shapes}


def wheel_node(name, part, at, role="spin", limits=(-180, 180), to="body"):
    return {"name": name, "part": part, "to": to, "at": {"at": list(at), "axis": [1, 0, 0], "up": [0, 0, 1]},
            "port": {"at": [0, 0, 0], "axis": [1, 0, 0], "up": [0, 0, 1]}, "joint": {"kind": "hinge", "role": role, "limits": list(limits)}}


MATERIALS = {
    "part_01": {"color": "#ffffff", "roughness": 0.6, "metalness": 0.0},
    "paint": {"color": "#ffffff", "roughness": 0.45, "metalness": 0.0},
    "tire": {"color": "#1a1a1b", "roughness": 0.95, "metalness": 0.0},
    "rim": {"color": "#8f9396", "roughness": 0.5, "metalness": 0.0},
    "metal": {"color": "#7d7a74", "roughness": 0.6, "metalness": 0.0},
}


def drawing(name, parts, nodes, sources, **colors):
    used = {shape["material"] for part in parts.values() for shape in part["shapes"]} | {"part_01"}
    materials = {role: dict(MATERIALS[role]) for role in MATERIALS if role in used}
    for role, color in colors.items():
        materials[role] = {"color": color, "roughness": 0.8, "metalness": 0.0}
    return {"name": name, "kind": "vehicle", "sources": sources, "materials": materials, "parts": parts, "nodes": nodes}


def vehicle(ID, what, uses, order, sizes, status="Check", sources=()):
    return {"id": ID, "what": what, "way": "drawing", "order": {"blueprint": "drawing", "options": {"drawing": order}},
            "sources": list(sources), "sizes": sizes, "looks": [], "status": status, "approved": APPROVED,
            "levels": ["mid", "far"], "impostor": True, "pictures": "compressed", "raw": True, "uses": uses}


def size(value, source="estimate (no source)", unit="m"):
    return {"value": value, "unit": unit, "source": source}


SHEET = "the sheet of the maker (plan 0037, section 10)"
STREET_PHOTOS = "The photos of Trương Công Định and Lê Hồng Phong of 2025 (Mapillary, CC BY-SA 4.0, docs/reference/mapillary/) show these vehicles."


def on_wheels(name, edits, axles, radius, wide, x, what, **budget):
    nodes = [{"name": "body", "skill": body(edits, **budget)}]
    for y, end in zip(axles, ("front", "rear")):
        for side_x, side_name in ((-x, "l"), (x, "r")):
            nodes.append(wheel_node(f"{end}_wheel_{side_name}", "wheel", (side_x, y, radius)))
    return drawing(name, {"wheel": car_wheel(radius, wide)}, nodes, [what, STREET_PHOTOS, "No badge and no name on the model."])


# --- The vehicles ----------------------------------------------------------------

def mini_truck():
    """Xe tải nhỏ: a cab over the front wheels and a short flat bed with low sides."""
    r, front, rear = 0.27, 0.95, -0.89
    cab = [[1.54, 0.34], [1.6, 0.5], [1.62, 0.8], [1.58, 0.98], [1.31, 1.62], [1.2, 1.72], [0.62, 1.75], [0.52, 1.7], [0.5, 0.36]]
    e = [side(cab, 0.69, paint=True, smooth=1),
         edit("extrude", {"outline": both([[0.6, 0.3], [0.69, 0.55], [0.69, 0.95], [0.6, 1.66], [0.54, 1.8]]), "depth": 5.0}, mode="crop", blend=0.03,
              paint=True, **FRONT),
         edit("extrude", {"outline": both([[0.62, -2.0], [0.69, -1.9], [0.69, 1.35], [0.58, 1.6], [0.4, 1.66]]), "depth": 4.0}, at=(0, 0, 1.0),
              mode="crop", blend=0.03, paint=True)]
    # The frame under the bed, the floor of the bed, and its low sides.
    e += [edit("box", [0.32, 1.02, 0.07], (0, -0.55, 0.47), DARK), edit("box", [0.67, 1.03, 0.03], (0, -0.58, 0.63), "#e4e4e0", paint=True),
          edit("box", [0.018, 1.03, 0.14], (0.655, -0.58, 0.8), paint=True, mirror="x"),
          edit("box", [0.67, 0.018, 0.14], (0, -1.595, 0.8), paint=True), edit("box", [0.67, 0.018, 0.18], (0, 0.44, 0.84), paint=True),
          edit("box", [0.62, 0.99, 0.02], (0, -0.58, 0.665), "#8d8c86", mode="paint", blend=0.006, roughness=0.9)]
    e += [edit("box", [0.024, 0.012, 0.15], (0.655, y, 0.8), "#9d9e9c", mirror="x", mode="paint", blend=0.004) for y in (-1.2, -0.58, 0.04)]
    e += [on_front(both([[0.57, 0.98], [0.56, 1.3], [0.52, 1.6]]), 1.45, GLASS, 0.62, roughness=0.08),
          *driver(-0.28, 1.4, 1.3),
          on_side([[1.4, 1.03], [1.2, 1.56], [0.68, 1.6], [0.68, 1.03]], 0.69, GLASS, roughness=0.08), seam(1.34, 0.4, 1.4, 1.0, 0.69), seam(0.6, 0.4, 0.6, 1.62, 0.69),
          edit("box", [0.75, 0.3, 0.09], (0, 1.62, 0.4), DARK, mode="paint", blend=0.008), edit("box", [0.24, 0.3, 0.045], (0, 1.6, 0.66), DARK, mode="paint", blend=0.008),
          *lamps(1.62, 0.68, -9.0, 0.55, 0.5, 0.12, 0.08), *plates(1.62, 0.44, -9.0, 0.5),
          edit("box", [0.6, 0.02, 0.06], (0, -1.6, 0.54), DARK),
          edit("box", [0.07, 0.03, 0.045], (0.5, -1.61, 0.54), RED, mirror="x", mode="paint", blend=0.004, glow=0.15),
          edit("box", [0.13, 0.03, 0.045], (0, -1.61, 0.54), PLATE, mode="paint", blend=0.004),
          edit("round_box", [0.05, 0.02, 0.08, 0.015], (0.77, 1.42, 1.12), BLACK, mirror="x"), *wheel_houses((front, rear), r, 0.68)]
    order = on_wheels("xe_tai_nho", e, (front, rear), r, 0.15, 0.61, "A mini truck of Việt Nam: the cab is over the front wheels, and the bed has low sides.", mid=1700, far=480)
    return vehicle("xe_tai_nho", "Xe tải nhỏ: the mini truck with a short flat bed", "Plan 0037, R12, R17 and R20: the traffic, the trucks along the curb, and the loads.",
                   order, {"length": size(3.24, SHEET), "width": size(1.4, SHEET), "height": size(1.75, SHEET), "wheelbase": size(1.84, SHEET)})


def car(ID, what, uses, long, wide, high, axles, r, profile, plan, section, glass, pillars, doors, shield, rear_glass, details, sizes):
    half = wide / 2
    e = [side(profile, half, paint=True, smooth=2),
         edit("extrude", {"outline": both(plan), "depth": 5.0, "smooth": 1}, at=(0, 0, 0.9), mode="crop", blend=0.05, paint=True),
         edit("extrude", {"outline": both(section), "depth": 8.0, "smooth": 1}, mode="crop", blend=0.03, paint=True, **FRONT),
         on_side(glass, half - 0.12, GLASS, roughness=0.06), *[on_side(p, half - 0.12, "#ffffff", metal=1.0) for p in pillars],
         on_front(shield[1], shield[0], GLASS, shield[2], roughness=0.06), *driver(-half * 0.43, shield[0] - 0.05, shield[3], details.get("shirt", "#5b6f86")),
         on_front(rear_glass[1], rear_glass[0], GLASS, rear_glass[2], roughness=0.06), *[seam(*d, half - 0.05) for d in doors]]
    e += details["edits"]
    e += [edit("box", [half + 0.1, long / 2, 0.035], (0, 0, details["floor"]), BLACK, mode="paint", blend=0.02, roughness=0.95),
          edit("ellipsoid", [0.075, 0.045, 0.06], (half + 0.06, *details["mirror"]), paint=True, mirror="x", blend=0.02), *wheel_houses(axles, r, half - 0.03)]
    order = on_wheels(ID, e, axles, r, 0.19, half - 0.12, what)
    return vehicle(ID, what, uses, order, sizes)


CAR_USES = "Plan 0037, R12 and R17: the traffic, the taxis, and the cars along the curb."


def sedan():
    front, rear = 1.28, -1.27
    profile = [[2.12, 0.19], [2.21, 0.3], [2.23, 0.5], [2.16, 0.67], [2.04, 0.76], [1.63, 0.91], [1.2, 1.01], [0.73, 1.27], [0.3, 1.445], [-0.26, 1.49], [-0.92, 1.44],
               [-1.27, 1.3], [-1.58, 1.16], [-2.08, 1.07], [-2.22, 0.98], [-2.23, 0.55], [-2.18, 0.3], [-2.02, 0.21]]
    return car("xe_con_sedan", "Xe con: a small sedan, the most common car and taxi of the town", CAR_USES, 4.43, 1.73, 1.48, (front, rear), 0.3, profile,
               [[0.5, -2.23], [0.8, -2.1], [0.865, -1.6], [0.865, 1.6], [0.78, 2.06], [0.5, 2.225]],
               [[0.78, 0.1], [0.865, 0.42], [0.865, 0.86], [0.835, 1.0], [0.62, 1.4], [0.3, 1.5]],
               [[1.02, 1.02], [0.36, 1.4], [-0.26, 1.42], [-0.86, 1.38], [-1.4, 1.12], [-1.02, 1.05]], [[[-0.08, 1.0], [-0.18, 1.0], [-0.18, 1.45], [-0.1, 1.45]]],
               [(0.92, 0.3, 0.92, 1.0), (-0.13, 0.3, -0.13, 1.0), (-1.0, 0.55, -1.03, 1.02)],
               (0.76, both([[0.66, 1.03], [0.52, 1.4]]), 0.72, 1.2), (-1.3, both([[0.62, 1.13], [0.52, 1.38]]), 0.6),
               {"floor": 0.2, "mirror": (0.86, 1.06), "edits": [*lamps(2.02, 0.7, -2.14, 0.9, 0.66, 0.2, 0.07, 0.2, 0.08), *plates(2.22, 0.33, -2.23, 0.78),
                                                               edit("round_box", [0.42, 0.2, 0.1, 0.05], (0, 2.2, 0.44), BLACK, mode="paint", blend=0.01)]},
               {"length": size(4.43, SHEET), "width": size(1.73, SHEET), "height": size(1.48, SHEET), "wheelbase": size(2.55, SHEET)})


def hatchback():
    front, rear = 1.17, -1.22
    profile = [[1.7, 0.2], [1.78, 0.34], [1.8, 0.56], [1.74, 0.74], [1.5, 0.9], [1.12, 1.0], [0.6, 1.33], [0.2, 1.46], [-0.4, 1.5], [-1.1, 1.47], [-1.5, 1.38], [-1.7, 1.02],
               [-1.79, 0.8], [-1.8, 0.4], [-1.68, 0.22]]
    return car("xe_con_nho", "Xe con: a small hatchback", CAR_USES, 3.6, 1.6, 1.5, (front, rear), 0.285, profile,
               [[0.5, -1.8], [0.74, -1.66], [0.8, -1.3], [0.8, 1.3], [0.72, 1.66], [0.45, 1.8]],
               [[0.72, 0.1], [0.8, 0.42], [0.8, 0.88], [0.77, 1.0], [0.6, 1.42], [0.3, 1.52]],
               [[0.94, 1.03], [0.4, 1.36], [-0.2, 1.42], [-0.95, 1.4], [-1.32, 1.28], [-1.42, 1.08]],
               [[[-0.2, 1.0], [-0.3, 1.0], [-0.3, 1.46], [-0.21, 1.46]], [[-0.98, 1.0], [-1.1, 1.0], [-1.1, 1.46], [-0.98, 1.46]]],
               [(0.84, 0.3, 0.84, 1.0), (-0.25, 0.3, -0.25, 1.0), (-0.92, 0.62, -1.0, 1.02)],
               (0.66, both([[0.62, 1.04], [0.5, 1.37]]), 0.7, 1.2), (-1.62, both([[0.58, 1.08], [0.5, 1.34]]), 0.5),
               {"floor": 0.2, "mirror": (0.8, 1.06), "shirt": "#b9a184",
                "edits": [*lamps(1.62, 0.72, -1.7, 0.92, 0.6, 0.15, 0.11, 0.09, 0.16), *plates(1.8, 0.36, -1.79, 0.7),
                          edit("round_box", [0.4, 0.2, 0.09, 0.05], (0, 1.78, 0.45), BLACK, mode="paint", blend=0.01)]},
               {"length": size(3.6, SHEET), "width": size(1.6, SHEET), "height": size(1.5, SHEET), "wheelbase": size(2.39, SHEET)})


def seven_seats():
    front, rear = 1.42, -1.33
    profile = [[2.22, 0.24], [2.33, 0.4], [2.36, 0.68], [2.28, 0.88], [1.98, 1.04], [1.45, 1.12], [0.78, 1.55], [0.35, 1.74], [-0.5, 1.79], [-1.7, 1.77], [-2.14, 1.68],
               [-2.28, 1.2], [-2.36, 0.95], [-2.37, 0.44], [-2.24, 0.26]]
    return car("xe_7_cho", "Xe con: a car with 7 seats, also a taxi", CAR_USES, 4.73, 1.83, 1.79, (front, rear), 0.33, profile,
               [[0.6, -2.36], [0.86, -2.2], [0.915, -1.7], [0.915, 1.7], [0.82, 2.16], [0.5, 2.36]],
               [[0.82, 0.14], [0.915, 0.48], [0.915, 1.02], [0.88, 1.15], [0.7, 1.68], [0.35, 1.8]],
               [[1.24, 1.17], [0.62, 1.58], [0.3, 1.68], [-1.6, 1.68], [-2.02, 1.6], [-2.12, 1.2]],
               [[[0.12, 1.1], [0.0, 1.1], [0.0, 1.75], [0.1, 1.75]], [[-0.94, 1.1], [-1.06, 1.1], [-1.06, 1.75], [-0.94, 1.75]]],
               [(1.06, 0.36, 1.06, 1.12), (0.06, 0.36, 0.06, 1.14), (-0.98, 0.36, -1.0, 1.14)],
               (0.95, both([[0.76, 1.17], [0.62, 1.6]]), 0.9, 1.4), (-2.2, both([[0.7, 1.22], [0.6, 1.6]]), 0.5),
               {"floor": 0.23, "mirror": (1.02, 1.2), "shirt": "#7f8a78",
                "edits": [*lamps(2.18, 0.86, -2.3, 1.08, 0.7, 0.2, 0.08, 0.08, 0.22), *plates(2.36, 0.44, -2.36, 0.84),
                          edit("round_box", [0.45, 0.25, 0.12, 0.05], (0, 2.34, 0.6), BLACK, mode="paint", blend=0.01)]},
               {"length": size(4.73, SHEET), "width": size(1.83, SHEET), "height": size(1.79, SHEET), "wheelbase": size(2.75, SHEET)})


def van():
    front, rear = 1.9, -1.85
    profile = [[2.76, 0.28], [2.87, 0.46], [2.89, 0.78], [2.8, 1.0], [2.45, 1.16], [2.12, 1.32], [1.5, 2.1], [1.2, 2.28], [0.6, 2.35], [-2.5, 2.36], [-2.8, 2.28], [-2.88, 1.9],
               [-2.89, 0.5], [-2.8, 0.3]]
    panes = [[[1.02, 1.3], [0.12, 1.3], [0.12, 1.92], [1.02, 1.92]], [[-0.02, 1.3], [-1.22, 1.3], [-1.22, 1.92], [-0.02, 1.92]],
             [[-1.36, 1.3], [-2.62, 1.3], [-2.62, 1.92], [-1.36, 1.92]]]
    e_panes = [on_side(p, 0.9, GLASS, roughness=0.06) for p in panes]
    made = car("xe_16_cho", "Xe 16 chỗ: a van with 16 seats and a high roof", "Plan 0037, R12 and R17: the traffic of the wide streets, and the vans along the curb.",
               5.78, 2.0, 2.36, (front, rear), 0.34, profile,
               [[0.9, -2.89], [1.0, -2.8], [1.0, 2.2], [0.9, 2.66], [0.55, 2.89]],
               [[0.92, 0.16], [1.0, 0.5], [1.0, 1.25], [0.86, 2.2], [0.7, 2.38]],
               [[1.92, 1.32], [1.4, 1.95], [1.16, 1.95], [1.16, 1.32]], [],
               [(1.85, 0.42, 1.85, 1.3), (1.08, 0.42, 1.08, 2.02), (-0.12, 0.42, -0.12, 2.02)],
               (1.72, both([[0.86, 1.36], [0.72, 2.04]]), 1.1, 1.72), (-2.88, both([[0.74, 1.32], [0.66, 1.95]]), 0.3),
               {"floor": 0.28, "mirror": (1.86, 1.42), "shirt": "#dfe2e4",
                "edits": [*e_panes, *lamps(2.72, 0.95, -2.86, 1.2, 0.76, 0.2, 0.11, 0.07, 0.3), *plates(2.89, 0.5, -2.89, 0.7),
                          edit("round_box", [0.45, 0.25, 0.12, 0.05], (0, 2.86, 0.76), BLACK, mode="paint", blend=0.01), seam(-0.12, 1.24, -2.7, 1.24, 0.95)]},
               {"length": size(5.78, SHEET), "width": size(2.0, SHEET), "height": size(2.36, SHEET), "wheelbase": size(3.75, SHEET)})
    return made


# --- The open vehicles -------------------------------------------------------------

def arc(center, radius, a, b, half_width, material, steps=6, half_height=0.006, x=0.0):
    """A bent sheet over a wheel or over a seat: "a" and "b" are degrees from up, to the front."""
    rings = []
    for i in range(steps + 1):
        t = math.radians(a + (b - a) * i / steps)
        points = []
        for side_x, reach in ((-1, half_height), (1, half_height), (1, -half_height), (-1, -half_height)):
            points.append([x + side_x * half_width, center[0] + (radius + reach) * math.sin(t), center[1] + (radius + reach) * math.cos(t)])
        rings.append(points)
    return {"rings": {"rings": rings}, "material": material}


def cushion(y0, y1, z0, z1, half, material, lean=0.0):
    """A seat: a box with round edges."""
    return box((-half, y0, z0), (half, y1, z1), material, round=0.08)


def cyclo():
    """Xích lô: two wheels in front beside the seat of the guest, and the driver high at the back."""
    r, front, rear = 0.33, 0.42, -0.86
    frame = [*tubes([[0.31, 0.98, 0.3], [0.35, 0.45, 0.4], [0.33, -0.03, 0.46], [0.3, -0.06, 1.0]], 0.013, "metal"),
             tube([[-0.5, front, r], [0.5, front, r]], 0.013, "metal"), tube([[0, -0.03, 0.46], [0, -0.44, 0.4]], 0.018, "metal"),
             tube([[0, -0.44, 0.4], [0, -0.63, 1.03]], 0.016, "metal"), tube([[0, -0.05, 0.8], [0, -0.58, 0.88]], 0.016, "metal"),
             *tubes([[0.045, -0.44, 0.4], [0.05, rear, r]], 0.01, "metal", 4), *tubes([[0.04, -0.6, 0.9], [0.05, rear, r]], 0.009, "metal", 4),
             tube([[-0.42, -0.2, 1.06], [-0.36, -0.08, 1.07], [0.36, -0.08, 1.07], [0.42, -0.2, 1.06]], 0.013, "metal"),
             *tubes([[0.34, 0.42, 0.42], [0.36, 0.43, 0.74], [0.34, -0.04, 0.78]], 0.011, "metal", 4)]
    guest = [cushion(0.02, 0.5, 0.5, 0.61, 0.34, "seat"), box((-0.34, -0.05, 0.58), (0.34, 0.04, 1.03), "seat", round=0.08),
             box((-0.35, 0.0, 0.44), (0.35, 0.5, 0.5), "trim"), box((-0.31, 0.72, 0.27), (0.31, 1.06, 0.295), "trim"),
             {"rings": {"rings": [[[-0.33, 0.49, 0.48], [0.33, 0.49, 0.48], [0.33, 0.5, 0.46], [-0.33, 0.5, 0.46]],
                                  [[-0.31, 0.74, 0.29], [0.31, 0.74, 0.29], [0.31, 0.75, 0.27], [-0.31, 0.75, 0.27]]]}, "material": "trim"}]
    hood = [arc((0.12, 1.02), 0.53, -88, 42, 0.41, "cloth", 8, 0.008), *tubes([[0.41, 0.02, 0.98], [0.42, 0.2, 1.3], [0.42, 0.47, 1.4]], 0.007, "metal", 4)]
    guards = []
    for x in (-0.5, 0.5):
        guards.append(arc((front, r), r + 0.035, -75, 40, 0.035, "metal", 5, 0.003, x))
    guards.append(arc((rear, r), r + 0.03, -100, 35, 0.03, "metal", 5, 0.003))
    saddle = [{"loft": {"rows": [[-0.74, 1.03, 1.1, 0.1, 3], [-0.62, 1.04, 1.1, 0.075, 3], [-0.49, 1.05, 1.085, 0.02, 2]]}, "material": "trim"}]
    crank = {"shapes": [tube([[-0.06, 0, 0], [0.06, 0, 0]], 0.012, "metal", 4), tube([[0.06, 0, 0], [0.075, 0.17, 0]], 0.009, "metal", 4),
                        tube([[-0.06, 0, 0], [-0.075, -0.17, 0]], 0.009, "metal", 4), box((0.08, 0.135, -0.012), (0.17, 0.205, 0.012), "trim"),
                        box((-0.17, -0.205, -0.012), (-0.08, -0.135, 0.012), "trim"),
                        {"cylinder": {"radius": 0.085, "length": 0.006}, "sides": 12, "material": "metal", "at": [0.045, 0, 0], "axis": [1, 0, 0]}]}
    nodes = [{"name": "body", "part": "body"}, wheel_node("front_wheel_l", "wheel", (-0.5, front, r)), wheel_node("front_wheel_r", "wheel", (0.5, front, r)),
             wheel_node("rear_wheel", "wheel", (0, rear, r)), wheel_node("crank", "crank", (0, -0.44, 0.4), "crank")]
    order = drawing("xich_lo", {"body": {"shapes": frame + guest + hood + guards + saddle}, "wheel": spoke_wheel(r, 0.02, 9), "crank": crank}, nodes,
                    ["A plain working xích lô of the south: worn bare metal, a faded canvas roof that folds, an old seat, and no decoration (my memory, plan 0037, R12)."],
                    metal="#76716a", cloth="#5d6459", seat="#5a3a30", trim="#2b2a29", tire="#1c1c1d")
    return vehicle("xich_lo", "Xích lô: the guest sits in front, and the driver pedals high at the back", "Plan 0037, R12, R18 and R20: the traffic, the waiting places, and the loads.",
                   order, {"length": size(2.3), "width": size(1.1), "height": size(1.56), "wheel": size(0.66)})


def cargo_tricycle():
    """Xe ba gác: the front of a motorbike, and a flat cargo bed on two wheels behind it."""
    r, front, rear = 0.28, 1.2, -0.95
    shapes = [*tubes([[0.06, front, r], [0.065, 1.06, 0.72]], 0.016, "metal"), tube([[0, 1.04, 0.62], [0, 0.98, 0.92]], 0.025, "metal", 6),
              tube([[-0.34, 0.8, 1.0], [-0.2, 0.93, 1.02], [0.2, 0.93, 1.02], [0.34, 0.8, 1.0]], 0.012, "metal"),
              {"loft": {"rows": [[1.0, 0.86, 1.04, 0.09, 3], [1.08, 0.86, 1.04, 0.1, 3], [1.13, 0.89, 1.01, 0.075, 2]]}, "material": "paint"},
              {"cylinder": {"radius": 0.07, "length": 0.02}, "sides": 10, "material": "white", "at": [0, 1.12, 0.95], "axis": [0, 1, 0]},
              arc((front, r), r + 0.04, -60, 55, 0.06, "paint", 5, 0.006),
              {"rings": {"rings": [[[-0.2, 0.88, 0.4], [0.2, 0.88, 0.4], [0.2, 0.9, 0.4], [-0.2, 0.9, 0.4]], [[-0.17, 1.0, 0.84], [0.17, 1.0, 0.84], [0.17, 1.02, 0.84], [-0.17, 1.02, 0.84]]]},
               "material": "paint"},
              tube([[0, 1.0, 0.7], [0, 0.62, 0.45], [0, 0.1, 0.5]], 0.04, "paint", 6), box((-0.12, 0.36, 0.26), (0.12, 0.66, 0.46), "dark"),
              {"loft": {"rows": [[0.08, 0.6, 0.78, 0.13, 4], [0.35, 0.6, 0.78, 0.13, 4], [0.6, 0.62, 0.75, 0.09, 3]]}, "material": "seat"},
              *tubes([[0.12, 0.45, 0.27], [0.3, 0.45, 0.26]], 0.012, "metal", 4)]
    bed = [box((-0.6, -1.5, 0.56), (0.6, 0.02, 0.6), "wood"), *[box((x - 0.025, -1.48, 0.49), (x + 0.025, 0.1, 0.56), "metal") for x in (-0.35, 0.35)],
           box((-0.6, -0.02, 0.6), (0.6, 0.01, 0.86), "paint"), tube([[-0.5, rear, r], [0.5, rear, r]], 0.025, "metal", 5)]
    for x in (-0.59, 0.59):
        bed += [tube([[x, -1.48, 0.78], [x, 0.0, 0.78]], 0.013, "metal", 4), *[tube([[x, y, 0.58], [x, y, 0.78]], 0.011, "metal", 4) for y in (-1.48, -0.98, -0.5)]]
    nodes = [{"name": "body", "part": "body"}, wheel_node("front_wheel", "wheel", (0, front, r)), wheel_node("rear_wheel_l", "wheel", (-0.5, rear, r)),
             wheel_node("rear_wheel_r", "wheel", (0.5, rear, r))]
    order = drawing("xe_ba_gac", {"body": {"shapes": shapes + bed}, "wheel": car_wheel(r, 0.09)}, nodes,
                    ["A xe ba gác: the front half of a motorbike, and a flat bed for goods on two wheels behind the driver (my memory, plan 0037, R12)."],
                    metal="#5d5a55", wood="#7c6c55", seat="#242324", dark="#2b2b2c", white="#dfe4e4")
    return vehicle("xe_ba_gac", "Xe ba gác: a motorbike in front, and a flat cargo bed on two wheels behind it", "Plan 0037, R12 and R20: near the markets and the ports, and the loads.",
                   order, {"length": size(2.98), "width": size(1.2), "height": size(1.05)})


def lambro():
    """Xe lam: a round cab for the driver, and a box with a roof, two benches, and an open back."""
    r, front, rear = 0.23, 1.12, -0.85
    profile = [[1.4, 0.3], [1.46, 0.5], [1.44, 0.85], [1.3, 1.2], [1.14, 1.55], [0.98, 1.62], [0.4, 1.65], [-1.44, 1.67], [-1.46, 1.6], [-1.46, 0.42], [-1.3, 0.36], [0.5, 0.32]]
    e = [side(profile, 0.69, paint=True, smooth=1),
         edit("extrude", {"outline": both([[0.6, 0.2], [0.68, 0.5], [0.69, 1.1], [0.64, 1.56], [0.5, 1.68]]), "depth": 5.0}, mode="crop", blend=0.02, paint=True, **FRONT),
         edit("extrude", {"outline": both([[0.67, -2.0], [0.69, -1.4], [0.69, 0.4], [0.6, 1.05], [0.36, 1.38], [0.2, 1.48]]), "depth": 4.0, "smooth": 1}, at=(0, 0, 1.0),
              mode="crop", blend=0.02, paint=True),
         # The cab has no doors, and the box is open at the sides and at the back.
         side([[1.02, 0.5], [1.12, 0.9], [0.98, 1.5], [0.42, 1.54], [0.42, 0.5]], 1.0, color="#3a3f3c", mode="subtract", blend=0.01),
         edit("box", [0.58, 0.9, 0.42], (0, -0.72, 1.14), "#4a5550", mode="subtract", blend=0.01),
         *[edit("box", [1.0, 0.36, 0.21], (0, y, 1.29), "#4a5550", mode="subtract", blend=0.01) for y in (-1.0, -0.2)],
         edit("box", [0.13, 0.85, 0.09], (0.45, -0.65, 0.86), "#5b4a3a", mirror="x"), edit("box", [0.42, 0.16, 0.1], (0, 0.52, 0.72), "#33302e"),
         edit("box", [0.05, 0.05, 0.25], (0, 0.98, 0.75), DARK), edit("capsule", [0.3, 0.016], (0, 0.9, 1.0), DARK, axis=[1, 0, 0]),
         on_front(both([[0.5, 0.98], [0.5, 1.2], [0.42, 1.5]]), 1.35, GLASS, 0.5, roughness=0.1), *driver(-0.02, 1.3, 1.2, "#8b8f7c"),
         edit("ellipsoid", [0.09, 0.2, 0.09], (0, 1.44, 0.72), LAMP, mode="paint", blend=0.008, glow=0.15), edit("box", [0.75, 0.2, 0.05], (0, 1.42, 0.4), DARK, mode="paint", blend=0.01),
         edit("round_box", [0.05, 0.1, 0.06, 0.02], (0.58, -1.46, 0.62), RED, mode="paint", mirror="x", blend=0.008, glow=0.15),
         edit("box", [0.8, 1.5, 0.012], (0, -0.6, 0.72), "#d8d6cc", mode="paint", blend=0.006),
         edit("cylinder", [r * 1.25, 0.12], (0, front, r), BLACK, axis=[1, 0, 0], mode="subtract", blend=0.01), *wheel_houses((rear,), r, 0.62)]
    nodes = [{"name": "body", "skill": body(e, mid=1950, far=600)}, wheel_node("front_wheel", "wheel", (0, front, r)), wheel_node("rear_wheel_l", "wheel", (-0.57, rear, r)),
             wheel_node("rear_wheel_r", "wheel", (0.57, rear, r))]
    order = drawing("xe_lam", {"wheel": car_wheel(r, 0.11)}, nodes, ["A xe lam: a small three-wheeler of the 1960s that carried people and goods between the markets (my memory, plan 0037, R12).",
                                                                       "No badge and no name on the model."])
    return vehicle("xe_lam", "Xe lam: a small three-wheeler with a round cab and a box with two benches", "Plan 0037, R12 and R20: between the markets early in the morning, and one at a café.",
                   order, {"length": size(2.92, SHEET), "width": size(1.38, SHEET), "height": size(1.67, SHEET), "wheelbase": size(1.97, SHEET)})


def bicycle():
    """Xe đạp: a city bicycle with a low frame, a basket in front, and a rack at the back."""
    r, front, rear = 0.33, 0.54, -0.54
    shapes = [tube([[0, 0.36, 0.84], [0, 0.25, 0.55], [0, -0.06, 0.29]], 0.016, "paint", 6), tube([[0, 0.34, 0.76], [0, 0.15, 0.42], [0, -0.17, 0.5]], 0.012, "paint", 5),
              tube([[0, -0.06, 0.29], [0, -0.24, 0.8]], 0.014, "paint", 5), *tubes([[0.02, -0.06, 0.29], [0.05, rear, r]], 0.008, "paint", 4),
              *tubes([[0.02, -0.19, 0.64], [0.05, rear, r]], 0.007, "paint", 4), tube([[0, 0.33, 0.72], [0, 0.39, 0.94]], 0.016, "paint", 5),
              *tubes([[0.03, 0.35, 0.72], [0.045, 0.42, 0.62], [0.05, front, r]], 0.009, "metal", 4),
              tube([[-0.28, 0.14, 0.98], [-0.22, 0.28, 1.0], [0, 0.38, 0.97], [0.22, 0.28, 1.0], [0.28, 0.14, 0.98]], 0.011, "metal", 4),
              {"loft": {"rows": [[-0.36, 0.8, 0.88, 0.09, 3], [-0.24, 0.81, 0.88, 0.065, 3], [-0.11, 0.82, 0.865, 0.018, 2]]}, "material": "seat"},
              arc((rear, r), r + 0.025, -110, 40, 0.025, "metal", 6, 0.003), arc((front, r), r + 0.025, -80, 30, 0.025, "metal", 5, 0.003),
              box((-0.075, -0.78, 0.71), (0.075, -0.32, 0.725), "metal"), *tubes([[0.06, -0.68, 0.71], [0.05, rear, r]], 0.005, "metal", 3),
              # The basket: its five sides.
              box((-0.15, 0.47, 0.7), (0.15, 0.71, 0.705), "metal"), box((-0.17, 0.71, 0.7), (0.17, 0.716, 0.92), "metal"), box((-0.17, 0.46, 0.7), (0.17, 0.466, 0.92), "metal"),
              box((-0.17, 0.46, 0.7), (-0.164, 0.716, 0.92), "metal"), box((0.164, 0.46, 0.7), (0.17, 0.716, 0.92), "metal")]
    crank = {"shapes": [tube([[0.05, 0, 0], [0.065, 0.165, 0]], 0.008, "metal", 4), tube([[-0.05, 0, 0], [-0.065, -0.165, 0]], 0.008, "metal", 4),
                        box((0.07, 0.13, -0.01), (0.15, 0.2, 0.01), "seat"), box((-0.15, -0.2, -0.01), (-0.07, -0.13, 0.01), "seat"),
                        {"cylinder": {"radius": 0.08, "length": 0.006}, "sides": 12, "material": "metal", "at": [0.04, 0, 0], "axis": [1, 0, 0]}]}
    nodes = [{"name": "body", "part": "body"}, wheel_node("front_wheel", "wheel", (0, front, r)), wheel_node("rear_wheel", "wheel", (0, rear, r)),
             wheel_node("crank", "crank", (0, -0.06, 0.29), "crank")]
    order = drawing("xe_dap", {"body": {"shapes": shapes}, "wheel": spoke_wheel(r, 0.018, 9), "crank": crank}, nodes,
                    ["A city bicycle of Việt Nam with a low frame, a basket, and a rack."], metal="#8b8d8c", seat="#1f1e1e")
    return vehicle("xe_dap", "Xe đạp: a city bicycle with a basket in front and a rack at the back", "Plan 0037, R12: the traffic, more in the morning.", order,
                   {"length": size(1.75), "width": size(0.56), "height": size(1.02), "wheel": size(0.66)})


def tourist_car():
    """Xe điện du lịch: a long open car with four rows of seats and a roof."""
    r, front, rear = 0.25, 1.45, -1.3
    shapes = [box((-0.68, -2.1, 0.36), (0.68, 1.75, 0.44), "paint", round=0.05),
              {"loft": {"rows": [[1.55, 0.36, 0.98, 0.68, 5], [1.85, 0.36, 0.94, 0.68, 5], [2.05, 0.38, 0.8, 0.62, 4], [2.13, 0.42, 0.66, 0.5, 3]]}, "material": "paint"},
              box((-0.55, 1.9, 0.34), (0.55, 2.17, 0.42), "dark"), box((-0.7, -2.2, 0.36), (0.7, -2.1, 0.5), "dark"),
              {"loft": {"rows": [[-2.2, 1.9, 1.95, 0.6, 5], [-2.0, 1.9, 1.99, 0.7, 5], [1.45, 1.9, 1.99, 0.7, 5], [1.7, 1.88, 1.94, 0.6, 4]]}, "material": "white"},
              tube([[-0.16, 1.32, 0.98], [0, 1.22, 1.06], [0.0, 1.55, 0.86]], 0.014, "dark", 4)]
    for x in (-0.42, 0.42):
        shapes.append({"cylinder": {"radius": 0.085, "length": 0.03}, "sides": 10, "material": "white", "at": [x, 2.06, 0.7], "axis": [0, 1, 0]})
    for y in (0.72, -0.12, -0.96, -1.8):
        shapes += [box((-0.62, y, 0.62), (0.62, y + 0.44, 0.76), "seat", round=0.06), box((-0.62, y - 0.08, 0.76), (0.62, y + 0.02, 1.18), "seat", round=0.06),
                   box((-0.58, y + 0.02, 0.44), (0.58, y + 0.36, 0.62), "dark")]
    for line in ([[0.64, 1.72, 0.95], [0.62, 1.5, 1.9]], [[0.66, 0.66, 0.44], [0.66, 0.66, 1.9]], [[0.66, -0.98, 0.44], [0.66, -0.98, 1.9]], [[0.64, -2.05, 0.44], [0.64, -2.05, 1.9]]):
        shapes += tubes(line, 0.018, "white", 4)
    nodes = [{"name": "body", "part": "body"}]
    for y, end in ((front, "front"), (rear, "rear")):
        nodes += [wheel_node(f"{end}_wheel_l", "wheel", (-0.6, y, r)), wheel_node(f"{end}_wheel_r", "wheel", (0.6, y, r))]
    order = drawing("xe_dien_du_lich", {"body": {"shapes": shapes}, "wheel": car_wheel(r, 0.16)}, nodes,
                    ["The open car for tourists of the coast: four rows of seats, a roof, and no doors."], white="#e9e8e2", seat="#b9a27f", dark="#2a2b2c")
    return vehicle("xe_dien_du_lich", "The open car for tourists", "Plan 0037, R12: Hạ Long, Thùy Vân, and Quang Trung only.", order,
                   {"length": size(4.37), "width": size(1.4), "height": size(1.99)})


MADE = [mini_truck, sedan, hatchback, seven_seats, van, cyclo, cargo_tricycle, lambro, bicycle, tourist_car]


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

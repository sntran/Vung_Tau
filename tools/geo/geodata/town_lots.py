"""Plan 0036, step 2 (R7): the houses of the streets of the old center
(data/geo/build/lots.json, tools/city/lots.py) as records of the town, with the
same columns as the boxes of the town (town.py, fronts.py). Thus one system shows
all the houses: the walls with their painted fronts from far, and the shared
parts near me.

Each lot is one record: its outline, its height, its floors, its roof, and its
paint (data/city/lot_paints.json) come from the data of the lots. The boxes of the
town under the lots and on the strip between the street and the front line of the
lots change: the part of a box behind the lots stays as a house of its own when it
is large enough (REST_MIN_M2), and the small rests go (D-0035-15).

A file of the town (town/CX_CZ.json, and each chunk of town/tall.json) gets two lists more:
- "lots": the records of the lots and of the rests in this chunk.
- "replaced": the places in "buildings" of the boxes that the game does not
  show with the lots. With --look=old, the game shows only "buildings".
"""

from __future__ import annotations

import math

import numpy as np
import shapely
import shapely.ops
from shapely.geometry import LineString, Polygon
from shapely.geometry.polygon import orient
from shapely.strtree import STRtree

from . import town

# The top of the sidewalk over the ground (DataLots.SIDEWALK_HEIGHT).
SIDEWALK_M = 0.16
# A box with less than this under the lots and the strips does not change.
TOUCH_M2 = 0.75
# The rest of a box behind the lots is a house when it is at least this large and this wide.
REST_MIN_M2 = 18.0
REST_SHORT_M = 2.6
# A narrower part of a rest goes.
REST_OPEN_M = 0.9
ROOFS = {"flat": "terrace", "metal": "metal", "tiles": "tiles"}


def strips(street: dict) -> list[Polygon]:
    """The strips from the line of a piece to the front line of its lots (map
    coordinates), one for each side with a sidewalk."""
    line = LineString([(x, -z) for x, z in street["line"]])
    out = []
    for walk in street.get("sidewalks", []):
        part = shapely.ops.substring(line, walk["curb"][0][0], walk["curb"][-1][0])
        if part.geom_type != "LineString" or part.length < 0.5:
            continue
        side = 1.0 if walk["side"] == "left" else -1.0
        out.append(part.buffer(side * float(walk["front_m"]), single_sided=True, join_style="mitre"))
    return [p if p.is_valid else p.buffer(0) for p in out]


def outline(lot: dict) -> Polygon:
    return Polygon([(float(x), -float(z)) for x, z in lot["outline"]])


def taken_shapes(streets: list) -> list[Polygon]:
    """The ground that the houses on the lots and the strips in front of them take."""
    return [p for street in streets for p in strips(street)] + [
        outline(lot).buffer(0.02, join_style="mitre") for street in streets for lot in street["lots"]]


def cut_boxes(boxes: list, streets: list) -> list[Polygon]:
    """The boxes of the town as they are with the lots: the rests of the boxes
    under the lots, and the other boxes as they were."""
    shapes = taken_shapes(streets)
    tree = STRtree(shapes)
    out = []
    for box in boxes:
        near = tree.query(box, predicate="intersects")
        taken = shapely.union_all([shapes[k] for k in near]) if len(near) else None
        if taken is None or box.intersection(taken).area < TOUCH_M2:
            out.append(box)
            continue
        rest = rest_of(box, taken)
        if rest is not None:
            out.append(rest)
    return out


def walk_over(street: dict, lot: dict) -> float:
    """The height of the sidewalk at the front of a lot over the ground."""
    for walk in street.get("sidewalks", []):
        if walk["side"] == lot["side"] and walk["curb"][0][0] <= float(lot["s"]) <= walk["curb"][-1][0]:
            return SIDEWALK_M
    return 0.0


def rest_of(polygon: Polygon, taken) -> Polygon | None:
    """The part of a box that stays out of the lots and the strips, or None."""
    rest = town._largest_polygon(polygon.difference(taken))
    if rest is None:
        return None
    rest = town._largest_polygon(rest.buffer(-REST_OPEN_M, join_style="mitre").buffer(REST_OPEN_M, join_style="mitre").intersection(rest))
    if rest is None:
        return None
    for tolerance in (0.05, 0.2, 0.4):
        simple = town.valid_polygon(rest.simplify(tolerance, preserve_topology=True).exterior.coords)
        if simple is not None and len(simple.exterior.coords) - 1 <= town.CUT_MAX_POINTS:
            break
    if simple is None or len(simple.exterior.coords) - 1 > town.CUT_MAX_POINTS:
        return None
    if simple.area < REST_MIN_M2 or town._rect_axes(simple)[0] < REST_SHORT_M:
        return None
    return orient(simple, sign=1.0)


def polygon_of(record: list) -> Polygon:
    flat = record[6]
    return Polygon(list(zip(flat[0::2], [-z for z in flat[1::2]])))


def flat_of(polygon: Polygon) -> list[float]:
    return [round(v, 2) for x, y in list(polygon.exterior.coords)[:-1] for v in (x, -y)]


def record_of(lot: dict, sample, palette: dict, paint: str) -> list:
    """The record of a lot (the columns of town.py). The first wall is its front."""
    ring = [(float(x), float(z)) for x, z in lot["outline"]]
    # Counterclockwise on the map (x, -z), and the front stays the first wall.
    if Polygon([(x, -z) for x, z in ring]).exterior.is_ccw is False:
        ring = [ring[1], ring[0]] + ring[:1:-1]
    ground = np.asarray(sample(np.array([p[0] for p in ring]), np.array([p[1] for p in ring])), dtype=np.float64)
    front = float(sample(np.array([float(lot["front"][0])]), np.array([float(lot["front"][1])]))[0])
    height = int(lot["floors"]) * float(lot["floor_height"])
    kind = ROOFS[lot["roof"]]
    seed = str(lot["id"])
    light = float(palette["far_roofs"]["light"]) if "far_roofs" in palette else 1.0
    if kind == "tiles":
        tiles = palette["roof_tiles"]["colors"]
        color = tiles[int(town._unit(seed + "r") * len(tiles)) % len(tiles)]
    else:
        some = palette["metal_roofs" if kind == "metal" else "terraces"]["colors"]
        color = town._pick([c["color"] for c in some], [float(c["weight"]) for c in some], town._unit(seed + "r"))
    record = [seed, round(float(ground.min()) - town.BASE_SINK_M, 2), round(front + height, 2), town.ROOF_KINDS.index(kind),
              town.front_color(paint, height, palette["far_fronts"]), town._scaled(color, light),
              [round(v, 2) for p in ring for v in p], [0.0] * len(ring)]
    if kind == "tiles":
        record.append(round(min(float(lot["width"]) * 0.5 * town.TILE_PITCH, 3.0), 2))
    return record


def make(files: dict, streets: list, sample, palette: dict, colors: list[str], paints: dict) -> tuple[dict, dict]:
    """Puts "lots" and "replaced" in the files of the town (in place). Gives the
    lot of each new record by the id of the object of the record, and the numbers
    for the report. colors: the color of each paint (fronts.paints())."""
    shapes, given, lots = taken_shapes(streets), {}, []
    for street in streets:
        for lot in street["lots"]:
            number = paints.get(lot["id"])
            record = record_of(lot, sample, palette, colors[number or 0])
            given[id(record)] = {**lot, "paint": number, "walk": walk_over(street, lot)}
            lots.append(record)
    tree = STRtree(shapes)
    numbers = {"lots": len(lots), "replaced": 0, "rests": 0}
    chunk_m = 256.0
    for data in files.values():
        chunk_m = float(data["chunk_m"])
        for group in groups_of(data):
            group.pop("lots", None)
            group.pop("replaced", None)
            replaced, rests = [], []
            for i, r in enumerate(group["buildings"]):
                box = polygon_of(r)
                near = tree.query(box, predicate="intersects")
                if not len(near):
                    continue
                taken = shapely.union_all([shapes[k] for k in near])
                if box.intersection(taken).area < TOUCH_M2:
                    continue
                replaced.append(i)
                rest = rest_of(box, taken)
                if rest is not None:
                    flat = flat_of(rest)
                    rests.append(r[:6] + [flat, [0.0] * (len(flat) // 2)] + ([r[8]] if r[3] == town.ROOF_KINDS.index("tiles") else []))
            if replaced:
                group["replaced"], group["lots"] = replaced, rests
                numbers["replaced"] += len(replaced)
                numbers["rests"] += len(rests)
    for record in lots:
        center = polygon_of(record).centroid
        name = f"{math.floor(center.x / chunk_m)}_{math.floor(-center.y / chunk_m)}.json"
        files[name].setdefault("lots", []).append(record)
        files[name].setdefault("replaced", [])
    hide(files, lots)
    return given, numbers


def groups_of(data: dict) -> list[dict]:
    """The lists of the records of a file: a chunk of the town, or each chunk of
    the tall buildings."""
    return [data] if "buildings" in data else data["chunks"]


def shown(files: dict, with_lots=True) -> list:
    """The records that the game shows, with the lots or with --look=old."""
    out: list = []
    for name in sorted(files):
        for group in groups_of(files[name]):
            if with_lots and "lots" in group:
                gone = set(group["replaced"])
                out += [r for i, r in enumerate(group["buildings"]) if i not in gone] + group["lots"]
            else:
                out += group["buildings"]
    return out


def hide(files: dict, lots: list) -> None:
    """The heights to which a touching neighbor hides each wall of the lots, of
    the rests, and of the boxes next to them. A box that the old look shows too
    keeps the lower one of its two heights."""
    records = shown(files)
    polygons = [polygon_of(r) for r in records]
    tops = [float(r[2]) for r in records]
    tree = STRtree(polygons)
    fresh = {id(r) for data in files.values() for group in groups_of(data) for r in group.get("lots", [])}
    near: set = set()
    for i, r in enumerate(records):
        if id(r) in fresh:
            near.update(int(j) for j in tree.query(polygons[i].buffer(town.NEIGHBOR_GAP_M)))
    for i in sorted(near):
        coords = np.array(list(zip(records[i][6][0::2], [-z for z in records[i][6][1::2]])))
        others = [(polygons[j], tops[j]) for j in tree.query(polygons[i].buffer(town.NEIGHBOR_GAP_M)) if j != i]
        hidden = [round(h, 2) for h in town.hidden_heights(coords, others)]
        records[i][7] = hidden if id(records[i]) in fresh else [min(a, b) for a, b in zip(records[i][7], hidden)]

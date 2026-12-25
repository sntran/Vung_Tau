"""The stand-ins of the known places with the status Check (plan 0036, step 5, R14).

data/city/stand_ins.json has the kind and the estimated sizes of each place. This
module adds the places of the data: the outline, the ground, and the height of the
boxes of 2019 (the stand-in takes the place of the box: the box goes to the
"replaced" list of its chunk, as the boxes under the lots do), the axis and the
front of a building, the middle and the radius of the island of a roundabout, the
stalls beside a road, and the coaches in a yard. scenes/world/stand_ins.gd builds
the shapes from data/geo/build/stand_ins.json. Game coordinates (x, z).
"""

from __future__ import annotations

import math

import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon
from shapely.strtree import STRtree

from . import road_ground, town_lots

# A place of the free ground: how far a stall stays from the asphalt and from a wall (m).
STALL_ROAD_M = 0.35
STALL_WALL_M = 0.25
COACH_M = (11.5, 2.5)
COACH_STEP_M = 3.6
# The free place in front of a gate (its width and its depth, m), and the largest box that goes away for it (m²).
GATE_M = (12.0, 12.0)
GATE_MOST_M2 = 260.0
# The curb of an island is this far inside the edge of the asphalt (m).
ISLAND_EDGE_M = 0.4
# The grass goes this far past the curb, to the sidewalk on the inner side of the ring (m).
ISLAND_GRASS_M = 6.0
# The paved ground around the halls of each kind of place (m).
APRON_M = {"market": 12.0, "station": 6.0, "church": 4.0, "pagoda": 4.0}


def polygon_of(record: list) -> Polygon:
    return Polygon(list(zip(record[6][0::2], record[6][1::2]))).buffer(0)


def axis_of(shape: Polygon) -> np.ndarray:
    """The direction of the long side of the smallest rectangle around a shape."""
    ring = np.array(shape.minimum_rotated_rectangle.exterior.coords)
    a, b = ring[1] - ring[0], ring[2] - ring[1]
    long = a if np.hypot(*a) >= np.hypot(*b) else b
    return long / np.hypot(*long)


def line_of(road: dict) -> LineString:
    return LineString([(p[0], p[2]) for p in road["points"]])


def _round(values, digits=2) -> list:
    return [round(float(v), digits) for v in values]


def make(config: dict, files: dict, roads: list, landmarks: dict, sample) -> dict:
    """The records of the places. "files": the chunks of the town (fronts.read_town());
    the boxes that a stand-in replaces go to the "replaced" list of their group."""
    boxes, where = [], {}
    # The boxes that only go away: no hall takes their place.
    gone = {name for place in config["places"] for name in place.get("away", [])}
    for data in files.values():
        for group in town_lots.groups_of(data):
            for i, record in enumerate(group["buildings"]):
                where[record[0]] = (group, i, record)
                if len(record[6]) >= 6 and record[0] not in gone:
                    boxes.append(polygon_of(record))
    vehicle = [r for r in roads if len(r["points"]) >= 2 and r["type"] not in road_ground.NOT_ASPHALT]
    asphalt = [line_of(r).buffer(float(r.get("asphalt") or r["width"]) / 2.0, cap_style="flat") for r in vehicle]
    free = Free(boxes, asphalt)
    out = []
    for place in config["places"]:
        found = landmarks.get(place["id"], {})
        if not found.get("found"):
            continue
        record = {"id": place["id"], "kind": place["kind"], "at": _round(found["position"]), "colors": place["colors"]}
        for key in ("sign", "eaves_m", "tower_m", "pedestal_m", "figure_m", "center_piece", "height_m", "platform_m", "stall_m"):
            if key in place:
                record[key] = place[key]
        if "boxes" in place:
            record["halls"] = [_hall(where[name][2], place, vehicle, sample) for name in place["boxes"] if name in where]
            away = [name for name in [*place["boxes"], *place.get("away", [])] if name in where]
            if "sign" in place:
                away += _before_the_gate(record["halls"][0]["front"], {k: v[2] for k, v in where.items() if k not in place["boxes"]})
            for name in away:
                group, i, _record = where[name]
                # A rest of the box beside a lot of the old center has the same name.
                group["lots"] = [r for r in group.get("lots", []) if r[0] != name]
                group["replaced"] = sorted(set(group.get("replaced", [])) | {i})
        if place["kind"] == "stalls":
            record["stalls"] = _stalls(place, vehicle, found["position"], free, sample)
        if place["kind"] == "island":
            record.update(_island(place, vehicle, found["position"], sample))
        if place["kind"] == "statue":
            ring = np.array(found["outline"])
            record["axis"] = _round(axis_of(Polygon(ring)), 4)
            record["base"] = round(float(np.max(sample(ring[:, 0], ring[:, 1]))), 2)
            to = np.array(place["front_at"]) - np.array(found["position"])
            record["front"] = _round(to / np.hypot(*to), 4)
        if place["kind"] == "station":
            record["yard"] = _round(np.array(found["outline"]).ravel())
            record["coaches"] = _coaches(int(place["coaches"]), Polygon(found["outline"]), record["halls"], free, sample)
        out.append(record)
    return {"note": "Made by tools/geo/fronts.py (geodata/stand_ins.py) from data/city/stand_ins.json. Do not change by hand.",
            "status": config["status"], "places": out}


def paved(made: dict) -> list:
    """The paved ground of the places in the records of make(), for paving.add(): the yards, and an apron around each hall."""
    out = [_polygon(place["yard"]) for place in made["places"] if "yard" in place]
    return out + [_polygon(hall["outline"]).buffer(APRON_M[place["kind"]]) for place in made["places"] for hall in place.get("halls", [])]


def islands(made: dict, streets: list) -> list:
    """The grass of the islands in the records of make(), for paving.add(): to the sidewalks. "streets" is of paving.surfaces()."""
    tree, out = STRtree(streets), []
    for place in made["places"]:
        if place["kind"] == "island":
            circle = Point(place["middle"]).buffer(place["radius"] + ISLAND_GRASS_M)
            out.append(circle.difference(shapely.union_all([streets[i] for i in tree.query(circle)])).buffer(0))
    return out


def _polygon(flat: list) -> Polygon:
    return Polygon(np.array(flat).reshape(-1, 2)).buffer(0)


class Free:
    """The ground with no building and no asphalt."""

    def __init__(self, boxes: list, asphalt: list) -> None:
        self.boxes, self.asphalt = STRtree(boxes), STRtree(asphalt)
        self.box_shapes, self.road_shapes = boxes, asphalt

    def has(self, shape, wall_m: float, road_m: float) -> bool:
        return not any(self.box_shapes[i].distance(shape) < wall_m for i in self.boxes.query(shape.buffer(wall_m))) \
            and not any(self.road_shapes[i].distance(shape) < road_m for i in self.asphalt.query(shape.buffer(road_m)))


def _before_the_gate(front: list, others: dict) -> list:
    """The small boxes that hide the gate of a place from the street: their ids."""
    middle, normal = np.array(front[:2]), np.array(front[2:4])
    along = np.array([-normal[1], normal[0]]) * GATE_M[0] / 2.0
    gate = Polygon([middle - along, middle + along, middle + along + normal * GATE_M[1], middle - along + normal * GATE_M[1]])
    out = []
    for name, record in others.items():
        if math.dist(record[6][:2], middle) < 60.0:
            shape = polygon_of(record)
            if shape.area < GATE_MOST_M2 and shape.intersection(gate).area > 0.5:
                out.append(name)
    return out


def _hall(record: list, place: dict, roads: list, sample) -> dict:
    """The outline of a box, its ground, its top, its long axis, and the middle and
    the direction of its front: the wall nearest to the road or to the point."""
    shape = shapely.geometry.polygon.orient(polygon_of(record), 1.0)
    ring = np.array(shape.exterior.coords)[:-1]
    ground = np.asarray(sample(ring[:, 0], ring[:, 1]))
    if "front_at" in place:
        goal = Point(place["front_at"])
    else:
        lines = [line_of(r) for r in roads if r["name"] == place["front_road"]]
        goal = min(lines, key=lambda line: line.distance(shape)) if lines else Point(ring[0])
    best = None
    for a, b in zip(ring, np.roll(ring, -1, axis=0)):
        length = float(np.hypot(*(b - a)))
        if length < 4.0:
            continue
        way = goal.distance(Point((a + b) / 2.0))
        # A long wall is more a front than a short one.
        if best is None or way - 0.3 * length < best[0]:
            best = (way - 0.3 * length, a, b)
    _cost, a, b = best
    normal = np.array([(b - a)[1], -(b - a)[0]]) / np.hypot(*(b - a))
    if shape.contains(Point((a + b) / 2.0 + normal * 0.3)):
        normal = -normal
    return {"outline": _round(ring.ravel()), "base": round(float(ground.max()), 2), "low": round(float(ground.min()), 2),
            "top": round(float(record[2]), 2), "axis": _round(axis_of(shape), 4),
            "front": _round([*((a + b) / 2.0), *normal, np.hypot(*(b - a))], 3)}


def _stalls(place: dict, roads: list, at, free: Free, sample) -> list:
    """The stalls beside the road: [x, z, the direction to the road (x, z), the ground]."""
    width, depth = place["stall_m"]
    out, taken = [], []
    for road in roads:
        if road["name"] != place["road"]:
            continue
        line = line_of(road)
        half = float(road.get("asphalt") or road["width"]) / 2.0
        for s in np.arange(1.5, line.length - 1.5, width + 0.35):
            p, q = np.array(line.interpolate(s).coords[0]), np.array(line.interpolate(s + 0.5).coords[0])
            along = (q - p) / max(np.hypot(*(q - p)), 1e-6)
            for side in (-1.0, 1.0):
                normal = np.array([-along[1], along[0]]) * side
                middle = p + normal * (half + STALL_ROAD_M + depth / 2.0 + 0.05)
                if np.hypot(*(middle - np.array(at))) > place["reach_m"]:
                    continue
                a, d = along * width / 2.0, normal * depth / 2.0
                shape = Polygon([middle - a - d, middle + a - d, middle + a + d, middle - a + d])
                if not free.has(shape, STALL_WALL_M, STALL_ROAD_M) or any(t.distance(shape) < 0.2 for t in taken):
                    continue
                taken.append(shape)
                out.append([*_round(middle), *_round(-normal, 4), round(float(sample(middle[0], middle[1])), 2)])
    out.sort(key=lambda r: math.dist(r[:2], at))
    return out[:int(place["most"])]


def _island(place: dict, roads: list, at, sample) -> dict:
    """The middle and the radius of the island of a roundabout: the circle through
    the lines of its one-way ring, without the asphalt."""
    if "ring_name" in place:
        ring = [r for r in roads if r["name"] == place["ring_name"]]
    else:
        ring = [r for r in roads if not r["name"] and r["type"] == "primary" and max(math.dist((p[0], p[2]), at) for p in r["points"])
                < float(place["ring_within_m"])]
    points = np.array([[p[0], p[2]] for r in ring for p in r["points"]])
    rows = np.column_stack([2.0 * points, np.ones(len(points))])
    fit = np.linalg.lstsq(rows, (points ** 2).sum(axis=1), rcond=None)[0]
    middle = fit[:2]
    # The free radius: to the nearest asphalt of the ring.
    radius = min(line_of(r).distance(Point(middle)) - float(r.get("asphalt") or r["width"]) / 2.0 for r in ring) - ISLAND_EDGE_M
    a = np.arange(24) * math.tau / 24
    edge = np.asarray(sample(middle[0] + np.cos(a) * radius, middle[1] + np.sin(a) * radius))
    return {"middle": _round(middle), "radius": round(radius, 2), "edge": _round(edge),
            "base": round(float(sample(middle[0], middle[1])), 2)}


def _coaches(count: int, yard: Polygon, halls: list, free: Free, sample) -> list:
    """The parked coaches: rows across the yard, side by side: [x, z, direction (x, z), ground]."""
    axis = np.array(halls[0]["axis"])
    side = np.array([-axis[1], axis[0]])
    center = np.array(yard.centroid.coords[0])
    best: list = []
    for along, across in ((axis, side), (side, axis)):
        for shift in np.arange(-55.0, 56.0, 3.0):
            row = []
            for k in np.arange(-60.0, 61.0, COACH_STEP_M):
                middle = center + along * k + across * shift
                a, d = across * COACH_M[0] / 2.0, along * COACH_M[1] / 2.0
                shape = Polygon([middle - a - d, middle + a - d, middle + a + d, middle - a + d])
                if yard.contains(shape.buffer(1.0)) and free.has(shape, 1.5, 0.8):
                    row.append([*_round(middle), *_round(across, 4), round(float(sample(middle[0], middle[1])), 2)])
            if len(row) > len(best):
                best = row
    return best[:count]

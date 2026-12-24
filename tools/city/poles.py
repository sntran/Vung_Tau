#!/usr/bin/env python3
"""Puts the electric poles, the wires, and the street lamps on the named streets of the town.

Usage:
  python tools/city/poles.py

The streets have concrete electric poles on one side, with bundles of black
wires from pole to pole, wires across the street, and wires from the poles to
the houses. The main streets have steel street lamps with one arm. The photos of
Lê Lợi and Ba Cu of 6 April 2014 (Wikimedia Commons, trungydang, CC BY 3.0) show
them. The first parts are the streets of the old center
(data/geo/build/lots.json, tools/city/lots.py). Plan 0036, step 4 (R13): all the
other named streets for vehicles have them too (town_parts(): not the hẻm, the
bridges, and the ways in the showcase), with the fronts of the town
(data/geo/build/town/) as their houses.

Where the poles stand:

- Where Mapillary found a utility pole or a street light in its images
  (data/geo/raw/mapillary_features.json, tools/geo/photos.py features), the
  pole stands at the same place along the street, on the side of the street
  where Mapillary put it, at the edge of the road. Its source is "photo".
- The main side of the poles of a part is the side with more poles of the
  photos (with no photos: the side with more houses). Where the photos have
  a gap on that side (no image there, or no pole found), and on a part with
  no photos, the poles are every SPACING_M (the photos of 2014 show about
  this). Their source is "estimated". The other side has only the poles of
  the photos.
- The steel lamps of LAMP_STREETS and of the roads of LAMP_TYPES are on the other
  side, every LAMP_SPACING_M, half a step after the poles. On the other streets,
  every second pole has a lamp on an arm. Where the photos show some of the lamps of
  a part, the poles of each gap of more than DARK_M get lamps too. The streets of LAMPS_ONLY, along the sea,
  have no poles: their wires are in the ground.
- No pole stands on the asphalt of a road, in the opening of another street, within TREE_GAP_M of a
  street tree (data/geo/build/trees.json), or within HOUSE_GAP_M of a building: it
  moves along the street. On a street with houses at its two edges there can be no
  place for a pole.

It writes data/geo/build/street_poles.json, in columns of numbers and by tiles
(packed()). The game reads it (scenes/world/street_poles.gd, but not with
--look=old): it makes the poles, and the wires between them with a sag, for the
tiles near the camera. The heights are the ground of data/geo/build/height/: run
this tool after tools/geo/build.py.
"""

from __future__ import annotations

import base64
import hashlib
import json
import math
import sys
from pathlib import Path

import numpy as np
import shapely
import shapely.ops
from PIL import Image
from shapely.geometry import LineString, Point
from shapely.strtree import STRtree

import road_shapes

ROOT = Path(__file__).resolve().parents[2]
BUILD = ROOT / "data" / "geo" / "build"
RAW = ROOT / "data" / "geo" / "raw"

# The poles of one side, every SPACING_M (m).
SPACING_M = 32.0
# The steel lamps of the main streets: the streets, and the step (m).
LAMP_STREETS = ["Lê Lợi", "Ba Cu", "Trần Hưng Đạo", "Thống Nhất"]
LAMP_SPACING_M = 32.0
LAMP_TYPES = ("primary", "secondary")
LAMPS_ONLY = ["Thùy Vân", "Hạ Long", "Quang Trung"]
# Where the photos show no lamp for more than this along a street (m), the poles there get lamps.
DARK_M = 44.0
# The types of the roads for vehicles.
TYPES = ("primary", "secondary", "tertiary", "unclassified", "residential", "living_street")
# A pole stands this much out from the curb (m), and only where the sidewalk is
# at least LEAST_WALK_M wide (plan 0032, Q14).
CURB_IN_M = 0.5
LEAST_WALK_M = 0.75
# No pole within this distance of the middle line of another road (m), or of a street tree.
CROSSING_M = 7.0
TREE_GAP_M = 1.6
# No pole within this distance of a building (m), or of a pole that is there (m).
HOUSE_GAP_M = 0.25
# No pole within this distance of the asphalt of a road (m): less than CURB_IN_M.
ASPHALT_GAP_M = 0.3
POLE_GAP_M = 5.0
# A part of a street shorter than this has no poles of its own (m).
SHORT_M = 25.0
# Two ways of one street are one line when they meet with a smaller turn than this (degrees).
JOIN_DEG = 50.0
# The fronts of the town at most this far past the curb are houses of the street (m).
FRONT_M = 14.0
# The side of a tile of the file (m), as TILE of scenes/world/street_poles.gd.
TILE_M = 128.0
# A pole moves at most this far along the street to keep out of the way (m).
SHIFT_M = 8.0
# A feature of Mapillary is on a street when it is this near to the edge of the road (m).
PHOTO_M = 6.0
# Two poles of the photos nearer than this are one pole (m).
SAME_POLE_M = 6.0
# Wires: a span is at most this long (m).
SPAN_MAX_M = 55.0
# Wires to the houses: from each pole to at most DROPS fronts of lots within DROP_M (m).
DROPS = 2
DROP_M = 18.0
# A wire goes across the street at the ends of a part and at every CROSS_EVERY-th pole.
CROSS_EVERY = 4

UTILITY = ("object--support--utility-pole", "object--support--pole")
LIGHT = ("object--street-light",)


def unit(text: str) -> float:
    """A number in [0, 1) from a text: the same for each build."""
    return int(hashlib.sha256(text.encode("utf-8")).hexdigest()[:8], 16) / 2 ** 32


def frame(line: LineString, s: float) -> tuple[tuple[float, float], tuple[float, float]]:
    """The point at s along the line and the unit direction there."""
    a = line.interpolate(max(s - 1.0, 0.0))
    b = line.interpolate(min(s + 1.0, line.length))
    dx, dz = b.x - a.x, b.y - a.y
    n = math.hypot(dx, dz) or 1.0
    p = line.interpolate(s)
    return (p.x, p.y), (dx / n, dz / n)


def normal(direction: tuple[float, float], side: int) -> tuple[float, float]:
    """The normal to the left (side +1) or to the right (side -1) of the way (as tools/city/lots.py)."""
    return direction[1] * side, -direction[0] * side


def side_of(line: LineString, point: tuple[float, float]) -> tuple[float, int]:
    """The distance along the line of the point, and its side (+1 left, -1 right)."""
    s = line.project(Point(point))
    (x, z), d = frame(line, s)
    nx, nz = normal(d, 1)
    return s, (1 if (point[0] - x) * nx + (point[1] - z) * nz >= 0.0 else -1)


def parts_of_streets(streets: list[dict]) -> list[dict]:
    """The parts of the streets of lots.json: the pieces of a part, joined."""
    parts: dict[tuple[str, str], list[dict]] = {}
    for piece in streets:
        prefix, part, index = piece["id"].rsplit("_", 2)
        parts.setdefault((piece["name"], f"{prefix}_{part}"), []).append((int(index), piece))
    out = []
    for (name, key), pieces in sorted(parts.items()):
        pieces.sort(key=lambda p: p[0])
        coords: list[tuple[float, float]] = []
        lots = {"left": [], "right": []}
        for _, piece in pieces:
            line = [tuple(p) for p in piece["line"]]
            coords += line if not coords else line[1:]
            for lot in piece.get("lots", []):
                lots[lot["side"]].append(lot)
        out.append({"id": key, "name": name, "line": LineString(coords), "lots": lots})
    return out


class Around:
    """What a pole keeps away from: the other roads, the trees, the buildings, and the poles that are there."""

    def __init__(self, roads: list[dict], trees: list[tuple[float, float]], buildings: list, ground) -> None:
        self.ground = ground
        self.roads = [r for r in roads if len(r.get("points", [])) >= 2 and not r.get("hem", False)]
        self.lines = [LineString([(p[0], p[2]) for p in r["points"]]) for r in self.roads]
        self.road_tree = STRtree(self.lines)
        self.trees = STRtree([Point(t) for t in trees])
        self.buildings = STRtree(buildings)
        self.poles: dict[tuple[int, int], list[tuple[float, float]]] = {}
        # The asphalt of all the ways for vehicles, with the hẻm.
        ways = [r for r in roads if r["type"] in TYPES and len(r["points"]) >= 2 and not r.get("bridge") and not r.get("tunnel")]
        self.asphalt = STRtree([LineString([(p[0], p[2]) for p in r["points"]]).buffer(
            min(road_shapes.curb(r, "left"), road_shapes.curb(r, "right")), cap_style="flat") for r in ways])

    def crossings(self, line: LineString, name: str, reach: float) -> list[LineString]:
        """The middle lines of the other roads near a street (not of the street of this name)."""
        return [self.lines[i] for i in self.road_tree.query(line, predicate="dwithin", distance=reach)
                if self.roads[i].get("name") != name]

    def is_free(self, p: Point, crossings: list[LineString]) -> bool:
        return not (any(line.distance(p) < CROSSING_M for line in crossings)
                    or self.trees.query(p, predicate="dwithin", distance=TREE_GAP_M).size
                    or self.is_at_house(p) or self.is_on_asphalt(p))

    def is_on_asphalt(self, p: Point) -> bool:
        """A road that crosses the street, or another way of it: no pole stands on it."""
        return self.asphalt.query(p, predicate="dwithin", distance=ASPHALT_GAP_M).size > 0

    def is_at_house(self, p: Point) -> bool:
        return self.buildings.query(p, predicate="dwithin", distance=HOUSE_GAP_M).size > 0

    def add(self, x: float, z: float) -> bool:
        """Puts a pole there. False: a pole is there already, or it is past the edge of the map."""
        if not self.ground.is_there(x, z):
            return False
        cell = (math.floor(x / POLE_GAP_M), math.floor(z / POLE_GAP_M))
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                if any(math.hypot(x - a, z - b) < POLE_GAP_M for a, b in self.poles.get((cell[0] + dx, cell[1] + dz), [])):
                    return False
        self.poles.setdefault(cell, []).append((x, z))
        return True


def lines_of_street(ways: list[LineString]) -> list[LineString]:
    """The ways of one street, joined where two of them meet end to end with a turn of at most JOIN_DEG."""
    lines = [list(way.coords) for way in ways]

    def turn(a, b) -> float:
        d, e = (a[-1][0] - a[-2][0], a[-1][1] - a[-2][1]), (b[1][0] - b[0][0], b[1][1] - b[0][1])
        return abs(math.degrees(math.atan2(d[0] * e[1] - d[1] * e[0], d[0] * e[0] + d[1] * e[1])))
    k = 0
    while k < len(lines):
        ends = [i for i in range(len(lines)) if i != k and lines[i][0] == lines[k][-1] and turn(lines[k], lines[i]) <= JOIN_DEG]
        if ends and lines[k][0] != lines[k][-1]:
            i = min(ends, key=lambda i: turn(lines[k], lines[i]))
            lines[k] = lines[k] + lines[i][1:]
            lines.pop(i)
            k = 0
        else:
            k += 1
    return [LineString(line) for line in lines]


def town_parts(roads: list[dict], first: list[dict], fronts: list[tuple[float, float]], away) -> list[dict]:
    """The other named streets for vehicles, as parts_of_streets(): each part has its line and the fronts of the
    town on its two sides. "first": the parts of the old center. "away": the area with no poles of this tool."""
    done: dict[str, list] = {}
    for part in first:
        done.setdefault(part["name"], []).append(part["line"].buffer(12.0))
    ways: dict[str, list[dict]] = {}
    for r in roads:
        if (r["type"] in TYPES and r.get("name") and not r.get("hem") and not r.get("bridge") and not r.get("tunnel")
                and len(r["points"]) >= 2):
            ways.setdefault(r["name"], []).append(r)
    tree = STRtree([Point(f) for f in fronts])
    out = []
    for name, records in sorted(ways.items()):
        width = max(float(r["width"]) for r in records)
        main = any(r["type"] in LAMP_TYPES for r in records)
        cut = shapely.union_all(done.get(name, []) + [away])
        for k, line in enumerate(lines_of_street([LineString([(p[0], p[2]) for p in r["points"]]) for r in records])):
            rest = line.difference(cut)
            for n, piece in enumerate(getattr(rest, "geoms", [rest])):
                if piece.is_empty or piece.length < SHORT_M:
                    continue
                lots = {"left": [], "right": []}
                for i in tree.query(piece, predicate="dwithin", distance=width / 2.0 + FRONT_M):
                    side = side_of(piece, fronts[i])[1]
                    lots["left" if side > 0 else "right"].append({"front": fronts[i]})
                out.append({"id": f"{name}_{k}_{n}", "name": name, "line": piece, "lots": lots, "main": main})
    return out


def offset_at(line: LineString, name: str, side: int, s: float, streets: road_shapes.Roads) -> float | None:
    """The distance of a pole from the line at s: CURB_IN_M past the curb. None:
    the street is not there, or its sidewalk is too narrow for a pole (a road
    with no sidewalk has its curb at its edge: there is room past it)."""
    point, d = frame(line, s)
    road = streets.across(point, normal(d, side), name)
    if road is None or (road[2] and road[1] < LEAST_WALK_M):
        return None
    return road[0] + CURB_IN_M


def free_s(line: LineString, name: str, side: int, s: float, around: Around, crossings: list,
           streets: road_shapes.Roads) -> float | None:
    """The nearest place to s along the side where a pole is out of the way, or None."""
    for step in [0.0] + [k * sign for k in (1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0) for sign in (1, -1)]:
        if abs(step) > SHIFT_M:
            break
        t = s + step
        if t < 1.0 or t > line.length - 1.0:
            continue
        (x, z), d = frame(line, t)
        nx, nz = normal(d, side)
        offset = offset_at(line, name, side, t, streets)
        if offset is not None and around.is_free(Point(x + nx * offset, z + nz * offset), crossings):
            return t
    return None


def place(line: LineString, side: int, s: float, offset: float) -> tuple[float, float, float]:
    """The point (x, z) at s on the side, and the yaw of the street there (degrees, as in lots.json)."""
    (x, z), d = frame(line, s)
    nx, nz = normal(d, side)
    yaw = math.degrees(math.atan2(d[0], d[1]))
    return round(x + nx * offset, 2), round(z + nz * offset, 2), round(yaw, 1)


def photo_features(path: Path) -> list[dict]:
    if not path.exists():
        return []
    data = json.loads(path.read_text(encoding="utf-8"))
    columns = data["columns"]
    return [dict(zip(columns, row)) for row in data.get("features", [])]


def to_game(features: list[dict]) -> list[dict]:
    """The game x, z of each feature (the projection of the game, data/geo/build/world.json)."""
    if not features:
        return []
    sys.path.insert(0, str(ROOT / "tools" / "geo"))
    from geodata.projection import Projection  # noqa: E402
    origin = json.loads((BUILD / "world.json").read_text(encoding="utf-8"))["origin"]
    projection = Projection(origin["utm_e"], origin["utm_n"])
    out = []
    for f in features:
        x, z = projection.to_game(f["lon"], f["lat"])
        out.append({**f, "x": float(x), "z": float(z)})
    return out


def light_gaps(poles: list[dict]) -> None:
    """A power pole gets a lamp where the street has no lamp for more than DARK_M / 2 to its two sides."""
    lit = [p["s"] for p in poles if p["kind"] != "power"]
    for p in sorted((p for p in poles if p["kind"] == "power"), key=lambda p: p["s"]):
        if all(abs(p["s"] - s) > DARK_M / 2.0 for s in lit):
            p["kind"] = "power_lamp"
            lit.append(p["s"])


def poles_of_part(part: dict, around: Around, photos: list[dict], photo_tree: STRtree, streets: road_shapes.Roads) -> dict:
    line: LineString = part["line"]
    # The farthest curb from the line of the lots, and the sidewalk.
    curbs = [road[0] for k in range(int(line.length / 10.0) + 1) for side in (1, -1)
             for point, d in [frame(line, k * 10.0)]
             for road in [streets.across(point, normal(d, side), part["name"])] if road is not None]
    edge = max(curbs, default=4.0) + road_shapes.SIDEWALK_WIDTH_M
    zone = line.buffer(edge + PHOTO_M)
    crossings = around.crossings(line, part["name"], edge + 2.0)
    # The poles and the lamps of the photos on this part.
    found = {"pole": {1: [], -1: []}, "lamp": {1: [], -1: []}}
    for f in (photos[i] for i in sorted(photo_tree.query(zone, predicate="contains"))):
        s, side = side_of(line, (f["x"], f["z"]))
        kind = "pole" if f["value"].startswith(UTILITY) else "lamp"
        if all(abs(s - t) >= SAME_POLE_M for t in found[kind][side]):
            found[kind][side].append(s)
    count = {1: len(found["pole"][1]), -1: len(found["pole"][-1])}
    if count[1] or count[-1]:
        pole_side = 1 if count[1] >= count[-1] else -1
    else:
        # The side with more houses: their wires come from the poles.
        pole_side = 1 if len(part["lots"]["left"]) >= len(part["lots"]["right"]) else -1
    lamps_only = part["name"] in LAMPS_ONLY
    lamps_apart = part["name"] in LAMP_STREETS or part.get("main", False) or lamps_only
    poles = []

    def add(kind: str, side: int, s: float, source: str) -> int | None:
        name = part["name"]
        t = None
        if source == "photo":
            offset = offset_at(line, name, side, s, streets)
            spot = Point(place(line, side, s, offset)[:2]) if offset is not None else None
            t = s if spot is not None and not around.is_at_house(spot) and not around.is_on_asphalt(spot) else None
        if t is None:
            t = free_s(line, name, side, s, around, crossings, streets)
        if t is None:
            return None
        x, z, yaw = place(line, side, t, offset_at(line, name, side, t, streets))
        if not around.add(x, z):
            return None
        poles.append({"kind": kind, "side": side, "s": t, "x": x, "z": z, "yaw": yaw, "source": source})
        return len(poles) - 1

    # The power poles: the poles of the photos on both sides. On the side of
    # the poles, a gap of the photos (no image there, or no pole found) gets
    # poles every SPACING_M, as the parts with no photos.
    for side in (1, -1):
        for t in sorted(found["pole"][side]):
            add("lamp" if lamps_only else "power", side, t, "photo")
    anchors = sorted(found["pole"][pole_side])
    fills: list[float] = []
    if not anchors:
        count_poles = max(2, round(line.length / SPACING_M) + 1)
        step = line.length / (count_poles - 1)
        fills = [min(max(k * step, 2.0), line.length - 2.0) for k in range(count_poles)]
    else:
        ends = [2.0 - SPACING_M] + anchors + [line.length - 2.0 + SPACING_M]
        for a, b in zip(ends, ends[1:]):
            gap = b - a
            if gap <= 1.5 * SPACING_M:
                continue
            n = round(gap / SPACING_M)
            for k in range(1, n):
                t = a + gap * k / n
                if 2.0 <= t <= line.length - 2.0:
                    fills.append(t)
    for t in [] if lamps_only else fills:
        add("power", pole_side, t, "estimated")
    # The lamps.
    lamp_side = -pole_side
    if found["lamp"][1] or found["lamp"][-1]:
        for side in (1, -1):
            for s in sorted(found["lamp"][side]):
                near = [p for p in poles if p["kind"] == "power" and p["side"] == side and abs(p["s"] - s) < SAME_POLE_M]
                if near:
                    near[0]["kind"] = "power_lamp"
                else:
                    add("lamp", side, s, "photo")
    elif lamps_apart:
        s = LAMP_SPACING_M / 2.0
        while s < line.length - 2.0:
            add("lamp", lamp_side, s, "estimated")
            s += LAMP_SPACING_M
    else:
        for k, p in enumerate(p for p in poles if p["kind"] == "power"):
            if k % 2 == 1:
                p["kind"] = "power_lamp"
    light_gaps(poles)
    # The wires: from power pole to power pole along each side.
    wires = []
    power = []
    for side in (1, -1):
        mine_side = sorted([i for i, p in enumerate(poles) if p["kind"].startswith("power") and p["side"] == side],
                           key=lambda i: poles[i]["s"])
        if side == pole_side:
            power = mine_side
        for a, b in zip(mine_side, mine_side[1:]):
            if poles[b]["s"] - poles[a]["s"] <= SPAN_MAX_M:
                bundle = 3 + int(unit(f"{part['id']}/{a}") * 4)
                wires.append([a, b, bundle if side == pole_side else max(1, bundle - 2)])
    # Across the street, to the fronts of the other side.
    cross = []
    other = "right" if pole_side > 0 else "left"
    for k, i in enumerate(power):
        if k == 0 or k == len(power) - 1 or k % CROSS_EVERY == 0:
            p = poles[i]
            fronts = sorted(part["lots"][other], key=lambda lot: (lot["front"][0] - p["x"]) ** 2 + (lot["front"][1] - p["z"]) ** 2)
            if fronts:
                f = fronts[0]["front"]
                if math.hypot(f[0] - p["x"], f[1] - p["z"]) < 3.0 * edge + 10.0:
                    cross.append([i, round(f[0], 2), round(f[1], 2)])
    # To the houses of the side of the poles.
    drops = []
    mine = "left" if pole_side > 0 else "right"
    for i in power:
        p = poles[i]
        near = sorted(part["lots"][mine], key=lambda lot: (lot["front"][0] - p["x"]) ** 2 + (lot["front"][1] - p["z"]) ** 2)
        for lot in near[:DROPS]:
            f = lot["front"]
            if math.hypot(f[0] - p["x"], f[1] - p["z"]) <= DROP_M:
                drops.append([i, round(f[0], 2), round(f[1], 2)])
    return {
        "id": part["id"], "name": part["name"],
        "poles": [[p["x"], p["z"], p["kind"], p["yaw"], 1 if p["side"] > 0 else -1, p["source"]] for p in poles],
        "wires": wires, "across": cross, "drops": drops,
    }


KINDS = ["power", "power_lamp", "lamp"]
# The flags of a pole: its kind, LEFT (its side), and PHOTO (its source).
LEFT, PHOTO = 4, 8
STEP_M = 1.0 / 32.0


class Ground:
    """The height of the ground, as GeoData.height_at() of the game."""

    def __init__(self, build: Path) -> None:
        self.folder = build / "height"
        world = json.loads((build / "world.json").read_text(encoding="utf-8"))
        self.step, self.offset = float(world["height"]["step"]), float(world["height"]["offset"])
        self.size, self.grid = float(world["chunk_size"]), float(world["grid"])
        self.chunks: dict[tuple[int, int], np.ndarray | None] = {}

    def is_there(self, x: float, z: float) -> bool:
        """False past the edge of the map: the game has no ground there."""
        return (self.folder / f"{math.floor(x / self.size)}_{math.floor(z / self.size)}.png").exists()

    def at(self, x: float, z: float) -> float:
        key = (math.floor(x / self.size), math.floor(z / self.size))
        if key not in self.chunks:
            path = self.folder / f"{key[0]}_{key[1]}.png"
            image = np.asarray(Image.open(path)).astype(np.float64) if path.exists() else None
            self.chunks[key] = image * self.step + self.offset if image is not None else None
        heights = self.chunks[key]
        if heights is None:
            return 0.0
        col, row = (x - key[0] * self.size) / self.grid, (z - key[1] * self.size) / self.grid
        c, r = min(int(col), heights.shape[1] - 2), min(int(row), heights.shape[0] - 2)
        fc, fr = col - c, row - r
        top = heights[r, c] * (1 - fc) + heights[r, c + 1] * fc
        bottom = heights[r + 1, c] * (1 - fc) + heights[r + 1, c + 1] * fc
        return float(top * (1 - fr) + bottom * fr)


def packed(parts: list[dict], height) -> dict:
    """The poles in columns of numbers (base64, little-endian), sorted by tiles of TILE_M: "poles" has x, the height of
    the ground, z, and yaw; "flags" the kind, the side, and the source; "wires" [pole, pole, the number of wires];
    "ends" [pole, x, the height of the ground, z, 1 for a wire across the street]. "tiles": x_z -> [the first pole, the poles, the first wire, the wires, the first end, the
    ends]. A wire is in the tile of its first pole."""
    poles, wires, ends = [], [], []
    for part in parts:
        first = len(poles)
        poles += part["poles"]
        wires += [[first + a, first + b, n] for a, b, n in part["wires"]]
        ends += [[first + i, x, z, across] for across, some in ((1, part["across"]), (0, part["drops"])) for i, x, z in some]

    def tile(p) -> tuple[int, int]:
        return tuple(math.floor(round(v / STEP_M) * STEP_M / TILE_M) for v in p[:2])
    order = sorted(range(len(poles)), key=lambda i: (tile(poles[i]), i))
    new = {old: i for i, old in enumerate(order)}
    poles = [poles[i] for i in order]
    wires = sorted([new[a], new[b], n] for a, b, n in wires)
    ends = sorted([new[i], x, z, across] for i, x, z, across in ends)
    tiles: dict[str, list[int]] = {}
    for column, rows in enumerate(([[i] for i in range(len(poles))], wires, ends)):
        for k, row in enumerate(rows):
            record = tiles.setdefault("%d_%d" % tile(poles[row[0]]), [0, 0, 0, 0, 0, 0])
            if record[2 * column + 1] == 0:
                record[2 * column] = k
            record[2 * column + 1] += 1

    def text(values, kind: str) -> str:
        return base64.b64encode(np.asarray(values, dtype="<" + kind).tobytes()).decode("ascii")

    def steps(values) -> np.ndarray:
        return np.round(np.asarray(values, dtype=float) / STEP_M) * STEP_M
    return {
        "count": len(poles),
        "poles": text(steps([[p[0], height(p[0], p[1]), p[1], p[3]] for p in poles]), "f4"),
        "flags": text([KINDS.index(p[2]) + (LEFT if p[4] > 0 else 0) + (PHOTO if p[5] == "photo" else 0) for p in poles], "u1"),
        "wires": text(wires, "i4"),
        "ends": text(steps([[i, x, height(x, z), z, across] for i, x, z, across in ends]), "f4"),
        "tile_m": TILE_M,
        "tiles": tiles,
    }


def town_of(folder: Path) -> tuple[list, list[tuple[float, float]]]:
    """The outlines of the buildings of the town, and the middle of the front of each lot (game x, z)."""
    sys.path.insert(0, str(ROOT / "tools" / "geo"))
    from geodata import town_lots  # noqa: E402
    outlines, fronts = [], []
    files = {path.name: json.loads(path.read_text(encoding="utf-8")) for path in sorted(folder.glob("*.json")) if path.name != "index.json"}
    for r in town_lots.shown(files):
        ring = list(zip(r[6][0::2], r[6][1::2]))
        outlines.append(shapely.Polygon(ring))
        for wall, _lot, count, _left, _right in zip(*[iter(r[9])] * 5):
            a, b = ring[int(wall)], ring[(int(wall) + 1) % len(ring)]
            for k in range(int(count)):
                t = (k + 0.5) / count
                fronts.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return outlines, fronts


def main() -> int:
    lots = json.loads((BUILD / "lots.json").read_text(encoding="utf-8"))["streets"]
    roads = json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))["roads"]
    trees_file = json.loads((BUILD / "trees.json").read_text(encoding="utf-8"))
    trees = [(p[0], p[2]) for points in trees_file.get("types", {}).values() for p in points]
    photos = [f for f in to_game(photo_features(RAW / "mapillary_features.json"))
              if f["value"].startswith(UTILITY + LIGHT)]
    photo_tree = STRtree([Point(f["x"], f["z"]) for f in photos])
    streets = road_shapes.Roads(roads)
    outlines, fronts = town_of(BUILD / "town")
    ground = Ground(BUILD)
    around = Around(roads, trees, outlines, ground)
    showcase = json.loads((ROOT / "data" / "showcase" / "bai_truoc.json").read_text(encoding="utf-8"))["outline"]
    first = parts_of_streets(lots)
    parts = [poles_of_part(part, around, photos, photo_tree, streets)
             for part in first + town_parts(roads, first, fronts, shapely.Polygon(showcase))]
    out = {
        "note": "The electric poles, the wires, and the street lamps of the named streets (tools/city/poles.py, packed()). "
                "The kinds: power (a concrete pole), power_lamp (a concrete pole with a lamp on an arm), and lamp (a steel "
                "street lamp). The source of a pole is photo (Mapillary found it in its images) or estimated (every "
                f"{SPACING_M:.0f} m, as in the photos of 2014). The game reads it, but not with --look=old "
                "(scenes/world/street_poles.gd). Do not change by hand.",
        "photo_features": len(photos),
        **packed(parts, ground.at),
    }
    (BUILD / "street_poles.json").write_text(json.dumps(out, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    by_name: dict[str, dict[str, int]] = {}
    for part in parts:
        n = by_name.setdefault(part["name"], {"photo": 0, "estimated": 0, "lamps": 0, "spans": 0})
        for p in part["poles"]:
            n[p[5]] += 1
            n["lamps"] += 1 if "lamp" in p[2] else 0
        n["spans"] += len(part["wires"])
    total = {key: sum(n[key] for n in by_name.values()) for key in ("photo", "estimated", "lamps", "spans")}
    most = sorted(by_name.items(), key=lambda item: -item[1]["photo"] - item[1]["estimated"])[:20]
    for name, n in most + [(f"all {len(by_name)} streets", total)]:
        print(f"{name}: {n['photo']} poles from the photos, {n['estimated']} estimated, {n['lamps']} lamps, "
              f"{n['spans']} spans of wires")
    print(f"without poles: {', '.join(name for name, n in by_name.items() if n['photo'] + n['estimated'] == 0)}")
    print(f"{len(parts)} parts, {len(photos)} poles and lamps of Mapillary in the play area")
    return 0


if __name__ == "__main__":
    sys.exit(main())

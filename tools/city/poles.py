#!/usr/bin/env python3
"""Puts the electric poles, the wires, and the street lamps on the streets of the old center.

Usage:
  python tools/city/poles.py

The streets of the old center (data/geo/build/lots.json, tools/city/lots.py)
have concrete electric poles on one side, with bundles of black wires from
pole to pole, wires across the street, and wires from the poles to the houses.
The main streets have steel street lamps with one arm. The photos of Lê Lợi
and Ba Cu of 6 April 2014 (Wikimedia Commons, trungydang, CC BY 3.0) show
them.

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
- The steel lamps of LAMP_STREETS are on the other side, every LAMP_SPACING_M,
  half a step after the poles. On the other streets, every second pole has a
  lamp on an arm.
- No pole stands in the opening of another street, or within TREE_GAP_M of a
  street tree (data/geo/build/trees.json): it moves along the street.

It writes data/geo/build/street_poles.json. The game reads it
(scenes/world/street_poles.gd, but not with --look=old): it takes the ground height
of each pole, and makes the wires between the poles with a sag.
"""

from __future__ import annotations

import hashlib
import json
import math
import sys
from pathlib import Path

import shapely
import shapely.ops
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
# A pole stands this much out from the curb (m), and only where the sidewalk is
# at least LEAST_WALK_M wide (plan 0032, Q14).
CURB_IN_M = 0.5
LEAST_WALK_M = 0.75
# No pole within this distance of the middle line of another road (m), or of a street tree.
CROSSING_M = 7.0
TREE_GAP_M = 1.6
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


def road_lines(roads: list[dict], name: str) -> list[LineString]:
    """The middle lines of the other roads (not of the street of this name)."""
    return [LineString([(p[0], p[2]) for p in r["points"]]) for r in roads
            if r.get("name") != name and len(r.get("points", [])) >= 2 and not r.get("hem", False)]


def offset_at(line: LineString, name: str, side: int, s: float, streets: road_shapes.Roads) -> float | None:
    """The distance of a pole from the line at s: CURB_IN_M past the curb. None:
    the street is not there, or its sidewalk is too narrow for a pole (a road
    with no sidewalk has its curb at its edge: there is room past it)."""
    point, d = frame(line, s)
    road = streets.across(point, normal(d, side), name)
    if road is None or (road[2] and road[1] < LEAST_WALK_M):
        return None
    return road[0] + CURB_IN_M


def free_s(line: LineString, name: str, side: int, s: float, blockers: STRtree | None, gaps: list,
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
        if offset is None:
            continue
        p = Point(x + nx * offset, z + nz * offset)
        if blockers is not None and any(gaps[i].distance(p) < (CROSSING_M if gaps[i].geom_type != "Point" else TREE_GAP_M)
                                        for i in blockers.query(p.buffer(CROSSING_M))):
            continue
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


def poles_of_part(part: dict, roads: list[dict], trees: list[tuple[float, float]], photos: list[dict],
                  streets: road_shapes.Roads) -> dict:
    line: LineString = part["line"]
    # The farthest curb from the line of the lots, and the sidewalk.
    curbs = [road[0] for k in range(int(line.length / 10.0) + 1) for side in (1, -1)
             for point, d in [frame(line, k * 10.0)]
             for road in [streets.across(point, normal(d, side), part["name"])] if road is not None]
    edge = max(curbs, default=4.0) + road_shapes.SIDEWALK_WIDTH_M
    zone = line.buffer(edge + PHOTO_M)
    gaps = [g for g in road_lines(roads, part["name"]) if g.distance(line) < edge + 2.0]
    gaps += [Point(t) for t in trees if zone.contains(Point(t))]
    blockers = STRtree(gaps) if gaps else None
    # The poles and the lamps of the photos on this part.
    found = {"pole": {1: [], -1: []}, "lamp": {1: [], -1: []}}
    for f in photos:
        p = Point(f["x"], f["z"])
        if not zone.contains(p):
            continue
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
    lamps_apart = part["name"] in LAMP_STREETS
    poles = []

    def add(kind: str, side: int, s: float, source: str) -> int | None:
        name = part["name"]
        if source == "photo" and offset_at(line, name, side, s, streets) is not None:
            t = s
        else:
            t = free_s(line, name, side, s, blockers, gaps, streets)
        if t is None:
            return None
        x, z, yaw = place(line, side, t, offset_at(line, name, side, t, streets))
        poles.append({"kind": kind, "side": side, "s": t, "x": x, "z": z, "yaw": yaw, "source": source})
        return len(poles) - 1

    # The power poles: the poles of the photos on both sides. On the side of
    # the poles, a gap of the photos (no image there, or no pole found) gets
    # poles every SPACING_M, as the parts with no photos.
    for side in (1, -1):
        for t in sorted(found["pole"][side]):
            add("power", side, t, "photo")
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
    for t in fills:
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


def main() -> int:
    lots = json.loads((BUILD / "lots.json").read_text(encoding="utf-8"))["streets"]
    roads = json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))["roads"]
    trees_file = json.loads((BUILD / "trees.json").read_text(encoding="utf-8"))
    trees = [(p[0], p[2]) for points in trees_file.get("types", {}).values() for p in points]
    photos = [f for f in to_game(photo_features(RAW / "mapillary_features.json"))
              if f["value"].startswith(UTILITY + LIGHT)]
    streets = road_shapes.Roads(roads)
    parts = [poles_of_part(part, roads, trees, photos, streets) for part in parts_of_streets(lots)]
    out = {
        "note": "The electric poles, the wires, and the street lamps of the streets of the old center "
                "(tools/city/poles.py). Each pole: [x, z, kind, yaw, side, source]: kind is power (a concrete "
                "pole), power_lamp (a concrete pole with a lamp on an arm), or lamp (a steel street lamp); yaw is "
                "the direction of the street (degrees, as lots.json); side is +1 (left) or -1 (right) of the line "
                "of the street; source is photo (Mapillary found it in its images) or estimated (every "
                f"{SPACING_M:.0f} m, as in the photos of 2014). wires: [pole, pole, the number of wires]; across: "
                "[pole, x, z of the front of a house on the other side]; drops: [pole, x, z of the front of a house]. "
                "The game reads it, but not with --look=old (scenes/world/street_poles.gd).",
        "photo_features": len(photos),
        "streets": parts,
    }
    (BUILD / "street_poles.json").write_text(json.dumps(out, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    by_name: dict[str, dict[str, int]] = {}
    for part in parts:
        n = by_name.setdefault(part["name"], {"photo": 0, "estimated": 0, "lamps": 0, "spans": 0})
        for p in part["poles"]:
            n[p[5]] += 1
            n["lamps"] += 1 if "lamp" in p[2] else 0
        n["spans"] += len(part["wires"])
    for name, n in by_name.items():
        print(f"{name}: {n['photo']} poles from the photos, {n['estimated']} estimated, {n['lamps']} lamps, "
              f"{n['spans']} spans of wires")
    print(f"{len(parts)} parts, {len(photos)} poles and lamps of Mapillary in the play area")
    return 0


if __name__ == "__main__":
    sys.exit(main())

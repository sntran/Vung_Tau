#!/usr/bin/env python3
"""The things that stand still along the streets (plan 0037, step 5): data/geo/build/standing.json.

* R17: cars, small trucks, and vans at the curb of the streets of 8 m or more. On a main street there is one
  each 25 m to 40 m. None stands near a corner, in front of a hẻm, or in front of a gate.
* R18: xích lô that wait for guests in the shade of a tree near a junction. The sun moves, thus a group has a
  place for the morning, one for the noon, and one for the afternoon: each one is in the shade then. One more
  row waits at Bãi Sau.
* R19: a quán cóc on the free ground near a corner, or in the shade. It leaves a way of WAY_M along the curb.

The settings are in data/world/standing.json. Run it after build.py, fronts.py, poles.py, and street_trees.py:
    python tools/city/standing.py
"""

from __future__ import annotations

import json
import math
import sys
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
import shapely
from shapely.geometry import LineString, Point
from shapely.strtree import STRtree

import poles as poles_tool
import road_shapes
import street_trees
from wide_turns import Lane

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "geo"))

from geodata import routes  # noqa: E402

BUILD = ROOT / "data" / "geo" / "build"
RULES = ROOT / "data" / "world" / "standing.json"
OUT = "standing.json"
# The shade of a crown is to this part of its size: its edge has few leaves. I measured the shade in the game at 120 places
# (the four points beside a xích lô, 2026-12-25): 93 % below a rain tree, 85 % below a flame tree, 71 % below a bàng tree,
# and only 27 % below the tall shade tree, which has holes in its crown.
CROWN_PART = 0.85
CROWN_PART_OF = {"bang": 0.75, "tall_shade": 0.45, "shade": 0.6}
# The free way past the stools of a quán cóc (m).
WALK_M = 1.0
unit = poles_tool.unit


def sun(lat: float, lon: float, day: int, minutes: float) -> np.ndarray:
    """The unit vector to the sun in the axes of the game, as SunPosition.at() and direction() of the game."""
    gamma = math.tau / 365.0 * (day - 1 + (minutes / 60.0 - 19.0) / 24.0)
    eq = 229.18 * (0.000075 + 0.001868 * math.cos(gamma) - 0.032077 * math.sin(gamma) - 0.014615 * math.cos(2 * gamma)
                   - 0.040849 * math.sin(2 * gamma))
    decl = (0.006918 - 0.399912 * math.cos(gamma) + 0.070257 * math.sin(gamma) - 0.006758 * math.cos(2 * gamma)
            + 0.000907 * math.sin(2 * gamma) - 0.002697 * math.cos(3 * gamma) + 0.00148 * math.sin(3 * gamma))
    angle = math.radians((minutes + eq + 4.0 * lon - 420.0) / 4.0 - 180.0)
    phi = math.radians(lat)
    up = math.sin(phi) * math.sin(decl) + math.cos(phi) * math.cos(decl) * math.cos(angle)
    elevation = math.asin(max(-1.0, min(1.0, up)))
    azimuth = math.atan2(math.sin(angle), math.cos(angle) * math.sin(phi) - math.tan(decl) * math.cos(phi)) + math.pi
    return np.array([math.sin(azimuth) * math.cos(elevation), math.sin(elevation), -math.cos(azimuth) * math.cos(elevation)])


class Shade:
    """The shade of the crowns on the ground at some hours."""

    def __init__(self, trees: list[tuple[float, float, float, float, float]], suns: dict[str, np.ndarray]) -> None:
        """trees: [x, z, the height of the middle of the crown, its radius, half of its height] each."""
        self.trees = np.array(trees, dtype=float).reshape(-1, 5)
        self.near = STRtree(shapely.points(self.trees[:, :2]))
        self.suns = suns

    def at(self, hour: str, points: np.ndarray) -> np.ndarray:
        """How deep each point is in the shade of a crown (m; less than 0: in the sun)."""
        to = self.suns[hour]
        some = self.near.query(shapely.points(points.mean(axis=0)), predicate="dwithin", distance=45.0)
        if not len(some):
            return np.full(len(points), -9.0)
        t = self.trees[some]
        middle = t[:, :2] - to[[0, 2]] / max(to[1], 0.05) * t[:, 2:3]
        # The shade of a high crown on the ground is longer along the way of the sun. That of a flat one is not.
        level = float(np.linalg.norm(to[[0, 2]]))
        long = np.hypot(t[:, 3], t[:, 4] * level / max(to[1], 0.05))
        flat = to[[0, 2]] / max(level, 1e-6)
        off = points[:, None, :] - middle[None, :, :]
        along, across = off @ flat, off @ np.array([-flat[1], flat[0]])
        return (t[:, 3] * (1.0 - np.hypot(along / long, across / t[:, 3]))).max(axis=1)


class Town:
    """The streets, their lanes, and what is beside them."""

    def __init__(self, rules: dict) -> None:
        self.roads = json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))["roads"]
        self.graph = routes.unpacked(json.loads((BUILD / "routes.json").read_text(encoding="utf-8")))
        self.lanes = [Lane(e) for e in self.graph["edges"]]
        self.nodes = {n["id"]: n for n in self.graph["nodes"]}
        self.showcase = shapely.Polygon(json.loads((ROOT / "data" / "showcase" / "bai_truoc.json").read_text(encoding="utf-8"))["outline"])
        self.outlines, fronts = poles_tool.town_of(BUILD / "town")
        self.fronts = STRtree(shapely.points(fronts))
        self.houses = STRtree(self.outlines)
        self.ground = poles_tool.Ground(BUILD)
        ways = [r for r in self.roads if len(r.get("points", [])) >= 2 and not r.get("tunnel")]
        self.ways = [(LineString([(p[0], p[2]) for p in r["points"]]), r) for r in ways]
        self.way_tree = STRtree([w[0] for w in self.ways])
        self.trees = self._trees()
        self.tree_points = STRtree(shapely.points(self.trees[:, :2]))
        self.poles = STRtree(shapely.points(street_trees.pole_places(BUILD)))
        self.closed = [shapely.Polygon(z) for z in rules.get("closed", [])] + [self.showcase]
        self.taken: list = []

    def _trees(self, only: list[str] | None = None) -> np.ndarray:
        types = json.loads((ROOT / "data" / "trees" / "types.json").read_text(encoding="utf-8"))["types"]
        radii = json.loads((ROOT / "data" / "geo" / "trees.json").read_text(encoding="utf-8"))["map_streets"]["crown_radius_m"]
        out = []
        for name in ("trees.json", "street_trees.json"):
            for kind, some in json.loads((BUILD / name).read_text(encoding="utf-8"))["types"].items():
                if only is not None and kind not in only:
                    continue
                spec = types.get(kind, {})
                # The edge of a crown has few leaves.
                part = CROWN_PART_OF.get(kind, CROWN_PART)
                radius = float(spec.get("crown_width", 2.0 * float(radii.get(kind, 3.0)))) / 2.0 * part
                high = sum(spec.get("height", [8.0, 8.0])) / 2.0
                deep = float(spec.get("crown_height", 0.5 * high)) / 2.0
                for p in some:
                    size = float(p[3]) if name == "street_trees.json" else 1.0
                    out.append((p[0], p[2], (high - deep) * size, radius * size, deep * part * size))
        return np.array(out)

    def across(self, lane: Lane) -> float:
        return lane.half * (2.0 if lane.edge["oneway"] else 4.0)

    def large_junctions(self, main: list[str]) -> STRtree:
        """The junctions where two main streets with different names meet."""
        names: dict = defaultdict(set)
        for e in self.graph["edges"].values() if isinstance(self.graph["edges"], dict) else self.graph["edges"]:
            if e["type"] in main and e.get("name"):
                names[e["from"]].add(e["name"])
                names[e["to"]].add(e["name"])
        return STRtree(shapely.points([self.nodes[n]["pos"] for n, some in names.items() if len(some) > 1]))

    def corners(self, lane: Lane) -> tuple[float, float]:
        """How much of the lane is near a junction at its two ends (m): 0 where the road only goes on."""
        return tuple(1.0 if self.nodes[lane.edge[end]].get("junction") else 0.0 for end in ("from", "to"))

    def box(self, lane: Lane, s: float, offset: float, length: float, width: float) -> tuple[np.ndarray, np.ndarray, shapely.Polygon]:
        p, d = lane.line([s], offset)[0], lane.place(s)[1][0]
        side = np.array([-d[1], d[0]])
        ring = [p + d * length / 2 * a + side * width / 2 * b for a, b in ((1, 1), (1, -1), (-1, -1), (-1, 1))]
        return p, d, shapely.Polygon(ring)

    def way_near(self, shape, edge: dict, gap: float) -> bool:
        """True when another way (a street, a hẻm, a path to a gate) opens near the shape."""
        for i in self.way_tree.query(shape, predicate="dwithin", distance=gap + 9.0):
            line, road = self.ways[i]
            if road["id"] == edge["road"] or (road.get("name") or None) == (edge.get("name") or "-"):
                continue
            if line.distance(shape) < float(road.get("width", 4.0)) / 2.0 + gap:
                return True
        return False

    def free(self, shape, gap: float) -> bool:
        return not any(shape.distance(t) < gap for t in self.taken) and not any(shape.intersects(c) for c in self.closed)

    def take(self, shape) -> None:
        self.taken.append(shape)


def row(p: np.ndarray, d: np.ndarray, ground) -> list:
    """[x, the height of the ground, z, the direction (x, z)]."""
    return [round(float(p[0]), 2), round(float(ground.at(p[0], p[1])), 2), round(float(p[1]), 2), round(float(d[0]), 3), round(float(d[1]), 3)]


# --- R17: the parked cars ---------------------------------------------------------------------


def cars(town: Town, rules: dict, sizes: dict) -> dict[str, list]:
    out: dict[str, list] = defaultdict(list)
    kinds = [(k, float(w)) for k, w in rules["mix"].items()]
    large = town.large_junctions(rules["main"])
    for i, lane in enumerate(town.lanes):
        e = lane.edge
        if e["hem"] or town.across(lane) < float(rules["street_m"]) - 0.01 or lane.length < 30.0:
            continue
        main = e["type"] in rules["main"]
        low, high = rules["each_m"] if main else rules["others_each_m"]
        ends = town.corners(lane)
        first, last = float(rules["after_corner_m"]) * ends[0] + 3.0, lane.length - float(rules["corner_m"]) * ends[1] - 3.0
        key = f"car {e['road']} {e['from']} {e['to']}"
        s, n = first + unit(key) * low, 0
        while s < last:
            n += 1
            value = unit(f"{key} {n}") * sum(w for _k, w in kinds)
            kind = next((k for k, w in kinds if (value := value - w) < 0.0), kinds[-1][0])
            width, _high, length = sizes[kind]
            offset = lane.half - width / 2.0 - float(rules["to_curb_m"])
            p, d, box = town.box(lane, s, offset, length, width)
            step = low + (high - low) * unit(f"{key} step {n}")
            if (not town.way_near(box, e, float(rules["way_gap_m"])) and town.free(box, 1.6)
                    and town.fronts.query(box, predicate="dwithin", distance=float(rules["house_m"])).size
                    and large.query_nearest(shapely.points(p), return_distance=True, all_matches=False)[1][0] > float(rules["large_corner_m"])
                    and town.ground.is_there(*p)):
                # A driver leaves the car a little from the curb, and not in its direction only.
                turn = math.radians((unit(f"{key} turn {n}") - 0.5) * 3.0)
                d = np.array([d[0] * math.cos(turn) - d[1] * math.sin(turn), d[0] * math.sin(turn) + d[1] * math.cos(turn)])
                out[kind].append([*row(p, d, town.ground), i, round(s, 1)])
                town.take(box)
                s += step
            else:
                s += 5.0
    return out


# --- R18: the xích lô that wait ---------------------------------------------------------------


def slots(town: Town, shade: Shade, lane_id: int, near: tuple[float, float], rules: dict, size) -> list[dict]:
    """The places at the curb of a lane, near a junction, with their shade for each part of the day."""
    lane = town.lanes[lane_id]
    width, _h, length = size
    offset = lane.half - width / 2.0 - float(rules["to_curb_m"])
    out = []
    for s in np.arange(near[0], near[1], 1.5):
        points = lane.line([s, s + length / 2.0, s - length / 2.0], offset)
        out.append({"lane": lane_id, "s": float(s), "at": points[0], **{hour: float(shade.at(hour, points).min()) for hour in shade.suns}})
    return out


def groups(town: Town, shade: Shade, rules: dict, size) -> list[dict]:
    """The groups of xích lô: one for each chosen corner, with a row for the morning, the noon, and the afternoon."""
    streets = rules["streets"]
    length = float(size[2]) + float(rules["gap_m"])
    corners: dict[tuple, list] = defaultdict(list)
    for i, lane in enumerate(town.lanes):
        e = lane.edge
        if e["name"] not in streets or town.across(lane) < float(rules["street_m"]) or lane.length < 16.0:
            continue
        ends = town.corners(lane)
        low, high = rules["corner_m"]
        after = float(rules["after_corner_m"])
        # No xích lô of a group stands nearer to a junction, at the two ends: there the vehicles turn, and they wait.
        first, last = (after if ends[0] else 3.0) + float(size[2]) / 2, lane.length - (low if ends[1] else 3.0) - float(size[2]) / 2
        for end, near in ((e["from"], (first, min(high, last))), (e["to"], (max(lane.length - high, first), last))):
            if ends[0 if end == e["from"] else 1] and near[1] > near[0]:
                corners[(e["name"], end)] += [{**x, "within": (first, last)} for x in slots(town, shade, i, near, rules, size)]
    found = []
    for (name, node), some in corners.items():
        best = {}
        for part, hours in rules["parts"].items():
            good = [x for x in some if min(x[h] for h in hours) > float(rules["deep_m"])]
            good.sort(key=lambda x: -min(x[h] for h in hours))
            for x in good:
                lane = town.lanes[x["lane"]]
                _p, _d, box = town.box(lane, x["s"], lane.half - 0.8, length, 1.3)
                if not town.way_near(box, lane.edge, 1.5) and town.free(box, 1.0):
                    best[part] = x
                    break
        # With no shade there in one part of the day, no xích lô waits there then: its driver is at another place.
        if len(best) >= int(rules["least_parts"]):
            found.append({"street": name, "node": node, "score": 10.0 * len(best) + min(min(best[p][h] for h in rules["parts"][p]) for p in best),
                          "best": best, "slots": some})
    found.sort(key=lambda g: (-g["score"], g["street"], g["node"]))
    chosen, count = [], Counter()
    for g in found:
        at = np.array(town.nodes[g["node"]]["pos"])
        if len(chosen) >= int(rules["groups"]) or count[g["street"]] >= int(streets[g["street"]]) \
                or any(np.linalg.norm(at - o["pos"]) < float(rules["apart_m"]) for o in chosen):
            continue
        # Two groups on one street between two junctions leave room for the row of each one.
        if any(x["lane"] == y["lane"] and abs(x["s"] - y["s"]) < 5.0 * length for o in chosen for x in g["best"].values() for y in o["best"].values()):
            continue
        g["pos"] = at
        chosen.append(g)
        count[g["street"]] += 1
    out = []
    for g in chosen:
        want = 1 + int(unit(f"xich lo {g['street']} {g['node']}") * 2.999)
        parts = {}
        for part, hours in rules["parts"].items():
            if part not in g["best"]:
                continue
            first = g["best"][part]
            lane = town.lanes[first["lane"]]
            line = [x for x in g["slots"] if x["lane"] == first["lane"]]
            places = [first["s"]]
            # The others stand behind and in front of the first one, where the shade is.
            for step in (-1, 1, -2, 2):
                s = first["s"] + step * length
                at = min(line, key=lambda x: abs(x["s"] - s))
                box = town.box(lane, s, lane.half - 0.8, length, 1.3)[2]
                if len(places) < want and at["within"][0] <= s <= at["within"][1] and abs(at["s"] - s) < 1.0 and min(at[h] for h in hours) > 0.0 \
                        and not town.way_near(box, lane.edge, 1.5) and town.free(box, 1.0) and (step * step == 1 or first["s"] + step / 2 * length in places):
                    places.append(s)
            offset = lane.half - float(size[0]) / 2.0 - float(rules["to_curb_m"])
            rows = []
            for s in sorted(places, reverse=True):
                p, d, box = town.box(lane, s, offset, float(size[2]), float(size[0]))
                rows.append([*row(p, d, town.ground), first["lane"], round(s, 1)])
                town.take(box)
            # I measured the shade of each row in the game: a row that stands in the sun does not wait there in that part of the day.
            if not any(p == part and math.hypot(r[0] - x, r[2] - z) < 2.0 for x, z, p in rules.get("in_the_sun", []) for r in rows):
                parts[part] = rows
        out.append({"street": g["street"], "count": min(len(r) for r in parts.values()), "rows": parts})
    return out


def beach_row(town: Town, shade: Shade, rules: dict, size) -> dict:
    """The row at Bãi Sau: on the lane of Thùy Vân near the place of the rules, in the shade when a tree is there."""
    at = np.array(rules["at"], dtype=float)
    length = float(size[2]) + float(rules["gap_m"])
    best = None
    for i, lane in enumerate(town.lanes):
        if lane.edge["name"] != rules["street"] or lane.length < length * rules["count"] + 8.0:
            continue
        for s in np.arange(length * rules["count"] / 2.0 + 4.0, lane.length - length * rules["count"] / 2.0 - 4.0, 2.0):
            offset = lane.half - float(size[0]) / 2.0 - 0.2
            places = [s + (k - (rules["count"] - 1) / 2.0) * length for k in range(rules["count"])]
            points = lane.line(places, offset)
            far = float(np.linalg.norm(points.mean(axis=0) - at))
            if far > float(rules["within_m"]):
                continue
            box = town.box(lane, s, offset, length * rules["count"], 1.4)[2]
            if town.way_near(box, lane.edge, 1.5) or not town.free(box, 1.0):
                continue
            deep = np.mean([np.minimum(shade.at(h, points), 1.0).mean() for h in shade.suns])
            score = far / 40.0 - 2.0 * deep
            if best is None or score < best[0]:
                best = (score, i, places, offset, box)
    if best is None:
        return {}
    _score, i, places, offset, box = best
    lane = town.lanes[i]
    town.take(box)
    rows = []
    for s in reversed(places):
        p, d, _box = town.box(lane, s, offset, float(size[2]), float(size[0]))
        rows.append([*row(p, d, town.ground), i, round(float(s), 1)])
    return {"street": rules["street"], "count": len(rows), "from": rules["from"], "rows": {"day": rows}}


# --- R19: the quán cóc ------------------------------------------------------------------------


def stalls(town: Town, shade: Shade, rules: dict) -> list[dict]:
    """The quán cóc: on free ground between the way along the curb and a house, near a corner or in the shade."""
    shapes = road_shapes.Roads(town.roads)
    named = [r for r in street_trees.named(town.roads) if not street_trees.is_hem(r) and r["type"] in street_trees.TYPES]
    radius, way = float(rules["radius_m"]), float(rules["way_m"])
    junctions = STRtree(shapely.points([n["pos"] for n in town.graph["nodes"] if n.get("junction")]))
    found = []
    for road in named:
        for side, s_all, points, normals in street_trees.curb_points(road):
            for k in range(0, len(s_all), 3):
                edge = points[k] - normals[k] * street_trees.CURB_OUT_M
                near = shapely.Point(edge)
                corner = junctions.query_nearest(near, return_distance=True, all_matches=False)[1]
                corner = float(corner[0]) if len(corner) else 99.0
                if corner < float(rules["corner_m"][0]) or corner > float(rules["corner_m"][1]):
                    continue
                hit = shapes.across(tuple(edge - normals[k] * float(road["width"]) / 2.0), tuple(normals[k]), road["name"])
                curb = hit[0] if hit else float(road["width"]) / 2.0
                start = edge + normals[k] * (curb - float(road["width"]) / 2.0)
                along = np.array([-normals[k][1], normals[k][0]])
                for more in rules["more_m"]:
                    at = start + normals[k] * (way + radius + float(more))
                    # The way of the people goes past its stools: no trunk and no pole stands on it.
                    sides = [at + along * a - normals[k] * b for a, b in ((-radius - 0.4, radius), (radius + 0.4, radius),
                                                                         (radius + 0.4, radius + WALK_M), (-radius - 0.4, radius + WALK_M))]
                    walk = shapely.Polygon(sides)
                    if not (town.tree_points.query(walk, predicate="dwithin", distance=0.25).size
                            or town.poles.query(walk, predicate="dwithin", distance=0.15).size):
                        break
                else:
                    continue
                spot = shapely.Point(at).buffer(radius)
                if (town.houses.query(spot, predicate="intersects").size or not town.houses.query(spot, predicate="dwithin", distance=6.0).size
                        or town.tree_points.query(spot, predicate="dwithin", distance=0.25).size
                        or town.poles.query(spot, predicate="dwithin", distance=0.3).size or not town.free(spot, 0.4)):
                    continue
                if any(line.distance(spot) < (road_shapes.asphalt(other)[1] if not street_trees.is_hem(other) and other["type"] in street_trees.TYPES
                                              else float(other.get("width", 2.0)) / 2.0) + 0.5
                       for line, other in (town.ways[i] for i in town.way_tree.query(spot, predicate="dwithin", distance=12.0))):
                    continue
                height = [town.ground.at(at[0] + dx, at[1] + dz) for dx, dz in ((0, 0), (1.2, 0), (-1.2, 0), (0, 1.2), (0, -1.2))]
                if max(height) - min(height) > float(rules["flat_m"]):
                    continue
                deep = min(float(shade.at(h, at[None, :])[0]) for h in ("09", "15"))
                score = min(deep, 1.5) + (1.0 if corner < 25.0 else 0.0) + 0.5 * unit(f"quan coc {edge[0]:.0f} {edge[1]:.0f}") \
                    + float(rules["streets"].get(road["name"], 0.0))
                found.append((score, road["name"], at, normals[k], spot))
    found.sort(key=lambda f: (-f[0], f[1], f[2][0]))
    out, count = [], Counter()
    for _score, name, at, normal, spot in found:
        if len(out) >= int(rules["count"]):
            break
        if count[name] >= int(rules["most_on_a_street"]) or any(math.hypot(at[0] - o["at"][0], at[1] - o["at"][2]) < float(rules["apart_m"]) for o in out):
            continue
        count[name] += 1
        # Its front looks to the street.
        out.append({"street": name, "at": row(at, -normal, town.ground), "seed": int(unit(f"seed {at[0]:.1f} {at[1]:.1f}") * 10000)})
        town.take(spot)
    return out


def main() -> int:
    rules = json.loads(RULES.read_text(encoding="utf-8"))
    vehicles = json.loads((ROOT / "data" / "traffic.json").read_text(encoding="utf-8"))["vehicles"]
    sizes = {k: v["size"] for k, v in vehicles.items()}
    origin = json.loads((BUILD / "world.json").read_text(encoding="utf-8"))["origin"]
    suns = {h: sun(float(origin["lat"]), float(origin["lon"]), int(rules["day_of_year"]), int(h) * 60.0) for h in rules["hours"]}
    town = Town(rules)
    shade = Shade(town.trees, suns)
    # A palm and a casuarina give a thin shade: the xích lô wait only below a large crown.
    waiting = groups(town, Shade(town._trees(rules["xich_lo"]["below"]), suns), rules["xich_lo"], sizes["xich_lo"])
    beach = beach_row(town, shade, rules["beach"], sizes["xich_lo"])
    drinks = stalls(town, shade, rules["quan_coc"])
    parked = cars(town, rules["cars"], sizes)
    out = {"note": "Plan 0037, step 5: the parked cars, the xích lô that wait, and the quán cóc, made by tools/city/standing.py. "
                   "A place is [x, the height of the ground, z, the direction (x, z), the lane, the distance along it]. Do not change by hand.",
           "status": "check", "cars": dict(sorted(parked.items())), "xich_lo": waiting + ([beach] if beach else []), "quan_coc": drinks}
    text = json.dumps(out, ensure_ascii=False, separators=(",", ":")).replace("]],", "]],\n").replace("}},", "}},\n")
    (BUILD / OUT).write_text(text + "\n", encoding="utf-8")
    print(f"{sum(map(len, parked.values()))} parked vehicles: " + ", ".join(f"{k} {len(v)}" for k, v in parked.items()))
    print(f"{len(waiting)} groups of xích lô: {Counter(g['street'] for g in waiting)}; {Counter(g['count'] for g in waiting)}; the row at Bãi Sau: "
          f"{beach.get('count', 0)}")
    print(f"{len(drinks)} quán cóc: {Counter(d['street'] for d in drinks)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

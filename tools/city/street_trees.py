#!/usr/bin/env python3
"""Puts the trees of the tree map of 2019 on the streets with a name (plan 0037, R10).

Usage:
  python tools/city/street_trees.py

tools/geo/build.py puts street trees only on the large roads (data/geo/build/trees.json).
The tree map (data/geo/build/canopy.png, 4 m for each pixel) shows trees on the small
streets too: 32 % of the curbs of the town are under a crown there. This tool goes along
the two curbs of each street and measures at CURB_OUT_M past the asphalt. Where the map
has a crown of TREE_MIN_M or more and the game has none, it puts a tree, where there is
room:

- on the sidewalk near the curb, with the middle of the sidewalk free for the people;
- if not, on the free ground between the asphalt and a house;
- if not, behind the sidewalk, in a yard whose crown goes over the curb.

No tree stands on the asphalt of a way, in or near a house, in the opening of a hẻm or
of another street, or on a pole. The trees of trees.json stay: the map misses some trees
that the photos show, so it can add a tree and not take one away. A street that has as
many crowns as the map gets no more trees. On the streets of "rows", the photos show a
row of trees that the map misses: there, a tree stands at each "each_m" where there is room.

It writes data/geo/build/street_trees.json. The game reads it with trees.json
(scenes/world/street_trees.gd). Run it after tools/city/poles.py and before
tools/geo/hidden.py. The settings are in data/geo/trees.json ("map_streets").
"""

from __future__ import annotations

import json
import math
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np
import shapely
from PIL import Image
from shapely.geometry import LineString, Point
from shapely.strtree import STRtree

import poles as poles_tool
import road_shapes

ROOT = Path(__file__).resolve().parents[2]
BUILD = ROOT / "data" / "geo" / "build"
# The place of the measure: this far past the asphalt (m), at each STEP_M along the street.
CURB_OUT_M = 2.0
STEP_M = 2.0
TREE_MIN_M = 3.0
# The least distance of a trunk from the asphalt of a way, a house, a pole, the middle line of
# another street, and the edge of a hẻm (m).
ASPHALT_GAP_M = 0.45
HOUSE_GAP_M = 0.75
POLE_GAP_M = 1.3
CROSSING_M = 7.0
HEM_GAP_M = 1.2
# On a sidewalk of this width or more, the trunk stands CURB_IN_M past the curb: the middle stays free.
LEAST_WALK_M = 1.5
CURB_IN_M = 0.45
# How far past the edge of the street a tree can stand (m), and the step of the search.
YARD_M = 5.0
YARD_STEP_M = 0.5
# Two trees are at least this far apart (m).
APART_M = 5.0
# A tree of a row stands at most this far from the point of the measure (m).
ROW_OUT_M = 3.0
TYPES = poles_tool.TYPES + ("service",)


class Canopy:
    """The heights of the tree map (canopy.png)."""

    def __init__(self, build: Path) -> None:
        place = json.loads((build / "world.json").read_text(encoding="utf-8"))["cover"]["canopy"]
        self.x0, self.z0, self.step = float(place["x0"]), float(place["z0"]), float(place["step"])
        self.heights = np.asarray(Image.open(build / place["file"])).astype(float) * float(place["scale_m"])

    def at(self, points: np.ndarray) -> np.ndarray:
        """The heights at points (n x 2, game x, z), 0 past the edge of the map."""
        col = np.round((points[:, 0] - self.x0) / self.step).astype(int)
        row = np.round((points[:, 1] - self.z0) / self.step).astype(int)
        inside = (col >= 0) & (row >= 0) & (col < self.heights.shape[1]) & (row < self.heights.shape[0])
        out = np.zeros(len(points))
        out[inside] = self.heights[row[inside], col[inside]]
        return out

    def most(self, x: float, z: float) -> float:
        """The highest value of the nine pixels round a point: the height of the tree there."""
        col, row = round((x - self.x0) / self.step), round((z - self.z0) / self.step)
        part = self.heights[max(row - 1, 0):row + 2, max(col - 1, 0):col + 2]
        return float(part.max()) if part.size else 0.0


class Crowns:
    """The trees with their crowns, in cells of 16 m."""

    CELL = 16.0

    def __init__(self) -> None:
        self.cells: dict[tuple[int, int], list[tuple[float, float, float]]] = defaultdict(list)

    def add(self, x: float, z: float, radius: float) -> None:
        self.cells[(math.floor(x / self.CELL), math.floor(z / self.CELL))].append((x, z, radius))

    def near(self, x: float, z: float):
        c, r = math.floor(x / self.CELL), math.floor(z / self.CELL)
        for dc in (-1, 0, 1):
            for dr in (-1, 0, 1):
                yield from self.cells.get((c + dc, r + dr), ())

    def covers(self, x: float, z: float) -> bool:
        return any(math.hypot(x - a, z - b) < radius for a, b, radius in self.near(x, z))

    def free(self, x: float, z: float, gap: float) -> bool:
        return all(math.hypot(x - a, z - b) >= gap for a, b, _ in self.near(x, z))


class Obstacles:
    """What a trunk keeps away from."""

    def __init__(self, roads: list[dict], houses: list, poles: list[tuple[float, float]], closed: list) -> None:
        with_points = [r for r in roads if len(r.get("points", [])) >= 2]
        ways = [r for r in with_points if not r.get("tunnel")]
        shapes = []
        for r in ways:
            line = LineString([(p[0], p[2]) for p in r["points"]])
            if is_hem(r):
                shapes.append(line.buffer(float(r["width"]) / 2.0 + HEM_GAP_M, cap_style="flat"))
            elif r["type"] in ("footway", "path", "steps", "pedestrian", "cycleway", "track"):
                shapes.append(line.buffer(float(r["width"]) / 2.0 + 0.2, cap_style="flat"))
            else:
                middle, half = road_shapes.asphalt(r)
                shapes.append(middle.buffer(half + ASPHALT_GAP_M, cap_style="flat"))
        self.asphalt = STRtree(shapes)
        self.houses = STRtree(houses)
        self.poles = STRtree([Point(p) for p in poles])
        self.closed = [shapely.prepared.prep(c) for c in closed]
        self.streets = [r for r in with_points if not is_hem(r) and r["type"] in TYPES]
        self.lines = [LineString([(p[0], p[2]) for p in r["points"]]) for r in self.streets]
        self.line_tree = STRtree(self.lines)

    def free(self, p: Point, name: str) -> bool:
        return not (self.asphalt.query(p, predicate="intersects").size
                    or self.houses.query(p, predicate="dwithin", distance=HOUSE_GAP_M).size
                    or self.poles.query(p, predicate="dwithin", distance=POLE_GAP_M).size
                    or any(c.contains(p) for c in self.closed)
                    or any(self.streets[i].get("name") != name
                           for i in self.line_tree.query(p, predicate="dwithin", distance=CROSSING_M)))


def is_hem(road: dict) -> bool:
    return bool(road.get("hem")) or road["type"] == "alley"


def named(roads: list[dict]) -> list[dict]:
    """The streets with a name that a vehicle can use, but not the hẻm."""
    return [r for r in roads if r.get("name") and not is_hem(r) and r["type"] in TYPES and len(r["points"]) >= 2
            and not r.get("bridge") and not r.get("tunnel")]


def small(road: dict) -> bool:
    return road["type"] in ("residential", "service", "living_street", "unclassified")


def curb_points(road: dict) -> list[tuple[int, np.ndarray, np.ndarray, np.ndarray]]:
    """For each side (+1, -1): the distances along the way, the points of the measure, and the unit vectors away from the street."""
    p = np.array([(q[0], q[2]) for q in road["points"]], dtype=float)
    parts = np.hypot(*np.diff(p, axis=0).T)
    keep = np.concatenate([[True], parts > 1e-6])
    p = p[keep]
    if len(p) < 2:
        return []
    parts = np.hypot(*np.diff(p, axis=0).T)
    at = np.concatenate([[0.0], np.cumsum(parts)])
    s = np.arange(STEP_M / 2.0, at[-1], STEP_M)
    if not len(s):
        return []
    k = np.clip(np.searchsorted(at, s) - 1, 0, len(parts) - 1)
    along = np.diff(p, axis=0)[k] / parts[k][:, None]
    middle = p[k] + along * (s - at[k])[:, None]
    out = []
    for side in (1, -1):
        normal = np.stack([along[:, 1], -along[:, 0]], axis=1) * side
        curb = np.full(len(s), float(road["width"]) / 2.0)
        out.append((side, s, middle + normal * (curb + CURB_OUT_M)[:, None], normal))
    return out


def shares(roads: list[dict], canopy: Canopy, crowns: Crowns) -> dict[str, list[int]]:
    """name -> [the points of the curbs, those under a crown of the map, those under a crown of the game]. "" is all
    the streets, and "small" the small ones."""
    out: dict[str, list[int]] = defaultdict(lambda: [0, 0, 0])
    for road in roads:
        for _side, _s, points, _normal in curb_points(road):
            on_map = canopy.at(points) >= TREE_MIN_M
            game = sum(crowns.covers(x, z) for x, z in points)
            for key in ["", road["name"]] + (["small"] if small(road) else []):
                row = out[key]
                row[0] += len(points)
                row[1] += int(on_map.sum())
                row[2] += game
    return dict(out)


def kind_of(name: str, height: float, key: str, spec: dict) -> str:
    """The type of a tree: the kind of the street (most streets have one), or another one of the mix."""
    given = spec["streets"].get(name)
    if given:
        return given
    if name in spec["hill_streets"]:
        # A road through the forest of a hill has the trees of the forest, the tall ones first.
        return next(kind for kind, least in spec["hill_kinds"] if height >= float(least))
    kinds = [k for k in spec["mix"] if height >= float(spec["least_height_m"].get(k, 0.0))]
    weights = [float(spec["mix"][k]) for k in kinds]

    def pick(value: float) -> str:
        value *= sum(weights)
        for kind, weight in zip(kinds, weights):
            value -= weight
            if value < 0.0:
                return kind
        return kinds[-1]
    return pick(poles_tool.unit("street " + name)) if poles_tool.unit("same " + key) < float(spec["same_share"]) \
        else pick(poles_tool.unit("other " + key))


def places(road: dict, side: int, point: np.ndarray, normal: np.ndarray, streets: road_shapes.Roads):
    """The places of a trunk at this point of the curb, the best first: (x, z)."""
    edge = point - normal * CURB_OUT_M
    found = streets.across(tuple(edge - normal * float(road["width"]) / 2.0), tuple(normal), road["name"])
    curb, walk, has = found if found else (float(road["width"]) / 2.0, 0.0, False)
    start = edge + normal * (curb - float(road["width"]) / 2.0)
    if has and walk >= LEAST_WALK_M:
        yield start + normal * CURB_IN_M
    first = walk + 0.4 if has else ASPHALT_GAP_M + 0.15
    for k in range(int((YARD_M - first) / YARD_STEP_M) + 1):
        yield start + normal * (first + k * YARD_STEP_M)


def add_trees(roads: list[dict], canopy: Canopy, crowns: Crowns, obstacles: Obstacles, streets: road_shapes.Roads, spec: dict,
              radius_of, ground) -> list[tuple[str, float, float, float]]:
    """The new trees: (type, x, z, size)."""
    out = []
    of_name: dict[str, list[dict]] = defaultdict(list)
    for road in roads:
        of_name[road["name"]].append(road)
    for name, ways in sorted(of_name.items()):
        points = [(road, side, s[k], p[k], n[k]) for road in ways for side, s, p, n in curb_points(road) for k in range(len(s))]
        if not points:
            continue
        flat = np.array([p[3] for p in points])
        heights = canopy.at(flat)
        wanted = int((heights >= TREE_MIN_M).sum())
        covered = np.array([crowns.covers(x, z) for x, z in flat])
        for k in np.nonzero((heights >= TREE_MIN_M) & ~covered)[0]:
            if covered.sum() >= wanted:
                break
            if covered[k]:
                continue
            road, side, s, point, normal = points[k]
            key = f"{name} {road['id']} {side} {s:.0f}"
            height = canopy.most(*point)
            kind = kind_of(name, height, key, spec)
            low, high = spec.get("size_on", {}).get(name) or spec["size"].get(kind, [0.85, 1.15])
            tall = float(spec["height_m"][kind])
            size = min(max(height / tall, low), high) * (0.94 + 0.12 * poles_tool.unit("size " + key))
            radius = radius_of(kind) * size
            for x, z in places(road, side, point, normal, streets):
                if math.hypot(x - point[0], z - point[1]) > radius * 0.92 or not crowns.free(x, z, APART_M):
                    continue
                if not ground.is_there(x, z) or not obstacles.free(Point(x, z), name):
                    continue
                crowns.add(x, z, radius)
                out.append((kind, float(x), float(z), round(size, 2)))
                near = np.hypot(flat[:, 0] - x, flat[:, 1] - z) < radius
                covered |= near
                break
    return out


def add_rows(roads: list[dict], crowns: Crowns, obstacles: Obstacles, streets: road_shapes.Roads, spec: dict,
             radius_of, ground) -> list[tuple[str, float, float, float]]:
    """The trees of the rows that the photos show ("rows"): (type, x, z, size)."""
    out = []
    for road in roads:
        row = spec.get("rows", {}).get(road["name"])
        if not row:
            continue
        for side, s, points, normals in curb_points(road):
            for k in range(len(s)):
                if points[k][1] > float(row.get("z_below", math.inf)):
                    continue
                key = f"row {road['name']} {road['id']} {side} {s[k]:.0f}"
                gap = float(row["each_m"]) * (0.8 + 0.4 * poles_tool.unit("gap " + key))
                for x, z in places(road, side, points[k], normals[k], streets):
                    # The other side of the street has a row of its own.
                    if math.hypot(x - points[k][0], z - points[k][1]) > ROW_OUT_M or not crowns.free(x, z, gap):
                        continue
                    if not ground.is_there(x, z) or not obstacles.free(Point(x, z), road["name"]):
                        continue
                    kind = kind_of(road["name"], 0.0, key, spec)
                    low, high = spec.get("size_on", {}).get(road["name"]) or spec["size"][kind]
                    size = low + (high - low) * poles_tool.unit("size " + key)
                    crowns.add(x, z, radius_of(kind) * size)
                    out.append((kind, float(x), float(z), round(size, 2)))
                    break
    return out


def pole_places(build: Path) -> list[tuple[float, float]]:
    import base64
    data = json.loads((build / "street_poles.json").read_text(encoding="utf-8"))
    rows = np.frombuffer(base64.b64decode(data["poles"]), dtype="<f4").reshape(-1, 4)
    return [(float(r[0]), float(r[2])) for r in rows]


def main() -> int:
    roads = json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))["roads"]
    spec = json.loads((ROOT / "data" / "geo" / "trees.json").read_text(encoding="utf-8"))["map_streets"]
    types = json.loads((ROOT / "data" / "trees" / "types.json").read_text(encoding="utf-8"))["types"]
    trees = json.loads((BUILD / "trees.json").read_text(encoding="utf-8"))["types"]
    showcase = json.loads((ROOT / "data" / "showcase" / "bai_truoc.json").read_text(encoding="utf-8"))["outline"]
    canopy, ground = Canopy(BUILD), poles_tool.Ground(BUILD)

    def radius_of(kind: str) -> float:
        return float(types[kind].get("crown_width", 2.0 * float(spec["crown_radius_m"].get(kind, 3.0)))) / 2.0
    crowns = Crowns()
    for kind, some in trees.items():
        for p in some:
            crowns.add(p[0], p[2], radius_of(kind))
    outlines, _fronts = poles_tool.town_of(BUILD / "town")
    streets = named(roads)
    before = shares(streets, canopy, crowns)
    obstacles = Obstacles(roads, outlines, pole_places(BUILD), [shapely.Polygon(showcase)])
    shapes = road_shapes.Roads(roads)
    new = add_trees(streets, canopy, crowns, obstacles, shapes, spec, radius_of, ground)
    rows = add_rows(streets, crowns, obstacles, shapes, spec, radius_of, ground)
    new += rows
    after = shares(streets, canopy, crowns)
    out: dict[str, list] = {kind: [] for kind in sorted({t[0] for t in new})}
    for kind, x, z, size in sorted(new):
        out[kind].append([round(x, 2), round(ground.at(x, z), 2), round(z, 2), size])
    record = {"note": "The trees of the tree map of 2019 on the streets with a name (tools/city/street_trees.py, plan 0037, R10). "
                      "Each tree is [x, the height of the ground, z, its size]. Do not change by hand.",
              "count": len(new), "types": out}
    text = json.dumps(record, ensure_ascii=False, separators=(",", ":")).replace("]],", "]],\n")
    (BUILD / "street_trees.json").write_text(text + "\n", encoding="utf-8")
    print(f"{len(rows)} trees of the rows of the photos")
    print(f"{len(new)} trees: " + ", ".join(f"{kind} {len(some)}" for kind, some in out.items()))
    print("The part of the curbs under a crown: the map of 2019, the game before, the game now")
    for name in ["", "small"] + spec["report"]:
        if name in after:
            n, on_map, _ = after[name]
            print(f"  {name or 'all'}: {100 * on_map / n:.0f} %, {100 * before[name][2] / n:.0f} %, {100 * after[name][2] / n:.0f} %")
    return 0


if __name__ == "__main__":
    sys.exit(main())

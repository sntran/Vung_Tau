#!/usr/bin/env python3
"""Measures the width of each street between the fronts of the buildings on its two sides.

Usage:
  python tools/city/street_widths.py

Only 9 of the 4124 roads of data/geo/build/roads.json have a width tag in
OSM: the others take the width of their type (data/geo/road_widths.json).
In Vũng Tàu most houses stand at the edge of their lot, so the distance
between the building fronts on the two sides of a street is the width of the
carriageway and the two sidewalks.

For each road, the tool takes a point every STEP_M along its line (not in
the first and the last END_M, near the junctions), casts a line to the left
and to the right at a right angle, up to the limit of the type (SIDE_MAX_M),
and finds the first footprint of data/city/footprints.json that each line
hits. Between two houses, a line can go through a gap and hit a house of the
next row. Thus the front line of each side is the lower quartile of the hits
on that side, and the width of the road is the sum of the two front lines.

It writes data/city/street_widths.json: for each road, the OSM way, the name,
the type, the width that the game uses now, the median, the lower and upper
quartiles of the measure, the median distance to each side, the number of
points, and the part of the points with buildings on both sides. A measure
from few points, or with a low part, is not sure: a park, the sea, or a lot
with no building is on one side.

The measure is the width between the building fronts: the carriageway, the
two sidewalks, and a front yard if there is one. It is not the width of the
carriageway, and the footprints are of today, not of 2019.
"""

from __future__ import annotations

import json
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon

ROOT = Path(__file__).resolve().parents[2]
ROADS = ROOT / "data" / "geo" / "build" / "roads.json"
FOOTPRINTS = ROOT / "data" / "city" / "footprints.json"
OUT = ROOT / "data" / "city" / "street_widths.json"
STEP_M = 6.0
END_M = 10.0
# The longest line to each side, by type. A hẻm is narrow: a longer line hits the houses of the next row.
SIDE_MAX_M = {"primary": 30.0, "secondary": 25.0, "tertiary": 20.0, "unclassified": 15.0, "residential": 12.0,
              "living_street": 8.0, "pedestrian": 15.0, "service": 8.0, "alley": 6.0, "track": 10.0,
              "footway": 6.0, "path": 6.0, "cycleway": 8.0}
HEM_SIDE_MAX_M = 6.0
DEFAULT_SIDE_MAX_M = 12.0
# A measure is sure when it has at least SURE_POINTS points and at least
# SURE_SHARE of the points have buildings on both sides.
SURE_POINTS = 4
SURE_SHARE = 0.4
SKIP_TYPES = {"steps", "construction", "proposed", "platform", "raceway", "bus_stop", "corridor", "elevator"}


def log(text: str) -> None:
    print(f"[street_widths] {text}", flush=True)


def samples(points: list[list[float]]) -> list[tuple[np.ndarray, np.ndarray]]:
    """The points along the line every STEP_M (not near the ends) and the unit normal (to the left) at each."""
    line = LineString(points)
    length = line.length
    result = []
    d = END_M
    while d <= length - END_M:
        a = line.interpolate(max(d - 1.0, 0.0))
        b = line.interpolate(min(d + 1.0, length))
        tangent = np.array([b.x - a.x, b.y - a.y])
        norm = np.linalg.norm(tangent)
        if norm > 1e-6:
            tangent /= norm
            p = line.interpolate(d)
            result.append((np.array([p.x, p.y]), np.array([-tangent[1], tangent[0]])))
        d += STEP_M
    return result


def main() -> int:
    roads = json.loads(ROADS.read_text(encoding="utf-8"))["roads"]
    data = json.loads(FOOTPRINTS.read_text(encoding="utf-8"))
    polygons = []
    for footprint in data["footprints"]:
        if len(footprint["outline"]) < 4:
            continue
        polygon = Polygon(footprint["outline"])
        if not polygon.is_valid:
            polygon = polygon.buffer(0)
        if not polygon.is_empty and polygon.area > 4.0:
            polygons.append(polygon)
    tree = shapely.STRtree(polygons)
    boundaries = shapely.boundary(np.array(polygons, dtype=object))
    log(f"{len(polygons)} footprints, {len(roads)} roads")

    origins, rays, owner = [], [], []
    for index, road in enumerate(roads):
        if road["type"] in SKIP_TYPES or len(road["points"]) < 2:
            continue
        points = [[p[0], p[2]] for p in road["points"]]
        reach = HEM_SIDE_MAX_M if road["hem"] else SIDE_MAX_M.get(road["type"], DEFAULT_SIDE_MAX_M)
        for p, n in samples(points):
            for side in (1.0, -1.0):
                end = p + side * n * reach
                origins.append(Point(p))
                rays.append(LineString([p, end]))
                owner.append((index, side))
    origins_a = np.array(origins, dtype=object)
    rays_a = np.array(rays, dtype=object)
    log(f"{len(rays)} rays")

    distance = np.full(len(rays), np.inf)
    inside = np.zeros(len(rays), dtype=bool)
    pairs = tree.query(rays_a, predicate="intersects")
    ray_i, poly_j = pairs
    # A sample point in a footprint (a road under a building, or a wrong footprint) does not count.
    contains = shapely.contains(np.array(polygons, dtype=object)[poly_j], origins_a[ray_i])
    inside[ray_i[contains]] = True
    hits = shapely.intersection(rays_a[ray_i], boundaries[poly_j])
    d = shapely.distance(origins_a[ray_i], hits)
    np.minimum.at(distance, ray_i, np.where(np.isfinite(d), d, np.inf))

    sides: dict[int, tuple[list[float], list[float]]] = defaultdict(lambda: ([], []))
    both: dict[int, list[float]] = defaultdict(list)
    tries: dict[int, int] = defaultdict(int)
    for k in range(0, len(rays), 2):
        index = owner[k][0]
        tries[index] += 1
        if inside[k] or inside[k + 1]:
            continue
        left, right = distance[k], distance[k + 1]
        if np.isfinite(left):
            sides[index][0].append(float(left))
        if np.isfinite(right):
            sides[index][1].append(float(right))
        if np.isfinite(left) and np.isfinite(right):
            both[index].append(float(left + right))

    result = []
    by_type: dict[str, list[float]] = defaultdict(list)
    for index, road in enumerate(roads):
        if index not in tries:
            continue
        left, right = sides.get(index, ([], []))
        record = {"osm": road["id"], "name": road["name"], "type": road["type"], "hem": road["hem"],
                  "game_width_m": road["width"], "game_width_source": road["width_source"],
                  "points": tries[index], "left_hits": len(left), "right_hits": len(right),
                  "both_sides": len(both.get(index, []))}
        if left and right:
            front_left = float(np.percentile(left, 25))
            front_right = float(np.percentile(right, 25))
            record.update({
                "width_m": round(front_left + front_right, 1),
                "left_m": round(front_left, 1),
                "right_m": round(front_right, 1),
            })
        if both.get(index):
            widths = np.array(both[index])
            record.update({
                "median_m": round(float(np.median(widths)), 1),
                "p25_m": round(float(np.percentile(widths, 25)), 1),
                "p75_m": round(float(np.percentile(widths, 75)), 1),
            })
        share = min(len(left), len(right)) / tries[index]
        record["share"] = round(share, 2)
        record["sure"] = bool(min(len(left), len(right)) >= SURE_POINTS and share >= SURE_SHARE)
        if record["sure"]:
            by_type["hem" if road["hem"] else road["type"]].append(record["width_m"])
        result.append(record)

    summary = {kind: {"roads": len(values), "median_m": round(float(np.median(values)), 1),
                      "p25_m": round(float(np.percentile(values, 25)), 1),
                      "p75_m": round(float(np.percentile(values, 75)), 1)}
               for kind, values in sorted(by_type.items())}
    by_name: dict[str, list[float]] = defaultdict(list)
    for record in result:
        if record["sure"] and record["name"]:
            by_name[record["name"]].append(record["width_m"])
    names = {name: {"ways": len(v), "median_m": round(float(np.median(v)), 1), "min_m": round(min(v), 1),
                    "max_m": round(max(v), 1)} for name, v in sorted(by_name.items())}
    OUT.write_text(json.dumps({
        "note": ("The width of each road between the fronts of the buildings on its two sides "
                 "(tools/city/street_widths.py), from the footprints of data/city/footprints.json (today's data). "
                 "It is the carriageway, the two sidewalks, and the front yards: not the carriageway only. "
                 "width_m = left_m + right_m: the front line of each side is the lower quartile of the hits on "
                 "that side (one point every 6 m, lines up to the limit of the type: 6 m for a hẻm). left and "
                 "right: of the direction of the OSM way. median_m, p25_m, p75_m: of the points with buildings on "
                 "both sides, for a check. sure: at least 4 hits on each side, and hits on each side at 40 % of "
                 "the points. by_type: the sure widths of each type (hem: a hẻm of road_widths.json). by_name: "
                 "the sure widths of the ways of each street name."),
        "source_release": data.get("release"),
        "by_type": summary,
        "by_name": names,
        "roads": result,
    }, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    sure = sum(1 for r in result if r["sure"])
    log(f"{len(result)} roads measured, {sure} sure")
    log(json.dumps(summary, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())

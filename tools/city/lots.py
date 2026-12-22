#!/usr/bin/env python3
"""Cuts the fronts of a street into lots, one house on each lot, from the data of 2019.

Usage:
  python tools/city/lots.py
  python tools/city/lots.py --lines   (only when a street gets its first lots)

The houses of plan 0009 (data/geo/build/houses.json) are three models of
World, scaled to their lots. All of them look the same, and their heights do
not come from the data. This tool gives each lot its own house from the data:

- The front line, the depth, and the height of each lot come from the 2.5D
  raster of Google Open Buildings of 2019 (data/city/buildings_2019.tif, one
  cell is 2 m). Along each side of the street, every STEP_M, the tool reads
  the cells on a line at a right angle to the street: the first built cell
  is the front, the built cells behind it give the depth, and their height
  is the height of the house there.
- The tool measures from the lines and the widths of data/city/lot_lines.json,
  not from the roads of the game. Thus no building moves when a street gets
  another line or another width (plan 0032, Q9 to Q14). A new street of STREETS
  gets its line from roads.json with --lines.
- A run of built fronts is cut into lots where the height changes (a step of
  STEP_HEIGHT_M or more). A part that is wider than LOT_MAX_M is cut again
  into lots of LOT_MIN_M to LOT_MAX_M (a tube house of Vũng Tàu is about
  4 m to 5 m wide). The width of each lot comes from its id, so each build
  gives the same lots.
- A footprint of data/city/footprints.json (Overture and OSM, today's data)
  on the front that is WIDE_M wide or more is one lot (a villa, a hotel, or
  an office), not a row of tube houses.
- A lot on the surface of another road (a side street or a hẻm) is not a
  lot: the opening of the side street stays open. A lot with no street of its
  name within STREET_FAR_M of its front is out too: the street was not there in
  January 2019, and the box of the town shows the building.
- A place of data/city/places.json (today's data) near the front of a lot
  makes its ground floor a shop, with a sign of its kind (never its name,
  AGENTS.md, section 4).
- The color of the roof comes from the Sentinel-2 image of 28 January 2019
  (data/city/sentinel2_2019-01-28.png, one pixel is 10 m). The pixel mixes
  the roofs of two or three houses, so it only tells a red roof from a grey
  one.

It writes data/geo/build/lots.json. The node DataLots of the game
(scenes/world/data_lots.gd) puts a house of the house kit (TubeHouse) on
each lot, and the town leaves out its boxes under the lots. With the argument
--look=old (on the web, the URL parameter look=old), the game does not read it.
tools/geo/build.py reads the lots of the last build for the widths of the
sidewalks (geodata/narrow_walks.py).

The data does not give the front of a house: its color, its windows, its
balconies, its signs, and its gate. The tool and the game take these from
the rules of the house kit (plan 0004), with the id of the lot as the seed.
"""

from __future__ import annotations

import hashlib
import json
import math
import sys
import unicodedata
from pathlib import Path

import numpy as np
import shapely
import shapely.ops
import tifffile
from PIL import Image
from shapely.geometry import LineString, Point, Polygon
from shapely.strtree import STRtree

import road_shapes

ROOT = Path(__file__).resolve().parents[2]
CITY = ROOT / "data" / "city"
BUILD = ROOT / "data" / "geo" / "build"

# The lines and the widths of the streets that the lots are cut from.
LINES = CITY / "lot_lines.json"

# The streets of the old center of the town (around Lê Lợi and Ba Cu), in the
# order of the build: at a corner, the lot goes to the street that comes first.
# The tool takes all the roads of each name in AREA, cuts them into pieces of
# PIECE_M, and makes the lots of each piece. A side of a piece with built
# fronts on less than BUILT_SHARE of its length (a park, a school, a wall) has
# no lots and no sidewalk.
STREETS = [
    "Lê Lợi", "Ba Cu", "Trần Hưng Đạo", "Thống Nhất", "Lê Lai", "Lê Quý Đôn", "Nguyễn Văn Trỗi",
    "Lý Thường Kiệt", "Lý Tự Trọng", "Đồ Chiểu", "Trưng Nhị", "Hoàng Diệu", "Phạm Ngũ Lão", "Nguyễn Du",
]
# The box of the old center (game x, z): x from, x to, z from, z to.
AREA = (-300.0, 1000.0, -1750.0, 260.0)
PIECE_M = 150.0
PIECE_MIN_M = 40.0
AREA_NOTE = "the old center"
BUILT_SHARE = 0.35
# A lot that covers more than this share of a lot of an earlier street is out.
OVERLAP = 0.15

# The game frame: x = E - E0, z = -(N - N0) (UTM zone 48N).
E0, N0 = 727110.0, 1144150.0
STEP_M = 1.0
SCAN_M = 30.0
PRESENT = 50
LOT_MIN_M = 3.6
LOT_MAX_M = 6.4
STEP_HEIGHT_M = 2.5
WIDE_M = 8.0
DEPTH_MIN_M = 8.0
DEPTH_MAX_M = 24.0
# A lot stays at least ROAD_GAP_M out of the asphalt of each road (from curb to
# curb, as the game draws it: road_shapes.py): report 0032,
# D-0032-05 (the limit is 0.3 m in). A lot that goes in is cut along the street
# in steps of CUT_STEP_M, and its depth in steps of CUT_STEP_M, to the largest
# part that stays out with at least LOT_MIN_M and DEPTH_MIN_M; else it is out.
ROAD_GAP_M = 0.1
CUT_STEP_M = 0.25
# A lot whose front is farther than this from the asphalt of each street of its name is out (m).
STREET_FAR_M = 14.0
# The steps of the curb of a sidewalk (m), and the largest error of its simple line (m).
CURB_STEP_M = 1.0
CURB_ERROR_M = 0.03
FLOOR_M = 3.4
# A building of more than TALL_FLOORS floors, or a lot wider than this, keeps
# its box of the town (a hotel or an office, not a house of the kit).
TALL_FLOORS = 9
# The sign of a place by its category (generic words, never a name).
SIGNS = {
    "restaurant": "QUÁN ĂN", "casual_eatery": "QUÁN ĂN", "fast_food_restaurant": "QUÁN ĂN",
    "vietnamese_restaurant": "PHỞ", "noodles_restaurant": "PHỞ", "seafood_restaurant": "HẢI SẢN",
    "coffee_shop": "CÀ PHÊ", "cafe": "CÀ PHÊ", "non_alcoholic_beverage_venue": "NƯỚC MÍA",
    "bar": "BIA", "hotel": "KHÁCH SẠN", "private_lodging": "NHÀ NGHỈ",
    "personal_or_beauty_service": "CẮT TÓC", "pharmacy": "NHÀ THUỐC",
    "fashion_and_apparel_store": "THỜI TRANG", "electronics_store": "ĐIỆN THOẠI",
    "flowers_and_gifts_store": "HOA TƯƠI", "books_music_and_video_store": "NHÀ SÁCH",
    "convenience_store": "TẠP HÓA", "grocery_store": "TẠP HÓA",
}
SIGN_COLORS = [("#C4362C", "#F2C33C"), ("#1F5FA8", "#FFFFFF"), ("#2E7D4F", "#FFFFFF"), ("#F2C33C", "#C4362C"),
               ("#FFFFFF", "#C4362C")]


def unit(text: str) -> float:
    """A number from 0 to 1 from a text (the same on each build)."""
    return int(hashlib.sha1(text.encode("utf-8")).hexdigest()[:8], 16) / 0xFFFFFFFF


class Raster:
    """The 2.5D raster of 2019 in the game frame."""

    def __init__(self) -> None:
        meta = json.loads((CITY / "buildings_2019.json").read_text())
        self.ox, self.oy = meta["origin_utm"]
        self.cell = float(meta["grid_m"])
        self.data = tifffile.imread(CITY / "buildings_2019.tif")

    def at(self, x: float, z: float) -> tuple[int, float, int]:
        """The presence (%), the height (m), and the change at a point."""
        row = int((self.oy - (N0 - z)) / self.cell)
        col = int((x + E0 - self.ox) / self.cell)
        if not (0 <= row < self.data.shape[0] and 0 <= col < self.data.shape[1]):
            return 0, 0.0, 0
        p, h, c = self.data[row, col]
        return int(p), float(h) / 10.0, int(c)


class Sentinel:
    """The Sentinel-2 image of 28 January 2019 in the game frame."""

    def __init__(self) -> None:
        meta = json.loads((CITY / "sentinel2_2019-01-28.json").read_text())
        self.ox, self.oy = meta["top_left_utm"]
        self.cell = float(meta["pixel_m"])
        self.image = np.asarray(Image.open(CITY / "sentinel2_2019-01-28.png").convert("RGB"), dtype=float)

    def at(self, x: float, z: float) -> tuple[float, float, float]:
        row = int((self.oy - (N0 - z)) / self.cell)
        col = int((x + E0 - self.ox) / self.cell)
        row = min(max(row, 0), self.image.shape[0] - 1)
        col = min(max(col, 0), self.image.shape[1] - 1)
        r, g, b = self.image[row, col]
        return float(r), float(g), float(b)


def street_line(roads: list, street: dict) -> LineString:
    """The line of the street (game x, z), cut to its length."""
    if "line_coords" in street:
        return LineString(street["line_coords"])
    lines = [LineString([(p[0], p[2]) for p in r["points"]]) for r in roads if r["id"] in street["ways"]]
    line = shapely.line_merge(shapely.union_all(lines))
    if line.geom_type == "MultiLineString":
        line = max(line.geoms, key=lambda g: g.length)
    if street.get("from_end"):
        line = LineString(list(line.coords)[::-1])
    start = float(street.get("start_m", 0.0))
    length = min(float(street.get("length_m", line.length)), line.length - start)
    return shapely.ops.substring(line, start, start + length)


def frame(line: LineString, s: float) -> tuple[tuple[float, float], tuple[float, float]]:
    """The point at s along the line and the unit direction there."""
    a = line.interpolate(max(s - 1.0, 0.0))
    b = line.interpolate(min(s + 1.0, line.length))
    dx, dz = b.x - a.x, b.y - a.y
    n = math.hypot(dx, dz) or 1.0
    p = line.interpolate(s)
    return (p.x, p.y), (dx / n, dz / n)


def normal(direction: tuple[float, float], side: int) -> tuple[float, float]:
    """The normal to the left (side +1) or to the right (side -1) of the way."""
    return direction[1] * side, -direction[0] * side


def scan(raster: Raster, line: LineString, side: int, s: float, half: float) -> dict:
    """The cells on a line at a right angle to the street at s: the front, the depth, and the height."""
    (x, z), d = frame(line, s)
    nx, nz = normal(d, side)
    front = None
    heights = []
    gap = 0.0
    depth = 0.0
    t = half + 0.5
    while t <= SCAN_M:
        p, h, _ = raster.at(x + nx * t, z + nz * t)
        if p >= PRESENT:
            if front is None:
                front = t
            heights.append(h)
            depth = t - front + 1.0
            gap = 0.0
        elif front is not None:
            gap += 0.5
            if gap > 2.0:
                break
        elif t > half + 9.0:
            break
        t += 0.5
    if front is None:
        return {"s": s, "built": False}
    # The highest cell is often the roof room or a tank: the upper quartile is the roof.
    return {"s": s, "built": True, "front": front, "depth": depth, "height": float(np.percentile(heights, 75))}


def cut_run(run: list[dict], key: str) -> list[tuple[float, float]]:
    """The lots (s0, s1) of a run of built fronts: cut at the steps of height, then to the width of a tube house."""
    parts = []
    start = 0
    for i in range(1, len(run)):
        before = np.median([r["height"] for r in run[max(start, i - 3):i]])
        after = np.median([r["height"] for r in run[i:i + 3]])
        if abs(after - before) >= STEP_HEIGHT_M and run[i]["s"] - run[start]["s"] >= LOT_MIN_M:
            parts.append((run[start]["s"], run[i]["s"]))
            start = i
    parts.append((run[start]["s"], run[-1]["s"] + STEP_M))
    # A part narrower than a lot joins its neighbor.
    merged: list[list[float]] = []
    for a, b in parts:
        if merged and (b - a < LOT_MIN_M or merged[-1][1] - merged[-1][0] < LOT_MIN_M):
            merged[-1][1] = b
        else:
            merged.append([a, b])
    lots = []
    for a, b in merged:
        length = b - a
        if length < LOT_MIN_M * 0.8:
            continue
        if length <= LOT_MAX_M:
            lots.append((a, b))
            continue
        at = a
        i = 0
        while b - at > LOT_MAX_M:
            w = LOT_MIN_M + unit(f"{key}:{round(a)}:{i}") * (LOT_MAX_M - 1.0 - LOT_MIN_M)
            if b - at - w < LOT_MIN_M:
                w = (b - at) / 2.0
            lots.append((at, at + w))
            at += w
            i += 1
        lots.append((at, b))
    return lots


def lot_polygon(line: LineString, side: int, s0: float, s1: float, front: float, depth: float) -> Polygon:
    (x0, z0), d0 = frame(line, s0)
    (x1, z1), d1 = frame(line, s1)
    n0 = normal(d0, side)
    n1 = normal(d1, side)
    return Polygon([
        (x0 + n0[0] * front, z0 + n0[1] * front),
        (x1 + n1[0] * front, z1 + n1[1] * front),
        (x1 + n1[0] * (front + depth), z1 + n1[1] * (front + depth)),
        (x0 + n0[0] * (front + depth), z0 + n0[1] * (front + depth)),
    ])


def into_road(ctx: "Context", poly: Polygon) -> float:
    """How far the lot goes into the asphalt of a road (m): the most of the half
    width of a road less the distance of the lot from its middle line. Zero or
    less: the lot is out of all the roads (the roads of the game, and the lines
    that the lots are cut from)."""
    worst = -math.inf
    for i in ctx.keep_tree.query(poly.buffer(ctx.widest)):
        line, half = ctx.keep[i]
        worst = max(worst, half - poly.distance(line))
    return worst


def out_of_roads(ctx: "Context", line: LineString, side: int, s0: float, s1: float, front: float,
                 depth: float) -> tuple[float, float, float] | None:
    """The part of the lot that stays ROAD_GAP_M out of each road: (s0, s1,
    depth) with the largest area, or None when no part of at least LOT_MIN_M
    by DEPTH_MIN_M stays out."""
    if into_road(ctx, lot_polygon(line, side, s0, s1, front, depth)) <= -ROAD_GAP_M:
        return s0, s1, depth
    best = None
    steps = int((s1 - s0 - LOT_MIN_M) / CUT_STEP_M)
    for a in range(steps + 1):
        for b in range(steps + 1 - a):
            c0, c1 = s0 + a * CUT_STEP_M, s1 - b * CUT_STEP_M
            if best is not None and (c1 - c0) * depth <= best[0]:
                continue
            d = depth
            while d >= DEPTH_MIN_M:
                if into_road(ctx, lot_polygon(line, side, c0, c1, front, d)) <= -ROAD_GAP_M:
                    if best is None or (c1 - c0) * d > best[0]:
                        best = ((c1 - c0) * d, c0, c1, d)
                    break
                d -= CUT_STEP_M
    return None if best is None else best[1:]


def keep_width(road: dict) -> float:
    """The width that a lot stays out of (m): the asphalt of a street of the
    traffic (its sidewalk goes to the front of the lots), else the road with its
    sidewalks."""
    return float(road.get("asphalt") or road.get("width", 8.0))


class Context:
    """The data that all the pieces share, with search trees."""

    def __init__(self, game_roads: list, lines: list, footprints: list, places: list, keep_out: list[Polygon]) -> None:
        # The roads of the measure: the streets of lot_lines.json, and the other roads of the game.
        names = {r["name"] for r in lines}
        roads = lines + [{**r, "width": keep_width(r)} for r in game_roads if r.get("name") not in names]
        self.roads = roads
        self.game = road_shapes.Roads(game_roads)
        self.streets: dict[str, list] = {}
        self.ways: dict[str, list[int]] = {}
        for r in self.game.roads:
            self.streets.setdefault(r.get("name", ""), []).append(road_shapes.asphalt(r))
            self.ways.setdefault(r.get("name", ""), []).append(r["id"])
        self.road_ids = [r["id"] for r in roads if len(r.get("points", [])) >= 2]
        by_id = {r["id"]: r for r in roads}
        self.road_lines = [LineString([(p[0], p[2]) for p in by_id[i]["points"]]) for i in self.road_ids]
        self.road_shapes = [line.buffer(float(by_id[i].get("width", 4.0)) / 2.0, cap_style="flat")
                            for i, line in zip(self.road_ids, self.road_lines)]
        self.road_widths = [float(by_id[i].get("width", 8.0)) for i in self.road_ids]
        self.keep = [(line, width / 2.0) for line, width in zip(self.road_lines, self.road_widths)]
        self.keep += [road_shapes.asphalt(r) if "asphalt" in r else (line, float(r["width"]) / 2.0)
                      for r, line in zip(self.game.roads, self.game.lines)]
        self.widest = max((half for _line, half in self.keep), default=4.0)
        self.keep_tree = STRtree([line for line, _half in self.keep])
        self.road_tree = STRtree(self.road_shapes)
        self.line_tree = STRtree(self.road_lines)
        self.footprints = []
        polys = []
        for f in footprints:
            poly = Polygon(f["outline"])
            if not poly.is_valid:
                poly = poly.buffer(0)
            self.footprints.append(f)
            polys.append(poly)
        self.fp_polys = polys
        self.fp_tree = STRtree(polys)
        self.places = places
        self.place_points = [Point(p["x"], p["z"]) for p in places]
        self.place_tree = STRtree(self.place_points)
        self.keep_out = keep_out
        self.keep_out_tree = STRtree(keep_out)
        # The lots of the pieces before, by cell of 20 m.
        self.taken: dict[tuple[int, int], list[Polygon]] = {}

    def overlaps_taken(self, poly: Polygon) -> bool:
        x0, z0, x1, z1 = poly.bounds
        for cx in range(int(x0 // 20), int(x1 // 20) + 1):
            for cz in range(int(z0 // 20), int(z1 // 20) + 1):
                for other in self.taken.get((cx, cz), []):
                    if other.intersects(poly) and other.intersection(poly).area > OVERLAP * min(poly.area, other.area):
                        return True
        return False

    def take(self, poly: Polygon) -> None:
        x0, z0, x1, z1 = poly.bounds
        for cx in range(int(x0 // 20), int(x1 // 20) + 1):
            for cz in range(int(z0 // 20), int(z1 // 20) + 1):
                self.taken.setdefault((cx, cz), []).append(poly)


def lots_of_street(street: dict, ctx: Context, raster: Raster, sentinel: Sentinel) -> dict:
    line = street_line(ctx.roads, street)
    way_ids = set(street["ways"])
    # The width of the road at the middle of the piece.
    middle = line.interpolate(0.5, normalized=True)
    widths = [ctx.road_widths[i] for i in ctx.line_tree.query(middle.buffer(3.0))
              if ctx.road_ids[i] in way_ids and ctx.road_lines[i].distance(middle) < 3.0]
    half = max(widths) / 2.0 if widths else 4.0
    zone = line.buffer(SCAN_M + 4.0)
    others = [ctx.road_shapes[i] for i in ctx.road_tree.query(zone) if ctx.road_ids[i] not in way_ids]
    other_tree = STRtree(others)
    fp_polys = [(ctx.footprints[i], ctx.fp_polys[i]) for i in ctx.fp_tree.query(line.buffer(half + 14.0))
                if ctx.fp_polys[i].distance(line) < half + 14.0]
    place_points = [(ctx.places[i], ctx.place_points[i]) for i in ctx.place_tree.query(line.buffer(half + 16.0))]
    lots = []
    sidewalks = []
    dropped = {"empty": 0, "road": 0, "tall": 0, "open": 0, "corner": 0, "kept": 0, "cut": 0, "no street": 0}
    for side in (1, -1):
        name = "left" if side > 0 else "right"
        samples = []
        s = 0.0
        while s < line.length:
            samples.append(scan(raster, line, side, s, half))
            s += STEP_M
        built = [r for r in samples if r["built"]]
        if len(built) < BUILT_SHARE * len(samples):
            dropped["open"] += 1
            continue
        # One front line for the side: the lower quartile of the fronts (a
        # house that stands back from the street is the exception).
        front = float(np.percentile([r["front"] for r in built], 25))
        front = min(max(front, half + 1.5), half + 7.0)
        sidewalks += strips(ctx, street["name"], line, side, front)
        # The wide footprints on the front: one lot each.
        wide = []
        for f, poly in fp_polys:
            ss = [line.project(Point(c)) for c in poly.exterior.coords]
            s0, s1 = max(min(ss), 0.0), min(max(ss), line.length)
            c = poly.representative_point()
            (px, pz), d = frame(line, line.project(c))
            nx, nz = normal(d, side)
            if (c.x - px) * nx + (c.y - pz) * nz <= 0 or poly.distance(line) > front + 3.0:
                continue
            # Only a footprint drawn by a person (OSM): a machine outline
            # often joins a row of tube houses into one building.
            if s1 - s0 >= WIDE_M and "OpenStreetMap" in f.get("sources", []):
                wide.append((s0, s1, f))
        runs: list[list[dict]] = []
        for r in samples:
            in_wide = any(a <= r["s"] <= b for a, b, _ in wide)
            if r["built"] and not in_wide and r["front"] <= front + 4.0:
                if runs and r["s"] - runs[-1][-1]["s"] <= STEP_M * 2.5:
                    runs[-1].append(r)
                else:
                    runs.append([r])
        spans = []
        for run in runs:
            for a, b in cut_run(run, f"{street['id']}-{name}"):
                part = [r for r in run if a <= r["s"] < b]
                spans.append({"s0": a, "s1": b, "rows": part, "source": "raster"})
        for a, b, f in wide:
            part = [r for r in samples if a <= r["s"] <= b and r["built"]]
            spans.append({"s0": a, "s1": b, "rows": part, "source": "footprint", "footprint": f})
        spans.sort(key=lambda sp: sp["s0"])
        for sp in spans:
            rows = sp["rows"]
            if not rows:
                continue
            width = sp["s1"] - sp["s0"]
            height = float(np.median([r["height"] for r in rows]))
            depth = min(max(float(np.median([r["depth"] for r in rows])), DEPTH_MIN_M), DEPTH_MAX_M)
            if sp["source"] == "footprint" and sp["footprint"].get("height"):
                height = max(height, float(sp["footprint"]["height"]))
            floors = max(1, round(height / FLOOR_M))
            lot_id = f"{street['id']}-{name}-{round(sp['s0'] * 10)}"
            poly = lot_polygon(line, side, sp["s0"], sp["s1"], front, depth)
            inner = poly.buffer(-0.4)
            if inner.is_empty:
                dropped["empty"] += 1
                continue
            if any(others[i].intersection(inner).area > 0.05 * inner.area
                                     for i in other_tree.query(inner)):
                dropped["road"] += 1
                continue
            # No part of the lot in the asphalt of a road (also the other
            # carriageway of a divided street, which is a way of this street).
            cut = out_of_roads(ctx, line, side, sp["s0"], sp["s1"], front, depth)
            if cut is None:
                dropped["road"] += 1
                continue
            if cut != (sp["s0"], sp["s1"], depth):
                dropped["cut"] += 1
                s0, s1, depth = cut
                width = s1 - s0
                poly = lot_polygon(line, side, s0, s1, front, depth)
                inner = poly.buffer(-0.4)
            else:
                s0, s1 = sp["s0"], sp["s1"]
            if floors > TALL_FLOORS or width > 18.0:
                dropped["tall"] += 1
                continue
            street_front = LineString(poly.exterior.coords[:2])
            if min((street_front.distance(at) - to_curb for at, to_curb in ctx.streets.get(street["name"], [])),
                   default=math.inf) > STREET_FAR_M:
                dropped["no street"] += 1
                continue
            # A landmark, the showcase, or a house of World (plan 0009) is there.
            if any(ctx.keep_out[i].intersects(inner) for i in ctx.keep_out_tree.query(inner)):
                dropped["kept"] += 1
                continue
            # A lot of a street before has the corner.
            if ctx.overlaps_taken(inner):
                dropped["corner"] += 1
                continue
            ctx.take(inner)
            (cx, cz), d = frame(line, (s0 + s1) / 2.0)
            nx, nz = normal(d, side)
            fx, fz = cx + nx * front, cz + nz * front
            # The front of a house of the kit is its +z: it faces the street (-normal).
            yaw = math.degrees(math.atan2(-nx, -nz))
            kind = "tube"
            if sp["source"] == "footprint":
                kind = "villa" if floors <= 3 else "hotel"
            elif floors >= 6:
                kind = "hotel"
            # The places near the front of the lot.
            front_line = LineString([poly.exterior.coords[0], poly.exterior.coords[1]])
            near = sorted((p for p, pt in place_points if front_line.distance(pt) < 7.0),
                          key=lambda p: -float(p.get("confidence") or 0.0))
            sign = None
            ground = "gate"
            if near:
                ground = "shop"
                category = near[0].get("category") or ""
                if category in SIGNS:
                    colors = SIGN_COLORS[int(unit(lot_id + "sign") * len(SIGN_COLORS)) % len(SIGN_COLORS)]
                    sign = {"text": SIGNS[category], "bg": colors[0], "fg": colors[1]}
                if category in ("hotel", "private_lodging") and kind == "tube" and floors >= 4:
                    kind = "hotel"
            elif unit(lot_id + "ground") < 0.55:
                # Most ground floors of a main street are shops; the data of
                # 2019 has no place, so the id chooses.
                ground = "shop"
            if kind == "villa":
                ground = "gate"
                sign = None
            r, g, b = sentinel.at(poly.centroid.x, poly.centroid.y)
            roof = "flat"
            if r > g + 18 and r > b + 25:
                roof = "tiles" if kind == "villa" or floors <= 2 else "metal"
            elif b > r + 8 or unit(lot_id + "roof") < 0.25:
                roof = "metal"
            changes = [raster.at(*poly.centroid.coords[0])[2]]
            lot = {
                "id": lot_id, "side": name, "s": round(s0, 2), "front": [round(fx, 2), round(fz, 2)],
                "yaw": round(yaw, 2), "width": round(width, 2), "depth": round(depth, 2),
                "height": round(height, 1), "floors": floors, "floor_height": round(min(max(height / floors, 3.0), 3.9), 2),
                "kind": kind, "ground": ground, "balcony": floors >= 2 and unit(lot_id + "balcony") < 0.6,
                "roof": roof, "roof_rgb": [round(r), round(g), round(b)],
                "style": "new" if unit(lot_id + "style") < 0.4 else "old",
                "paint_age": round(0.2 + unit(lot_id + "age") * 0.5, 2),
                "seed": int(unit(lot_id + "seed") * 100000),
                "source": sp["source"], "gone_by_2023": changes[0] == 2,
                "outline": [[round(p[0], 2), round(p[1], 2)] for p in list(poly.exterior.coords)[:4]],
            }
            if sign:
                lot["sign"] = sign
            if sp["source"] == "footprint":
                lot["footprint"] = sp["footprint"]["id"]
            lots.append(lot)
    # The neighbors on the row (the side walls over a shorter neighbor are bare).
    for side in ("left", "right"):
        row = sorted((l for l in lots if l["side"] == side), key=lambda l: l["s"])
        for a, b in zip(row, row[1:]):
            if b["s"] - (a["s"] + a["width"]) < 0.6:
                a["next"] = b["id"]
                b["previous"] = a["id"]
    return {"id": street["id"], "name": street["name"], "about": street["about"], "ways": ctx.ways.get(street["name"], []),
            "length_m": round(line.length, 1), "line": [[round(x, 2), round(z, 2)] for x, z in line.coords],
            "sidewalks": sidewalks, "dropped": dropped, "lots": lots}


def strips(ctx: Context, name: str, line: LineString, side: int, front: float) -> list[dict]:
    """The strips of the sidewalk of a side, from the curb of the street of the
    game to the front line: [{"side", "front_m", "curb": [[s, m], ...]}], the
    distance of the curb from the line of the piece at s (straight between two
    entries). No strip where the street is not there."""
    runs: list[list] = [[]]
    count = max(1, math.ceil(line.length / CURB_STEP_M))
    for k in range(count + 1):
        s = line.length * k / count
        (x, z), d = frame(line, s)
        nx, nz = normal(d, side)
        road = ctx.game.across((x, z), (nx, nz), name, front)
        if road is None or front - road[0] > STREET_FAR_M:
            if runs[-1]:
                runs.append([])
            continue
        runs[-1].append((s, road[0]))
    result = []
    for run in runs:
        if len(run) >= 2:
            simple = shapely.simplify(LineString(run), CURB_ERROR_M)
            result.append({"side": "left" if side > 0 else "right", "front_m": round(front, 2),
                           "curb": [[round(s, 2), round(m, 2)] for s, m in simple.coords]})
    return result


def slug(name: str) -> str:
    """An id from a name: no marks, lower case, "_" for a space."""
    text = unicodedata.normalize("NFD", name.replace("Đ", "D").replace("đ", "d"))
    text = "".join(c for c in text if unicodedata.category(c) != "Mn")
    return "_".join(text.lower().split())


def pieces_of_streets(roads: list) -> list[dict]:
    """The pieces of the streets of STREETS in AREA: each piece is about PIECE_M long."""
    box = shapely.box(AREA[0], AREA[2], AREA[1], AREA[3])
    pieces = []
    for name in STREETS:
        mine = [r for r in roads if r.get("name") == name and len(r.get("points", [])) >= 2]
        if not mine:
            print(f"{name}: no road of this name", file=sys.stderr)
            continue
        merged = shapely.line_merge(shapely.union_all([LineString([(p[0], p[2]) for p in r["points"]])
                                                       for r in mine]))
        clipped = merged.intersection(box)
        parts = [g for g in getattr(clipped, "geoms", [clipped]) if g.geom_type == "LineString"]
        parts = [g for g in parts if g.length >= PIECE_MIN_M]
        parts.sort(key=lambda g: -g.length)
        for k, part in enumerate(parts):
            count = max(1, round(part.length / PIECE_M))
            step = part.length / count
            for j in range(count):
                piece = shapely.ops.substring(part, j * step, (j + 1) * step)
                pieces.append({
                    "id": f"{slug(name)}_{k}_{j}", "name": name,
                    "about": f"{name}, part {k}, piece {j} ({AREA_NOTE}).",
                    "ways": [r["id"] for r in mine],
                    "line_coords": [(round(x, 2), round(z, 2)) for x, z in piece.coords],
                })
    return pieces


def keep_out_shapes() -> list[Polygon]:
    """The places that have their own buildings: the landmarks, the showcase of
    Bãi Trước, and the houses of World of plan 0009."""
    shapes = []
    for mark in json.loads((BUILD / "landmarks.json").read_text())["landmarks"]:
        if len(mark.get("outline") or []) >= 3:
            shapes.append(Polygon(mark["outline"]).buffer(2.0))
        elif mark.get("position"):
            shapes.append(Point(mark["position"]).buffer(15.0))
    showcase = ROOT / "data" / "showcase" / "bai_truoc.json"
    if showcase.exists():
        shapes.append(Polygon(json.loads(showcase.read_text())["outline"]).buffer(10.0))
    houses = BUILD / "houses.json"
    if houses.exists():
        for house in json.loads(houses.read_text())["houses"]:
            shapes.append(Polygon(house["outline"]).buffer(1.0))
    return [s if s.is_valid else s.buffer(0) for s in shapes]


def write_lines(roads: list, old: list) -> None:
    """lot_lines.json: the streets of STREETS that are not in it yet, from the roads of the game."""
    names = {r["name"] for r in old}
    new = [{"id": r["id"], "name": r["name"], "width": keep_width(r), "points": [[p[0], p[2]] for p in r["points"]]}
           for r in roads if r.get("name") in STREETS and r["name"] not in names and len(r.get("points", [])) >= 2]
    LINES.write_text(json.dumps({
        "note": "The lines (game x, z) and the widths (m) of the streets that tools/city/lots.py cuts the lots from. They do "
                "not change with the roads of the game, so that no building moves when a street gets another line or another "
                "width (plan 0032, Q9 to Q14). tools/city/lots.py --lines adds a street of STREETS that is not in it.",
        "roads": old + new}, ensure_ascii=False, separators=(",", ":")).replace('{"id"', '\n{"id"') + "\n")
    print(f"{LINES.name}: {len(new)} new ways of {len({r['name'] for r in new})} streets")


def main() -> int:
    roads = json.loads((BUILD / "roads.json").read_text())["roads"]
    lines = json.loads(LINES.read_text())["roads"] if LINES.exists() else []
    if "--lines" in sys.argv[1:]:
        write_lines(roads, lines)
        return 0
    footprints = json.loads((CITY / "footprints.json").read_text())["footprints"]
    places = json.loads((CITY / "places.json").read_text())["places"]
    raster = Raster()
    sentinel = Sentinel()
    ctx = Context(roads, [{**r, "points": [[x, 0.0, z] for x, z in r["points"]]} for r in lines], footprints, places,
                  keep_out_shapes())
    streets = [lots_of_street(s, ctx, raster, sentinel) for s in pieces_of_streets(ctx.roads)]
    streets = [s for s in streets if s["lots"] or s["sidewalks"]]
    out = {
        "note": "The lots of the streets of the old center, in pieces of about 150 m, one house of the house kit on each (tools/city/lots.py): the front, the "
                "width, the depth, and the height from the 2.5D raster of 2019, the wide footprints as one lot, the "
                "shops from the places (today's data), and the roof color from Sentinel-2 of 28 January 2019. The "
                "game reads it, but not with --look=old (scenes/world/data_lots.gd).",
        "streets": streets,
    }
    (BUILD / "lots.json").write_text(json.dumps(out, ensure_ascii=False, indent="\t") + "\n")
    by_name: dict[str, list[dict]] = {}
    dropped: dict[str, int] = {}
    for s in streets:
        by_name.setdefault(s["name"], []).extend(s["lots"])
        for k, v in s["dropped"].items():
            dropped[k] = dropped.get(k, 0) + v
    for name, lots in by_name.items():
        floors: dict[int, int] = {}
        for l in lots:
            floors[l["floors"]] = floors.get(l["floors"], 0) + 1
        print(f"{name}: {len(lots)} lots, floors {dict(sorted(floors.items()))}, "
              f"shops {sum(1 for l in lots if l['ground'] == 'shop')}, signs {sum(1 for l in lots if 'sign' in l)}")
    total = sum(len(s["lots"]) for s in streets)
    print(f"{len(streets)} pieces, {total} lots, dropped {dropped}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

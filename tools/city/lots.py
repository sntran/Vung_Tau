#!/usr/bin/env python3
"""Cuts the fronts of a street into lots, one house on each lot, from the data of 2019.

Usage:
  python tools/city/lots.py

The houses of plan 0009 (data/geo/build/houses.json) are three models of
World, scaled to their lots. All of them look the same, and their heights do
not come from the data. This tool gives each lot its own house from the data:

- The front line, the depth, and the height of each lot come from the 2.5D
  raster of Google Open Buildings of 2019 (data/city/buildings_2019.tif, one
  cell is 2 m). Along each side of the street, every STEP_M, the tool reads
  the cells on a line at a right angle to the street: the first built cell
  is the front, the built cells behind it give the depth, and their height
  is the height of the house there.
- A run of built fronts is cut into lots where the height changes (a step of
  STEP_HEIGHT_M or more). A part that is wider than LOT_MAX_M is cut again
  into lots of LOT_MIN_M to LOT_MAX_M (a tube house of Vũng Tàu is about
  4 m to 5 m wide). The width of each lot comes from its id, so each build
  gives the same lots.
- A footprint of data/city/footprints.json (Overture and OSM, today's data)
  on the front that is WIDE_M wide or more is one lot (a villa, a hotel, or
  an office), not a row of tube houses.
- A lot on the surface of another road (a side street or a hẻm) is not a
  lot: the opening of the side street stays open.
- A place of data/city/places.json (today's data) near the front of a lot
  makes its ground floor a shop, with a sign of its kind (never its name,
  AGENTS.md, section 4).
- The color of the roof comes from the Sentinel-2 image of 28 January 2019
  (data/city/sentinel2_2019-01-28.png, one pixel is 10 m). The pixel mixes
  the roofs of two or three houses, so it only tells a red roof from a grey
  one.

It writes data/geo/build/lots.json. The game reads it with the argument
--look=data (on the web, the URL parameter look=data): the node DataLots
(scenes/world/data_lots.gd) puts a house of the house kit (TubeHouse) on
each lot, and the town leaves out its boxes under the lots.

The data does not give the front of a house: its color, its windows, its
balconies, its signs, and its gate. The tool and the game take these from
the rules of the house kit (plan 0004), with the id of the lot as the seed.
"""

from __future__ import annotations

import hashlib
import json
import math
import sys
from pathlib import Path

import numpy as np
import shapely
import shapely.ops
import tifffile
from PIL import Image
from shapely.geometry import LineString, Point, Polygon
from shapely.strtree import STRtree

ROOT = Path(__file__).resolve().parents[2]
CITY = ROOT / "data" / "city"
BUILD = ROOT / "data" / "geo" / "build"

# The streets of the test: the OSM ways of the street (in order), and the
# part of the line that has lots: from start_m, length_m long (m).
STREETS = [
    {
        "id": "le_loi",
        "name": "Lê Lợi",
        "about": "Lê Lợi north of Bùng binh Lam Sơn: the part with a row of houses on each side. The first 300 m "
                 "from Bùng binh Lam Sơn and the part near Bãi Trước have few houses on the front (big buildings back "
                 "from the street, trees, and a park).",
        "ways": [199669382],
        "from_end": False,
        "start_m": 200.0,
        "length_m": 300.0,
    },
]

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


def lots_of_street(street: dict, roads: list, raster: Raster, sentinel: Sentinel, footprints: list,
                   places: list) -> dict:
    line = street_line(roads, street)
    way_ids = set(street["ways"])
    half = max(float(r.get("width", 8.0)) for r in roads if r["id"] in way_ids) / 2.0
    others = [LineString([(p[0], p[2]) for p in r["points"]]).buffer(float(r.get("width", 4.0)) / 2.0, cap_style="flat")
              for r in roads if r["id"] not in way_ids and len(r.get("points", [])) >= 2]
    other_tree = STRtree(others)
    fp_polys = []
    for f in footprints:
        poly = Polygon(f["outline"])
        if not poly.is_valid:
            poly = poly.buffer(0)
        if poly.distance(line) < half + 14.0:
            fp_polys.append((f, poly))
    place_points = [(p, Point(p["x"], p["z"])) for p in places if line.distance(Point(p["x"], p["z"])) < half + 16.0]
    lots = []
    sidewalks = []
    dropped = {"empty": 0, "road": 0, "tall": 0}
    for side in (1, -1):
        name = "left" if side > 0 else "right"
        samples = []
        s = 0.0
        while s < line.length:
            samples.append(scan(raster, line, side, s, half))
            s += STEP_M
        built = [r for r in samples if r["built"]]
        if not built:
            continue
        # One front line for the side: the lower quartile of the fronts (a
        # house that stands back from the street is the exception).
        front = float(np.percentile([r["front"] for r in built], 25))
        front = min(max(front, half + 1.5), half + 7.0)
        sidewalks.append({"side": name, "edge_m": half, "front_m": round(front, 2)})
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
            if floors > TALL_FLOORS or width > 18.0:
                dropped["tall"] += 1
                continue
            (cx, cz), d = frame(line, (sp["s0"] + sp["s1"]) / 2.0)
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
                "id": lot_id, "side": name, "s": round(sp["s0"], 2), "front": [round(fx, 2), round(fz, 2)],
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
    return {"id": street["id"], "name": street["name"], "about": street["about"], "ways": street["ways"],
            "length_m": round(line.length, 1), "line": [[round(x, 2), round(z, 2)] for x, z in line.coords],
            "sidewalks": sidewalks, "dropped": dropped, "lots": lots}


def main() -> int:
    roads = json.loads((BUILD / "roads.json").read_text())["roads"]
    footprints = json.loads((CITY / "footprints.json").read_text())["footprints"]
    places = json.loads((CITY / "places.json").read_text())["places"]
    raster = Raster()
    sentinel = Sentinel()
    streets = [lots_of_street(s, roads, raster, sentinel, footprints, places) for s in STREETS]
    out = {
        "note": "The lots of the test streets, one house of the house kit on each (tools/city/lots.py): the front, the "
                "width, the depth, and the height from the 2.5D raster of 2019, the wide footprints as one lot, the "
                "shops from the places (today's data), and the roof color from Sentinel-2 of 28 January 2019. The "
                "game reads it with --look=data (scenes/world/data_lots.gd).",
        "streets": streets,
    }
    (BUILD / "lots.json").write_text(json.dumps(out, ensure_ascii=False, indent="\t") + "\n")
    for s in streets:
        lots = s["lots"]
        widths = sorted(l["width"] for l in lots)
        floors = {}
        for l in lots:
            floors[l["floors"]] = floors.get(l["floors"], 0) + 1
        print(f"{s['name']} ({s['length_m']} m): {len(lots)} lots, widths {widths[0]:.1f} to {widths[-1]:.1f} m, "
              f"floors {dict(sorted(floors.items()))}, shops {sum(1 for l in lots if l['ground'] == 'shop')}, "
              f"signs {sum(1 for l in lots if 'sign' in l)}, roofs {[sum(1 for l in lots if l['roof'] == k) for k in ('flat', 'metal', 'tiles')]}, "
              f"sidewalks {s['sidewalks']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

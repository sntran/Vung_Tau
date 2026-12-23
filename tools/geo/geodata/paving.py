"""The paved ground of the town (plan 0036, step 3, R10): no bare soil between a
sidewalk and a house.

make() takes the ground between each front and its street (fronts.fronts_of()),
the strips beside each hẻm, and the narrow gaps between them, and writes a
picture of it into each chunk file of the town: "paved" is one byte for each
square meter (PAVED_M), 0 for soil and 255 for paved ground, the rows from the
north, compressed (zlib) and in base64. The values between are the share of the
square meter: the shader of the ground makes a smooth edge from them
(shaders/terrain.gdshader, scenes/world/town_ground.gd). The rest of the ground
of the town is soil and grass: the empty lots and the yards behind the houses.

"green" is the same for the grass of the medians: the ground between the two
carriageways of a street, and in a small roundabout (medians()).
"""

from __future__ import annotations

import base64
import zlib

import numpy as np
import shapely
from rasterio import features
from rasterio.transform import Affine
from shapely.strtree import STRtree

from . import road_ground

CHUNK_M = 256
PAVED_M = 1
# The picture has this many samples on each side of a cell.
SAMPLES = 4
# The paving goes this far under the sidewalk, and under the wall of the house (m).
OVER_M = 0.8
# It goes this far past the ends of a front (m).
SIDE_M = 0.6
# A gap between two paved parts that is narrower than two times this is paved too (m).
CLOSE_M = 2.2
# A piece of soil with paved ground and streets all around it is paved too, when it is
# smaller than this (m²). A larger one is a lot with soil and grass.
HOLE_M2 = 260.0
# The strip beside the surface of a hẻm (m).
HEM_SIDE_M = 1.2
# A median is at most two times this wide, and at least two times MEDIAN_LEAST_M (m).
MEDIAN_M = 7.0
MEDIAN_LEAST_M = 0.4
# The grass starts this far from the asphalt (m).
MEDIAN_EDGE_M = 0.25
# The ground around a chunk that counts for its picture (m).
REACH_M = 24.0


def strips(walls, fronts: dict) -> np.ndarray:
    """The ground in front of each front: polygons. The arguments are of fronts.fronts_of()."""
    some = [(wall, gap) for of_building in fronts.values() for wall, _rank, gap in of_building]
    if not some:
        return np.array([], dtype=object)
    wall = np.array([w for w, _g in some], dtype=int)
    out = walls.normal[wall] * (np.array([g for _w, g in some]) + OVER_M)[:, None]
    along = (walls.b[wall] - walls.a[wall]) / np.maximum(walls.length[wall], 1e-9)[:, None]
    a = walls.a[wall] - along * SIDE_M - walls.normal[wall] * OVER_M
    b = walls.b[wall] + along * SIDE_M - walls.normal[wall] * OVER_M
    out = out + walls.normal[wall] * OVER_M
    return shapely.polygons(np.stack([a, b, b + out, a + out, a], axis=1))


def beside_hem(roads: list) -> list:
    """The surface of each hẻm and a strip on each side. "roads" are the records of roads.json."""
    return [shapely.LineString([(p[0], p[2]) for p in road["points"]]).buffer(float(road["width"]) / 2.0 + HEM_SIDE_M, cap_style="flat")
            for road in roads if road.get("hem") and len(road["points"]) > 1]


def medians(roads: list) -> list:
    """The ground between the one-way ways of each street with two carriageways:
    polygons. "roads" are the records of roads.json."""
    lines, halves, names = [], [], {}
    for road in roads:
        if len(road["points"]) < 2 or road["type"] in road_ground.NOT_ASPHALT:
            continue
        if road.get("oneway") and not road.get("bridge") and not road.get("tunnel"):
            names.setdefault(road["name"], []).append(len(lines))
        lines.append(shapely.LineString([(p[0], p[2]) for p in road["points"]]))
        halves.append(float(road.get("asphalt") or road["width"]) / 2.0)
    surfaces = shapely.buffer(np.array(lines, dtype=object), np.array(halves) + MEDIAN_EDGE_M) if lines else np.array([], dtype=object)
    tree = STRtree(surfaces)
    out = []
    for own in names.values():
        whole = shapely.union_all(surfaces[own])
        between = whole.buffer(MEDIAN_M, quad_segs=4).buffer(-MEDIAN_M, quad_segs=4).difference(whole)
        for part in shapely.get_parts(between):
            near = tree.query(part, predicate="intersects")
            rest = part.difference(shapely.union_all(surfaces[near])) if len(near) else part
            rest = rest.buffer(-MEDIAN_LEAST_M).buffer(MEDIAN_LEAST_M)
            out += [p for p in shapely.get_parts(rest) if p.geom_type == "Polygon" and p.area > 2.0]
    return out


def surfaces(roads: list) -> list:
    """The streets with their sidewalks: polygons. "roads" are the records of roads.json."""
    return [shapely.LineString([(p[0], p[2]) for p in r["points"]]).buffer(float(r["width"]) / 2.0 + 0.5)
            for r in roads if len(r["points"]) > 1 and r["type"] not in road_ground.NOT_ASPHALT]


def holes(shape) -> list:
    """The small holes of a shape (HOLE_M2)."""
    return [hole for part in shapely.get_parts(shape) if part.geom_type == "Polygon"
            for hole in (shapely.Polygon(ring) for ring in part.interiors) if hole.area < HOLE_M2]


def picture(shapes: list, x0: float, z0: float) -> np.ndarray:
    """The share of each square meter of the chunk at (x0, z0) that the shapes cover, 0 to 255."""
    n = CHUNK_M // PAVED_M * SAMPLES
    step = PAVED_M / SAMPLES
    shapes = [s for s in shapes if not s.is_empty]
    if not shapes:
        return np.zeros((CHUNK_M, CHUNK_M), dtype=np.uint8)
    fine = features.rasterize(shapes, out_shape=(n, n), transform=Affine(step, 0, x0, 0, step, z0), dtype=np.uint8)
    share = fine.reshape(CHUNK_M, SAMPLES, CHUNK_M, SAMPLES).mean(axis=(1, 3))
    return np.round(share * 255.0).astype(np.uint8)


def encoded(values: np.ndarray) -> str:
    return base64.b64encode(zlib.compress(values.tobytes(), 9)).decode("ascii")


def decoded(text: str) -> np.ndarray:
    return np.frombuffer(zlib.decompress(base64.b64decode(text)), dtype=np.uint8).reshape(CHUNK_M, CHUNK_M)


def add(files: dict, shapes: list, grass: list = (), streets: list = ()) -> dict:
    """Puts "paved" and "green" in the file of each chunk of the town. Returns the numbers for the report."""
    tree, grass_tree = STRtree(shapes), STRtree(list(grass))
    all_shapes, all_streets = np.array(shapes, dtype=object), np.array(list(streets), dtype=object)
    street_tree = STRtree(all_streets)
    chunks, area, size, green_area = 0, 0.0, 0, 0.0
    for name, data in files.items():
        data.pop("paved", None)
        data.pop("green", None)
        if name == "tall.json":
            continue
        x, z = (int(v) * CHUNK_M for v in name.removesuffix(".json").split("_"))
        lawns = grass_tree.query(shapely.box(x, z, x + CHUNK_M, z + CHUNK_M))
        if len(lawns):
            values = picture([grass[i] for i in lawns], x, z)
            if values.any():
                data["green"] = encoded(values)
                green_area += float(values.sum()) / 255.0
                size += len(data["green"])
        around = shapely.box(x - REACH_M, z - REACH_M, x + CHUNK_M + REACH_M, z + CHUNK_M + REACH_M)
        near = tree.query(around)
        if not len(near):
            continue
        whole = shapely.union_all(shapely.make_valid(all_shapes[near]))
        closed = whole.buffer(CLOSE_M, quad_segs=2).buffer(-CLOSE_M, quad_segs=2)
        beside = street_tree.query(around)
        whole = shapely.union_all([closed, *all_streets[beside]]) if len(beside) else closed
        values = picture([closed, *holes(whole)], x, z)
        if not values.any():
            continue
        data["paved"] = encoded(values)
        chunks += 1
        area += float(values.sum()) / 255.0
        size += len(data["paved"])
    return {"chunks": chunks, "hectares": round(area / 10000.0, 1), "green_hectares": round(green_area / 10000.0, 1), "kilobytes": round(size / 1024.0)}

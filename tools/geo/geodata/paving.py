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

"yards" is the ground that each house made in front of its door (plan 0037, R7): two
bytes for each square meter. The first one is the look of the house (1 to 255: old
concrete below 0.55 of 255, and tiles over it; house_ground() of
shaders/street_ground.gdshaderinc), and the second one is the direction of its front
(0 to 255 is a quarter of a turn). A square meter with no house near it has 0. They
are the red and the green of a WebP picture with no loss (encoded_yards()).
"""

from __future__ import annotations

import base64
import io
import zlib

import numpy as np
import shapely
from PIL import Image
from rasterio import features
from rasterio.transform import Affine
from scipy import ndimage
from shapely.strtree import STRtree

from . import road_ground, town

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
# The ground this far from the ground of a house has the look of the house too (m).
YARD_FILL_M = 10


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


def yards(walls, fronts: dict, lots_of) -> tuple[np.ndarray, np.ndarray]:
    """The ground in front of each lot: polygons, and for each one its two bytes of
    "yards". lots_of(length) gives the count of the lots of a wall (fronts.lots_of())."""
    shapes, values = [], []
    for own, of_building in fronts.items():
        for wall, _rank, gap in of_building:
            a, b, normal = walls.a[wall], walls.b[wall], walls.normal[wall]
            n = lots_of(float(walls.length[wall]))
            turn = np.arctan2(b[1] - a[1], b[0] - a[0]) % (np.pi / 2.0) / (np.pi / 2.0)
            for k in range(n):
                p, q = a + (b - a) * (k / n), a + (b - a) * ((k + 1) / n)
                shapes.append(shapely.Polygon([p - normal * OVER_M, q - normal * OVER_M, q + normal * (gap + OVER_M), p + normal * (gap + OVER_M)]))
                look = town._unit(f"yard {p[0]:.0f} {p[1]:.0f} {k}")
                values.append((1 + int(look * 254.0), int(round(turn * 255.0))))
    return np.array(shapes, dtype=object), np.array(values, dtype=np.uint8).reshape(-1, 2)


def yard_picture(shapes: np.ndarray, values: np.ndarray, x0: float, z0: float) -> np.ndarray:
    """The two bytes of each square meter of the chunk at (x0, z0)."""
    n = CHUNK_M + 2 * YARD_FILL_M
    out = np.zeros((n, n, 2), dtype=np.uint8)
    if len(shapes):
        number = features.rasterize(zip(shapes, range(1, len(shapes) + 1)), out_shape=(n, n),
                                    transform=Affine(1, 0, x0 - YARD_FILL_M, 0, 1, z0 - YARD_FILL_M), dtype=np.uint32)
        if number.any():
            far, (row, col) = ndimage.distance_transform_edt(number == 0, return_indices=True)
            number = np.where(far <= YARD_FILL_M, number[row, col], 0)
            out = np.vstack([np.zeros((1, 2), dtype=np.uint8), values])[number]
    return out[YARD_FILL_M:-YARD_FILL_M, YARD_FILL_M:-YARD_FILL_M]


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


def encoded_yards(values: np.ndarray) -> str:
    """The two bytes of each square meter as the red and the green of a WebP picture with
    no loss: a third smaller than zlib, for the start pack of the web (plan 0037, section 6)."""
    picture = np.dstack([values, np.zeros(values.shape[:2], dtype=np.uint8)])
    out = io.BytesIO()
    Image.fromarray(picture).save(out, "WEBP", lossless=True, quality=100, method=6)
    return base64.b64encode(out.getvalue()).decode("ascii")


def decoded_yards(text: str) -> np.ndarray:
    return np.asarray(Image.open(io.BytesIO(base64.b64decode(text))).convert("RGB"))[..., :2]


def add(files: dict, shapes: list, grass: list = (), streets: list = (), of_houses: tuple | None = None) -> dict:
    """Puts "paved", "green", and "yards" (of_houses: yards()) in the file of each
    chunk of the town. Returns the numbers for the report."""
    tree, grass_tree = STRtree(shapes), STRtree(list(grass))
    all_shapes, all_streets = np.array(shapes, dtype=object), np.array(list(streets), dtype=object)
    street_tree = STRtree(all_streets)
    yard_shapes, yard_values = of_houses if of_houses is not None else (np.array([], dtype=object), np.zeros((0, 2), dtype=np.uint8))
    yard_tree = STRtree(yard_shapes)
    chunks, area, size, green_area, yard_size = 0, 0.0, 0, 0.0, 0
    for name, data in files.items():
        data.pop("paved", None)
        data.pop("green", None)
        data.pop("yards", None)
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
        houses = np.sort(yard_tree.query(around))
        if len(houses):
            data["yards"] = encoded_yards(yard_picture(yard_shapes[houses], yard_values[houses], x, z))
            yard_size += len(data["yards"])
    return {"chunks": chunks, "hectares": round(area / 10000.0, 1), "green_hectares": round(green_area / 10000.0, 1), "kilobytes": round(size / 1024.0),
            "yard_kilobytes": round(yard_size / 1024.0)}

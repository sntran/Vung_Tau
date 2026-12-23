#!/usr/bin/env python3
"""Makes the level "low" of the two-wheelers and of the riders (report 0035, D-0035-12).

    python tools/world/low_level.py            # the files that are not there or are old
    python tools/world/low_level.py --force    # all files again
    python tools/world/low_level.py --check    # stop when a file is old or not of this tool (CI)

On Low (the web build), the game shows a vehicle of the traffic near me with
this level, and a parked motorbike from 6 m. The game made it before from the
merged far level, with ImporterMesh.generate_lods(): the thin parts went first
(the fork, the handlebar, the rear tire), and the helmets had holes.

This tool makes assets/world/ID.low.glb from the files of World, part by part
(data/world/low_level.json has the numbers):

- A part that no eye sees goes (the inner side of a panel).
- A spoke is a flat strip. A part smaller than "least_part_m" goes.
- A tire and a rim are rings with "ring_steps" steps, thus they stay round.
- Each other part gets fewer triangles by the smallest change of its surface.
  The change of a thin part counts more, so a tube keeps its form, and no part
  goes away as a whole.
- A rider is in the pose of the vehicle, with no skeleton.

The nodes and the materials keep their names, so WorldModel reads the level as
the other levels. assets/world/low_level.json has the hash of each source.
"""

from __future__ import annotations

import argparse
import hashlib
import heapq
import json
import math
import struct
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

import fetch  # noqa: E402

ASSETS = ROOT / "assets" / "world"
CONFIG = ROOT / "data" / "world" / "low_level.json"
MANIFEST = ASSETS / "low_level.json"
VERSION = 1

#: A point is the same point as another one nearer than this (m).
WELD_M = 1e-5
#: The size of a cell of the pictures that find the hidden triangles (m).
SEEN_CELL_M = 0.004
#: A place is hidden when another one is this far in front of it (m).
SEEN_BEHIND_M = 0.006
#: A triangle shows when at least this share of its places shows in one picture.
SEEN_SHARE = 0.08
#: The change of a part with this thickness counts one time (m); a thinner part counts more.
THICK_M = 0.03
MOST_WEIGHT = 25.0
#: The weight of the open edges of a surface.
EDGE_WEIGHT = 4.0


# --- the files -------------------------------------------------------------------------------

def read_glb(path: Path) -> tuple[dict, bytes]:
    data = path.read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    document = json.loads(data[20:20 + length])
    return document, data[20 + length + 8:]


KINDS = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
SIZES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def accessor(document: dict, blob: bytes, index: int) -> np.ndarray:
    a = document["accessors"][index]
    view = document["bufferViews"][a["bufferView"]]
    kind, width = np.dtype(KINDS[a["componentType"]]), SIZES[a["type"]]
    start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = view.get("byteStride", kind.itemsize * width)
    if stride == kind.itemsize * width:
        out = np.frombuffer(blob, kind, a["count"] * width, start).reshape(a["count"], width)
    else:
        out = np.stack([np.frombuffer(blob, kind, width, start + i * stride) for i in range(a["count"])])
    out = out.astype(np.float64)
    if a.get("normalized"):
        out /= float(np.iinfo(kind).max)
    return out


def matrix_of(node: dict) -> np.ndarray:
    if "matrix" in node:
        return np.array(node["matrix"], dtype=np.float64).reshape(4, 4).T
    out = np.eye(4)
    x, y, z, w = node.get("rotation", [0.0, 0.0, 0.0, 1.0])
    out[:3, :3] = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                   [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                   [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
    out[:3, :3] = out[:3, :3] * np.array(node.get("scale", [1.0, 1.0, 1.0]))
    out[:3, 3] = node.get("translation", [0.0, 0.0, 0.0])
    return out


def globals_of(document: dict) -> list[np.ndarray]:
    nodes = document["nodes"]
    parents = {child: i for i, node in enumerate(nodes) for child in node.get("children", [])}
    out: list[np.ndarray | None] = [None] * len(nodes)

    def of(i: int) -> np.ndarray:
        if out[i] is None:
            own = matrix_of(nodes[i])
            out[i] = of(parents[i]) @ own if i in parents else own
        return out[i]

    return [of(i) for i in range(len(nodes))]


# --- the parts -------------------------------------------------------------------------------

class Part:
    """A piece of a surface: the triangles that touch, with one material, under one node."""

    def __init__(self, node: str, material: str, points: np.ndarray, faces: np.ndarray, corner_normals: np.ndarray,
                 color=None):
        self.node, self.material = node, material
        self.points, self.faces, self.corner_normals = points, faces, corner_normals
        self.color = color
        #: The thickness of the whole part, before its hidden triangles go.
        self.whole = 0.0

    def size(self) -> np.ndarray:
        return np.ptp(self.points, axis=0) if len(self.points) else np.zeros(3)

    def thickness(self) -> float:
        """The thickness of a closed part (a tube: about its diameter); a large
        number for an open surface."""
        a, b, c = (self.points[self.faces[:, i]] for i in range(3))
        cross = np.cross(b - a, c - a)
        area = 0.5 * float(np.linalg.norm(cross, axis=1).sum())
        edges: dict[tuple[int, int], int] = {}
        for face in self.faces.tolist():
            for i in range(3):
                e = (min(face[i], face[(i + 1) % 3]), max(face[i], face[(i + 1) % 3]))
                edges[e] = edges.get(e, 0) + 1
        open_edges = sum(1 for n in edges.values() if n == 1)
        extents = np.sort(self.size())
        if open_edges > 0.1 * len(edges):
            # An open surface: the middle one of its sizes (a strip).
            return float(max(extents[1], 1e-4))
        volume = abs(float(np.einsum("ij,ij->i", a, np.cross(b, c)).sum())) / 6.0
        return min(4.0 * volume / max(area, 1e-9), float(max(extents[1], 1e-4)))


def split(node: str, material: str, points: np.ndarray, faces: np.ndarray, normals: np.ndarray, color=None) -> list[Part]:
    """The parts of a surface: the triangles that share a point of space."""
    keys = np.round(points / WELD_M).astype(np.int64)
    _, first, same = np.unique(keys, axis=0, return_index=True, return_inverse=True)
    same = same.reshape(-1)
    welded = same[faces]
    good = (welded[:, 0] != welded[:, 1]) & (welded[:, 1] != welded[:, 2]) & (welded[:, 2] != welded[:, 0])
    welded, raw = welded[good], faces[good]
    parent = list(range(len(first)))

    def root(i: int) -> int:
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for a, b, c in welded.tolist():
        ra, rb, rc = root(a), root(b), root(c)
        low = min(ra, rb, rc)
        parent[ra] = parent[rb] = parent[rc] = low
    roots = np.array([root(i) for i in welded[:, 0].tolist()], dtype=np.int64)
    parts = []
    for r in sorted(set(roots.tolist())):
        chosen = roots == r
        used, local = np.unique(welded[chosen], return_inverse=True)
        parts.append(Part(node, material, points[first[used]].copy(), local.reshape(-1, 3), normals[raw[chosen]].copy(), color))
    return parts


# --- the hidden triangles --------------------------------------------------------------------

def directions(count: int) -> np.ndarray:
    """Directions to the eye on a half of a sphere and a little under it."""
    out = []
    turn = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(count):
        y = -0.12 + 1.1 * (i + 0.5) / count
        r = math.sqrt(max(0.0, 1.0 - min(y, 1.0) ** 2))
        out.append((r * math.cos(turn * i), min(y, 1.0), r * math.sin(turn * i)))
    return np.array(out)


def samples_of(points: np.ndarray, faces: np.ndarray, step: float) -> tuple[np.ndarray, np.ndarray]:
    """Places on the triangles, about one for each step x step m2: (places, triangle of each)."""
    places, owner = [], []
    a, b, c = (points[faces[:, i]] for i in range(3))
    longest = np.sqrt(np.maximum(np.maximum(((b - a) ** 2).sum(1), ((c - b) ** 2).sum(1)), ((a - c) ** 2).sum(1)))
    counts = np.clip(np.ceil(longest / step), 1, 64).astype(int)
    for n in sorted(set(counts.tolist())):
        chosen = np.nonzero(counts == n)[0]
        ij = np.array([(i, j) for i in range(n) for j in range(n - i)], dtype=np.float64)
        u, v = (ij[:, 0] + 1.0 / 3.0) / n, (ij[:, 1] + 1.0 / 3.0) / n
        p = (a[chosen][:, None] * (1.0 - u - v)[None, :, None] + b[chosen][:, None] * u[None, :, None]
             + c[chosen][:, None] * v[None, :, None])
        places.append(p.reshape(-1, 3))
        owner.append(np.repeat(chosen, len(ij)))
    return np.concatenate(places), np.concatenate(owner)


def seen(points: np.ndarray, faces: np.ndarray, count: int) -> np.ndarray:
    """True for each triangle that shows from one of "count" directions."""
    places, owner = samples_of(points, faces, SEEN_CELL_M)
    total = np.bincount(owner, minlength=len(faces)).astype(np.float64)
    out = np.zeros(len(faces), dtype=bool)
    for d in directions(count):
        side = np.cross(d, [0.0, 1.0, 0.0] if abs(d[1]) < 0.9 else [1.0, 0.0, 0.0])
        side /= math.sqrt(float((side ** 2).sum()))
        up = np.cross(side, d)
        x, y = places @ side, places @ up
        depth = places @ d
        ix = ((x - x.min()) / SEEN_CELL_M).astype(np.int64)
        iy = ((y - y.min()) / SEEN_CELL_M).astype(np.int64)
        cell = ix * (int(iy.max()) + 1) + iy
        nearest = np.full(int(cell.max()) + 1, -np.inf)
        np.maximum.at(nearest, cell, depth)
        shows = depth >= nearest[cell] - SEEN_BEHIND_M
        out |= np.bincount(owner[shows], minlength=len(faces)) >= np.maximum(1.0, SEEN_SHARE * total)
    return out


# --- fewer triangles -------------------------------------------------------------------------

def _quadric(nx: float, ny: float, nz: float, d: float, w: float) -> list[float]:
    return [w * nx * nx, w * nx * ny, w * nx * nz, w * nx * d, w * ny * ny, w * ny * nz, w * ny * d, w * nz * nz, w * nz * d, w * d * d]


def _error(q: list[float], x: float, y: float, z: float) -> float:
    return max(0.0, q[0] * x * x + 2 * q[1] * x * y + 2 * q[2] * x * z + 2 * q[3] * x + q[4] * y * y + 2 * q[5] * y * z
               + 2 * q[6] * y + q[7] * z * z + 2 * q[8] * z + q[9])


def _best(q: list[float], a: tuple, b: tuple) -> tuple[float, tuple]:
    """The place with the smallest error for the edge a-b."""
    middle = tuple((a[i] + b[i]) / 2.0 for i in range(3))
    out = min(((_error(q, *p), i, p) for i, p in enumerate((a, b, middle))), key=lambda e: (e[0], e[1]))
    m00, m01, m02, m11, m12, m22 = q[0], q[1], q[2], q[4], q[5], q[7]
    det = m00 * (m11 * m22 - m12 * m12) - m01 * (m01 * m22 - m12 * m02) + m02 * (m01 * m12 - m11 * m02)
    scale = max(m00, m11, m22)
    if scale > 0.0 and abs(det) > 1e-4 * scale ** 3:
        bx, by, bz = -q[3], -q[6], -q[8]
        x = (bx * (m11 * m22 - m12 * m12) - m01 * (by * m22 - m12 * bz) + m02 * (by * m12 - m11 * bz)) / det
        y = (m00 * (by * m22 - bz * m12) - bx * (m01 * m22 - m12 * m02) + m02 * (m01 * bz - by * m02)) / det
        z = (m00 * (m11 * bz - m12 * by) - m01 * (m01 * bz - by * m02) + bx * (m01 * m12 - m11 * m02)) / det
        length = math.dist(a, b)
        if math.dist((x, y, z), middle) <= length:
            e = _error(q, x, y, z)
            if e < out[0]:
                out = (e, 3, (x, y, z))
    return out[0], out[2]


def _normal(a: tuple, b: tuple, c: tuple) -> tuple[float, float, float, float]:
    ux, uy, uz = b[0] - a[0], b[1] - a[1], b[2] - a[2]
    vx, vy, vz = c[0] - a[0], c[1] - a[1], c[2] - a[2]
    x, y, z = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
    n = math.sqrt(x * x + y * y + z * z)
    return (x / n, y / n, z / n, n / 2.0) if n > 1e-14 else (0.0, 0.0, 0.0, 0.0)


class Mesh:
    """All the parts in one queue: the smallest change comes first."""

    def __init__(self, parts: list[Part], least: int, more: dict[str, float]):
        self.parts = parts
        self.least = least
        self.points: list[tuple] = []
        self.faces: list[list[int] | None] = []
        self.of_part: list[int] = []
        self.left = [len(p.faces) for p in parts]
        self.around: list[set[int]] = []
        self.quadrics: list[list[float]] = []
        self.weight: list[float] = []
        self.version: list[int] = []
        self.area: list[float] = []
        for index, part in enumerate(parts):
            start = len(self.points)
            thick = part.whole or part.thickness()
            self.weight.append(min(MOST_WEIGHT, max(1.0, (THICK_M / thick) ** 2))
                               * more.get(part.node, 1.0) * more.get(part.material, 1.0))
            for p in part.points.tolist():
                self.points.append(tuple(p))
                self.around.append(set())
                self.quadrics.append([0.0] * 10)
                self.version.append(0)
                self.area.append(0.0)
            for face in part.faces.tolist():
                f = [start + i for i in face]
                nx, ny, nz, area = _normal(*(self.points[i] for i in f))
                if area == 0.0:
                    self.left[index] -= 1
                    continue
                for i in f:
                    self.around[i].add(len(self.faces))
                    self.area[i] += area
                    self._add(i, _quadric(nx, ny, nz, -sum(n * c for n, c in zip((nx, ny, nz), self.points[f[0]])), area))
                self.faces.append(f)
                self.of_part.append(index)
        self.queue: list = []
        self.count = sum(1 for f in self.faces if f is not None)
        self._edges_of_the_surfaces()
        done = set()
        for f in self.faces:
            for i in range(3):
                e = (min(f[i], f[(i + 1) % 3]), max(f[i], f[(i + 1) % 3]))
                if e not in done:
                    done.add(e)
                    self._push(*e)

    def _add(self, i: int, q: list[float]) -> None:
        own = self.quadrics[i]
        self.quadrics[i] = [own[k] + q[k] for k in range(10)]

    def _shared(self, a: int, b: int) -> list[int]:
        return sorted(self.around[a] & self.around[b])

    def _edges_of_the_surfaces(self) -> None:
        """An open edge (a rim of a panel) stays at its place: a plane across the surface."""
        for f in list(self.faces):
            nx, ny, nz, area = _normal(*(self.points[i] for i in f))
            for i in range(3):
                a, b = f[i], f[(i + 1) % 3]
                if len(self._shared(a, b)) != 1:
                    continue
                pa, pb = self.points[a], self.points[b]
                e = tuple(pb[k] - pa[k] for k in range(3))
                length = math.sqrt(sum(v * v for v in e))
                if length < 1e-9:
                    continue
                m = (e[1] * nz - e[2] * ny, e[2] * nx - e[0] * nz, e[0] * ny - e[1] * nx)
                m = tuple(v / length for v in m)
                q = _quadric(*m, -sum(m[k] * pa[k] for k in range(3)), EDGE_WEIGHT * length * length)
                self._add(a, q)
                self._add(b, q)

    def _push(self, a: int, b: int) -> None:
        q = [x + y for x, y in zip(self.quadrics[a], self.quadrics[b])]
        error, place = _best(q, self.points[a], self.points[b])
        faces = self._shared(a, b)
        if not faces:
            return
        part = self.of_part[faces[0]]
        length = math.dist(self.points[a], self.points[b])
        # The mean of the squares of the changes, and a little for the length:
        # flat places lose their short edges first.
        cost = self.weight[part] * (error / max(self.area[a] + self.area[b], 1e-9) + 1e-5 * length * length)
        heapq.heappush(self.queue, (cost, a, b, self.version[a], self.version[b], place))

    def _good(self, a: int, b: int, place: tuple) -> bool:
        """No triangle turns over, and the surface stays a surface."""
        shared = self._shared(a, b)
        ends_a = {i for f in self.around[a] for i in self.faces[f]} - {a, b}
        ends_b = {i for f in self.around[b] for i in self.faces[f]} - {a, b}
        third = {i for f in shared for i in self.faces[f]} - {a, b}
        if len(shared) > 2 or (ends_a & ends_b) != third:
            return False
        for v in (a, b):
            for f in self.around[v]:
                if f in shared:
                    continue
                face = self.faces[f]
                old = _normal(*(self.points[i] for i in face))
                new = _normal(*(place if i == v else self.points[i] for i in face))
                if new[3] < 1e-9 or old[0] * new[0] + old[1] * new[1] + old[2] * new[2] < 0.3:
                    return False
        return True

    def reduce(self, target: int) -> None:
        while self.count > target and self.queue:
            cost, a, b, va, vb, place = heapq.heappop(self.queue)
            if va != self.version[a] or vb != self.version[b]:
                continue
            shared = self._shared(a, b)
            if not shared:
                continue
            part = self.of_part[shared[0]]
            if self.left[part] - len(shared) < min(self.least, len(self.parts[part].faces)) or not self._good(a, b, place):
                continue
            for f in shared:
                for i in self.faces[f]:
                    self.around[i].discard(f)
                self.faces[f] = None
                self.left[part] -= 1
                self.count -= 1
            for f in sorted(self.around[b]):
                self.faces[f] = [a if i == b else i for i in self.faces[f]]
                self.around[a].add(f)
            self.around[b] = set()
            self.points[a] = place
            self.quadrics[a] = [x + y for x, y in zip(self.quadrics[a], self.quadrics[b])]
            self.area[a] += self.area[b]
            self.version[a] += 1
            self.version[b] += 1
            for i in sorted({i for f in self.around[a] for i in self.faces[f]} - {a}):
                self._push(min(a, i), max(a, i))

    def results(self) -> list[tuple[Part, np.ndarray, np.ndarray]]:
        """For each part: (part, points of the corners (n, 3, 3), normals of the corners)."""
        by_part: dict[int, list[list[int]]] = {}
        for f, part in zip(self.faces, self.of_part):
            if f is not None:
                by_part.setdefault(part, []).append(f)
        out = []
        for index in sorted(by_part):
            part = self.parts[index]
            corners = np.array([[self.points[i] for i in f] for f in by_part[index]])
            out.append((part, corners, normals_for(corners, part)))
        return out


def normals_for(corners: np.ndarray, part: Part) -> np.ndarray:
    """The normal of each corner: the mean of the normals of the source near it
    that look to the same side as the triangle."""
    from scipy.spatial import cKDTree
    source = part.points[part.faces].reshape(-1, 3)
    normals = part.corner_normals.reshape(-1, 3)
    tree = cKDTree(source)
    a, b, c = corners[:, 0], corners[:, 1], corners[:, 2]
    flat = np.cross(b - a, c - a)
    flat /= np.maximum(np.sqrt((flat ** 2).sum(1)), 1e-12)[:, None]
    places = corners.reshape(-1, 3)
    sides = np.repeat(flat, 3, axis=0)
    out = np.empty_like(places)
    near = min(16, len(source))
    distance, index = tree.query(places, k=near)
    distance, index = distance.reshape(len(places), near), index.reshape(len(places), near)
    for i in range(len(places)):
        n = normals[index[i]]
        w = np.where(n @ sides[i] > 0.5, 1.0 / (distance[i] + 0.004), 0.0)
        mean = (n * w[:, None]).sum(0)
        length = math.sqrt(float((mean ** 2).sum()))
        out[i] = mean / length if w.sum() > 0.0 and length > 1e-6 else sides[i]
    return out.reshape(-1, 3, 3)


# --- the wheels ------------------------------------------------------------------------------

def ring(part: Part, axis: int, steps: int, profile: int) -> tuple[Part, np.ndarray, np.ndarray]:
    """A tire or a rim as a ring about the axle (an axis of its node): the
    outline of the part (the distance from the axle, the place along it) with
    "profile" points, "steps" times round."""
    u, v = [i for i in range(3) if i != axis]
    radius = np.sqrt(part.points[:, u] ** 2 + part.points[:, v] ** 2)
    along = part.points[:, axis]
    outer = float(radius.max())
    low, high = float(along.min()), float(along.max())
    inner = float(radius.min())
    middle = (low + high) / 2.0
    half = (high - low) / 2.0
    # The outer outline: the largest radius at each place along the axle.
    outline = []
    for k in range(profile):
        t = -1.0 + 2.0 * k / (profile - 1)
        at = middle + half * t
        band = np.abs(along - at) <= half / (profile - 1) * 0.75
        r = float(radius[band].max()) if band.any() else outer
        outline.append((at, r))
    outline = [(outline[0][0], inner)] + outline + [(outline[-1][0], inner)] if inner < outer - 0.02 else outline
    corners, normals = [], []
    angles = [(round(math.cos(2 * math.pi * i / steps), 9), round(math.sin(2 * math.pi * i / steps), 9)) for i in range(steps + 1)]
    # A ring with steps is a little small between its corners: the corners go out by a half of that.
    grow = 2.0 / (1.0 + math.cos(math.pi / steps))

    def place(i: int, k: int) -> np.ndarray:
        p = np.zeros(3)
        p[axis] = outline[k][0]
        p[u], p[v] = angles[i][0] * outline[k][1] * grow, angles[i][1] * outline[k][1] * grow
        return p

    def side(i: int, k: int) -> np.ndarray:
        da, dr = outline[k + 1][0] - outline[k][0], outline[k + 1][1] - outline[k][1]
        n = np.zeros(3)
        n[axis] = -dr
        n[u], n[v] = angles[i][0] * da, angles[i][1] * da
        return n / max(math.sqrt(float((n ** 2).sum())), 1e-12)

    for k in range(len(outline) - 1):
        for i in range(steps):
            quad = [(i, k), (i + 1, k), (i + 1, k + 1), (i, k + 1)]
            p = [place(*q) for q in quad]
            n = [side(q[0], k) for q in quad]
            for tri in ((0, 1, 2), (0, 2, 3)):
                t = [p[j] for j in tri]
                m = [n[j] for j in tri]
                if float(np.cross(t[1] - t[0], t[2] - t[0]) @ m[0]) < 0.0:
                    t[1], t[2], m[1], m[2] = t[2], t[1], m[2], m[1]
                corners.append(t)
                normals.append(m)
    return part, np.array(corners), np.array(normals)


def strip(part: Part, axis: int) -> tuple[Part, np.ndarray, np.ndarray]:
    """A spoke as a flat strip of two triangles that looks along the axle."""
    middle = part.points.mean(0)
    _, _, axes = np.linalg.svd(part.points - middle, full_matrices=False)
    long = axes[0]
    t = (part.points - middle) @ long
    face = np.zeros(3)
    face[axis] = 1.0
    wide = np.cross(long, face)
    wide /= max(math.sqrt(float((wide ** 2).sum())), 1e-9)
    half = max(0.0012, float(np.abs((part.points - middle) @ wide).max()))
    a, b = middle + long * float(t.min()), middle + long * float(t.max())
    quad = [a - wide * half, b - wide * half, b + wide * half, a + wide * half]
    corners = np.array([[quad[0], quad[1], quad[2]], [quad[0], quad[2], quad[3]]])
    return part, corners, np.broadcast_to(face, corners.shape).copy()


# --- a model ---------------------------------------------------------------------------------

def parts_of(document: dict, blob: bytes, pose: bool) -> tuple[list[Part], dict[str, np.ndarray]]:
    """The parts of a file, each in the frame of its node, and the global
    transform of each node. "pose": the points of a skin in the pose of its
    skeleton, in the frame of the model."""
    at = globals_of(document)
    parts: list[Part] = []
    frames: dict[str, np.ndarray] = {}
    for i, node in enumerate(document["nodes"]):
        if "mesh" not in node:
            continue
        name = node["name"]
        frames[name] = at[i]
        for primitive in document["meshes"][node["mesh"]]["primitives"]:
            attributes = primitive["attributes"]
            points = accessor(document, blob, attributes["POSITION"])
            normals = accessor(document, blob, attributes["NORMAL"])
            faces = accessor(document, blob, primitive["indices"]).astype(np.int64).reshape(-1, 3)
            color = None
            if "COLOR_0" in attributes:
                color = accessor(document, blob, attributes["COLOR_0"])[:, :3].mean(0)
            if pose and "skin" in node:
                skin = document["skins"][node["skin"]]
                binds = accessor(document, blob, skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
                bones = np.stack([at[j] @ binds[k] for k, j in enumerate(skin["joints"])])
                joints = accessor(document, blob, attributes["JOINTS_0"]).astype(np.int64)
                weights = accessor(document, blob, attributes["WEIGHTS_0"])
                weights = weights / np.maximum(weights.sum(1), 1e-9)[:, None]
                mixed = np.einsum("nk,nkij->nij", weights, bones[joints])
                points = np.einsum("nij,nj->ni", mixed[:, :3, :3], points) + mixed[:, :3, 3]
                normals = np.einsum("nij,nj->ni", mixed[:, :3, :3], normals)
                normals /= np.maximum(np.sqrt((normals ** 2).sum(1)), 1e-9)[:, None]
                frames[name] = np.eye(4)
            material = document["materials"][primitive["material"]]["name"]
            parts.extend(split(name, material, np.round(points, 6), faces, normals, color))
    return parts, frames


def moved(points: np.ndarray, frame: np.ndarray) -> np.ndarray:
    return points @ frame[:3, :3].T + frame[:3, 3]


def wheel_of(node: str, wheels: dict[str, int]) -> str:
    """The wheel that a node is a part of ("fork/front_wheel/hub" is of "front_wheel"), or ""."""
    return next((w for w in wheels if node == w or f"/{w}/" in node), "")


def without_hidden(parts: list[Part], frames: dict[str, np.ndarray], views: int, wheels: dict[str, int]) -> list[Part]:
    """The parts without the triangles that no eye sees. A wheel turns, so
    it has only itself in front of it."""
    groups: dict[str, list[int]] = {}
    for i, part in enumerate(parts):
        groups.setdefault(wheel_of(part.node, wheels), []).append(i)
    out: list[Part] = []
    for key in sorted(groups):
        chosen = groups[key]
        points, faces, start = [], [], 0
        for i in chosen:
            p = moved(parts[i].points, frames[parts[i].node])
            points.append(p)
            faces.append(parts[i].faces + start)
            start += len(p)
        shows = seen(np.concatenate(points), np.concatenate(faces), views)
        at = 0
        for i in chosen:
            part = parts[i]
            mask = shows[at:at + len(part.faces)]
            at += len(part.faces)
            if mask.any():
                used, local = np.unique(part.faces[mask], return_inverse=True)
                rest = Part(part.node, part.material, part.points[used], local.reshape(-1, 3), part.corner_normals[mask], part.color)
                rest.whole = part.thickness()
                out.append(rest)
    return out


def picture_of(document: dict, material: dict) -> Path | None:
    """The file of the color picture of a material, or None."""
    texture = material.get("pbrMetallicRoughness", {}).get("baseColorTexture")
    if texture is None:
        return None
    image = document["images"][document["textures"][texture["index"]]["source"]]
    return ASSETS / image["uri"] if "uri" in image else None


def colors_of_pictures(document: dict, blob: bytes) -> None:
    """The color of a material with a picture (the skin): the mean of the
    picture at the points of its surfaces, linear. The level "low" has no picture."""
    from PIL import Image
    for index, material in enumerate(document["materials"]):
        path = picture_of(document, material)
        if path is None:
            continue
        with Image.open(path) as image:
            # Small, so that a point has the mean color of the places round it.
            pixels = np.asarray(image.convert("RGB").resize((64, 64), Image.Resampling.BOX), dtype=np.float64) / 255.0
        linear = np.where(pixels <= 0.04045, pixels / 12.92, ((pixels + 0.055) / 1.055) ** 2.4)
        colors = []
        for mesh in document["meshes"]:
            for primitive in mesh["primitives"]:
                if primitive["material"] == index and "TEXCOORD_0" in primitive["attributes"]:
                    uv = np.mod(accessor(document, blob, primitive["attributes"]["TEXCOORD_0"]), 1.0)
                    place = np.minimum((uv * 64).astype(np.int64), 63)
                    colors.append(linear[place[:, 1], place[:, 0]])
        if colors:
            base = np.array(material["pbrMetallicRoughness"].get("baseColorFactor", [1.0, 1.0, 1.0, 1.0]))
            base[:3] *= np.concatenate(colors).mean(0)
            material["pbrMetallicRoughness"]["baseColorFactor"] = np.round(base, 2).tolist()


def make(model_id: str, rules: dict) -> tuple[dict, bytes, dict]:
    """The document, the bytes, and the facts of the level "low" of a model."""
    source = ASSETS / f"{model_id}{rules['source']}.glb"
    document, blob = read_glb(source)
    colors_of_pictures(document, blob)
    parts, frames = parts_of(document, blob, bool(rules.get("pose")))
    parts = [p for p in parts if p.material not in rules.get("leave_out", [])]
    for extra in rules.get("from", []):
        more, more_blob = read_glb(ASSETS / f"{model_id}{extra['source']}.glb")
        others, _ = parts_of(more, more_blob, bool(rules.get("pose")))
        for part in others:
            if part.material.startswith(tuple(extra["materials"])):
                parts.append(part)
                if part.material not in [m["name"] for m in document["materials"]]:
                    document["materials"].append(next(m for m in more["materials"] if m["name"] == part.material))
    wheels: dict[str, int] = rules.get("wheels", {})
    parts = without_hidden(parts, frames, int(rules["views"]), wheels)
    done: list[tuple[Part, np.ndarray, np.ndarray]] = []
    rest: list[Part] = []
    for part in parts:
        largest = float(part.size().max())
        axis = wheels.get(wheel_of(part.node, wheels))
        if axis is not None and part.material in rules["ring"] and largest > 0.3:
            r = rules["ring"][part.material]
            done.append(ring(part, axis, int(r["steps"]), int(r["profile"])))
        elif axis is not None and part.material in rules.get("strips", []) and largest > 0.1:
            done.append(strip(part, axis))
        elif largest >= float(rules["least_part_m"]):
            rest.append(part)
    mesh = Mesh(rest, int(rules["least_triangles"]), rules.get("more_weight", {}))
    mesh.reduce(int(rules["triangles"]) - sum(len(c) for _, c, _ in done))
    done += mesh.results()
    return write(document, done, bool(rules.get("pose")))


def write(document: dict, done: list, pose: bool) -> tuple[dict, bytes, dict]:
    """The file: the nodes of the source, with one surface for each material of a node."""
    surfaces: dict[tuple[str, str], list] = {}
    for part, corners, normals in done:
        surfaces.setdefault((part.node, part.material), []).append((part, corners, normals))
    blob = bytearray()
    views, accessors = [], []

    def add(data: np.ndarray, kind: str, width: str, target: int, limits: bool = False) -> int:
        while len(blob) % 4:
            blob.append(0)
        raw = data.astype(kind).tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target})
        blob.extend(raw)
        entry = {"bufferView": len(views) - 1, "componentType": {"<f4": 5126, "<u2": 5123}[kind],
                 "count": len(data), "type": width}
        if limits:
            entry["min"], entry["max"] = data.astype("<f4").min(0).tolist(), data.astype("<f4").max(0).tolist()
        accessors.append(entry)
        return len(accessors) - 1

    names = [m["name"] for m in document["materials"]]
    used = sorted({material for _, material in surfaces}, key=names.index)
    nodes, meshes, triangles = [], [], 0
    keep = [i for i, n in enumerate(document["nodes"]) if not pose or "mesh" in n]
    number = {old: new for new, old in enumerate(keep)}
    for old in keep:
        source = document["nodes"][old]
        node = {k: v for k, v in source.items() if k in ("name", "translation", "rotation", "scale", "matrix", "extras")}
        children = [number[c] for c in source.get("children", []) if c in number]
        if children:
            node["children"] = children
        if pose:
            node = {"name": source["name"]}
        primitives = []
        for material in used:
            pieces = surfaces.get((source["name"], material))
            if not pieces or "mesh" not in source:
                continue
            corners = np.concatenate([c for _, c, _ in pieces]).reshape(-1, 3)
            normals = np.concatenate([n for _, _, n in pieces]).reshape(-1, 3)
            colors = np.concatenate([np.tile(p.color if p.color is not None else np.ones(3), (3 * len(c), 1)) for p, c, _ in pieces])
            key = np.concatenate([np.round(corners, 5), np.round(normals, 2), np.round(colors, 3)], axis=1) + 0.0
            _, first, index = np.unique(key, axis=0, return_index=True, return_inverse=True)
            triangles += len(corners) // 3
            attributes = {"POSITION": add(np.round(corners[first], 5), "<f4", "VEC3", 34962, True),
                          "NORMAL": add(np.round(normals[first], 4), "<f4", "VEC3", 34962)}
            if any(p.color is not None for p, _, _ in pieces):
                attributes["COLOR_0"] = add(np.round(colors[first], 4), "<f4", "VEC3", 34962)
            primitives.append({"attributes": attributes, "indices": add(index.reshape(-1, 1), "<u2", "SCALAR", 34963),
                               "material": used.index(material)})
        if primitives:
            node["mesh"] = len(meshes)
            meshes.append({"name": source["name"], "primitives": primitives})
        nodes.append(node)
    roots = [number[i] for i in document["scenes"][document.get("scene", 0)]["nodes"] if i in number]
    materials = []
    for name in used:
        m = document["materials"][names.index(name)]
        surface = {k: v for k, v in m.get("pbrMetallicRoughness", {}).items() if not k.endswith("Texture")}
        materials.append({"name": name, "doubleSided": bool(m.get("doubleSided", False)), "pbrMetallicRoughness": surface})
    while len(blob) % 4:
        blob.append(0)
    out = {"asset": {"version": "2.0", "generator": "tools/world/low_level.py"}, "scene": 0,
           "scenes": [{"name": "Scene", "nodes": roots}], "nodes": nodes, "materials": materials, "meshes": meshes,
           "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    return out, bytes(blob), {"triangles": triangles}


def glb_bytes(document: dict, blob: bytes) -> bytes:
    text = json.dumps(document, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    text += b" " * (-len(text) % 4)
    return (struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(text) + 8 + len(blob))
            + struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(blob), 0x004E4942) + blob)


# --- the command -----------------------------------------------------------------------------

def config() -> dict:
    return json.loads(CONFIG.read_text(encoding="utf-8"))


def key_of(model_id: str, rules: dict) -> str:
    """The hash of the sources, of the numbers, and of the version of this tool."""
    h = hashlib.sha256(json.dumps([VERSION, rules], sort_keys=True).encode("utf-8"))
    for suffix in [rules["source"]] + [e["source"] for e in rules.get("from", [])]:
        path = ASSETS / f"{model_id}{suffix}.glb"
        h.update(path.read_bytes())
        document, _ = read_glb(path)
        for picture in sorted({p for p in (picture_of(document, m) for m in document["materials"]) if p is not None}):
            h.update(picture.read_bytes())
    return h.hexdigest()


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("ids", nargs="*")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args(argv)
    models = {m: {**group["rules"]} for group in config()["groups"] for m in group["models"]}
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.exists() else {"models": {}}
    problems = []
    for model_id, rules in models.items():
        if args.ids and model_id not in args.ids:
            continue
        path = ASSETS / f"{model_id}.low.glb"
        key = key_of(model_id, rules)
        entry = manifest["models"].get(model_id, {})
        if args.check:
            # The key has the source, the rules, and this tool. A new level is not made here:
            # another processor can round another way.
            if entry.get("key") != key:
                problems.append(f"{path.name}: its source, its rules, or the tool changed: run tools/world/low_level.py")
            elif not path.exists() or hashlib.sha256(path.read_bytes()).hexdigest() != entry.get("sha256"):
                problems.append(f"{path.name}: not the file that low_level.py made")
            continue
        if not args.force and path.exists() and entry.get("key") == key:
            continue
        document, blob, facts = make(model_id, rules)
        data = glb_bytes(document, blob)
        path.write_bytes(data)
        # The import settings of the files of World: the default ones make a wheel
        # of the physics from a node with the name "front_wheel".
        fetch.write_import(path)
        manifest["models"][model_id] = {"key": key, "sha256": hashlib.sha256(data).hexdigest(), **facts}
        print(f"{path.name}: {facts['triangles']} triangles, {len(data)} bytes")
    if args.check:
        for problem in problems:
            print(problem, file=sys.stderr)
        if not problems:
            print(f"The level \"low\" of {len(models)} models is what low_level.py makes.")
        return 1 if problems else 0
    manifest = {"note": "The level \"low\" of the two-wheelers and of the riders (report 0035, D-0035-12): "
                        "tools/world/low_level.py makes them.",
                "models": {m: manifest["models"][m] for m in models if m in manifest["models"]}}
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

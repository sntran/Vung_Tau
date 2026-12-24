"""What a street does not show (plan 0037, R1).

In a street, the houses hide most of the far ground and of the far town, but the
game drew them. This module finds, for each cell of the ground (CELL_M), the
chunks (256 m) and the near patches of the ground (64 m) that no eye in the cell can
see. The game hides them while the eye is in the cell and not higher than
EYE_M above the ground. It is a table, so the game does no work for it on a phone.

An eye sees a part when a ray to the top of the part goes over the ground and the
houses between. A house hides something only where it covers a full cell of the
grid (GRID_M), so a gap between two houses stays open. Each doubt shows the part.
"""

import base64
import json
import math
import zlib

import numpy as np

GRID_M = 2.0  # the grid of the heights and of the houses
CELL_M = 32.0  # the cells of the eye
PATCH_M = 64.0  # the patches of the near ground
REACH = 6  # the patches of the table: this many on each side of the patch of the cell
EYE_M = 2.2  # the highest eye above the ground (a person stands at 1.6 m, and on a step)
EYE_STEP_M = 12.0  # between two eyes
RAYS = 720
GROUP = 12000  # the eyes of one task
STREET_M = 10.0  # from the line of a road to a person beside it
OVER_M = 2.0  # the things on the ground and on the roofs (walls, tanks, vehicles)


def steps() -> list:
    """The distances of the points of a ray: near points at each grid cell, far points
    farther apart (a point that is left out can only show more)."""
    result, d = [], GRID_M
    while d < 14000.0:
        result.append(d)
        d += max(GRID_M, d * 0.02)
    return result


def pyramid(values: np.ndarray, levels: int) -> list:
    """The highest value of each 2 x 2 cells, again and again."""
    result = [values]
    for _ in range(levels):
        v = result[-1]
        rows, columns = (v.shape[0] + 1) // 2, (v.shape[1] + 1) // 2
        full = np.full((rows * 2, columns * 2), -100.0, dtype=np.float32)
        full[:v.shape[0], :v.shape[1]] = v
        result.append(full.reshape(rows, 2, columns, 2).max(axis=(1, 3)))
    return result


class Heights:
    """The ground, the houses that hide (solid), and the top of what the game shows (top),
    on a grid of GRID_M from the corner (x0, z0) of the chunks."""

    def __init__(self, ground: np.ndarray, x0: float, z0: float):
        self.ground = ground.astype(np.float32)
        self.x0, self.z0 = x0, z0
        self.solid = self.ground.copy()
        self.top = self.ground.copy()

    def tops(self) -> list:
        """The highest top in larger and larger cells (made one time, after the last house)."""
        if not hasattr(self, "_tops"):
            self._tops = pyramid(self.top, 6)
        return self._tops

    def add_house(self, outline, top: float) -> None:
        """Adds a house: "solid" only in the cells that it covers fully, "top" in each
        cell that it touches."""
        from PIL import Image, ImageDraw
        points = np.asarray(outline, dtype=float)
        c0 = int(math.floor((points[:, 0].min() - self.x0) / GRID_M)) - 1
        r0 = int(math.floor((points[:, 1].min() - self.z0) / GRID_M)) - 1
        c1 = int(math.ceil((points[:, 0].max() - self.x0) / GRID_M)) + 1
        r1 = int(math.ceil((points[:, 1].max() - self.z0) / GRID_M)) + 1
        if c0 < 0 or r0 < 0 or c1 >= self.ground.shape[1] or r1 >= self.ground.shape[0]:
            return
        fine = 4
        image = Image.new("L", ((c1 - c0) * fine, (r1 - r0) * fine))
        scale = fine / GRID_M
        ImageDraw.Draw(image).polygon([((x - self.x0) * scale - c0 * fine - 0.5, (z - self.z0) * scale - r0 * fine - 0.5)
                                       for x, z in points], fill=1)
        part = np.asarray(image, dtype=np.uint8).reshape(r1 - r0, fine, c1 - c0, fine)
        self._cover(slice(r0, r1), slice(c0, c1), part.sum(axis=(1, 3)), fine * fine, top)

    def _cover(self, rows, columns, count, full, top) -> None:
        touched = count > 0
        self.top[rows, columns] = np.where(touched, np.maximum(self.top[rows, columns], top), self.top[rows, columns])
        # Two houses with one wall between them cover a cell together: the lower one counts.
        if not hasattr(self, "_count"):
            self._count = np.zeros(self.ground.shape, dtype=np.uint8)
            self._low = np.full(self.ground.shape, 1000.0, dtype=np.float32)
        self._count[rows, columns] = np.minimum(self._count[rows, columns] + count, 200)
        self._low[rows, columns] = np.where(touched, np.minimum(self._low[rows, columns], top), self._low[rows, columns])
        done = self._count[rows, columns] >= full - 1
        self.solid[rows, columns] = np.where(done, np.maximum(self.ground[rows, columns], self._low[rows, columns]),
                                             self.solid[rows, columns])


def look(heights: Heights, eyes: np.ndarray, owner: np.ndarray, owners: int, columns: int, rows: int,
         rays=range(RAYS)) -> tuple:
    """What the eyes see: (chunk [owner, chunk], patch [owner, patch of 64 m]) as bits. The
    eyes are x, z; "owner" is the cell of each eye."""
    chunk_cells = int(256.0 / GRID_M)
    patch_cells = int(PATCH_M / GRID_M)
    seen = np.zeros((owners, rows * columns), dtype=bool)
    near = np.zeros((owners, (REACH * 2 + 1) ** 2), dtype=bool)
    tops = heights.tops()
    height, width = heights.ground.shape
    col = (eyes[:, 0] - heights.x0) / GRID_M
    row = (eyes[:, 1] - heights.z0) / GRID_M
    eye_y = heights.ground[row.astype(int), col.astype(int)] + EYE_M
    eye_patch_c = (col // patch_cells).astype(int)
    eye_patch_r = (row // patch_cells).astype(int)
    distances = steps()
    highest = float(heights.top.max()) + OVER_M
    for ray in rays:
        a = math.tau * ray / RAYS
        dx, dz = math.cos(a) / GRID_M, math.sin(a) / GRID_M
        limit = np.full(len(eyes), -10.0, dtype=np.float32)  # the steepest thing on the ray so far
        index = np.arange(len(eyes))
        for k, d in enumerate(distances):
            c = (col[index] + dx * d).astype(np.int64)
            r = (row[index] + dz * d).astype(np.int64)
            inside = (c >= 0) & (r >= 0) & (c < width) & (r < height)
            if not inside.all():
                index, c, r = index[inside], c[inside], r[inside]
            if len(index) == 0:
                break
            gap = distances[min(k + 1, len(distances) - 1)] - d
            level = min(6, max(0, math.ceil(math.log2(max(gap, d * math.tau / RAYS) / GRID_M))))
            up = (tops[level][r >> level, c >> level] + OVER_M - eye_y[index]) / d
            visible = up >= limit[index]
            who, vc, vr = index[visible], c[visible], r[visible]
            seen[owner[who], (vr // chunk_cells) * columns + vc // chunk_cells] = True
            if d < (REACH + 2) * PATCH_M * 1.5:
                pc = vc // patch_cells - eye_patch_c[who] + REACH
                pr = vr // patch_cells - eye_patch_r[who] + REACH
                ok = (pc >= 0) & (pr >= 0) & (pc <= REACH * 2) & (pr <= REACH * 2)
                near[owner[who[ok]], pr[ok] * (REACH * 2 + 1) + pc[ok]] = True
            limit[index] = np.maximum(limit[index], (heights.solid[r, c] - eye_y[index]) / d)
            if k % 4 == 3:
                # A ray that already looks over the highest place of the map ends.
                index = index[limit[index] < (highest - eye_y[index]) / d]
    return seen, near


def read_heights(build, world: dict) -> tuple:
    """The Heights of the map with all the houses that the game shows, and the
    corner and the size of the chunks: (heights, x, z, columns, rows)."""
    from . import pngio
    chunks = [(c["x"], c["z"]) for c in world["chunks"]]
    first_x, first_z = min(c[0] for c in chunks), min(c[1] for c in chunks)
    columns = max(c[0] for c in chunks) - first_x + 1
    rows = max(c[1] for c in chunks) - first_z + 1
    n = int(world["chunk_size"] / world["grid"])
    ground = np.full((rows * n, columns * n), -20.0, dtype=np.float32)
    step, offset = world["height"]["step"], world["height"]["offset"]
    for x, z in chunks:
        values = pngio.read_gray16(build / "height" / f"{x}_{z}.png")[:n, :n].astype(np.float32) * step + offset
        ground[(z - first_z) * n:(z - first_z + 1) * n, (x - first_x) * n:(x - first_x + 1) * n] = values
    heights = Heights(ground, first_x * world["chunk_size"], first_z * world["chunk_size"])
    for path in sorted((build / "town").glob("*_*.json")):
        chunk = json.loads(path.read_text(encoding="utf-8"))
        gone = {int(i) for i in chunk.get("replaced", [])}
        for i, house in enumerate(chunk["buildings"]):
            if i not in gone:
                heights.add_house(np.reshape(house[6][:len(house[6]) // 2 * 2], (-1, 2)), float(house[2]))
        for house in chunk.get("lots", []):
            heights.add_house(np.reshape(house[6][:len(house[6]) // 2 * 2], (-1, 2)), float(house[2]))
    return heights, first_x, first_z, columns, rows


def free_points(house: np.ndarray, step: int) -> tuple:
    """The row and the column of the free point nearest to the middle of each block of step x step cells."""
    rows, columns = np.nonzero(~house)
    block = rows // step * (house.shape[1] // step + 1) + columns // step
    away = (rows % step - step // 2) ** 2 + (columns % step - step // 2) ** 2
    order = np.lexsort((away, block))
    first = np.unique(block[order], return_index=True)[1]
    return rows[order][first], columns[order][first]


def make_eyes(heights: Heights, road_points: np.ndarray) -> tuple:
    """The eyes: one in each block of EYE_STEP_M out of the houses, and the points of the roads,
    in the cells near a house or a road: (x and z, the cell column and row of each)."""
    from scipy import ndimage
    size = int(CELL_M / GRID_M)
    rows, columns = heights.ground.shape[0] // size, heights.ground.shape[1] // size
    house = heights.top > heights.ground + 1.0
    in_cell = house[:rows * size, :columns * size].reshape(rows, size, columns, size).any(axis=(1, 3))
    near = ndimage.binary_dilation(in_cell, iterations=1)
    land = heights.ground[size // 2::size, size // 2::size][:rows, :columns] > 0.3
    # A person is in a street or near it: the other cells (deep yards, the hills) have no
    # table, and there the game shows all.
    street = np.zeros(near.shape, dtype=bool)
    for dx in (0.0, -STREET_M, STREET_M):
        for dz in (0.0, -STREET_M, STREET_M):
            at = np.floor((road_points + [dx - heights.x0, dz - heights.z0]) / CELL_M).astype(int)
            inside = (at[:, 0] >= 0) & (at[:, 1] >= 0) & (at[:, 0] < columns) & (at[:, 1] < rows)
            street[at[inside][:, 1], at[inside][:, 0]] = True
    use = near & land & street
    step = int(EYE_STEP_M / GRID_M)
    r, c = free_points(house[:rows * size, :columns * size], step)
    ok = use[r // size, c // size]
    grid = np.stack([(c[ok] + 0.5) * GRID_M + heights.x0, (r[ok] + 0.5) * GRID_M + heights.z0], axis=1)
    at = np.floor((road_points - [heights.x0, heights.z0]) / CELL_M).astype(int)
    inside = (at[:, 0] >= 0) & (at[:, 1] >= 0) & (at[:, 0] < columns) & (at[:, 1] < rows)
    road_points, at = road_points[inside], at[inside]
    road_points = road_points[use[at[:, 1], at[:, 0]]]
    eyes = np.concatenate([grid, road_points])
    cells = np.floor((eyes - [heights.x0, heights.z0]) / CELL_M).astype(int)
    return eyes, cells, use


def road_points(roads: list, step_m: float = 8.0) -> np.ndarray:
    """A point each "step_m" on the line of each road (x and z of the game)."""
    result = []
    for road in roads:
        points = road["points"]
        for a, b in zip(points, points[1:]):
            length = math.hypot(b[0] - a[0], b[2] - a[2])
            for k in range(max(1, math.ceil(length / step_m))):
                t = k * step_m / max(length, 0.01)
                if t <= 1.0:
                    result.append((a[0] + (b[0] - a[0]) * t, a[2] + (b[2] - a[2]) * t))
    return np.asarray(result, dtype=float)


_work = {}


def _look_part(part) -> tuple:
    """What the eyes part[0] to part[1] see: (their cells, chunks, patches)."""
    w = _work
    eyes, owner = w["eyes"][part[0]:part[1]], w["owner"][part[0]:part[1]]
    cells, own = np.unique(owner, return_inverse=True)
    seen, near = look(w["heights"], eyes, own, len(cells), w["columns"], w["rows"])
    return cells, seen, near


def build(folder, world: dict, roads: list, processes: int = 4) -> dict:
    """The content of data/geo/build/hidden.json."""
    import multiprocessing
    heights, first_x, first_z, columns, rows = read_heights(folder, world)
    eyes, cells, use = make_eyes(heights, road_points(roads))
    cell_columns = use.shape[1]
    keys, owner = np.unique(cells[:, 1] * cell_columns + cells[:, 0], return_inverse=True)
    heights.tops()
    # Groups of eyes near each other: the reads of the grid are then fast.
    order = np.lexsort((cells[:, 0], cells[:, 1] // 8))
    _work.update(heights=heights, eyes=eyes[order], owner=owner[order], columns=columns, rows=rows)
    parts = [(k, min(k + GROUP, len(eyes))) for k in range(0, len(eyes), GROUP)]
    seen = np.zeros((len(keys), rows * columns), dtype=bool)
    near = np.zeros((len(keys), (REACH * 2 + 1) ** 2), dtype=bool)
    with multiprocessing.get_context("fork").Pool(processes) as pool:
        for some, some_seen, some_near in pool.imap_unordered(_look_part, parts):
            seen[some] |= some_seen
            near[some] |= some_near
    masks = np.concatenate([np.packbits(seen, axis=1, bitorder="little"), np.packbits(near, axis=1, bitorder="little")], axis=1)
    index = np.zeros(use.shape, dtype="<u2")
    index[keys // cell_columns, keys % cell_columns] = np.arange(1, len(keys) + 1)
    return {
        "note": "Plan 0037, R1: what an eye in a street does not see. Made by tools/geo/hidden.py. Do not change by hand.",
        "cell_m": CELL_M, "patch_m": PATCH_M, "reach": REACH, "eye_m": EYE_M,
        "x": first_x, "z": first_z, "columns": columns, "rows": rows,
        "cell_columns": int(use.shape[1]), "cell_rows": int(use.shape[0]), "cells": len(keys),
        "mask_bytes": int(masks.shape[1]),
        "index": base64.b64encode(zlib.compress(index.tobytes(), 9)).decode("ascii"),
        "masks": base64.b64encode(zlib.compress(masks.tobytes(), 9)).decode("ascii"),
    }

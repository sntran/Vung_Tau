"""No step of the ground on a road (plan 0036, step 3, R10).

flatten_roads() gives each road the profile of the ground along its line. Two
ways that lie side by side, or that meet at a junction, take their heights from
places some meters apart, and the ground of the elevation model is not smooth in
a town. At the junction of Lê Hồng Phong and Đường 2 Tháng 9 one way was 0.8 m
over the other, and a scooter stopped there at a drop of 0.26 m (PT-99).

make() finds the places where the surface of the roads goes up or down more than
STEP_M in one meter of a ride, and makes the surface of all the roads around the
place one smooth area: a mean of the road cells only, with more weight for the
near cells. The change ends at the reach of the place. On a slope (the road cells
around the place differ by more than SLOPE_M) a road is steep and stays steep:
there only a step that stops a scooter changes, and only near it.
"""

from __future__ import annotations

import numpy as np
from scipy import ndimage

from . import terrain

# The step in AHEAD_M of a ride (the scooter stops at 0.22 m, player.gd, RIDE_DROP).
STEP_M = 0.12
AHEAD_M = 1.0
POINT_M = 0.5
# The parts of the half of the width where a rider can be.
SIDES = (-0.7, -0.35, 0.0, 0.35, 0.7)
# The way to make a place even: the change is full to the first distance and ends
# at the second (m), and the width of the mean in each round (m).
FLAT = {"full": 14.0, "reach": 34.0, "sigmas": (5.0, 7.0, 9.0, 12.0, 14.0), "from": STEP_M}
SLOPE = {"full": 5.0, "reach": 14.0, "sigmas": (2.5, 3.5, 4.5, 4.5, 4.5), "from": 0.2}
SLOPE_M = 2.6
# The widest mean takes the cells to this many times its width.
TRUNCATE = 2.5


def steps(grid, roads) -> tuple[np.ndarray, np.ndarray]:
    """The points (x, z) on the roads with a step, and their steps (m)."""
    places, values = [], []
    for road in roads:
        x0, z0 = road.points[:, 0], -road.points[:, 1]
        along = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(x0), np.diff(z0)))])
        if along[-1] < 2.0 * AHEAD_M:
            continue
        s = np.arange(0.0, along[-1], POINT_M)
        x, z = np.interp(s, along, x0), np.interp(s, along, z0)
        dx, dz = np.gradient(x), np.gradient(z)
        n = np.maximum(np.hypot(dx, dz), 1e-9)
        k = int(round(AHEAD_M / POINT_M))
        for side in SIDES:
            px, pz = x - dz / n * road.width / 2.0 * side, z + dx / n * road.width / 2.0 * side
            h = grid.sample(px, pz)
            step = np.abs(h[k:] - h[:-k])
            on = np.flatnonzero(step > STEP_M)
            places.append(np.column_stack([px[on], pz[on]]))
            values.append(step[on])
    if not places:
        return np.zeros((0, 2)), np.zeros(0)
    return np.vstack(places), np.concatenate(values)


def clusters(places: np.ndarray, values: np.ndarray, near: float = FLAT["full"]) -> list[tuple[float, float, float]]:
    """The largest step first, and no other step nearer than "near" to it: (x, z, step)."""
    left = np.argsort(-values)
    out = []
    while len(left):
        x, z = places[left[0]]
        out.append((float(x), float(z), float(values[left[0]])))
        left = left[np.hypot(places[left, 0] - x, places[left, 1] - z) > near]
    return out


def surface(grid, roads) -> np.ndarray:
    """The cells of the grid under the roads, one cell more on each side (as flatten_roads())."""
    import shapely
    return terrain.rasterize(grid, [shapely.LineString(r.points).buffer(r.width / 2.0 + grid.step) for r in roads]).astype(bool)


def make(grid, roads, keep=None, log=print) -> dict:
    """Makes the steps on "roads" even. "keep": cells that do not change (the
    showcase and the known places). Returns the numbers for the report."""
    on_road = surface(grid, roads)
    first = grid.heights.copy()
    numbers: dict = {"steps": 0, "on_slopes": 0}
    for turn in range(len(FLAT["sigmas"])):
        used = {"flat": 0, "slope": 0}
        for x, z, step in clusters(*steps(grid, roads)):
            kind = "slope" if _is_slope(first, on_road, grid, x, z) else "flat"
            way = SLOPE if kind == "slope" else FLAT
            if step > way["from"]:
                _even(grid, on_road, keep, x, z, way["full"], way["reach"], way["sigmas"][turn])
                used[kind] += 1
        if turn == 0:
            numbers.update({"steps": used["flat"] + used["slope"], "on_slopes": used["slope"]})
        log(f"steps on the roads, round {turn + 1}: {used['flat']} places, and {used['slope']} on slopes")
        if not used["flat"] and not used["slope"]:
            break
    change = np.abs(grid.heights - first)
    numbers.update({"cells": int((change > 0.01).sum()), "most_m": round(float(change.max()), 2)})
    return numbers


def _window(grid, x: float, z: float, reach: float) -> tuple[slice, slice, np.ndarray]:
    """The cells within "reach" of the point, and their distances to it."""
    n = int(np.ceil(reach / grid.step))
    col, row = int(round((x - grid.x0) / grid.step)), int(round((z - grid.z0) / grid.step))
    rows, cols = slice(max(row - n, 0), max(row + n + 1, 0)), slice(max(col - n, 0), max(col + n + 1, 0))
    r, c = np.arange(grid.shape[0])[rows], np.arange(grid.shape[1])[cols]
    return rows, cols, np.hypot((r * grid.step + grid.z0 - z)[:, None], (c * grid.step + grid.x0 - x)[None, :])


def _is_slope(heights: np.ndarray, on_road: np.ndarray, grid, x: float, z: float) -> bool:
    rows, cols, _d = _window(grid, x, z, FLAT["reach"])
    values = heights[rows, cols][on_road[rows, cols]]
    return len(values) == 0 or float(np.percentile(values, 97) - np.percentile(values, 3)) > SLOPE_M


def _even(grid, on_road: np.ndarray, keep, x: float, z: float, full: float, reach: float, sigma: float) -> None:
    """The road cells around the point take the mean of the road cells near them."""
    rows, cols, d = _window(grid, x, z, reach + TRUNCATE * sigma)
    on = on_road[rows, cols]
    block = grid.heights[rows, cols]
    cells = sigma / grid.step
    mean = ndimage.gaussian_filter(np.where(on, block, 0.0).astype(np.float64), cells, truncate=TRUNCATE)
    share = ndimage.gaussian_filter(on.astype(np.float64), cells, truncate=TRUNCATE)
    u = np.clip((reach - d) / (reach - full), 0.0, 1.0)
    weight = u * u * (3.0 - 2.0 * u)
    at = on & (weight > 0.0) & (share > 1e-6)
    if keep is not None:
        at &= ~keep[rows, cols]
    block[at] += (weight[at] * (mean[at] / share[at] - block[at])).astype(block.dtype)

"""The ground from a street to its houses has the level of the street (plan 0036, step 3, R10).

The elevation model has noise in a town, and flatten_roads() gives a road a smooth
profile of its own. So the ground at the houses was up to 1.2 m over the street or
under it, and the sidewalk climbed that in 2 m: it had hollows, and a parked
scooter stood half in the ground (Ba Cu, 1 000 m of PT-99).

make() keeps the ground beside the streets of the town near the level of the
asphalt: the difference is at most GRADE for each meter to PAVED_M, and grows with
BEHIND_GRADE after that, under the houses and behind them. Where no building is
near, the ground can go away from the street at once. On a hill the difference is
real: the change is full to HILL_M[0] and zero from HILL_M[1] (the largest change
within HILL_NEAR_M counts). Then the ground between the streets and the unchanged
cells becomes smooth. The cells of the roads, of "keep", and of the water do not
change.

level_heaps() runs before make() and after it: the elevation model also has small humps
and hollows between the houses, farther from the street than the paved ground of make()
(step 5: 154 heaps of paved ground, 0.7 m to 1.5 m high, for example on the way from the
beach road to the first houses near Bãi Trước). Near a house, the ground is at most HEAP_M
over the ground around it, or under it. A slope and a wide terrace stay as they are. The
second time is for the ground behind the paved ground of make(), which is lower now.
"""

from __future__ import annotations

import numpy as np
from scipy import ndimage

# The paved ground in front of the houses: its width from the asphalt (m) and its most slope.
PAVED_M = 9.0
GRADE = 0.03
# The ground behind that goes back to its own height with this slope.
BEHIND_GRADE = 0.45
# A cell is in the town when a building is this near (m); past that, the ground is free.
TOWN_M = 9.0
# A place on a hill (m; see above).
HILL_M = (1.6, 3.2)
HILL_NEAR_M = 10.0
# The work ends this far from the asphalt (m).
REACH_M = 30.0
# The rounds of the last smooth step: each one takes the mean of the four cells around a
# cell. After each of the first rounds, the ground goes back to its limits.
SMOOTH = 12
SMOOTH_FREE = 4
# No ground under this height changes: the beach and the water (m).
LEAST_M = 1.0
# A hump or a hollow that is narrower than this (m) is a heap, and this much of it stays (m).
HEAP_WIDE_M = 26.0
HEAP_M = 0.2
# A heap has a house this near (m).
HEAP_HOUSE_M = 24.0
# A hump of this height (m) is a rock or a bank: it changes less, and not at all from the second value.
HEAP_ROCK_M = (2.4, 4.0)
# The ground this near to a flight of stairs (m) keeps its humps and its hollows: the stairs of the statue are on a hill.
STAIRS_M = 16.0


def beside_stairs(grid, roads) -> np.ndarray:
    """The cells of the ground within STAIRS_M of a way of the type "steps" (level_heaps() keeps them)."""
    on_stairs = np.zeros(grid.heights.shape, dtype=bool)
    for road in roads:
        if road.type != "steps" or road.points is None:
            continue
        for a, b in zip(road.points[:-1], road.points[1:]):
            t = np.linspace(0.0, 1.0, int(np.hypot(*(b - a)) / (grid.step / 2.0)) + 2)
            cols = np.round((a[0] + (b[0] - a[0]) * t - grid.x0) / grid.step).astype(int)
            rows = np.round((-(a[1] + (b[1] - a[1]) * t) - grid.z0) / grid.step).astype(int)
            inside = (rows >= 0) & (rows < on_stairs.shape[0]) & (cols >= 0) & (cols < on_stairs.shape[1])
            on_stairs[rows[inside], cols[inside]] = True
    if not on_stairs.any():
        return on_stairs
    return ndimage.distance_transform_edt(~on_stairs) * grid.step <= STAIRS_M


def level_heaps(grid, on_road: np.ndarray, built: np.ndarray, keep: np.ndarray | None = None, asphalt: np.ndarray | None = None) -> dict:
    """Takes the small humps and hollows between the houses away. The arguments are of make().
    With "asphalt", the ground to PAVED_M from a street goes to the level of the street at
    the most, and not past it."""
    if not built.any():
        return {"cells": 0, "over_1_m": 0, "most_m": 0.0}
    h = grid.heights
    size = 2 * int(round(HEAP_WIDE_M / grid.step / 2.0)) + 1
    round_window = np.hypot(*np.mgrid[:size, :size] - size // 2) <= size / 2.0
    free = ~on_road & (h > LEAST_M) & (ndimage.distance_transform_edt(~built) * grid.step <= HEAP_HOUSE_M)
    if keep is not None:
        free &= ~keep
    before = h.copy()
    near, street = np.zeros(h.shape, dtype=bool), before
    if asphalt is not None:
        row, col = ndimage.distance_transform_edt(~asphalt, return_distances=False, return_indices=True)
        near = ndimage.distance_transform_edt(~on_road) * grid.step <= PAVED_M
        street = before[row, col]
    # First the hollows, then the humps: a strip between a street and a hollow is no hump.
    # The closing and the opening of a plane are the plane: a slope has no hollow and no hump.
    for sign, around in ((1.0, ndimage.grey_closing), (-1.0, ndimage.grey_opening)):
        heap = np.abs(around(h, footprint=round_window) - h)
        share = np.clip((HEAP_ROCK_M[1] - ndimage.maximum_filter(heap, size)) / (HEAP_ROCK_M[1] - HEAP_ROCK_M[0]), 0.0, 1.0)
        wanted = h + np.where(free, sign * share * np.maximum(heap - HEAP_M, 0.0), 0.0)
        h[:] = np.where(near, np.clip(wanted, np.minimum(h, street), np.maximum(h, street)), wanted)
    moved = np.abs(h - before)
    return {"cells": int((moved > 0.02).sum()), "over_1_m": int((moved > 1.0).sum()), "most_m": round(float(moved.max()), 2)}


def make(grid, on_road: np.ndarray, asphalt: np.ndarray, built: np.ndarray, keep: np.ndarray | None = None) -> dict:
    """"on_road": the cells of the roads (road_steps.surface()). "asphalt": the cells with
    their middle on the asphalt, they give the level. "built": the cells of the buildings."""
    h = grid.heights
    step = grid.step
    away = ndimage.distance_transform_edt(~on_road) * step
    row, col = ndimage.distance_transform_edt(~asphalt, return_distances=False, return_indices=True)
    from_house = ndimage.distance_transform_edt(~built) * step
    street = h[row, col]
    room = GRADE * np.minimum(away, PAVED_M) + BEHIND_GRADE * np.maximum(away - PAVED_M, 0.0) \
        + BEHIND_GRADE * np.maximum(from_house - TOWN_M, 0.0)
    free = ~on_road & (away <= REACH_M) & (h > LEAST_M)
    if keep is not None:
        free &= ~keep
    free[[0, -1], :] = False
    free[:, [0, -1]] = False
    wanted = np.clip(h, street - room, street + room)
    change = np.where(free, wanted - h, 0.0)
    cells = int(round(HILL_NEAR_M / step))
    most = ndimage.maximum_filter(np.abs(change), 2 * cells + 1)
    town = np.clip((HILL_M[1] - most) / (HILL_M[1] - HILL_M[0]), 0.0, 1.0)
    town = ndimage.uniform_filter(town, cells + 1)
    change *= town
    free &= town > 0.3
    # The cells beside a changed cell are in the smooth step too.
    part = free & ndimage.binary_dilation(np.abs(change) > 0.02, iterations=2) | (free & (away <= PAVED_M) & (from_house <= TOWN_M))
    first = h[part].copy()
    h[part] += change[part].astype(h.dtype)
    at = np.flatnonzero(part.ravel())
    cols = h.shape[1]
    flat = h.reshape(-1)
    share = town[part].astype(h.dtype)
    whole = share > 0.99
    low = np.where(whole, (street - room)[part], -np.inf).astype(h.dtype)
    high = np.where(whole, (street + room)[part], np.inf).astype(h.dtype)
    for turn in range(SMOOTH):
        mean = 0.25 * (flat[at - 1] + flat[at + 1] + flat[at - cols] + flat[at + cols])
        mean = flat[at] + share * (mean - flat[at])
        flat[at] = np.clip(mean, low, high) if turn < SMOOTH - SMOOTH_FREE else mean
    moved = np.abs(h[part] - first)
    return {"cells": int((moved > 0.02).sum()), "over_25_cm": int((moved > 0.25).sum()),
            "over_1_m": int((moved > 1.0).sum()), "most_m": round(float(moved.max()), 2) if len(moved) else 0.0}

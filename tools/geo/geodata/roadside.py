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

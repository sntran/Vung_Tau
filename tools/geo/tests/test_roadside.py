"""Tests of tools/geo/geodata/roadside.py (plan 0036, step 3, R10)."""

import types

import numpy as np

from geodata import roadside

STEP = 2.0


def ground(height):
    """A street along x in the middle (rows 38 to 42), with houses on the two sides from 8 m on."""
    rows, cols = np.mgrid[0:81, 0:81]
    away = np.abs(rows - 40) * STEP
    grid = types.SimpleNamespace(step=STEP, heights=height(rows, cols, away).astype(np.float32))
    asphalt = away <= 3.0
    on_road = away <= 5.0
    built = (away >= 12.0) & (away <= 24.0)
    grid.heights[on_road] = 10.0
    return grid, on_road, asphalt, built, away


def test_the_ground_at_the_houses_has_the_level_of_the_street():
    noise = np.random.default_rng(1)
    grid, on_road, asphalt, built, away = ground(lambda r, c, a: 10.9 + noise.uniform(-0.4, 0.4, a.shape))
    numbers = roadside.make(grid, on_road, asphalt, built)
    front = (away > 5.0) & (away <= 12.0)
    front[:, :8] = front[:, -8:] = False
    # At most 6 cm for each meter: the wall is 7 m from the road.
    assert np.abs(grid.heights[front] - 10.0).max() < 0.42
    # No hollow: two cells side by side along the street differ by some centimeters.
    along = np.abs(np.diff(grid.heights, axis=1))
    assert along[front[:, 1:] & front[:, :-1]].max() < 0.1
    assert (grid.heights[on_road] == 10.0).all()
    assert numbers["cells"] > 500


def test_a_hill_and_the_ground_with_no_house_stay():
    # The ground is 6 m over the street 8 m from it: a hill.
    grid, on_road, asphalt, built, away = ground(lambda r, c, a: 10.0 + a * 0.75)
    before = grid.heights.copy()
    roadside.make(grid, on_road, asphalt, built)
    assert np.abs(grid.heights - before).max() < 0.02
    # No house: the ground can go away from the street.
    grid, on_road, asphalt, built, away = ground(lambda r, c, a: 11.0 + a * 0.0)
    before = grid.heights.copy()
    roadside.make(grid, on_road, asphalt, built & False)
    far = away > 12.0
    assert np.abs(grid.heights[far] - before[far]).max() < 0.02


def test_the_cells_of_keep_do_not_change():
    grid, on_road, asphalt, built, _away = ground(lambda r, c, a: 10.9 + a * 0.0)
    keep = np.zeros(grid.heights.shape, dtype=bool)
    keep[:, 30:50] = True
    before = grid.heights.copy()
    roadside.make(grid, on_road, asphalt, built, keep)
    assert (grid.heights[keep] == before[keep]).all()
    assert (grid.heights != before).any()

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


def test_a_heap_between_the_houses_goes():
    # A hump of 1.4 m and a hollow of 1.0 m, 10 m wide, between two rows of houses, 20 m from the street.
    grid, on_road, asphalt, built, away = ground(lambda r, c, a: 10.0 + r * 0.02)
    rows, cols = np.mgrid[0:81, 0:81]
    built &= (np.abs(cols - 25) > 5) & (np.abs(cols - 55) > 5)
    flat = grid.heights.copy()
    grid.heights += (1.4 * np.maximum(1.0 - np.hypot(rows - 52, cols - 25) / 3.0, 0.0)).astype(np.float32)
    grid.heights -= (1.0 * np.maximum(1.0 - np.hypot(rows - 52, cols - 55) / 3.0, 0.0)).astype(np.float32)
    assert (grid.heights - flat).max() > 1.3 and (grid.heights - flat).min() < -0.9
    numbers = roadside.level_heaps(grid, on_road, built)
    assert numbers["cells"] > 20
    assert np.abs(grid.heights - flat).max() < 0.35
    # Near the street, the ground goes to the level of the street, and not past it.
    grid.heights[:] = 10.0
    grid.heights[44, 25] = 11.4
    grid.heights[43, 40] = 9.0
    ridge = grid.heights.copy()
    ridge[(away > 9.0)] = 8.5
    grid.heights[:] = ridge
    roadside.level_heaps(grid, on_road, built, None, asphalt)
    assert abs(grid.heights[44, 25] - 10.0) < 0.21 and abs(grid.heights[43, 40] - 10.0) < 0.21
    assert np.abs(grid.heights[(away <= 9.0)] - 10.0).max() < 0.21
    grid.heights[:] = flat
    # A heap with no house near it stays: it is a dune or a rock.
    grid.heights += (1.4 * np.maximum(1.0 - np.hypot(rows - 52, cols - 25) / 3.0, 0.0)).astype(np.float32)
    before = grid.heights.copy()
    roadside.level_heaps(grid, on_road, built & False)
    assert (grid.heights == before).all()


def test_a_wide_terrace_and_a_large_rock_stay():
    # The town has houses on a terrace that is 2 m over the street, 60 m wide.
    grid, on_road, asphalt, built, away = ground(lambda r, c, a: np.where(r > 48, 12.0, 10.0))
    before = grid.heights.copy()
    roadside.level_heaps(grid, on_road, built)
    assert np.abs(grid.heights - before).max() < 0.02
    rows, cols = np.mgrid[0:81, 0:81]
    grid.heights += (4.6 * np.maximum(1.0 - np.hypot(rows - 60, cols - 40) / 5.0, 0.0)).astype(np.float32)
    top = grid.heights[60, 40]
    roadside.level_heaps(grid, on_road, built)
    assert grid.heights[60, 40] == top


def test_the_ground_beside_the_stairs_stays():
    """PT-61: the rule of the heaps filled the hollow beside the stairs of the statue by 1.85 m, and the stairs went into the ground."""
    grid, on_road, _asphalt, built, _away = ground(lambda r, c, a: 10.0 + r * 0.02)
    grid.x0, grid.z0, grid.shape = 0.0, 0.0, grid.heights.shape
    rows, cols = np.mgrid[0:81, 0:81]
    built &= np.abs(cols - 25) > 5
    grid.heights -= (1.8 * np.maximum(1.0 - np.hypot(rows - 52, cols - 25) / 4.0, 0.0)).astype(np.float32)
    before = grid.heights.copy()
    # A flight of stairs passes the hollow at 4 m; a footway is no flight of stairs.
    points = np.array([[42.0, -104.0], [42.0, -120.0]])
    stairs = types.SimpleNamespace(type="steps", points=points)
    path = types.SimpleNamespace(type="footway", points=points)
    assert not roadside.beside_stairs(grid, [path]).any()
    keep = roadside.beside_stairs(grid, [stairs, path])
    assert keep[52, 25] and not keep[52, 60]
    roadside.level_heaps(grid, on_road, built, keep)
    assert (grid.heights[keep] == before[keep]).all()
    roadside.level_heaps(grid, on_road, built)
    assert grid.heights[52, 25] - before[52, 25] > 1.0

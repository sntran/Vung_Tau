"""Plan 0036, step 3 (R10): no step of the ground on a road."""

from types import SimpleNamespace

import numpy as np

from geodata import road_steps, terrain


def road(points, width=7.0, kind="secondary"):
    return SimpleNamespace(points=np.array(points, dtype=float), width=width, type=kind, id="1", name="")


def grid_of(heights):
    return terrain.Grid(-100.0, -100.0, 2.0, np.asarray(heights, dtype=np.float32))


def flat_with_a_step(step):
    """Two ways side by side, the north one higher: the scooter goes from one to the other."""
    z = -100.0 + np.arange(101) * 2.0
    heights = np.where(z[:, None] < 0.0, 5.0 + step, 5.0) * np.ones((101, 101))
    ways = [road([(-90, 4), (90, 4)]), road([(-90, -4), (90, -4)]), road([(0, -60), (0, 60)])]
    return grid_of(heights), ways


def worst(grid, roads):
    values = road_steps.steps(grid, roads)[1]
    return float(values.max()) if len(values) else 0.0


def test_the_step_between_two_ways_goes_away():
    grid, roads = flat_with_a_step(0.8)
    assert worst(grid, roads) > 0.3
    numbers = road_steps.make(grid, roads, log=lambda _text: None)
    assert numbers["steps"] > 0
    assert worst(grid, roads) <= 0.2


def test_the_ground_away_from_the_place_stays():
    grid, roads = flat_with_a_step(0.8)
    before = grid.heights.copy()
    road_steps.make(grid, roads[2:], log=lambda _text: None)
    x = -100.0 + np.arange(101) * 2.0
    far = np.abs(x)[None, :] > 3.5 + 2.0 * grid.step
    assert np.array_equal(grid.heights[np.broadcast_to(far, grid.shape)], before[np.broadcast_to(far, grid.shape)])
    ends = np.abs(x) > road_steps.FLAT["reach"] + 2.0 * grid.step + 8.0
    assert np.allclose(grid.heights[ends], before[ends])


def test_a_steep_road_stays_steep():
    x = np.arange(101) * 2.0
    grid = grid_of(np.ones((101, 1)) * (x * 0.17)[None, :])
    before = grid.heights.copy()
    roads = [road([(-90, 0), (90, 0)])]
    road_steps.make(grid, roads, log=lambda _text: None)
    assert np.allclose(grid.heights, before)


def test_the_kept_cells_stay():
    grid, roads = flat_with_a_step(0.8)
    before = grid.heights.copy()
    road_steps.make(grid, roads, keep=np.ones(grid.shape, dtype=bool), log=lambda _text: None)
    assert np.array_equal(grid.heights, before)


def test_a_smooth_road_has_no_step():
    grid = grid_of(np.full((101, 101), 5.0))
    assert road_steps.make(grid, [road([(-90, 0), (90, 0)])], log=lambda _text: None)["steps"] == 0

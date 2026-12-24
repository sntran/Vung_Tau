"""Report 0009, D-0009-29: no ground is over the asphalt of the streets of the traffic."""

import json
import types
from pathlib import Path

import numpy as np
import pytest
from PIL import Image

from geodata import road_ground, terrain

BUILD = Path(__file__).resolve().parents[3] / "data" / "geo" / "build"


def _road(number, points, heights, width=6.0, kind="residential", sidewalk=""):
    return types.SimpleNamespace(id=number, type=kind, width=width, sidewalk=sidewalk, bridge=False, tunnel=False,
                                 points=np.array(points, dtype=float), heights=heights)


def _junction():
    """A street that goes up to the east, and a side road that is flat along
    its way: the slope of the street is the slope across the side road."""
    grid = terrain.Grid(-64.0, -64.0, 2.0, np.zeros((65, 65), dtype=np.float32))
    x = grid.x0 + np.arange(65) * 2.0
    grid.heights[:] = 0.08 * x[None, :]
    street = _road(1, [[-60.0, 0.0], [60.0, 0.0]], [-4.8, 4.8])
    side = _road(2, [[1.0, 0.0], [1.0, 40.0]], [0.08, 0.08])
    return grid, [street, side]


def test_the_ground_goes_under_the_asphalt_of_a_junction():
    grid, roads = _junction()
    before = grid.heights.copy()
    points = road_ground.street_points(roads, {1})
    # The side road is flat across, and the ground at its high edge is 0.24 m over its line.
    assert road_ground.over(grid.heights, grid, points, 1).max() == pytest.approx(0.2, abs=0.03)
    numbers, coarse = road_ground.clear_streets(grid, roads, {1}, 32)
    assert numbers["before"][1][0] > 100 and numbers["after"] == {1: [0, 0.0], 2: [0, 0.0], 4: [0, 0.0]}
    assert (grid.heights <= before + 1e-6).all()
    # Only the ground at the junction changes, and not deeper than it must be.
    rows, cols = np.nonzero(before - grid.heights > 0.005)
    x, z = grid.x0 + cols * 2.0, grid.z0 + rows * 2.0
    assert (np.abs(x - 1.0) <= 5.0).all() and (z <= 2.0).all() and (z >= -(3.0 + road_ground.JUNCTION_M + 6.0)).all()
    assert (before - grid.heights).max() < 0.35
    # The coarse grids: the list gives the same heights as the correction.
    for stride in (2, 4):
        heights = grid.heights.copy()
        for name, samples in coarse[str(stride)].items():
            cx, cz = (int(v) for v in name.split("_"))
            for col, row, amount in samples:
                r, c = row + (cz + 1) * 32, col + (cx + 1) * 32
                heights[r, c] = min(heights[r, c], grid.heights[r, c] - amount / 100.0)
        assert road_ground.over(heights, grid, points, stride).max() <= 0.0


def test_a_ground_that_is_right_does_not_change():
    grid, roads = _junction()
    before = grid.heights.copy()
    numbers, coarse = road_ground.clear_streets(grid, roads[:1], {1}, 32)
    assert numbers["samples"] == 0 and (grid.heights == before).all()
    assert coarse == {"2": {}, "4": {}}


def test_a_point_at_the_edge_of_a_road_takes_the_road_under_it():
    """roads.json has its points to 1 cm: the edge of the side road can be on
    the one or on the other side of a point."""
    street = _road(1, [[-60.0, 0.0], [60.0, 0.0]], [0.0, 0.0])
    side = _road(2, [[1.0, 0.0], [1.0, 40.0]], [0.5, 0.5])
    for edge, height in ((0.0, 0.5), (road_ground.ROUND_M, 0.0)):
        x, z, top = road_ground.street_points([street, side], {1}, edge=edge)
        at = (x == 4.0) & (z == -2.0)
        assert top[at] == pytest.approx([height + road_ground.ROAD_LIFT_M])
        assert top[(x == 3.75) & (z == -2.0)] == pytest.approx([0.5 + road_ground.ROAD_LIFT_M])
    # Past the edge of the only road there: 5.99 m is the edge of the street.
    street.width = 11.98
    assert not (road_ground.street_points([street], {1})[1] == 6.0).any()
    assert (road_ground.street_points([street], {1}, edge=road_ground.ROUND_M)[1] == 6.0).any()


def test_a_short_part_of_a_road_at_a_turn_has_its_asphalt():
    """The roundabout Lam Sơn, as it was built: a part of 0.4 m at a turn, with
    the asphalt 2.6 m to 4.6 m from the line. The game draws two triangles there."""
    line = np.array([[19.33, 5.27, -875.38], [21.99, 5.26, -875.42], [22.41, 5.26, -875.57]])
    keys, values = road_ground.asphalt_tops([(line, 2.6, 4.6)], 0.5)
    tops = {(i * 0.5, j * 0.5): value for (i, j), value in zip(keys.tolist(), values)}
    for place in ((20.0, -872.0), (22.5, -872.0), (23.0, -871.5), (23.5, -871.5)):
        assert tops[place] == pytest.approx(5.26 + road_ground.ROAD_LIFT_M, abs=0.02)
    assert (24.5, -871.5) not in tops and (22.5, -873.5) not in tops


def test_no_ground_is_over_the_asphalt_of_the_built_streets():
    """The built data: the heights of the chunks, the roads, and the samples of
    the coarse grids, as the game reads them."""
    world = json.loads((BUILD / "world.json").read_text(encoding="utf-8"))
    per = int(world["chunk_size"] / world["grid"])
    keys = [(c["x"], c["z"]) for c in world["chunks"]]
    x0, z0 = min(k[0] for k in keys), min(k[1] for k in keys)
    shape = ((max(k[1] for k in keys) - z0 + 1) * per + 1, (max(k[0] for k in keys) - x0 + 1) * per + 1)
    grid = terrain.Grid(x0 * float(world["chunk_size"]), z0 * float(world["chunk_size"]), float(world["grid"]),
                        np.zeros(shape, dtype=np.float32))
    place = {k: (slice((k[1] - z0) * per, (k[1] - z0 + 1) * per + 1), slice((k[0] - x0) * per, (k[0] - x0 + 1) * per + 1))
             for k in keys}
    for k in keys:
        image = np.asarray(Image.open(BUILD / "height" / f"{k[0]}_{k[1]}.png")).astype(np.float64)
        grid.heights[place[k]] = image * world["height"]["step"] + world["height"]["offset"]
    roads = []
    for r in json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))["roads"]:
        p = np.array(r["points"], dtype=float).reshape(-1, 3)
        roads.append(types.SimpleNamespace(id=r["id"], type=r["type"], width=r["width"], sidewalk=r["sidewalk"],
                                           bridge=r.get("bridge", False), tunnel=r.get("tunnel", False),
                                           points=np.column_stack([p[:, 0], -p[:, 2]]), heights=p[:, 1].tolist()))
    ways = {e["road"] for e in json.loads((BUILD / "routes.json").read_text(encoding="utf-8"))["edges"]}
    points = road_ground.street_points(roads, ways, 0.5)
    assert len(points[0]) > 1_000_000
    coarse_path = BUILD / "ground_coarse.json"
    coarse = json.loads(coarse_path.read_text(encoding="utf-8"))["strides"] if coarse_path.exists() else {}
    for stride in road_ground.STRIDES:
        heights = grid.heights.copy()
        for name, samples in coarse.get(str(stride), {}).items():
            cx, cz = (int(v) for v in name.split("_"))
            part = heights[place[(cx, cz)]]
            for col, row, amount in samples:
                part[row, col] = grid.heights[place[(cx, cz)]][row, col] - amount / 100.0
        value = road_ground.over(heights, grid, points, stride)
        worst = int(np.argmax(value))
        assert int((value > 0.0).sum()) == 0, (
            f"grid of {stride * grid.step:.0f} m: the ground is over the asphalt at {(value > 0.0).sum()} points, at most "
            f"{value[worst]:.2f} m at ({points[0][worst]:.0f}, {points[1][worst]:.0f})")


def test_a_way_for_people_that_crosses_a_street_does_not_stop_its_sidewalk():
    """Report 0035, audit 5: the sidewalks of Lê Lợi had a gap at a footway of the map."""
    street = _road(1, [[-30.0, 0.0], [30.0, 0.0]], [0.0, 0.0], width=14.0, sidewalk="both")
    points, heights = [[0.0, -20.0], [0.0, 20.0]], [0.0, 0.0]
    assert road_ground.junction_bands([street, _road(2, points, heights, width=3.0, kind="footway")]) == []
    assert len(road_ground.junction_bands([street, _road(2, points, heights, width=3.0)])) == 2


def test_the_whole_town_in_tiles_is_the_same_as_in_one_step(monkeypatch):
    """Plan 0036, R10: clear_town() does the work of clear_streets() for all the roads, in tiles."""
    monkeypatch.setattr(road_ground, "TILE_M", 32.0)
    grid, roads = _junction()
    whole, _ = _junction()
    numbers = road_ground.clear_town(grid, roads)
    road_ground.clear_streets(whole, roads, {1, 2}, 32)
    assert numbers["before"] > 100 and numbers["after"] == 0
    points = road_ground.street_points(roads, {1, 2})
    assert road_ground.over(grid.heights, grid, points, 1).max() <= 0.0
    # At the edge of a tile the shares of the samples are not the same, but no sample goes much lower.
    assert np.abs(grid.heights - whole.heights).max() < 0.15


def test_the_parts_of_a_road_in_a_box():
    points = [[x, 0.0] for x in range(-50, 51, 10)]
    line = _road(1, points, [float(x) for x, _y in points])
    parts = road_ground._parts_in(line, (-12.0, -5.0, 12.0, 5.0))
    assert [p[0] for p in parts[0].points] == [-30.0, -20.0, -10.0, 0.0, 10.0, 20.0, 30.0]
    assert parts[0].heights == [-30.0, -20.0, -10.0, 0.0, 10.0, 20.0, 30.0]
    assert road_ground._parts_in(line, (-12.0, 5.0, 12.0, 9.0)) == []

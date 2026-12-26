"""Plan 0036, step 3 (R10): the paved ground in front of the houses."""

import json

import numpy as np
import shapely

from geodata import fronts, paving, town


def record(x0, z0, x1, z1):
    """A box in the game (x, z), its walls as in the files of the town."""
    outline = town.game_ring(shapely.box(x0, -z1, x1, -z0)) if hasattr(town, "game_ring") else \
        [x0, z1, x1, z1, x1, z0, x0, z0]
    return ["b", 0.0, 8.0, 0, "#FFFFFF", "#FFFFFF", outline, [0.0] * 4]


def street(z, width=8.0, **more):
    return {"id": "1", "type": "residential", "name": "A", "width": width, "hem": False, "points": [[-100, 0, z], [200, 0, z]], **more}


def paved(records, roads):
    walls = fronts.Walls(records)
    return list(paving.strips(walls, fronts.fronts_of(walls, fronts.Roads(roads))))


def test_the_ground_from_the_wall_to_the_street_is_paved():
    shapes = paved([record(50, 40, 60, 60)], [street(80)])
    picture = paving.picture(shapes, 0, 0)
    assert picture[70, 55] == 255          # Between the wall (z 60) and the street (z 76).
    assert picture[60, 55] == 255          # At the wall.
    assert picture[50, 30] == 0            # Beside the house.
    assert picture[30, 55] == 0            # Behind the house.


def test_a_hem_and_its_sides():
    shapes = paving.beside_hem([street(80, width=2.0, hem=True), street(120)])
    picture = paving.picture(shapes, 0, 0)
    assert picture[80, 100] == 255 and picture[81, 100] > 200
    assert picture[84, 100] == 0
    assert picture[120, 100] == 0


def test_the_file_of_a_chunk():
    files = {"0_0.json": {}, "3_3.json": {"paved": "old"}, "tall.json": {}}
    numbers = paving.add(files, paved([record(50, 40, 60, 60)], [street(80)]))
    assert list(files["3_3.json"]) == [] and list(files["tall.json"]) == []
    values = paving.decoded(files["0_0.json"]["paved"])
    assert values.shape == (paving.CHUNK_M, paving.CHUNK_M) and values[70, 55] == 255
    assert numbers["chunks"] == 1 and numbers["hectares"] >= 0.0
    json.dumps(files)


def test_a_narrow_gap_between_two_houses_is_paved():
    files = {"0_0.json": {}}
    houses = [record(50, 40, 60, 60), record(63, 40, 73, 60)]
    paving.add(files, paved(houses, [street(80)]))
    assert paving.decoded(files["0_0.json"]["paved"])[70, 61] > 200
    assert np.all(paving.decoded(files["0_0.json"]["paved"])[70, 90:] == 0)


def test_the_median_of_a_street_with_two_carriageways_is_grass():
    ways = [street(80, oneway=True), street(94, oneway=True), {**street(0), "points": [[100, 0, 40], [100, 0, 140]]}, street(150, oneway=True, name="B")]
    files = {"0_0.json": {}}
    numbers = paving.add(files, paved([record(50, 40, 60, 60)], ways), paving.medians(ways))
    green = paving.decoded(files["0_0.json"]["green"])
    assert green[87, 50] == 255                          # Between the asphalt (z 84) and the other asphalt (z 90).
    assert green[80, 50] == 0 and green[94, 50] == 0     # On the asphalt.
    assert green[87, 100] == 0                           # The street across the median.
    assert not green[100:].any()                         # A street with one carriageway has none.
    assert numbers["green_hectares"] >= 0.0


def test_a_small_piece_of_soil_with_paved_ground_around_it_is_paved():
    ring = [shapely.box(40, 40, 60, 42), shapely.box(40, 52, 60, 54), shapely.box(40, 40, 42, 54)]
    way = {**street(0), "points": [[62, 0, 0], [62, 0, 100]]}
    for streets, soil in (([], True), (paving.surfaces([way]), False)):
        files = {"0_0.json": {}}
        paving.add(files, ring, (), streets)
        assert (paving.decoded(files["0_0.json"]["paved"])[47, 50] == 0) == soil
    large = [shapely.box(40, 40, 100, 42), shapely.box(40, 98, 100, 100), shapely.box(40, 40, 42, 100), shapely.box(98, 40, 100, 100)]
    files = {"0_0.json": {}}
    paving.add(files, large)
    assert paving.decoded(files["0_0.json"]["paved"])[70, 70] == 0


def test_the_ground_changes_from_house_to_house():
    """Plan 0037, R7: each lot has its own look, and the direction of its front."""
    houses = [record(50, 40, 54, 60), record(54, 40, 58, 60), record(58, 40, 62, 60)]
    walls = fronts.Walls(houses)
    shapes, values = paving.yards(walls, fronts.fronts_of(walls, fronts.Roads([street(80)])), fronts.lots_of)
    assert len(shapes) == 3 and len({int(v[0]) for v in values}) == 3
    assert values[:, 0].min() >= 1 and all(min(int(v[1]), 255 - int(v[1])) <= 1 for v in values)
    picture = paving.yard_picture(shapes, values, 0, 0)
    assert picture.shape == (paving.CHUNK_M, paving.CHUNK_M, 2)
    looks = [int(picture[70, x, 0]) for x in (52, 56, 60)]
    assert sorted(looks) == sorted(int(v[0]) for v in values)
    # The ground beside a house has its look too, and the ground far from it has none.
    assert picture[70, 65, 0] == picture[70, 60, 0] and picture[70, 90, 0] == 0
    files = {"0_0.json": {}}
    paving.add(files, list(shapes), of_houses=(shapes, values))
    assert np.array_equal(paving.decoded_yards(files["0_0.json"]["yards"]), picture)

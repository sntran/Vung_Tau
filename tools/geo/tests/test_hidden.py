"""Tests of tools/geo/geodata/hidden.py (plan 0037, R1)."""

import numpy as np

from geodata import hidden


EYE = (384.0, 384.0)


def yard(gap=0.0):
    """Flat ground of 3 x 3 chunks. The eye is in the middle, in a yard of 60 m with houses of 12 m on its four sides;
    "gap" is an opening in the houses on the right side (x)."""
    heights = hidden.Heights(np.full((384, 384), 5.0), 0.0, 0.0)
    a, b, c, d = 330.0, 354.0, 414.0, 438.0
    for ring in ([(a, a), (d, a), (d, b), (a, b)], [(a, c), (d, c), (d, d), (a, d)], [(a, a), (b, a), (b, d), (a, d)],
                 [(c, a), (d, a), (d, 384 - gap / 2), (c, 384 - gap / 2)], [(c, 384 + gap / 2), (d, 384 + gap / 2), (d, d), (c, d)]):
        heights.add_house(ring, 17.0)
    return heights


def see(heights):
    chunks, patches = hidden.look(heights, np.array([EYE]), np.zeros(1, dtype=int), 1, 3, 3)
    return chunks[0].reshape(3, 3), patches[0].reshape(hidden.REACH * 2 + 1, -1)


def test_the_houses_hide_the_ground_behind_them():
    chunks, patches = see(yard())
    assert chunks[1, 1] and chunks.sum() == 1, "only the chunk of the yard"
    middle = hidden.REACH
    assert patches[middle, middle], "the patch of the eye"
    assert not patches[middle, middle + 3], "a patch behind the houses"


def test_a_gap_and_a_high_house_show():
    chunks, patches = see(yard(gap=8.0))
    assert chunks[1, 2] and not chunks[1, 0], "a gap of 8 m between two houses shows the chunk behind them"
    assert patches[hidden.REACH, hidden.REACH + 2]
    heights = yard()
    heights.add_house([(100, 370), (130, 370), (130, 400), (100, 400)], 120.0)
    chunks, _ = see(heights)
    assert chunks[1, 0] and not chunks[1, 2], "a tower shows over the houses"


def test_a_corner_of_a_street_has_an_eye():
    """A cell on Trương Công Định had no table: each sample point was in a house."""
    house = np.ones((32, 32), dtype=bool)
    house[0:2, 14:16] = False
    rows, columns = hidden.free_points(house, 6)
    assert len(rows) >= 1 and not house[rows, columns].any()
    # On free ground, one point in the middle of each full block.
    rows, columns = hidden.free_points(np.zeros((12, 12), dtype=bool), 6)
    assert sorted(zip(rows.tolist(), columns.tolist())) == [(3, 3), (3, 9), (9, 3), (9, 9)]

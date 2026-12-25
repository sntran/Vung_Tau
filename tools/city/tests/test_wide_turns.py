"""The ways of the wide vehicles (plan 0037, R15): tools/city/wide_turns.py."""

import base64
import json
import sys
from pathlib import Path

import numpy as np
import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import wide_turns as wide  # noqa: E402

KINDS = json.loads((wide.ROOT / "data" / "traffic.json").read_text(encoding="utf-8"))["wide"]


def lane(points, half, hem=False, oneway=False):
    return wide.Lane({"points": [[x, 0.0, z] for x, z in points], "half": half, "hem": hem, "oneway": oneway})


def test_a_car_goes_only_on_a_street_where_it_fits():
    car, van, truck, three = (KINDS[k] for k in ("car", "van", "truck", "three"))
    # The half of one lane: a road of 7 m, one of 5 m, one of 4 m, and a hẻm of 3 m.
    assert wide.may_use({"half": 1.75, "hem": False, "oneway": False}, van)
    assert wide.may_use({"half": 1.25, "hem": False, "oneway": False}, car)
    assert not wide.may_use({"half": 1.25, "hem": False, "oneway": False}, van)
    assert not wide.may_use({"half": 1.0, "hem": False, "oneway": False}, car)
    assert not wide.may_use({"half": 2.0, "hem": True, "oneway": False}, car)
    assert not wide.may_use({"half": 0.75, "hem": True, "oneway": False}, truck)
    assert wide.may_use({"half": 0.75, "hem": True, "oneway": False}, three)


def test_a_turn_of_a_car_stays_on_the_road():
    """A corner of two streets of 7 m: the box is on the road in each step, and does not turn too fast."""
    one = lane([(0.0, 1.75), (60.0, 1.75)], 1.75)
    # Then to the right (z to the south): the lane on the west side of the other street.
    two = lane([(61.75 - 3.5 + 0.0, 3.5), (58.25, 60.0)], 1.75)
    back_one = lane([(60.0, -1.75), (0.0, -1.75)], 1.75)
    back_two = lane([(61.75, 60.0), (61.75, 0.0)], 1.75)
    lanes = [one, two, back_one, back_two]
    roads = wide.Roads(lanes, np.zeros((0, 2)))
    car = KINDS["car"]
    turn = wide.turn_of(one, two, car, (0.0, 0.0), roads, 0)
    assert turn is not None
    corners, headings = wide.boxes(wide.turn_line(one, two, turn, (0.0, 0.0)), car)
    area = roads.area(("node", 0), None)
    assert roads.holds(area, corners)
    assert wide.bends(headings, car["radius"])
    assert abs(headings[-1] - headings[0]) == pytest.approx(np.pi / 2, abs=0.15)


def test_a_house_at_the_corner_stops_the_turn():
    one = lane([(0.0, 1.25), (40.0, 1.25)], 1.25)
    two = lane([(38.75, 2.5), (38.75, 40.0)], 1.25)
    van = KINDS["van"]
    free = wide.Roads([one, two, lane([(40.0, -1.25), (0.0, -1.25)], 1.25)], np.zeros((0, 2)))
    house = wide.Roads([one, two, lane([(40.0, -1.25), (0.0, -1.25)], 1.25)], np.array([[36.5, 2.4], [38.0, 1.0]]))
    assert wide.turn_of(one, two, van, (0.0, 0.0), house, 0) is None
    assert free.corners is None


def test_only_lanes_with_a_way_for_ever_stay():
    lanes = [lane([(0, 0), (800, 0)], 2.0), lane([(800, 0), (800, 800)], 2.0), lane([(800, 800), (0, 0)], 2.0),
             lane([(0, 0), (0, 9000)], 2.0)]
    used = {0: 0.0, 1: 0.0, 2: 0.0, 3: 0.0}
    turns = {(0, 1): (), (1, 2): (), (2, 0): (), (2, 3): ()}
    # Lane 3 is a long dead end: a vehicle would stand there.
    assert wide.for_ever(used, turns, lanes) == {0, 1, 2}


def numbers(text, kind):
    return np.frombuffer(base64.b64decode(text), dtype="<" + kind)


@pytest.mark.parametrize("name", list(KINDS))
def test_the_ways_of_the_town_go_on_for_ever(name):
    """Each lane of the file has a turn to another lane of the file, and the main streets have cars."""
    data = json.loads((wide.BUILD / wide.OUT).read_text(encoding="utf-8"))["classes"][name]
    lanes = set(numbers(data["lanes"], "i4").tolist())
    start, to = numbers(data["from"], "i4"), numbers(data["to"], "i4")
    assert len(lanes) > 1000
    assert set(start.tolist()) == lanes and set(to.tolist()) <= lanes
    assert len(numbers(data["offsets"], "i1")) == len(lanes)
    assert len(numbers(data["turns"], "i1")) == 5 * len(start)
    graph = wide.routes.unpacked(json.loads((wide.BUILD / "routes.json").read_text(encoding="utf-8")))
    assert max(lanes) < len(graph["edges"])
    for i in lanes:
        assert wide.may_use(graph["edges"][i], KINDS[name])

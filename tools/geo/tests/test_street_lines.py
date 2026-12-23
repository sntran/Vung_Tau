"""The streets of 2019 that are not as in the map (plan 0032, Q9 to Q14):
geodata/street_lines.py, geodata/narrow_walks.py, and the asphalt from curb to
curb of geodata/roads.py."""

import json
import sys
from pathlib import Path

import numpy as np
import pytest
import shapely

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools" / "geo"))

from geodata import narrow_walks, roads, routes, street_lines  # noqa: E402
from geodata.osm import Way  # noqa: E402

TABLE = json.loads((ROOT / "data" / "geo" / "road_widths.json").read_text(encoding="utf-8"))
CONFIG = json.loads((ROOT / "data" / "geo" / "street_lines.json").read_text(encoding="utf-8"))


def _road(way, points, refs, width=10.0, sidewalk="both", name="A"):
    line = np.array(points, dtype=float)
    road = roads.Road(id=way, type="secondary", name=name, width=width, width_source="table", surface="", hem=False,
                      sidewalk=sidewalk, oneway=False, lanes=0, bridge=False, tunnel=False, refs=list(refs),
                      points=line, node_points=line.copy())
    road.points = roads.densify(line, 2.0)
    return road


def _town():
    """A street of 200 m to the east (node 5 at its middle), a side road of 100 m to the north from node 5."""
    street = _road(1, [(0, 0), (100, 0), (200, 0)], [4, 5, 6])
    side = _road(2, [(100, 0), (100, 100)], [5, 7])
    return [street, side]


def _apply(town, right_m, **more):
    move = {"name": "A", "ways": [1], "right_m": right_m, "reason": "a test"} | more
    return street_lines.apply(town, {"blend_m": 24.0, "moves": [move]})


def test_a_positive_move_goes_to_the_right_of_the_way():
    street, side = _town()
    record = _apply([street, side], [[0, 0], [40, 3], [160, 3], [200, 0]])[0]
    assert record["most_m"] == 3.0
    # The way goes to the east, so its right is the south (map y less than 0).
    middle = street.points[np.abs(street.points[:, 0] - 100.0) < 0.1]
    assert np.allclose(middle, [[100.0, -3.0]])
    assert np.allclose(street.points[[0, -1]], [[0, 0], [200, 0]])
    # A smooth step: no kink of more than 0.12 m for each meter.
    slope = np.abs(np.diff(street.points[:, 1]) / np.diff(street.points[:, 0]))
    assert slope.max() < 0.12


def test_a_road_that_meets_the_street_goes_with_its_node_and_comes_back():
    street, side = _town()
    before = side.points.copy()
    _apply([street, side], [[0, 0], [40, 3], [160, 3], [200, 0]])
    assert np.allclose(side.points[0], [100.0, -3.0]) and np.allclose(side.node_points[0], [100.0, -3.0])
    assert np.allclose(street.node_points[1], side.node_points[0])
    far = before[:, 1] >= 24.0
    assert np.allclose(side.points[far], before[far])
    assert np.all(np.diff(side.points[:, 1]) > 0.0)


def test_a_way_against_the_chain_moves_to_the_same_side():
    first = _road(1, [(0, 0), (100, 0)], [4, 5])
    second = _road(2, [(200, 0), (100, 0)], [6, 5])
    street_lines.apply([first, second], {"blend_m": 24.0, "moves": [
        {"name": "A", "ways": [1, 2], "right_m": [[0, 0], [40, 2], [160, 2], [200, 0]], "reason": "a test"}]})
    assert np.allclose(first.points[-1], [100.0, -2.0]) and np.allclose(second.points[-1], [100.0, -2.0])
    assert np.allclose(second.points[0], [200.0, 0.0])


def test_a_new_line_takes_the_place_of_the_old_one():
    street, side = _town()
    street_lines.apply([street, side], {"blend_m": 24.0, "moves": [
        {"name": "A", "ways": [1], "line": [[0, 0], [100, 4], [200, 0]], "reason": "a test"}]})
    # The line of the configuration is in game x, z: z 4 is map y -4.
    assert np.allclose(side.points[0], [100.0, -4.0], atol=0.1)


def test_ways_of_2019_takes_out_changes_and_cuts():
    ways = [Way(1, {"highway": "secondary"}, [1, 2], [(0, 0), (1, 0)]),
            Way(2, {"highway": "residential", "oneway": "yes", "name": "B"}, [2, 3], [(1, 0), (2, 0)]),
            Way(3, {"highway": "residential"}, [3, 4, 5], [(2, 0), (3, 0), (4, 0)])]
    result = street_lines.ways_of_2019(ways, {
        "gone": [{"ways": [1], "reason": "r"}],
        "tags": [{"way": 2, "tags": {"oneway": None, "lanes": "2"}, "reason": "r"}],
        "splits": [{"way": 3, "node": 4, "new_id": -30, "reason": "r"}]})
    assert [w.id for w in result] == [2, 3, -30]
    assert result[0].tags == {"highway": "residential", "name": "B", "lanes": "2"}
    assert ways[1].tags["oneway"] == "yes"  # the given ways stay
    assert [w.refs for w in result[1:]] == [[3, 4], [4, 5]]


@pytest.mark.parametrize("config", [
    {"gone": [{"ways": [1]}]},
    {"gone": [{"ways": [99], "reason": "r"}]},
    {"splits": [{"way": 1, "node": 1, "new_id": -1, "reason": "r"}]}])
def test_a_wrong_entry_stops_the_build(config):
    with pytest.raises(ValueError):
        street_lines.ways_of_2019([Way(1, {}, [1, 2], [(0, 0), (1, 0)])], config)


def test_the_asphalt_of_a_street_of_the_traffic_is_from_curb_to_curb():
    street = _road(1, [(0, 0), (100, 0)], [1, 2], width=10.0)
    one_way = _road(2, [(0, 0), (100, 0)], [1, 2], width=7.0, sidewalk="right")
    alley = _road(3, [(0, 0), (100, 0)], [1, 2], width=5.0)
    drawn = _road(4, [(0, 0), (100, 0)], [1, 2], width=12.0)
    other = _road(5, [(0, 0), (100, 0)], [1, 2], width=10.0)
    roads.curb_to_curb([street, one_way, alley, drawn, other], {1, 2, 3, 4}, {"drawn_asphalt": [4]})
    assert [(r.width, r.asphalt) for r in (street, one_way, alley, drawn, other)] == [
        (14.0, 10.0), (9.0, 7.0), (5.0, 0.0), (12.0, 8.0), (10.0, 0.0)]


def test_the_lane_of_a_one_way_street_is_in_the_middle_of_its_asphalt():
    street = _road(1, [(0, 0), (100, 0)], [1, 2], width=9.0, sidewalk="right")
    street.asphalt = 7.0
    # The sidewalk is on the right (south, map y less than 0): the asphalt goes from y -2.5 to 4.5.
    assert roads.asphalt_side(street) == -1.0
    config = json.loads((ROOT / "data" / "geo" / "routes.json").read_text(encoding="utf-8"))
    street.oneway, street.name, street.type = True, "Ba Cu", "secondary"
    record = routes.make(config, [street])
    assert record["edges"]
    assert all(abs(z + 1.0) < 0.05 for edge in record["edges"] for _x, _h, z in edge["points"])


def test_the_sidewalk_is_narrower_at_a_building_and_the_asphalt_is_not():
    street = _road(1, [(0, 0), (100, 0)], [1, 2], width=14.0)
    street.asphalt = 10.0
    # The left (north) curb is at y 5: this front leaves 1.1 m from x 40 to x 60, and that one leaves 0.3 m.
    walls = [shapely.box(40, 6.1, 60, 20), shapely.box(20, -20, 30, -5.3)]
    places = narrow_walks.make([street], walls)
    assert street.width == 14.0 and street.asphalt == 10.0
    assert [(p["side"], p["width_m"]) for p in places] == [("left", 1.0), ("right", 0.25)]
    assert places[0]["from_m"] <= 38.5 and places[0]["to_m"] >= 61.5
    assert places[0]["to_m"] - places[0]["from_m"] < 26.0
    assert narrow_walks.width_at(street, "left", 50.0) == 1.0
    assert narrow_walks.width_at(street, "right", 50.0) == 2.0


def test_the_configuration_has_the_decisions():
    """Plan 0032, Q9 to Q13: the ways, the sides, and the widths."""
    moves = {m["name"]: m for m in CONFIG["moves"]}
    assert max(v for _s, v in moves["Ba Cu"]["right_m"]) == 3 and min(v for _s, v in moves["Ba Cu"]["right_m"]) == -3
    assert min(v for _s, v in moves["Trần Phú"]["right_m"]) == -3.5 and moves["Trần Phú"]["right_m"][-1] == [3000, 0]
    assert min(v for _s, v in moves["Trương Công Định"]["right_m"]) == -4
    assert max(v for _s, v in moves["Lê Lai"]["right_m"]) == 1.5
    gone = {i for entry in CONFIG["gone"] for i in entry["ways"]}
    assert {791795078, 791795079, 1237680774, 1237680778} <= gone
    asphalt = {name: roads.asphalt_of({"name": name}, "secondary", TABLE) for name in ("Ba Cu", "Trần Phú", "Trương Công Định")}
    assert asphalt == {"Ba Cu": 12.0, "Trần Phú": 12.0, "Trương Công Định": 12.0}
    assert roads.asphalt_of({"name": "Trương Công Định"}, "secondary", TABLE, 270018695) == 15.0
    lai = {"name": "Lê Lai"}
    assert roads.asphalt_of(lai, "tertiary", TABLE, 953253566) == 6.0
    assert roads.asphalt_of(lai, "tertiary", TABLE, CONFIG["splits"][0]["new_id"]) == 8.0


def _crossing(oneway=False, part_name="B", to_south="A", length=12.0):
    """The street A with two carriageways, "length" m from each other, and a part of the street B between them."""
    east = _road(1, [(0, 0), (100, 0), (200, 0)], [1, 2, 3], name="A")
    west = _road(2, [(200, length), (100, length), (0, length)], [4, 5, 6], name=to_south)
    east.oneway = west.oneway = True
    east.sidewalk = west.sidewalk = "right"
    part = _road(3, [(100, 0), (100, length)], [2, 5], width=16.0, name=part_name)
    part.oneway = oneway
    return [east, west, part]


def test_a_short_part_of_a_street_between_two_carriageways_has_no_sidewalk():
    """Report 0035, audit 5: two pieces of sidewalk were in the median at Trương Công Định and Quang Trung."""
    town = _crossing()
    assert [r.id for r in roads.no_sidewalk_between_carriageways(town)] == [3]
    # The asphalt stays 12 m wide, and the carriageways keep their sidewalks.
    assert (town[2].sidewalk, town[2].width) == ("", 12.0)
    assert [r.sidewalk for r in town[:2]] == ["right", "right"]


@pytest.mark.parametrize("town", [
    _crossing(length=60.0),        # not a short part
    _crossing(to_south="C"),       # two streets, and not two carriageways of one
    _crossing(part_name="A"),      # the same street goes on
])
def test_another_part_of_a_street_keeps_its_sidewalk(town):
    assert roads.no_sidewalk_between_carriageways(town) == []
    assert town[2].sidewalk == "both"


def test_two_carriageways_in_the_same_direction_are_the_two_sides_of_a_roundabout():
    town = _crossing()
    town[1].oneway_reverse = True
    assert roads.no_sidewalk_between_carriageways(town) == []

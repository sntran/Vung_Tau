"""Plan 0037, R10: a tree does not stand in the middle of a sidewalk."""

import json

from shapely.geometry import LineString

from geodata import trees
from geodata.config import BUILD, ROOT
from geodata.road_ground import NOT_ASPHALT

# A street of 12 m from west to east, with a sidewalk of 2 m on each side: the curbs are at y = 4 and y = -4 on the map.
STREET = [(LineString([(0, 0), (100, 0)]), 12.0, "both")]


def _record(*rows):
    return {"types": {"shade": [list(row) for row in rows]}}


def test_a_tree_in_the_middle_goes_to_the_curb():
    record = _record([50.0, 1.0, -5.0], [20.0, 1.0, 5.2, 0.9])
    assert trees.to_curb(record, STREET, {}) == 2
    assert record["types"]["shade"] == [[50.0, 1.0, -4.45], [20.0, 1.0, 4.45, 0.9]]
    # A second call moves none.
    assert trees.to_curb(record, STREET, {}) == 0


def test_a_thick_trunk_stands_farther_from_the_curb():
    record = _record([50.0, 1.0, -5.0])
    trees.to_curb(record, STREET, {"shade": 0.5})
    assert record["types"]["shade"][0][2] == -4.65


def test_the_other_trees_stay():
    rows = [[50.0, 1.0, -4.4], [50.0, 1.0, -5.8], [50.0, 1.0, -9.0], [50.0, 1.0, 0.0]]
    record = _record(*rows)
    assert trees.to_curb(record, STREET, {}) == 0
    assert record["types"]["shade"] == rows


def test_a_side_with_no_sidewalk_and_another_street_stay():
    left = [(STREET[0][0], 12.0, "left")]
    record = _record([50.0, 1.0, 5.0])
    assert trees.to_curb(record, left, {}) == 0
    cross = STREET + [(LineString([(50, 0), (50, 80)]), 8.0, "both")]
    record = _record([51.0, 1.0, -5.0])
    assert trees.to_curb(record, cross, {}) == 0


def test_the_trees_of_the_town_leave_room_on_the_sidewalks():
    record = json.loads((BUILD / "trees.json").read_text(encoding="utf-8"))
    roads = json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))
    roads = roads.get("roads", roads)
    kinds = json.loads((ROOT / "data/trees/types.json").read_text(encoding="utf-8"))["types"]
    streets = [(LineString([(p[0], -p[2]) for p in r["points"]]), r["width"], r.get("sidewalk", "")) for r in roads if len(r["points"]) > 1]
    trunks = {name: kind.get("trunk_radius", 0.0) for name, kind in kinds.items()}
    assert trees.to_curb(record, streets, trunks) == 0


def test_a_tree_on_the_asphalt_goes_over_the_edge():
    # The sidewalk is on the left side (north) only: the curb is at y = 4 there, and the edge at y = -6 on the other side.
    street = [(STREET[0][0], 12.0, "left")]
    record = _record([50.0, 1.0, 5.2, 0.9], [20.0, 1.0, -5.2], [70.0, 1.0, 9.0])
    assert trees.off_asphalt(record, street, 1.5, lambda x, y: 2.0) == (1, 0)
    assert record["types"]["shade"] == [[50.0, 2.0, 7.5, 0.9], [20.0, 1.0, -5.2], [70.0, 1.0, 9.0]]
    assert trees.off_asphalt(record, street, 1.5, lambda x, y: 2.0) == (0, 0)


def test_a_tree_stands_in_the_middle_of_a_narrow_median():
    # The edges of the two streets are at y = -6 and y = -6.8.
    street = [(STREET[0][0], 12.0, ""), (LineString([(0, -9.8), (100, -9.8)]), 6.0, "")]
    record = _record([50.0, 1.0, 5.2])
    assert trees.off_asphalt(record, street, 1.5, lambda x, y: 1.0) == (1, 0)
    assert record["types"]["shade"] == [[50.0, 1.0, 6.4]]


def test_a_tree_with_no_free_place_goes_away():
    street = [(STREET[0][0], 12.0, "")]
    record = _record([50.0, 1.0, 5.2])
    assert trees.off_asphalt(record, street + [(LineString([(0, -9), (100, -9)]), 6.0, "")], 1.5, lambda x, y: 1.0) == (0, 1)
    record = _record([50.0, 1.0, 5.2], [50.0, 1.0, -5.2])
    assert trees.off_asphalt(record, street, 1.5, lambda x, y: 1.0, lambda x, y: y > 0.0) == (1, 1)
    assert record["types"]["shade"] == [[50.0, 1.0, -7.5]]


def test_no_tree_of_the_town_stands_on_the_asphalt():
    record = json.loads((BUILD / "trees.json").read_text(encoding="utf-8"))
    roads = json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))
    roads = roads.get("roads", roads)
    streets = [(LineString([(p[0], -p[2]) for p in r["points"]]), r["width"], r.get("sidewalk", "")) for r in roads
               if len(r["points"]) > 1 and not r.get("tunnel") and r["type"] not in NOT_ASPHALT]
    assert trees.off_asphalt(record, streets, 1.5, lambda x, y: 0.0) == (0, 0)


BEHIND = [{"name": "Beach", "toward": [50.0, 100.0], "behind_m": [0.8, 3.0], "mix": {"bang": 1.0}}]


def test_a_tree_of_the_sidewalk_goes_behind_it_on_the_side_of_the_rule():
    # The point [50, 100] of the game is south of the street: y = -100 on the map.
    record = _record([50.0, 1.0, 4.45], [50.0, 1.0, -4.45], [20.0, 1.0, 9.0])
    street = [("Beach", STREET[0][0], 12.0)]
    assert trees.behind_walk(record, street, BEHIND, lambda x, y: 2.0) == (1, 0)
    assert record["types"]["shade"] == [[50.0, 1.0, -4.45], [20.0, 1.0, 9.0]], "the other side and the tree behind stay"
    (x, height, z), = record["types"]["bang"]
    assert abs(x - 50.0) < 4.1 and 6.8 <= z <= 9.0 and height == 2.0
    # A second call moves none.
    assert trees.behind_walk(record, street, BEHIND, lambda x, y: 2.0) == (0, 0)


def test_a_tree_with_no_free_place_behind_the_sidewalk_goes_away():
    record = _record([50.0, 1.0, 4.45])
    assert trees.behind_walk(record, [("Beach", STREET[0][0], 12.0)], BEHIND, lambda x, y: 2.0, lambda x, y: False) == (0, 1)
    assert record["types"]["shade"] == []


def test_the_beach_side_of_thuy_van_has_no_tree_at_the_curb():
    """Plan 0038, audit 1 (D-0038-01): the photos of 2014 show the trees behind the sidewalk."""
    record = json.loads((BUILD / "trees.json").read_text(encoding="utf-8"))
    roads = json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))
    spec = json.loads((ROOT / "data/geo/trees.json").read_text(encoding="utf-8"))["behind_walk"]
    for photo in spec["photos"]:
        assert (ROOT / photo).exists(), photo
    names = {rule["name"] for rule in spec["rules"]}
    streets = [(r["name"], LineString([(p[0], -p[2]) for p in r["points"]]), r["width"]) for r in roads["roads"]
               if r["name"] in names and len(r["points"]) > 1 and r["type"] not in NOT_ASPHALT]
    assert trees.behind_walk(record, streets, spec["rules"], lambda x, y: 0.0) == (0, 0)

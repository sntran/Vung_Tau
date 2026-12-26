"""Plan 0037, R10: a tree does not stand in the middle of a sidewalk."""

import json

from shapely.geometry import LineString

from geodata import trees
from geodata.config import BUILD, ROOT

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

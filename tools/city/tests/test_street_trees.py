"""Plan 0037, step 3 (R10): the trees of the tree map of 2019 on the streets (tools/city/street_trees.py), and the
data that the tool made (data/geo/build/street_trees.json)."""

import json
import math
import sys
from collections import Counter
from pathlib import Path

import numpy as np
import pytest
import shapely
from shapely.geometry import LineString, Point, box
from shapely.strtree import STRtree

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools" / "city"))
sys.path.insert(0, str(ROOT / "tools" / "geo"))

import poles  # noqa: E402
import road_shapes  # noqa: E402
import street_trees as tool  # noqa: E402

BUILD = ROOT / "data" / "geo" / "build"
SPEC = json.loads((ROOT / "data" / "geo" / "trees.json").read_text(encoding="utf-8"))["map_streets"]


class Map:
    """A tree map with trees at z from 0 to 20 on each side."""

    def at(self, points):
        return np.where(np.abs(points[:, 1]) < 20.0, 6.0, 0.0)

    def most(self, x, z):
        return 6.0


class Everywhere:
    def is_there(self, x, z):
        return True


def road(points, width=6.0, name="A", **more):
    return {"id": 1, "type": "residential", "name": name, "width": width, "hem": False, "sidewalk": "",
            "points": [[x, 0.0, z] for x, z in points], **more}


def put(roads, houses=(), poles_at=()):
    crowns = tool.Crowns()
    obstacles = tool.Obstacles(roads, list(houses), list(poles_at), [])
    return tool.add_trees(tool.named(roads), Map(), crowns, obstacles, road_shapes.Roads(roads), SPEC, lambda kind: 3.0, Everywhere())


def test_the_trees_stand_beside_the_street():
    new = put([road([(0, 0), (100, 0)])])
    assert len(new) >= 20
    for _kind, _x, z, size in new:
        assert 3.0 + tool.ASPHALT_GAP_M <= abs(z) <= 3.0 + tool.YARD_M and 0.5 < size < 1.3


def test_no_tree_is_in_a_house_on_a_pole_or_in_front_of_a_hem():
    house = box(0, 4.2, 100, 14)
    street, hem = road([(0, 0), (100, 0)]), road([(50, 0), (50, -40)], width=2.0, name="Hẻm 1", hem=True, type="residential")
    new = put([street, hem], [house], [(20.0, -3.6)])
    assert all(z < 0.0 for _k, _x, z, _s in new), "between the house and the asphalt there is no room"
    assert len(new) >= 8
    for _kind, x, z, _size in new:
        assert abs(x - 50.0) >= 1.0 + tool.HEM_GAP_M and math.hypot(x - 20.0, z + 3.6) >= tool.POLE_GAP_M


def test_a_street_with_the_crowns_of_the_map_gets_no_more():
    streets = [road([(0, 0), (100, 0)])]
    crowns = tool.Crowns()
    for x in range(0, 101, 4):
        for z in (-5.0, 5.0):
            crowns.add(x, z, 3.0)
    obstacles = tool.Obstacles(streets, [], [], [])
    assert tool.add_trees(streets, Map(), crowns, obstacles, road_shapes.Roads(streets), SPEC, lambda kind: 3.0, Everywhere()) == []


# --- The data ---

@pytest.fixture(scope="module")
def roads() -> list:
    return json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))["roads"]


@pytest.fixture(scope="module")
def new() -> dict:
    return json.loads((BUILD / "street_trees.json").read_text(encoding="utf-8"))["types"]


@pytest.fixture(scope="module")
def points(new) -> list:
    return [(p[0], p[2]) for some in new.values() for p in some]


def test_the_streets_have_the_trees_of_the_map(roads, new):
    types = json.loads((ROOT / "data" / "trees" / "types.json").read_text(encoding="utf-8"))["types"]
    crowns = tool.Crowns()
    old = json.loads((BUILD / "trees.json").read_text(encoding="utf-8"))["types"]
    for some in (old, new):
        for kind, trees in some.items():
            radius = float(types[kind].get("crown_width", 2.0 * SPEC["crown_radius_m"].get(kind, 3.0))) / 2.0
            for p in trees:
                crowns.add(p[0], p[2], radius * (p[3] if len(p) == 4 else 1.0))
    part = tool.shares(tool.named(roads), tool.Canopy(BUILD), crowns)
    for name in SPEC["report"]:
        n, on_map, game = part[name]
        assert game / n >= on_map / n - 0.08, (name, on_map / n, game / n)
    n, _, game = part["small"]
    assert game / n >= 0.20, game / n


def test_the_trees_stand_in_free_places(roads, points):
    outlines, _ = poles.town_of(BUILD / "town")
    trunks = [Point(p) for p in points]
    houses = STRtree(outlines)
    assert houses.query(trunks, predicate="dwithin", distance=tool.HOUSE_GAP_M - 0.05).size == 0, "a tree in a house"
    ways = [r for r in roads if len(r["points"]) >= 2 and not r.get("tunnel") and r["type"] not in ("footway", "path", "steps", "track")]
    asphalt = []
    for r in ways:
        middle, half = road_shapes.asphalt(r)
        asphalt.append(middle.buffer(half + (tool.HEM_GAP_M if tool.is_hem(r) else tool.ASPHALT_GAP_M) - 0.05, cap_style="flat"))
    assert STRtree(asphalt).query(trunks, predicate="intersects").size == 0, "a tree on the asphalt or in front of a hẻm"
    assert STRtree([Point(p) for p in tool.pole_places(BUILD)]).query(
        trunks, predicate="dwithin", distance=tool.POLE_GAP_M - 0.05).size == 0, "a tree on a pole"


def test_the_kinds_of_the_photos(new, roads):
    """R11: the trees of these streets, old and new, are of the type of the photos."""
    old = json.loads((BUILD / "trees.json").read_text(encoding="utf-8"))["types"]
    for name in SPEC["streets"]:
        area = shapely.union_all([LineString([(p[0], p[2]) for p in r["points"]]).buffer(float(r["width"]) / 2.0 + 1.5, cap_style="flat")
                                  for r in tool.named(roads) if r["name"] == name])
        shapely.prepare(area)
        kinds = Counter(kind for some in (old, new) for kind, trees in some.items() for p in trees if area.contains(Point(p[0], p[2])))
        assert kinds["street"] >= 0.9 * sum(kinds.values()) > 30, (name, kinds)

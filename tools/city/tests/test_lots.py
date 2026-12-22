"""Report 0032, D-0032-05: no house of the data stands in a road.

The lots of data/geo/build/lots.json (tools/city/lots.py) stay out of the
asphalt of each road of data/geo/build/roads.json, from curb to curb, as the
game draws it (road_shapes.py). A lot goes at most INTO_MOST_M into it.
"""

import json
import sys
from pathlib import Path

import shapely
from shapely.geometry import LineString, Polygon

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools" / "city"))
import road_shapes  # noqa: E402

BUILD = ROOT / "data" / "geo" / "build"
INTO_MOST_M = 0.3


def test_no_lot_goes_into_the_asphalt_of_a_road():
    roads = [r for r in json.loads((BUILD / "roads.json").read_text())["roads"] if len(r.get("points", [])) >= 2]
    asphalt = [road_shapes.asphalt(r) for r in roads]
    tree = shapely.STRtree([line for line, _half in asphalt])
    widest = max(half for _line, half in asphalt)
    lots = [lot for street in json.loads((BUILD / "lots.json").read_text())["streets"] for lot in street["lots"]]
    assert len(lots) > 1000
    over = []
    for lot in lots:
        poly = Polygon(lot["outline"])
        into = max(((asphalt[i][1] - poly.distance(asphalt[i][0]), i) for i in tree.query(poly.buffer(widest))),
                   default=(-1.0, -1))
        if into[0] > INTO_MOST_M:
            road = roads[into[1]]
            over.append(f"{lot['id']}: {into[0]:.2f} m into {road['name'] or road['type']} (way {road['id']})")
    assert over == [], f"{len(over)} of {len(lots)} lots go more than {INTO_MOST_M} m into a road: {over[:10]}"


def test_the_lots_come_from_their_own_lines():
    """Plan 0032, Q9 to Q14: no building moves when a street gets another line.
    The lots are cut from data/city/lot_lines.json, not from the roads of the game."""
    lines: dict[str, list] = {}
    for road in json.loads((ROOT / "data" / "city" / "lot_lines.json").read_text(encoding="utf-8"))["roads"]:
        lines.setdefault(road["name"], []).append(LineString(road["points"]))
    streets = json.loads((BUILD / "lots.json").read_text())["streets"]
    assert len(streets) > 40
    for street in streets:
        shape = shapely.union_all(lines[street["name"]])
        assert max(shapely.Point(p).distance(shape) for p in street["line"]) < 0.02, street["id"]


def test_each_lot_is_at_a_street_of_its_name():
    """A lot with no street in front of it is not there: the street came after January 2019."""
    roads = [r for r in json.loads((BUILD / "roads.json").read_text())["roads"] if len(r.get("points", [])) >= 2]
    asphalt: dict[str, list] = {}
    for road in roads:
        asphalt.setdefault(road["name"], []).append(road_shapes.asphalt(road))
    for street in json.loads((BUILD / "lots.json").read_text())["streets"]:
        for lot in street["lots"]:
            front = LineString(lot["outline"][:2])
            assert min(front.distance(line) - half for line, half in asphalt[street["name"]]) < 14.05, lot["id"]

"""Plan 0032, Q14: the sidewalk comes in addition to the asphalt from curb to
curb, and where the fronts of 2019 leave less than 2 m, the sidewalk is narrower.

The built data: the boxes of the town (data/geo/build/town/), the lots
(lots.json), the houses of World (houses.json), and the roads of the traffic
(routes.json, roads.json). No building that the game shows stands on a sidewalk
that the game draws, and a sidewalk is narrower only where a building is near.
"""

import json
import sys
from pathlib import Path

import shapely
import shapely.ops
from shapely.geometry import LineString, Polygon

ROOT = Path(__file__).resolve().parents[3]
BUILD = ROOT / "data" / "geo" / "build"
sys.path.insert(0, str(ROOT / "tools" / "city"))
import road_shapes  # noqa: E402

sys.path.insert(0, str(ROOT / "tools" / "geo"))
from geodata import narrow_walks  # noqa: E402

INTO_MOST_M = 0.3
# The four ways of the showcase keep the asphalt of the photos, and their walks have no measure of the fronts.
DRAWN = set(json.loads((ROOT / "data" / "geo" / "road_widths.json").read_text(encoding="utf-8"))["drawn_asphalt"])


def _load(name: str) -> dict:
    return json.loads((BUILD / name).read_text(encoding="utf-8"))


def _streets() -> list[dict]:
    ways = {e["road"] for e in _load("routes.json")["edges"]}
    return [r for r in _load("roads.json")["roads"] if r["id"] in ways and r["id"] not in DRAWN]


def _buildings() -> list[tuple[str, Polygon]]:
    """The buildings that the game shows: the houses on the lots, the houses of World, and the boxes of the town beside them."""
    houses = [(lot["id"], Polygon(lot["outline"])) for street in _load("lots.json")["streets"] for lot in street["lots"]]
    houses += [(house["id"], Polygon(house["outline"])) for house in _load("houses.json")["houses"]]
    records = [r for _x, _z, chunk in _load("town/tall.json")["chunks"] for r in chunk]
    for path in sorted((BUILD / "town").glob("*_*.json")):
        records += json.loads(path.read_text(encoding="utf-8")).get("buildings", [])
    boxes = [(str(r[0]), Polygon(list(zip(r[6][::2], r[6][1::2]))).buffer(0)) for r in records]
    names = {id(poly): name for name, poly in houses + boxes}
    return [(names[id(poly)], poly) for poly in narrow_walks.shown([p for _n, p in boxes], [p for _n, p in houses])]


def _walks(road: dict) -> list[tuple[str, float, float, float, Polygon]]:
    """(side, from m, to m, width, shape) of the sidewalks of a road, INTO_MOST_M less at the outer edge."""
    line = LineString([(p[0], p[2]) for p in road["points"]])
    out = []
    for side in ("left", "right"):
        if not road_shapes.has_walk(road, side):
            continue
        at = 0.0
        parts = []
        for _side, start, end, width in sorted(p for p in road.get("narrow_walks", []) if p[0] == side):
            parts += [(at, start, 2.0), (start, end, width)]
            at = end
        parts.append((at, line.length, 2.0))
        curb = road_shapes.curb(road, side)
        for start, end, width in parts:
            if end - start < 0.05 or width <= INTO_MOST_M:
                continue
            piece = shapely.ops.substring(line, start, end)
            middle = curb + (width - INTO_MOST_M) / 2.0
            strip = shapely.offset_curve(piece, middle if side == "right" else -middle)
            out.append((side, start, end, width, strip.buffer((width - INTO_MOST_M) / 2.0, cap_style="flat")))
    return out


def test_no_building_stands_on_a_sidewalk_of_a_street_of_the_traffic():
    buildings = _buildings()
    tree = shapely.STRtree([poly for _id, poly in buildings])
    over = []
    walks = 0
    for road in _streets():
        for side, start, end, _width, shape in _walks(road):
            walks += 1
            for i in tree.query(shape, predicate="intersects"):
                area = buildings[i][1].intersection(shape).area
                if area > 0.2:
                    over.append(f"{buildings[i][0]}: {area:.1f} m2 on the {side} sidewalk of {road['name']} "
                                f"(way {road['id']}, {start:.0f} m to {end:.0f} m)")
    assert walks > 100
    assert over == [], f"{len(over)} buildings on a sidewalk: {over[:10]}"


def test_a_sidewalk_is_narrower_only_where_a_building_is_near():
    boxes = [poly for _id, poly in _buildings()]
    tree = shapely.STRtree(boxes)
    places = 0
    for road in _streets():
        line = LineString([(p[0], p[2]) for p in road["points"]])
        for side, start, end, width in road.get("narrow_walks", []):
            places += 1
            assert 0.0 <= width < 2.0
            curb = road_shapes.curb(road, side)
            piece = shapely.ops.substring(line, max(start - 1.0, 0.0), min(end + 1.0, line.length))
            assert tree.query(piece.buffer(curb + 2.05), predicate="intersects").size > 0, (road["id"], side, start)
    assert places > 20


def test_the_asphalt_of_the_decisions():
    """Plan 0032, Q9 to Q13: the asphalt from curb to curb of my streets."""
    streets = {r["id"]: r for r in _streets()}
    wanted = {35923590: 12.0, 270015994: 12.0, 35923643: 12.0, 953253570: 12.0, 270016704: 12.0, 1150854195: 12.0,
              270018695: 15.0, 953253566: 6.0, -9532535662: 8.0, 270013264: 8.0}
    assert {i: 2.0 * road_shapes.asphalt(streets[i])[1] for i in wanted} == wanted
    for gone in (791795078, 791795079, 1237680774, 1237680778, 1337384657, 1337384658, 1337384662):
        assert gone not in {r["id"] for r in _load("roads.json")["roads"]}

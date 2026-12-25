"""Plan 0036, step 5 (R14): the stand-ins of the known places (geodata/stand_ins.py),
and the data that the tool made (data/geo/build/stand_ins.json)."""

import json
import math
import sys
from pathlib import Path

import pytest
from shapely.geometry import LineString, Point, Polygon
from shapely.strtree import STRtree

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools" / "geo"))

from geodata import fronts, paving, road_ground, town_lots  # noqa: E402

BUILD = ROOT / "data" / "geo" / "build"
CONFIG = json.loads((ROOT / "data/city/stand_ins.json").read_text(encoding="utf-8"))
# R14 of the plan.
PLACES = {"cho_vung_tau", "cho_xom_luoi", "cho_phuong_1", "nha_tho_vung_tau", "tuong_tran_hung_dao", "nga_nam",
          "vong_xoay_lon", "ben_xe", "chua_tam_bao"}
# A sign shows the kind of a place, never a real name.
KINDS = {"CHỢ", "HẢI SẢN", "BẾN XE"}


def _ring(flat: list) -> Polygon:
    return Polygon(list(zip(flat[0::2], flat[1::2]))).buffer(0)


@pytest.fixture(scope="module")
def places() -> dict:
    return {p["id"]: p for p in json.loads((BUILD / "stand_ins.json").read_text(encoding="utf-8"))["places"]}


@pytest.fixture(scope="module")
def buildings() -> list:
    return [_ring(r[6]) for r in town_lots.shown(fronts.read_town(BUILD / "town")[0]) if len(r[6]) >= 6]


@pytest.fixture(scope="module")
def asphalt() -> list:
    roads = json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))["roads"]
    return [LineString([(p[0], p[2]) for p in r["points"]]).buffer(float(r.get("asphalt") or r["width"]) / 2.0, cap_style="flat")
            for r in roads if len(r["points"]) >= 2 and r["type"] not in road_ground.NOT_ASPHALT]


def test_each_known_place_of_the_plan_has_a_stand_in_with_the_status_check(places):
    assert set(places) == PLACES
    assert CONFIG["status"] == "Check"


def test_a_sign_shows_a_kind_and_no_name(places):
    assert {p["sign"] for p in places.values() if "sign" in p} <= KINDS


def test_no_building_stands_in_a_hall(places, buildings):
    tree = STRtree(buildings)
    for place in places.values():
        for hall in place.get("halls", []):
            shape = _ring(hall["outline"])
            wrong = [round(buildings[i].intersection(shape).area, 1) for i in tree.query(shape) if buildings[i].intersection(shape).area > 1.0]
            assert wrong == [], place["id"]


def test_the_stalls_and_the_coaches_stand_on_free_ground(places, buildings, asphalt):
    houses, roads = STRtree(buildings), STRtree(asphalt)
    things = [("cho_xom_luoi", s, 1.0) for s in places["cho_xom_luoi"]["stalls"]] + [("ben_xe", c, 1.2) for c in places["ben_xe"]["coaches"]]
    assert len(things) > 20
    for name, thing, radius in things:
        spot = Point(thing[0], thing[1]).buffer(radius)
        assert not any(buildings[i].intersects(spot) for i in houses.query(spot)), (name, thing)
        if name == "cho_xom_luoi":
            assert not any(asphalt[i].intersects(spot) for i in roads.query(spot)), (name, thing)


def test_the_islands_are_in_the_middle_of_their_roundabouts(places, asphalt):
    roads = STRtree(asphalt)
    for name in ("nga_nam", "vong_xoay_lon"):
        middle, radius = places[name]["middle"], places[name]["radius"]
        assert radius > 10.0
        ring = [Point(middle[0] + math.cos(a / 16.0 * math.pi) * (radius - 0.4), middle[1] + math.sin(a / 16.0 * math.pi) * (radius - 0.4))
                for a in range(32)]
        on_road = [p for p in ring if any(asphalt[i].contains(p) for i in roads.query(p))]
        assert len(on_road) <= 3, (name, len(on_road))


def _ground_at(name: str, x: float, z: float) -> int:
    """The value of "paved" or "green" of the build at a point: 0 to 255."""
    file = BUILD / "town" / f"{math.floor(x / paving.CHUNK_M)}_{math.floor(z / paving.CHUNK_M)}.json"
    text = json.loads(file.read_text(encoding="utf-8")).get(name)
    return int(paving.decoded(text)[int(z % paving.CHUNK_M), int(x % paving.CHUNK_M)]) if text else 0


def test_the_islands_have_grass_and_the_yard_of_the_buses_has_none(places):
    for name in ("nga_nam", "vong_xoay_lon"):
        (x, z), radius = places[name]["middle"], places[name]["radius"]
        assert all(_ground_at("green", x + dx * radius, z + dz * radius) == 255 for dx, dz in ((0, 0), (0.7, 0), (-0.7, 0), (0, 0.7), (0, -0.7))), name
    for coach in places["ben_xe"]["coaches"]:
        assert _ground_at("paved", coach[0], coach[1]) == 255


def test_no_bare_soil_at_the_halls(places):
    for place in places.values():
        for hall in place.get("halls", []):
            x, z, dx, dz, _length = hall["front"]
            assert all(_ground_at("paved", x + dx * m, z + dz * m) == 255 for m in (1.0, 2.0, 3.0)), place["id"]


def test_the_build_has_the_paved_ground_of_the_town():
    numbers = json.loads((BUILD / "town" / "index.json").read_text(encoding="utf-8"))["fronts"]["paved"]
    assert numbers["chunks"] > 600 and numbers["hectares"] > 1000.0


def test_the_map_build_writes_the_known_places_before_the_fronts():
    """fronts.write() reads landmarks.json for the stand-ins: a build into an empty folder stopped there."""
    source = (ROOT / "tools/geo/build.py").read_text(encoding="utf-8")
    assert source.index('write_json(out / "landmarks.json"') < source.index("        write_fronts(grid, out)")

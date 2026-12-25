"""Plan 0036, step 4 (R13): the poles, the wires, and the lamps of the named streets
(tools/city/poles.py), and the data that the tool made (data/geo/build/street_poles.json)."""

import base64
import json
import sys
from collections import Counter
from pathlib import Path

import numpy as np
import pytest
import shapely
from shapely.geometry import LineString
from shapely.strtree import STRtree

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools" / "city"))
sys.path.insert(0, str(ROOT / "tools" / "geo"))

import poles  # noqa: E402
import road_shapes  # noqa: E402

BUILD = ROOT / "data" / "geo" / "build"


@pytest.fixture(scope="module")
def data() -> dict:
    return json.loads((BUILD / "street_poles.json").read_text(encoding="utf-8"))


@pytest.fixture(scope="module")
def points(data) -> np.ndarray:
    """[x, the height, z, yaw] of each pole."""
    return np.frombuffer(base64.b64decode(data["poles"]), dtype="<f4").reshape(-1, 4)


@pytest.fixture(scope="module")
def roads() -> list:
    return json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))["roads"]


def _line(road: dict) -> LineString:
    return LineString([(p[0], p[2]) for p in road["points"]])


def _spots(points: np.ndarray) -> np.ndarray:
    return shapely.points(points[:, [0, 2]].astype(float))


def test_the_columns_and_the_tiles_have_the_same_poles(data, points):
    wires = np.frombuffer(base64.b64decode(data["wires"]), dtype="<i4").reshape(-1, 3)
    assert len(points) == data["count"] == len(base64.b64decode(data["flags"]))
    assert sum(t[1] for t in data["tiles"].values()) == data["count"]
    assert sum(t[3] for t in data["tiles"].values()) == len(wires)
    assert wires[:, :2].min() >= 0 and wires[:, :2].max() < data["count"]
    for name, (first, count, *_rest) in data["tiles"].items():
        some = np.floor(points[first:first + count][:, [0, 2]] / data["tile_m"]).astype(int)
        assert {"%d_%d" % tuple(t) for t in some} <= {name}


def test_no_pole_stands_in_a_building(points):
    outlines, _fronts = poles.town_of(BUILD / "town")
    outlines = [o.buffer(0) for o in outlines]
    pole, _house = STRtree(outlines).query(_spots(points), predicate="within")
    assert len(pole) == 0, points[pole][:5]


def test_no_pole_stands_on_the_asphalt(points, roads):
    ways = [_line(r).buffer(max(min(road_shapes.curb(r, "left"), road_shapes.curb(r, "right")) - 0.1, 0.1), cap_style="flat")
            for r in roads if r["type"] in poles.TYPES and len(r["points"]) >= 2 and not r.get("bridge") and not r.get("tunnel")]
    pole, _way = STRtree(ways).query(_spots(points), predicate="within")
    assert len(pole) == 0, points[pole][:5]


def test_almost_all_the_named_streets_have_poles_or_lamps(points, roads):
    spots = _spots(points)
    tree = STRtree(spots)
    lengths, served = Counter(), Counter()
    for r in roads:
        if r["type"] not in poles.TYPES or not r.get("name") or r.get("hem") or r.get("bridge") or r.get("tunnel") or len(r["points"]) < 2:
            continue
        line = _line(r)
        lengths[r["name"]] += line.length
        served[r["name"]] += len(tree.query(line, predicate="dwithin", distance=float(r["width"]) / 2.0 + 4.0))
    long_streets = [name for name, length in lengths.items() if length > 200.0]
    without = [name for name in long_streets if served[name] == 0]
    assert len(long_streets) > 100
    assert len(without) <= 0.05 * len(long_streets), without


def test_a_wire_is_not_longer_than_a_span(data, points):
    wires = np.frombuffer(base64.b64decode(data["wires"]), dtype="<i4").reshape(-1, 3)
    spans = np.linalg.norm(points[wires[:, 0]][:, [0, 2]] - points[wires[:, 1]][:, [0, 2]], axis=1)
    # The length is along the street: a wire at the outer side of a bend is a little longer.
    assert spans.max() <= poles.SPAN_MAX_M * 1.05


def test_no_long_dark_part_on_a_named_street(data, points, roads):
    """Plan 0037, R3: Ba Cu had 250 m with 14 poles and no lamp, because the photos showed one lamp far from there."""
    flags = np.frombuffer(base64.b64decode(data["flags"]), dtype="u1") & 3
    lamps = STRtree(_spots(points[flags > 0]))
    all_poles = STRtree(_spots(points))
    looked, dark = 0, []
    for r in roads:
        if r["type"] not in poles.TYPES or not r.get("name") or r.get("hem") or r.get("bridge") or r.get("tunnel") or len(r["points"]) < 2:
            continue
        line = _line(r)
        for s in np.arange(0.0, line.length, 20.0):
            at = line.interpolate(s)
            if len(all_poles.query(at, predicate="dwithin", distance=30.0)) < 2:
                continue
            looked += 1
            if len(lamps.query(at, predicate="dwithin", distance=60.0)) == 0:
                dark.append((r["name"], round(at.x), round(at.y)))
    assert looked > 4000
    assert len(dark) <= 0.01 * looked, (len(dark), Counter(d[0] for d in dark).most_common(8))

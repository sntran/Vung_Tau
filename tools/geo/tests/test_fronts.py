"""Plan 0036, step 1: the fronts of the town (geodata/fronts.py), and the data
that the tool made (data/geo/build/town/)."""

import json
import math
import sys
from collections import Counter
from pathlib import Path

import numpy as np
import pytest
from shapely.geometry import LineString, Polygon
from shapely.strtree import STRtree

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools" / "geo"))
sys.path.insert(0, str(ROOT / "tools" / "city"))

import road_shapes  # noqa: E402
from geodata import fronts, town  # noqa: E402

BUILD = ROOT / "data" / "geo" / "build"
PALETTE = json.loads((ROOT / "data/world/palette.json").read_text(encoding="utf-8"))
SIGNS = json.loads((ROOT / "data/world/town_signs.json").read_text(encoding="utf-8"))
# R1: at least this share of the buildings has a front.
WITH_FRONT = 0.99


def _record(name: str, x0: float, z0: float, x1: float, z1: float, height=10.0, hidden=(0, 0, 0, 0), roof=0) -> list:
    """A box with its walls in the order south, east, north, west (counterclockwise on the map)."""
    ring = [x0, z1, x1, z1, x1, z0, x0, z0]
    return [name, -0.3, height, roof, "#AAAAAA", "#888888", ring, list(hidden)] + ([0.5] if roof == 2 else [])


def _road(name: str, points: list, kind="secondary", width=8.0) -> dict:
    return {"id": 1, "type": kind, "name": name, "width": width, "hem": False, "points": [[x, 0.0, z] for x, z in points]}


def _make(records: list, roads: list, places=()) -> tuple:
    return fronts.make(records, lambda x, z: np.zeros(np.shape(x)), roads, list(places), PALETTE, SIGNS)


def test_the_front_is_the_wall_at_the_street():
    # The street is to the south (z = 30); the box ends at z = 20.
    record = _record("a", 0, 0, 5, 20)
    chooser, numbers = _make([record], [_road("Lê Lợi", [(-50, 30), (50, 30)])])
    assert numbers["with_front"] == 1
    assert record[9][0] == 0 and record[9][2] == 1
    # The left end of the front, for a person in the street who looks at it, is the first point of the wall.
    a, b = (record[6][0], record[6][1]), (record[6][2], record[6][3])
    assert a == (0, 20) and b == (5, 20)
    assert len(chooser.rows) == 1


def test_a_house_at_a_corner_has_two_fronts():
    record = _record("a", 0, 0, 5, 20)
    _make([record], [_road("Lê Lợi", [(-50, 30), (50, 30)]), _road("Đồ Chiểu", [(12, -50), (12, 50)])])
    assert sorted(record[9][0::5]) == [0, 1]


@pytest.mark.parametrize("length", [2.0, 3.6, 6.4, 7.1, 7.2, 9.0, 14.0, 23.0, 61.0])
def test_the_lots_have_the_width_of_a_tube_house(length):
    n = fronts.lots_of(length)
    if length >= 7.2:
        assert fronts.LOT_MIN_M - 0.01 <= length / n <= fronts.LOT_MAX_M + 0.01
    else:
        assert n == 1


def test_no_two_houses_side_by_side_have_the_same_parts_and_the_same_paint():
    records = [_record(f"h{i}", 5 * i, 0, 5 * i + 5, 18) for i in range(40)]
    chooser, _numbers = _make(records, [_road("Lê Lợi", [(-50, 26), (250, 26)])])
    parts = [(r["ground"], r["upper"], r["roof"]) for r in chooser.rows]
    paints = [r["paint"] for r in chooser.rows]
    assert not any(a == b for a, b in zip(parts, parts[1:]))
    assert not any(a == b for a, b in zip(paints, paints[1:]))
    assert len(set(parts)) > 15


def test_a_place_gives_a_shop_of_its_kind_and_no_name():
    record = _record("a", 0, 0, 5, 20)
    place = {"id": "n1", "category": "pharmacy_and_drug_store", "name": "Tên thật", "x": 2.5, "z": 22.0}
    chooser, _numbers = _make([record], [_road("Lê Lợi", [(-50, 30), (50, 30)])], [place])
    sign = SIGNS["signs"][chooser.rows[0]["sign"] - 1]
    assert sign["id"] == "nha_thuoc" and sign["text"] == "NHÀ THUỐC"


def test_a_building_stays_behind_the_edge_of_each_road_and_goes_when_it_is_on_it():
    roads = town.StreetCut([LineString([(-50, 0), (50, 0)])], [3.0], town.ROAD_INTO_M, town.ROAD_LEAST_SHARE)
    beside = Polygon([(0, 1), (10, 1), (10, 20), (0, 20)])
    rest = roads.cut(beside)
    assert rest is not None and 3.2 <= rest.bounds[1] <= 3.6
    assert roads.cut(Polygon([(0, -2), (10, -2), (10, 5), (0, 5)])) is None
    away = Polygon([(0, 5), (10, 5), (10, 20), (0, 20)])
    assert roads.cut(away) is away


# --- The data of the game ---


def _town() -> list:
    records = [r for _x, _z, chunk in json.loads((BUILD / "town/tall.json").read_text(encoding="utf-8"))["chunks"] for r in chunk]
    for path in sorted((BUILD / "town").glob("*_*.json")):
        records += json.loads(path.read_text(encoding="utf-8"))["buildings"]
    return records


@pytest.fixture(scope="module")
def records() -> list:
    return _town()


@pytest.fixture(scope="module")
def lots() -> np.ndarray:
    from PIL import Image
    return np.array(Image.open(BUILD / "town/lots.png").convert("RGBA"))


def test_almost_each_building_of_the_town_has_a_front(records):
    share = sum(1 for r in records if r[9]) / len(records)
    assert share >= WITH_FRONT, share


def test_the_numbers_of_the_lots_follow_each_other(records, lots):
    numbers = sorted((r[9][i + 1], r[9][i + 2]) for r in records for i in range(0, len(r[9]), 5))
    at = 0
    for first, count in numbers:
        assert first == at
        at += count
    assert at <= lots.shape[0] * fronts.LOTS_IN_ROW
    x, y = fronts.pixel_of(at - 1)
    assert lots[y, x + 1, 3] & fronts.FLAG_ON


def test_the_town_has_all_the_parts(records, lots):
    """R3: at least 8 ground floors, 8 upper floors, and 6 roofs, each one often."""
    flat = lots.reshape(-1, 2, 4)
    flat = flat[flat[:, 1, 3] & fronts.FLAG_ON > 0]
    for column, names, least in ((flat[:, 0, 1], fronts.GROUNDS, 8), (flat[:, 0, 2], fronts.UPPERS, 8), (flat[:, 1, 0], fronts.ROOFS, 6)):
        counts = Counter(column.tolist())
        assert max(counts) < len(names)
        assert sum(1 for c in counts.values() if c > 300) >= least, counts
    assert flat[:, 0, 0].max() < len(fronts.paints(PALETTE))
    # The picture has 255 - the number of the sign.
    assert 30 < 255 - int(flat[:, 0, 3].min()) <= len(SIGNS["signs"])


def test_no_two_houses_of_the_town_side_by_side_are_the_same(records, lots):
    """R3: the house of the next building has other parts or another paint. In a building,
    a wide house of one owner can have two or three lots that are the same."""
    flat = lots.reshape(-1, 2, 4)
    ends = {}
    pairs = []
    inside = []
    for number, r in enumerate(records):
        ring, columns = r[6], r[9]
        for i in range(0, len(columns), 5):
            wall, first, count = columns[i:i + 3]
            a = (ring[2 * wall], ring[2 * wall + 1])
            j = (2 * wall + 2) % len(ring)
            b = (ring[j], ring[j + 1])
            # A hotel, an office, a school, or a warehouse is one house with some lots.
            if fronts.KINDS[r[10]] in ("tube", "low"):
                inside += [(first + k, first + k + 1) for k in range(count - 1)]
            length = max(math.hypot(b[0] - a[0], b[1] - a[1]), 0.1)
            out = ((b[0] - a[0]) / length, (b[1] - a[1]) / length)
            for point, lot in ((a, first), (b, first + count - 1)):
                key = (round(point[0] / 0.5), round(point[1] / 0.5))
                for other, turned, building in ends.get(key, []):
                    # Two fronts in one line: not the two fronts of a corner.
                    if building != number and out[0] * turned[0] + out[1] * turned[1] > 0.7:
                        pairs.append((other, lot))
                ends.setdefault(key, []).append((lot, out, number))

    def same(some):
        return [(a, b) for a, b in some if (flat[a, 0, :3] == flat[b, 0, :3]).all() and flat[a, 1, 0] == flat[b, 1, 0]]
    assert len(pairs) > 1000 and len(inside) > 30000, (len(pairs), len(inside))
    assert not same(pairs), f"{len(same(pairs))} of {len(pairs)}, for example {same(pairs)[:5]}"
    assert len(same(inside)) <= 0.1 * len(inside), (len(same(inside)), len(inside))


def test_a_tower_has_a_paint_of_the_towers_of_the_photos(records, lots):
    # Report 0009, D-0009-24: a building of 25 m or more is white, cream, grey, or glass, not orange or cyan.
    groups = [p["group"] for p in fronts.paints(PALETTE)]
    towers = [r for r in records if r[2] - r[1] >= town.TALL_M and len(r) > 9 and r[9]]
    assert len(towers) > 100
    wrong = [r[0] for r in towers for first, count in zip(r[9][1::5], r[9][2::5])
             for k in range(first, first + count) if groups[int(lots[fronts.pixel_of(k)[::-1]][0])] != "tower"]
    assert wrong == []


def test_no_building_stands_on_the_asphalt(records):
    """R9: no building has more than 1 m² on the asphalt of a road or a hẻm."""
    roads = json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))["roads"]
    shapes = []
    for road in roads:
        if road["type"] in {"path", "track", "steps", "pedestrian", "cycleway"} or len(road["points"]) < 2:
            continue
        line, half = road_shapes.asphalt(road)
        shapes.append(line.buffer(half, cap_style="flat"))
    tree = STRtree(shapes)
    found = []
    for r in records:
        polygon = Polygon(list(zip(r[6][0::2], r[6][1::2]))).buffer(0)
        most = max((shapes[i].intersection(polygon).area for i in tree.query(polygon, predicate="intersects")), default=0.0)
        if most > 1.0:
            found.append((r[0], round(most, 1)))
    assert not found, f"{len(found)} buildings, for example {found[:5]}"


def test_the_picture_of_the_signs_is_new():
    import subprocess
    done = subprocess.run([sys.executable, str(ROOT / "tools/town/signs.py"), "--check"], capture_output=True, text=True)
    assert done.returncode == 0, done.stdout + done.stderr

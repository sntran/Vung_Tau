"""Plan 0036, step 1: the fronts of the town (geodata/fronts.py), and the data
that the tool made (data/geo/build/town/)."""

import json
import math
import sys
from collections import Counter
from pathlib import Path

import numpy as np
import pytest
from shapely.geometry import LineString, Point, Polygon
from shapely.strtree import STRtree

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools" / "geo"))
sys.path.insert(0, str(ROOT / "tools" / "city"))

import road_shapes  # noqa: E402
from geodata import fronts, town, town_lots  # noqa: E402

BUILD = ROOT / "data" / "geo" / "build"
PALETTE = json.loads((ROOT / "data/world/palette.json").read_text(encoding="utf-8"))
SIGNS = json.loads((ROOT / "data/world/town_signs.json").read_text(encoding="utf-8"))
TEXTS = {s["id"]: s["text"] for s in SIGNS["signs"]}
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


@pytest.fixture(scope="module")
def files() -> dict:
    return fronts.read_town(BUILD / "town")[0]


@pytest.fixture(scope="module")
def records(files) -> list:
    """The buildings that the game shows."""
    return town_lots.shown(files)


@pytest.fixture(scope="module")
def replaced(files) -> list:
    """The boxes under the lots of the old center: they show with --look=old."""
    return [group["buildings"][i] for data in files.values() for group in town_lots.groups_of(data) for i in group.get("replaced", [])]


@pytest.fixture(scope="module")
def lots() -> np.ndarray:
    from PIL import Image
    return np.array(Image.open(BUILD / "town/lots.png").convert("RGBA"))


def test_almost_each_building_of_the_town_has_a_front(records):
    share = sum(1 for r in records if r[9]) / len(records)
    assert share >= WITH_FRONT, share


def test_the_numbers_of_the_lots_follow_each_other(records, replaced, lots):
    numbers = sorted((r[9][i + 1], r[9][i + 2]) for r in records + replaced for i in range(0, len(r[9]), 5))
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


def test_a_tower_has_a_paint_of_the_towers_of_the_photos(files, records, lots):
    # Report 0009, D-0009-24: a building of 25 m or more is white, cream, grey, or glass, not orange or cyan.
    # The lots of the 12 streets of lots.json keep their colors (R7 of the plan).
    streets = {r[0] for data in files.values() for group in town_lots.groups_of(data) for r in group.get("lots", [])}
    groups = [p["group"] for p in fronts.paints(PALETTE)]
    towers = [r for r in records if r[2] - r[1] >= town.TALL_M and len(r) > 9 and r[9] and r[0] not in streets]
    assert len(towers) > 100
    wrong = [r[0] for r in towers for first, count in zip(r[9][1::5], r[9][2::5])
             for k in range(first, first + count) if groups[int(lots[fronts.pixel_of(k)[::-1]][0])] != "tower"]
    assert wrong == []


def test_one_front_in_five_has_a_strong_color_on_two_streets(records, lots):
    """Plan 0037, R8: yellow, red, and deep blue on Trương Công Định and Ba Cu, and on no other street."""
    groups = [p["group"] for p in fronts.paints(PALETTE)]
    roads = json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))["roads"]
    streets = {name: fronts.strong_streets([r for r in roads if r.get("name") == name], PALETTE).buffer(14.0)
               for name in PALETTE["strong_walls"]["streets"]}
    count = {name: [0, 0] for name in streets}
    away = 0
    for r in records:
        if len(r) < 10 or not r[9]:
            continue
        flat = r[6]
        edge, first, n = r[9][:3]
        ends = [(flat[(edge + k) * 2 % len(flat)], flat[((edge + k) * 2 + 1) % len(flat)]) for k in (0, 1)]
        middle = Point((ends[0][0] + ends[1][0]) / 2.0, (ends[0][1] + ends[1][1]) / 2.0)
        strong = sum(1 for k in range(first, first + n) if groups[int(lots[fronts.pixel_of(k)[::-1]][0])] == "strong")
        name = next((name for name, area in streets.items() if area.contains(middle)), None)
        if name is None:
            away += strong
        else:
            count[name][0] += strong
            count[name][1] += n
    assert away <= 5, away
    for name, (strong, whole) in count.items():
        assert whole > 200 and 0.1 <= strong / whole <= 0.25, (name, strong, whole)


def test_no_building_stands_on_the_asphalt(records, replaced):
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
    for r in records + replaced:
        polygon = Polygon(list(zip(r[6][0::2], r[6][1::2]))).buffer(0)
        most = max((shapes[i].intersection(polygon).area for i in tree.query(polygon, predicate="intersects")), default=0.0)
        if most > 1.0:
            found.append((r[0], round(most, 1)))
    assert not found, f"{len(found)} buildings, for example {found[:5]}"


# --- Step 2: the houses on the lots of the old center ---


def _streets() -> list:
    return json.loads((BUILD / "lots.json").read_text(encoding="utf-8"))["streets"]


def test_a_lot_is_a_house_of_the_town_with_its_own_data():
    """R7: a lot in the middle of a wide box. The box goes on behind the lot."""
    street = {"line": [[-50, 30], [50, 30]], "sidewalks": [{"side": "left", "front_m": 6.0, "curb": [[0, 4], [100, 4]]}],
              "lots": [{"id": "a-1", "side": "left", "s": 48.0, "front": [0, 24], "yaw": 0, "width": 4, "depth": 10, "height": 9.0,
                        "floors": 3, "floor_height": 3.0, "kind": "tube", "ground": "shop", "balcony": True, "roof": "flat",
                        "style": "old", "paint_age": 0.5, "outline": [[-2, 24], [2, 24], [2, 14], [-2, 14]],
                        "sign": {"text": "CÀ PHÊ", "bg": "#1F5FA8", "fg": "#FFFFFF"}}]}
    box = _record("box", -2, 0, 2, 26)
    away = _record("away", 60, 0, 70, 20)
    files = {"0_0.json": {"chunk_m": 256, "buildings": [away]}, "-1_0.json": {"chunk_m": 256, "buildings": [box]},
             "tall.json": {"chunk_m": 256, "chunks": []}}
    colors = [p["color"] for p in fronts.paints(PALETTE)]
    given, numbers = town_lots.make(files, [street], lambda x, z: np.zeros(np.shape(x)), PALETTE, colors, {"a-1": 5})
    assert numbers == {"lots": 1, "replaced": 1, "rests": 1}
    shown = town_lots.shown(files)
    assert [r[0] for r in shown] == ["box", "away", "a-1"] or sorted(r[0] for r in shown) == ["a-1", "away", "box"]
    assert town_lots.shown(files, False) == [box, away]
    lot = next(r for r in shown if r[0] == "a-1")
    rest = next(r for r in shown if r[0] == "box")
    # The lot has its height, and the rest of the box ends at its back: a wall between them is hidden.
    assert lot[2] == 9.0
    assert max(rest[6][1::2]) == pytest.approx(13.98, abs=0.05)
    assert max(rest[7]) == pytest.approx(9.0) and max(lot[7]) == pytest.approx(10.0)
    chooser, _numbers = fronts.make(shown, lambda x, z: np.zeros(np.shape(x)), [_road("Lê Lợi", [(-50, 30), (50, 30)])], [], PALETTE, SIGNS, given)
    wall, first, count, left, _right = lot[9][:5]
    assert (wall, count) == (0, 1) and (lot[6][0], lot[6][1]) == (-2, 24)
    assert left == town_lots.SIDEWALK_M
    row = chooser.rows[first]
    assert row["paint"] == 5 and SIGNS["signs"][row["sign"] - 1]["text"] == "CÀ PHÊ" and row["accent"] >> 4 == 2
    assert fronts.UPPERS[row["upper"]] in ("bars", "loggia", "villa") and lot[11] == 3


def test_each_lot_keeps_its_height_its_paint_and_its_sign(records, lots):
    paints = json.loads((ROOT / "data/city/lot_paints.json").read_text(encoding="utf-8"))["paints"]
    by_id = {r[0]: r for r in records}
    pixels = lots.reshape(-1, 2, 4)
    signs = own = near = 0
    for lot in [lot for street in _streets() for lot in street["lots"]]:
        r = by_id[lot["id"]]
        assert r[11] == lot["floors"] and r[9][0] == 0, lot["id"]
        middle = pixels[r[9][1] + r[9][2] // 2]
        if lot["id"] in paints:
            assert middle[0, 0] == paints[lot["id"]], lot["id"]
        if lot.get("sign") and lot["kind"] == "tube":
            # Its own sign, or a sign of the same kind of shop when the shop beside it has the same one.
            signs += 1
            given = SIGNS["signs"][254 - int(middle[0, 3])]
            own += given["text"] == lot["sign"]["text"]
            near += given["text"] == lot["sign"]["text"] or any(
                {given["text"], lot["sign"]["text"]} <= {TEXTS[i] for i in group} for group in SIGNS["groups"])
    assert signs > 500
    assert own > 0.5 * signs and near > 0.95 * signs, (own, near, signs)


def test_no_two_shops_side_by_side_have_the_same_sign(records, lots):
    """The owner on plan 0037: no two houses side by side that are the same. A hotel, an office, a school, and a
    warehouse have one sign for the whole house, but a house of the form of a hotel can have a shop."""
    signs = json.loads((ROOT / "data/world/town_signs.json").read_text(encoding="utf-8"))["signs"]
    shop = {i + 1 for i, s in enumerate(signs) if s["text"] not in ("KHÁCH SẠN", "NHÀ NGHỈ")}
    flat = lots.reshape(-1, 2, 4)
    shops = []
    for r in records:
        if fronts.KINDS[r[10]] not in ("tube", "low", "villa", "hotel"):
            continue
        ring, columns = r[6], r[9]
        for i in range(0, len(columns), 5):
            wall, first, count = columns[i:i + 3]
            a = np.array(ring[2 * wall:2 * wall + 2])
            b = np.array([ring[(2 * wall + 2) % len(ring)], ring[(2 * wall + 3) % len(ring)]])
            out = np.array([a[1] - b[1], b[0] - a[0]]) / max(float(np.hypot(*(b - a))), 0.1)
            shops += [(*(a + (b - a) * (k + 0.5) / count), *out, 255 - int(flat[first + k, 0, 3])) for k in range(count)
                      if 255 - int(flat[first + k, 0, 3]) in shop]
    shops = np.array(shops)
    tree = STRtree([Point(x, z) for x, z in shops[:, :2]])
    a, b = tree.query([Point(x, z) for x, z in shops[:, :2]], predicate="dwithin", distance=7.0)
    pairs = (a < b) & (np.sum(shops[a, 2:4] * shops[b, 2:4], axis=1) > 0.7)
    same = pairs & (shops[a, 4] == shops[b, 4])
    assert np.sum(pairs) > 1000
    assert np.sum(same) <= 0.01 * np.sum(pairs), (int(np.sum(same)), int(np.sum(pairs)))


def test_a_large_house_has_no_shutters_in_the_color_of_an_awning(records, lots):
    """Plan 0037, the look: a hotel with six floors of orange shutters was the loudest thing on Thùy Vân."""
    flat = lots.reshape(-1, 2, 4)
    wrong = []
    for r in records:
        if fronts.KINDS[r[10]] in fronts.LARGE_KINDS:
            wrong += [k for i in range(0, len(r[9]), 5) for k in range(r[9][i + 1], r[9][i + 1] + r[9][i + 2])
                      if int(flat[k, 1, 1]) % 16 in fronts.AWNING_ACCENTS]
    assert not wrong, (len(wrong), wrong[:5])


def test_no_rest_of_a_box_stands_at_the_curb_of_the_streets_of_the_lots(files):
    """D-0035-15: small rests of the boxes stood between the front line of the lots and the street."""
    strips = [strip for street in _streets() for strip in town_lots.strips(street)]
    tree = STRtree(strips)
    found = []
    ids = {lot["id"] for street in _streets() for lot in street["lots"]}
    for r in town_lots.shown(files):
        polygon = town_lots.polygon_of(r)
        for i in tree.query(polygon, predicate="intersects"):
            if r[0] not in ids and strips[i].intersection(polygon).area > town_lots.TOUCH_M2 + 0.3:
                found.append((r[0], round(strips[i].intersection(polygon).area, 1)))
    assert not found, f"{len(found)} boxes, for example {found[:5]}"


def test_the_picture_of_the_signs_is_new():
    import subprocess
    done = subprocess.run([sys.executable, str(ROOT / "tools/town/signs.py"), "--check"], capture_output=True, text=True)
    assert done.returncode == 0, done.stdout + done.stderr


def heaps_of_the_town() -> tuple[int, list]:
    """The cells of paved ground, and the heaps on it: ground more than 0.6 m, and less
    than 1.6 m, over the ground around it (a round window of 26 m), 4 m or more from an
    asphalt, 24 m² or more."""
    from scipy import ndimage
    from geodata import paving, road_ground, terrain
    import fronts as town_fronts

    grid = town_fronts.ground(BUILD)
    paved = np.zeros(grid.shape, dtype=bool)
    per = int(round(paving.CHUNK_M / grid.step))
    for path in (BUILD / "town").glob("*_*.json"):
        data = json.loads(path.read_text(encoding="utf-8"))
        if "paved" not in data:
            continue
        x, z = (int(v) for v in path.stem.split("_"))
        share = paving.decoded(data["paved"]).reshape(per, 2, per, 2).mean(axis=(1, 3))
        row, col = (int(round((v * paving.CHUNK_M - at) / grid.step)) for v, at in ((z, grid.z0), (x, grid.x0)))
        paved[row:row + per, col:col + per] |= share >= 128
    asphalt = terrain.rasterize(grid, [LineString([(p[0], -p[2]) for p in r["points"]]).buffer(float(r["width"]) / 2.0 + 4.0)
                                       for r in json.loads((BUILD / "roads.json").read_text(encoding="utf-8"))["roads"]
                                       if len(r["points"]) > 1 and r["type"] not in road_ground.NOT_ASPHALT])
    window = np.hypot(*np.mgrid[:13, :13] - 6) <= 6.5
    hump = grid.heights - ndimage.grey_opening(grid.heights, footprint=window)
    marks, count = ndimage.label((hump > 0.6) & paved & ~asphalt)
    size = np.bincount(marks.ravel(), minlength=count + 1)[1:]
    top = ndimage.maximum(hump, marks, range(1, count + 1))
    middle = ndimage.center_of_mass(marks > 0, marks, range(1, count + 1))
    return int(paved.sum()), [(round(float(t), 1), round(grid.x0 + c * grid.step), round(grid.z0 + r * grid.step))
                              for t, n, (r, c) in zip(top, size, middle) if n >= 6 and t < 1.6]


def test_no_heap_on_the_paved_ground():
    """Plan 0036, step 5: the pictures of step 4 have concrete heaps near Bãi Trước."""
    paved, heaps = heaps_of_the_town()
    assert paved > 2_000_000
    # 154 in step 4. The others are at a hill, or far from a house.
    assert len(heaps) < 50, f"{len(heaps)} heaps: {heaps[:20]}"
    assert not [h for h in heaps if h[1] > -100 and h[1] < 700 and h[2] > -850 and h[2] < 350], "none at Bãi Trước and Ba Cu"

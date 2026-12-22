"""Unit tests for the parts of the pipeline (plan 0005, R17 and R18)."""

import math

import numpy as np
import pytest
import shapely
from shapely.geometry import LineString, Polygon

from geodata import blocks, coast, homestay, landmarks, osm, pngio, roads, sea, terrain
from geodata.config import Config, ROOT
from geodata.projection import Projection

TABLE = Config(ROOT / "data" / "geo").road_widths


def test_projection_known_point():
    # Two points 0.01 degrees apart in latitude are about 1105 m apart near 10.35 N.
    p = Projection.at(107.0728, 10.3466, 10)
    x0, z0 = p.to_game(107.0728, 10.3466)
    x1, z1 = p.to_game(107.0728, 10.3566)
    assert abs(x0) <= 5.0 and abs(z0) <= 5.0
    assert z1 < z0, "north is game -Z"
    assert math.hypot(x1 - x0, z1 - z0) == pytest.approx(1105.8, abs=2.0)


def test_projection_origin_is_rounded():
    p = Projection.at(107.0728, 10.3466, 10)
    assert p.origin_e % 10 == 0 and p.origin_n % 10 == 0


def test_projection_round_trip_below_one_centimeter():
    p = Projection.at(107.0728, 10.3466, 10)
    for lon, lat in [(107.05, 10.30), (107.13, 10.42), (107.0777, 10.3343)]:
        x, z = p.to_game(lon, lat)
        lon2, lat2 = p.game_to_lonlat(x, z)
        x2, z2 = p.to_game(lon2, lat2)
        assert math.hypot(float(x2 - x), float(z2 - z)) < 0.01


def test_height_sampling_on_a_known_grid():
    heights = np.array([[0.0, 2.0, 4.0], [10.0, 12.0, 14.0], [20.0, 22.0, 24.0]], dtype=np.float32)
    grid = terrain.Grid(x0=100.0, z0=-50.0, step=2.0, heights=heights)
    assert grid.sample(100.0, -50.0) == pytest.approx(0.0)
    assert grid.sample(102.0, -48.0) == pytest.approx(12.0)
    assert grid.sample(101.0, -50.0) == pytest.approx(1.0)
    assert grid.sample(103.0, -47.0) == pytest.approx(18.0)
    # A point out of the grid takes the height of the edge.
    assert grid.sample(200.0, -48.0) == pytest.approx(14.0)


@pytest.mark.parametrize("text, meters", [("4", 4.0), ("4.5", 4.5), ("4,5", 4.5), ("4 m", 4.0), ("13'", 3.96),
                                          ("10 ft", 3.05), ("", None), ("wide", None), ("0", None), ("200", None)])
def test_parse_width(text, meters):
    assert roads.parse_width(text) == meters


def test_width_from_tag_and_from_table():
    assert roads.width_of({"width": "3"}, "residential", TABLE) == (3.0, "tag")
    assert roads.width_of({}, "primary", TABLE) == (TABLE["types"]["primary"], "table")
    assert roads.width_of({}, "unknown_type", TABLE) == (TABLE["default"], "table")


def test_width_from_lanes_and_links():
    assert roads.width_of({"highway": "primary_link"}, "primary", TABLE) == (TABLE["link_width"], "table")
    width, source = roads.width_of({"lanes": "3", "oneway": "yes"}, "primary", TABLE)
    assert source == "lanes" and width == 3 * TABLE["lane_width"] + 2.0
    assert roads.width_of({"lanes": "2"}, "residential", TABLE) == (2 * TABLE["lane_width"], "lanes")


def test_the_asphalt_of_a_street_comes_from_the_configuration():
    """Plan 0032, Q5: the asphalt of a name in "streets" is from curb to curb,
    before the tags; the width has the sidewalks of the game too."""
    table = TABLE | {"streets": {"Ba Cu": 12.0}}
    tags = {"highway": "secondary", "name": "Ba Cu", "width": "26", "lanes": "2", "sidewalk": "both"}
    assert roads.width_of(tags, "secondary", table) == (16.0, "street")
    assert roads.asphalt_of(tags, "secondary", table) == 12.0
    assert roads.width_of(tags | {"sidewalk": "no"}, "secondary", table) == (12.0, "street")
    # A hẻm of the street, a small road, and another street keep their rules.
    assert roads.asphalt_of({"name": "Hẻm 167 Ba Cu"}, "residential", table) == 0.0
    assert roads.asphalt_of({"name": "Ba Cu"}, "footway", table) == 0.0
    assert roads.width_of({"width": "26", "name": "Lê Lợi"}, "secondary", table) == (26.0, "tag")
    # My answer: 12 m in the configuration of the game.
    assert TABLE["streets"]["Ba Cu"] == 12.0


def test_road_types():
    assert roads.road_type({"highway": "primary_link"}) == "primary"
    assert roads.road_type({"highway": "service", "service": "alley"}) == "alley"
    assert roads.road_type({"highway": "construction"}) is None
    assert roads.road_type({"highway": "pedestrian", "area": "yes"}) is None
    assert roads.road_type({"building": "yes"}) is None


def test_hem_flag():
    assert roads.is_hem("residential", 3.0, TABLE)
    assert roads.is_hem("alley", 2.5, TABLE)
    assert roads.is_hem("footway", 2.0, TABLE)
    assert not roads.is_hem("residential", 5.0, TABLE)
    assert not roads.is_hem("tertiary", 3.0, TABLE)


def test_hem_name():
    tags = {"name": "Hẻm 2 Hải Đăng"}
    assert roads.is_hem("unclassified", 6.0, TABLE, tags)
    assert roads.width_of(tags, "unclassified", TABLE) == (TABLE["hem_name_width"], "table")
    assert roads.width_of({"name": "Hẻm 5", "width": "5"}, "unclassified", TABLE) == (5.0, "tag")
    assert not roads.is_hem("unclassified", 6.0, TABLE, {"name": "Hẻmx"})
    assert not roads.is_hem("primary", 12.0, TABLE, {"name": "Hạ Long"})


def test_oneway_road_is_one_carriageway():
    width, source = roads.width_of({"oneway": "yes"}, "primary", TABLE)
    assert source == "table" and width == pytest.approx(TABLE["types"]["primary"] * TABLE["oneway_factor"])
    assert roads.width_of({"oneway": "yes", "width": "9"}, "primary", TABLE) == (9.0, "tag")
    assert roads.sidewalk_side({"oneway": "yes"}, "primary", TABLE) == "right"
    assert roads.sidewalk_side({}, "primary", TABLE) == "both"
    assert roads.sidewalk_side({"oneway": "yes", "sidewalk": "left"}, "primary", TABLE) == "left"


def test_sidewalk():
    assert roads.has_sidewalk({}, "primary", TABLE)
    assert not roads.has_sidewalk({"sidewalk": "no"}, "primary", TABLE)
    assert roads.has_sidewalk({"sidewalk": "both"}, "residential", TABLE)
    assert not roads.has_sidewalk({}, "residential", TABLE)


def _road(rid, kind, points, width=6.0):
    pts = np.array(points, dtype=float)
    return roads.Road(id=rid, type=kind, name="", width=width, width_source="table", surface="", hem=False,
                      sidewalk="", oneway=False, lanes=0, bridge=False, tunnel=False,
                      refs=list(range(rid * 100, rid * 100 + len(pts))), node_points=pts, points=pts)


def test_blocks_from_a_small_set_of_roads():
    # Two roads across a square of land make four blocks.
    land = Polygon([(0, 0), (200, 0), (200, 200), (0, 200)])
    network = [_road(1, "residential", [(-10, 100), (210, 100)]), _road(2, "residential", [(100, -10), (100, 210)])]
    result = blocks.make_blocks(network, land, [Polygon([(10, 10), (20, 10), (20, 20), (10, 20)])], [])
    assert len(result) == 4
    for block in result:
        # Each block is 100 m x 100 m without half of each road (3 m).
        assert block["polygon"].area == pytest.approx(97.0 * 97.0, rel=0.01)
    assert sorted(b["buildings"] for b in result) == [0, 0, 0, 1]


def test_footways_do_not_cut_blocks():
    land = Polygon([(0, 0), (200, 0), (200, 200), (0, 200)])
    result = blocks.make_blocks([_road(1, "footway", [(-10, 100), (210, 100)], 2.0)], land, [], [])
    assert len(result) == 2 or len(result) == 1
    assert sum(b["polygon"].area for b in result) == pytest.approx(200 * 200 - 2 * 200, rel=0.01)


def test_land_is_at_the_left_of_the_coastline():
    box = Polygon([(-100, -100), (100, -100), (100, 100), (-100, 100)])
    # The line goes south at x = 0: the land is at the east (the left side).
    problems = []
    land = coast.land_polygon([LineString([(0, 200), (0, -200)])], box, problems)
    assert land.area == pytest.approx(200 * 100, rel=0.001)
    assert land.centroid.x > 0
    assert problems == []


def test_island_is_land():
    box = Polygon([(-100, -100), (100, -100), (100, 100), (-100, 100)])
    island = LineString([(-10, -10), (10, -10), (10, 10), (-10, 10), (-10, -10)])  # counterclockwise
    land = coast.land_polygon([island], box, [])
    assert land.area == pytest.approx(400.0, rel=0.001)


def test_png16_round_trip(tmp_path):
    values = (np.arange(129 * 129, dtype=np.uint32).reshape(129, 129) * 7 % 65536).astype(np.uint16)
    pngio.write_gray16(tmp_path / "h.png", values)
    assert np.array_equal(pngio.read_gray16(tmp_path / "h.png"), values)


def test_height_encoding():
    encoded = terrain.encode(np.array([-20.0, 0.0, 12.345, 700.0]), -20.0, 0.01)
    assert encoded.tolist() == [0, 2000, 3234, 65535]


def test_fold_names():
    assert landmarks.fold("Hải Đăng Vũng Tàu") == "hai dang vung tau"


def test_curve_is_found():
    # East for 100 m, a quarter circle of radius 30 m to the north, then north for 100 m.
    angles = np.linspace(-math.pi / 2, 0, 12)
    arc = [(100 + 30 * math.cos(a), 30 + 30 * math.sin(a)) for a in angles]
    points = np.array([(0, 0)] + arc + [(130, 130)])
    curve = homestay.find_curve(points)
    assert curve is not None
    assert curve["turn_deg"] == pytest.approx(-90.0, abs=5.0)
    assert curve["heading_before"] == pytest.approx(90.0, abs=3.0)
    assert 90.0 <= curve["start_distance_m"] <= 110.0


def test_straight_road_has_no_curve():
    assert homestay.find_curve(np.array([(0, 0), (500, 0), (900, 100)])) is None


def test_grade_limit():
    profile = np.array([0.0, 0.0, 3.0, 3.0, 3.0])
    spacing = np.full(4, 2.0)
    limited = terrain.limit_grade(profile, spacing, 0.25)
    assert np.all(np.abs(np.diff(limited)) <= 0.5 + 0.01)
    assert limited.mean() == pytest.approx(profile.mean(), abs=0.01)


# The lunar calendar (D13): Tết (1/1), mid-autumn (15/8), and leap months.
LUNAR_DATES = [
    ((2019, 2, 5), (1, 1, False)), ((2020, 1, 25), (1, 1, False)), ((2021, 2, 12), (1, 1, False)),
    ((2022, 2, 1), (1, 1, False)), ((2023, 1, 22), (1, 1, False)), ((2024, 2, 10), (1, 1, False)),
    ((2025, 1, 29), (1, 1, False)), ((2026, 2, 17), (1, 1, False)), ((2027, 2, 6), (1, 1, False)),
    ((2024, 9, 17), (15, 8, False)), ((2025, 10, 6), (15, 8, False)), ((2023, 9, 29), (15, 8, False)),
    ((2023, 3, 22), (1, 2, True)), ((2020, 5, 23), (1, 4, True)), ((2025, 7, 25), (1, 6, True)),
    ((2025, 8, 23), (1, 7, False)), ((2026, 10, 24), (15, 9, False)), ((2000, 2, 5), (1, 1, False)),
    ((2033, 12, 22), (1, 11, True)), ((2024, 2, 9), (30, 12, False)),
]


@pytest.mark.parametrize("solar, expected", LUNAR_DATES)
def test_lunar_date(solar, expected):
    from geodata import lunar
    year, month, day = solar
    d, m, _y, leap = lunar.solar_to_lunar(day, month, year)
    assert (d, m, leap) == expected


def test_town_anchors():
    """A bus station, a market, a roundabout of two ways, and a junction of 5 arms (R6a)."""
    from types import SimpleNamespace as NS

    import numpy as np

    from geodata import anchors

    class Identity:
        def to_map(self, lon, lat):
            return np.asarray(lon, dtype=float), np.asarray(lat, dtype=float)

    def road(ref_list, points, kind="residential", name="A"):
        return NS(type=kind, refs=ref_list, node_points=np.array(points, dtype=float), name=name)

    data = NS(
        nodes=[NS(id=1, lon=0.0, lat=0.0, tags={"amenity": "bus_station", "name": "Bến xe"}),
               NS(id=2, lon=10.0, lat=0.0, tags={"amenity": "marketplace", "name": "Chợ"}),
               NS(id=50, lon=100.0, lat=100.0, tags={"junction": "yes", "name": "Ngã Năm"})],
        areas=[],
        ways=[NS(id=7, tags={"junction": "roundabout", "name": "Vòng xoay"}, refs=[20, 21, 22], coords=[(0, 50), (5, 55), (10, 50)]),
              NS(id=8, tags={"junction": "roundabout"}, refs=[22, 23, 20], coords=[(10, 50), (5, 45), (0, 50)])],
    )
    roads = [road([40, 50, 41], [(90, 100), (100, 100), (110, 100)]),
             road([42, 50, 43], [(100, 90), (100, 100), (100, 110)], name="B"),
             road([50, 44], [(100, 100), (120, 120)], name="C"),
             road([60, 61, 62], [(0, 0), (1, 1), (2, 2)])]
    found = anchors.find(data, Identity(), roads)
    kinds = [a["kind"] for a in found]
    assert kinds == ["bus_station", "marketplace", "roundabout", "junction"]
    assert found[2]["name"] == "Vòng xoay"
    assert found[3]["name"] == "Ngã Năm" and found[3]["osm"] == "node/50"
    assert [a["number"] for a in found] == [1, 2, 3, 4]


def _sea_grid(size=200, step=2.0, floor=-4.0):
    """A grid of sea at the height floor, from game (0, 0), with land at x < 20 m."""
    n = int(size / step) + 1
    grid = terrain.Grid(0.0, 0.0, step, np.full((n, n), floor, dtype=np.float32))
    cols = np.arange(n) * step
    land = np.broadcast_to(cols < 20.0, (n, n)).copy()
    grid.heights[land] = 2.0
    return grid, land


def test_rock_band():
    """R8h: the path is from top - rough to top, the band has outcrops and pools, and the land does not change."""
    grid, land = _sea_grid()
    # Map y is -game z: the band goes east along game z = 100.
    line = LineString([(10.0, -100.0), (180.0, -100.0)])
    band = line.buffer(15.0, cap_style="flat")
    before = grid.heights.copy()
    stats = terrain.make_rock_band(grid, land, line, band, -1.7, 4.0, 0.08, 0.35, -0.45)
    path = grid.sample(np.linspace(30, 170, 50), np.full(50, 100.0))
    assert path.max() <= -1.7 + 1e-3 and path.min() >= -1.7 - 0.08 - 0.02
    rows = slice(int(88 / 2), int(112 / 2))
    sides = grid.heights[rows, 15:85]
    assert sides.max() > -1.7 + 0.2, "outcrops rise above the path"
    assert sides.min() < -1.7 - 0.25, "tide pools go below the path"
    assert sides.max() <= -1.7 + 0.35 + 1e-3
    assert np.array_equal(grid.heights[land], before[land])
    assert grid.heights[int(150 / 2), 50] == pytest.approx(-4.0), "far from the band, the sea floor stays"
    assert stats["band_cells"] > 0 and stats["path_cells"] > 0


def test_sand_flat():
    """R8h: a sand flat at the height near the center, and the sea floor at the radius."""
    grid, land = _sea_grid()
    cells = terrain.make_sand_flat(grid, land, (60.0, -100.0), 60.0, -1.3)
    assert grid.sample(np.array([60.0]), np.array([100.0]))[0] == pytest.approx(-1.3)
    assert grid.sample(np.array([60.0]), np.array([165.0]))[0] == pytest.approx(-4.0)
    assert grid.heights[0, 0] == 2.0 and cells > 0


def test_roadworks_chain_starts_at_the_bottom():
    """R11a: two ways of a road join at a shared node, and the cut starts at the lowest end."""
    from types import SimpleNamespace as NS

    from geodata import roadworks

    def road(refs, points, heights):
        return NS(name="Hải Đăng", refs=refs, points=np.array(points, dtype=float), heights=heights, width=6.0)

    upper = road([2, 3], [(100, 0), (200, 0)], [10.0, 30.0])
    lower = road([2, 1], [(100, 0), (0, 0)], [10.0, 2.0])
    line = roadworks.chain([upper, lower])
    assert line[0].tolist() == [0.0, 0.0, 2.0] and line[-1].tolist() == [200.0, 0.0, 30.0]
    part = roadworks.cut(line, 150.0)
    assert part[-1][0] == pytest.approx(150.0) and part[-1][2] == pytest.approx(20.0)
    record, problems = roadworks.make({"road": "Hải Đăng", "from": "bottom", "length_m": 150, "widen_m": 3.0,
                                       "planned_end": "2027", "contractor": "X", "sign": "Y", "work_hours": {}},
                                      [upper, lower])
    assert not problems and record["width_m"] == 9.0 and record["length_m"] == pytest.approx(150.0)


def test_small_island_keeps_its_height():
    """The filter of the surface model makes a small hump flat, but not a small island (Hòn Bà)."""
    n = 101
    heights = np.full((n, n), 2.0, dtype=np.float32)
    heights[45:56, 45:56] = 12.0
    no_town = np.zeros((n, n), dtype=bool)
    grid = terrain.Grid(0.0, 0.0, 2.0, heights.copy())
    terrain.remove_buildings(grid, no_town)
    assert grid.heights[50, 50] == pytest.approx(2.0, abs=0.01), "low ground: the hump goes"
    grid = terrain.Grid(0.0, 0.0, 2.0, heights.copy())
    keep = np.zeros((n, n), dtype=bool)
    keep[40:61, 40:61] = True
    terrain.remove_buildings(grid, no_town, keep)
    assert grid.heights[50, 50] == pytest.approx(12.0), "the island keeps its height"


def _sloped_town():
    """A slope of 5 %, with a building of 8 m every 24 m (cells of 2 m)."""
    n = 151
    cols = np.indices((n, n))[1]
    ground = (cols * 2.0 * 0.05).astype(np.float32) + 5.0
    heights = ground.copy()
    for r0 in range(10, n - 10, 12):
        for c0 in range(10, n - 10, 12):
            heights[r0:r0 + 5, c0:c0 + 5] += 8.0
    return ground, heights


def test_the_filter_of_the_buildings_keeps_the_slope_with_no_square_terraces():
    """Report 0009, D-0009-20: the opening cut the slope into flat squares, with
    steps between the squares. The ground of the town keeps its slope, and a
    building goes with no rest (a cone over each building put the places of
    PT-71 in pits)."""
    ground, heights = _sloped_town()
    town = np.ones(heights.shape, dtype=bool)
    grid = terrain.Grid(0.0, 0.0, 2.0, heights.copy())
    terrain.remove_buildings(grid, town)
    inner = (slice(30, 120), slice(30, 120))
    assert np.abs(grid.heights[inner] - ground[inner]).max() < 0.15
    # No flat runs: along a row, the steps of the slope (0.1 m a cell) stay.
    steps = np.diff(grid.heights[inner], axis=1)
    assert (np.abs(steps) < 0.005).mean() < 0.05
    assert np.all(grid.heights <= heights + 1e-4), "the filter never raises the ground"


def test_the_round_window_takes_away_a_block_as_the_square_did():
    """Report 0009, PT-71: a round block of 66 m (a round window of 60 m fits
    in it, and kept it as a plateau) goes, as with the square window of plans
    0005 to 0026 (the round window has the area of the square)."""
    n = 151
    rows, cols = np.indices((n, n))
    heights = np.full((n, n), 5.0, dtype=np.float32)
    heights[(rows - 75) ** 2 + (cols - 75) ** 2 <= 16.5 ** 2] += 3.0
    town = np.ones((n, n), dtype=bool)
    grid = terrain.Grid(0.0, 0.0, 2.0, heights.copy())
    terrain.remove_buildings(grid, town)
    assert grid.heights[75, 75] == pytest.approx(5.0, abs=0.01)


def test_the_filter_of_the_buildings_keeps_the_edge_of_a_bank():
    """Report 0009, D-0009-20: a wide terrace with a bank of 2 m down to the
    sand keeps its edge (a cone cut the edge, and the walk of Bãi Trước came
    0.77 m lower: PT-77). A house on the terrace goes with no rest."""
    n = 151
    cols = np.indices((n, n))[1]
    ground = np.where(cols < 75, 3.0, np.where(cols < 77, 2.0, 1.0)).astype(np.float32)
    heights = ground.copy()
    heights[20:25, 30:35] += 8.0
    grid = terrain.Grid(0.0, 0.0, 2.0, heights.copy())
    terrain.remove_buildings(grid, np.ones(heights.shape, dtype=bool))
    assert np.abs(grid.heights[:, 60:90] - ground[:, 60:90]).max() < 0.01, "the bank keeps its edge"
    assert grid.heights[22, 32] == pytest.approx(3.0, abs=0.01), "the house goes"


def test_the_filter_of_the_buildings_does_not_change_the_bare_earth():
    """Report 0009, D-0009-20: GEDTM30 and DeltaDTM have no buildings, so no opening where they are used."""
    _ground, heights = _sloped_town()
    town = np.ones(heights.shape, dtype=bool)
    bare = np.ones(heights.shape, dtype=np.float32)
    grid = terrain.Grid(0.0, 0.0, 2.0, heights.copy())
    terrain.remove_buildings(grid, town, None, bare)
    assert np.allclose(grid.heights, heights)


def test_the_filter_takes_the_whole_building_out_where_the_bare_earth_blends_in():
    """Report 0009, PT-71: where the weight of the bare earth is 0.5 (its edge
    of 60 m), the filter of the blend took away half of the building of the
    surface model, so a quarter of it stayed (the Grand Cảnh Nam stood in a
    pit). The filter works on Copernicus (under), then the bare earth blends in."""
    n = 101
    flat = np.full((n, n), 5.0, dtype=np.float32)
    surface = flat.copy()
    surface[45:56, 45:56] += 10.0
    bare_model = np.full((n, n), 4.0, dtype=np.float32)
    weight = np.full((n, n), 0.5, dtype=np.float32)
    blend = bare_model * weight + surface * (1.0 - weight)
    grid = terrain.Grid(0.0, 0.0, 2.0, blend.copy())
    terrain.remove_buildings(grid, np.ones((n, n), dtype=bool), None, weight, surface)
    assert grid.heights[50, 50] == pytest.approx(4.5, abs=0.01), "the blend of the bare earth and the ground"


def test_outside_of_a_sharp_bend_is_flat():
    # A road with a bend of 90 degrees on a slope. The cells at the outside of
    # the bend are beside neither segment, and the road must be flat there too.
    cols, rows = 51, 51
    gx = np.arange(cols) * 2.0
    heights = np.tile((0.3 * gx).astype(np.float32), (rows, 1))
    grid = terrain.Grid(x0=0.0, z0=-100.0, step=2.0, heights=heights)
    road = _road(1, "residential", [(20.0, 20.0), (50.0, 50.0), (20.0, 80.0)], width=6.0)
    terrain.flatten_roads(grid, [road], 2.0)
    apex = grid.sample([50.0], [-50.0])[0]
    outside = grid.sample([52.5], [-50.0])[0]
    assert outside == pytest.approx(apex, abs=0.15)


def test_rock_coast_covers_the_tip_and_the_sea_in_front():
    """A rocky cape (report 0005, D-0005-03): the land near the point and the
    sea in front of it are rock, and the land far from the point is not."""
    box = Polygon([(-200, -200), (200, -200), (200, 200), (-200, 200)])
    # A cape: land at the east of x = 0, with a point that goes west to x = -50.
    cape = Polygon([(0, -200), (200, -200), (200, 200), (0, 200), (0, 20), (-50, 0), (0, -20)])
    land = cape.intersection(box)
    rock = coast.rock_coast_area(land, (-50.0, 0.0), 40.0, 15.0)
    assert rock.contains(Polygon([(-45, -1), (-40, -1), (-40, 1), (-45, 1)])), "the tip is rock"
    assert rock.contains(Polygon([(-60, -1), (-58, -1), (-58, 1), (-60, 1)])), "the sea in front of the tip is rock"
    assert not rock.intersects(Polygon([(100, -5), (110, -5), (110, 5), (100, 5)])), "the land far away is not rock"
    assert coast.rock_coast_area(land, (-150.0, 150.0), 20.0, 10.0).is_empty, "no land near the point"


def test_rock_coast_correction():
    data = osm.OsmData()
    osm.apply_corrections(data, [{"action": "rock_coast", "name": "Mũi", "lon": 107.08, "lat": 10.32,
                                  "radius_m": 150, "sea_m": 30, "reason": "a rocky cape"},
                                 {"action": "rock_coast", "lon": 107.0, "lat": 10.0, "radius_m": 1, "sea_m": 1}])
    assert len(data.rock_coasts) == 1 and data.rock_coasts[0]["radius_m"] == 150
    assert len(data.problems) == 1, "a correction without a reason is not used"


def test_island_boulders_are_large():
    """The small islands have large boulders, not only small bumps (report 0005, D-0005-05)."""
    n = 121
    heights = np.full((n, n), 8.0, dtype=np.float32)
    grid = terrain.Grid(0.0, 0.0, 2.0, heights.copy())
    island = np.zeros((n, n), dtype=bool)
    island[10:111, 10:111] = True
    cells = terrain.roughen_islands(grid, island)
    assert cells > 0
    inside = grid.heights[10:111, 10:111] - 8.0
    assert inside.max() > terrain.ISLAND_BOULDER_M * 0.8, "boulders rise more than a meter"
    assert inside.min() > -terrain.ISLAND_BOULDER_M, "the gaps are not deep holes"
    assert np.all(grid.heights[0:5, :] == 8.0), "the ground outside the island does not change"


def test_coast_band_is_the_sea_along_the_coast_between_two_points():
    """The flat rocks along the sea wall (plan 0005, Q6)."""
    land = Polygon([(0, -200), (200, -200), (200, 200), (0, 200)])
    band = coast.coast_band(land, (-5.0, -50.0), (-5.0, 50.0), 20.0)
    assert not band.intersects(Polygon([(1, -1), (5, -1), (5, 1), (1, 1)])), "no land in the band"
    assert band.contains(Polygon([(-15, -1), (-10, -1), (-10, 1), (-15, 1)])), "the sea in front of the coast"
    assert not band.intersects(Polygon([(-15, 100), (-10, 100), (-10, 105), (-15, 105)])), "not past the end point"
    assert band.bounds[0] == pytest.approx(-20.0, abs=0.5)


def test_rock_shelf_is_flat_at_its_height():
    n = 51
    heights = np.full((n, n), -3.0, dtype=np.float32)
    grid = terrain.Grid(0.0, 0.0, 2.0, heights)
    land = np.zeros((n, n), dtype=bool)
    land[:, 40:] = True
    band = np.zeros((n, n), dtype=bool)
    band[10:30, 30:45] = True
    cells = terrain.make_rock_shelf(grid, land, band, -1.0, 0.15)
    assert cells == 20 * 10
    assert np.all(np.abs(grid.heights[10:30, 30:40] + 1.0) <= 0.15 + 1e-6)
    assert np.all(grid.heights[10:30, 40:45] == -3.0), "the land does not change"
    assert np.all(grid.heights[0:10, :] == -3.0)


def test_boats_keep_away_from_the_beach_and_thung_and_stakes():
    """Plan 0005, Q6: boats at least 100 m from the main beach, thúng near the
    sand and beside the boats, and rows of stakes that go away from the coast."""
    projection = Projection.at(107.0, 10.0, 10)
    land = Polygon([(0, -2000), (2000, -2000), (2000, 2000), (0, 2000)])
    beach = Polygon([(0, -200), (40, -200), (40, 200), (0, 200)])

    def ll(x, y):
        lon, lat = projection.map_to_lonlat(x, y)
        return [float(lon), float(lat)]

    square = lambda x0, y0, x1, y1: [ll(x0, y0), ll(x1, y0), ll(x1, y1), ll(x0, y1), ll(x0, y0)]
    spec = {"seed": 3,
            "cargo_ships": {"count": 0, "length_m": [100, 200], "kinds": ["bulk"], "min_spacing_m": 100,
                            "min_floor_m": -3.0, "areas": [{"name": "far", "polygon": square(-3000, -500, -2000, 500)}]},
            "fishing_boats": {"count": 20, "length_m": [8, 12], "min_spacing_m": 10, "min_floor_m": -1.0,
                              "areas": [{"name": "bay", "share": 1.0, "away_from_beach": {"name": "Main", "m": 100},
                                         "polygon": square(-300, -150, -1, 150)}]},
            "basket_boats": {"diameter_m": [1.8, 2.2], "min_spacing_m": 4, "tied_areas": ["bay"], "tied_share": 0.5,
                             "near_sand": [{"name": "sand", "count": 3, "min_floor_m": 0.0,
                                            "polygon": square(-30, -20, -1, 20)}]},
            "fishing_stakes": {"height_m": 1.8, "spacing_m": 2.0, "row_length_m": [30, 40], "min_row_spacing_m": 50,
                               "min_from_coast_m": 20, "max_floor_m": -1.0,
                               "areas": [{"name": "off", "rows": 3, "polygon": square(-200, 500, -30, 900)}]},
            "ferry_pier": {"name": "P", "osm_ways": [], "width_m": 6, "deck_m": 2.8},
            "groynes": {"tags": [["man_made", "groyne"]], "width_m": 4, "height_m": 1.6}}
    floor_at = lambda x, y: max(-4.0, x * 0.05)
    record, problems = sea.make(spec, [], projection, land, floor_at, [("Main", beach)])
    boats = record["fishing_boats"]
    assert len(boats) == 20 and not problems
    for boat in boats:
        x, z = boat["position"]
        assert beach.distance(shapely.Point(x, -z)) >= 100.0 - 0.5, "100 m or more from the beach"
        assert boat["floor_m"] <= -1.0
    baskets = record["basket_boats"]
    assert sum(1 for b in baskets if b["tied_to"] < 0) == 3
    assert any(b["tied_to"] >= 0 for b in baskets), "some thúng are tied beside the boats"
    rows = record["fishing_stakes"]["rows"]
    assert len(rows) == 3
    for row in rows:
        first, last = row["stakes"][0], row["stakes"][-1]
        assert last[0] < first[0], "the row goes away from the coast (west)"
        assert all(p[2] <= 0.0 for p in row["stakes"])


def test_intertidal_height_is_the_sea_level_where_the_pixel_becomes_wet():
    """R8g, R18: made-up images and tide levels. A pixel at the height e is wet
    when the sea is above e. Clouds hide some images. The method finds e."""
    from geodata import intertidal
    rng = np.random.default_rng(4)
    tides = rng.uniform(-2.2, 1.4, 120)
    truth = np.array([-1.5, -0.4, 0.3, 0.9, 5.0, -9.0])  # the last two are always dry and always wet
    observations = np.where(tides[:, None] > truth[None, :], intertidal.WET, intertidal.DRY).astype(np.int8)
    observations[rng.uniform(size=observations.shape) < 0.3] = intertidal.UNCLEAR  # clouds
    # Some wrong observations (a wave, a wet sand).
    wrong = rng.uniform(size=observations.shape) < 0.04
    observations[wrong & (observations != intertidal.UNCLEAR)] ^= 1
    heights, clear = intertidal.elevations(tides, observations)
    assert np.all(clear > 60)
    assert np.allclose(heights[:4], truth[:4], atol=0.12), heights
    assert np.isnan(heights[4]) and np.isnan(heights[5]), "no value above the highest or below the lowest tide"
    few = observations.copy()
    dry_at_first = np.flatnonzero(few[:, 0] == intertidal.DRY)
    few[dry_at_first[4:], 0] = intertidal.UNCLEAR
    assert np.isnan(intertidal.elevations(tides, few)[0][0]), "4 dry images are too few"
    # A low pixel that is dry in only 5 images (the lowest tides) gets a value:
    # the old share filter (8 %) stopped the data at about -1.55 m (D-0005-06).
    low_tides = np.concatenate([np.full(5, -2.0), rng.uniform(-1.4, 1.4, 115)])
    low = np.where(low_tides[:, None] > -1.8, intertidal.WET, intertidal.DRY).astype(np.int8)
    height = intertidal.elevations(low_tides, low)[0][0]
    assert height == pytest.approx(-1.7, abs=0.15), height


def test_one_image_for_each_time():
    """D-0005-06: an image in two processing versions counts one time, the newest."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("intertidal_script", ROOT / "tools" / "geo" / "intertidal.py")
    script = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(script)
    items = [{"id": "S2A_48PYS_20190518_0_L2A", "properties": {"datetime": "2019-05-18T03:17:01.123Z"}},
             {"id": "S2A_48PYS_20190518_1_L2A", "properties": {"datetime": "2019-05-18T03:17:01.456Z"}},
             {"id": "S2B_48PYS_20190513_0_L2A", "properties": {"datetime": "2019-05-13T03:17:00Z"}}]
    kept = script.one_for_each_time(items)
    assert [item["id"] for item in kept] == ["S2B_48PYS_20190513_0_L2A", "S2A_48PYS_20190518_1_L2A"]


def test_intertidal_observation_and_clouds():
    from geodata import intertidal
    green = np.array([[1000, 1000, 1000]], dtype=np.uint16)
    nir = np.array([[200, 3000, 200]], dtype=np.uint16)
    scl = np.array([[6, 4, 9]], dtype=np.uint8)  # water, vegetation, cloud
    assert intertidal.observe(green, nir, scl).tolist() == [[intertidal.WET, intertidal.DRY, intertidal.UNCLEAR]]


def test_sea_floor_from_data():
    """R8g, D-0005-06: the intertidal heights near the coast. Beyond the edge of
    the data the floor goes down at once, at the slope of the data at its edge,
    and never flatter than MIN_EDGE_SLOPE, to the GEBCO depth."""
    n = 400
    grid = terrain.Grid(0.0, 0.0, 2.0, np.zeros((n, n), dtype=np.float32))
    land = np.zeros((n, n), dtype=bool)
    land[:, :20] = True
    terrain.shape_coast(grid, land, np.zeros((n, n), dtype=bool))
    intertidal = np.full((n, n), np.nan, dtype=np.float32)
    # Data from -0.6 m at the water line down to -1.65 m at 70 m (35 cells).
    cols = np.arange(20, 55)
    intertidal[:, 20:55] = (-0.6 - (cols - 20) * 2.0 / 65.0)[None, :]
    gebco = np.full((n, n), -8.0, dtype=np.float32)
    stats, data = terrain.sea_floor_from_data(grid, land, intertidal, gebco)
    assert stats["intertidal_cells"] == n * 35 and data[200, 30] and not data[200, 60]
    row = grid.heights[200]
    assert row[40] == pytest.approx(-0.6 - 20 * 2.0 / 65.0, abs=0.05), "the data"
    edge = row[54]
    assert row[54 + 25] <= edge - 0.5, "50 m beyond the edge, the floor is 0.5 m lower or more"
    assert row[54 + 25] == pytest.approx(edge - 50.0 / 65.0, abs=0.12), "the slope of the data goes on"
    assert row[350] < -6.0, "far out, the GEBCO depth"
    assert np.all(np.diff(row[54:400]) <= 1e-4), "the floor goes down from the edge of the data"
    assert np.all(grid.heights[:, :20] >= terrain.LAND_MIN_HEIGHT), "the land does not change"
    step = np.abs(np.diff(grid.heights[200, 15:40]))
    assert step.max() <= terrain.COAST_RAMP * grid.step + 0.05, "no step at the coastline"


def test_sea_floor_flat_data_goes_down_at_the_least_slope():
    """D-0005-06: flat data does not make a flat shelf: never flatter than 1 m in 60 m."""
    n = 300
    grid = terrain.Grid(0.0, 0.0, 2.0, np.zeros((n, n), dtype=np.float32))
    land = np.zeros((n, n), dtype=bool)
    land[:, :20] = True
    terrain.shape_coast(grid, land, np.zeros((n, n), dtype=bool))
    intertidal = np.full((n, n), np.nan, dtype=np.float32)
    intertidal[:, 20:60] = -1.6
    stats, _ = terrain.sea_floor_from_data(grid, land, intertidal, None)
    row = grid.heights[150]
    assert row[60 + 30] <= -1.6 - 60.0 * terrain.MIN_EDGE_SLOPE + 0.05
    assert row[280] == pytest.approx(-terrain.SEA_FLOOR_DEPTH, abs=0.01)


def test_sea_floor_small_groups_make_no_shelf():
    """D-0005-06: a few scattered pixels near a coast (around Hòn Bà) make no shelf."""
    n = 200
    grid = terrain.Grid(0.0, 0.0, 2.0, np.zeros((n, n), dtype=np.float32))
    land = np.zeros((n, n), dtype=bool)
    land[90:110, 90:110] = True
    terrain.shape_coast(grid, land, np.zeros((n, n), dtype=bool))
    before = grid.heights.copy()
    intertidal = np.full((n, n), np.nan, dtype=np.float32)
    intertidal[80:85, 100:105] = -0.5  # 25 cells of 2 m: 100 m2
    stats, data = terrain.sea_floor_from_data(grid, land, intertidal, None)
    assert stats["intertidal_cells"] == 0 and not data.any()
    assert grid.heights[60, 100] <= before[60, 100] + 1e-4, "no new shallow ground"


def test_sea_floor_ignores_far_spots_and_shallow_gebco():
    """A boat at anchor looks dry in some images: a spot far out makes no shoal.
    GEBCO near the coast has the land in its cells: it does not make the floor shallow."""
    n = 400
    grid = terrain.Grid(0.0, 0.0, 2.0, np.zeros((n, n), dtype=np.float32))
    land = np.zeros((n, n), dtype=bool)
    land[:, :20] = True
    terrain.shape_coast(grid, land, np.zeros((n, n), dtype=bool))
    intertidal = np.full((n, n), np.nan, dtype=np.float32)
    intertidal[200:204, 250:254] = -1.0  # a boat 460 m out
    gebco = np.full((n, n), -1.0, dtype=np.float32)
    stats, _ = terrain.sea_floor_from_data(grid, land, intertidal, gebco)
    assert stats["intertidal_cells"] == 0
    assert grid.heights[202, 252] <= -terrain.SEA_FLOOR_DEPTH + 0.01, "no shoal at the boat"


def test_sea_floor_keeps_the_rock_band():
    """Q14: the rock band of Hòn Bà keeps its own heights in the floor from data."""
    n = 200
    grid = terrain.Grid(0.0, 0.0, 2.0, np.zeros((n, n), dtype=np.float32))
    land = np.zeros((n, n), dtype=bool)
    land[:, :10] = True
    terrain.shape_coast(grid, land, np.zeros((n, n), dtype=bool))
    keep = np.zeros((n, n), dtype=bool)
    keep[90:110, 40:60] = True
    grid.heights[keep] = -1.7
    intertidal = np.full((n, n), -0.5, dtype=np.float32)
    terrain.sea_floor_from_data(grid, land, intertidal, None, keep)
    assert np.allclose(grid.heights[keep], -1.7), "the band keeps its heights"
    assert grid.heights[20, 50] == pytest.approx(-0.5, abs=0.05), "the data elsewhere"


def test_water_beside_the_rock_path():
    """D-0005-06: beside the middle of the Hòn Bà path the floor is low, so the path is the only dry way."""
    n = 200
    grid = terrain.Grid(0.0, 0.0, 2.0, np.full((n, n), -1.7, dtype=np.float32))
    land = np.zeros((n, n), dtype=bool)
    land[:, :10] = True
    land[:, 190:] = True
    # The path goes from x = 20 to x = 380 at map y = -200 (the middle row), the band is 30 m wide.
    line = LineString([(20.0, -200.0), (380.0, -200.0)])
    band = line.buffer(15.0)
    changed = terrain.water_beside_path(grid, land, line, band, -2.6, 45.0, 25.0)
    assert changed.any()
    row_path, col_mid = 100, 100
    assert grid.heights[row_path, col_mid] == pytest.approx(-1.7), "the band does not change"
    assert grid.heights[row_path + 15, col_mid] <= -2.6 + 1e-4, "30 m beside the path: deep water"
    assert grid.heights[row_path + 15, 12] == pytest.approx(-1.7), "near the land: no change"
    assert grid.heights[row_path + 40, col_mid] == pytest.approx(-1.7), "far from the path: no change"


def test_rocky_coast_has_boulders():
    """D-0005-03: the rocky cape has boulders on the land and in the sea."""
    n = 120
    grid = terrain.Grid(0.0, 0.0, 2.0, np.full((n, n), -0.5, dtype=np.float32))
    rocks = np.zeros((n, n), dtype=bool)
    rocks[20:100, 20:100] = True
    assert terrain.roughen_rocks(grid, rocks) == 80 * 80
    inside = grid.heights[30:90, 30:90] + 0.5
    assert inside.max() > 1.0, "boulders rise more than 1 m"
    assert np.all(grid.heights[:20, :] == -0.5), "the ground outside does not change"


def test_inside_ways_clear_the_area_in_a_closed_way():
    # Report 0020, the re-check of 2026-11-05: no trees inside the gravel ring at the top of Núi Nhỏ.
    from types import SimpleNamespace

    from geodata import clearings

    ring = np.array([[0.0, 0.0], [20.0, 0.0], [20.0, 20.0], [0.0, 20.0], [0.0, 2.0]])
    roads_in = [SimpleNamespace(id=7, width=3.5, points=ring), SimpleNamespace(id=8, width=3.5, points=ring + 100.0)]
    shapes = clearings.inside_shapes(roads_in, {"inside_ways": [7], "margin_m": 2.0})
    assert len(shapes) == 1
    assert shapes[0].contains(shapely.geometry.Point(10.0, 10.0))
    assert not shapes[0].contains(shapely.geometry.Point(110.0, 110.0))
    assert clearings.inside_shapes(roads_in, {}) == []
    # Only the points of the way near a landmark make the ring (map z is the opposite of game z).
    near = {"top": {"found": True, "position": [10.0, -10.0]}}
    part = clearings.inside_shapes(roads_in, {"inside_ways": [{"way": 7, "near": "top", "within_m": 15.0}]}, near)
    assert len(part) == 1 and part[0].contains(shapely.geometry.Point(10.0, 10.0))


def test_a_hill_hides_the_top_of_a_place():
    # Plan 0008, R8: a ray from the eye to the top of the place is blocked by higher ground.
    from geodata import visibility

    def ground(x, z):
        return 30.0 if 40.0 < x < 60.0 else 0.0

    eye = [0.0, 1.6, 0.0]
    assert visibility.seen_part(eye, [100.0, 0.0, 0.0], 36.0, ground) < 1.0
    assert visibility.seen_part(eye, [100.0, 0.0, 0.0], 36.0, lambda x, z: 0.0) == 1.0
    assert visibility.seen_part(eye, [100.0, 0.0, 0.0], 18.0, ground) == 0.0


def test_the_known_places_clear_their_outline_and_stairs():
    # Plan 0008, R5: the outline, the plaza, and the stairs of a place, plus 3 m.
    from types import SimpleNamespace

    from geodata import clearings

    landmarks_in = [
        {"id": "statue", "place": {"status": "Source", "sizes": {"plaza_radius": {"value": 10.0}}, "stairs": [5]}},
        {"id": "temple", "place": {"status": "Check"}},
    ]
    found = {"statue": {"found": True, "position": [0.0, 0.0], "outline": [[-2, -2], [2, -2], [2, 2], [-2, 2]]},
             "temple": {"found": True, "position": [100.0, 0.0], "outline": [[98, -2], [102, -2], [102, 2], [98, 2]]}}
    stairs = SimpleNamespace(id=5, width=2.0, points=np.array([[0.0, -10.0], [0.0, -40.0]]))
    shapes = clearings.known_place_shapes(landmarks_in, found, [stairs], 3.0)
    union = shapely.union_all(shapes)
    assert union.contains(shapely.geometry.Point(12.0, 0.0))
    assert union.contains(shapely.geometry.Point(0.0, -35.0))
    assert not union.contains(shapely.geometry.Point(100.0, 0.0)), "a place with Check clears nothing"


def test_the_ground_under_steps_has_no_part_steeper_than_the_grade():
    from geodata import terrain
    # A stair: flat for 30 m, then up 30 m in 35 m (0.86), then flat.
    s = np.arange(0.0, 100.0, 1.0)
    h = np.where(s < 30, 0.0, np.where(s < 65, (s - 30) * 0.857, 30.0))
    out = terrain.limit_grade_exact(h, np.diff(s), 0.5, 8.0)
    assert np.max(np.abs(np.diff(out))) <= 0.5 + 1e-9
    assert np.max(np.abs(out - h)) <= 8.0 + 1e-9
    # The cut and the fill are equal: the middle of the steep part stays.
    assert abs(out[47] - h[47]) < 0.5


def test_the_ground_under_steps_keeps_its_ends():
    from geodata import terrain
    s = np.arange(0.0, 40.0, 0.5)
    h = np.where(s < 10, 0.0, np.where(s < 25, (s - 10) * 0.9, 13.5))
    out = terrain.limit_grade_exact(h, np.diff(s), 0.5, 8.0, keep_ends=True)
    assert abs(out[0] - h[0]) < 1e-9 and abs(out[-1] - h[-1]) < 1e-9
    assert np.max(np.abs(np.diff(out))) <= 0.5 * 0.5 + 1e-9


def test_each_map_of_the_build_has_a_keep_import():
    """Report 0009, D-0009-10: a PNG in data/geo/build/ with no import file is a
    texture for Godot, and Godot writes a new import file in the working copy.
    Each map there keeps its bytes (importer="keep")."""
    from pathlib import Path
    build = Path(__file__).resolve().parents[3] / "data" / "geo" / "build"
    missing = [p.name for p in sorted(build.glob("*.png"))
               if not Path(str(p) + ".import").exists()
               or 'importer="keep"' not in Path(str(p) + ".import").read_text(encoding="utf-8")]
    assert not missing, f"no import file with importer=\"keep\": {missing}"


def test_a_road_comes_to_the_height_of_a_junction_with_a_ramp():
    """Report 0026, Q14: a road that takes the height of a more important road
    at a junction comes to it over JUNCTION_BLEND_M, not with a step."""
    spacing = np.full(30, 2.0)
    profile = np.full(31, 13.0)
    raw = profile.copy()
    raw[-1] = 12.0
    fixed = np.zeros(31, dtype=bool)
    fixed[-1] = True
    out = terrain.blend_to_fixed(profile, raw, fixed, spacing, terrain.JUNCTION_BLEND_M)
    assert out[-1] == pytest.approx(12.0)
    grades = np.abs(np.diff(out)) / 2.0
    assert grades.max() <= 1.5 / terrain.JUNCTION_BLEND_M + 1e-6, "the drop of 1 m spreads over the blend"
    assert np.abs(np.diff(grades)).max() < 0.01, "no kink in the ramp"
    assert out[0] == pytest.approx(13.0), "60 m from the junction the road keeps its own height"


def test_the_two_ways_of_a_street_with_a_median_have_one_height():
    """Report 0026, D-0026-11: the two ways of Quang Trung were 2.8 m apart in
    height across a median of 4 m. The two ways of a street take the mean."""
    cols, rows = 61, 61
    gx = np.arange(cols) * 2.0
    # The ground climbs 0.5 m for each meter to the east: way B (x 70) is 6 m higher than way A (x 58).
    heights = np.tile((0.5 * gx).astype(np.float32), (rows, 1))
    grid = terrain.Grid(x0=0.0, z0=-120.0, step=2.0, heights=heights)
    a = _road(1, "primary", [(58.0, 10.0), (58.0, 110.0)], width=8.0)
    b = _road(2, "primary", [(70.0, 110.0), (70.0, 10.0)], width=8.0)
    for road in (a, b):
        road.name = "Quang Trung"
        road.oneway = True
    assert terrain.find_twins([a, b]) == 1
    terrain.flatten_roads(grid, [a, b], 2.0)
    ya = grid.sample([58.0], [-60.0])[0]
    yb = grid.sample([70.0], [-60.0])[0]
    assert abs(ya - yb) < 0.2, f"the two ways are at one height: {ya:.2f} and {yb:.2f}"


def test_a_road_is_flat_to_its_edge():
    """Report 0026, D-0026-11: the ground under a road is flat to its edge, also
    between two samples of the grid (it was 0.15 m lower at the edge)."""
    cols, rows = 41, 41
    gx = np.arange(cols) * 2.0
    heights = np.tile((0.3 * gx).astype(np.float32), (rows, 1))
    grid = terrain.Grid(x0=0.0, z0=-80.0, step=2.0, heights=heights)
    road = _road(1, "primary", [(41.0, 0.0), (41.0, 80.0)], width=10.0)
    terrain.flatten_roads(grid, [road], 2.0)
    middle = grid.sample([41.0], [-40.0])[0]
    for x in (36.3, 36.9, 45.1, 45.7):
        assert grid.sample([x], [-40.0])[0] == pytest.approx(middle, abs=0.02), f"at x {x}"


def test_a_twin_road_takes_the_height_of_a_junction():
    """The mean height of the two ways of a street does not change the height
    at a junction with a more important road (it made a step of 1.27 m)."""
    profile = np.full(31, 13.0)
    raw = np.full(31, 13.0)
    raw[-1] = 11.0
    fixed = np.zeros(31, dtype=bool)
    fixed[-1] = True
    out = terrain.blend_to_fixed(profile, raw, fixed, np.full(30, 2.0), terrain.JUNCTION_BLEND_M)
    assert out[-1] == pytest.approx(11.0)
    assert np.abs(np.diff(out)).max() < 0.2


def test_a_road_from_a_fixed_junction_is_not_steeper_than_the_grade():
    """PT-36: after a fixed point (a junction), the profile of a steep road
    comes under the grade, also where the ground falls fast."""
    profile = np.array([41.13, 40.6, 39.0, 37.0, 35.5, 34.0, 33.0, 32.5])
    spacing = np.full(len(profile) - 1, 3.2)
    fixed = np.zeros(len(profile), dtype=bool)
    fixed[0] = True
    result = terrain.limit_grade(profile, spacing, 0.25, fixed=fixed)
    assert result[0] == pytest.approx(41.13)
    assert np.max(np.abs(np.diff(result)) / spacing) <= 0.25 + 1e-6


def test_a_sample_with_a_mask_takes_only_the_set_cells():
    """PT-36, run 3: a fixed point at the edge of the round end of a road takes
    the height of the set surface, not a mean with the lower ground."""
    heights = np.full((4, 4), 35.5, dtype=np.float32)
    heights[:, :2] = 41.13
    mask = np.zeros((4, 4), dtype=bool)
    mask[:, :2] = True
    grid = terrain.Grid(x0=0.0, z0=0.0, step=2.0, heights=heights)
    assert grid.sample(np.array([2.8]), np.array([1.0]))[0] < 39.5
    assert grid.sample(np.array([2.8]), np.array([1.0]), mask=mask)[0] == pytest.approx(41.13)
    # A point with no set cell takes the bilinear height.
    assert grid.sample(np.array([5.0]), np.array([1.0]), mask=mask)[0] == pytest.approx(35.5)


def test_the_town_profile_counts_the_land_away_from_the_sea():
    """Report 0009, D-0009-20: the bank at the coastline is not a step of the town."""
    from geodata import groundreport
    n = 101
    cols = np.indices((n, n))[1]
    land = cols >= 30
    after = np.where(land, 3.0 + cols * 0.02, -1.0).astype(np.float32)
    before = np.where(land, 3.0 + (cols // 10) * 0.2, -1.0).astype(np.float32)
    grid = terrain.Grid(0.0, -200.0, 2.0, after.copy())
    profile = groundreport.town_profile(grid, before, {"north_m": 100.0, "length_m": 190.0}, (100.0, 0.0), land)
    assert profile["step_after"] < 0.05, "no step of the sea bank"
    assert 0.05 < profile["step_before"] < 1.0, "the terraces count, the bank does not"
    assert profile["flat_after"] < 0.05 < profile["flat_before"]


def test_no_tree_stands_on_the_edge_of_the_sand():
    """Report 0009, PT-53: a tree of a rule stood on the edge of the outline of
    Bãi Trước (0.00 m from it). The build tested "in the beach" (the edge is
    out), the game "in the outline" (the edge is in). A tree keeps BEACH_GAP_M
    from the sand."""
    from geodata import trees
    land = shapely.Polygon([(-100, -100), (100, -100), (100, 100), (-100, 100)])
    beach = shapely.Polygon([(0, -50), (50, -50), (50, 50), (0, 50)])
    place = trees._Place(land, [beach], [], 3.0)
    assert not place.free(np.array([0.0, 10.0]), 1.0), "on the edge of the sand"
    assert not place.free(np.array([-0.5, 20.0]), 1.0), "less than BEACH_GAP_M from the sand"
    assert place.free(np.array([-trees.BEACH_GAP_M - 0.1, 30.0]), 1.0)


def test_the_showcase_keeps_the_filter_of_phase_1b():
    """Report 0009, D-0009-20: the parts, models, and checks of the showcase of
    plan 0026 were made on the ground of phase 1b (the square window, also on
    the bare earth). In the area of the showcase (old: 1) the ground is that
    ground; outside it (old: 0) the new filter."""
    n = 101
    rows, cols = np.indices((n, n))
    surface = (5.0 + 3.0 * np.exp(-(((rows - 50) * 2.0) ** 2 + ((cols - 50) * 2.0) ** 2) / (2 * 12.0 ** 2))
               ).astype(np.float32)
    town = np.ones((n, n), dtype=bool)
    bare = np.full((n, n), 1.0, dtype=np.float32)
    before = terrain.square_opening(terrain.Grid(0.0, 0.0, 2.0, surface.copy()), town)
    inside = terrain.Grid(0.0, 0.0, 2.0, surface.copy())
    terrain.remove_buildings(inside, town, None, bare, surface, np.ones((n, n), dtype=np.float32))
    assert np.allclose(inside.heights, before, atol=1e-4)
    outside = terrain.Grid(0.0, 0.0, 2.0, surface.copy())
    terrain.remove_buildings(outside, town, None, bare, surface, np.zeros((n, n), dtype=np.float32))
    assert np.allclose(outside.heights, surface, atol=1e-4), "no filter on the bare earth"

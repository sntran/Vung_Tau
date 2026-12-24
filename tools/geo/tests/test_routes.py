"""Tests for the graph of the roads and the routes of the traffic (plan 0032, D6, R4)."""

import json
import random
from pathlib import Path

import numpy as np

from geodata import roads, routes

REPO = Path(__file__).resolve().parents[3]

# A cross in map (x, y): "Phố A" (two-way, 12 m) from west to east, "Phố B" (one-way to the north, 6 m)
# through it at x = 100, and a hẻm off Phố A at x = 50 that is not one of the streets.
CONFIG = {
    "groups": [{"about": "the test cross", "box": [-10.0, 210.0, -210.0, 110.0], "streets": ["Phố A", "Phố B"]}],
    "kinds": {"primary": 4.0, "secondary": 3.0, "tertiary": 2.0, "residential": 1.0, "alley": 0.5},
    "hem": 0.5,
    "side_m": 30.0,
    "connect_m": 150.0,
    "straight_deg": 30.0,
    "straight": 3.0,
    "same_name": 2.0,
}


def _road(rid, name, kind, nodes, refs, width, oneway=False, reverse=False, hem=False):
    node_points = np.array(nodes, dtype=float)
    road = roads.Road(id=rid, type=kind, name=name, width=width, width_source="table", surface="", hem=hem,
                      sidewalk="", oneway=oneway, lanes=0, bridge=False, tunnel=False, refs=list(refs),
                      node_points=node_points, points=roads.densify(node_points, 4.0), oneway_reverse=reverse)
    road.heights = [1.0] * len(road.points)
    return road


def _cross(b_reverse=False):
    a = _road(1, "Phố A", "secondary", [(0, 0), (50, 0), (100, 0), (200, 0)], [10, 13, 11, 12], 12.0)
    b_nodes = [(100, -100), (100, 0), (100, 100)]
    b = _road(2, "Phố B", "residential", b_nodes, [20, 11, 21], 6.0, oneway=True, reverse=b_reverse)
    hem = _road(3, "Hẻm 7", "residential", [(50, 0), (50, 20), (50, 120)], [13, 31, 32], 3.0, hem=True)
    path = _road(4, "", "footway", [(150, 0), (150, -50)], [40, 41], 2.0)
    return [a, b, hem, path]


def _nearest(point, line):
    """The distance of a point (x, z) to a polyline of points (x, z), and the distance along the line of the
    nearest place."""
    p, d = line[:-1], np.diff(line, axis=0)
    lengths = np.linalg.norm(d, axis=1)
    t = np.clip(np.einsum("ij,ij->i", point - p, d) / np.maximum(lengths, 1e-12) ** 2, 0.0, 1.0)
    dist = np.linalg.norm(point - (p + t[:, None] * d), axis=1)
    best = int(np.argmin(dist))
    return float(dist[best]), float(lengths[:best].sum() + t[best] * lengths[best])


def _distance_to_line(point, line):
    return _nearest(point, line)[0]


def _tangent(point, line):
    """The direction of a polyline at the nearest place to a point."""
    p, d = line[:-1], np.diff(line, axis=0)
    lengths = np.linalg.norm(d, axis=1)
    t = np.clip(np.einsum("ij,ij->i", point - p, d) / np.maximum(lengths, 1e-12) ** 2, 0.0, 1.0)
    dist = np.linalg.norm(point - (p + t[:, None] * d), axis=1)
    dist[lengths < 1e-9] = np.inf
    return d[int(np.argmin(dist))]


def _game_line(road):
    """The center line of a Road in game (x, z)."""
    return np.column_stack([road.points[:, 0], -road.points[:, 1]])


def _walks(record, count=200, steps=40, seed=3):
    """Random routes: each starts on a random edge and takes the next edges by their chances."""
    rng = random.Random(seed)
    edges = record["edges"]
    walks = []
    for _ in range(count):
        edge = rng.choice(edges)
        walk = [edge]
        for _ in range(steps):
            if not edge["next"]:
                break
            ids, chances = zip(*edge["next"])
            edge = edges[rng.choices(ids, weights=chances)[0]]
            walk.append(edge)
        walks.append(walk)
    return walks


def check_record(record, by_id):
    """The checks of R4 on a routes record: each route stays on its roads, and a one-way road has one
    direction. by_id gives the center line (game x, z), the width, and the one-way direction of a road."""
    edges = record["edges"]
    nodes = record["nodes"]
    assert edges and nodes
    for i, edge in enumerate(edges):
        assert edge["id"] == i
        line, width, _one_way = by_id[edge["road"]]
        lane = np.array([(p[0], p[2]) for p in edge["points"]])
        assert len(lane) >= 2
        for point in lane:
            assert _distance_to_line(point, line) <= width / 2.0 + 0.05, (edge["road"], point.tolist())
        start, end = np.array(nodes[edge["from"]]["pos"]), np.array(nodes[edge["to"]]["pos"])
        # The lane starts and ends beside its nodes, at most half the width away.
        assert np.linalg.norm(lane[0] - start) <= width / 2.0 + 0.05
        assert np.linalg.norm(lane[-1] - end) <= width / 2.0 + 0.05
        if edge["next"]:
            assert abs(sum(c for _e, c in edge["next"]) - 1.0) < 1e-6
            assert all(c > 0 for _e, c in edge["next"])
        for other, _chance in edge["next"]:
            assert edges[other]["from"] == edge["to"]
    # A one-way road has one direction: each of its lanes goes the way of the road.
    for edge in edges:
        line, _width, one_way = by_id[edge["road"]]
        if one_way == 0:
            continue
        lane = np.array([(p[0], p[2]) for p in edge["points"]])
        # The step of the lane in its middle against the direction of the road at the nearest place (a ring
        # road starts and ends at the same point, so the distance along it does not tell the direction).
        mid = (len(lane) - 2) // 2
        step = lane[mid + 1] - lane[mid]
        forward = float(np.dot(step, _tangent((lane[mid] + lane[mid + 1]) / 2.0, line))) > 0.0
        assert forward == (one_way > 0), edge["road"]
    for walk in _walks(record):
        for a, b in zip(walk[:-1], walk[1:]):
            assert b["from"] == a["to"]
            # No U-turn when the junction has another way.
            if len(a["next"]) > 1:
                # The two parts of a ring between the same two nodes are not a U-turn.
                back = b["road"] == a["road"] and b["from"] == a["to"] and b["to"] == a["from"]
                assert not (back and _turn_cos(a, b) < -0.9), (a["road"], a["id"], b["id"])


def _turn_cos(a, b):
    """The cosine of the turn from the end of the lane a into the lane b."""
    p, q = np.array(a["points"])[:, [0, 2]], np.array(b["points"])[:, [0, 2]]
    d, e = p[-1] - p[-2], q[1] - q[0]
    return float(d @ e / max(np.linalg.norm(d) * np.linalg.norm(e), 1e-9))


def _by_id(road_list):
    return {r.id: (_game_line(r), r.width, (-1 if r.oneway_reverse else 1) if r.oneway else 0) for r in road_list}


def test_routes_of_a_cross_stay_on_their_roads():
    road_list = _cross()
    record = routes.make(CONFIG, road_list)
    check_record(record, _by_id(road_list))


def test_the_lanes_of_a_street_with_a_known_asphalt_are_between_its_curbs():
    """Plan 0032, Q5: 12 m from curb to curb in a road of 16 m (a sidewalk of
    2 m on each side): each lane is 3 m from the middle, and 6 m wide."""
    road_list = _cross()
    road_list[0].width, road_list[0].asphalt = 16.0, 12.0
    record = routes.make(CONFIG, road_list)
    lanes = [e for e in record["edges"] if e["road"] == 1]
    assert lanes and all(e["half"] == 3.0 and e["width"] == 16.0 for e in lanes)
    for lane in lanes:
        for x, _h, z in lane["points"]:
            assert abs(abs(z) - 3.0) < 0.01, (x, z)


def test_the_footway_and_the_far_part_of_the_hem_are_not_routes():
    record = routes.make(CONFIG, _cross())
    assert {e["road"] for e in record["edges"]} == {1, 2, 3}
    hem = [e for e in record["edges"] if e["road"] == 3]
    # The hẻm is a side road: it is in the graph for side_m (30 m, to the next point of 4 m), and its end is an
    # exit.
    assert 30.0 <= max(max(abs(p[2]) for p in e["points"]) for e in hem) <= 34.0 + 1e-6
    exits = {n["id"] for n in record["nodes"] if n["exit"]}
    assert any(e["to"] in exits for e in hem)


def test_a_two_way_road_has_two_lanes_on_the_right_and_a_one_way_road_one():
    record = routes.make(CONFIG, _cross())
    a = [e for e in record["edges"] if e["road"] == 1]
    b = [e for e in record["edges"] if e["road"] == 2]
    assert len(b) == 2  # one edge south of the junction and one north of it, both to the north
    assert all(e["points"][-1][2] < e["points"][0][2] for e in b)  # to the north is to -z
    assert all(abs(p[0] - 100.0) < 1e-6 for e in b for p in e["points"])  # the middle of a one-way road
    east = [e for e in a if e["points"][-1][0] > e["points"][0][0]]
    west = [e for e in a if e["points"][-1][0] < e["points"][0][0]]
    assert len(east) == len(west) == 3
    # To the east, the right side is the south (+z); the lane is a quarter of the width from the middle.
    assert all(abs(p[2] - 3.0) < 1e-6 for e in east for p in e["points"])
    assert all(abs(p[2] + 3.0) < 1e-6 for e in west for p in e["points"])
    assert all(e["half"] == 3.0 for e in a) and all(e["half"] == 3.0 for e in b)
    assert all(p[1] == 1.0 for e in record["edges"] for p in e["points"])


def test_a_reverse_one_way_road_goes_against_its_points():
    road_list = _cross(b_reverse=True)
    record = routes.make(CONFIG, road_list)
    check_record(record, _by_id(road_list))
    b = [e for e in record["edges"] if e["road"] == 2]
    assert all(e["points"][-1][2] > e["points"][0][2] for e in b)


def test_the_chances_at_the_junction_prefer_the_same_street_straight_on():
    record = routes.make(CONFIG, _cross())
    edges = record["edges"]
    junction = next(n["id"] for n in record["nodes"] if n["junction"] and abs(n["pos"][0] - 100.0) < 1e-6)
    into = next(e for e in edges if e["road"] == 1 and e["to"] == junction and e["points"][-1][0] > e["points"][0][0])
    chances = {(edges[o]["road"], edges[o]["points"][-1][0] > edges[o]["points"][0][0]): c for o, c in into["next"]}
    # East on Phố A: straight on (3 x 3 x 2 = 18) or left into Phố B to the north (1); no U-turn, and no way
    # into the south part of Phố B (it comes to the junction).
    assert set(chances) == {(1, True), (2, False)}
    assert abs(chances[(1, True)] - 18.0 / 19.0) < 1e-3


def test_a_dead_end_lets_the_vehicle_turn_back():
    a = _road(1, "Phố A", "secondary", [(0, 0), (100, 0)], [10, 11], 12.0)
    b = _road(2, "Phố B", "residential", [(100, 0), (100, 100)], [11, 21], 6.0, oneway=True, reverse=True)
    record = routes.make(CONFIG, [a, b])
    edges = record["edges"]
    # At node 11 Phố B only comes in, so a vehicle from Phố B turns onto Phố A (to the west), and a vehicle that
    # goes east on Phố A turns back: it has no other way.
    east = next(e for e in edges if e["road"] == 1 and e["points"][-1][0] > e["points"][0][0])
    (back, chance), = east["next"]
    assert edges[back]["road"] == 1 and edges[back]["points"][-1][0] < edges[back]["points"][0][0]
    assert chance == 1.0


def test_the_small_build_has_routes(small_build):
    record = routes.read(small_build / "routes.json")
    road_records = json.loads((small_build / "roads.json").read_text(encoding="utf-8"))["roads"]
    names = {e["name"] for e in record["edges"]}
    assert "Quang Trung" in names
    check_record(record, _record_lines(road_records))


def test_the_lanes_of_ba_cu_are_on_its_asphalt():
    """Plan 0032, Q5 (my answer of 2026-12-21): Ba Cu is 12 m from curb to curb."""
    build = REPO / "data" / "geo" / "build"
    road_records = json.loads((build / "roads.json").read_text(encoding="utf-8"))["roads"]
    ba_cu = {r["id"]: r for r in road_records if r["name"] == "Ba Cu"}
    assert ba_cu
    for r in ba_cu.values():
        assert r.get("asphalt") == 12.0 and r["width"] == 16.0 and r["sidewalk"] == "both", r["id"]
    lanes = [e for e in routes.read(build / "routes.json")["edges"] if e["road"] in ba_cu]
    assert lanes
    for lane in lanes:
        line = np.array([(p[0], p[2]) for p in ba_cu[lane["road"]]["points"]])
        for x, _h, z in lane["points"]:
            assert _distance_to_line(np.array([x, z]), line) + lane["half"] <= 6.0 + 0.1, (lane["id"], x, z)


def _record_lines(road_records):
    out = {}
    for r in road_records:
        line = np.array([(p[0], p[2]) for p in r["points"]])
        one_way = 0
        if r["oneway"]:
            one_way = -1 if r.get("oneway_reverse") else 1
        out[r["id"]] = (line, r["width"], one_way)
    return out


def test_the_routes_of_the_game_stay_on_their_roads():
    build = REPO / "data" / "geo" / "build"
    record = routes.read(build / "routes.json")
    road_records = json.loads((build / "roads.json").read_text(encoding="utf-8"))["roads"]
    check_record(record, _record_lines(road_records))
    names = {e["name"] for e in record["edges"]}
    for name in ("Ba Cu", "Lê Lợi", "Lê Lai", "Nguyễn Văn Trỗi", "Quang Trung", "Hạ Long", "Trương Công Định"):
        assert name in names, name
    # A vehicle can go along Ba Cu through all its junctions in the box of the old center (x to 1000), in each
    # direction: about 1 400 m.
    edges = record["edges"]
    for east in (True, False):
        best = 0.0
        for edge in edges:
            if edge["name"] != "Ba Cu" or (edge["points"][-1][0] > edge["points"][0][0]) != east:
                continue
            length, seen = 0.0, set()
            while edge is not None and edge["id"] not in seen:
                seen.add(edge["id"])
                length += edge["length"]
                on = [edges[o] for o, _c in edge["next"] if edges[o]["name"] == "Ba Cu"
                      and (edges[o]["points"][-1][0] > edges[o]["points"][0][0]) == east]
                edge = on[0] if on else None
            best = max(best, length)
        assert best >= 1200.0, (east, best)


def test_the_graph_has_all_the_roads_of_the_town():
    """Plan 0036, step 4 (R11): each road for vehicles has its lanes, and no lane is on a sidewalk."""
    build = REPO / "data" / "geo" / "build"
    config = json.loads((REPO / "data" / "geo" / "routes.json").read_text(encoding="utf-8"))
    record = routes.read(build / "routes.json")
    road_records = json.loads((build / "roads.json").read_text(encoding="utf-8"))["roads"]
    with_lanes = {e["road"] for e in record["edges"]}
    other = [r["id"] for r in road_records if r["type"] in config["kinds"] and not r.get("tunnel")
             and len(r["points"]) >= 2 and r["id"] not in with_lanes]
    assert other == []
    assert len(record["edges"]) > 10_000
    # The two sidewalks of a road of 8 m or more are 4 m of its width.
    by_id = {r["id"]: r for r in road_records}
    for e in record["edges"]:
        r = by_id[e["road"]]
        if not r.get("asphalt") and r["sidewalk"] == "both" and r["width"] >= roads.MIN_SIDEWALK_ROAD_M:
            assert e["half"] <= (r["width"] - 2 * roads.SIDEWALK_WIDTH_M) / (2.0 if e["oneway"] else 4.0) + 1e-6, e["id"]


def test_the_file_of_the_graph_gives_the_same_graph():
    record = routes.make(CONFIG, _cross())
    again = routes.unpacked(json.loads(json.dumps(routes.packed(record))))
    assert len(again["edges"]) == len(record["edges"]) and len(again["nodes"]) == len(record["nodes"])
    for a, b in zip(record["nodes"], again["nodes"]):
        assert (a["exit"], a["junction"]) == (b["exit"], b["junction"])
        assert np.allclose(a["pos"], b["pos"], atol=0.01)
    for a, b in zip(record["edges"], again["edges"]):
        assert {k: a[k] for k in ("id", "road", "name", "type", "hem", "oneway", "from", "to")} == {
            k: b[k] for k in ("id", "road", "name", "type", "hem", "oneway", "from", "to")}
        assert np.allclose(a["points"], b["points"], atol=0.02)
        assert abs(a["length"] - b["length"]) < 0.05
        assert [o for o, _c in a["next"]] == [o for o, _c in b["next"]]
        assert np.allclose([c for _o, c in a["next"]], [c for _o, c in b["next"]], atol=1e-4)


def test_a_line_keeps_only_the_points_that_it_needs():
    points = np.array([(0, 0), (10, 0.01), (20, 0), (30, 5), (40, 10)], dtype=float)
    heights = np.array([0.0, 0.0, 0.0, 1.0, 5.0])
    # The point at x 10 is on the line; at x 20 the road turns, and at x 30 its slope changes.
    assert routes.simple(points, heights).tolist() == [0, 2, 3, 4]


def test_the_walls_at_a_junction_are_in_the_graph(tmp_path):
    """Plan 0036, R11 (PT-90, CI run 51568192921): the vehicles know the walls at the edge of the asphalt."""
    record = routes.make(CONFIG, _cross())
    (tmp_path / "routes.json").write_text(json.dumps(routes.packed(record)), encoding="utf-8")
    node = next(n["pos"] for n in record["nodes"] if n["junction"])
    half = max(e["half"] for e in record["edges"] if any(abs(p[0] - node[0]) + abs(p[2] - node[1]) < 8.0 for p in e["points"]))
    away = 2.0 * half + 0.3
    near, far = node[0] + away, node[1] + away
    house = [near, far, near + 4.0, far, near + 4.0, far + 6.0, near, far + 6.0]
    other = [near + 40.0, far + 40.0, near + 44.0, far + 40.0, near + 44.0, far + 46.0, near + 40.0, far + 46.0]
    (tmp_path / "town").mkdir()
    rows = [["a", 0.0, 5.0, 0, "", "", house], ["b", 0.0, 5.0, 0, "", "", other]]
    (tmp_path / "town" / "0_0.json").write_text(json.dumps({"buildings": rows}), encoding="utf-8")
    assert routes.write_corners(tmp_path) > 0
    found = _walls(tmp_path / "routes.json")
    assert np.hypot(*(found - [near, far]).T).min() < 0.02, "the corner of the house at the junction"
    assert np.hypot(*(found - [near + 40.0, far + 40.0]).T).min() > 30.0, "no wall far from the junction"


def _walls(path):
    texts = json.loads(path.read_text(encoding="utf-8"))["corners"]
    return np.vstack([routes._numbers(t, "f4").reshape(-1, 2) for t in texts.values()])


def test_the_walls_of_the_town_are_the_walls_of_its_houses(tmp_path):
    """The walls in the graph come from the houses of the tiles: tools/geo/fronts.py ran after the last change."""
    build = REPO / "data" / "geo" / "build"
    walls = _walls(build / "routes.json")
    assert len(walls) > 10_000
    (tmp_path / "routes.json").write_bytes((build / "routes.json").read_bytes())
    (tmp_path / "town").symlink_to(build / "town")
    assert routes.write_corners(tmp_path) == len(walls)
    assert np.array_equal(_walls(tmp_path / "routes.json"), walls)

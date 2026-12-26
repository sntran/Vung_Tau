"""The things that stand still along the streets (plan 0037, step 5): tools/city/standing.py and its file."""

import json
import math
import sys
from pathlib import Path

import numpy as np
import pytest
import shapely
from shapely.geometry import Polygon
from shapely.strtree import STRtree

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import standing  # noqa: E402

RULES = json.loads(standing.RULES.read_text(encoding="utf-8"))
SIZES = {k: v["size"] for k, v in json.loads((standing.ROOT / "data" / "traffic.json").read_text(encoding="utf-8"))["vehicles"].items() if "size" in v}


def box(row, length, width):
    at, d = np.array([row[0], row[2]]), np.array([row[3], row[4]])
    d = d / np.linalg.norm(d)
    n = np.array([-d[1], d[0]])
    return Polygon([at + d * length / 2 + n * width / 2, at + d * length / 2 - n * width / 2,
                    at - d * length / 2 - n * width / 2, at - d * length / 2 + n * width / 2])


@pytest.fixture(scope="module")
def data():
    return json.loads((standing.BUILD / standing.OUT).read_text(encoding="utf-8"))


@pytest.fixture(scope="module")
def town():
    return standing.Town(RULES)


def test_the_sun_is_in_the_east_in_the_morning_and_in_the_west_in_the_afternoon():
    morning, noon, afternoon = (standing.sun(10.35, 107.08, 20, h * 60.0) for h in (9, 12, 15))
    # x goes to the east, z to the south. In January the sun of noon is in the south.
    assert morning[0] > 0.3 and afternoon[0] < -0.3
    assert noon[2] > 0.2 and noon[1] > 0.7
    assert abs(np.linalg.norm(morning) - 1.0) < 1e-6


def test_the_numbers_of_the_plan(data):
    cars = sum(map(len, data["cars"].values()))
    assert cars > 500
    groups = [g for g in data["xich_lo"] if "day" not in g["rows"]]
    assert 40 <= len(groups) <= 60
    assert all(1 <= len(rows) <= 3 for g in groups for rows in g["rows"].values())
    # A group does not wait there in a part of the day with no shade, by the shadows of the tool or by my measure in the game.
    parts = [set(g["rows"]) for g in groups]
    assert all(p <= {"morning", "noon", "afternoon"} and p for p in parts)
    assert sum(map(len, parts)) >= 100
    beach = [g for g in data["xich_lo"] if "day" in g["rows"]]
    assert len(beach) == 1 and beach[0]["street"] == "Thùy Vân" and 3 <= len(beach[0]["rows"]["day"]) <= 6
    assert beach[0]["from"] == 360
    assert 30 <= len(data["quan_coc"]) <= 50


def test_a_parked_car_stands_on_a_wide_street_and_not_at_a_corner(data, town):
    nodes = town.graph["nodes"]
    for kind, rows in data["cars"].items():
        for row in rows:
            lane = town.lanes[row[5]]
            assert not lane.edge["hem"]
            assert town.across(lane) >= 8.0 - 0.01, f"{kind} at {row[:3]}"
            for end in (lane.edge["from"], lane.edge["to"]):
                if nodes[end].get("junction"):
                    assert math.dist((row[0], row[2]), nodes[end]["pos"]) > 8.0, f"{kind} at {row[:3]} is at a corner"


def test_no_box_goes_into_another_one(data):
    # The rows of a group of xích lô are there at different hours: each part of the day alone.
    for part in ("morning", "noon", "afternoon"):
        boxes = [box(r, SIZES[k][2], SIZES[k][0]) for k, rows in data["cars"].items() for r in rows]
        for g in data["xich_lo"]:
            boxes += [box(r, SIZES["xich_lo"][2], SIZES["xich_lo"][0]) for r in g["rows"].get(part, g["rows"].get("day", []))]
        tree = STRtree(boxes)
        a, b = tree.query(boxes, predicate="intersects")
        assert not [(int(i), int(j)) for i, j in zip(a, b) if i < j]


def test_the_xich_lo_stand_in_the_shade_at_their_hours(data, town):
    origin = json.loads((standing.BUILD / "world.json").read_text(encoding="utf-8"))["origin"]
    suns = {h: standing.sun(float(origin["lat"]), float(origin["lon"]), int(RULES["day_of_year"]), int(h) * 60.0) for h in RULES["hours"]}
    shade = standing.Shade(town.trees, suns)
    out = []
    for g in data["xich_lo"]:
        for part, hours in RULES["xich_lo"]["parts"].items():
            for row in g["rows"].get(part, []):
                for h in hours:
                    if float(shade.at(h, np.array([[row[0], row[2]]]))[0]) <= 0.0:
                        out.append((g["street"], part, h, row[:3]))
    assert not out


def test_a_quan_coc_is_on_free_ground_and_leaves_the_way(data, town):
    radius = float(RULES["quan_coc"]["radius_m"])
    for stall in data["quan_coc"]:
        x, _y, z, dx, dz = stall["at"]
        spot = shapely.Point(x, z).buffer(radius - 0.01)
        assert not town.houses.query(spot, predicate="intersects").size, f"a house at {x}, {z}"
        assert not town.poles.query(spot, predicate="intersects").size, f"a pole at {x}, {z}"
        for i in town.way_tree.query(spot, predicate="dwithin", distance=12.0):
            line, road = town.ways[i]
            half = float(road.get("width", 2.0)) / 2.0
            assert line.distance(shapely.Point(x, z)) > min(half, 3.0) + 0.2, f"on {road.get('name')} at {x}, {z}"
    for a in data["quan_coc"]:
        for b in data["quan_coc"]:
            assert a is b or math.dist(a["at"][::2][:2], b["at"][::2][:2]) >= 60.0

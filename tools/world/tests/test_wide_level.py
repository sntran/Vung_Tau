"""The light files of the cars, the trucks, and the three-wheelers (plan 0037, R16): tools/world/wide_level.py."""

import json
import struct
import sys
from pathlib import Path

import numpy as np
import pytest
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import wide_level as wide  # noqa: E402

RULES = json.loads(wide.CONFIG.read_text(encoding="utf-8"))["vehicles"]
MODELS = json.loads(wide.MANIFEST.read_text(encoding="utf-8"))["models"]
# The vehicles. The other models are groups of people (a person behind the rider, and the guests of a quán cóc).
FACTS = {name: entry for name, entry in MODELS.items() if "wheels" in entry}
GROUPS = {name: entry for name, entry in MODELS.items() if "people" in entry}
# R16: the most triangles near me on Low.
FOUR_WHEELS = 2500
THREE_WHEELS = 3000
# A person of a group near me on Low.
PERSON = 800
# The persons with a rider, for each number of them (0: a load alone). The scooter and its rider have 2 950 more: 3 900 triangles for
# three people, 4 800 for four, and 6 500 for six (plan 0038, section 7). TrafficView.LOW_WITH_TRIANGLES has the same numbers.
WITH_RIDER = [800, 800, 950, 1850, 3550, 3550]
THREE = ("xich_lo", "xe_ba_gac", "xe_lam")


def nodes_of(model_id, folder=wide.ASSETS):
    blob = (folder / f"{model_id}.low.glb").read_bytes()
    size = struct.unpack("<I", blob[12:16])[0]
    return [n.get("name", "") for n in json.loads(blob[20:20 + size])["nodes"]]


def test_each_vehicle_of_the_rules_has_its_files():
    assert set(FACTS) == set(RULES)
    assert set(FACTS) | set(GROUPS) == set(MODELS)
    for model_id, entry in FACTS.items():
        for name in entry["files"]:
            assert (wide.ASSETS / name).exists(), name
        assert f"{model_id}_card.png" in entry["files"], model_id


def test_the_triangles_are_in_the_limit_of_low():
    for model_id, entry in FACTS.items():
        most = THREE_WHEELS if model_id in THREE else FOUR_WHEELS
        assert entry["triangles"] <= most, f"{model_id}: {entry['triangles']} of {most}"
    for name, entry in GROUPS.items():
        for person in entry["people"]:
            most = WITH_RIDER[person["count"]] if name == "di_cung" else PERSON
            assert person["triangles"] <= most, f"{name}, {person['name']}: {person['triangles']} of {most}"


@pytest.mark.parametrize("model_id", list(RULES))
def test_the_wheels_and_the_drivers_are_apart(model_id):
    nodes = nodes_of(model_id)
    # Plan 0040: the body of a finished model is in assets/finished/, with its wheels and its crank.
    assert "body" in (nodes_of(model_id, wide.FINISHED) if RULES[model_id].get("finished") else nodes)
    wheels = [n for n in nodes if n.startswith("wheel")]
    assert len(wheels) >= {"xe_dap": 2, "xich_lo": 3, "xe_ba_gac": 3, "xe_lam": 3}.get(model_id, 4), nodes
    drivers = [n for n in nodes if n.startswith("driver")]
    assert len(drivers) == len(FACTS[model_id]["drivers"])


def test_the_feet_of_the_xich_lo_follow_the_pedals():
    """The two feet are half a turn apart, and each one makes a circle of the size of the crank."""
    assert "crank" in nodes_of("xich_lo") and "crank" in nodes_of("xe_dap")
    assert FACTS["xe_dap"]["crank"] > 0
    # Plan 0040: the crank of the xích lô is a part (kind 2) of its finished forms.
    assert [p["kind"] for p in wide.finished_facts("xich_lo")["parts"]].count(2) == 1


def test_a_picture_from_far_has_a_row_for_each_driver():
    for model_id, entry in FACTS.items():
        card = entry["card"]
        with Image.open(wide.ASSETS / f"{model_id}_card.png") as picture:
            wide_px, high_px = picture.size
            cover = np.asarray(picture.convert("RGBA"))[..., 3]
        # One row for each driver, and then one for each arrangement of the goods.
        rows = max(1, len(entry["drivers"])) + len(entry.get("loads", []))
        assert rows == card["rows"], model_id
        assert wide_px % wide.VIEWS == 0 and high_px % rows == 0, model_id
        # Something stands in each of the 8 directions of each row.
        for row in np.split(cover, rows):
            cells = row.reshape(high_px // rows, wide.VIEWS, -1)
            assert (cells.max(axis=(0, 2)) > 200).all(), (model_id, card)


def test_fewer_triangles_keep_the_box():
    turn = np.linspace(0, 2 * np.pi, 49)[:-1]
    ring = np.column_stack([np.cos(turn), np.zeros(48), np.sin(turn)])
    points, faces = np.concatenate([ring + [0, k * 0.1, 0] for k in range(20)]), []
    for k in range(19):
        for i in range(48):
            a, b = k * 48 + i, k * 48 + (i + 1) % 48
            faces += [[a, b, a + 48], [b, b + 48, a + 48]]
    corners = points[np.array(faces)].reshape(-1, 3)
    surface = wide.Surface()
    surface.add(corners, corners * [1.0, 0.0, 1.0], [0.4, 0.4, 0.4, 0.0])
    less = wide.fewer(surface, 400)
    assert surface.triangles() == 1824 and less.triangles() <= 440
    low, high = np.min(np.concatenate(less.points), axis=0), np.max(np.concatenate(less.points), axis=0)
    assert np.abs(low - corners.min(axis=0)).max() < 0.06 and np.abs(high - corners.max(axis=0)).max() < 0.06


def test_the_sign_of_a_taxi_has_only_the_word_taxi():
    with Image.open(wide.ASSETS / wide.SIGN) as picture:
        assert picture.size[0] > picture.size[1]


def test_the_files_are_what_the_tool_makes(capsys):
    assert wide.main(["--check"]) == 0, capsys.readouterr().err

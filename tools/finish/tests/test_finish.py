"""Tests of the finishing tool (plan 0040, R1, R2, R5, and R6). They do not bake: CI has no time for it."""

import copy
import json
import re
import sys
from pathlib import Path

import numpy as np
import pytest
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools" / "finish"))

import finish  # noqa: E402
import forms  # noqa: E402
import heavy  # noqa: E402
import xich_lo  # noqa: E402

CONFIG = json.loads(finish.CONFIG.read_text(encoding="utf-8"))
MANIFEST = json.loads(finish.MANIFEST.read_text(encoding="utf-8"))
#: R2: the most triangles and the largest picture of each form.
LIMITS = {"near": (12000, 1024), "low": (2750, 256)}
#: The open licenses of Wikimedia Commons that a photo of a drawing can have.
OPEN = re.compile(r"\((\d{4})(-\d\d){0,2}, [^()]+, (CC BY(-SA)? \d\.\d|CC0|public domain)\): ")


def test_the_files_come_from_the_sources_of_now():
    assert finish.main(["--check"]) == 0


def test_another_recipe_is_a_problem():
    config = copy.deepcopy(CONFIG)
    config["recipes"]["paint"]["fade"] = [0.0, 0.1]
    problems = finish.problems_of(config, MANIFEST)
    assert len(problems) == len(CONFIG["models"]) and all("run tools/finish/finish.py" in p for p in problems)


def test_a_file_that_the_tool_did_not_make_is_a_problem():
    manifest = copy.deepcopy(MANIFEST)
    manifest["models"]["cub_50"]["files"]["cub_50.low.png"] = "0" * 64
    assert finish.problems_of(CONFIG, manifest) == ["cub_50.low.png: not the file that finish.py made"]


@pytest.mark.parametrize("model_id", CONFIG["models"])
def test_each_surface_of_a_model_has_a_look_and_each_look_a_recipe(model_id):
    rules = CONFIG["models"][model_id]
    parts, _frames = heavy.load(rules)
    assert {p.material for p in parts} <= set(rules["looks"])
    for name, look in rules["looks"].items():
        assert look["recipe"] in CONFIG["recipes"], name
        assert look["color"] == "own" or re.fullmatch(r"#[0-9a-f]{6}", look["color"]), name
        assert 0.0 <= look["age"] <= 1.0, name
    assert [n for n, look in rules["looks"].items() if look["color"] == "own"], "a surface has the paint of the vehicle"


@pytest.mark.parametrize("model_id", CONFIG["models"])
def test_the_forms_are_in_their_limits(model_id):
    for form, (triangles, picture) in LIMITS.items():
        facts = MANIFEST["models"][model_id][form]
        assert facts["triangles"] <= triangles and facts["picture"] <= picture, form


def _sources(model_id: str) -> list[str]:
    if CONFIG["models"][model_id].get("drawing"):
        return xich_lo.SOURCES
    receipt = ROOT / CONFIG["models"][model_id]["glb"].replace(".glb", ".receipt.json")
    return json.loads(receipt.read_text(encoding="utf-8"))["sources"]


@pytest.mark.parametrize("model_id", CONFIG["models"])
def test_a_model_has_three_photos_with_an_open_license(model_id):
    photos = [s for s in _sources(model_id) if s.startswith("https://")]
    assert len(photos) >= 3
    for photo in photos:
        assert OPEN.search(photo), photo


def test_thicker_moves_each_corner_out_by_its_length():
    cube = np.array([[[x, y, z] for x, y, z in side] for side in (
        ((0, 0, 0), (0, 1, 0), (1, 1, 0)), ((0, 0, 0), (1, 1, 0), (1, 0, 0)),
        ((0, 0, 1), (1, 1, 1), (0, 1, 1)), ((0, 0, 1), (1, 0, 1), (1, 1, 1)),
        ((0, 0, 0), (0, 0, 1), (0, 1, 1)), ((0, 0, 0), (0, 1, 1), (0, 1, 0)),
        ((1, 0, 0), (1, 1, 1), (1, 0, 1)), ((1, 0, 0), (1, 1, 0), (1, 1, 1)),
        ((0, 0, 0), (1, 0, 0), (1, 0, 1)), ((0, 0, 0), (1, 0, 1), (0, 0, 1)),
        ((0, 1, 0), (1, 1, 1), (1, 1, 0)), ((0, 1, 0), (0, 1, 1), (1, 1, 1)))], dtype=float)
    out = forms.thicker(cube, 0.01)
    assert np.allclose(np.linalg.norm(out - cube, axis=2), 0.01)
    assert (np.abs(out - 0.5).max(axis=2) > 0.5).all()
    # The same corner of two triangles stays the same corner: there is no gap.
    assert len(np.unique(np.round(out.reshape(-1, 3), 6), axis=0)) == 8
    assert forms.thicker(cube, 0.0) is cube


def test_the_drawing_of_the_xich_lo_is_the_same_each_time():
    a, b = heavy.load(CONFIG["models"]["xich_lo"])[0], heavy.load(CONFIG["models"]["xich_lo"])[0]
    assert len(a) == len(b)
    assert all(np.array_equal(x.points, y.points) and np.array_equal(x.faces, y.faces) for x, y in zip(a, b))


@pytest.mark.parametrize("model_id", CONFIG["models"])
def test_no_surface_of_a_near_form_is_empty(model_id):
    """The spokes of the first xích lô were black: they are thinner than a pixel of the picture of the heavy model, and nothing
    was there. Each surface has a rough value over 0."""
    document, blob = finish.ll.read_glb(finish.OUT / f"{model_id}.near.glb")
    primitive = document["meshes"][0]["primitives"][0]
    faces = finish.ll.accessor(document, blob, primitive["indices"]).astype(int).reshape(-1, 3)
    places = finish.ll.accessor(document, blob, primitive["attributes"]["TEXCOORD_0"])[faces].mean(1)
    with Image.open(finish.OUT / f"{model_id}.near.shine.png") as picture:
        rough = np.asarray(picture.convert("RGB"))[..., 1]
    size = len(rough)
    at = np.clip((places * size).astype(int), 0, size - 1)
    empty = rough[at[:, 1], at[:, 0]] < 5
    assert not empty.any(), f"{empty.sum()} triangles of {len(faces)}"


def test_a_thin_triangle_with_no_pixel_has_no_place():
    uvs = np.array([[[0.1, 0.1], [0.3, 0.1], [0.1, 0.3]], [[0.7, 0.7], [0.9, 0.7], [0.9, 0.9]]])
    rough = np.zeros((32, 32, 1))
    assert forms.with_values(uvs, rough).tolist() == [True, True], "a part with no value at all keeps its places"
    rough[:16, :16] = 0.5
    assert forms.with_values(uvs, rough).tolist() == [True, False]


def test_the_two_sides_of_a_strip_have_their_marks():
    corners = np.array([[[0, -0.1, 0], [0, -0.1, 1], [0, 0.1, 1]], [[0, -0.1, 0], [0, 0.1, 1], [0, 0.1, 0]]], dtype=float)
    sides = forms.sides_of(corners)
    assert sorted(set(sides.reshape(-1))) == [-1.0, 1.0]
    assert (np.sign(corners[..., 1]) * sides).std() == 0.0

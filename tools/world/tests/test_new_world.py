"""Tests of tools/world/new_world.py (plan 0033, R1): the sheets of PT-56
before and after the new lock, side by side."""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import new_world  # noqa: E402


def _sheet(path: Path, color: tuple[int, int, int], size=(960, 720)) -> None:
    Image.new("RGB", size, color).save(path)


def test_a_pair_has_the_sheet_before_on_the_left_and_after_on_the_right(tmp_path):
    before, after, out = tmp_path / "before", tmp_path / "after", tmp_path / "out"
    before.mkdir()
    after.mkdir()
    _sheet(before / "sheet_thung_chai.png", (200, 0, 0))
    _sheet(after / "sheet_thung_chai.png", (0, 0, 200))
    made = new_world.pairs(before, after, out, ["thung_chai"], "e8754d6", "e22e001")
    assert made == {"thung_chai": out / "thung_chai.jpg"}
    image = Image.open(out / "thung_chai.jpg")
    # Two sheets and a band with the commit of World over each.
    assert image.size == (2 * 960 + new_world.GAP, 720 + new_world.BAND)
    left = image.getpixel((480, new_world.BAND + 360))
    right = image.getpixel((960 + new_world.GAP + 480, new_world.BAND + 360))
    assert left[0] > 150 and left[2] < 50
    assert right[2] > 150 and right[0] < 50


def test_a_model_with_no_sheet_on_a_side_is_in_the_list_of_the_missing(tmp_path):
    before, after, out = tmp_path / "before", tmp_path / "after", tmp_path / "out"
    before.mkdir()
    after.mkdir()
    _sheet(before / "sheet_a.png", (10, 10, 10))
    _sheet(after / "sheet_b.png", (10, 10, 10))
    made = new_world.pairs(before, after, out, ["a", "b"], "old", "new")
    assert made == {}
    assert new_world.missing(before, after, ["a", "b"]) == {"a": "after", "b": "before"}


def test_the_difference_of_a_pair_is_the_mean_difference_of_the_pixels(tmp_path):
    before, after = tmp_path / "before", tmp_path / "after"
    before.mkdir()
    after.mkdir()
    _sheet(before / "sheet_a.png", (100, 100, 100))
    _sheet(after / "sheet_a.png", (100, 100, 100))
    _sheet(before / "sheet_b.png", (100, 100, 100))
    _sheet(after / "sheet_b.png", (150, 100, 100))
    assert new_world.difference(before / "sheet_a.png", after / "sheet_a.png") == 0.0
    assert abs(new_world.difference(before / "sheet_b.png", after / "sheet_b.png") - 50.0 / 3.0 / 255.0) < 1e-6


def test_only_gives_the_chosen_models_in_the_order_of_the_orders():
    # Plan 0035, R4: the pairs of the models whose files changed.
    models = [{"id": "a"}, {"id": "b"}, {"id": "c"}]
    assert new_world.chosen(models, None) == ["a", "b", "c"]
    assert new_world.chosen(models, ["c", "a"]) == ["a", "c"]
    try:
        new_world.chosen(models, ["x"])
    except SystemExit as error:
        assert "no model ['x']" in str(error)
    else:
        raise AssertionError("an unknown id is an error")

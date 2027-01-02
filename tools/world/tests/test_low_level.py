"""The level "low" of the two-wheelers and of the riders (report 0035, D-0035-12): tools/world/low_level.py."""

import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import low_level  # noqa: E402


def _tube(radius, length, sides, rings, node="fork", material="steel"):
    """A tube along y with "rings" rings of "sides" points."""
    turn = np.arange(sides) * 2.0 * math.pi / sides
    points = np.concatenate([np.column_stack([radius * np.cos(turn), np.full(sides, length * k / (rings - 1)),
                                              radius * np.sin(turn)]) for k in range(rings)])
    faces = []
    for k in range(rings - 1):
        for i in range(sides):
            a, b = k * sides + i, k * sides + (i + 1) % sides
            faces += [[a, b, a + sides], [b, b + sides, a + sides]]
    faces = np.array(faces)
    return low_level.Part(node, material, points, faces, np.zeros((len(faces), 3, 3)))


def _box_of(mesh, index):
    corners = [mesh.points[i] for f, part in zip(mesh.faces, mesh.of_part) if f is not None and part == index for i in f]
    return np.min(corners, axis=0), np.max(corners, axis=0)


def test_no_part_goes_away_and_a_thin_tube_keeps_its_ends():
    """The stem of a mirror (4 mm) beside a panel with many more triangles."""
    stem, panel = _tube(0.004, 0.2, 8, 12), _tube(0.2, 0.8, 24, 30, node="engine", material="paint")
    mesh = low_level.Mesh([stem, panel], 6, {})
    mesh.reduce(120)
    assert mesh.count <= 120
    assert min(mesh.left) >= 6
    low, high = _box_of(mesh, 0)
    assert abs(high[1] - low[1] - 0.2) < 0.01 and high[0] - low[0] > 0.004


def test_a_part_with_more_weight_keeps_more_triangles():
    parts = [_tube(0.05, 0.5, 16, 12), _tube(0.05, 0.5, 16, 12, node="engine")]
    left = []
    for more in ({}, {"fork": 16.0}):
        mesh = low_level.Mesh(parts, 6, more)
        mesh.reduce(200)
        left.append(mesh.left[0])
    assert left[1] > left[0]


def test_a_tire_is_a_round_ring():
    tire = _tube(0.28, 0.06, 40, 4, node="front_wheel", material="tire")
    _part, corners, _normals = low_level.ring(tire, 1, 18, 3)
    out = np.hypot(corners.reshape(-1, 3)[:, 0], corners.reshape(-1, 3)[:, 2])
    # The middle of a side of a ring of 18 steps is 1.5 % nearer to the axle.
    assert abs(out.max() - 0.28) < 0.005


def test_the_levels_are_of_the_files_of_now():
    assert low_level.main(["--check"]) == 0


def test_an_old_source_is_a_problem(monkeypatch, capsys):
    monkeypatch.setattr(low_level, "VERSION", "another")
    assert low_level.main(["--check"]) == 1
    assert "dream_100.low.glb" in capsys.readouterr().err

"""Plan 0038, R5: the people on one scooter: no body goes through another one.

The test looks at each two persons of each group ("di_cung" of data/world/wide_level.json) in slices of 5 cm
from the hips up, and measures how deep one torso is in the other one along the scooter.
Arms go round the person in front: they are not a part of a torso."""

import json
import sys
from pathlib import Path

import numpy as np
import pytest
from shapely.geometry import MultiPoint

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import wide_level as wide

ROWS = json.loads(wide.CONFIG.read_text(encoding="utf-8"))["people"]["di_cung"]
# The half of the width of a torso without the arms (m), the height of it over the hips, and the most depth (m).
TORSO_M = 0.12
HIGH_M = 0.40
MOST_M = 0.12


def points(person: dict) -> np.ndarray:
    shape, _ = wide.driver(person, None)
    return np.concatenate(shape.points)


def depth(one: dict, other: dict, a: np.ndarray, b: np.ndarray) -> float:
    """How deep the two torsos are in each other (m)."""
    low = max(one["hips"][2], other["hips"][2]) + 0.05
    worst = 0.0
    for y in np.arange(low, low + HIGH_M * min(one.get("scale", 1), other.get("scale", 1)), 0.05):
        parts = [p[(abs(p[:, 1] - y) < 0.05) & (abs(p[:, 0]) < TORSO_M)] for p in (a, b)]
        if min(len(p) for p in parts) < 3:
            continue
        both = MultiPoint(parts[0][:, [0, 2]]).convex_hull.intersection(MultiPoint(parts[1][:, [0, 2]]).convex_hull)
        if both.area > 0:
            worst = max(worst, both.bounds[3] - both.bounds[1])
    return worst


@pytest.mark.parametrize("row", [r for r in ROWS if len(r.get("with", [])) > 1], ids=lambda r: r["name"])
def test_no_body_goes_through_another_one(row):
    shapes = [points(person) for person in row["with"]]
    for i, one in enumerate(row["with"]):
        for k in range(i + 1, len(row["with"])):
            deep = depth(one, row["with"][k], shapes[i], shapes[k])
            assert deep <= MOST_M, f'{one["model"]} and {row["with"][k]["model"]} are {deep:.2f} m in each other'

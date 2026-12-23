"""The houses of World on the streets of data/geo/streets.json (plan 0009, R7
to R9, geodata/street_houses.py): a house with the status Check (Q12: a free
front) is not where a photo shows that there is no house."""

import json
from pathlib import Path

from shapely.geometry import LineString, Polygon

ROOT = Path(__file__).resolve().parents[3]
#: The corner of Cảng vụ and the east end of its south front (data/showcase/shots.json, S3, "how").
CANG_VU = ((112.0, 204.0), (135.0, 204.0))


def _json(path):
    return json.loads((ROOT / path).read_text(encoding="utf-8"))


def test_no_invented_house_is_between_the_photo_and_cang_vu():
    shot = next(s for s in _json("data/showcase/shots.json")["shots"] if s["id"] == "S3")
    wrong = [h["id"] for h in _json("data/geo/build/houses.json")["houses"] if h["status"] == "Check"
             for end in CANG_VU if LineString([shot["eye"], end]).intersects(Polygon(h["outline"]))]
    assert not wrong, f"the photo of S3 shows Cảng vụ with no house before it: {sorted(set(wrong))}"


def test_no_house_of_q12_is_on_a_front_with_no_house():
    """The lot id of a house of Q12 has its place along the street (0.1 m)."""
    houses = _json("data/geo/build/houses.json")["houses"]
    for street in _json("data/geo/streets.json")["streets"]:
        for part in street.get("no_house", []):
            start = f"{street['id']}-{part['side']}-q12-"
            places = [int(h["id"].rsplit("-", 1)[1]) / 10.0 for h in houses if h["id"].startswith(start)]
            assert not [s for s in places if part["from"] - 3.0 < s < part["to"]], part

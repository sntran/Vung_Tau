#!/usr/bin/env python3
"""Plan 0036, R1: writes the fronts of the town (geodata/fronts.py) into
data/geo/build/town/ again, from the files of the build: with no new build of
the ground. tools/geo/build.py does the same at its end. The houses of the
streets of the old center come from data/geo/build/lots.json: run this tool after
tools/city/lots.py.

Usage: python3 tools/geo/fronts.py
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))

from geodata import fronts, pngio, routes, terrain  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
BUILD = ROOT / "data" / "geo" / "build"


def ground(build: Path) -> terrain.Grid:
    """The ground of the build (data/geo/build/height/) as one grid."""
    world = json.loads((build / "world.json").read_text(encoding="utf-8"))
    size, step = float(world["chunk_size"]), float(world["grid"])
    offset, unit = float(world["height"]["offset"]), float(world["height"]["step"])
    per = int(round(size / step))
    keys = [(c["x"], c["z"]) for c in world["chunks"]]
    x0, z0 = min(k[0] for k in keys), min(k[1] for k in keys)
    columns, rows = max(k[0] for k in keys) - x0 + 1, max(k[1] for k in keys) - z0 + 1
    heights = np.zeros((rows * per + 1, columns * per + 1), dtype=np.float32)
    for x, z in keys:
        block = pngio.read_gray16(build / "height" / f"{x}_{z}.png").astype(np.float32) * unit + offset
        heights[(z - z0) * per:(z - z0 + 1) * per + 1, (x - x0) * per:(x - x0 + 1) * per + 1] = block
    return terrain.Grid(x0 * size, z0 * size, step, heights)


def read(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def write(build: Path = BUILD, sample=None) -> dict:
    """The fronts of all the town, with the lots of the last lots.json (they do
    not move with the ground or with the streets), and the corners of the houses
    at the junctions for the traffic (routes.write_corners())."""
    sample = sample or ground(build).sample
    lots = build / "lots.json"
    numbers = fronts.write(build / "town", sample, read(build / "roads.json")["roads"], read(ROOT / "data/city/places.json")["places"],
                           read(ROOT / "data/world/palette.json"), read(ROOT / "data/world/town_signs.json"),
                           read(lots)["streets"] if lots.exists() else None, read(ROOT / "data/city/lot_paints.json")["paints"],
                           (read(ROOT / "data/city/stand_ins.json"), {r["id"]: r for r in read(build / "landmarks.json")["landmarks"]}))
    numbers["corners_at_junctions"] = routes.write_corners(build)
    return numbers


if __name__ == "__main__":
    print(json.dumps(write(), indent=1))

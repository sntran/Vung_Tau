"""The list of the narrow sidewalks (plan 0032, Q14).

The asphalt of a street of the traffic keeps its width, and where the fronts of
2019 leave less than 2 m, the sidewalk is narrower (geodata/narrow_walks.py).
This tool reads data/geo/build/roads.json and writes the places as a table:

    python tools/geo/narrow_walks_list.py docs/playtests/0035/narrow-sidewalks.md

A place is a part of one side of one way: its parts with less than 2 m, with a
gap of at most GAP_M between them. "Between" gives the streets that meet the way
before and after the place.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ROADS = ROOT / "data" / "geo" / "build" / "roads.json"
FULL_M = 2.0
GAP_M = 10.0
# A street meets a way when a point of it is this near to the line of the way (m).
MEETS_M = 5.0
# The parts of the compass, clockwise from the north.
COMPASS = ("north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west")


def lengths(points: list) -> list[float]:
    """The distance along the line of each point (m)."""
    s = [0.0]
    for a, b in zip(points[:-1], points[1:]):
        s.append(s[-1] + math.hypot(b[0] - a[0], b[2] - a[2]))
    return s


def at(points: list, s: list[float], m: float) -> tuple[float, float, float, float]:
    """The point at m along the line, and the direction of the line there: x, z, dx, dz."""
    i = next((k for k in range(1, len(s)) if s[k] >= m), len(s) - 1)
    a, b = points[i - 1], points[i]
    d = max(s[i] - s[i - 1], 1e-9)
    t = min(max((m - s[i - 1]) / d, 0.0), 1.0)
    return a[0] + (b[0] - a[0]) * t, a[2] + (b[2] - a[2]) * t, (b[0] - a[0]) / d, (b[2] - a[2]) / d


def places(road: dict) -> list[dict]:
    """The places of a road: {"side", "from_m", "to_m", "length_m", "least_m", "widths"}."""
    result = []
    for side in ("left", "right"):
        for _side, start, end, width in sorted(p for p in road.get("narrow_walks", []) if p[0] == side):
            last = result[-1] if result and result[-1]["side"] == side else None
            if last is None or start - last["to_m"] > GAP_M:
                last = {"side": side, "from_m": start, "to_m": end, "length_m": 0.0, "least_m": FULL_M, "widths": {}}
                result.append(last)
            last["to_m"] = end
            last["length_m"] += end - start
            last["least_m"] = min(last["least_m"], width)
            last["widths"][width] = last["widths"].get(width, 0.0) + end - start
    return result


def meetings(road: dict, roads: list[dict]) -> list[tuple[float, str]]:
    """The named streets that meet a road: (m along the road, name)."""
    points = road["points"]
    s = lengths(points)
    x0, x1 = min(p[0] for p in points) - MEETS_M, max(p[0] for p in points) + MEETS_M
    z0, z1 = min(p[2] for p in points) - MEETS_M, max(p[2] for p in points) + MEETS_M
    found: dict[str, tuple[float, float]] = {}
    for other in roads:
        if not other["name"] or other["name"] == road["name"]:
            continue
        for x, _y, z in other["points"]:
            if not (x0 <= x <= x1 and z0 <= z <= z1):
                continue
            d, m = min((math.hypot(x - p[0], z - p[2]), s[i]) for i, p in enumerate(points))
            if d <= MEETS_M and d < found.get(other["name"], (MEETS_M + 1.0, 0.0))[0]:
                found[other["name"]] = (d, m)
    return sorted((m, name) for name, (_d, m) in found.items())


def rows(roads: list[dict]) -> list[dict]:
    result = []
    for road in roads:
        if not road.get("narrow_walks"):
            continue
        s = lengths(road["points"])
        met = meetings(road, roads)
        for place in places(road):
            middle = (place["from_m"] + place["to_m"]) / 2.0
            x, z, dx, dz = at(road["points"], s, middle)
            # The right of a line in the game is (-dz, dx); the north is -z.
            out = (-dz, dx) if place["side"] == "right" else (dz, -dx)
            place["compass"] = COMPASS[round(math.degrees(math.atan2(out[0], -out[1])) / 45.0) % 8]
            before = [name for m, name in met if m <= middle]
            after = [name for m, name in met if m > middle]
            place.update(road=road["id"], name=road["name"] or "(no name)", x=x, z=z,
                         between=(before[-1] if before else "the start", after[0] if after else "the end"))
            result.append(place)
    return sorted(result, key=lambda p: (p["name"], p["road"], p["side"], p["from_m"]))


def table(found: list[dict]) -> str:
    """The text of the document."""
    names = sorted({p["name"] for p in found})
    total = sum(p["length_m"] for p in found)
    none = sum(p["widths"].get(0.0, 0.0) for p in found)
    lines = ["# Narrow sidewalks of the streets of 2019 (plan 0032, Q14)", "",
             "Made by `tools/geo/narrow_walks_list.py` from `data/geo/build/roads.json`. Do not change it by hand.", "",
             "The asphalt from curb to curb keeps its width. At these places the fronts of 2019 leave less than "
             f"{FULL_M:.0f} m for the sidewalk, and the sidewalk is narrower. Where the least width is 0 m, there is a part "
             "with no sidewalk: the front is at the curb.", "",
             f"{len(found)} places on {len(names)} streets: {total:.0f} m of sidewalk with less than {FULL_M:.0f} m, "
             f"{none:.0f} m of them with no sidewalk.", "", "## The streets", "",
             "| Street | Places | Less than 2 m (m) | No sidewalk (m) |", "|---|---|---|---|"]
    for name in names:
        own = [p for p in found if p["name"] == name]
        lines.append(f"| {name} | {len(own)} | {sum(p['length_m'] for p in own):.0f} | "
                     f"{sum(p['widths'].get(0.0, 0.0) for p in own):.0f} |")
    lines += ["", "## The places", "",
              "\"Side\" is the side of the street on the map. \"Place\" is the middle of the place in the game (x, z). "
              "\"Widths\" gives the length of each width.", ""]
    for name in names:
        lines += [f"### {name}", "", "| Way | Side | Between | Place | Length (m) | Least width (m) | Widths |",
                  "|---|---|---|---|---|---|---|"]
        for p in (p for p in found if p["name"] == name):
            widths = ", ".join(f"{w:g} m: {m:.0f} m" for w, m in sorted(p["widths"].items()))
            lines.append(f"| {p['road']} | {p['compass']} | {p['between'][0]} – {p['between'][1]} | "
                         f"{p['x']:.0f}, {p['z']:.0f} | {p['length_m']:.0f} | {p['least_m']:g} | {widths} |")
        lines.append("")
    return "\n".join(lines)


if __name__ == "__main__":
    text = table(rows(json.loads(ROADS.read_text(encoding="utf-8"))["roads"]))
    if len(sys.argv) > 1:
        Path(sys.argv[1]).write_text(text, encoding="utf-8")
    else:
        print(text)

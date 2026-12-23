"""The asphalt and the sidewalks of the roads of data/geo/build/roads.json, as
the game draws them (scripts/geo/road_builder.gd), for tools/city/lots.py and
tools/city/poles.py.

A road has its width on the two sides of its line. A side with a sidewalk has
SIDEWALK_WIDTH_M of it at its edge, and the curb is on the inner side. Where the
fronts of 2019 leave less room, the sidewalk is narrower ("narrow_walks" of the
road, plan 0032, Q14).
"""

from __future__ import annotations

import shapely
from shapely.geometry import LineString
from shapely.strtree import STRtree

SIDEWALK_WIDTH_M = 2.0
MIN_SIDEWALK_ROAD_M = 7.0
# Roads.across() goes this far to the other side of the street (m).
BACK_M = 30.0


def has_walk(road: dict, side: str) -> bool:
    """True when the road has a sidewalk on the side ("left" or "right" of the way)."""
    return float(road.get("width", 8.0)) >= MIN_SIDEWALK_ROAD_M and road.get("sidewalk", "") in ("both", side)


def curb(road: dict, side: str) -> float:
    """The distance from the line to the curb on a side ("left" or "right" of the
    way), or to the edge of a side with no sidewalk (m)."""
    half = float(road.get("width", 8.0)) / 2.0
    return half - SIDEWALK_WIDTH_M if has_walk(road, side) else half


def walk(road: dict, side: str, s: float) -> float:
    """The width of the sidewalk of a side at s meters along the road (0: there is none)."""
    if not has_walk(road, side):
        return 0.0
    for name, start, end, width in road.get("narrow_walks", []):
        if name == side and start <= s <= end:
            return float(width)
    return SIDEWALK_WIDTH_M


def asphalt(road: dict) -> tuple[LineString, float]:
    """The middle line of the asphalt (game x, z), and the half of its width (m)."""
    line = LineString([(p[0], p[2]) for p in road["points"]])
    left, right = curb(road, "left"), curb(road, "right")
    # In game x, z the right of the way is the positive side of offset_curve().
    middle = shapely.offset_curve(line, (right - left) / 2.0) if left != right else line
    return middle, (left + right) / 2.0


class Roads:
    """The roads with a search tree."""

    def __init__(self, roads: list[dict]) -> None:
        self.roads = [r for r in roads if len(r.get("points", [])) >= 2]
        self.lines = [LineString([(p[0], p[2]) for p in r["points"]]) for r in self.roads]
        self.tree = STRtree(self.lines)

    def across(self, point: tuple[float, float], out: tuple[float, float], name: str,
               reach: float = 14.0) -> tuple[float, float, bool] | None:
        """The road of this name on a line at a right angle to a street, through
        "point" in the direction "out" (a unit vector): (the distance from the point
        to the curb of the road, the width of its sidewalk, True when the side has a
        sidewalk). The line goes BACK_M to the other side, and "reach" out. The road
        whose curb is the farthest out counts. None: no road is there."""
        (x, z), (ox, oz) = point, out
        ray = LineString([(x - ox * BACK_M, z - oz * BACK_M), (x + ox * reach, z + oz * reach)])
        best = None
        for i in self.tree.query(ray, predicate="intersects"):
            road, line = self.roads[i], self.lines[i]
            if road.get("name", "") != name:
                continue
            p = line.intersection(ray).representative_point()
            s = line.project(p)
            a, b = line.interpolate(max(s - 1.0, 0.0)), line.interpolate(min(s + 1.0, line.length))
            # The right of the way is (-dz, dx).
            side = "right" if -(b.y - a.y) * ox + (b.x - a.x) * oz > 0.0 else "left"
            found = ((p.x - x) * ox + (p.y - z) * oz + curb(road, side), walk(road, side, s), has_walk(road, side))
            if best is None or found[0] > best[0]:
                best = found
        return best

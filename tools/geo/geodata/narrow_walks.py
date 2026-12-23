"""The places where a sidewalk is narrower than 2 m (plan 0032, Q14).

The width of a street of the traffic is its asphalt from curb to curb, and the
sidewalk comes in addition. Where a building of 2019 leaves less than
SIDEWALK_WIDTH_M between its front and the curb, the sidewalk is narrower, not
the asphalt. make() measures from the curb of each side, each STEP_M, to the
first building, and gives the places to the roads (Road.narrow_walks). The game
draws the sidewalk with these widths (RoadBuilder), and roads.json has them.
The buildings are those that the game shows (shown()): the houses on the lots of
data/geo/build/lots.json, and the boxes of the town that the lots do not replace.

Map coordinates (x, y = -z). "left" and "right" are the sides along the points.
"""

from __future__ import annotations

import numpy as np
import shapely
from shapely.strtree import STRtree

from .roads import MIN_SIDEWALK_ROAD_M, SIDEWALK_WIDTH_M

STEP_M = 0.5
# A place takes the least width within this distance along the street (m): a
# sidewalk does not follow each corner of a wall.
SMOOTH_M = 2.0
# The widths go down to one of these (m).
WIDTHS_M = (0.0, 0.25, 0.5, 1.0, 1.5, SIDEWALK_WIDTH_M)
# A room that is less than a width by this much has that width (m).
ERROR_M = 0.05
# A part with one width is at least this long (m), else it takes the less of the widths beside it.
PART_M = 3.0
# The share of a box that the lots cover, from which the town leaves it out (scenes/world/town_field.gd).
KEEP_OUT_SHARE = 0.3
# A gap between two narrow places shorter than this is narrow too (m).
JOIN_M = 6.0


def shown(boxes: list, lots: list) -> list:
    """The lots, and the boxes of the town that the game shows beside them: it
    leaves out a box with the middle of a lot in it, and a box that the lots
    cover by more than KEEP_OUT_SHARE (TownField.is_left_out())."""
    tree = STRtree(lots)
    result = list(lots)
    for box in boxes:
        near = [lots[i] for i in tree.query(box, predicate="intersects")]
        if any(box.contains(lot.centroid) for lot in near) \
                or (near and shapely.union_all(near).intersection(box).area > KEEP_OUT_SHARE * box.area):
            continue
        result.append(box)
    return result


def make(roads: list, polygons: list) -> list[dict]:
    """Sets narrow_walks of each road of "roads" (with a sidewalk and a known
    asphalt). "polygons": the buildings. Returns the places for the report:
    {"road", "name", "side", "from_m", "to_m", "width_m", "at": [game x, z]}."""
    tree = STRtree(polygons)
    places = []
    for road in roads:
        road.narrow_walks = []
        if road.asphalt <= 0.0 or road.width < MIN_SIDEWALK_ROAD_M or len(road.points) < 2:
            continue
        for side in ("left", "right"):
            if road.sidewalk not in ("both", side):
                continue
            for start, end, width in _side(road, side, tree, polygons):
                road.narrow_walks.append((side, start, end, width))
                x, y = shapely.LineString(road.points).interpolate((start + end) / 2.0).coords[0]
                places.append({"road": road.id, "name": road.name, "side": side, "from_m": start, "to_m": end,
                               "width_m": width, "at": [round(x, 1), round(-y, 1)]})
    return places


def _side(road, side: str, tree: STRtree, polygons: list) -> list[tuple[float, float, float]]:
    """[(from m, to m, width m)] of the narrow places of one side."""
    line = np.asarray(road.points, dtype=float)
    s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    at = np.arange(0.0, s[-1] + STEP_M / 2.0, STEP_M)
    points = np.column_stack([np.interp(at, s, line[:, k]) for k in (0, 1)])
    d = np.column_stack([np.interp(np.minimum(at + 1.0, s[-1]), s, line[:, k])
                         - np.interp(np.maximum(at - 1.0, 0.0), s, line[:, k]) for k in (0, 1)])
    d /= np.maximum(np.linalg.norm(d, axis=1), 1e-9)[:, None]
    out = np.column_stack([-d[:, 1], d[:, 0]]) if side == "left" else np.column_stack([d[:, 1], -d[:, 0]])
    outer = road.width / 2.0
    curb = outer - SIDEWALK_WIDTH_M
    rays = shapely.linestrings(np.stack([points + out * curb, points + out * outer], axis=1))
    free = np.full(len(at), SIDEWALK_WIDTH_M)
    for i, k in zip(*tree.query(rays, predicate="intersects")):
        free[i] = min(free[i], shapely.Point(points[i] + out[i] * curb).distance(shapely.intersection(rays[i], polygons[k])))
    reach = round(SMOOTH_M / STEP_M)
    least = np.array([free[max(i - reach, 0):i + reach + 1].min() for i in range(len(free))])
    width = np.array(WIDTHS_M)[np.searchsorted(WIDTHS_M, least + ERROR_M, side="right") - 1]
    narrow = width < SIDEWALK_WIDTH_M - 1e-6
    # A short wide place between two narrow places goes.
    edges = np.flatnonzero(np.diff(np.concatenate([[False], narrow, [False]]).astype(int)))
    for end, start in zip(edges[1:-1:2], edges[2::2]):
        if (start - end) * STEP_M < JOIN_M:
            width[end:start] = max(width[end - 1], width[start])
            narrow[end:start] = True
    _join_short(width)
    narrow = width < SIDEWALK_WIDTH_M - 1e-6
    result = []
    first = 0
    for i in range(1, len(width) + 1):
        if i == len(width) or width[i] != width[first]:
            if narrow[first]:
                start = max(at[first] - STEP_M / 2.0, 0.0)
                end = min(at[i - 1] + STEP_M / 2.0, s[-1])
                result.append((round(float(start), 2), round(float(end), 2), round(float(width[first]), 2)))
            first = i
    return result


def _join_short(width: np.ndarray) -> None:
    """The parts shorter than PART_M take the less of the widths beside them."""
    changed = True
    while changed:
        changed = False
        edges = np.concatenate([[0], np.flatnonzero(np.diff(width)) + 1, [len(width)]])
        for a, b in zip(edges[:-1], edges[1:]):
            beside = ([width[a - 1]] if a > 0 else []) + ([width[b]] if b < len(width) else [])
            if (b - a) * STEP_M < PART_M and beside and min(beside) < width[a]:
                width[a:b] = min(beside)
                changed = True
                break


def width_at(road, side: str, s: float) -> float:
    """The width of the sidewalk of a side at s meters along the road."""
    for name, start, end, width in road.narrow_walks:
        if name == side and start <= s <= end:
            return width
    return SIDEWALK_WIDTH_M

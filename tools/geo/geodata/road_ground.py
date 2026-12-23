"""No ground on the asphalt of the streets (report 0009, D-0009-29).

The game draws a road as a strip that is flat across, ROAD_LIFT_M over the line
of the road. The ground is a grid of samples with two triangles for each cell.
At a junction the samples have the height of the more important road, and the
slope along one road is the slope across the other: there the ground was up to
0.63 m over the asphalt of the less important road, and a band or a triangle of
ground showed on it.

This module lowers the samples, each one as little as possible, until no
triangle of the ground is over the asphalt (the build calls it last, after
each other step that changes the ground). The game draws the ground far from
the view with each second or each fourth sample: for these grids, the samples
of the build stay, and the game gets the list of the samples to lower
(ground_coarse.json).
"""

from __future__ import annotations

import copy
import math

import numpy as np
from shapely import LineString, STRtree, buffer, points as make_points

# The numbers of the game (scripts/geo/road_builder.gd).
ROAD_LIFT_M = 0.04
SIDEWALK_WIDTH_M = 2.0
MIN_SIDEWALK_ROAD_M = 7.0
# The roads with asphalt that a vehicle uses, and the paths that have none.
NOT_ASPHALT = ("footway", "path", "steps", "pedestrian", "track", "cycleway")
# The step of the points of the check, and how far under the asphalt the ground stays.
POINT_M = 0.25
MARGIN_M = 0.03
# The other roads count this far from a street of the traffic: the junction.
JUNCTION_M = 15.0
NEAR_CELL_M = 4.0
# A margin of the edge of the other road in junction_bands().
EDGE_M = 0.05
# roads.json has its points to 1 cm: a point this near to the edge of a road can
# be on it here and not in the game (m).
ROUND_M = 0.02
# The grids of the game: each sample, each second, and each fourth.
STRIDES = (1, 2, 4)
ROUNDS = 200
# The whole town is too large for one step of the work: the size of a tile of
# it, and how far past a tile the roads count (m).
TILE_M = 512.0
TILE_REACH_M = 30.0
# The number of the triangles of roads in one step of the work.
SEGMENTS = 2000
MOST_ROUND_M = 2.0
# A person walks on the ground, so the ground stays near under the asphalt: at
# most this far, first the least. The later values are only for a side road that
# starts lower than the edge of the street.
DEPTHS_M = (0.1, 0.2, 0.3, 0.45, 0.6, 0.8, 5.0)


def carriageway(road) -> tuple[LineString, float]:
    """The middle line (game x, z) and the half of the width of the asphalt that
    the game draws (RoadBuilder._carriageways())."""
    line = road_line(road)
    left, right = asphalt_edges(road)
    return LineString(line[:, [0, 2]] + _sides(line) * (left + right) / 2.0), (right - left) / 2.0


def _has_sidewalk(road) -> bool:
    return bool(road.sidewalk) and road.width >= MIN_SIDEWALK_ROAD_M


def asphalt_edges(road) -> tuple[float, float]:
    """The left and the right edge of the asphalt, from the line of the road
    (RoadBuilder.build()): a side with no sidewalk has asphalt to the end."""
    half = road.width / 2.0
    if not _has_sidewalk(road):
        return -half, half
    inner = half - SIDEWALK_WIDTH_M
    return (-inner if road.sidewalk in ("both", "left") else -half,
            inner if road.sidewalk in ("both", "right") else half)


def _dense(line: np.ndarray, step: float) -> np.ndarray:
    """RoadBuilder._dense()."""
    parts = []
    for a, b in zip(line[:-1], line[1:]):
        n = max(1, math.ceil(float(np.linalg.norm(b - a)) / step))
        parts.append(a + (b - a) * (np.arange(n) / n)[:, None])
    return np.vstack([*parts, line[-1:]])


def _corners(line: np.ndarray) -> np.ndarray:
    """The ends and the turns of a dense line (RoadBuilder._corners())."""
    kept = [line[0]]
    for i in range(1, len(line) - 1):
        a, b = line[i] - kept[-1], line[i + 1] - line[i]
        if float(a @ b) < 0.99999 * float(np.linalg.norm(a) * np.linalg.norm(b)):
            kept.append(line[i])
    return np.vstack([*kept, line[-1:]])


def junction_bands(roads) -> list[tuple[np.ndarray, float, float]]:
    """The parts of the sidewalks that the game draws as asphalt, because they
    are on the asphalt of another road (RoadBuilder._sidewalk_runs()): the line
    and the two edges of each part."""
    own = [k for k, road in enumerate(roads) if _has_sidewalk(road)]
    if not own:
        return []
    # A way for people (a crossing) does not stop a sidewalk (report 0035, audit 5).
    others = [k for k, road in enumerate(roads) if road.type not in NOT_ASPHALT]
    parts = [carriageway(roads[k]) for k in others]
    areas = STRtree(buffer([line for line, _half in parts], [half + EDGE_M for _line, half in parts]))
    number = np.array(others)
    bands = []
    for k in own:
        road = roads[k]
        inner, half = road.width / 2.0 - SIDEWALK_WIDTH_M, road.width / 2.0
        line = _dense(road_line(road), 0.5)
        across = _sides(line)
        for name, side in (("left", -1.0), ("right", 1.0)):
            if road.sidewalk not in ("both", name):
                continue
            free = np.ones(len(line), dtype=bool)
            for offset in (inner + 0.1, (inner + half) / 2.0, half - 0.1):
                at, other = areas.query(make_points(line[:, [0, 2]] + across * offset * side), predicate="intersects")
                free[at[number[other] != k]] = False
            # A segment with one end on the other road has the surface of the road.
            on = ~(free[:-1] & free[1:])
            edges = np.flatnonzero(np.diff(np.concatenate([[False], on, [False]]).astype(int)))
            for a, b in zip(edges[::2], edges[1::2]):
                bands.append((_corners(line[a:b + 1]), *sorted((inner * side, half * side))))
    return bands


def _sides(line: np.ndarray) -> np.ndarray:
    """The direction across the road at each point, to the right (RoadBuilder._Strip._sides())."""
    before = np.vstack([line[:1], line[:-1]])
    after = np.vstack([line[1:], line[-1:]])
    d = after - before
    n = np.maximum(np.hypot(d[:, 0], d[:, 2]), 1e-9)
    return np.column_stack([-d[:, 2] / n, d[:, 0] / n])


def road_line(road) -> np.ndarray:
    """The points of a road in the game: x, height, z."""
    return np.column_stack([road.points[:, 0], np.asarray(road.heights, dtype=np.float64), -road.points[:, 1]])


def asphalt_tops(lines: list[tuple[np.ndarray, float, float]], step: float = POINT_M, shift: float = 0.0
                 ) -> tuple[np.ndarray, np.ndarray]:
    """The highest asphalt at the points of a grid of "step": the keys (i, j)
    and the heights, for the points (i * step + shift, j * step + shift).
    "lines" has the points (x, height, z) of each road, and the left and the
    right edge of its asphalt. A segment has the two triangles that the game
    draws (RoadBuilder._Strip.ribbon() and _quad())."""
    triangles_of = []
    for line, left, right in lines:
        side = _sides(line)
        across = np.column_stack([side[:, 0], np.zeros(len(line)), side[:, 1]])
        a, b = line + across * left, line + across * right
        triangles_of += [np.stack([a[:-1], b[:-1], a[1:]], axis=1), np.stack([b[:-1], a[1:], b[1:]], axis=1)]
    if not triangles_of:
        return np.zeros((0, 2), dtype=int), np.zeros(0)
    # The corners (x, z) and the heights of each triangle.
    corners = np.concatenate(triangles_of)
    at, tops = corners[:, :, [0, 2]], corners[:, :, 1] + ROAD_LIFT_M
    one, two = at[:, 1] - at[:, 0], at[:, 2] - at[:, 0]
    whole = one[:, 0] * two[:, 1] - one[:, 1] * two[:, 0]
    low = np.ceil((at.min(axis=1) - shift) / step).astype(int)
    size = np.maximum(np.floor((at.max(axis=1) - shift) / step).astype(int) - low + 1, 0)
    size[np.abs(whole) < 1e-6] = 0
    keys, values = [], []
    for part in np.array_split(np.arange(len(at)), max(1, len(at) // SEGMENTS)):
        # All the points in the box of each triangle, one triangle after the other.
        count = size[part].prod(axis=1)
        k = np.repeat(part, count)
        n = np.arange(len(k)) - np.repeat(np.cumsum(count) - count, count)
        i, j = low[k, 0] + n % np.maximum(size[k, 0], 1), low[k, 1] + n // np.maximum(size[k, 0], 1)
        x, z = i * step + shift - at[k, 0, 0], j * step + shift - at[k, 0, 1]
        # u and v are the weights of the second and of the third corner.
        u = (x * two[k, 1] - z * two[k, 0]) / whole[k]
        v = (one[k, 0] * z - one[k, 1] * x) / whole[k]
        on = np.minimum(np.minimum(u, v), 1.0 - u - v) >= -1e-6
        keys.append(np.column_stack([i[on], j[on]]))
        values.append((tops[k, 0] + u * (tops[k, 1] - tops[k, 0]) + v * (tops[k, 2] - tops[k, 0]))[on])
    keys, values = np.vstack(keys), np.concatenate(values)
    code = _code(keys)
    order = np.lexsort((values, code))
    # The last value of each point: the highest road.
    last = np.append(code[order][1:] != code[order][:-1], True)
    return keys[order][last], values[order][last]


def _code(keys: np.ndarray) -> np.ndarray:
    return keys[:, 0].astype(np.int64) * (1 << 32) + keys[:, 1]


def _drawn(roads) -> list:
    """The roads with asphalt on the ground."""
    return [r for r in roads if r.points is not None and len(r.points) >= 2 and not r.bridge and not r.tunnel
            and r.type not in NOT_ASPHALT]


def _longer(line: np.ndarray, length: float) -> np.ndarray:
    """The line with this length more at each end: a junction is there too."""
    ends = []
    for end, inner in ((line[0], line[1]), (line[-1], line[-2])):
        d = end - inner
        ends.append(end + d / max(float(np.hypot(d[0], d[2])), 1e-9) * length)
    return np.vstack([ends[0], line, ends[1]])


def street_points(roads, ways: set, step: float = POINT_M, shift: float = 0.0, edge: float = 0.0
                  ) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """The points on the asphalt of the streets of "ways" and of the roads that
    meet them (JUNCTION_M): x, z, and the height of the highest asphalt. A point
    nearer than "edge" to the edge of a road takes the height of the road under
    it; with no road under it, it takes the height of that road, also when it is
    past the edge."""
    drawn = _drawn(roads)
    streets = [(road_line(r), *asphalt_edges(r)) for r in drawn if r.id in ways]
    if not streets:
        return np.zeros(0), np.zeros(0), np.zeros(0)
    # The cells of NEAR_CELL_M near a street: only the asphalt there counts.
    near = _code(asphalt_tops([(_longer(line, JUNCTION_M), left - JUNCTION_M, right + JUNCTION_M)
                               for line, left, right in streets], NEAR_CELL_M)[0])
    cells = np.round(np.vstack([road_line(r)[:, [0, 2]] for r in drawn]) / NEAR_CELL_M).astype(int)
    is_near = np.split(np.isin(_code(cells), near), np.cumsum([len(r.points) for r in drawn])[:-1])
    close = [r for r, on in zip(drawn, is_near) if on.any()]
    kept = [(road_line(r), *asphalt_edges(r)) for r in close] + junction_bands(close)
    keys, values = asphalt_tops([(line, left - edge, right + edge) for line, left, right in kept], step, shift)
    if edge > 0.0:
        inner, lower_values = asphalt_tops([(line, left + edge, right - edge) for line, left, right in kept], step, shift)
        code, inner_code = _code(keys), _code(inner)
        at = np.searchsorted(code, inner_code)
        values[at] = np.minimum(values[at], lower_values)
    on = np.isin(_code(np.round((keys * step + shift) / NEAR_CELL_M).astype(int)), near)
    return keys[on, 0] * step + shift, keys[on, 1] * step + shift, values[on]


def triangles(grid, x: np.ndarray, z: np.ndarray, stride: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """The triangle of the ground at each point (TerrainBuilder.arrays()): the
    rows, the columns, and the weights of its three samples."""
    step = grid.step * stride
    rows, cols = grid.shape
    c, r = (x - grid.x0) / step, (z - grid.z0) / step
    c0 = np.clip(np.floor(c).astype(int), 0, (cols - 1) // stride - 1)
    r0 = np.clip(np.floor(r).astype(int), 0, (rows - 1) // stride - 1)
    fc, fr = c - c0, r - r0
    first = fc + fr <= 1.0
    row = np.where(first[:, None], np.column_stack([r0, r0, r0 + 1]), np.column_stack([r0 + 1, r0 + 1, r0])) * stride
    col = np.where(first[:, None], np.column_stack([c0, c0 + 1, c0]), np.column_stack([c0 + 1, c0, c0 + 1])) * stride
    weight = np.where(first[:, None], np.column_stack([1 - fc - fr, fc, fr]),
                      np.column_stack([fc + fr - 1, 1 - fc, 1 - fr]))
    return row, col, weight


def over(heights: np.ndarray, grid, points, stride: int) -> np.ndarray:
    """How far the ground is over the asphalt at each point (m; a value of 0 or less is right)."""
    row, col, weight = triangles(grid, points[0], points[1], stride)
    return (heights[row, col] * weight).sum(axis=1) - points[2]


def lower(heights: np.ndarray, grid, points, stride: int, floor: np.ndarray | None = None) -> None:
    """Lowers the samples of "heights" until no triangle of the grid of
    "stride" is over the asphalt. Each round lowers the samples of a triangle
    by the least change that corrects its worst point. No sample goes under
    its value of "floor"."""
    # The ground only goes down: a point that is right now stays right.
    wrong = over(heights, grid, points, stride) > -MARGIN_M
    row, col, weight = triangles(grid, points[0][wrong], points[1][wrong], stride)
    limit = points[2][wrong] - MARGIN_M
    for _ in range(ROUNDS):
        excess = (heights[row, col] * weight).sum(axis=1) - limit
        bad = excess > 1e-3
        if not bad.any():
            return
        free = weight[bad]
        if floor is not None:
            free = free * (heights[row[bad], col[bad]] > floor[row[bad], col[bad]] + 1e-3)
        share = free / np.maximum((free * free).sum(axis=1, keepdims=True), 1e-6)
        # A sample with a small weight takes at most MOST_ROUND_M in one round.
        change = np.zeros_like(heights)
        np.maximum.at(change, (row[bad], col[bad]),
                      np.minimum(excess[bad, None] * share, MOST_ROUND_M).astype(heights.dtype))
        lowered = heights - change
        if floor is not None:
            lowered = np.maximum(lowered, np.minimum(floor, heights))
        if float((heights - lowered).max()) < 1e-3:
            return
        heights[:] = lowered


def floors(grid, points) -> np.ndarray:
    """The height of the road at each sample on the asphalt, and at a sample
    beside it the lowest height of the asphalt in its triangles: the ground must
    not go much lower, or a person sinks into the road or falls into a ditch
    beside it. A sample with no asphalt near has no limit."""
    low = np.full(grid.shape, np.inf, dtype=np.float32)
    row, col, weight = triangles(grid, points[0], points[1], 1)
    near = weight > 1e-6
    np.minimum.at(low, (row[near], col[near]), np.repeat(points[2][:, None], 3, axis=1)[near].astype(np.float32))
    col, row = (points[0] - grid.x0) / grid.step, (points[1] - grid.z0) / grid.step
    on = (np.abs(col - np.round(col)) < 1e-6) & (np.abs(row - np.round(row)) < 1e-6)
    low[np.round(row[on]).astype(int), np.round(col[on]).astype(int)] = points[2][on]
    low[~np.isfinite(low)] = -np.inf
    return low - ROAD_LIFT_M


def clear_streets(grid, roads, ways: set, per: int) -> tuple[dict, dict]:
    """Lowers the ground under the streets of "ways" and their junctions. Returns the numbers for the report, and the samples
    that the coarse grids of the game lower: {"2": {"cx_cz": [[column, row,
    centimeters], ...]}, "4": ...} for each chunk of "per" cells (a sample on an
    edge is in each chunk that has it)."""
    points = _inside(grid, street_points(roads, ways, edge=ROUND_M))
    numbers = {"points": len(points[0]), "before": {}, "after": {}}
    if len(points[0]) == 0:
        return numbers, {}
    first = grid.heights.copy()
    for stride in STRIDES:
        numbers["before"][stride] = _count(first, grid, points, stride)
    floor = floors(grid, points)
    for depth in DEPTHS_M:
        lower(grid.heights, grid, points, 1, floor - depth)
    numbers["samples"] = int((first - grid.heights > 0.005).sum())
    numbers["most_m"] = round(float((first - grid.heights).max()), 2)
    # The points where the ground is this far under the asphalt: a person sinks into the road there.
    under = -over(grid.heights, grid, points, 1)
    numbers["under"] = [[limit, int((under > limit).sum())] for limit in (0.1, 0.2, 0.3, 0.6)]
    coarse: dict = {}
    for stride in STRIDES:
        heights = grid.heights
        if stride > 1:
            heights = grid.heights.copy()
            lower(heights, grid, points, stride)
            coarse[str(stride)] = _by_chunk(grid, grid.heights - heights, per)
        numbers["after"][stride] = _count(heights, grid, points, stride)
    return numbers, coarse


def clear_town(grid, roads, keep: np.ndarray | None = None) -> dict:
    """Plan 0036, R10: no ground on the asphalt of all the roads of the town. The
    same work as clear_streets() for the grid with all its samples, in tiles (the
    far grids of the game keep their samples: only the first streets have them).
    "keep": the cells of the showcase, which has its own ground at its walks."""
    drawn = _drawn(roads)
    rows, cols = grid.shape
    per = int(round(TILE_M / grid.step))
    boxes = [(r.points[:, 0].min(), (-r.points[:, 1]).min(), r.points[:, 0].max(), (-r.points[:, 1]).max()) for r in drawn]
    first = grid.heights.copy()
    numbers = {"points": 0, "before": 0, "after": 0, "most_after_m": 0.0}
    for row in range(0, rows - 1, per):
        for col in range(0, cols - 1, per):
            x0, z0 = grid.x0 + col * grid.step, grid.z0 + row * grid.step
            x1, z1 = x0 + per * grid.step, z0 + per * grid.step
            near = []
            for road, box in zip(drawn, boxes):
                if box[2] > x0 - TILE_REACH_M and box[0] < x1 + TILE_REACH_M and box[3] > z0 - TILE_REACH_M \
                        and box[1] < z1 + TILE_REACH_M:
                    near += _parts_in(road, (x0 - TILE_REACH_M, z0 - TILE_REACH_M, x1 + TILE_REACH_M, z1 + TILE_REACH_M))
            points = street_points(near, {r.id for r in near}, edge=ROUND_M)
            on = (points[0] >= x0) & (points[0] <= x1) & (points[1] >= z0) & (points[1] <= z1)
            if keep is not None:
                at_row = np.clip(np.round((points[1] - grid.z0) / grid.step).astype(int), 0, rows - 1)
                at_col = np.clip(np.round((points[0] - grid.x0) / grid.step).astype(int), 0, cols - 1)
                on &= ~keep[at_row, at_col]
            window = copy.copy(grid)
            window.x0, window.z0 = x0, z0
            window.heights = grid.heights[row:row + per + 2, col:col + per + 2]
            points = _inside(window, tuple(values[on] for values in points))
            if len(points[0]) == 0 or min(window.shape) < 2:
                continue
            numbers["points"] += len(points[0])
            numbers["before"] += _count(window.heights, window, points, 1)[0]
            floor = floors(window, points)
            for depth in DEPTHS_M:
                lower(window.heights, window, points, 1, floor - depth)
            wrong, most = _count(window.heights, window, points, 1)
            numbers["after"] += wrong
            numbers["most_after_m"] = max(numbers["most_after_m"], most)
    numbers["samples"] = int((first - grid.heights > 0.005).sum())
    numbers["most_m"] = round(float((first - grid.heights).max()), 2)
    return numbers


def _parts_in(road, box: tuple[float, float, float, float]) -> list:
    """The parts of a road in a box (game x, z), each one with one more point at each end."""
    x, z = road.points[:, 0], -road.points[:, 1]
    low_x, high_x = np.minimum(x[:-1], x[1:]), np.maximum(x[:-1], x[1:])
    low_z, high_z = np.minimum(z[:-1], z[1:]), np.maximum(z[:-1], z[1:])
    on = (high_x > box[0]) & (low_x < box[2]) & (high_z > box[1]) & (low_z < box[3])
    edges = np.flatnonzero(np.diff(np.concatenate([[False], on, [False]]).astype(int)))
    out = []
    for a, b in zip(edges[::2], edges[1::2]):
        first, last = max(a - 1, 0), min(b + 1, len(x) - 1)
        if first == 0 and last == len(x) - 1:
            return [road]
        part = copy.copy(road)
        part.points, part.heights = road.points[first:last + 1], list(road.heights[first:last + 1])
        out.append(part)
    return out


def _inside(grid, points: tuple) -> tuple:
    """The points in the grid: a road can go out of it."""
    rows, cols = grid.shape
    inside = (points[0] >= grid.x0) & (points[0] <= grid.x0 + (cols - 1) * grid.step) \
        & (points[1] >= grid.z0) & (points[1] <= grid.z0 + (rows - 1) * grid.step)
    return tuple(values[inside] for values in points)


def _count(heights: np.ndarray, grid, points, stride: int) -> list:
    """The points with the ground over the asphalt, and the most (m)."""
    value = over(heights, grid, points, stride)
    return [int((value > 0.0).sum()), round(max(float(value.max()), 0.0), 2)]


def _by_chunk(grid, change: np.ndarray, per: int) -> dict:
    first_col, first_row = round(grid.x0 / grid.step), round(grid.z0 / grid.step)
    rows, cols = grid.shape
    chunks: dict = {}
    for row, col in zip(*np.nonzero(change > 0.001)):
        amount = int(math.ceil(float(change[row, col]) * 100.0))
        for cz in {(row - 1) // per, row // per}:
            for cx in {(col - 1) // per, col // per}:
                if 0 <= cz * per < rows - 1 and 0 <= cx * per < cols - 1:
                    key = f"{cx + first_col // per}_{cz + first_row // per}"
                    chunks.setdefault(key, []).append([int(col - cx * per), int(row - cz * per), amount])
    return {key: sorted(chunks[key]) for key in sorted(chunks)}

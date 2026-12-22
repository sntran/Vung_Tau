"""The streets of 2019 that are not as in the map of today (plan 0032, Q9 to Q13).

data/geo/street_lines.json has the changes. ways_of_2019() takes ways out,
changes tags, and cuts a way in two. apply() moves the middle lines: the line of
a street of OSM is not always in the middle between the fronts of 2019. A move is how far the line goes to the
right along the way, or the new line. The move changes the points of the road
and of its nodes. A road that meets the street at a node goes with the node, and
it goes back to its own line in blend_m meters along the roads. Thus the
junctions stay junctions, and no other place of the map changes.

Map coordinates (x, y = -z), before the ground and the routes.
"""

from __future__ import annotations

import heapq
from dataclasses import replace

import numpy as np
from shapely.geometry import LineString


def ways_of_2019(ways: list, config: dict) -> list:
    """The ways with the parts "gone", "tags", and "splits" of the configuration. The given ways do not change."""
    for part in ("gone", "tags", "splits", "moves"):
        for entry in config.get(part, []):
            if not entry.get("reason"):
                raise ValueError(f"an entry of {part} has no reason: {entry}")
    known = {w.id for w in ways}
    gone = {int(i) for entry in config.get("gone", []) for i in entry["ways"]}
    tags = {int(entry["way"]): entry["tags"] for entry in config.get("tags", [])}
    splits = {int(entry["way"]): entry for entry in config.get("splits", [])}
    missing = sorted((gone | set(tags) | set(splits)) - known)
    if missing:
        raise ValueError(f"the ways {missing} are not in the map")
    result = []
    for way in ways:
        if way.id in gone:
            continue
        if way.id in tags:
            changed = {**way.tags, **{k: v for k, v in tags[way.id].items() if v is not None}}
            way = replace(way, tags={k: v for k, v in changed.items() if tags[way.id].get(k, "") is not None})
        if way.id in splits:
            result += _split(way, splits[way.id])
        else:
            result.append(way)
    return result


def _split(way, entry: dict) -> list:
    """The way in two parts at the node of the reference "node"."""
    k = way.refs.index(int(entry["node"]))
    if not 0 < k < len(way.refs) - 1:
        raise ValueError(f"the node {entry['node']} is at an end of the way {way.id}")
    return [replace(way, refs=way.refs[:k + 1], coords=way.coords[:k + 1]),
            replace(way, id=int(entry["new_id"]), refs=way.refs[k:], coords=way.coords[k:])]


def apply(roads: list, config: dict) -> list[dict]:
    """Moves the lines. Returns for the report: the name, the length (m), and the most that a point moved (m)."""
    records = []
    for move in config.get("moves", []):
        records.append(_move(roads, move, float(config["blend_m"])))
    return records


def _move(roads: list, move: dict, blend: float) -> dict:
    by_id = {r.id: r for r in roads}
    chain = _chain([by_id[int(i)] for i in move["ways"]])
    line = np.array([road.points[i] for road, i in chain], dtype=float)
    if "line" in move:
        target = _along_line(line, np.array([[float(x), -float(z)] for x, z in move["line"]]))
        shift = target - line
    else:
        shift = _to_the_right(line, move["right_m"])
    _spread(roads, chain, shift, blend)
    steps = np.linalg.norm(np.diff(line, axis=0), axis=1)
    return {"name": move["name"], "ways": move["ways"], "length_m": round(float(steps.sum()), 1),
            "most_m": round(float(np.linalg.norm(shift, axis=1).max()), 2)}


def _chain(ways: list) -> list[tuple]:
    """[(road, index of the point)] along the ways, each one from the end of the one before."""
    chain: list[tuple] = []
    for k, road in enumerate(ways):
        order = list(range(len(road.points)))
        if k == 0:
            if len(ways) > 1 and _meet(road.points[0], ways[1]):
                order.reverse()
        else:
            last_road, last = chain[-1]
            end = last_road.points[last]
            if np.linalg.norm(road.points[0] - end) > 0.05:
                order.reverse()
            if np.linalg.norm(road.points[order[0]] - end) > 0.05:
                raise ValueError(f"the way {road.id} does not start at the end of the way {last_road.id}")
        chain += [(road, i) for i in order]
    return chain


def _meet(point: np.ndarray, road) -> bool:
    return min(np.linalg.norm(road.points[0] - point), np.linalg.norm(road.points[-1] - point)) <= 0.05


def _stations(line: np.ndarray) -> np.ndarray:
    return np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])


def _to_the_right(line: np.ndarray, rows: list) -> np.ndarray:
    """The move of each point: the meters to the right at its station, with a smooth step between the rows."""
    s = _stations(line)
    at = np.array([float(r[0]) for r in rows])
    value = np.array([float(r[1]) for r in rows])
    k = np.clip(np.searchsorted(at, s, side="right") - 1, 0, len(at) - 2)
    t = np.clip((s - at[k]) / np.maximum(at[k + 1] - at[k], 1e-9), 0.0, 1.0)
    right_m = value[k] + (value[k + 1] - value[k]) * t * t * (3.0 - 2.0 * t)
    # The direction over 4 m to each side: a small step of the line does not turn it.
    ahead = np.column_stack([np.interp(np.minimum(s + 4.0, s[-1]), s, line[:, i]) for i in (0, 1)])
    behind = np.column_stack([np.interp(np.maximum(s - 4.0, 0.0), s, line[:, i]) for i in (0, 1)])
    d = ahead - behind
    d /= np.maximum(np.linalg.norm(d, axis=1), 1e-9)[:, None]
    return np.column_stack([d[:, 1], -d[:, 0]]) * right_m[:, None]


def _along_line(line: np.ndarray, target: np.ndarray) -> np.ndarray:
    """The point of the new line for each point: at the same share of the length."""
    s, t = _stations(line), _stations(target)
    at = s / s[-1] * t[-1]
    return np.column_stack([np.interp(at, t, target[:, i]) for i in (0, 1)])


def _spread(roads: list, chain: list[tuple], shift: np.ndarray, blend: float) -> None:
    """Moves the points of the chain by "shift", and the points of the other
    roads by the shift of the nearest point of the chain along the roads, less
    with the distance (0 at "blend"). One node of two roads moves one time."""
    key_of: dict = {}
    for road in roads:
        nodes = _node_index(road)
        for i in range(len(road.points)):
            key_of[(road.id, i)] = ("ref", road.refs[nodes[i]]) if i in nodes else (road.id, i)
    links: dict = {}
    for road in roads:
        steps = np.linalg.norm(np.diff(road.points, axis=0), axis=1)
        for i, step in enumerate(steps):
            a, b = key_of[(road.id, i)], key_of[(road.id, i + 1)]
            links.setdefault(a, []).append((b, float(step)))
            links.setdefault(b, []).append((a, float(step)))
    best: dict = {}
    moved: dict = {}
    queue = []
    for (road, i), d in zip(chain, shift):
        key = key_of[(road.id, i)]
        best[key] = 0.0
        moved[key] = d
        heapq.heappush(queue, (0.0, str(key), key, tuple(d)))
    while queue:
        distance, _, key, d = heapq.heappop(queue)
        if distance > best.get(key, np.inf):
            continue
        moved[key] = np.array(d) * (1.0 - distance / blend)
        for other, step in links.get(key, []):
            far = distance + step
            if far < blend and far < best.get(other, np.inf):
                best[other] = far
                heapq.heappush(queue, (far, str(other), other, d))
    for road in roads:
        nodes = _node_index(road)
        for i in range(len(road.points)):
            d = moved.get(key_of[(road.id, i)])
            if d is None or not np.any(d):
                continue
            road.points[i] = road.points[i] + d
            if i in nodes:
                road.node_points[nodes[i]] = road.points[i]


def _node_index(road) -> dict[int, int]:
    """{index in road.points: index in road.refs} (roads.densify keeps the nodes)."""
    result = {}
    at = 0
    for k, node in enumerate(road.node_points):
        while at < len(road.points) and np.linalg.norm(road.points[at] - node) > 0.01:
            at += 1
        if at < len(road.points):
            result[at] = k
            at += 1
    return result


def changed_shapes(before: list, after: list, margin: float) -> list:
    """The places where the roads "after" are not as the roads "before": the
    roads with another width, the roads that came or went, and the parts of the
    lines that moved, each one with "margin" beside the wider road."""
    old = {r.id: r for r in before}
    new = {r.id: r for r in after}
    shapes = []

    def add(road, half: float, part=None) -> None:
        points = road.points if part is None else road.points[part]
        if len(points) >= 2:
            shapes.append(LineString(points).buffer(half + margin))

    for i in sorted(old.keys() | new.keys()):
        a, b = old.get(i), new.get(i)
        if a is None or b is None:
            add(a or b, (a or b).width / 2.0)
            continue
        half = max(a.width, b.width) / 2.0
        if a.width != b.width or len(a.points) != len(b.points):
            add(a, half)
            add(b, half)
            continue
        moved = np.linalg.norm(a.points - b.points, axis=1) > 0.01
        if moved.any():
            first, last = np.flatnonzero(moved)[[0, -1]]
            part = slice(max(first - 1, 0), last + 2)
            add(a, half, part)
            add(b, half, part)
    return shapes

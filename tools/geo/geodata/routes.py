"""The graph of the roads and the routes of the traffic (plan 0032, D6, R4).

The traffic moves on the first streets of plan 0032: the streets of each group
of data/geo/routes.json (a list of names and a box in game x, z). A road of
such a name is in the graph where its nodes are in the box. The roads that
meet a street of the graph are in the graph too, as side roads: from the
street to the next street of the graph when that is at most connect_m away,
else for side_m. A vehicle comes in and goes out at the end of a side road or
of a street at the edge of its box (an exit).

The graph is cut at each node that two parts share (a junction) and at each
end. Each part of a two-way road has two lanes, one in each direction, a
quarter of the width to the right of the middle (traffic in Vietnam keeps to
the right). A one-way road has one lane in the middle, in the direction of the
road. "half" is the half width that the vehicles of a lane can use. A street
with a known asphalt (roads.py, curb_to_curb()) has its lanes between its
curbs: the width is its asphalt (plan 0032, Q5 and Q14).

At the end of a lane, "next" gives the lanes that a vehicle can take and the
chance of each: the weight of the kind of the next road (a hẻm has the weight
"hem"), times "straight" when the turn is less than straight_deg, times
"same_name" when the road goes on with the same name. A vehicle does not turn
back, unless the junction has no other way. An exit has no next lane.

The output is in game coordinates: x, the height, z (z = -map y).
"""

from __future__ import annotations

import math

import numpy as np

from .roads import asphalt_side


def make(config: dict, road_list) -> dict:
    pieces, index = _pieces(config, road_list)
    segments = _segments(pieces, index)
    return _record(config, segments, config["kinds"])


def street_ways(config: dict, road_list) -> set[int]:
    """The ids of the roads of the graph: the streets of the traffic."""
    return {road.id for road, _lo, _hi in _pieces(config, road_list)[0]}


def _pieces(config: dict, road_list) -> tuple[list[tuple], dict]:
    usable = [r for r in road_list
              if r.type in config["kinds"] and r.points is not None and len(r.points) >= 2 and len(r.refs) >= 2]
    index = {r.id: _node_indices(r) for r in usable}
    pieces = _core_pieces(config, usable, index)
    core_refs = {road.refs[k] for road, lo, hi in pieces for k, i in enumerate(index[road.id]) if lo <= i <= hi}
    pieces += _side_pieces(config, usable, index, pieces, core_refs)
    return pieces, index


def _node_indices(road) -> list[int]:
    """The index in road.points of each node of the road. The points have the
    nodes in their order (roads.densify keeps them)."""
    out = [0]
    for k in range(1, len(road.node_points)):
        rest = road.points[out[-1] + 1:]
        if len(rest) == 0:
            out.append(len(road.points) - 1)
            continue
        d = np.linalg.norm(rest - road.node_points[k], axis=1)
        close = np.nonzero(d < 0.01)[0]
        out.append(out[-1] + 1 + int(close[0] if len(close) else np.argmin(d)))
    return out


def _game(road) -> np.ndarray:
    return np.column_stack([road.points[:, 0], -road.points[:, 1]])


def _in_box(point, box) -> bool:
    x, z = point
    return box[0] <= x <= box[1] and box[2] <= z <= box[3]


def _core_pieces(config, usable, index) -> list[tuple]:
    """The parts of the streets of the groups in their boxes: runs of nodes in the box."""
    pieces = []
    for road in usable:
        boxes = [g["box"] for g in config["groups"] if road.name and road.name in g["streets"]]
        if not boxes:
            continue
        game = _game(road)
        inside = [any(_in_box(game[i], b) for b in boxes) for i in index[road.id]]
        k = 0
        while k < len(inside):
            if not inside[k]:
                k += 1
                continue
            start = k
            while k + 1 < len(inside) and inside[k + 1]:
                k += 1
            if k > start:
                pieces.append((road, index[road.id][start], index[road.id][k]))
            k += 1
    return pieces


def _side_pieces(config, usable, index, core, core_refs) -> list[tuple]:
    """The side roads: from each node of a street of the graph, along each other
    road of that node, to the next node of a street of the graph when it is at
    most connect_m away, else for side_m."""
    side_m, connect_m = float(config["side_m"]), float(config["connect_m"])
    own = {}
    for road, lo, hi in core:
        own.setdefault(road.id, []).append((lo, hi))
    seen = set()
    out = []
    for road in usable:
        nodes = index[road.id]
        steps = np.linalg.norm(np.diff(road.points, axis=0), axis=1)
        for k, ref in enumerate(road.refs):
            if ref not in core_refs or any(lo <= nodes[k] <= hi for lo, hi in own.get(road.id, [])):
                continue
            for direction in (1, -1):
                end = _side_end(road, nodes, k, direction, steps, core_refs, side_m, connect_m)
                if end is None:
                    continue
                lo, hi = min(nodes[k], end), max(nodes[k], end)
                if (road.id, lo, hi) not in seen:
                    seen.add((road.id, lo, hi))
                    out.append((road, lo, hi))
    return out


def _side_end(road, nodes, k, direction, steps, core_refs, side_m, connect_m) -> int | None:
    """The point index where a side road from node k ends, or None when the road has no point that way."""
    start = nodes[k]
    last = len(road.points) - 1 if direction > 0 else 0
    if start == last:
        return None
    # The next node of a street of the graph along the road.
    m = k + direction
    length_to = {}
    while 0 <= m < len(nodes):
        a, b = sorted((start, nodes[m]))
        length_to[m] = float(steps[a:b].sum())
        if road.refs[m] in core_refs:
            if length_to[m] <= connect_m:
                return nodes[m]
            break
        m += direction
    # Else the side road goes for side_m (or to the end of the road).
    length = 0.0
    i = start
    while i != last and length < side_m:
        length += float(steps[min(i, i + direction)])
        i += direction
    return i


def _segments(pieces, index) -> list[tuple]:
    """The pieces cut at each node that two pieces share. A segment is (road, lo, hi, key of lo, key of hi)."""
    def key(road, i):
        nodes = index[road.id]
        if i in nodes:
            return ("ref", road.refs[nodes.index(i)])
        return ("cut", road.id, i)

    count: dict = {}
    for road, lo, hi in pieces:
        for k, i in enumerate(index[road.id]):
            if lo < i < hi:
                count[road.refs[k]] = count.get(road.refs[k], 0) + 1
            elif i in (lo, hi):
                count[road.refs[k]] = count.get(road.refs[k], 0) + 2
    segments = []
    for road, lo, hi in pieces:
        cuts = [lo] + [i for k, i in enumerate(index[road.id]) if lo < i < hi and count[road.refs[k]] >= 2] + [hi]
        for a, b in zip(cuts[:-1], cuts[1:]):
            segments.append((road, a, b, key(road, a), key(road, b)))
    return segments


def _unit(v: np.ndarray) -> np.ndarray:
    n = float(math.hypot(v[0], v[1]))
    return v / n if n > 1e-9 else np.zeros(2)


def _offset(line: np.ndarray, distance: float) -> np.ndarray:
    """The line moved to its right side (in game x, z: right = (-dz, dx)) by distance."""
    if distance == 0.0:
        return line.copy()
    units = [_unit(b - a) for a, b in zip(line[:-1], line[1:])]
    for i in range(1, len(units)):
        if not units[i].any():
            units[i] = units[i - 1]
    for i in range(len(units) - 2, -1, -1):
        if not units[i].any():
            units[i] = units[i + 1]
    out = []
    for j in range(len(line)):
        if j == 0:
            d = units[0]
        elif j == len(line) - 1:
            d = units[-1]
        else:
            d = _unit(units[j - 1] + units[j])
            if not d.any():
                d = units[j]
        out.append(line[j] + distance * np.array([-d[1], d[0]]))
    return np.array(out)


def _direction(line: np.ndarray, at_end: bool) -> np.ndarray:
    pairs = zip(line[-2::-1], line[:0:-1]) if at_end else zip(line[:-1], line[1:])
    for a, b in pairs:
        d = _unit(b - a)
        if d.any():
            return d
    return np.zeros(2)


def _record(config, segments, kinds) -> dict:
    node_ids: dict = {}
    nodes = []
    degree: dict = {}

    def node(k, pos):
        if k not in node_ids:
            node_ids[k] = len(nodes)
            nodes.append({"id": len(nodes), "pos": [round(float(pos[0]), 2), round(float(pos[1]), 2)]})
        return node_ids[k]

    edges = []
    twins = {}
    centers = []
    for s, (road, lo, hi, key_lo, key_hi) in enumerate(segments):
        game = _game(road)[lo:hi + 1]
        heights = list(road.heights[lo:hi + 1]) if len(road.heights) == len(road.points) else [0.0] * (hi - lo + 1)
        a, b = node(key_lo, game[0]), node(key_hi, game[-1])
        degree[a] = degree.get(a, 0) + 1
        degree[b] = degree.get(b, 0) + 1
        if road.oneway:
            directions = [not getattr(road, "oneway_reverse", False)]
        else:
            directions = [True, False]
        made = []
        across = road.asphalt if road.asphalt > 0.0 else road.width
        # The middle of the asphalt is not on the line of a road with one sidewalk.
        middle = _offset(game, asphalt_side(road)) if road.asphalt > 0.0 else game
        for forward in directions:
            line = middle if forward else middle[::-1]
            h = heights if forward else heights[::-1]
            lane = _offset(line, 0.0 if road.oneway else across / 4.0)
            length = float(np.sum(np.linalg.norm(np.diff(lane, axis=0), axis=1)))
            edge = {"id": len(edges), "road": road.id, "name": road.name, "type": road.type, "hem": road.hem,
                    "oneway": road.oneway, "width": road.width, "from": a if forward else b, "to": b if forward else a,
                    "length": round(length, 2), "half": round(across / (2.0 if road.oneway else 4.0), 3),
                    "points": [[round(float(p[0]), 2), round(float(hh), 2), round(float(p[1]), 2)]
                               for p, hh in zip(lane, h)]}
            edges.append(edge)
            centers.append(line)
            made.append(edge["id"])
        if len(made) == 2:
            twins[made[0]], twins[made[1]] = made[1], made[0]
    for n in nodes:
        n["exit"] = degree.get(n["id"], 0) == 1
        n["junction"] = degree.get(n["id"], 0) >= 3
    starting: dict = {}
    for e in edges:
        starting.setdefault(e["from"], []).append(e["id"])
    straight_cos = math.cos(math.radians(float(config["straight_deg"])))
    for e in edges:
        e["next"] = []
        if nodes[e["to"]]["exit"]:
            continue
        twin = twins.get(e["id"])
        choices = [o for o in starting.get(e["to"], []) if o != twin]
        if not choices:
            if twin is not None:
                e["next"] = [[twin, 1.0]]
            continue
        coming = _direction(centers[e["id"]], at_end=True)
        weights = []
        for o in choices:
            other = edges[o]
            w = float(kinds[other["type"]])
            if other["hem"]:
                w = min(w, float(config["hem"]))
            if float(np.dot(coming, _direction(centers[o], at_end=False))) > straight_cos:
                w *= float(config["straight"])
            if e["name"] and other["name"] == e["name"]:
                w *= float(config["same_name"])
            weights.append(w)
        total = sum(weights)
        chances = [round(w / total, 4) for w in weights]
        chances[-1] = round(1.0 - sum(chances[:-1]), 4)
        e["next"] = [[o, c] for o, c in zip(choices, chances)]
    return {"note": "Plan 0032, D6 and R4: the graph of the roads and the lanes of the traffic, made by "
                    "tools/geo/build.py (geodata/routes.py) from data/geo/routes.json. Do not change by hand.",
            "status": config.get("status", "Check"),
            "nodes": nodes, "edges": edges}

"""The graph of the roads and the routes of the traffic (plan 0032, D6, R4).

The traffic moves on the first streets of plan 0032: the streets of each group
of data/geo/routes.json (a list of names and a box in game x, z). A road of
such a name is in the graph where its nodes are in the box. The roads that
meet a street of the graph are in the graph too, as side roads: from the
street to the next street of the graph when that is at most connect_m away,
else for side_m. A vehicle comes in and goes out at the end of a side road or
of a street at the edge of its box (an exit).

Plan 0036, step 4 (R11): with "whole_town" in the configuration, the graph has all
the roads of "kinds", each one from its start to its end. The streets of the
groups still say which streets have their asphalt from curb to curb
(street_ways(), roads.curb_to_curb()). The lanes of the other streets are
between the curbs that the game draws (asphalt_of()). An exit is then the end
of a dead end or of a road at the edge of the map.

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

The output is in game coordinates: x, the height, z (z = -map y). packed()
puts the graph into columns of numbers for the file (data/geo/build/routes.json):
the graph of the whole town has about 16 000 lanes, and the game reads the
columns with no loop over the numbers. unpacked() gives the records back.
write_corners() then adds "corners": the corners and the walls (a point each
WALL_STEP_M) of the houses that stand at the edge of the asphalt near a junction.
A vehicle keeps its box off them in a turn.
"""

from __future__ import annotations

import base64
import json
import math
from pathlib import Path

import numpy as np

from .config import write_json
from .roads import MIN_SIDEWALK_ROAD_M, SIDEWALK_WIDTH_M, asphalt_side, sidewalks_of

# A point of a lane is out when the line without it is at most this far away, on
# the map and in the height (m): only for the roads that are not streets of a group.
SIMPLE_M = 0.05
SIMPLE_UP_M = 0.04
# The side of a tile of the file (m): the game makes the cells of a tile when it needs them.
TILE_M = 250.0
# The reach of a segment in the search of the game past the half of its road (m).
SEARCH_M = 25.0


def make(config: dict, road_list) -> dict:
    """The graph. "streets" of the record: the ids of the ways of the streets of the groups and of their side roads."""
    pieces, index = _pieces(config, road_list)
    streets = {road.id for road, _lo, _hi in pieces}
    if config.get("whole_town"):
        usable = [r for r in road_list if _is_usable(config, r) and not r.tunnel]
        index = {r.id: _node_indices(r) for r in usable}
        segments = _segments([(r, 0, len(r.points) - 1) for r in usable], index)
        return {**_record(config, segments, config["kinds"], streets), "streets": sorted(streets)}
    return {**_record(config, _segments(pieces, index), config["kinds"]), "streets": sorted(streets)}


def _is_usable(config: dict, road) -> bool:
    return road.type in config["kinds"] and road.points is not None and len(road.points) >= 2 and len(road.refs) >= 2


def asphalt_of(road) -> tuple[float, float]:
    """The asphalt of a road between its curbs, and how far its middle is to the
    right of the line of the road (m)."""
    if road.asphalt > 0.0:
        return road.asphalt, asphalt_side(road)
    walks = sidewalks_of(road) if road.width >= MIN_SIDEWALK_ROAD_M else 0
    return road.width - walks * SIDEWALK_WIDTH_M, asphalt_side(road) if walks else 0.0


def street_ways(config: dict, road_list) -> set[int]:
    """The ids of the roads of the graph: the streets of the traffic."""
    return {road.id for road, _lo, _hi in _pieces(config, road_list)[0]}


def _pieces(config: dict, road_list) -> tuple[list[tuple], dict]:
    usable = [r for r in road_list if _is_usable(config, r) and r.type not in config.get("not_beside_streets", [])]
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


def simple(points: np.ndarray, heights: np.ndarray) -> np.ndarray:
    """The indexes of the points that a line needs (SIMPLE_M, SIMPLE_UP_M), its ends too."""
    keep = [0, len(points) - 1]
    todo = [(0, len(points) - 1)]
    along = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))])
    while todo:
        a, b = todo.pop()
        if b - a < 2:
            continue
        middle = slice(a + 1, b)
        way = points[b] - points[a]
        long = max(float(way @ way), 1e-9)
        t = np.clip((points[middle] - points[a]) @ way / long, 0.0, 1.0)
        off = np.linalg.norm(points[middle] - points[a] - t[:, None] * way, axis=1) / SIMPLE_M
        part = (along[middle] - along[a]) / max(along[b] - along[a], 1e-9)
        up = np.abs(heights[middle] - heights[a] - part * (heights[b] - heights[a])) / SIMPLE_UP_M
        worst = np.maximum(off, up)
        k = int(np.argmax(worst))
        if worst[k] > 1.0:
            keep.append(a + 1 + k)
            todo += [(a, a + 1 + k), (a + 1 + k, b)]
    return np.array(sorted(keep))


def _record(config, segments, kinds, as_drawn: set | None = None) -> dict:
    """The graph. as_drawn: the ids of the roads that keep all their points; the
    others keep the points that they need. None: all the roads keep them."""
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
        across, side = asphalt_of(road)
        if as_drawn is not None and road.id not in as_drawn:
            some = simple(game, np.asarray(heights, dtype=float))
            game, heights = game[some], [heights[i] for i in some]
        # The middle of the asphalt is not on the line of a road with one sidewalk.
        middle = _offset(game, side)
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
    # A vehicle also goes out where all the roads only come in.
    starts = {e["from"] for e in edges}
    for n in nodes:
        n["exit"] = degree.get(n["id"], 0) == 1 or n["id"] not in starts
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


# The columns of the file: (name, type of the numbers). A "first" column has one
# number more than its rows: row i has the numbers from first[i] to first[i + 1].
EDGE_COLUMNS = [("from", "i4"), ("to", "i4"), ("road", "i8"), ("kind", "i4"), ("name", "i4"), ("flags", "u1"), ("half", "f4"),
                ("width", "f4")]
# The steps of the numbers of the file (m): small steps make the file small.
POINT_STEP_M = 1.0 / 32.0
HEIGHT_STEP_M = 1.0 / 64.0
# A corner of a house at most this far out of the asphalt, and at most this far from a node, is
# in the way of a vehicle that turns there (m).
CORNER_OUT_M = 0.8
CORNER_NODE_M = 9.0
WALL_STEP_M = 0.5
HEM, ONEWAY = 1, 2
EXIT, JUNCTION = 1, 2


def _text(values, kind: str) -> str:
    return base64.b64encode(np.asarray(values, dtype="<" + kind).tobytes()).decode("ascii")


def _numbers(text: str, kind: str) -> np.ndarray:
    return np.frombuffer(base64.b64decode(text), dtype="<" + kind)


def _steps(values, step: float) -> np.ndarray:
    return np.round(np.asarray(values, dtype=float) / step) * step


def packed(record: dict) -> dict:
    """The graph in columns (base64 of the numbers), and the tiles of the search."""
    nodes, edges = record["nodes"], record["edges"]
    kinds = sorted({e["type"] for e in edges})
    names = sorted({e["name"] for e in edges})
    of_kind, of_name = {k: i for i, k in enumerate(kinds)}, {n: i for i, n in enumerate(names)}
    columns = {
        "from": [e["from"] for e in edges], "to": [e["to"] for e in edges], "road": [e["road"] for e in edges],
        "kind": [of_kind[e["type"]] for e in edges], "name": [of_name[e["name"]] for e in edges],
        "flags": [HEM * e["hem"] + ONEWAY * e["oneway"] for e in edges], "half": [e["half"] for e in edges],
        "width": [e["width"] for e in edges]}
    points = [_steps([[p[0], p[2]] for p in e["points"]], POINT_STEP_M) for e in edges]
    dist = [_steps(np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]), POINT_STEP_M) for p in points]
    into: list = [[] for _ in nodes]
    for e in edges:
        into[e["to"]].append(e["id"])
    tiles: dict = {}
    for e, line in zip(edges, points):
        reach = e["half"] + SEARCH_M + 1.0
        seen = set()
        for a, b in zip(line[:-1], line[1:]):
            low, high = np.minimum(a, b) - reach, np.maximum(a, b) + reach
            for tx in range(int(low[0] // TILE_M), int(high[0] // TILE_M) + 1):
                for tz in range(int(low[1] // TILE_M), int(high[1] // TILE_M) + 1):
                    seen.add((tx, tz))
        for key in seen:
            tiles.setdefault(key, []).append(e["id"])

    def first(rows) -> list:
        return np.concatenate([[0], np.cumsum([len(r) for r in rows])]).astype(int).tolist()
    return {
        "note": record["note"] + " The numbers are in columns: base64 of little-endian numbers (geodata/routes.py, packed()).",
        "status": record["status"], "streets": record["streets"], "kinds": kinds, "names": names,
        "nodes": {"count": len(nodes), "pos": _text([n["pos"] for n in nodes], "f4"),
                  "flags": _text([EXIT * n["exit"] + JUNCTION * n["junction"] for n in nodes], "u1"),
                  "into_first": _text(first(into), "i4"), "into": _text([e for row in into for e in row], "i4")},
        "edges": {"count": len(edges), **{name: _text(columns[name], kind) for name, kind in EDGE_COLUMNS},
                  "points_first": _text(first(points), "i4"), "points": _text(np.vstack(points), "f4"),
                  "dist": _text(np.concatenate(dist), "f4"),
                  "heights": _text(_steps([p[1] for e in edges for p in e["points"]], HEIGHT_STEP_M), "f4"),
                  "next_first": _text(first([e["next"] for e in edges]), "i4"),
                  "next": _text([o for e in edges for o, _c in e["next"]], "i4"),
                  "chances": _text([c for e in edges for _o, c in e["next"]], "f4")},
        "tile_m": TILE_M,
        "tiles": {f"{x}_{z}": _text(sorted(tiles[x, z]), "i4") for x, z in sorted(tiles)}}


def unpacked(data: dict) -> dict:
    """The records of a graph in columns (packed()), as make() gives them."""
    nodes, edges = data["nodes"], data["edges"]
    if isinstance(nodes, list):
        return data
    pos, node_flags = _numbers(nodes["pos"], "f4").reshape(-1, 2), _numbers(nodes["flags"], "u1")
    c = {name: _numbers(edges[name], kind) for name, kind in EDGE_COLUMNS}
    points, heights = _numbers(edges["points"], "f4").reshape(-1, 2), _numbers(edges["heights"], "f4")
    dist = _numbers(edges["dist"], "f4")
    first, next_first = _numbers(edges["points_first"], "i4"), _numbers(edges["next_first"], "i4")
    after, chances = _numbers(edges["next"], "i4"), _numbers(edges["chances"], "f4")

    def number(value) -> float:
        return round(float(value), 4)
    return {
        "note": data["note"], "status": data["status"], "streets": data["streets"],
        "nodes": [{"id": i, "pos": [number(p[0]), number(p[1])], "exit": bool(f & EXIT), "junction": bool(f & JUNCTION)}
                  for i, (p, f) in enumerate(zip(pos, node_flags))],
        "edges": [{"id": i, "road": int(c["road"][i]), "name": data["names"][c["name"][i]], "type": data["kinds"][c["kind"][i]],
                   "hem": bool(c["flags"][i] & HEM), "oneway": bool(c["flags"][i] & ONEWAY), "width": number(c["width"][i]),
                   "from": int(c["from"][i]), "to": int(c["to"][i]), "length": number(dist[first[i + 1] - 1]), "half": number(c["half"][i]),
                   "points": [[number(p[0]), number(h), number(p[1])] for p, h in
                              zip(points[first[i]:first[i + 1]], heights[first[i]:first[i + 1]])],
                   "next": [[int(o), number(x)] for o, x in
                            zip(after[next_first[i]:next_first[i + 1]], chances[next_first[i]:next_first[i + 1]])]}
                  for i in range(edges["count"])]}


def corners(record: dict, points: np.ndarray) -> np.ndarray:
    """The points (game x, z) of the walls of the houses that are in the way of a turn."""
    from scipy.spatial import cKDTree
    from shapely import STRtree, linestrings, points as as_points
    nodes = np.array([n["pos"] for n in record["nodes"]])
    points = np.unique(np.asarray(points, dtype=float).reshape(-1, 2), axis=0)
    if not len(points) or not len(nodes):
        return np.zeros((0, 2))
    points = points[cKDTree(nodes).query(points)[0] <= CORNER_NODE_M]
    half = np.array([e["half"] for e in record["edges"]])
    lanes = STRtree([linestrings([[p[0], p[2]] for p in e["points"]]) for e in record["edges"]])
    at, lane = lanes.query(as_points(points), predicate="dwithin", distance=float(half.max()) + CORNER_OUT_M)
    away = np.array([lanes.geometries[k].distance(g) for k, g in zip(lane, as_points(points)[at])]) - half[lane]
    return points[np.unique(at[away <= CORNER_OUT_M])]


def wall_points(ring: list[float]) -> np.ndarray:
    """The corners of an outline [x, z, x, z, ...], and points on its walls each WALL_STEP_M or less."""
    corner = np.array(ring, dtype=float).reshape(-1, 2)
    after = np.roll(corner, -1, axis=0)
    parts = np.maximum(1, np.ceil(np.linalg.norm(after - corner, axis=1) / WALL_STEP_M)).astype(int)
    return np.vstack([a + (b - a) * (np.arange(n) / n)[:, None] for a, b, n in zip(corner, after, parts)])


def write_corners(build: Path) -> int:
    """Writes "corners" in the file of the graph, from the outlines of the houses in the tiles
    of the town (build/town/). The number of them."""
    path = build / "routes.json"
    if not path.exists():
        return 0
    data = json.loads(path.read_text(encoding="utf-8"))
    graph = unpacked(data)
    from scipy.spatial import cKDTree
    nodes = cKDTree(np.array([n["pos"] for n in graph["nodes"]]).reshape(-1, 2))
    points = [np.zeros((0, 2))]
    for tile in sorted((build / "town").glob("*_*.json")):
        record = json.loads(tile.read_text(encoding="utf-8"))
        for row in record.get("buildings", []) + record.get("lots", []):
            ring = np.array(row[6], dtype=float).reshape(-1, 2)
            middle = (ring.min(axis=0) + ring.max(axis=0)) / 2.0
            if nodes.query(middle)[0] <= CORNER_NODE_M + np.linalg.norm(ring.max(axis=0) - middle):
                points.append(wall_points(row[6]))
    found = np.round(corners(graph, np.vstack(points)), 2)
    tile_of = np.floor(found / TILE_M).astype(int)
    data["corners"] = {f"{x}_{z}": _text(found[(tile_of == (x, z)).all(axis=1)], "f4")
                       for x, z in sorted({(int(t[0]), int(t[1])) for t in tile_of})}
    write_json(path, data, None)
    return len(found)


def read(path: Path) -> dict:
    """The records of the file data/geo/build/routes.json."""
    return unpacked(json.loads(Path(path).read_text(encoding="utf-8")))

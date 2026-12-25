#!/usr/bin/env python3
"""The ways of the wide vehicles in the traffic (plan 0037, step 4, R15): data/geo/build/wide_turns.json.

A two-wheeler finds its way in the game with the rules of boids. A car, a truck, and a three-wheeler need
room in a turn, so this tool finds their ways on the map before the game starts. For each class of vehicle
(CLASSES of data/traffic.json, "wide") it looks at each lane of routes.json, and at each turn from a lane
into its next lane:

* The two axles of the vehicle go along the line of the lane, with a constant offset to the right. The box
  of the vehicle is around the line from its rear axle to its front axle.
* A turn is a curve from a point of the lane to a point of the next lane. The offsets at its two ends and
  their distances from the node come from a list, the smallest change first. The vehicle can use the other
  half of the road there, as a driver does in a small street.
* A lane or a turn is good when each box is on the road (the bands of the lanes, as TrafficRoutes.road_point()),
  no corner of a house is in it, and the vehicle does not turn more than its least radius permits.
* Then only the lanes stay from which the vehicle can go on for ever (the large groups of lanes where each lane
  leads to each other one): a wide vehicle never turns around and never stands at a dead end.

Run it after build.py and fronts.py (routes.json has the corners of the houses then):
    python tools/city/wide_turns.py [--workers 4] [--only van]
(--only keeps the other classes of the file.)
"""

from __future__ import annotations

import base64
import json
import math
import multiprocessing
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np
import shapely
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from shapely.strtree import STRtree

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "geo"))

from geodata import routes  # noqa: E402
from geodata.config import write_json  # noqa: E402

BUILD = ROOT / "data" / "geo" / "build"
OUT = "wide_turns.json"
STEP_M = 0.5
# The offset of a lane goes to the offset of a turn on this way (m).
BLEND_M = 8.0
# A box can be this far off the bands of the lanes (the steps of the numbers), and a house stays this far from it (m).
OFF_M = 0.04
HOUSE_M = 0.15
# The edge of the box stays this far from the curb on a lane (m).
CURB_M = 0.25
# The ends of a turn: their distances from the node (m), and their offsets from the line of the lane (m).
REACHES = (3.0, 6.0, 9.0, 13.0)
SIDES = (0.0, -0.8, -1.6, -2.6)
HANDLES = (0.42, 0.6)
# A turn back is not a turn of a wide vehicle (radians).
MOST_TURN = 2.6
# A group of lanes stays when it is at least this long (m).
GROUP_M = 1500.0
# A vehicle can turn across a lane shorter than this, into the lane after it (m).
SHORT_M = 16.0
OFFSET_STEP, REACH_STEP = 0.05, 0.5


class Lane:
    """The line of a lane with its distances."""

    def __init__(self, edge: dict) -> None:
        points = np.array([[p[0], p[2]] for p in edge["points"]], dtype=float)
        keep = np.concatenate([[True], np.linalg.norm(np.diff(points, axis=0), axis=1) > 1e-6])
        self.points = points[keep]
        steps = np.linalg.norm(np.diff(self.points, axis=0), axis=1)
        self.dist = np.concatenate([[0.0], np.cumsum(steps)])
        self.units = np.diff(self.points, axis=0) / steps[:, None] if len(steps) else np.zeros((1, 2))
        # The direction at each point, as TrafficRoutes._moved(): the mean of the two parts.
        at = np.vstack([self.units[:1], self.units[:-1] + self.units[1:], self.units[-1:]]) if len(steps) else np.zeros((1, 2))
        length = np.linalg.norm(at, axis=1)
        self.at = np.where(length[:, None] > 1e-3, at / np.maximum(length, 1e-9)[:, None], np.vstack([self.units, self.units[-1:]]))
        self.length = float(self.dist[-1])
        self.half = float(edge["half"])
        self.edge = edge

    def place(self, s) -> tuple[np.ndarray, np.ndarray]:
        """The points and the directions at the distances s."""
        s = np.clip(np.atleast_1d(np.asarray(s, dtype=float)), 0.0, self.length)
        k = np.clip(np.searchsorted(self.dist, s, side="right") - 1, 0, len(self.units) - 1)
        t = (s - self.dist[k]) / np.maximum(self.dist[k + 1] - self.dist[k], 1e-9)
        way = self.at[k] * (1.0 - t)[:, None] + self.at[k + 1] * t[:, None]
        way /= np.maximum(np.linalg.norm(way, axis=1), 1e-9)[:, None]
        return self.points[k] + (s - self.dist[k])[:, None] * self.units[k], way

    def line(self, s, offset) -> np.ndarray:
        p, d = self.place(s)
        return p + np.column_stack([-d[:, 1], d[:, 0]]) * np.broadcast_to(offset, len(p))[:, None]


def smooth(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def resampled(line: np.ndarray, step: float = STEP_M) -> tuple[np.ndarray, np.ndarray]:
    long = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    s = np.arange(0.0, long[-1], step)
    return np.column_stack([np.interp(s, long, line[:, 0]), np.interp(s, long, line[:, 1])]), s


def boxes(line: np.ndarray, kind: dict) -> tuple[np.ndarray, np.ndarray]:
    """The corners of the box (n x 4 x 2) with its rear axle at each point of the line that has room for the
    front axle, and the headings."""
    points, s = resampled(line)
    base = float(kind["wheelbase"])
    count = int(np.searchsorted(s, s[-1] - base)) if len(s) else 0
    if count < 2:
        return np.zeros((0, 4, 2)), np.zeros(0)
    front = np.column_stack([np.interp(s[:count] + base, s, points[:, 0]), np.interp(s[:count] + base, s, points[:, 1])])
    way = front - points[:count]
    way /= np.maximum(np.linalg.norm(way, axis=1), 1e-9)[:, None]
    side = np.column_stack([-way[:, 1], way[:, 0]]) * float(kind["width"]) / 2.0
    ends = float(kind["length"]) - base
    back = points[:count] - way * ends * 0.5
    head = points[:count] + way * (base + ends * 0.5)
    corners = np.stack([head + side, head - side, back - side, back + side], axis=1)
    return corners, np.unwrap(np.arctan2(way[:, 1], way[:, 0]))


def bends(headings: np.ndarray, radius: float) -> bool:
    """True when the vehicle can turn as fast as the line does (over 1 m)."""
    k = max(1, round(1.0 / STEP_M))
    return len(headings) <= k or float(np.abs(headings[k:] - headings[:-k]).max()) <= k * STEP_M / radius + 0.02


def angle_of(a: "Lane", b: "Lane") -> float:
    """The angle from the end of a lane to the start of the next one."""
    return abs(math.remainder(math.atan2(*b.units[0][::-1]) - math.atan2(*a.units[-1][::-1]), math.tau))


class Roads:
    """The road near a place (the bands of the lanes), and the corners of the houses."""

    def __init__(self, lanes: list[Lane], corners: np.ndarray) -> None:
        self.bands = [shapely.linestrings(l.points if len(l.points) > 1 else np.repeat(l.points, 2, axis=0)).buffer(l.half + OFF_M)
                      for l in lanes]
        self.tree = STRtree(self.bands)
        self.corners = STRtree(shapely.points(corners)) if len(corners) else None
        self.areas: dict = {}

    def area(self, key, shape):
        if key not in self.areas:
            some = shapely.union_all([self.bands[i] for i in self.tree.query(shape)])
            shapely.prepare(some)
            self.areas[key] = some
        return self.areas[key]

    def holds(self, area, corners: np.ndarray) -> bool:
        polygons = shapely.polygons(corners)
        if not shapely.covers(area, polygons).all():
            return False
        return self.corners is None or self.corners.query(polygons, predicate="dwithin", distance=HOUSE_M).size == 0


def may_use(edge: dict, kind: dict) -> bool:
    """R15: the vehicle has free_m of the road on each side of it, and the road is wide enough for its kind."""
    across = float(edge["half"]) * (2.0 if edge["oneway"] else 4.0)
    least = kind.get("hem_m") if edge["hem"] else kind["street_m"]
    return least is not None and across >= float(least) - 0.01 and across >= float(kind["width"]) + 2.0 * float(kind["free_m"])


def lane_offset(lane: Lane, kind: dict) -> list[float]:
    """The offsets of the vehicle on a lane, the best one first: near the curb for a slow kind."""
    room = lane.half - float(kind["width"]) / 2.0 - CURB_M
    first = min(max(room, 0.0), float(kind.get("to_curb_m", 0.0))) if room > 0.0 else room
    return [first] + [o for o in (0.0, room, room - 0.3, room - 0.6, room - 1.0) if o < first - 0.05]


def lanes_of(kind: dict, lanes: list[Lane], roads: Roads) -> dict[int, float]:
    """The lanes that a vehicle of this kind can go along, with its offset."""
    out = {}
    for i, lane in enumerate(lanes):
        if not may_use(lane.edge, kind):
            continue
        area = roads.area(("lane", i), roads.bands[i])
        s = np.arange(0.0, lane.length + 0.25, 0.5)
        for offset in lane_offset(lane, kind):
            corners, headings = boxes(lane.line(s, offset), kind)
            if not len(corners) or (roads.holds(area, corners) and bends(headings, float(kind["radius"]))):
                out[i] = round(offset / OFFSET_STEP) * OFFSET_STEP
                break
    return out


def turn_line(a: Lane, b: Lane, turn: tuple, offsets: tuple[float, float]) -> np.ndarray:
    """The line of a turn with the ends of the two lanes: turn is (reach on a, reach on b, side on a, side on b, handle)."""
    ra, rb, sa, sb, handle = turn
    before = np.arange(max(a.length - ra - BLEND_M - 6.0, 0.0), a.length - ra, 0.5)
    after = np.arange(rb, min(rb + BLEND_M + 6.0, b.length), 0.5) + 0.0
    one = a.line(before, offsets[0] + (sa - offsets[0]) * smooth((before - (a.length - ra - BLEND_M)) / BLEND_M)) if len(before) else np.zeros((0, 2))
    two = b.line(after, sb + (offsets[1] - sb) * smooth((after - rb) / BLEND_M)) if len(after) else np.zeros((0, 2))
    p0, d0 = a.line(a.length - ra, sa)[0], a.place(a.length - ra)[1][0]
    p3, d3 = b.line(rb, sb)[0], b.place(rb)[1][0]
    long = float(np.linalg.norm(p3 - p0))
    t = np.linspace(0.0, 1.0, max(3, int(long / 0.4) + 1))[:, None]
    p1, p2 = p0 + d0 * long * handle, p3 - d3 * long * handle
    curve = (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t ** 2 * p2 + t ** 3 * p3
    line = np.vstack([one, curve, two])
    keep = np.concatenate([[True], np.linalg.norm(np.diff(line, axis=0), axis=1) > 0.01])
    return line[keep]


def reaches(lane: Lane) -> list[float]:
    """The distances from the node on a lane: at most half of the lane. The map has lanes of 1 m to 6 m between two nodes."""
    some = [r for r in REACHES if r <= lane.length * 0.5]
    return some or [math.floor(lane.length * 0.5 / REACH_STEP) * REACH_STEP]


def turns_from(a: Lane, b: Lane, kind: dict, offsets: tuple[float, float]):
    """The turns to look at, the smallest change first."""
    angle = angle_of(a, b)
    some = []
    if angle > MOST_TURN:
        return some
    for ra in reaches(a):
        for rb in reaches(b):
            for sa in SIDES if angle > 0.35 else (0.0,):
                for sb in SIDES if angle > 0.35 else (0.0,):
                    one, two = offsets[0] + sa, offsets[1] + sb
                    # Not past the far curb, and not past the near one.
                    if any(o > l.half - float(kind["width"]) / 2.0 or o < -(1.0 if l.edge["oneway"] else 3.0) * l.half + float(kind["width"]) / 2.0
                           for o, l in ((one, a), (two, b))):
                        continue
                    for handle in HANDLES if angle > 0.35 else HANDLES[:1]:
                        cost = 2.0 * abs(sa) + 1.4 * abs(sb) + 0.12 * (ra + rb) + (0.3 if handle != HANDLES[0] else 0.0)
                        some.append((cost, (ra, rb, one, two, handle)))
    some.sort(key=lambda x: x[0])
    return [t for _c, t in some]


def turn_of(a: Lane, b: Lane, kind: dict, offsets: tuple[float, float], roads: Roads, key) -> tuple | None:
    middle = shapely.points(a.points[-1]).buffer(40.0)
    area = roads.area(("node", key), middle)
    for turn in turns_from(a, b, kind, offsets):
        corners, headings = boxes(turn_line(a, b, turn, offsets), kind)
        if len(corners) and bends(headings, float(kind["radius"])) and roads.holds(area, corners):
            return turn
    return None


def for_ever(used: dict[int, float], turns: dict[tuple[int, int], tuple], lanes: list[Lane]) -> set[int]:
    """The lanes of the large groups where each lane leads to each other one."""
    if not turns:
        return set()
    pairs = np.array(list(turns))
    n = len(lanes)
    _, label = connected_components(coo_matrix((np.ones(len(pairs)), (pairs[:, 0], pairs[:, 1])), shape=(n, n)), directed=True,
                                    connection="strong")
    long: dict[int, float] = defaultdict(float)
    many: dict[int, int] = defaultdict(int)
    for i in used:
        long[label[i]] += lanes[i].length
        many[label[i]] += 1
    # One long lane alone (a road out of the map) is not a group: it ends.
    return {i for i in used if long[label[i]] >= GROUP_M and many[label[i]] > 1}


def text(values, kind: str) -> str:
    return base64.b64encode(np.asarray(values, dtype="<" + kind).tobytes()).decode("ascii")


_STATE: dict = {}


def _turn_at(job: tuple) -> tuple | None:
    a, b, kind, offsets, node = job
    return turn_of(a, b, kind, offsets, _STATE["roads"], node)


def ways_of(kind: dict, graph: dict, lanes: list[Lane], roads: Roads, workers: int = 2) -> tuple[dict, dict]:
    """The lanes with their offsets, and the turns of a class of vehicle."""
    used = lanes_of(kind, lanes, roads)
    twin = {}
    ends = defaultdict(list)
    for e in graph["edges"]:
        ends[(e["road"], e["from"], e["to"])].append(e["id"])
    for e in graph["edges"]:
        twin[e["id"]] = set(ends.get((e["road"], e["to"], e["from"]), []))
    pairs = [(i, o) for i in used for o, _c in graph["edges"][i]["next"] if o in used and o not in twin[i]]
    # The turns at one node come one after the other: they use the same area.
    pairs.sort(key=lambda p: (graph["edges"][p[0]]["to"], p))
    of_node = [(lanes[i], lanes[o], kind, (used[i], used[o]), graph["edges"][i]["to"]) for i, o in pairs]
    _STATE["roads"] = roads
    with multiprocessing.get_context("fork").Pool(workers) as pool:
        found = pool.map(_turn_at, of_node, chunksize=32)
        turns = {pair: turn for pair, turn in zip(pairs, found) if turn}
        # Across a lane that is too short for a turn (the arcs of a roundabout), to the lane after it.
        past = sorted({(i, o) for i, short in pairs if (i, short) not in turns and lanes[short].length < SHORT_M
                       for o, _c in graph["edges"][short]["next"] if o in used and o not in twin[i] and o not in twin[short] and o != i}
                      - set(turns), key=lambda p: (graph["edges"][p[0]]["to"], p))
        found = pool.map(_turn_at, [(lanes[i], lanes[o], kind, (used[i], used[o]), graph["edges"][i]["to"]) for i, o in past], chunksize=32)
        turns.update({pair: turn for pair, turn in zip(past, found) if turn})
    stay = for_ever(used, turns, lanes)
    return {i: used[i] for i in used if i in stay}, {k: t for k, t in turns.items() if k[0] in stay and k[1] in stay}


def main() -> int:
    workers = int(sys.argv[sys.argv.index("--workers") + 1]) if "--workers" in sys.argv else 4
    data = json.loads((BUILD / "routes.json").read_text(encoding="utf-8"))
    graph = routes.unpacked(data)
    corners = [routes._numbers(t, "f4").reshape(-1, 2) for t in data.get("corners", {}).values()]
    lanes = [Lane(e) for e in graph["edges"]]
    roads = Roads(lanes, np.vstack(corners) if corners else np.zeros((0, 2)))
    classes = json.loads((ROOT / "data" / "traffic.json").read_text(encoding="utf-8"))["wide"]
    out = {"note": "Plan 0037, R15: the lanes and the turns of the wide vehicles, made by tools/city/wide_turns.py from routes.json and "
                   "the classes of data/traffic.json (\"wide\"). Do not change by hand. Numbers in base64: \"lanes\" (i4), \"offsets\" "
                   "(i1, steps of 0.05 m to the right), \"from\" and \"to\" (i4: a lane and its next lane), \"turns\" (i1: the reach on each lane "
                   "in steps of 0.5 m, the offset at each end in steps of 0.05 m, and the handles in steps of 0.01).",
           "status": "check", "blend_m": BLEND_M, "classes": {}}
    only = sys.argv[sys.argv.index("--only") + 1] if "--only" in sys.argv else ""
    before = json.loads((BUILD / OUT).read_text(encoding="utf-8"))["classes"] if only else {}
    for name, kind in classes.items():
        if only and name != only:
            out["classes"][name] = before[name]
            continue
        used, turns = ways_of(kind, graph, lanes, roads, workers)
        keys = sorted(turns)
        rows = [[round(turns[k][0] / REACH_STEP), round(turns[k][1] / REACH_STEP), round(turns[k][2] / OFFSET_STEP),
                 round(turns[k][3] / OFFSET_STEP), round(turns[k][4] * 100)] for k in keys]
        out["classes"][name] = {"lanes": text(sorted(used), "i4"), "offsets": text([round(used[i] / OFFSET_STEP) for i in sorted(used)], "i1"),
                                "from": text([k[0] for k in keys], "i4"), "to": text([k[1] for k in keys], "i4"), "turns": text(rows, "i1")}
        could = [i for i, l in enumerate(lanes) if may_use(l.edge, kind)]
        km = sum(lanes[i].length for i in used) / 1000.0
        print(f"{name}: {km:.0f} km of {sum(lanes[i].length for i in could) / 1000.0:.0f} km of lanes that are wide enough, {len(turns)} turns", flush=True)
    write_json(BUILD / OUT, out, None)
    print(f"{OUT}: {(BUILD / OUT).stat().st_size / 1024:.0f} KB")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

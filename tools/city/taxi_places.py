#!/usr/bin/env python3
"""The places where a group waits for a taxi (plan 0038, R8): data/geo/build/taxi_places.json.

The map gives bến xe, the hotels, and the restaurants; the places along Thùy Vân are for Bãi Sau. At each
one the tool looks for a free part of the curb where a car can stop: not near a junction, not in front of a
hẻm or a gate, not where another vehicle stands, and with free ground for the group beside it. The file has
only the kind of the place, never a name.

The settings are "taxi" in data/world/standing.json. Run it after tools/city/standing.py:
    python tools/city/taxi_places.py
"""

from __future__ import annotations

import json
import math
import sys
from collections import Counter

import numpy as np
import shapely
from shapely.geometry import Polygon

import standing
from standing import BUILD, ROOT, row, unit

sys.path.insert(0, str(ROOT / "tools" / "geo"))

from geodata import osm, projection  # noqa: E402

OUT = "taxi_places.json"
OF_TAGS = {("tourism", "hotel"): "hotel", ("tourism", "resort"): "hotel", ("leisure", "resort"): "hotel",
           ("amenity", "restaurant"): "restaurant", ("amenity", "bus_station"): "bus"}


def of_map(path, origin: dict) -> list[tuple[str, float, float, bool]]:
    """The places of the map: (kind, x, z, True when the map has its building)."""
    data = osm.read(path)
    game = projection.Projection(float(origin["utm_e"]), float(origin["utm_n"]))
    out = []
    for tags, lon, lat, whole in [(n.tags, n.lon, n.lat, False) for n in data.nodes] + \
            [(a.tags, a.geometry.centroid.x, a.geometry.centroid.y, True) for a in data.areas]:
        kind = next((k for (key, value), k in OF_TAGS.items() if tags.get(key) == value), None)
        if kind:
            x, y = game.to_map(lon, lat)
            out.append((kind, float(x), float(-y), whole))
    return out


def stands_of(data: dict, sizes: dict) -> list[Polygon]:
    """The boxes of the vehicles that stand still, and the ground of the quán cóc."""
    out = []
    rows = [(k, r) for k, some in data["cars"].items() for r in some]
    rows += [("xich_lo", r) for g in data["xich_lo"] for some in g["rows"].values() for r in some]
    for kind, r in rows:
        width, _high, length = sizes[kind]
        at, d = np.array([r[0], r[2]]), np.array([r[3], r[4]])
        side = np.array([-d[1], d[0]])
        out.append(Polygon([at + d * length / 2 * a + side * width / 2 * b for a, b in ((1, 1), (1, -1), (-1, -1), (-1, 1))]))
    return out + [shapely.Point(q["at"][0], q["at"][2]).buffer(1.7) for q in data["quan_coc"]]


def on_asphalt(town: standing.Town, at: np.ndarray, but: int) -> bool:
    """True when the place is on the asphalt of another street (a street can end at the sidewalk of this one)."""
    if not hasattr(town, "lane_lines"):
        town.lane_lines = shapely.STRtree([shapely.LineString(lane.points) for lane in town.lanes])
    spot = shapely.Point(at)
    return any(i != but and town.lane_lines.geometries[i].distance(spot) < town.lanes[i].half + 0.3
               for i in town.lane_lines.query(spot, predicate="dwithin", distance=8.0))


def stop_near(town: standing.Town, cars: set[int], x: float, z: float, within: float, rules: dict, gate: bool = False) -> dict | None:
    """The best place for a car at the curb near the point (x, z). gate: also in front of a gate (at bến xe the taxis stop there)."""
    here = np.array([x, z])
    best = None
    length, width = rules["car_m"]
    for i, lane in enumerate(town.lanes):
        e = lane.edge
        if i not in cars or e["hem"] or town.across(lane) < float(rules["bus_street_m" if gate else "street_m"]) or lane.length < 26.0:
            continue
        gaps = np.linalg.norm(lane.points - here, axis=1)
        if gaps.min() > within + 25.0:
            continue
        ends = town.corners(lane)
        corner = float(rules["corner_m"])
        for s in np.arange(4.0 + corner * ends[0], lane.length - 4.0 - corner * ends[1], 2.0):
            offset = lane.half - width / 2.0 - float(rules["to_curb_m"])
            p, d, box = town.box(lane, s, offset, length + 2.0, width)
            far = float(np.linalg.norm(p - here))
            if far > within or (best and far >= best["far"]):
                continue
            side = np.array([-d[1], d[0]])
            # The group stands on the sidewalk, beside the doors.
            at = lane.line([s], lane.half + float(rules["group_from_curb_m"]))[0]
            spot = shapely.LineString([at - d * 1.6, at + d * 1.6]).buffer(0.55)
            if ((not gate and town.way_near(box, e, 1.5)) or not town.free(box, 0.6) or not town.free(spot, 0.3)
                    or town.houses.query(spot, predicate="intersects").size
                    or town.tree_points.query(spot, predicate="dwithin", distance=0.3).size
                    or town.poles.query(spot, predicate="dwithin", distance=0.25).size or not town.ground.is_there(*at) or on_asphalt(town, at, i)):
                continue
            best = {"far": far, "lane": i, "s": float(s), "car": p, "way": d, "group": at, "side": side, "box": box, "name": e["name"]}
    return best


def places(town: standing.Town, cars: set[int], points: list, rules: dict) -> list[dict]:
    order = {"bus": 0, "beach": 1, "hotel": 2, "restaurant": 3}
    found, count = [], Counter()
    points = sorted(points, key=lambda p: (order[p[0]], not p[3], unit(f"taxi {p[1]:.0f} {p[2]:.0f}")))
    for kind, x, z, _whole in points:
        if count[kind] >= int(rules["most"][kind]):
            continue
        if any(math.hypot(x - o["x"], z - o["z"]) < float(rules["apart_m"]) for o in found):
            continue
        stop = stop_near(town, cars, x, z, float(rules["within_m"][kind]), rules, kind == "bus")
        if stop is None or any(np.linalg.norm(stop["car"] - o["stop"]["car"]) < float(rules["apart_m"]) for o in found):
            continue
        found.append({"kind": kind, "x": x, "z": z, "stop": stop})
        count[kind] += 1
    out = []
    for f in found:
        s = f["stop"]
        out.append({"kind": f["kind"], "street": s["name"], "car": [*row(s["car"], s["way"], town.ground), s["lane"], round(s["s"], 1)],
                    # The group looks to the street.
                    "group": row(s["group"], -s["side"], town.ground)})
    return out


def lanes_of(turns: dict, kind: str) -> set[int]:
    import base64

    return set(np.frombuffer(base64.b64decode(turns["classes"][kind]["lanes"]), dtype="<i4").tolist())


def main() -> int:
    every = json.loads(standing.RULES.read_text(encoding="utf-8"))
    rules = every["taxi"]
    vehicles = json.loads((ROOT / "data" / "traffic.json").read_text(encoding="utf-8"))["vehicles"]
    sizes = {k: v["size"] for k, v in vehicles.items() if "size" in v}
    world = json.loads((BUILD / "world.json").read_text(encoding="utf-8"))
    points = of_map(ROOT / "data" / "geo" / "raw" / "osm.pbf", world["origin"])
    points += [("beach", float(x), float(z), True) for x, z in rules["beach"]]
    town = standing.Town(every)
    for shape in stands_of(json.loads((BUILD / standing.OUT).read_text(encoding="utf-8")), sizes):
        town.take(shape)
    out = places(town, lanes_of(json.loads((BUILD / "wide_turns.json").read_text(encoding="utf-8")), "car"), points, rules)
    data = {"note": "Plan 0038, R8: the places where a group waits for a taxi, made by tools/city/taxi_places.py. car: the middle of a car that "
                    "stops, as [x, the height of the ground, z, the direction (x, z), the lane, the distance along it]. group: the middle of the "
                    "group on the sidewalk, and the direction to the street. Do not change by hand.",
            "status": "check", "places": out}
    text = json.dumps(data, ensure_ascii=False, separators=(",", ":")).replace("},{", "},\n{")
    (BUILD / OUT).write_text(text + "\n", encoding="utf-8")
    print(f"{len(points)} places of the map; {len(out)} places for a taxi: {Counter(p['kind'] for p in out)}")
    print(Counter(p["street"] for p in out).most_common(12))
    return 0


if __name__ == "__main__":
    sys.exit(main())

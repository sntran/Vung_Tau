"""Plan 0036, step 1 (R1, R4): the fronts of the town. The tool finds the walls
of each box of the town (data/geo/build/town/) that face a street or a hẻm,
cuts them into lots, and writes the choices of each lot: its paint, its ground
floor, its upper floors, its roof, and its sign. The game paints the front far
away and puts the shared parts in front of the wall near me, with the same
choices (scenes/world/town_field.gd, scenes/world/town_fronts.gd).

The records of the town get three columns more (COLUMNS):
- "fronts": [wall, first lot, count of lots, ground at the left end, ground at
  the right end] for each front, one after the other. The left end is on the left
  of a person who looks at the front from the street: it is the first point of the wall.
- "kind": the place in KINDS.
- "floors": the count of the floors.

data/geo/build/town/lots.png has the choices: two pixels (RGBA) for each lot, the
lots in the order of their numbers (pixel_of()).
Pixel 1: the paint (its place in the list of paints()), the ground floor
(GROUNDS), the upper floors (UPPERS), and the sign (its number in
data/world/town_signs.json, or 0).
Pixel 2: the roof (ROOFS), the accent (its low 4 bits: the color of the
shutters and the awnings, its high 4 bits: the colors of the sign), the free
ground in front of the wall (DEPTH_STEP_M), and FLAG_*.

The true front of each house is not known: each choice has the status "Check".
"""

from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np
import shapely
from shapely.geometry import LineString, Polygon
from shapely.strtree import STRtree

from . import paving, stand_ins, town, town_lots

COLUMNS = ["fronts", "kind", "floors"]
KINDS = ("tube", "low", "villa", "hotel", "office", "school", "warehouse")
# The parts of a house (scenes/world/parts/town_parts.gd has them in the same order).
GROUNDS = ("shop", "glass", "cafe", "eatery", "shutter", "gate", "door", "lobby", "workshop", "veranda", "arcade",
           "roller", "porch", "wall")
UPPERS = ("louver", "window", "bars", "steel", "loggia", "fins", "glass", "rooms", "strip", "villa", "sheet", "corner")
ROOFS = ("parapet", "rail", "tank", "canopy", "room", "crown", "metal", "tiles", "plain", "board")

LOT_M = 4.8
LOT_MIN_M = 3.6
LOT_MAX_M = 6.4
# No two shops nearer to each other than this have the same sign (m).
SIGN_NEAR_M = 9.0
# A wall shorter than this is no front (the small steps of an outline).
FRONT_MIN_M = 2.0
# A wall faces a road when the edge of the road is at most this far, and the
# way to it is free.
ROAD_GAP_M = 30.0
# A shop with a strong color stands at most this far from its street (plan 0037, R8).
STRONG_GAP_M = 12.0
FACES = 0.6
STOREY_M = 3.4
# A front needs a door: no building is lower than this over the ground at its front.
MIN_HEIGHT_M = 3.0
# A neighbor hides the ground floor of a wall when it is higher than this over the foot.
OPEN_M = 1.0
# A place of data/city/places.json belongs to the nearest front at most this far.
PLACE_M = 25.0
# The goods and the tables in front of a shop need this much room to the road.
GOODS_M = 1.6
DEPTH_STEP_M = 0.05
# The wall and the gate of a villa need this much free ground: a walk of 2.5 m stays at the road.
FENCE_M = 4.5
# These ground floors stand out into the free ground in front of the wall (m).
OUT_M = {"lobby": 1.5, "veranda": 1.5, "porch": 1.8}
# A room, a tank, or a canopy on the roof needs a house of this depth (m).
ROOF_DEPTH_M = 6.5
LARGE_ROOFS = ("tank", "canopy", "room")
LOTS_IN_ROW = 512
WIDTH = LOTS_IN_ROW * 2

FLAG_ON = 128  # always: a pixel with the alpha 0 can lose its colors in an import
FLAG_GOODS = 64  # goods and tables in front of the shop
FLAG_FENCE = 32  # a villa: a wall and a gate in front of it
FLAG_WHITE = 16  # white trim, else the trim is a darker paint
AGE_BITS = 7  # 0 (new) to 7 (old)

VEHICLE_TYPES = {"motorway", "trunk", "primary", "secondary", "tertiary", "unclassified", "residential", "service", "living_street"}
BIG_TYPES = {"trunk", "primary", "secondary", "tertiary"}
# The ranks of a road: a street with much traffic, a street with a name, another
# road for vehicles, and a hẻm or a path.
RANK_BIG, RANK_NAME, RANK_ROAD, RANK_HEM = 3, 2, 1, 0
# The share of the lots with a shop on their ground floor, by the rank of the road.
SHOPS = {RANK_BIG: 0.72, RANK_NAME: 0.45, RANK_ROAD: 0.18, RANK_HEM: 0.08}
# The bold paints (two houses of three have a muted paint of the photos).
BOLD = {RANK_BIG: 0.18, RANK_NAME: 0.22, RANK_ROAD: 0.3, RANK_HEM: 0.3}

HOMES = (("gate", 34), ("door", 24), ("shutter", 24), ("wall", 6), ("glass", 12))
UPPERS_OF = {
    "tube": (("louver", 18), ("window", 17), ("bars", 20), ("steel", 14), ("loggia", 12), ("fins", 9), ("glass", 10)),
    "low": (("louver", 50), ("window", 50)),
    "villa": (("villa", 60), ("loggia", 20), ("steel", 20)),
    "hotel": (("rooms", 70), ("glass", 15), ("bars", 15)),
    "office": (("strip", 50), ("glass", 35), ("fins", 15)),
    "school": (("strip", 100),),
    "warehouse": (("sheet", 100),),
}
ROOFS_OF = {
    "terrace": (("parapet", 16), ("rail", 18), ("tank", 18), ("canopy", 18), ("room", 16), ("crown", 14)),
    "metal": (("metal", 40), ("parapet", 30), ("crown", 30)),
    "tiles": (("tiles", 100),),
}

# Plan 0036, step 2 (R7): the parts of the lots of data/geo/build/lots.json, from
# their style and their balcony, and from their roof.
LOT_UPPERS = {
    ("old", True): (("bars", 45), ("loggia", 35), ("villa", 20)),
    ("old", False): (("louver", 55), ("window", 45)),
    ("new", True): (("steel", 60), ("loggia", 40)),
    ("new", False): (("fins", 40), ("glass", 40), ("window", 20)),
}
LOT_ROOFS = {"flat": ROOFS_OF["terrace"], "metal": ROOFS_OF["metal"], "tiles": ROOFS_OF["tiles"]}
# A shop with no sign: its front is open, or its shutter is down.
LOT_SHOPS = (("shop", 40), ("shutter", 30), ("glass", 30))
LOT_GATES = (("gate", 65), ("door", 35))
# The colors of the signs of the lots: (board, letters) -> the pair of HousePalette.town_signs().
LOT_SIGNS = {("#C4362C", "#F2C33C"): 1, ("#1F5FA8", "#FFFFFF"): 2, ("#2E7D4F", "#FFFFFF"): 3, ("#F2C33C", "#C4362C"): 4,
             ("#FFFFFF", "#C4362C"): 5}

# The accents 6 to 11 are the colors of the awnings and of the tiles (HousePalette.town_accents()). On a large house with
# many shutters they made a loud orange or red grid: such a house takes the color of a shutter.
LARGE_KINDS = ("hotel", "office", "school")
AWNING_ACCENTS = range(6, 12)


def accent(kind: str, seed: str) -> int:
    """The number of the accent of a lot, 0 to 15."""
    number = int(unit(seed + "a") * 15.99)
    return number - 6 if kind in LARGE_KINDS and number in AWNING_ACCENTS else number


def unit(seed: str) -> float:
    return town._unit(seed)


def pick(pairs, value: float) -> str:
    return town._pick([p[0] for p in pairs], [float(p[1]) for p in pairs], value)


def paints(palette: dict) -> list[dict]:
    """The paints of a lot in the order of their numbers: the muted walls, the
    bold walls, the villa wall, the towers, the bare plaster, and the strong walls of
    the shops of two streets. HousePalette.town_paints() of the game gives the same list."""
    out = [{"color": w["color"], "weight": float(w["weight"]), "group": "muted"} for w in palette["walls"]]
    out += [{"color": w["color"], "stripe": w.get("stripe"), "weight": 1.0, "group": "bold"} for w in palette["bold_walls"]]
    out.append({"color": palette["villa_wall"]["color"], "weight": 1.0, "group": "villa"})
    out += [{"color": w["color"], "weight": float(w["weight"]), "group": "tower"} for w in palette["towers"]["colors"]]
    out.append({"color": palette["unpainted"]["color"], "weight": 1.0, "group": "bare"})
    out += [{"color": w["color"], "weight": 1.0, "group": "strong"} for w in palette.get("strong_walls", {}).get("colors", [])]
    return out


def lots_of(length: float, whole: float = LOT_M) -> int:
    """The count of the lots of a front of this length: each lot is from
    LOT_MIN_M to LOT_MAX_M wide. A shorter front is one lot. A front between one
    wide lot and two narrow ones (6.4 m to 7.2 m) is one lot."""
    if length < 2.0 * LOT_MIN_M:
        return 1
    n = max(1, round(length / whole))
    while length / n > LOT_MAX_M:
        n += 1
    while n > 1 and length / n < LOT_MIN_M:
        n -= 1
    return n


def floors_of(height: float, storey: float = STOREY_M) -> int:
    return max(1, round(height / storey))


def pixel_of(lot: int) -> tuple[int, int]:
    """The place (x, y) of the first pixel of a lot in lots.png."""
    return (lot % LOTS_IN_ROW) * 2, lot // LOTS_IN_ROW


class Roads:
    """The roads as segments: the half of the width and the rank of each one."""

    def __init__(self, roads: list) -> None:
        a, b, half, rank = [], [], [], []
        for road in roads:
            points = [(p[0], p[-1]) for p in road["points"]]
            if len(points) < 2:
                continue
            line = LineString(points).simplify(0.25)
            r = rank_of(road)
            coords = list(line.coords)
            for p, q in zip(coords, coords[1:]):
                a.append(p)
                b.append(q)
                half.append(float(road["width"]) / 2.0)
                rank.append(r)
        self.a = np.array(a, dtype=np.float64).reshape(-1, 2)
        self.b = np.array(b, dtype=np.float64).reshape(-1, 2)
        self.half = np.array(half)
        self.rank = np.array(rank, dtype=int)
        self.tree = STRtree(shapely.linestrings(np.stack([self.a, self.b], axis=1))) if len(a) else STRtree([])


def rank_of(road: dict) -> int:
    if road["type"] not in VEHICLE_TYPES or road.get("hem"):
        return RANK_HEM
    if road["type"] in BIG_TYPES:
        return RANK_BIG
    name = str(road.get("name", ""))
    return RANK_NAME if name and not name.lower().startswith("hẻm") else RANK_ROAD


class Walls:
    """The walls of all the boxes of the town in arrays (game x, z)."""

    def __init__(self, records: list) -> None:
        a, b, own, edge, hidden, base, top = [], [], [], [], [], [], []
        self.polygons = []
        for i, r in enumerate(records):
            flat = r[6]
            ring = list(zip(flat[0::2], flat[1::2]))
            self.polygons.append(Polygon(ring))
            n = len(ring)
            for e in range(n):
                a.append(ring[e])
                b.append(ring[(e + 1) % n])
                own.append(i)
                edge.append(e)
                hidden.append(r[7][e])
                base.append(r[1])
                top.append(r[2])
        self.a = np.array(a, dtype=np.float64).reshape(-1, 2)
        self.b = np.array(b, dtype=np.float64).reshape(-1, 2)
        self.own = np.array(own, dtype=int)
        self.edge = np.array(edge, dtype=int)
        self.hidden = np.array(hidden)
        self.base = np.array(base)
        self.top = np.array(top)
        d = self.b - self.a
        self.length = np.hypot(d[:, 0], d[:, 1])
        safe = np.maximum(self.length, 1e-9)
        # The ring is counterclockwise on the map, so in the game (z = -north) the
        # outward normal of the wall a -> b is (-dz, dx).
        self.normal = np.stack([-d[:, 1] / safe, d[:, 0] / safe], axis=1)
        self.open = (self.hidden <= self.base + OPEN_M) & (self.length >= FRONT_MIN_M)
        self.tree = STRtree(self.polygons)


def road_of_walls(walls: Walls, roads: Roads) -> tuple[np.ndarray, np.ndarray]:
    """For each wall, the rank of the best road that it faces (-1: none), and
    the free ground between the wall and the edge of this road (m)."""
    count = len(walls.length)
    rank = np.full(count, -1)
    gap = np.full(count, np.inf)
    if not len(roads.half):
        return rank, gap
    best = np.full(count, -np.inf)
    walls_open = np.nonzero(walls.open)[0]
    # A long wall is looked at in three points: a road can end in front of its middle.
    for t in (0.5, 0.15, 0.85):
        some = walls_open if t == 0.5 else walls_open[walls.length[walls_open] > 8.0]
        if not len(some):
            continue
        points = walls.a[some] + (walls.b[some] - walls.a[some]) * t
        pairs = roads.tree.query(shapely.points(points), predicate="dwithin", distance=ROAD_GAP_M + 12.0)
        w, s = some[pairs[0]], pairs[1]
        p = points[pairs[0]]
        ab = roads.b[s] - roads.a[s]
        along = np.clip(np.einsum("ij,ij->i", p - roads.a[s], ab) / np.maximum(np.einsum("ij,ij->i", ab, ab), 1e-9), 0, 1)
        q = roads.a[s] + ab * along[:, None]
        to = q - p
        far = np.hypot(to[:, 0], to[:, 1])
        facing = np.einsum("ij,ij->i", to, walls.normal[w]) / np.maximum(far, 1e-9)
        free = far - roads.half[s]
        ok = (free <= ROAD_GAP_M) & ((facing >= FACES) | (far < 0.5))
        w, q, p, free, r = w[ok], q[ok], p[ok], free[ok], roads.rank[s[ok]]
        # The best road of a wall: a nearer one, and a larger one from up to 6 m farther for each rank.
        value = -np.maximum(free, 0.0) + 6.0 * r + facing[ok]
        order = np.argsort(-value, kind="stable")
        # The three best roads of each wall: the way to the first one can be closed.
        tries = np.zeros(count, dtype=int)
        keep = np.zeros(len(order), dtype=bool)
        seen_rank: dict = {}
        for k in order:
            key = (w[k], r[k])
            if tries[w[k]] < 3 and key not in seen_rank:
                seen_rank[key] = True
                tries[w[k]] += 1
                keep[k] = True
        k = np.nonzero(keep)[0]
        start = p[k] + walls.normal[w[k]] * 0.3
        # The way ends at the edge of the road.
        way = q[k] - start
        long = np.maximum(np.hypot(way[:, 0], way[:, 1]), 1e-9)
        end = start + way * (np.clip((free[k] - 0.3) / long, 0.0, 1.0))[:, None]
        hits = walls.tree.query(shapely.linestrings(np.stack([start, end + 1e-6], axis=1)), predicate="intersects")
        closed = np.zeros(len(k), dtype=bool)
        closed[hits[0]] = True
        for j in np.nonzero(~closed)[0]:
            wall = w[k[j]]
            if value[k[j]] > best[wall]:
                best[wall] = value[k[j]]
                rank[wall] = r[k[j]]
                gap[wall] = free[k[j]]
    return rank, gap


def open_ground(walls: Walls, some: np.ndarray, reach: float = 12.0) -> np.ndarray:
    """The free distance in front of the middle of each of these walls (m, at most reach)."""
    if not len(some):
        return np.zeros(0)
    start = (walls.a[some] + walls.b[some]) / 2.0 + walls.normal[some] * 0.3
    lines = shapely.linestrings(np.stack([start, start + walls.normal[some] * reach], axis=1))
    free = np.full(len(some), reach)
    hits = walls.tree.query(lines, predicate="intersects")
    far = shapely.distance(shapely.points(start[hits[0]]), np.array(walls.polygons, dtype=object)[hits[1]])
    np.minimum.at(free, hits[0], far)
    return free


def fronts_of(walls: Walls, roads: Roads) -> dict:
    """Building -> [(wall in the arrays, rank, gap)], the main front first. A
    building with no wall at a road has its most open wall as its front (rank
    RANK_HEM); a building with no open wall has none."""
    rank, gap = road_of_walls(walls, roads)
    out: dict = {}
    for wall in np.nonzero(rank >= 0)[0]:
        out.setdefault(int(walls.own[wall]), []).append((int(wall), int(rank[wall]), float(max(gap[wall], 0.0))))
    for fronts in out.values():
        fronts.sort(key=lambda f: (f[2] - 6.0 * f[1] - 0.3 * min(walls.length[f[0]], 10.0), f[0]))
    rest = np.array([w for w in np.nonzero(walls.open)[0] if int(walls.own[w]) not in out], dtype=int)
    free = open_ground(walls, rest)
    best: dict = {}
    for wall, far in zip(rest, free):
        value = float(far) + 0.4 * min(float(walls.length[wall]), 10.0)
        own = int(walls.own[wall])
        if own not in best or value > best[own][0]:
            best[own] = (value, int(wall), float(far))
    for own, (_value, wall, far) in best.items():
        out[own] = [(wall, RANK_HEM, far)]
    return out


def strong_streets(roads: list, palette: dict):
    """The surface of the streets whose shops have strong colors (plan 0037, R8), or None."""
    names = palette.get("strong_walls", {}).get("streets", [])
    some = [LineString([(p[0], p[-1]) for p in road["points"]]).buffer(float(road["width"]) / 2.0 + 0.5)
            for road in roads if road.get("name") in names and len(road["points"]) > 1]
    if not some:
        return None
    whole = shapely.union_all(some)
    shapely.prepare(whole)
    return whole


def places_of(walls: Walls, fronts: dict, places: list, signs: dict) -> dict:
    """(building, wall) -> [(place along the wall in m, id of the sign)] for the
    places with a kind: each one goes to the nearest front of the nearest building."""
    of_sign = signs["places"]
    some = [p for p in places if of_sign.get(p.get("category"))]
    if not some:
        return {}
    points = np.array([(p["x"], p["z"]) for p in some], dtype=np.float64)
    index, building = walls.tree.query_nearest(shapely.points(points), max_distance=PLACE_M, all_matches=False)
    out: dict = {}
    order = sorted(range(len(index)), key=lambda k: (-float(some[index[k]].get("confidence") or 0.0), str(some[index[k]]["id"])))
    for k in order:
        place, own = some[index[k]], int(building[k])
        best = None
        for wall, _rank, _gap in fronts.get(own, []):
            ab = walls.b[wall] - walls.a[wall]
            t = float(np.clip(np.dot(points[index[k]] - walls.a[wall], ab) / max(float(ab @ ab), 1e-9), 0, 1))
            far = float(np.hypot(*(points[index[k]] - walls.a[wall] - ab * t)))
            if best is None or far < best[0]:
                best = (far, wall, t * float(walls.length[wall]))
        if best is None:
            continue
        ids = of_sign[place["category"]]
        if isinstance(ids, list):
            ids = ids[int(unit(str(place["id"])) * len(ids)) % len(ids)]
        out.setdefault((own, best[1]), []).append((best[2], ids))
    return out


def shape_of(polygon: Polygon) -> tuple[float, float, float]:
    """The short side, the long side, and the share of the area of the smallest rectangle around."""
    short, long = town._rect_axes(polygon)
    return short, long, polygon.area / max(short * long, 1e-6)


HOTEL_SIGNS = {"khach_san", "nha_nghi"}
SCHOOL_SIGNS = {"truong_hoc", "mam_non"}
OFFICE_SIGNS = {"van_phong", "ngan_hang", "phong_kham"}
STORE_SIGNS = {"kho_hang"}


def kind_of(polygon: Polygon, height: float, free_sides: float, rank: int, signs: set, seed: str) -> str:
    """The kind of a building from its size, its height, the share of its walls
    that no neighbor touches (0 to 1), the rank of its road, and the signs of the
    places in it."""
    short, _long, full = shape_of(polygon)
    area = polygon.area
    floors = floors_of(height)
    if signs & HOTEL_SIGNS and (floors >= 4 or (floors >= 3 and area >= 120.0)):
        return "hotel"
    if signs & SCHOOL_SIGNS and area >= 200.0:
        return "school"
    if signs & OFFICE_SIGNS and area >= 180.0 and floors >= 2:
        return "office"
    if signs & STORE_SIGNS and area >= 250.0 and floors <= 3:
        return "warehouse"
    if height >= 17.0:
        return "hotel" if unit(seed + "k") < 0.65 else "office"
    if area >= 600.0 and short >= 15.0 and full >= 0.8 and free_sides >= 0.7:
        if floors <= 2:
            return "warehouse" if unit(seed + "k") < 0.7 else "school"
        return "office" if unit(seed + "k") < 0.6 else "school"
    if floors == 1 and height < 4.7 and area < 260.0:
        return "low"
    if free_sides >= 0.95 and 80.0 <= area <= 420.0 and 2 <= floors <= 3 and short >= 7.0 and rank <= RANK_NAME \
            and unit(seed + "k") < 0.65:
        return "villa"
    return "tube"


class Chooser:
    """The choices of the lots. A lot does not have the paint or the parts of a
    lot next to it (R3): it looks at the lots nearer than NEAR_M that face the same way."""

    NEAR_M = 9.0

    def __init__(self, palette: dict, signs: dict) -> None:
        self.paints = paints(palette)
        self.signs = signs["signs"]
        self.number = {s["id"]: i + 1 for i, s in enumerate(self.signs)}
        self.of_text = {s["text"]: s["id"] for s in self.signs if "ground" in s}
        self.groups = signs.get("groups", [])
        self.shops = {hem: [(s["id"], s.get("hem" if hem else "weight", 0)) for s in self.signs if not s.get("vertical")]
                      for hem in (False, True)}
        self.cells: dict = {}
        self.rows: list = []

    def near(self, at, normal, reach: float = NEAR_M) -> list:
        out = []
        cx, cz = int(at[0] // self.NEAR_M), int(at[1] // self.NEAR_M)
        cells = range(-math.ceil(reach / self.NEAR_M), math.ceil(reach / self.NEAR_M) + 1)
        for i in cells:
            for j in cells:
                for x, z, nx, nz, row in self.cells.get((cx + i, cz + j), []):
                    if nx * normal[0] + nz * normal[1] > 0.5 and math.hypot(x - at[0], z - at[1]) < reach:
                        out.append(row)
        return out

    def other_sign(self, sign: str, seed: str, at, normal, hem: bool) -> str:
        """The sign of a shop, or another one when a shop next to it has the same sign
        (the owner on plan 0037: no two houses side by side that are the same). First a
        sign of the same kind of shop ("groups" of town_signs.json), then a shop of the
        street. The kind of a shop has the status "Check"."""
        taken = {row["sign"] for row in self.near(at, normal, SIGN_NEAR_M)}
        if self.number[sign] not in taken:
            return sign
        some = next((g for g in self.groups if sign in g), [])
        k = int(unit(seed + "n") * max(len(some), 1))
        for other in some[k:] + some[:k]:
            if self.number[other] not in taken:
                return other
        for step in range(8):
            other = pick(self.shops[hem], unit(f"{seed}n{step}"))
            if self.number[other] not in taken:
                return other
        return sign

    def paint(self, group: str, seed: str, taken: set) -> int:
        some = [i for i, p in enumerate(self.paints) if p["group"] == group]
        order = pick([(i, self.paints[i]["weight"]) for i in some], unit(seed + "w"))
        k = some.index(order)
        for step in range(len(some)):
            color = self.paints[some[(k + step) % len(some)]]["color"]
            if color not in taken:
                return some[(k + step) % len(some)]
        return order

    def lot(self, seed: str, at, normal, kind: str, rank: int, gap: float, roof: str, sign: str | None, like: dict | None,
            corner: bool, middle: bool, width: float, deep: float, tower: bool = False, strong: float = 0.0) -> dict:
        """One lot. "like": the lot whose paint and parts it takes (a building
        of one owner, or the second front of a house). "corner": this wall is not
        the main front. "tower": a building of town.TALL_M or more has a paint of
        the towers of the photos (report 0009, D-0009-24). "strong": the share of the
        fronts of this street with a strong color (plan 0037, R8); not on a tower."""
        near = self.near(at, normal)
        taken = {self.paints[r["paint"]]["color"] for r in near}
        row = {"flags": FLAG_ON}
        if like is not None:
            row.update({k: like[k] for k in ("paint", "upper", "roof", "accent")})
            row["flags"] |= like["flags"] & (AGE_BITS | FLAG_WHITE)
        else:
            group = "villa" if kind == "villa" and unit(seed + "v") < 0.35 else "muted"
            if tower or kind in ("hotel", "office") and unit(seed + "v") < 0.6:
                group = "tower"
            elif kind == "warehouse":
                group = "muted"
            elif unit(seed + "b") < BOLD[rank] and kind != "office":
                group = "bold"
            if not tower and unit(seed + "s") < strong:
                group = "strong"
            row["paint"] = self.paint(group, seed, taken)
            row["upper"] = self.other(UPPERS_OF[kind], seed + "u", {r["upper"] for r in near}, UPPERS)
            row["roof"] = self.other(ROOFS_OF[roof] if kind in ("tube", "low", "villa") else
                                     (("board", 1),) if kind == "hotel" else (("parapet", 1),) if kind != "warehouse" else (("metal", 1),),
                                     seed + "r", {r["roof"] for r in near}, ROOFS)
            row["accent"] = accent(kind, seed) | (int(unit(seed + "g") * 15.99) << 4)
            # 0 is new. An old house is more often in a hẻm.
            row["flags"] |= min(AGE_BITS, int(unit(seed + "o") ** (1.4 if rank >= RANK_NAME else 0.8) * 8))
            if group == "strong":
                # A shop with a strong color has new paint.
                row["flags"] = row["flags"] & ~AGE_BITS | row["flags"] & 3
            if unit(seed + "t") < 0.45:
                row["flags"] |= FLAG_WHITE
        number = 0
        if corner:
            ground = pick((("wall", 50), ("shutter", 25), ("glass", 25)) if kind in ("tube", "low") else (("wall", 1),), unit(seed + "c"))
        elif kind == "hotel":
            ground = "lobby" if middle else "glass"
            number = self.number[sign if sign in HOTEL_SIGNS else "khach_san"] if middle else 0
        elif kind == "office":
            ground = "lobby" if middle else "glass"
            number = self.number[sign if sign in OFFICE_SIGNS else "van_phong"] if middle else 0
        elif kind == "school":
            ground = "arcade"
            number = self.number[sign if sign in SCHOOL_SIGNS else "truong_hoc"] if middle else 0
        elif kind == "warehouse":
            ground = "roller" if middle or unit(seed + "c") < 0.35 else "wall"
            number = self.number["kho_hang"] if middle else 0
        elif kind == "villa" and sign is None:
            ground = "porch"
            if gap >= FENCE_M:
                row["flags"] |= FLAG_FENCE
        elif sign is not None or unit(seed + "p") < SHOPS[rank] and width >= 2.8:
            sign = self.other_sign(sign or pick(self.shops[rank == RANK_HEM], unit(seed + "q")), seed, at, normal, rank == RANK_HEM)
            other = self.signs[self.number[sign] - 1]
            ground = other["ground"][int(unit(seed + "h") * len(other["ground"])) % len(other["ground"])]
            number = self.number[sign]
            # Some shops are closed: the shutter is down.
            if ground in ("shop", "eatery", "workshop") and unit(seed + "x") < 0.14:
                ground = "shutter"
            elif gap >= GOODS_M:
                row["flags"] |= FLAG_GOODS
        elif kind == "low" and unit(seed + "c") < 0.5:
            ground = "veranda"
        else:
            ground = pick(HOMES, unit(seed + "c"))
        # The second front of a house and the other lots of one owner have no room,
        # no tank, and no canopy on their roof.
        some = [name for name, _w in ROOFS_OF[roof]] if kind == "tube" else [ROOFS[row["roof"]]]
        return self.add(row, ground, number, at, normal, gap, like, deep, near, some, [name for name, _w in UPPERS_OF[kind]])

    def add(self, row: dict, ground: str, number: int, at, normal, gap: float, like: dict | None, deep: float, near: list,
            roofs: list, uppers: list) -> dict:
        """The end of the choices of a lot: the room in front of it and on its
        roof, and no house next to it with the same parts (R3)."""
        if gap < OUT_M.get(ground, 0.0):
            ground = "glass" if ground == "lobby" else "door"
        row["ground"] = GROUNDS.index(ground)
        row["sign"] = number
        row["free"] = min(255, int(max(gap, 0.0) / DEPTH_STEP_M))
        if ROOFS[row["roof"]] in LARGE_ROOFS and (like is not None or deep < ROOF_DEPTH_M):
            row["roof"] = ROOFS.index("rail" if ROOFS[row["roof"]] == "tank" else "parapet")
        if like is None:
            some = [ROOFS.index(name) for name in roofs if name not in LARGE_ROOFS or deep >= ROOF_DEPTH_M] or [row["roof"]]
            ups = [UPPERS.index(name) for name in uppers]
            for step in range(len(ROOFS)):
                if not any(r["ground"] == row["ground"] and r["upper"] == row["upper"] and r["roof"] == row["roof"] for r in near):
                    break
                row["roof"] = some[(step + row["accent"]) % len(some)]
                row["upper"] = ups[(step + row["accent"]) % len(ups)]
        self.rows.append(row)
        self.cells.setdefault((int(at[0] // self.NEAR_M), int(at[1] // self.NEAR_M)), []).append(
            (float(at[0]), float(at[1]), float(normal[0]), float(normal[1]), row))
        return row

    def street_lot(self, seed: str, at, normal, lot: dict, gap: float, like: dict | None, corner: bool, middle: bool,
                   deep: float) -> dict:
        """Plan 0036, step 2 (R7): a lot of data/geo/build/lots.json. Its paint, its
        sign, its style, and its roof stay as the data has them; the parts follow."""
        near = self.near(at, normal)
        kind = str(lot["kind"])
        uppers = UPPERS_OF[kind] if kind != "tube" else LOT_UPPERS[(str(lot["style"]), bool(lot["balcony"]))]
        roofs = LOT_ROOFS[str(lot["roof"])]
        if kind == "hotel" and lot["roof"] == "flat":
            roofs = (("board", 1),)
        sign = lot.get("sign")
        row = {"flags": FLAG_ON}
        if like is not None:
            row.update({k: like[k] for k in ("paint", "upper", "roof", "accent")})
            row["flags"] |= like["flags"] & (AGE_BITS | FLAG_WHITE)
        else:
            taken = {self.paints[r["paint"]]["color"] for r in near}
            row["paint"] = lot["paint"] if lot.get("paint") is not None else self.paint("muted", seed, taken)
            row["upper"] = self.other(uppers, seed + "u", {r["upper"] for r in near}, UPPERS)
            row["roof"] = self.other(roofs, seed + "r", {r["roof"] for r in near}, ROOFS)
            pair = LOT_SIGNS[(sign["bg"], sign["fg"])] if sign else int(unit(seed + "g") * 15.99)
            row["accent"] = accent(kind, seed) | (pair << 4)
            row["flags"] |= min(AGE_BITS, round(float(lot["paint_age"]) * AGE_BITS)) | (FLAG_WHITE if lot["style"] == "new" else 0)
        number = 0
        # A house of the form of a hotel can have a shop on its ground floor.
        shop = sign is not None and self.of_text[sign["text"]] not in HOTEL_SIGNS
        if corner:
            ground = pick((("wall", 50), ("shutter", 25), ("glass", 25)) if kind == "tube" else (("wall", 1),), unit(seed + "c"))
        elif kind == "hotel" and not (shop and middle):
            ground = "lobby" if middle and not shop else "glass"
            number = self.number[self.of_text[sign["text"]]] if sign and middle else 0
        elif kind == "villa":
            ground = "porch"
            row["flags"] |= FLAG_FENCE if gap >= FENCE_M else 0
        elif sign:
            number = self.number[self.other_sign(self.of_text[sign["text"]], seed, at, normal, False)]
            some = self.signs[number - 1]["ground"]
            ground = some[int(unit(seed + "h") * len(some)) % len(some)]
            row["flags"] |= FLAG_GOODS if gap >= GOODS_M else 0
        else:
            ground = pick(LOT_SHOPS if lot["ground"] == "shop" else LOT_GATES, unit(seed + "c"))
        return self.add(row, ground, number, at, normal, gap, like, deep, near, [name for name, _w in roofs], [name for name, _w in uppers])

    @staticmethod
    def other(pairs, seed: str, taken: set, names) -> int:
        """A choice that no lot next to it has, when there is one."""
        first = pick(pairs, unit(seed))
        some = [p[0] for p in pairs]
        k = some.index(first)
        for step in range(len(some)):
            if names.index(some[(k + step) % len(some)]) not in taken:
                return names.index(some[(k + step) % len(some)])
        return names.index(first)

    def pixels(self) -> np.ndarray:
        """lots.png as an array (rows, WIDTH, 4)."""
        rows = max(1, math.ceil(len(self.rows) / LOTS_IN_ROW))
        # The count of the rows is a power of 2: a renderer reads it with no change of size.
        rows = 1 << math.ceil(math.log2(rows)) if rows > 1 else 1
        out = np.zeros((rows, WIDTH, 4), dtype=np.uint8)
        out[:, :, 3] = 255
        for i, r in enumerate(self.rows):
            x, y = pixel_of(i)
            # The sign goes with 255 - number: an alpha of 0 is never there.
            out[y, x] = (r["paint"], r["ground"], r["upper"], 255 - r["sign"])
            out[y, x + 1] = (r["roof"], r["accent"], r["free"], r["flags"])
        return out


LOW_ROOF_RISE_M = (0.8, 1.5)


def make(records: list, sample, roads: list, places: list, palette: dict, signs: dict, given: dict | None = None,
         chooser: Chooser | None = None, only: set | None = None, paved: list | None = None,
         yards: list | None = None) -> tuple[Chooser, dict]:
    """Adds the COLUMNS to each record (in place) and gives the choices of the
    lots and the numbers for the report. sample(x, z) gives the height of the
    ground at game points (arrays). given: the id of the object of a record ->
    its lot of lots.json (town_lots.make()). With "only", only the records with
    these ids of their objects get the COLUMNS; the others are only there. The list
    paved takes the ground in front of each front (paving.strips()), and the list
    yards the ground of each house (paving.yards())."""
    given = given or {}
    for r in records:
        if only is None or id(r) in only:
            del r[8 if r[3] != town.ROOF_KINDS.index("tiles") else 9:]
    walls = Walls(records)
    fronts = fronts_of(walls, Roads(roads))
    if paved is not None:
        paved.extend(paving.strips(walls, fronts))
    if yards is not None:
        yards.extend(paving.yards(walls, fronts, lots_of))
    strong = strong_streets(roads, palette)
    strong_share = float(palette["strong_walls"]["share"]) if strong is not None else 0.0
    in_places = places_of(walls, fronts, places, signs)
    ground_a = np.asarray(sample(walls.a[:, 0] + walls.normal[:, 0] * 0.3, walls.a[:, 1] + walls.normal[:, 1] * 0.3))
    ground_b = np.asarray(sample(walls.b[:, 0] + walls.normal[:, 0] * 0.3, walls.b[:, 1] + walls.normal[:, 1] * 0.3))
    first_wall = np.zeros(len(records) + 1, dtype=int)
    np.add.at(first_wall, walls.own + 1, 1)
    first_wall = np.cumsum(first_wall)
    chooser = chooser or Chooser(palette, signs)
    kinds = {k: 0 for k in KINDS}
    numbers = {"buildings": len(records), "with_front": len(fronts), "fronts": 0, "corners": 0, "raised": 0}
    before = len(chooser.rows)
    widths = []
    metal = palette["metal_roofs"]["colors"]
    tiles = palette["roof_tiles"]["colors"]
    light = float(palette["far_roofs"]["light"]) if "far_roofs" in palette else 1.0
    for i, r in enumerate(records):
        if only is not None and id(r) not in only:
            continue
        seed = str(r[0])
        some = fronts.get(i, [])
        lot = given.get(id(r))
        if lot is not None:
            # The first wall of a lot is its front, also when the way to the street is not free.
            street = first_wall[i]
            some = [next((f for f in some if f[0] == street), (int(street), RANK_NAME, GOODS_M))] + [f for f in some if f[0] != street]
        own = slice(first_wall[i], first_wall[i + 1])
        whole = float(np.sum(walls.length[own]))
        touched = float(np.sum(walls.length[own][walls.hidden[own] > walls.base[own] + OPEN_M]))
        ground = float(np.mean([ground_a[some[0][0]], ground_b[some[0][0]]])) if some else r[1] + town.BASE_SINK_M
        if r[2] - ground < MIN_HEIGHT_M - 0.02:
            r[2] = round(ground + MIN_HEIGHT_M, 2)
            numbers["raised"] += 1
        height = r[2] - ground
        own_signs = {s for w, _r, _g in some for _at, s in in_places.get((i, w), [])}
        kind = kind_of(walls.polygons[i], height, 1.0 - touched / max(whole, 1e-6), some[0][1] if some else RANK_HEM, own_signs, seed)
        if lot is not None:
            kind = str(lot["kind"])
        kinds[kind] += 1
        if kind in ("low", "warehouse") and r[3] == town.ROOF_KINDS.index("terrace"):
            # A low old house has a tile roof or a metal roof (R4).
            r[3] = town.ROOF_KINDS.index("tiles" if kind == "low" and unit(seed + "l") < 0.4 else "metal")
            colors = tiles if r[3] == 2 else [c["color"] for c in metal]
            r[5] = town._scaled(colors[int(unit(seed + "r") * len(colors)) % len(colors)], light)
        if len(r) < 9:
            r.append(0)
        if kind == "low":
            short = town._rect_axes(walls.polygons[i])[0]
            r[8] = round(min(max(short * 0.2, LOW_ROOF_RISE_M[0]), LOW_ROOF_RISE_M[1]), 2)
        roof = town.ROOF_KINDS[r[3]]
        flat: list = []
        main: dict | None = None
        one_owner = kind not in ("tube", "low")
        for order, (wall, rank, gap) in enumerate(some):
            length = float(walls.length[wall])
            n = lots_of(length) if lot is None or length > LOT_MAX_M + 0.1 and kind != "tube" else 1
            corner = order > 0 and (one_owner or len(flat) > 0 and flat[2] == 1)
            numbers["fronts"] += 1
            numbers["corners"] += int(corner)
            first = len(chooser.rows)
            of_wall = in_places.get((i, wall), [])
            before_wall = (walls.a[wall] + walls.b[wall]) / 2.0 + walls.normal[wall] * (gap + 1.5)
            at_street = strong is not None and rank >= RANK_NAME and gap <= STRONG_GAP_M
            share = strong_share if at_street and strong.contains(shapely.Point(before_wall)) else 0.0
            by_lot: dict = {}
            for at, sign in of_wall:
                k = min(n - 1, int(at / length * n))
                for other in [k] + [k + s * step for step in range(1, n) for s in (1, -1)]:
                    if 0 <= other < n and other not in by_lot:
                        by_lot[other] = sign
                        break
            for k in range(n):
                t = (k + 0.5) / n
                at = walls.a[wall] + (walls.b[wall] - walls.a[wall]) * t
                like = main if one_owner or corner else None
                deep = walls.polygons[i].area / max(length, 0.1)
                name, normal, middle = f"{seed}-{walls.edge[wall]}-{k}", walls.normal[wall], k == n // 2
                if lot is not None:
                    row = chooser.street_lot(name, at, normal, lot, gap, like, order > 0, middle, deep)
                else:
                    row = chooser.lot(name, at, normal, kind, rank, gap, roof, by_lot.get(k), like, corner and k not in by_lot,
                                      middle, length / n, deep, r[2] - r[1] >= town.TALL_M, share)
                if main is None:
                    main = row
                widths.append(length / n)
            over = lot["walk"] if lot is not None and order == 0 else 0.0
            flat += [int(walls.edge[wall]), first, n, round(float(ground_a[wall]) + over, 2), round(float(ground_b[wall]) + over, 2)]
        r += [flat, KINDS.index(kind), floors_of(r[2] - ground) if lot is None else int(lot["floors"])]
    wide = np.array(widths)
    numbers["lots"] = len(chooser.rows) - before
    numbers["kinds"] = kinds
    numbers["share"] = round(len(fronts) / max(len(records), 1), 4)
    numbers["width_ok"] = round(float(np.mean((wide >= LOT_MIN_M - 0.01) & (wide <= LOT_MAX_M + 0.01))), 4) if len(wide) else 1.0
    numbers["signs"] = sum(1 for r in chooser.rows[before:] if r["sign"])
    numbers["places"] = sum(len(v) for v in in_places.values())
    return chooser, numbers


def read_town(folder: Path) -> tuple[dict, dict]:
    """The files of the town by name, and the index."""
    files = {p.name: json.loads(p.read_text(encoding="utf-8")) for p in sorted(folder.glob("*.json")) if p.name != "index.json"}
    return files, json.loads((folder / "index.json").read_text(encoding="utf-8"))


def write(folder: Path, sample, roads: list, places: list, palette: dict, signs: dict, streets: list | None = None,
          lot_paints: dict | None = None, known: tuple[dict, dict] | None = None) -> dict:
    """Adds the fronts to the files of the town, and writes lots.png. streets: the
    pieces of lots.json, whose lots stand in the place of the boxes under them.
    known: data/city/stand_ins.json, and the landmarks of the build by id: the
    stand-ins of the known places also take the place of their boxes (stand_ins.json)."""
    from PIL import Image

    files, index = read_town(folder)
    given: dict = {}
    of_lots: dict = {}
    if streets:
        given, of_lots = town_lots.make(files, streets, sample, palette, [p["color"] for p in paints(palette)], lot_paints or {})
    islands: list = []
    paved: list = []
    yards: list = []
    beds = paving.surfaces(roads)
    if known is not None:
        record = stand_ins.make(known[0], files, roads, known[1], sample)
        (folder.parent / "stand_ins.json").write_text(json.dumps(record, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
        islands = stand_ins.islands(record, beds)
        paved += stand_ins.paved(record)
    chooser, numbers = make(town_lots.shown(files), sample, roads, places, palette, signs, given, paved=paved, yards=yards)
    numbers["paved"] = paving.add(files, paved + paving.beside_hem(roads), paving.medians(roads) + islands, beds, tuple(yards))
    if streets or known is not None:
        # The boxes under the lots show with --look=old.
        gone = {id(group["buildings"][i]) for data in files.values() for group in town_lots.groups_of(data) for i in group.get("replaced", [])}
        make(town_lots.shown(files, False), sample, roads, places, palette, signs, None, chooser, gone)
        numbers["streets"] = of_lots
    for name, data in files.items():
        data["columns"] = town.COLUMNS + COLUMNS
        (folder / name).write_text(json.dumps(data, separators=(",", ":")), encoding="utf-8")
    Image.fromarray(chooser.pixels()).save(folder / "lots.png", optimize=True)
    index["fronts"] = numbers
    (folder / "index.json").write_text(json.dumps(index, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    return numbers

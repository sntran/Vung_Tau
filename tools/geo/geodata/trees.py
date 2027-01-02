"""The street trees and the park trees (plan 0005, R12a). With the tree tops
of the canopy map (report 0020, D-0020-03): on the confirmed roads and in the
park of Bãi Trước, the rows of the photos stay, and each tree moves to the
nearest free tree top within snap_m; on the other roads and in the other
parks, a tree stands only on a tree top of the map."""

import math

import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon
from shapely.prepared import prep
from scipy.spatial import cKDTree

from . import blocks as blocks_module
from .narrow_walks import width_at
from .roads import MIN_SIDEWALK_ROAD_M, SIDEWALK_WIDTH_M
from .street_lines import changed_shapes


def _pick(mix: dict, rng: np.random.Generator) -> str:
    kinds = list(mix)
    weights = np.array([float(mix[k]) for k in kinds])
    return kinds[int(rng.choice(len(kinds), p=weights / weights.sum()))]


def _along(line: LineString, spacing: float, jitter: float, rng: np.random.Generator):
    """Points along a line: (point, unit direction) at about each spacing meters."""
    if line.length < spacing:
        return
    distance = spacing / 2.0
    while distance < line.length:
        d = min(max(distance + rng.uniform(-jitter, jitter), 0.0), line.length)
        a = line.interpolate(max(d - 1.0, 0.0))
        b = line.interpolate(min(d + 1.0, line.length))
        direction = np.array([b.x - a.x, b.y - a.y])
        norm = float(np.linalg.norm(direction))
        if norm > 0:
            yield np.array(line.interpolate(d).coords[0]), direction / norm
        distance += spacing


# Report 0009, PT-53: a tree keeps this distance from the sand of a beach (m).
BEACH_GAP_M = 1.0
# Plan 0032, Q5: the trees within this distance of the edge of a street of the
# configuration are the trees with its new width, and at the edge of that area
# a tree keeps this distance from the other trees (m).
NEAR_STREET_M = 2.5
# A tree on a sidewalk needs this width (m).
LEAST_WALK_M = 1.5
SEAM_M = 4.0
# Plan 0037, R10: a tree in the middle of a sidewalk (this far past the curb, m) moves to the curb: its trunk stands
# CURB_IN_M past the curb, or TRUNK_IN_M more than its radius.
MIDDLE_M = (0.75, 1.65)
CURB_IN_M = 0.45
TRUNK_IN_M = 0.15
# off_asphalt(): the least width of a median with a tree, how far a tree goes along its street, and its least distance from another
# tree (m).
MEDIAN_M = 0.7
ALONG_M = 20.0
TREE_GAP_M = 2.0


class _Place:
    """Checks that a point is free: on land, not on a beach, not on a road, and not too near another tree."""

    def __init__(self, land, beaches, roads, near_road: float):
        self.land = prep(land)
        # The edge of the sand is in the beach of the game (PT-53), so a tree keeps BEACH_GAP_M from it.
        self.beach = prep(shapely.union_all(beaches).buffer(BEACH_GAP_M)) if beaches else None
        with_points = [r for r in roads if len(r.points) >= 2]
        self.road_ids = [id(r) for r in with_points]
        surfaces = blocks_module.road_surfaces(with_points)
        self.surfaces = STRtree(surfaces) if surfaces else None
        self.near_road = near_road
        self.taken: dict[tuple[int, int], list] = {}

    def free(self, point: np.ndarray, gap: float, check_road=True, own_road=None) -> bool:
        """own_road: a tree on the sidewalk of this road can be on its surface, but not near another road."""
        p = Point(float(point[0]), float(point[1]))
        if not self.land.contains(p) or (self.beach is not None and self.beach.contains(p)):
            return False
        if check_road and self.surfaces is not None:
            near = 0.5 if own_road is not None else self.near_road
            hits = self.surfaces.query(p, predicate="dwithin", distance=near)
            if any(self.road_ids[i] != id(own_road) for i in hits):
                return False
        cell = (int(point[0] // 10), int(point[1] // 10))
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for q in self.taken.get((cell[0] + dx, cell[1] + dy), []):
                    if math.hypot(q[0] - point[0], q[1] - point[1]) < gap:
                        return False
        self.taken.setdefault(cell, []).append((float(point[0]), float(point[1])))
        return True


class _Tops:
    """The tree tops of the canopy map (map x, y): each one takes one tree."""

    def __init__(self, points):
        self.points = np.asarray(points, dtype=float) if points is not None and len(points) else np.zeros((0, 2))
        self.tree = cKDTree(self.points) if len(self.points) else None
        self.used = np.zeros(len(self.points), dtype=bool)

    def nearest(self, point, radius: float):
        """The index of the nearest free tree top within radius, or -1."""
        if self.tree is None:
            return -1
        for i in sorted(self.tree.query_ball_point(point, radius), key=lambda i: np.hypot(*(self.points[i] - point))):
            if not self.used[i]:
                return i
        return -1

    def within(self, shape) -> list[int]:
        """The free tree tops in a shape."""
        if self.tree is None:
            return []
        min_x, min_y, max_x, max_y = shape.bounds
        box = np.nonzero((self.points[:, 0] >= min_x) & (self.points[:, 0] <= max_x)
                         & (self.points[:, 1] >= min_y) & (self.points[:, 1] <= max_y) & ~self.used)[0]
        prepared = prep(shape)
        return [int(i) for i in box if prepared.contains(Point(*self.points[i]))]


def make(spec: dict, roads: list, *places, map_roads=None, map_tops=None, **options) -> tuple[dict, dict, dict]:
    """The trees for the build folder, the counts for the report, and the
    points of each group (map x, y) for the report (_make()).

    A street with a width or a line of the configuration (road_widths.json and
    street_lines.json, plan 0032, Q5 and Q9 to Q14) changes only the trees along
    it. One sequence of random numbers gives all the trees, so the change of one
    street gave other trees in all the town (3 589 of 11 999 trees changed their
    place with the 12 m of Ba Cu). Thus the trees come two times: with the roads
    of the map (map_roads), and with the roads of the configuration for the
    places near these streets. map_tops: the tree tops of the canopy map with
    the roads of the map (a road has no tree top on it), for the first of the two."""
    changed = changed_shapes(map_roads, roads, NEAR_STREET_M) if map_roads is not None else []
    if not changed:
        return _make(spec, roads, *places, **options)[:3]
    first = options if map_tops is None else {**options, "tops": map_tops}
    return _join(_make(spec, map_roads, *places, **first), _make(spec, roads, *places, **options), changed)


def _join(first: tuple, second: tuple, changed: list) -> tuple[dict, dict, dict]:
    """The trees of "first", but near the streets (the shapes "changed") the trees of "second"."""
    near = prep(shapely.union_all(changed))
    inside = lambda x, y: near.contains(Point(x, y))  # noqa: E731
    types: dict[str, list] = {}
    kept = []
    for kind, rows in first[0]["types"].items():
        types[kind] = [row for row in rows if not inside(row[0], -row[2])]
        kept += [(row[0], row[2]) for row in types[kind]]
    others = cKDTree(np.array(kept)) if kept else None
    # At the edge of the two, a tree of "second" keeps SEAM_M from the trees of "first".
    alone = lambda x, z: others is None or others.query((x, z))[0] >= SEAM_M  # noqa: E731
    for kind, rows in second[0]["types"].items():
        types.setdefault(kind, []).extend(row for row in rows if inside(row[0], -row[2]) and alone(row[0], row[2]))

    def points_of(a: dict, b: dict) -> dict:
        joined = {k: [p for p in a.get(k, []) if not inside(*p)] + [p for p in b.get(k, []) if inside(*p) and alone(p[0], -p[1])]
                  for k in [*a, *(k for k in b if k not in a)]}
        return {k: v for k, v in joined.items() if v}
    groups = points_of(first[2], second[2])
    marks = points_of(first[3], second[3])
    counts = {k: len(v) for k, v in [*groups.items(), *marks.items()]}
    return dict(first[0], types={k: types[k] for k in sorted(types) if types[k]}), counts, groups


def _make(spec: dict, roads: list, land, beaches: list, parks: list, osm_trees: list, osm_rows: list,
          coast_road: str, beach_outline, near_point, sample_height, tops=None, keep_out=None,
          data_only=None) -> tuple[dict, dict, dict, dict]:
    """The trees, the counts, the points of each group, and the points of the
    other counts (the trees on a tree top of the map, the trees that a rule keeps out).
    parks: park shapes (map). osm_trees: (x, y, tags). osm_rows: (LineString, tags).
    near_point: the map point of the landmark for the parks near it.
    sample_height(x, y): the ground height at map points (arrays).
    tops: the tree tops of the canopy map (map x, y), or None for the rules alone.
    keep_out(x, y): True at a map point where a player walks (report 0026,
    D-0026-35: the palms of the rule coast_roads stood on the walk of Hạ Long):
    no tree of a rule there. data_only: a map polygon (the showcase) where a
    tree of a rule stands only on a tree top of the canopy map; the groves give
    the trees of the photos there. A rule with "photos" (the photos that show its
    trees in the showcase: the coconut palms of the park of Bãi Trước and the bàng
    and coconut palms of Quang Trung) puts its trees there too."""
    rng = np.random.default_rng(int(spec.get("seed", 1)))
    street = spec["street"]
    place = _Place(land, beaches, roads, float(street["skip_near_road_m"]))
    found: dict[str, list] = {}
    counts: dict[str, int] = {}
    groups: dict[str, list] = {}
    marks: dict[str, list] = {}
    canopy = spec.get("canopy", {})
    use_tops = tops is not None and canopy.get("use", True)
    tree_tops = _Tops(tops if use_tops else None)
    snap_m = float(canopy.get("snap_m", 6.0))
    edge_m = float(canopy.get("edge_m", 6.0))

    leans: dict[tuple[str, int], tuple[float, float]] = {}  # (kind, index in found) -> (tilt, direction), degrees
    # The rules whose photos show their trees in the showcase (PT-53 needs the
    # coconut palms of Bãi Trước).
    with_photos = {source for source, photos in (("bai_truoc_road", spec["bai_truoc_road"].get("photos")),
                                                 ("park_bai_truoc", spec["parks"].get("photos_near"))) if photos}

    def add(kind: str, point, source: str, lean: tuple[float, float] | None = None, on_top: bool = False) -> None:
        if source != "osm":
            if keep_out is not None and keep_out(float(point[0]), float(point[1])):
                counts["kept_off_walks"] = counts.get("kept_off_walks", 0) + 1
                marks.setdefault("kept_off_walks", []).append((float(point[0]), float(point[1])))
                return
            if (data_only is not None and not on_top and source not in with_photos
                    and data_only.contains(Point(float(point[0]), float(point[1])))):
                counts["no_data_in_showcase"] = counts.get("no_data_in_showcase", 0) + 1
                marks.setdefault("no_data_in_showcase", []).append((float(point[0]), float(point[1])))
                return
        found.setdefault(kind, []).append((float(point[0]), float(point[1])))
        if lean is not None:
            leans[(kind, len(found[kind]) - 1)] = lean
        groups.setdefault(source, []).append((float(point[0]), float(point[1])))
        counts[source] = counts.get(source, 0) + 1

    def snapped(point, source: str):
        """The point, or the nearest free tree top within snap_m."""
        i = tree_tops.nearest(point, snap_m)
        if i < 0:
            return point, -1
        return tree_tops.points[i], i

    def take(i: int, source: str) -> None:
        if i >= 0:
            tree_tops.used[i] = True
            counts[source + "_snapped"] = counts.get(source + "_snapped", 0) + 1
            marks.setdefault(source + "_snapped", []).append(tuple(float(v) for v in tree_tops.points[i]))

    genus = spec["osm_trees"]["genus"]

    def osm_kind(tags: dict) -> str:
        name = tags.get("genus", "") or tags.get("species", "").split(" ")[0]
        return genus.get(name, spec["osm_trees"]["default"])

    # OSM trees first: they are real trees.
    for x, y, tags in osm_trees:
        if place.free(np.array([x, y]), 2.0, check_road=False):
            add(osm_kind(tags), (x, y), "osm")
    for line, tags in osm_rows:
        for point, _direction in _along(line, float(spec["osm_trees"]["row_spacing_m"]), 0.5, rng):
            if place.free(point, 3.0, check_road=False):
                add(osm_kind(tags), point, "osm")

    def side_trees(road, spacing: float, mix: dict, source: str, sides=(1, -1), sea_side=False) -> None:
        line = LineString(road.points)
        half = road.width / 2.0
        offset = half - float(street["in_from_edge_m"]) if road.sidewalk else half + float(street["out_from_edge_m"])
        for point, direction in _along(line, spacing, float(street["jitter_m"]), rng):
            normal = np.array([-direction[1], direction[0]])
            chosen = sides
            if sea_side and beach_outline is not None:
                left, right = point + normal * offset, point - normal * offset
                chosen = (1,) if beach_outline.distance(Point(left)) < beach_outline.distance(Point(right)) else (-1,)
            for side in chosen:
                # Plan 0032, Q14: no tree on a sidewalk that is narrower than LEAST_WALK_M.
                if road.narrow_walks and width_at(road, "left" if side > 0 else "right", line.project(Point(*point))) < LEAST_WALK_M:
                    continue
                tree = point + normal * offset * side
                # A tree moves to the nearest tree top of the canopy map, where there is a free one.
                moved, top = snapped(tree, source)
                # A tree on a sidewalk is on the road surface of its own road.
                if top >= 0 and place.free(moved, spacing * 0.6, own_road=road if road.sidewalk else None):
                    take(top, source)
                    add(_pick(mix, rng), moved, source, on_top=True)
                elif place.free(tree, spacing * 0.6, own_road=road if road.sidewalk else None):
                    add(_pick(mix, rng), tree, source)

    def top_trees(road, mix: dict, source: str) -> None:
        """A tree on each free tree top of the canopy map within edge_m of the road
        edge, out of the road surface: no tree where the map has none."""
        line = LineString(road.points)
        half = road.width / 2.0
        offset = half - float(street["in_from_edge_m"]) if road.sidewalk else half + float(street["out_from_edge_m"])
        gap = float(street["spacing_m"]) * 0.5
        for i in tree_tops.within(line.buffer(half + edge_m)):
            point = tree_tops.points[i]
            along = line.project(Point(*point))
            on_line = np.array(line.interpolate(along).coords[0])
            out = point - on_line
            distance = float(np.linalg.norm(out))
            if road.narrow_walks and distance < half + 0.5:
                ahead = np.array(line.interpolate(along + 0.5).coords[0]) - np.array(line.interpolate(max(along - 0.5, 0.0)).coords[0])
                if width_at(road, "left" if ahead[0] * out[1] - ahead[1] * out[0] > 0 else "right", along) < LEAST_WALK_M:
                    continue
            if distance < offset:
                # A crown over the road: the trunk stands at the edge, on the same side.
                if distance < 0.01:
                    continue
                point = on_line + out / distance * offset
            if place.free(point, gap, own_road=road if road.sidewalk else None):
                take(i, source)
                add(_pick(mix, rng), point, source, on_top=True)

    coast = spec["coast_roads"]
    bai_truoc = spec["bai_truoc_road"]
    for road in roads:
        if road.name == coast_road:
            side_trees(road, float(bai_truoc["spacing_m"]), bai_truoc["mix"], "bai_truoc_road", sea_side=True)
        elif road.name in coast["names"]:
            side_trees(road, float(coast["spacing_m"]), coast["mix"], "coast_roads")
    named = spec.get("named_roads", {})
    for road in roads:
        if road.name == coast_road or road.name in coast["names"]:
            continue
        if road.name in named:
            # A road with its own trees (plan 0020, Q1): for example the tall shade trees of Trần Hưng Đạo.
            side_trees(road, float(named[road.name]["spacing_m"]), named[road.name]["mix"], "named_roads")
        elif road.type in street["road_types"]:
            # A road with a known kind of tree (for example the rain trees of
            # Lê Lợi) keeps the tree tops of the canopy map, with its own mix.
            mix = street.get("mix_by_road", {}).get(road.name, street["mix"])
            if use_tops:
                top_trees(road, mix, "street")
            else:
                side_trees(road, float(street["spacing_m"]), mix, "street")

    park_spec = spec["parks"]
    spacing = float(park_spec["spacing_m"])
    # Plan 0026, R9: some trees of the parks near the landmark lean (the coconut
    # palms of the photos of Bãi Trước). Their own random numbers, so the places
    # of the other trees do not change.
    lean_spec = park_spec.get("lean_near", {})
    lean_rng = np.random.default_rng(int(spec.get("seed", 1)) + 7)

    def lean_of(kind: str):
        if kind not in lean_spec.get("types", []) or lean_rng.uniform() >= float(lean_spec.get("share", 0.0)):
            return None
        low, high = lean_spec.get("deg", [5.0, 25.0])
        return round(float(lean_rng.uniform(low, high)), 1), round(float(lean_rng.uniform(0.0, 360.0)), 1)
    for park in parks:
        near = near_point is not None and park.distance(near_point) <= float(park_spec["near_m"])
        mix = park_spec["mix_near"] if near else park_spec["mix"]
        source = "park_bai_truoc" if near else "parks"
        if use_tops and not near:
            # The other parks: a tree on each tree top of the canopy map in the park.
            for i in tree_tops.within(park):
                if place.free(tree_tops.points[i], spacing * 0.5):
                    take(i, source)
                    add(_pick(mix, rng), tree_tops.points[i], source, on_top=True)
            continue
        min_x, min_y, max_x, max_y = park.bounds
        prepared = prep(park)
        for x in np.arange(min_x + spacing / 2, max_x, spacing):
            for y in np.arange(min_y + spacing / 2, max_y, spacing):
                point = np.array([x + rng.uniform(-2, 2), y + rng.uniform(-2, 2)])
                if not prepared.contains(Point(*point)):
                    continue
                moved, top = snapped(point, source)
                if top >= 0 and prepared.contains(Point(*moved)) and place.free(moved, spacing * 0.6):
                    take(top, source)
                    kind = _pick(mix, rng)
                    add(kind, moved, source, lean_of(kind) if near else None, on_top=True)
                elif place.free(point, spacing * 0.6):
                    kind = _pick(mix, rng)
                    add(kind, point, source, lean_of(kind) if near else None)

    for grove in park_spec.get("groves", []):
        _grove(grove, place, found, leans, counts, groups)

    result = {"note": "Made by tools/geo/build.py from data/geo/trees.json and OSM. Do not change by hand. "
                      "Each point is [X, height, Z] in game coordinates. A tree that leans has two more "
                      "values: its tilt and the direction of the tilt (degrees, from +Z to +X).", "types": {}}
    for kind, points in sorted(found.items()):
        xy = np.array(points)
        h = sample_height(xy[:, 0], xy[:, 1])
        rows = []
        for index, (point, hh) in enumerate(zip(points, h)):
            row = [round(float(point[0]), 1), round(float(hh), 2), round(-float(point[1]), 1)]
            if (kind, index) in leans:
                row += list(leans[(kind, index)])
            rows.append(row)
        result["types"][kind] = rows
    return result, counts, groups, marks


def to_curb(record: dict, streets: list, trunks: dict) -> int:
    """Plan 0037, R10: moves each tree in the middle of a sidewalk to the curb, so that a person can walk past it.
    record: the trees (_make()). streets: (line on the map, width, sidewalk) of each road. trunks: the radius of the
    trunk of each kind. Returns the number of trees that it moved. A second call moves none."""
    walks = [s for s in streets if s[1] >= MIN_SIDEWALK_ROAD_M and s[2]]
    tree = STRtree([s[0] for s in walks])
    moved = 0
    for kind, rows in record["types"].items():
        inside = max(CURB_IN_M, float(trunks.get(kind, 0.0)) + TRUNK_IN_M)
        for row in rows:
            p = Point(row[0], -row[2])
            for i in tree.query(p, predicate="dwithin", distance=20.0):
                line, width, sidewalk = walks[i]
                curb = width / 2.0 - SIDEWALK_WIDTH_M
                gap = line.distance(p)
                if not curb + MIDDLE_M[0] <= gap <= curb + MIDDLE_M[1]:
                    continue
                s = line.project(p)
                on = np.array(line.interpolate(s).coords[0])
                ahead = np.array(line.interpolate(s + 0.5).coords[0]) - np.array(line.interpolate(max(s - 0.5, 0.0)).coords[0])
                out = np.array([p.x, p.y]) - on
                side = "left" if ahead[0] * out[1] - ahead[1] * out[0] > 0 else "right"
                if sidewalk not in ("both", side):
                    continue
                to = on + out / gap * (curb + inside)
                # Not onto another street at a corner.
                if any(j != i and walks[j][0].distance(Point(*to)) < walks[j][1] / 2.0 - SIDEWALK_WIDTH_M + 0.3
                       for j in tree.query(Point(*to), predicate="dwithin", distance=20.0)):
                    continue
                row[0], row[2] = round(float(to[0]), 2), round(-float(to[1]), 2)
                moved += 1
                break
    return moved


def off_asphalt(record: dict, streets: list, out_m: float, ground, free=lambda x, y: True) -> tuple[int, int]:
    """Moves each tree that stands on the asphalt of a street over the edge, to the side where it stands. A rule puts the trees of a
    street with a sidewalk 0.8 m in from the edge on both sides, but some streets have a sidewalk on one side only: 33 trees stood on
    the asphalt there, 32 of them on Thùy Vân, and my scooter hit one of them (PT-99 in CI, 2026-12-31).
    record: the trees (_make()). streets: (line on the map, width, sidewalk) of each street with vehicles. out_m: how far from the edge
    the tree stands then. Where another street is there, it stands in the middle of the median, or up to ALONG_M along the street.
    ground(x, y): the height. free(x, y): False where no tree can stand. A tree with no free place goes away.
    Returns the numbers of the trees that moved and that went away. A second call changes nothing."""
    tree = STRtree([s[0] for s in streets])
    others = cKDTree(np.array([(row[0], -row[2]) for rows in record["types"].values() for row in rows]).reshape(-1, 2))
    moved = gone = 0

    def edges_at(p: Point, reach: float) -> list:
        """The streets with their asphalt under the point or nearer than reach: (the distance to the edge, the street, the place on its
        line, the way out from the line, the distance from the line to the edge)."""
        found = []
        for i in tree.query(p, predicate="dwithin", distance=20.0):
            line, width, sidewalk = streets[i]
            s = line.project(p)
            if s <= 0.0 or s >= line.length:
                continue
            on = np.array(line.interpolate(s).coords[0])
            ahead = np.array(line.interpolate(s + 0.5).coords[0]) - np.array(line.interpolate(max(s - 0.5, 0.0)).coords[0])
            out = np.array([p.x, p.y]) - on
            side = "left" if ahead[0] * out[1] - ahead[1] * out[0] > 0 else "right"
            walk = width >= MIN_SIDEWALK_ROAD_M and sidewalk in ("both", side)
            edge = width / 2.0 - (SIDEWALK_WIDTH_M if walk else 0.0)
            if line.distance(p) < edge + reach:
                # A tree on the line itself goes to the right side.
                way = out if np.hypot(*out) > 0.01 else np.array([ahead[1], -ahead[0]])
                found.append((line.distance(p) - edge, i, s, way / np.hypot(*way), edge))
        return sorted(found, key=lambda e: e[0])

    def is_free(to, at) -> bool:
        near = [k for k in others.query_ball_point(to, TREE_GAP_M) if np.hypot(*(others.data[k] - at)) > 0.05]
        return not near and not edges_at(Point(*to), MEDIAN_M / 2.0) and free(float(to[0]), float(to[1]))

    def place_of(at):
        _, i, s, way, edge = edges_at(Point(*at), -0.05)[0]
        line = streets[i][0]
        left = np.array([-way[1], way[0]])
        for along in sorted(np.arange(-ALONG_M, ALONG_M + 0.5, 1.0), key=abs):
            on = np.array(line.interpolate(s).coords[0]) + left * along
            on = np.array(line.interpolate(line.project(Point(*on))).coords[0])
            to = on + way * (edge + out_m)
            if is_free(to, at):
                return to
            there = [e for e in edges_at(Point(*to), 0.0) if e[1] != i]
            if there:
                # The middle between the edge of this street and the edge of the other one.
                to = on + way * (edge + (out_m + there[0][0]) / 2.0)
                if is_free(to, at):
                    return to
        return None

    for kind, rows in record["types"].items():
        kept = []
        for row in rows:
            at = np.array([row[0], -row[2]])
            if not edges_at(Point(*at), -0.05):
                kept.append(row)
                continue
            to = place_of(at)
            if to is None:
                gone += 1
                continue
            kept.append([round(float(to[0]), 2), round(float(ground(to[0], to[1])), 2), round(-float(to[1]), 2), *row[3:]])
            moved += 1
        record["types"][kind] = kept
    return moved, gone


def behind_walk(record: dict, roads: list, rules: list, ground, free=lambda x, y: True) -> tuple[int, int]:
    """Plan 0038, audit 1 (D-0038-01): moves the trees of a sidewalk to the ground behind it, where photos show them there.
    roads: (name, line on the map, width) of each street. rules: {"name", "toward": a point [x, z] on the side of the rule or
    null for the two sides, "least_width_m", "behind_m": [from, to] from the edge of the sidewalk, "mix": the kinds, or null}.
    A tree with no free place goes away. Returns the numbers of the trees that moved and that went away."""
    others = cKDTree(np.array([(row[0], -row[2]) for rows in record["types"].values() for row in rows]).reshape(-1, 2))
    taken: list = []
    moved = gone = 0

    def place_of(at, kind: str):
        for rule in rules:
            found = [(line.distance(Point(*at)), line, width) for name, line, width in roads
                     if name == rule["name"] and width >= rule.get("least_width_m", 0.0)]
            if not found:
                continue
            gap, line, width = min(found, key=lambda f: f[0])
            s = line.project(Point(*at))
            if gap < 0.5 or gap > width / 2.0 + 0.3 or s <= 0.0 or s >= line.length:
                continue
            on = np.array(line.interpolate(s).coords[0])
            out = (at - on) / np.hypot(*(at - on))
            toward = rule.get("toward")
            if toward and np.dot(out, np.array([toward[0], -toward[1]]) - on) < 0.0:
                continue
            # The same tree gets the same place each time.
            rng = np.random.default_rng([int(abs(at[0]) * 100), int(abs(at[1]) * 100)])
            least, most = rule["behind_m"]
            new = _pick(rule["mix"], rng) if rule.get("mix") else kind
            for along in (0.0, 1.5, -1.5, 3.0, -3.0):
                for _ in range(4):
                    to = on + out * (width / 2.0 + rng.uniform(least, most)) + np.array([-out[1], out[0]]) * (along + rng.uniform(-1.0, 1.0))
                    near = [k for k in others.query_ball_point(to, TREE_GAP_M) if np.hypot(*(others.data[k] - at)) > 0.05]
                    if near or any(np.hypot(*(to - t)) < TREE_GAP_M for t in taken) or not free(float(to[0]), float(to[1])):
                        continue
                    # Not on the sidewalk or the asphalt of another part of the street.
                    if min(line.distance(Point(*to)) - width / 2.0 for _, line, width in roads) >= 0.3:
                        return True, to, new
            return True, None, new
        return False, None, kind

    result: dict = {kind: [] for kind in record["types"]}
    for kind, rows in record["types"].items():
        for row in rows:
            is_one, to, new = place_of(np.array([row[0], -row[2]]), kind)
            if not is_one:
                result[kind].append(row)
            elif to is None:
                gone += 1
            else:
                taken.append(to)
                result.setdefault(new, []).append([round(float(to[0]), 2), round(float(ground(to[0], to[1])), 2), round(-float(to[1]), 2)])
                moved += 1
    record["types"] = result
    return moved, gone


def _grove(grove: dict, place, found: dict, leans: dict, counts: dict, groups: dict) -> None:
    """Report 0026, D-0026-17: a grove of the photo of a shot (S2: the leaning
    coconut palms). The trees of the other rules in its outline give their place
    to the trees of the grove: its own mix, spacing, and leans, with its own
    random numbers, so the trees out of the outline do not change.
    The outline is in game x, z (map y = -z)."""
    outline = Polygon([(float(x), -float(z)) for x, z in grove["outline"]])
    inside = prep(outline)
    # The trees in the outline go, and the leans of the others keep their trees.
    for kind in list(found):
        old_leans = {i: v for (k, i), v in leans.items() if k == kind}
        for key in [key for key in leans if key[0] == kind]:
            del leans[key]
        kept = []
        for index, point in enumerate(found[kind]):
            if inside.contains(Point(point)):
                continue
            if index in old_leans:
                leans[(kind, len(kept))] = old_leans[index]
            kept.append(point)
        found[kind] = kept
    for source in list(groups):
        before = len(groups[source])
        groups[source] = [q for q in groups[source] if not inside.contains(Point(q))]
        counts[source] = counts.get(source, 0) - (before - len(groups[source]))
    # Report 0026, D-0026-24: a grove can give each tree of its photos (kind and
    # place) in place of a spacing and a mix.
    for tree in grove.get("trees", []):
        x, z = float(tree["at"][0]), float(tree["at"][1])
        found.setdefault(str(tree["kind"]), []).append((x, -z))
        groups.setdefault("grove", []).append((x, -z))
        counts["grove"] = counts.get("grove", 0) + 1
    if "spacing_m" not in grove:
        return
    others = [q for points in found.values() for q in points]
    rng = np.random.default_rng(int(grove.get("seed", 1)))
    spacing = float(grove["spacing_m"])
    gap = spacing * float(grove.get("gap", 0.6))
    lean = grove.get("lean", {})
    placed: list[tuple[float, float]] = []
    min_x, min_y, max_x, max_y = outline.bounds
    for x in np.arange(min_x + spacing / 2, max_x, spacing):
        for y in np.arange(min_y + spacing / 2, max_y, spacing):
            jitter = float(grove.get("jitter_m", 1.5))
            point = np.array([x + rng.uniform(-jitter, jitter), y + rng.uniform(-jitter, jitter)])
            kind = _pick(grove["mix"], rng)
            tilt = rng.uniform(*lean.get("deg", [8.0, 30.0]))
            toward = rng.uniform(0.0, 1.0) < float(lean.get("toward_part", 0.0))
            direction = rng.normal(float(lean.get("toward_deg", 0.0)), float(lean.get("spread_deg", 45.0))) \
                if toward else rng.uniform(0.0, 360.0)
            leans_now = rng.uniform(0.0, 1.0) < float(lean.get("share", 0.0)) and kind in lean.get("types", [])
            if not inside.contains(Point(point)):
                continue
            near = [q for q in others + placed if math.hypot(q[0] - point[0], q[1] - point[1]) < gap]
            if near or not place.free(point, 0.0):
                continue
            found.setdefault(kind, []).append((float(point[0]), float(point[1])))
            if leans_now:
                leans[(kind, len(found[kind]) - 1)] = (round(float(tilt), 1), round(float(direction) % 360.0, 1))
            placed.append((float(point[0]), float(point[1])))
            groups.setdefault("grove", []).append((float(point[0]), float(point[1])))
            counts["grove"] = counts.get("grove", 0) + 1

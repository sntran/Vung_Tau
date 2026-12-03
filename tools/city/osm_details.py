#!/usr/bin/env python3
"""Collects the details of the streets and of the known features from the OSM extract.

Usage:
  python tools/city/osm_details.py

It reads data/geo/raw/osm.pbf (the extract of tools/geo/fetch.py) and the
origin of data/geo/build/world.json. It writes:

- data/city/streets.json: one record for each street name (and one for each
  class of the roads with no name): the OSM ways, the classes, the length,
  and the values of the tags that tell how the street looks (lanes, width,
  oneway, surface, sidewalk, lit, maxspeed, junction, bridge, old names).
- data/city/features.json: each named feature that a builder of the town can
  use (places of worship, markets, schools, offices, hotels, parks, piers,
  viewpoints, memorials, artworks, beaches, peaks, cliffs, and each named
  building), with its tags, its center in the game frame, and for an area
  its size: the area, and the length, the width, and the direction of its
  smallest box (a turned rectangle).

The data is of the date of the extract (data/geo/raw/manifest.json), not of
2019. © OpenStreetMap contributors, ODbL 1.0.
"""

from __future__ import annotations

import json
import math
import sys
from collections import defaultdict
from pathlib import Path

import osmium
import shapely
from shapely.geometry import LineString, Polygon

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "geo"))

from geodata.projection import Projection  # noqa: E402

PBF = ROOT / "data" / "geo" / "raw" / "osm.pbf"
WORLD = ROOT / "data" / "geo" / "build" / "world.json"
AREA = ROOT / "data" / "geo" / "area.json"
OUT_DIR = ROOT / "data" / "city"

STREET_TAGS = ("lanes", "width", "est_width", "oneway", "surface", "sidewalk", "sidewalk:left", "sidewalk:right",
               "sidewalk:both", "lit", "maxspeed", "junction", "bridge", "layer", "incline", "lane_markings",
               "motorcar", "access", "service", "footway", "smoothness", "cycleway", "parking:lane:both",
               "parking:both", "turn:lanes")
NAME_TAGS = ("name", "name:vi", "name:en", "old_name", "alt_name", "official_name", "ref")
FEATURE_KEYS = {
    "amenity": {"place_of_worship", "marketplace", "school", "college", "university", "townhall", "hospital",
                "clinic", "ferry_terminal", "bus_station", "post_office", "police", "community_centre",
                "theatre", "cinema", "library", "monastery", "fountain", "kindergarten", "courthouse",
                "fire_station", "arts_centre"},
    "tourism": {"attraction", "viewpoint", "museum", "artwork", "hotel", "guest_house", "motel", "theme_park",
                "zoo", "gallery", "picnic_site", "camp_site"},
    "historic": None,
    "man_made": {"lighthouse", "pier", "tower", "breakwater", "groyne", "water_tower", "communications_tower",
                 "mast", "bridge", "embankment", "storage_tank", "flagpole", "cross"},
    "leisure": {"park", "garden", "stadium", "sports_centre", "pitch", "playground", "swimming_pool",
                "golf_course", "marina", "water_park", "beach_resort"},
    "natural": {"beach", "peak", "cliff", "cape", "bay", "rock", "stone", "hill", "ridge", "saddle", "spring"},
    "landuse": {"religious", "cemetery", "military", "port"},
    "aerialway": None,
    "railway": None,
    "place": {"square", "islet", "island", "locality", "neighbourhood", "quarter", "suburb"},
    "building": {"church", "cathedral", "chapel", "temple", "shrine", "pagoda", "mosque", "train_station",
                 "transportation", "public", "civic", "government", "hotel", "school", "hospital", "stadium",
                 "tower", "lighthouse", "pavilion", "gatehouse", "ruins", "bunker"},
}
FEATURE_TAGS = ("amenity", "tourism", "historic", "man_made", "leisure", "natural", "landuse", "aerialway",
                "place", "building", "building:levels", "building:min_level", "height", "min_height",
                "roof:shape", "roof:colour", "roof:material", "building:colour", "building:material", "religion",
                "denomination", "start_date", "ele", "wikidata", "wikipedia", "wikimedia_commons", "artwork_type",
                "material", "colour", "memorial", "heritage", "description", "addr:street", "addr:housenumber",
                "opening_hours", "operator", "shop")


def log(text: str) -> None:
    print(f"[osm_details] {text}", flush=True)


def is_feature(tags: dict) -> bool:
    for key, values in FEATURE_KEYS.items():
        if key in tags and (values is None or tags[key] in values):
            return True
    return "building" in tags and "name" in tags


def box_size(points: list[list[float]]) -> dict:
    """The area, and the length, width, and direction (degrees from north, clockwise) of the smallest box."""
    polygon = Polygon(points)
    if not polygon.is_valid:
        polygon = polygon.buffer(0)
    rect = shapely.minimum_rotated_rectangle(polygon)
    corners = list(rect.exterior.coords)[:4]
    sides = [(corners[i], corners[(i + 1) % 4]) for i in range(2)]
    lengths = [math.dist(a, b) for a, b in sides]
    long_side = sides[0] if lengths[0] >= lengths[1] else sides[1]
    dx = long_side[1][0] - long_side[0][0]
    dz = long_side[1][1] - long_side[0][1]
    # Game frame: x east, z south. The direction is from north, clockwise, 0 to 180.
    direction = math.degrees(math.atan2(dx, -dz)) % 180.0
    return {"area_m2": round(polygon.area, 1), "length_m": round(max(lengths), 1),
            "width_m": round(min(lengths), 1), "direction_deg": round(direction, 1)}


class Reader(osmium.SimpleHandler):
    def __init__(self, projection: Projection, box: dict):
        super().__init__()
        self.projection = projection
        self.box = box
        self.ways: list[dict] = []
        self.features: list[dict] = []

    def game(self, nodes) -> list[list[float]]:
        lons = [n.lon for n in nodes]
        lats = [n.lat for n in nodes]
        xs, zs = self.projection.to_game(lons, lats)
        return [[round(float(x), 2), round(float(z), 2)] for x, z in zip(xs, zs)]

    def inside(self, lon: float, lat: float) -> bool:
        b = self.box
        return b["west"] <= lon <= b["east"] and b["south"] <= lat <= b["north"]

    def node(self, n):
        tags = dict(n.tags)
        if not tags or not is_feature(tags) or not self.inside(n.location.lon, n.location.lat):
            return
        (x, z), = self.game([n.location])
        self.features.append(self.record(f"node/{n.id}", tags, x, z, None))

    def way(self, w):
        tags = dict(w.tags)
        try:
            nodes = [n.location for n in w.nodes]
        except osmium.InvalidLocationError:
            return
        if not nodes or not any(self.inside(n.lon, n.lat) for n in nodes):
            return
        points = self.game(nodes)
        if "highway" in tags:
            length = LineString(points).length if len(points) > 1 else 0.0
            self.ways.append({"id": w.id, "tags": tags, "length": length, "points": points})
        if is_feature(tags):
            closed = len(points) > 3 and points[0] == points[-1]
            size = box_size(points) if closed else None
            line = LineString(points) if len(points) > 1 else None
            if closed:
                center = Polygon(points).representative_point()
            elif line is not None:
                center = line.interpolate(0.5, normalized=True)
            else:
                return
            record = self.record(f"way/{w.id}", tags, center.x, center.y, size)
            if not closed and line is not None:
                record["line_length_m"] = round(line.length, 1)
            self.features.append(record)

    def relation(self, r):
        tags = dict(r.tags)
        if tags.get("type") == "multipolygon" and is_feature(tags):
            self.features.append(self.record(f"relation/{r.id}", tags, None, None, None))

    @staticmethod
    def record(osm_id: str, tags: dict, x, z, size) -> dict:
        kept = {k: tags[k] for k in FEATURE_TAGS if k in tags}
        names = {k: tags[k] for k in NAME_TAGS if k in tags}
        result = {"osm": osm_id, "names": names, "tags": kept}
        if x is not None:
            result["x"] = round(float(x), 1)
            result["z"] = round(float(z), 1)
        if size:
            result["size"] = size
        return result


def streets(ways: list[dict]) -> list[dict]:
    groups: dict[str, list[dict]] = defaultdict(list)
    for way in ways:
        name = way["tags"].get("name", "")
        groups[name if name else f"(no name: {way['tags']['highway']})"].append(way)
    result = []
    for name, members in groups.items():
        values: dict[str, dict[str, float]] = defaultdict(lambda: defaultdict(float))
        names: dict[str, set] = defaultdict(set)
        classes: dict[str, float] = defaultdict(float)
        for way in members:
            classes[way["tags"]["highway"]] += way["length"]
            for key in STREET_TAGS:
                if key in way["tags"]:
                    values[key][way["tags"][key]] += way["length"]
            for key in NAME_TAGS:
                if key in way["tags"] and key != "name":
                    names[key].add(way["tags"][key])
        total = sum(w["length"] for w in members)
        result.append({
            "name": name,
            "other_names": {k: sorted(v) for k, v in sorted(names.items())},
            "length_m": round(total, 1),
            "classes": {k: round(v, 1) for k, v in sorted(classes.items(), key=lambda kv: -kv[1])},
            # For each tag: each value and the length of the ways with it. The rest of the length has no tag.
            "tags": {k: {v: round(m, 1) for v, m in sorted(d.items(), key=lambda kv: -kv[1])}
                     for k, d in sorted(values.items())},
            "ways": sorted(w["id"] for w in members),
        })
    result.sort(key=lambda s: -s["length_m"])
    return result


def main() -> int:
    origin = json.loads(WORLD.read_text(encoding="utf-8"))["origin"]
    projection = Projection(float(origin["utm_e"]), float(origin["utm_n"]))
    box = json.loads(AREA.read_text(encoding="utf-8"))["bbox"]
    reader = Reader(projection, box)
    reader.apply_file(str(PBF), locations=True)
    manifest = json.loads((ROOT / "data" / "geo" / "raw" / "manifest.json").read_text(encoding="utf-8"))
    extract = next((f for f in manifest["files"] if f["file"] == "osm.pbf"), {})
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    street_list = streets(reader.ways)
    (OUT_DIR / "streets.json").write_text(json.dumps({
        "note": ("The streets of the play area from OpenStreetMap (tools/city/osm_details.py): for each name, the "
                 "length of the ways with each value of each tag. Most roads have no lanes and no width tag: see "
                 "data/city/street_widths.json for the widths measured between the buildings. © OpenStreetMap "
                 "contributors, ODbL 1.0."),
        "extract_date": extract.get("date"),
        "streets": street_list,
    }, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    reader.features.sort(key=lambda f: (f["names"].get("name", "~"), f["osm"]))
    (OUT_DIR / "features.json").write_text(json.dumps({
        "note": ("The features of the play area that a builder of the town can use, from OpenStreetMap "
                 "(tools/city/osm_details.py). x and z: the center in the game frame (x east, z south, m from the "
                 "origin of data/geo/build/world.json). size: the area and the smallest turned box of a closed "
                 "way (direction from north, clockwise). Today's data, not 2019. Do not put the name of a real "
                 "business in the game (AGENTS.md, section 4). © OpenStreetMap contributors, ODbL 1.0."),
        "extract_date": extract.get("date"),
        "features": reader.features,
    }, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    log(f"{len(street_list)} streets, {len(reader.features)} features")
    return 0


if __name__ == "__main__":
    sys.exit(main())

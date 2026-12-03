#!/usr/bin/env python3
"""Gets the OpenStreetMap data of the play area as it was in January 2019.

Usage:
  python tools/city/osm_2019.py                 # CI only: the workflow "City data"
  python tools/city/osm_2019.py --date 2019-01-22

The game is set on 22 January 2019 (AGENTS.md, section 1). The OSM extract of
tools/geo/fetch.py is of today. The ohsome API (HeiGIT, https://api.ohsome.org)
gives the state of the OSM data at a past date from the full history. The
workspace cannot reach it (2026-12-03); CI can.

It writes:

- data/city/osm_2019.json: the roads (highway ways) and the buildings of
  the date, in the game frame (x east, z south, m, rounded to 0.5 m), with
  their main tags.
- data/city/osm_changes.json: the roads and the buildings of today that
  were not in the data of the date, and the ones of the date that are not
  in the data of today. A way that OSM got after 2019 can be a new road or
  an old road that a mapper added later: check it on the 2019 buildings
  (data/city/buildings_2019.tif) or on a photo.

© OpenStreetMap contributors, ODbL 1.0. The history comes from the ohsome API
of HeiGIT.
"""

from __future__ import annotations

import argparse
import datetime
import json
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

from shapely.geometry import LineString, Polygon

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "geo"))

from geodata.projection import Projection  # noqa: E402

AREA = ROOT / "data" / "geo" / "area.json"
WORLD = ROOT / "data" / "geo" / "build" / "world.json"
OUT_DIR = ROOT / "data" / "city"
API = "https://api.ohsome.org/v1/elements/geometry"
AGENT = "city-reference-data/1.0 (open data index)"
ROAD_TAGS = ("highway", "name", "lanes", "width", "oneway", "surface", "sidewalk", "junction", "bridge", "service")
BUILDING_TAGS = ("building", "name", "building:levels", "height", "amenity", "religion")


def log(text: str) -> None:
    print(f"[osm_2019] {text}", flush=True)


def ask(date: str, filter_text: str, box: dict) -> list[dict]:
    body = urllib.parse.urlencode({
        "bboxes": f"{box['west']},{box['south']},{box['east']},{box['north']}",
        "time": date,
        "filter": filter_text,
        "properties": "tags,metadata",
    }).encode("utf-8")
    for attempt in range(5):
        try:
            request = urllib.request.Request(API, data=body, headers={"User-Agent": AGENT})
            with urllib.request.urlopen(request, timeout=600) as response:
                return json.loads(response.read().decode("utf-8"))["features"]
        except OSError as error:
            log(f"attempt {attempt + 1}: {error}")
            time.sleep(10 * (attempt + 1))
    raise SystemExit(f"The ohsome API did not answer for {date} and {filter_text!r}.")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--date", default="2019-01-22")
    args = parser.parse_args()
    box = json.loads(AREA.read_text(encoding="utf-8"))["bbox"]
    origin = json.loads(WORLD.read_text(encoding="utf-8"))["origin"]
    projection = Projection(float(origin["utm_e"]), float(origin["utm_n"]))
    today = (datetime.date.today() - datetime.timedelta(days=30)).isoformat()

    def game(coords) -> list[list[float]]:
        xs, zs = projection.to_game([c[0] for c in coords], [c[1] for c in coords])
        return [[round(float(x) * 2) / 2, round(float(z) * 2) / 2] for x, z in zip(xs, zs)]

    def compact(feature: dict, keys: tuple) -> dict | None:
        geometry = feature["geometry"]
        props = feature["properties"]
        if geometry["type"] == "LineString":
            coords = geometry["coordinates"]
        elif geometry["type"] == "Polygon":
            coords = geometry["coordinates"][0]
        else:
            return None
        return {"osm": props["@osmId"], "version": props.get("@version"),
                "tags": {k: props[k] for k in keys if k in props}, "points": game(coords)}

    result = {}
    for kind, filter_text, keys in (("roads", "highway=* and type:way", ROAD_TAGS),
                                     ("buildings", "building=* and geometry:polygon", BUILDING_TAGS)):
        then = ask(args.date, filter_text, box)
        now = ask(today, filter_text, box)
        log(f"{kind}: {len(then)} on {args.date}, {len(now)} on {today}")
        then_ids = {f["properties"]["@osmId"] for f in then}
        now_ids = {f["properties"]["@osmId"] for f in now}
        result[kind] = {
            "then": [c for c in (compact(f, keys) for f in then) if c],
            "new": [], "gone": [],
        }
        for feature in now:
            if feature["properties"]["@osmId"] not in then_ids:
                item = compact(feature, keys)
                if item:
                    item["size_m"] = round((LineString(item["points"]).length if kind == "roads"
                                            else Polygon(item["points"]).area), 1)
                    result[kind]["new"].append(item)
        for feature in then:
            if feature["properties"]["@osmId"] not in now_ids:
                item = compact(feature, keys)
                if item:
                    item["size_m"] = round((LineString(item["points"]).length if kind == "roads"
                                            else Polygon(item["points"]).area), 1)
                    result[kind]["gone"].append(item)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    note = "© OpenStreetMap contributors, ODbL 1.0. History from the ohsome API (HeiGIT)."
    (OUT_DIR / "osm_2019.json").write_text(json.dumps({
        "note": (f"The roads and the buildings of OpenStreetMap on {args.date} in the play area "
                 "(tools/city/osm_2019.py), in the game frame (x east, z south, m). " + note),
        "date": args.date,
        "roads": result["roads"]["then"],
        "buildings": result["buildings"]["then"],
    }, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    summary = {kind: {"on_date": len(result[kind]["then"]), "new_after": len(result[kind]["new"]),
                      "gone_after": len(result[kind]["gone"]),
                      "new_size": round(sum(i["size_m"] for i in result[kind]["new"]), 1),
                      "gone_size": round(sum(i["size_m"] for i in result[kind]["gone"]), 1)}
               for kind in result}
    (OUT_DIR / "osm_changes.json").write_text(json.dumps({
        "note": (f"The OSM roads and buildings that changed between {args.date} and {today} "
                 "(tools/city/osm_2019.py). new: in the data of today, not in the data of the date. gone: the "
                 "other way. size_m: the length of a road or the area of a building (m²). A new way can be an old "
                 "road that a mapper added later. " + note),
        "date": args.date,
        "today": today,
        "summary": summary,
        "roads": {"new": result["roads"]["new"], "gone": result["roads"]["gone"]},
        "buildings": {"new": result["buildings"]["new"], "gone": result["buildings"]["gone"]},
    }, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    log(json.dumps(summary))
    return 0


if __name__ == "__main__":
    sys.exit(main())

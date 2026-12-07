#!/usr/bin/env python3
"""Reads the buildings, the road segments, and the places of Overture Maps for the play area.

Usage:
  python tools/city/overture.py                    # the newest release
  python tools/city/overture.py --release 2026-11-18.0

tools/geo/footprints.py reads the buildings of the showcase area only. This
tool reads the whole play box of data/geo/area.json. pyarrow reads the parquet
files of the public bucket over HTTPS and keeps only the row groups whose bbox
can be in the box. Overture joins OpenStreetMap, Google Open Buildings,
Microsoft ML Buildings, and other sources (ODbL for the buildings and the
roads; CDLA Permissive 2.0 for the places). The data is of today, not of 2019:
use data/city/buildings_2019.tif for the year.

It writes:

- RAW/overture/{buildings,segments,places}.geojson: all the columns that the
  game can use, in degrees.
- data/city/footprints.json: each footprint in the game frame (x east, z
  south, meters from the origin of data/geo/build/world.json), rounded to
  0.1 m, with its sources, height, and storeys when a source gives them.
- data/city/places.json: the places (points of interest) with their names,
  categories, and confidence, in the game frame.
"""

from __future__ import annotations

import argparse
import http.client
import io
import json
import os
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "geo"))

from footprints import BUCKET, _list, latest_release  # noqa: E402
from geodata.projection import Projection  # noqa: E402

AREA = ROOT / "data" / "geo" / "area.json"
WORLD = ROOT / "data" / "geo" / "build" / "world.json"
OUT_DIR = ROOT / "data" / "city"
RAW = Path(os.environ.get("CITY_RAW", "/mnt/project-files/vung-tau-data")) / "overture"


def log(text: str) -> None:
    print(f"[overture] {text}", flush=True)


class HttpFile(io.RawIOBase):
    """A file of the bucket that reads its parts with HTTP Range requests.

    The workspace cannot get the DuckDB extensions (extensions.duckdb.org is
    blocked), and an s3:// URL fails through the proxy. pyarrow reads the
    parquet footer and the row groups with this file."""

    def __init__(self, url: str):
        self.url = url
        self.pos = 0
        for attempt in range(5):
            try:
                request = urllib.request.Request(url, method="HEAD")
                with urllib.request.urlopen(request, timeout=60) as response:
                    self.size = int(response.headers["Content-Length"])
                return
            except (OSError, http.client.HTTPException):
                if attempt == 4:
                    raise
                time.sleep(2 ** attempt)

    def readable(self) -> bool:
        return True

    def seekable(self) -> bool:
        return True

    def tell(self) -> int:
        return self.pos

    def seek(self, offset: int, whence: int = 0) -> int:
        self.pos = offset if whence == 0 else (self.pos + offset if whence == 1 else self.size + offset)
        return self.pos

    def readinto(self, buffer) -> int:
        count = min(len(buffer), self.size - self.pos)
        if count <= 0:
            return 0
        for attempt in range(5):
            try:
                request = urllib.request.Request(self.url, headers={"Range": f"bytes={self.pos}-{self.pos + count - 1}"})
                with urllib.request.urlopen(request, timeout=180) as response:
                    data = response.read()
                break
            except (OSError, http.client.HTTPException):
                if attempt == 4:
                    raise
                time.sleep(2 ** attempt)
        buffer[:len(data)] = data
        self.pos += len(data)
        return len(data)


def urls(release: str, theme: str, kind: str) -> list[str]:
    keys = _list(f"release/{release}/theme={theme}/type={kind}/")
    return [f"{BUCKET}/{key}" for key in keys if key.endswith(".parquet")]


def query(release: str, theme: str, kind: str, columns: list[str], box: dict) -> tuple[list[str], list[tuple]]:
    """The rows of the type whose bbox touches the box: the columns that the
    release has, and the geometry as GeoJSON at the end of each row."""
    import pyarrow.parquet as pq
    import shapely

    files = urls(release, theme, kind)
    log(f"{theme}/{kind}: {len(files)} files")

    def groups_of(url: str) -> tuple[str, list[int]]:
        """The row groups of the file whose bbox statistics can touch the box."""
        handle = pq.ParquetFile(io.BufferedReader(HttpFile(url), buffer_size=1 << 16))
        meta = handle.metadata
        first = meta.row_group(0)
        index = {first.column(i).path_in_schema: i for i in range(first.num_columns)}
        found = []
        for g in range(meta.num_row_groups):
            group = meta.row_group(g)
            stats = {k: group.column(index[f"bbox.{k}"]).statistics for k in ("xmin", "xmax", "ymin", "ymax")}
            if any(s is None or not s.has_min_max for s in stats.values()):
                found.append(g)
            elif (stats["xmin"].min < box["east"] and stats["xmax"].max > box["west"]
                    and stats["ymin"].min < box["north"] and stats["ymax"].max > box["south"]):
                found.append(g)
        return url, found

    with ThreadPoolExecutor(max_workers=6) as pool:
        scanned = list(pool.map(groups_of, files))
    log(f"{theme}/{kind}: {sum(1 for _, g in scanned if g)} files with row groups in the box")
    rows: list[tuple] = []
    names: list[str] = []
    for url, groups in scanned:
        if not groups:
            continue
        handle = pq.ParquetFile(io.BufferedReader(HttpFile(url), buffer_size=1 << 20))
        names = [c for c in columns if c in handle.schema_arrow.names]
        table = handle.read_row_groups(groups, columns=names + ["geometry", "bbox"])
        bbox = table.column("bbox").to_pylist()
        geometry = table.column("geometry").to_pylist()
        values = [table.column(c).to_pylist() for c in names]
        for i, b in enumerate(bbox):
            if b["xmin"] < box["east"] and b["xmax"] > box["west"] and b["ymin"] < box["north"] and b["ymax"] > box["south"]:
                shape = shapely.to_geojson(shapely.from_wkb(geometry[i]))
                rows.append(tuple(v[i] for v in values) + (shape,))
        log(f"{url.rsplit('/', 1)[-1][:16]}: {len(groups)} row groups, {len(rows)} rows so far")
    return names, rows


def to_json(value):
    """A DuckDB value (struct, list, map) as plain JSON data."""
    if isinstance(value, dict):
        return {str(k): to_json(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [to_json(v) for v in value]
    if isinstance(value, (str, int, float, bool)) or value is None:
        return value
    return str(value)


def write_geojson(name: str, names: list[str], rows: list[tuple], release: str) -> None:
    RAW.mkdir(parents=True, exist_ok=True)
    features = []
    for row in rows:
        props = {k: to_json(v) for k, v in zip(names, row[:-1])}
        features.append({"type": "Feature", "properties": props, "geometry": json.loads(row[-1])})
    path = RAW / f"{name}.geojson"
    path.write_text(json.dumps({"type": "FeatureCollection", "release": release, "features": features},
                               ensure_ascii=False), encoding="utf-8")
    log(f"wrote {path} ({len(features)} features, {path.stat().st_size // 1024} KB)")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--release", help="a release of Overture Maps (the newest if not given)")
    parser.add_argument("--parts", nargs="+", default=["buildings", "segments", "places"],
                        choices=["buildings", "segments", "places"], help="the parts to get (all if not given)")
    args = parser.parse_args()
    release = args.release or latest_release()
    log(f"release {release}")
    box = json.loads(AREA.read_text(encoding="utf-8"))["bbox"]
    origin = json.loads(WORLD.read_text(encoding="utf-8"))["origin"]
    projection = Projection(float(origin["utm_e"]), float(origin["utm_n"]))

    def game(ring):
        xs, zs = projection.to_game([p[0] for p in ring], [p[1] for p in ring])
        return [[round(float(x), 1), round(float(z), 1)] for x, z in zip(xs, zs)]

    if "buildings" in args.parts:
        get_buildings(release, box, game)
    if "segments" in args.parts:
        get_segments(release, box)
    if "places" in args.parts:
        get_places(release, box, game)
    return 0


def get_buildings(release: str, box: dict, game) -> None:
    names, rows = query(release, "buildings", "building",
                        ["id", "height", "num_floors", "class", "subtype", "names", "sources"], box)
    write_geojson("buildings", names, rows, release)
    footprints = []
    for row in rows:
        props = dict(zip(names, row[:-1]))
        shape = json.loads(row[-1])
        polygons = [shape["coordinates"]] if shape["type"] == "Polygon" else (
            shape["coordinates"] if shape["type"] == "MultiPolygon" else [])
        datasets = sorted({str(s.get("dataset", "")) for s in (props["sources"] or []) if isinstance(s, dict)})
        name = (props["names"] or {}).get("primary") if isinstance(props["names"], dict) else None
        for polygon in polygons:
            footprints.append({
                "id": props["id"],
                "sources": datasets,
                "height": props["height"],
                "floors": props["num_floors"],
                "class": props["class"],
                "name": name,
                "outline": game(polygon[0]),
            })
    footprints.sort(key=lambda r: (r["outline"][0][1], r["outline"][0][0]))
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / "footprints.json").write_text(json.dumps({
        "note": ("The footprints of all the buildings of the play area from the buildings theme of Overture Maps "
                 "(tools/city/overture.py), in the game frame (x east, z south, m). Today's data, not 2019: check "
                 "the year with data/city/buildings_2019.tif. (c) OpenStreetMap contributors, Overture Maps "
                 "Foundation, Google, Microsoft, and the other sources of the theme: ODbL."),
        "release": release,
        "box": box,
        "footprints": footprints,
    }, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    log(f"{len(footprints)} footprints")


def get_segments(release: str, box: dict) -> None:
    names, rows = query(release, "transportation", "segment",
                        ["id", "subtype", "class", "subclass", "names", "road_surface", "road_flags", "speed_limits",
                         "width_rules", "access_restrictions", "level_rules", "sources"], box)
    write_geojson("segments", names, rows, release)


def get_places(release: str, box: dict, game) -> None:
    names, rows = query(release, "places", "place",
                        ["id", "names", "categories", "basic_category", "taxonomy", "confidence", "addresses",
                         "operating_status", "sources"], box)
    write_geojson("places", names, rows, release)
    places = []
    for row in rows:
        props = dict(zip(names, row[:-1]))
        point = json.loads(row[-1])["coordinates"]
        x, z = game([point])[0]
        cats = props.get("categories") or {}
        places.append({
            "id": props["id"],
            "name": (props.get("names") or {}).get("primary"),
            "category": (cats.get("primary") if isinstance(cats, dict) else None) or props.get("basic_category"),
            "alternate": to_json(cats.get("alternate")) if isinstance(cats, dict) else None,
            "confidence": round(float(props.get("confidence") or 0.0), 2),
            "x": x,
            "z": z,
        })
    places.sort(key=lambda p: (p["category"] or "", p["name"] or ""))
    (OUT_DIR / "places.json").write_text(json.dumps({
        "note": ("The places (points of interest) of the play area from the places theme of Overture Maps "
                 "(tools/city/overture.py), in the game frame (x east, z south, m). Today's data, not 2019. Do not "
                 "put the name of a real business in the game (AGENTS.md, section 4). Overture Maps Foundation: "
                 "CDLA Permissive 2.0."),
        "release": release,
        "places": places,
    }, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    log(f"{len(places)} places")


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Reads Google Open Buildings 2.5D Temporal for the play area.

Usage:
  python tools/city/open_buildings.py                  # 2019 and 2023
  python tools/city/open_buildings.py --years 2018 2019 2020

The dataset gives, for each year from 2016 to 2023 (the images of the year,
the model date is 30 June), three values on a grid of 0.5 m in UTM:
building presence (0 to 1), building height (m), and building fractional
count. The real detail of the model is about 4 m. Source: Google Research,
https://sites.research.google/gr/open-buildings/temporal/ (CC BY 4.0 or ODbL
1.0, the choice of the user). The files are Cloud Optimized GeoTIFFs in the
public bucket gs://open-buildings-temporal-data/v1/. The workspace reaches
it at https://storage.googleapis.com/ (2026-12-03).

The tool reads only the play box of data/geo/area.json, at RAW_STEP_M:

- RAW/open_buildings_YEAR.tif: the three bands (float32) at RAW_STEP_M.
- data/city/buildings_2019.tif: the game file, on a grid of OUT_STEP_M in
  UTM zone 48N. Band 1: presence in percent (0 under 10 %). Band 2: height in
  decimeters (0 where the presence is 50 % or less). Band 3: the change after
  2019 (0 no change, 1 a building in 2023 on ground that was clear in 2019,
  2 a building of 2019 that is not there in 2023). All uint16.

With --from-raw, the tool reads the RAW files of an earlier run and does not
download again.
- data/city/buildings_2019.json: the sources, the license, the grid, and the
  counts.
"""

from __future__ import annotations

import argparse
import datetime
import json
import os
import subprocess
import sys
from pathlib import Path

import numpy as np
import rasterio
from rasterio.enums import Resampling
from rasterio.transform import from_origin
from rasterio.warp import transform_bounds
from rasterio.windows import from_bounds

ROOT = Path(__file__).resolve().parents[2]
AREA = ROOT / "data" / "geo" / "area.json"
OUT_DIR = ROOT / "data" / "city"
RAW = Path(os.environ.get("CITY_RAW", "/mnt/project-files/vung-tau-data")) / "open_buildings"
BUCKET = "https://storage.googleapis.com/open-buildings-temporal-data/v1"
# The S2 cell of level 7 that holds Vũng Tàu, and the manifest of its UTM zone.
CELL = "31754"
MANIFEST = "manifests/31_EPSG_32648_{year}_06_30.json"
EPSG = 32648
RAW_STEP_M = 1.0
OUT_STEP_M = 2.0
# A cell is a building when the presence is more than this value.
PRESENCE_MIN = 0.5
# A change is only between a sure building (more than SURE) and sure clear
# ground (less than CLEAR): the presence of one year has noise.
SURE = 0.7
CLEAR = 0.3
LICENSE = ("Google Open Buildings 2.5D Temporal, v1. CC BY 4.0 or ODbL 1.0 (the choice of the user). "
           "https://sites.research.google/gr/open-buildings/temporal/")


def log(text: str) -> None:
    print(f"[open_buildings] {text}", flush=True)


def box_utm() -> tuple[float, float, float, float]:
    box = json.loads(AREA.read_text(encoding="utf-8"))["bbox"]
    west, south, east, north = transform_bounds(4326, EPSG, box["west"], box["south"], box["east"], box["north"])
    # Align the box to the output grid.
    step = OUT_STEP_M
    return (np.floor(west / step) * step, np.floor(south / step) * step,
            np.ceil(east / step) * step, np.ceil(north / step) * step)


def manifest(year: int) -> dict:
    import urllib.request
    with urllib.request.urlopen(f"{BUCKET}/{MANIFEST.format(year=year)}", timeout=120) as response:
        return json.loads(response.read().decode("utf-8"))


def tiles(year: int, box: tuple[float, float, float, float]) -> list[str]:
    """The URIs of the tiles of the year that touch the box."""
    west, south, east, north = box
    found = []
    data = manifest(year)
    prefix = data["uriPrefix"].replace("gs://open-buildings-temporal-data/v1/", "")
    for tileset in data["tilesets"]:
        for source in tileset["sources"]:
            a = source["affineTransform"]
            w = source["dimensions"]["width"] * a["scaleX"]
            h = source["dimensions"]["height"] * -a["scaleY"]
            x0, y1 = a["translateX"], a["translateY"]
            if x0 < east and x0 + w > west and y1 - h < north and y1 > south:
                for uri in source["uris"]:
                    if uri.startswith(CELL[2:]):
                        found.append(f"{BUCKET}/{prefix}{uri}")
    return found


def read_year(year: int, box: tuple[float, float, float, float]) -> np.ndarray:
    """The three bands of the year on the RAW_STEP_M grid of the box (nan where no tile has data)."""
    west, south, east, north = box
    width = int(round((east - west) / RAW_STEP_M))
    height = int(round((north - south) / RAW_STEP_M))
    out = np.full((3, height, width), np.nan, dtype=np.float32)
    for url in tiles(year, box):
        log(f"{year}: {url.rsplit('/', 1)[-1]}")
        with rasterio.open(f"/vsicurl/{url}") as src:
            # The part of the box in this tile.
            tw, ts, te, tn = src.bounds
            pw, ps, pe, pn = max(west, tw), max(south, ts), min(east, te), min(north, tn)
            if pw >= pe or ps >= pn:
                continue
            window = from_bounds(pw, ps, pe, pn, src.transform)
            cols = int(round((pe - pw) / RAW_STEP_M))
            rows = int(round((pn - ps) / RAW_STEP_M))
            data = src.read(window=window, out_shape=(3, rows, cols), resampling=Resampling.average,
                            masked=True).filled(np.nan).astype(np.float32)
            c0 = int(round((pw - west) / RAW_STEP_M))
            r0 = int(round((north - pn) / RAW_STEP_M))
            part = out[:, r0:r0 + rows, c0:c0 + cols]
            take = np.isnan(part) & ~np.isnan(data)
            part[take] = data[take]
    return out


def write_raw(year: int, data: np.ndarray, box: tuple[float, float, float, float]) -> Path:
    RAW.mkdir(parents=True, exist_ok=True)
    path = RAW / f"open_buildings_{year}.tif"
    profile = {"driver": "GTiff", "dtype": "float32", "count": 3, "width": data.shape[2], "height": data.shape[1],
               "crs": f"EPSG:{EPSG}", "transform": from_origin(box[0], box[3], RAW_STEP_M, RAW_STEP_M),
               "nodata": np.nan, "compress": "deflate", "predictor": 3, "tiled": True}
    with rasterio.open(path, "w", **profile) as dst:
        dst.write(data)
        dst.descriptions = ("building_fractional_count", "building_height", "building_presence")
    return path


def downsample(band: np.ndarray, factor: int, how: str) -> np.ndarray:
    rows, cols = band.shape[0] // factor, band.shape[1] // factor
    blocks = band[:rows * factor, :cols * factor].reshape(rows, factor, cols, factor)
    if how == "max":
        return np.nanmax(np.where(np.isnan(blocks), -1.0, blocks), axis=(1, 3))
    return np.nanmean(blocks, axis=(1, 3))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--years", type=int, nargs="+", default=[2019, 2023])
    parser.add_argument("--from-raw", action="store_true", help="read the RAW files of an earlier run")
    args = parser.parse_args()
    if 2019 not in args.years:
        args.years.append(2019)
    box = box_utm()
    log(f"box (UTM 48N): {box}")
    years = {}
    for year in sorted(set(args.years)):
        path = RAW / f"open_buildings_{year}.tif"
        if args.from_raw and path.exists():
            with rasterio.open(path) as src:
                years[year] = src.read()
            log(f"{year}: read {path}")
            continue
        data = read_year(year, box)
        path = write_raw(year, data, box)
        years[year] = data
        log(f"{year}: wrote {path} ({path.stat().st_size // 1024} KB)")

    factor = int(OUT_STEP_M / RAW_STEP_M)
    presence = downsample(years[2019][2], factor, "mean")
    height = downsample(np.where(years[2019][2] > PRESENCE_MIN, years[2019][1], 0.0), factor, "max")
    change = np.zeros(presence.shape, dtype=np.uint16)
    later = max(years)
    if later != 2019:
        newer = downsample(years[later][2], factor, "mean")
        change[(newer > SURE) & (presence < CLEAR)] = 1
        change[(presence > SURE) & (newer < CLEAR)] = 2

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    out = OUT_DIR / "buildings_2019.tif"
    bands = np.stack([
        np.where(np.nan_to_num(presence) < 0.1, 0, np.clip(np.nan_to_num(presence) * 100.0, 0, 100)).round()
        .astype(np.uint16),
        np.where(np.nan_to_num(presence) > PRESENCE_MIN, np.clip(np.nan_to_num(height) * 10.0, 0, 65000), 0).round()
        .astype(np.uint16),
        change,
    ])
    profile = {"driver": "GTiff", "dtype": "uint16", "count": 3, "width": bands.shape[2], "height": bands.shape[1],
               "crs": f"EPSG:{EPSG}", "transform": from_origin(box[0], box[3], OUT_STEP_M, OUT_STEP_M),
               "compress": "deflate", "predictor": 2, "tiled": True}
    with rasterio.open(out, "w", **profile) as dst:
        dst.write(bands)
        dst.descriptions = ("presence_percent", "height_dm", "change_after_2019")

    built = presence > PRESENCE_MIN
    tall = height[built]
    info = {
        "note": ("Google Open Buildings 2.5D Temporal for the play area (tools/city/open_buildings.py). "
                 "buildings_2019.tif: band 1 presence in percent, band 2 height in decimeters (the highest cell), "
                 f"band 3 the change from 2019 to {later} (1 new, 2 gone). The model detail is about 4 m: "
                 "use it for the height and the year of a footprint, not for its outline."),
        "license": LICENSE,
        "made": datetime.date.today().isoformat(),
        "epsg": EPSG,
        "grid_m": OUT_STEP_M,
        "origin_utm": [box[0], box[3]],
        "size": [int(bands.shape[2]), int(bands.shape[1])],
        "years_read": sorted(years),
        "model_date": "30 June of each year (the images of the whole year)",
        "counts": {
            "cells_built_2019": int(built.sum()),
            "built_area_2019_km2": round(float(built.sum()) * OUT_STEP_M ** 2 / 1e6, 3),
            "cells_new_after_2019": int((change == 1).sum()),
            "cells_gone_after_2019": int((change == 2).sum()),
            "height_m_2019": {
                "p50": round(float(np.percentile(tall, 50)), 1) if tall.size else None,
                "p90": round(float(np.percentile(tall, 90)), 1) if tall.size else None,
                "p99": round(float(np.percentile(tall, 99)), 1) if tall.size else None,
                "max": round(float(tall.max()), 1) if tall.size else None,
            },
        },
    }
    (OUT_DIR / "buildings_2019.json").write_text(json.dumps(info, ensure_ascii=False, indent="\t") + "\n",
                                                 encoding="utf-8")
    log(f"wrote {out} ({out.stat().st_size // 1024} KB)")
    log(json.dumps(info["counts"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())

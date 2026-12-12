#!/usr/bin/env python3
"""Makes an index of the open photos of the play area on Wikimedia Commons, and reads Wikidata.

Usage:
  python tools/city/commons.py          # CI only: the workflow "City data"

The workspace cannot reach Wikimedia (2026-12-03); CI can. With no contact in
the User-Agent, the API answered 429 to each request in CI: the contact is
the page of this repository. The tool writes
an index only, with no photo: the page, the file URL, the license, the
author, the date, and the place of each photo. tools/photos/photos.py copies
a photo that a drawing uses.

- Commons: each file with a camera place in the play box (geosearch on a grid
  of points), and each file of the category "Vũng Tàu" and its subcategories
  (CATEGORY_DEPTH levels).
- Wikidata: the items that the OSM features name (wikidata=Q... in
  data/city/features.json): the height, the length, the width, the date of
  the start, the place, the Commons category, and the description.

It writes data/city/commons_photos.json and data/city/wikidata.json, and
puts the license, the author, and the date of each Commons photo of
data/city/landmarks/photos.json in that file.
"""

from __future__ import annotations

import json
import math
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "geo"))

from geodata.projection import Projection  # noqa: E402

AREA = ROOT / "data" / "geo" / "area.json"
WORLD = ROOT / "data" / "geo" / "build" / "world.json"
FEATURES = ROOT / "data" / "city" / "features.json"
LANDMARKS = ROOT / "data" / "geo" / "build" / "landmarks.json"
LANDMARK_PHOTOS = ROOT / "data" / "city" / "landmarks" / "photos.json"
OUT_DIR = ROOT / "data" / "city"
COMMONS = "https://commons.wikimedia.org/w/api.php"
WIKIDATA = "https://www.wikidata.org/w/api.php"
# Wikimedia asks for a User-Agent with a way to contact the user of the tool. Without it, the API answered
# 429 (Too Many Requests) in CI. The contact is the page of this repository; COMMONS_CONTACT can change it.
CONTACT = os.environ.get("COMMONS_CONTACT", "").strip() or "https://github.com/sntran/Vung_Tau"
AGENT = f"VungTauCityData/1.0 ({CONTACT})"
# The time between two requests, in seconds.
PAUSE_S = 1.0
ROOT_CATEGORY = "Category:Vũng Tàu"
CATEGORY_DEPTH = 3
GRID_M = 1000.0
# Wikidata properties: height, length, width, diameter, inception, coordinate, Commons category, heritage.
PROPS = {"P2048": "height", "P2043": "length", "P2049": "width", "P2386": "diameter", "P571": "inception",
         "P625": "coordinate", "P373": "commons_category", "P1435": "heritage", "P1101": "floors",
         "P149": "style", "P186": "material", "P84": "architect"}


def log(text: str) -> None:
    print(f"[commons] {text}", flush=True)


def get(url: str, params: dict) -> dict:
    params = dict(params, format="json", formatversion="2")
    full = f"{url}?{urllib.parse.urlencode(params)}"
    for attempt in range(6):
        time.sleep(PAUSE_S)
        try:
            request = urllib.request.Request(full, headers={"User-Agent": AGENT})
            with urllib.request.urlopen(request, timeout=120) as response:
                return json.loads(response.read().decode("utf-8"))
        except urllib.error.HTTPError as error:
            wait = int(error.headers.get("Retry-After") or 0) or 10 * (attempt + 1)
            log(f"attempt {attempt + 1}: {error}; wait {wait} s")
            time.sleep(wait)
        except OSError as error:
            log(f"attempt {attempt + 1}: {error}")
            time.sleep(5 * (attempt + 1))
    raise SystemExit(f"No answer from {url}.")


def geosearch(box: dict) -> set[str]:
    titles: set[str] = set()
    lat_step = GRID_M / 111320.0
    lon_step = GRID_M / (111320.0 * math.cos(math.radians((box["south"] + box["north"]) / 2)))
    lat = box["south"] + lat_step / 2
    while lat < box["north"]:
        lon = box["west"] + lon_step / 2
        while lon < box["east"]:
            data = get(COMMONS, {"action": "query", "list": "geosearch", "gscoord": f"{lat}|{lon}",
                                 "gsradius": int(GRID_M * 0.75), "gsnamespace": 6, "gslimit": 500})
            titles.update(item["title"] for item in data.get("query", {}).get("geosearch", []))
            lon += lon_step
        lat += lat_step
    log(f"geosearch: {len(titles)} files")
    return titles


def category_files(root: str, depth: int) -> dict[str, set[str]]:
    """The files of the category and of its subcategories, with the categories that hold each file."""
    found: dict[str, set[str]] = {}
    seen = {root}
    level = [root]
    for _ in range(depth + 1):
        next_level = []
        for category in level:
            token = None
            while True:
                params = {"action": "query", "list": "categorymembers", "cmtitle": category, "cmlimit": 500,
                          "cmtype": "file|subcat"}
                if token:
                    params["cmcontinue"] = token
                data = get(COMMONS, params)
                for item in data.get("query", {}).get("categorymembers", []):
                    if item["ns"] == 14 and item["title"] not in seen:
                        seen.add(item["title"])
                        next_level.append(item["title"])
                    elif item["ns"] == 6:
                        found.setdefault(item["title"], set()).add(category)
                token = data.get("continue", {}).get("cmcontinue")
                if not token:
                    break
        level = next_level
    log(f"categories: {len(seen)} categories, {len(found)} files")
    return found


def clean(text: str | None) -> str | None:
    if text is None:
        return None
    return re.sub(r"\s+", " ", re.sub(r"<[^>]+>", "", text)).strip()


def file_info(titles: list[str]) -> list[dict]:
    result = []
    for i in range(0, len(titles), 50):
        batch = titles[i:i + 50]
        data = get(COMMONS, {"action": "query", "titles": "|".join(batch), "prop": "imageinfo|coordinates",
                             "iiprop": "url|size|extmetadata|mime", "iiurlwidth": 1280, "coprop": "type|name"})
        for page in data.get("query", {}).get("pages", []):
            info = (page.get("imageinfo") or [{}])[0]
            meta = info.get("extmetadata", {})

            def value(key):
                return clean(meta.get(key, {}).get("value"))

            coords = (page.get("coordinates") or [{}])[0]
            result.append({
                "title": page["title"],
                "page": info.get("descriptionurl"),
                "file_url": info.get("url"),
                "thumb_url": info.get("thumburl"),
                "mime": info.get("mime"),
                "size": [info.get("width"), info.get("height")],
                "license": value("LicenseShortName"),
                "license_url": value("LicenseUrl"),
                "author": value("Artist"),
                "credit": value("Credit"),
                "date": value("DateTimeOriginal"),
                "description": (value("ImageDescription") or "")[:400] or None,
                "categories": [c for c in (value("Categories") or "").split("|") if c],
                "lat": coords.get("lat"),
                "lon": coords.get("lon"),
            })
        time.sleep(0.2)
    return result


def year_of(text: str | None) -> int | None:
    match = re.search(r"(19|20)\d\d", text or "")
    return int(match.group(0)) if match else None


def wikidata(ids: list[str]) -> dict[str, dict]:
    result = {}
    for i in range(0, len(ids), 50):
        data = get(WIKIDATA, {"action": "wbgetentities", "ids": "|".join(ids[i:i + 50]),
                              "props": "labels|descriptions|claims|sitelinks", "languages": "vi|en"})
        for qid, entity in data.get("entities", {}).items():
            claims = entity.get("claims", {})
            facts = {}
            for prop, name in PROPS.items():
                values = []
                for claim in claims.get(prop, []):
                    snak = claim.get("mainsnak", {}).get("datavalue", {}).get("value")
                    if isinstance(snak, dict) and "amount" in snak:
                        unit = snak.get("unit", "").rsplit("/", 1)[-1]
                        values.append({"amount": float(snak["amount"]), "unit": unit})
                    elif isinstance(snak, dict) and "time" in snak:
                        values.append(snak["time"])
                    elif isinstance(snak, dict) and "latitude" in snak:
                        values.append([snak["latitude"], snak["longitude"]])
                    elif isinstance(snak, dict) and "id" in snak:
                        values.append(snak["id"])
                    elif snak is not None:
                        values.append(snak)
                if values:
                    facts[name] = values
            result[qid] = {
                "labels": {k: v["value"] for k, v in entity.get("labels", {}).items()},
                "descriptions": {k: v["value"] for k, v in entity.get("descriptions", {}).items()},
                "facts": facts,
                "wikipedia": {k: v.get("title") for k, v in entity.get("sitelinks", {}).items()
                              if k in ("viwiki", "enwiki", "frwiki")},
            }
    return result


def main() -> int:
    box = json.loads(AREA.read_text(encoding="utf-8"))["bbox"]
    origin = json.loads(WORLD.read_text(encoding="utf-8"))["origin"]
    projection = Projection(float(origin["utm_e"]), float(origin["utm_n"]))
    landmarks = json.loads(LANDMARKS.read_text(encoding="utf-8"))["landmarks"] if LANDMARKS.exists() else []

    marks = json.loads(LANDMARK_PHOTOS.read_text(encoding="utf-8")) if LANDMARK_PHOTOS.exists() else []
    mark_titles = {}
    for item in marks:
        url = item.get("url") or ""
        if url.startswith("https://commons.wikimedia.org/wiki/File:"):
            title = urllib.parse.unquote(url.rsplit("/wiki/", 1)[1]).replace("_", " ")
            mark_titles[title] = item
    if mark_titles:
        for info in file_info(sorted(mark_titles)):
            item = mark_titles.get(info["title"])
            if item is None:
                continue
            if info["page"] is None:
                item.update({"licence": "Check: no file of this name on Commons", "author": None, "date": None})
                continue
            item.update({"licence": info["license"], "licence_url": info["license_url"], "author": info["author"],
                         "date": info["date"], "file_url": info["file_url"], "thumb_url": info["thumb_url"],
                         "lat": info["lat"], "lon": info["lon"], "read": time.strftime("%Y-%m-%d")})
        LANDMARK_PHOTOS.write_text(json.dumps(marks, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
        log(f"landmark photos: {len(mark_titles)} Commons files read")

    titles = geosearch(box)
    by_category = category_files(ROOT_CATEGORY, CATEGORY_DEPTH)
    all_titles = sorted(titles | set(by_category))
    files = file_info(all_titles)
    photos = []
    for item in files:
        if item["mime"] not in ("image/jpeg", "image/png", "image/tiff", "image/webp"):
            continue
        item["year"] = year_of(item["date"])
        item["in_categories"] = sorted(by_category.get(item["title"], []))
        if item["lat"] is not None:
            xs, zs = projection.to_game([item["lon"]], [item["lat"]])
            item["x"], item["z"] = round(float(xs[0]), 1), round(float(zs[0]), 1)
            near = None
            for mark in landmarks:
                pos = mark.get("position") or mark.get("game")
                if not pos:
                    continue
                distance = math.dist((item["x"], item["z"]), (pos[0], pos[-1]))
                if near is None or distance < near[1]:
                    near = (mark.get("id"), distance)
            if near:
                item["near_landmark"] = {"id": near[0], "distance_m": round(near[1])}
        photos.append(item)
    photos.sort(key=lambda p: (p["year"] or 0, p["title"]))
    years: dict[str, int] = {}
    for p in photos:
        years[str(p["year"])] = years.get(str(p["year"]), 0) + 1
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / "commons_photos.json").write_text(json.dumps({
        "note": ("The photos of the play area on Wikimedia Commons (tools/city/commons.py): the files with a camera "
                 "place in the play box, and the files of the category Vũng Tàu and its subcategories. Each photo "
                 "has its own license and author: keep them with any copy (assets/CREDITS.md). year: from the date "
                 "of the photo. x and z: the camera place in the game frame. A photo of 2017 to 2021 shows the "
                 "town near 2019."),
        "made": time.strftime("%Y-%m-%d"),
        "count_by_year": dict(sorted(years.items())),
        "photos": photos,
    }, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    log(f"{len(photos)} photos")

    features = json.loads(FEATURES.read_text(encoding="utf-8"))["features"] if FEATURES.exists() else []
    ids = sorted({f["tags"]["wikidata"] for f in features if re.fullmatch(r"Q\d+", f["tags"].get("wikidata", ""))})
    items = wikidata(ids)
    for f in features:
        qid = f["tags"].get("wikidata")
        if qid in items:
            items[qid].setdefault("osm", []).append(f["osm"])
    (OUT_DIR / "wikidata.json").write_text(json.dumps({
        "note": ("The Wikidata items that the OSM features of data/city/features.json name (tools/city/commons.py): "
                 "labels, descriptions, sizes (amount and unit), dates, and links. Wikidata: CC0."),
        "made": time.strftime("%Y-%m-%d"),
        "items": items,
    }, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    log(f"{len(items)} Wikidata items")
    return 0


if __name__ == "__main__":
    sys.exit(main())

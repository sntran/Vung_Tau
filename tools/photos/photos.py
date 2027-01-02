#!/usr/bin/env python3
"""Copies the open photos of the models into docs/reference/photos/ (plan 0026, R17).

    python tools/photos/photos.py            # get the open photos that are not there, and write the credits
    python tools/photos/photos.py --check    # no network: each open photo has its copy and its credit
    python tools/photos/photos.py --other DIR  # get the photos that are not open into DIR (not the repository)
    python tools/photos/photos.py --find "thuy van" --until 2019 --other DIR    # look for photos of a place
    python tools/photos/photos.py --search "xich lo" --other DIR    # look for photos on Wikimedia Commons

A photo is an entry of "sources" in data/world/drawings/*.json (the models
that this game makes with the tools of World, docs/world-models.md) and of
"photos" in data/showcase/shots.json and data/geo/town_views.json (plan 0009, PT-68): url (the page), image (the file to get,
or the page for Wikimedia Commons), date, license, author, open, file, shows.
An open photo (CC0, CC BY, CC BY-SA, public domain) is copied to
docs/reference/photos/FILE, and docs/reference/photos/CREDITS.md lists its
author, its license, its link, and its date. A photo that is not open stays a
link: with --other, CI puts it in an artifact that it does not keep, so that
the builder can look at it. Its "file" (if it has one) is only its name in that
folder (tools/world/drawings.py look --other), never a file of the repository.

--find and --search get small copies of photos that I did not choose yet, with
index.tsv, so that the builder can look at them first. --find reads the titles of
data/city/commons_photos.json (small letters, with no marks). --search asks
Wikimedia Commons. The two take only open photos.

The photos of the streets (data/look/street_photos.json, plan 0038, audit 1)
have the same form as the photos of a drawing.

The workspace cannot reach upload.wikimedia.org, but it can reach the
thumbnails of Commons through Special:FilePath; CI can reach both. A photo of
Mapillary (plan 0009, R5e) has "mapillary": the id of its image; CI gets its
picture with the secret MAPILLARY_TOKEN (the workspace cannot reach Mapillary).
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DRAWINGS = ROOT / "data" / "world" / "drawings"
SHOTS = ROOT / "data" / "showcase" / "shots.json"
# Plan 0009, PT-68: the photos of the views of the town.
TOWN_VIEWS = ROOT / "data" / "geo" / "town_views.json"
# Plan 0038, audit 1 (D-0038-01): the photos of the streets beside the pictures of PT-104.
STREET_PHOTOS = ROOT / "data" / "look" / "street_photos.json"
COMMONS_INDEX = ROOT / "data" / "city" / "commons_photos.json"
COMMONS_API = "https://commons.wikimedia.org/w/api.php"
OUT = ROOT / "docs" / "reference" / "photos"
OPEN_LICENSES = re.compile(r"^(CC0|CC BY(-SA)? [0-9.]+|CC BY(-SA)?|public domain|PD)", re.IGNORECASE)
NOT_OPEN = re.compile(r"\b(NC|ND)\b|all rights reserved", re.IGNORECASE)
AGENT = "vung-tau-photos/1"
# The API of Commons wants a way to contact the user of the tool (as tools/city/commons.py).
API_AGENT = "vung-tau-photos/1 (https://github.com/sntran/Vung_Tau)"
WIDTH = 1920  # a standard size of the thumbnails of Commons (other sizes get HTTP 429)
# On 2026-11-17 Commons answered HTTP 429 for 1920 px, and for a width at or
# over the width of the original (it sends the original); 1280 px and 960 px
# came. The tool tries these standard sizes in turn.
WIDTHS = (WIDTH, 1280, 960, 500)
# The size of a photo that the builder only looks at, and the time between two of them.
LOOK_WIDTH = 960
LOOK_PAUSE_S = 1.0


def photos() -> list[dict]:
    """Each photo of the drawings and the shots, with the file that names it."""
    result = []
    files = sorted(DRAWINGS.glob("*.json")) if DRAWINGS.exists() else []
    if SHOTS.exists():
        files.append(SHOTS)
    if TOWN_VIEWS.exists():
        files.append(TOWN_VIEWS)
    if STREET_PHOTOS.exists():
        files.append(STREET_PHOTOS)
    for path in files:
        data = json.loads(path.read_text(encoding="utf-8"))
        entries = list(data.get("photos", [])) + [s for s in data.get("sources", []) if isinstance(s, dict)]
        for shot in data.get("shots", []) + data.get("views", []):
            entries.extend(shot.get("photos", []))
        for photo in entries:
            result.append({**photo, "_from": str(path.relative_to(ROOT))})
    return result


def problems(photo: dict) -> list[str]:
    """What is wrong with the record of a photo."""
    found = []
    where = f"{photo.get('_from', '?')}: {photo.get('url', '?')}"
    for key in ("url", "date", "license", "author", "open", "shows"):
        if key not in photo or photo[key] in ("", None):
            found.append(f"{where}: no \"{key}\"")
    license_text = str(photo.get("license", ""))
    is_open = is_open_license(license_text)
    if photo.get("open") and not is_open:
        found.append(f"{where}: \"open\" is true, but the license \"{license_text}\" is not open")
    if photo.get("open") and not photo.get("file"):
        found.append(f"{where}: an open photo has no \"file\" in docs/reference/photos/")
    if not photo.get("open") and photo.get("file") and (OUT / str(photo["file"])).exists():
        found.append(f"{where}: a photo that is not open cannot have a copy in docs/reference/photos/")
    if str(photo.get("shows", "")).strip().lower() in ("not looked at", "?"):
        found.append(f"{where}: nobody looked at the photo (\"shows\")")
    return found


def image_url(photo: dict, width: int = WIDTH) -> str:
    """The URL of the file to get: a thumbnail of "width" px for Commons."""
    image = str(photo.get("image") or photo["url"])
    match = re.search(r"commons\.wikimedia\.org/wiki/(?:File:|Special:FilePath/)([^?]+)", image)
    if match:
        name = urllib.parse.unquote(match.group(1))
        return "https://commons.wikimedia.org/wiki/Special:FilePath/" + urllib.parse.quote(name) + f"?width={width}"
    return image


def mapillary_photo(image_id: str) -> bytes:
    """The picture of 2 048 px of an image of Mapillary (CC BY-SA 4.0), from the
    API with the secret MAPILLARY_TOKEN (in the header, so that no log has it).
    The URL of the picture expires, so a drawing keeps the id of the image."""
    import os
    token = os.environ.get("MAPILLARY_TOKEN", "").strip()
    if not token:
        raise RuntimeError("no MAPILLARY_TOKEN: a photo of Mapillary is copied in CI")
    request = urllib.request.Request(
        f"https://graph.mapillary.com/{urllib.parse.quote(image_id)}?fields=thumb_2048_url",
        headers={"User-Agent": AGENT, "Authorization": f"OAuth {token}"})
    with urllib.request.urlopen(request, timeout=60) as response:
        url = json.loads(response.read()).get("thumb_2048_url")
    if not url:
        raise RuntimeError(f"the image {image_id} of Mapillary has no picture")
    return get(url)


def get_photo(photo: dict) -> bytes:
    """The bytes of a photo: the first size of WIDTHS that Commons sends, or the
    picture of an image of Mapillary ("mapillary": its id)."""
    if photo.get("mapillary"):
        return mapillary_photo(str(photo["mapillary"]))
    urls = list(dict.fromkeys(image_url(photo, width) for width in WIDTHS))
    for k, url in enumerate(urls):
        try:
            return get(url, tries=1 if k < len(urls) - 1 else 4)
        except urllib.error.HTTPError as error:
            if error.code != 429 or k == len(urls) - 1:
                raise
            print(f"  {url}: HTTP 429, a smaller size")
    raise RuntimeError("not reached")


def get(url: str, tries: int = 4) -> bytes:
    for attempt in range(tries):
        try:
            request = urllib.request.Request(url, headers={"User-Agent": AGENT})
            with urllib.request.urlopen(request, timeout=60) as response:
                return response.read()
        except Exception as error:  # noqa: BLE001 - a network error: try again
            if attempt == tries - 1:
                raise
            print(f"  {error}: again in {2 ** attempt} s")
            time.sleep(2 ** attempt)
    raise RuntimeError("not reached")


def plain(text: str) -> str:
    """Small letters with no marks: "Thùy Vân" is "thuy van"."""
    parts = unicodedata.normalize("NFD", text.lower().replace("đ", "d"))
    return "".join(c for c in parts if not unicodedata.combining(c))


def is_open_license(text: str) -> bool:
    return bool(OPEN_LICENSES.match(text)) and not NOT_OPEN.search(text)


def find_photos(words: str, until: int) -> list[dict]:
    """The open photos of data/city/commons_photos.json with a title that has the words (a regular expression)."""
    rows = json.loads(COMMONS_INDEX.read_text(encoding="utf-8"))["photos"]
    return [{"url": r["page"], "date": r["date"], "license": r["license"], "author": r["author"], "title": r["title"]}
            for r in rows if re.search(plain(words), plain(r["title"])) and (r.get("year") or 9999) <= until
            and is_open_license(r["license"] or "")]


def search_photos(words: str, most: int = 50) -> list[dict]:
    """The open photos that Wikimedia Commons finds for the words (each search is a part of "words" between ";")."""
    found: dict[str, dict] = {}
    for text in [t.strip() for t in words.split(";") if t.strip()]:
        query = urllib.parse.urlencode({
            "action": "query", "format": "json", "formatversion": 2, "generator": "search", "gsrsearch": text,
            "gsrnamespace": 6, "gsrlimit": most, "prop": "imageinfo", "iiprop": "extmetadata|url|size|mime",
            "iiextmetadatafilter": "LicenseShortName|DateTimeOriginal|Artist|ImageDescription"})
        request = urllib.request.Request(f"{COMMONS_API}?{query}", headers={"User-Agent": API_AGENT})
        with urllib.request.urlopen(request, timeout=60) as response:
            pages = json.loads(response.read()).get("query", {}).get("pages", [])
        for page in sorted(pages, key=lambda p: p.get("index", 0)):
            info = (page.get("imageinfo") or [{}])[0]
            meta = {k: " ".join(re.sub(r"<[^>]+>", " ", str(v.get("value", ""))).split())
                    for k, v in info.get("extmetadata", {}).items()}
            if info.get("mime") != "image/jpeg" or not is_open_license(meta.get("LicenseShortName", "")):
                continue
            found.setdefault(page["title"], {
                "url": info["descriptionurl"], "date": meta.get("DateTimeOriginal", "?"), "license": meta["LicenseShortName"],
                "author": meta.get("Artist", "?"), "title": page["title"], "about": meta.get("ImageDescription", "")[:200]})
        time.sleep(LOOK_PAUSE_S)
    return list(found.values())


def look(rows: list[dict], folder: Path) -> int:
    """Small copies of photos for the builder, with their index. They do not go into the repository."""
    folder.mkdir(parents=True, exist_ok=True)
    index = []
    for number, photo in enumerate(rows):
        name = f"{number:03d}.jpg"
        try:
            (folder / name).write_bytes(get(image_url(photo, LOOK_WIDTH)))
        except Exception as error:  # noqa: BLE001 - keep the others
            name = f"NOT GOT ({error})"
        index.append("\t".join([name] + [str(photo.get(k, "")).replace("\t", " ") for k in ("date", "license", "author", "title", "url", "about")]))
        print(index[-1])
        time.sleep(LOOK_PAUSE_S)
    (folder / "index.tsv").write_text("\n".join(index) + "\n", encoding="utf-8")
    return 0


def credits(open_photos: list[dict]) -> str:
    lines = [
        "# Reference photos",
        "",
        "Copies of the open photos of the models of this game (`data/world/drawings/`) and of the shots of plan 0026",
        "(R17). Made by `tools/photos/photos.py`; do not change by hand. Each photo keeps its license.",
        "",
        "| File | Author | License | Date | Link | Shows |",
        "|---|---|---|---|---|---|",
    ]
    seen = set()
    for photo in sorted(open_photos, key=lambda p: p["file"]):
        if photo["file"] in seen:
            continue
        seen.add(photo["file"])
        shows = str(photo["shows"]).replace("|", "/").replace("\n", " ")
        lines.append(f"| `{photo['file']}` | {photo['author']} | {photo['license']} | {photo['date']} | [page]({photo['url']}) | {shows} |")
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true", help="no network: check the records and the copies")
    parser.add_argument("--other", type=Path, help="get the photos that are not open into this folder")
    parser.add_argument("--find", default="", help="words in the titles of data/city/commons_photos.json")
    parser.add_argument("--until", type=int, default=2019, help="with --find: the last year")
    parser.add_argument("--search", default="", help="words for a search on Wikimedia Commons, with ; between two searches")
    args = parser.parse_args()
    if args.find or args.search:
        if not args.other:
            parser.error("--find and --search need --other DIR")
        return look((find_photos(args.find, args.until) if args.find else []) + (search_photos(args.search) if args.search else []), args.other)
    all_photos = photos()
    found = [p for photo in all_photos for p in problems(photo)]
    open_photos = [p for p in all_photos if p.get("open") and p.get("file")]
    if args.check:
        for photo in open_photos:
            if not (OUT / photo["file"]).exists():
                found.append(f"{photo['_from']}: {photo['url']}: no copy docs/reference/photos/{photo['file']}")
        if (OUT / "CREDITS.md").exists() or open_photos:
            if not (OUT / "CREDITS.md").exists() or (OUT / "CREDITS.md").read_text(encoding="utf-8") != credits(open_photos):
                found.append("docs/reference/photos/CREDITS.md does not agree with the drawings: run tools/photos/photos.py")
        for line in found:
            print(f"ERROR: {line}")
        print(f"{len(all_photos)} photos, {len(open_photos)} open, {len(found)} problems.")
        return 1 if found else 0
    if found:
        for line in found:
            print(f"ERROR: {line}")
        return 1
    if args.other:
        args.other.mkdir(parents=True, exist_ok=True)
        index = []
        for number, photo in enumerate(p for p in all_photos if not p.get("open")):
            url = image_url(photo)
            name = str(photo.get("file") or f"{number:03d}.jpg")
            try:
                (args.other / name).write_bytes(get_photo(photo))
                index.append(f"{name}\t{photo['url']}\t{photo['_from']}")
                print(f"got {name}: {url}")
            except Exception as error:  # noqa: BLE001 - keep the others
                index.append(f"{name}\tNOT GOT ({error})\t{photo['url']}")
                print(f"NOT GOT {url}: {error}")
        (args.other / "index.tsv").write_text("\n".join(index) + "\n", encoding="utf-8")
        return 0
    OUT.mkdir(parents=True, exist_ok=True)
    for photo in open_photos:
        target = OUT / photo["file"]
        if target.exists():
            continue
        url = image_url(photo)
        print(f"get {photo['file']}: {url}")
        target.write_bytes(get_photo(photo))
    (OUT / "CREDITS.md").write_text(credits(open_photos), encoding="utf-8")
    print(f"{len(open_photos)} open photos in {OUT.relative_to(ROOT)}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())

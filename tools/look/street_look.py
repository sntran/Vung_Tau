#!/usr/bin/env python3
"""The pictures of PT-104 (playtests/street_look.gd) beside the real photos, and their colors (plan 0037, R5).

    python tools/look/street_look.py DIR [--out SHEET.jpg] [--check]

DIR has the pictures of one or more phases. The tool puts each picture on the right of a photo
of the same street, with the date of the photo under it, and writes the colors in CIELAB: the
part of the picture that is darker than L 20, the median L, and the road in the sun and in the
shade. The shade is where the picture "<id>_no_shade" is lighter. --check ends with code 1 when
a color of R5 is out of its limits.

The game is in January 2019, so the tool takes the photo of a street that is nearest to this
month (plan 0038, audit 1): the open photos of data/look/street_photos.json, and the two
photos of 2018 in the sheets of docs/reference/mapillary/. Those of 2025 show streets that the
town had built again.
"""

from __future__ import annotations

import argparse
import datetime
import json
import pathlib
import re
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageOps

ROOT = pathlib.Path(__file__).resolve().parents[2]
SHEETS = ROOT / "docs" / "reference" / "mapillary"
# The grid of a sheet: 3 photos of 512 x 384 in a row, a title of 30 pixels, and a line of 22 under each photo.
PHOTO = (512, 384)
TITLE = 30
LINE = 22
# id of the view -> (the sheet, the number of the photo in it, its date).
MAPILLARY = {
    "ha_long": ("sheet_d24_ha_long_trees_1.jpg", 0, "2018-07-29"),
    "bai_truoc": ("sheet_r18_quang_trung_grand_1.jpg", 0, "2018-07-29"),
}
STREET_PHOTOS = ROOT / "data" / "look" / "street_photos.json"
PHOTOS = ROOT / "docs" / "reference" / "photos"
FONT = ROOT / "assets" / "fonts" / "BeVietnamPro-Regular.ttf"
GAME_DATE = datetime.date(2019, 1, 15)
# R5, at 14:00: the view that has the rule (or all), and its limits.
DARK = (7.0, 25.0)
MEDIAN = {"tcd": (45.0, 60.0)}
ROAD_SUN = ((50.0, 68.0), 6.0)
ROAD_SHADE = ((28.0, 45.0), 8.0)
# The part of a picture that is road before the player (x from, x to, y from, y to).
ROAD_BOX = {"ha_long": (0.30, 0.60, 0.66, 0.92), "": (0.30, 0.60, 0.62, 0.92)}
SHADE_L = 6.0


def lab(rgb: np.ndarray) -> np.ndarray:
    """sRGB (0 to 255) to CIELAB, with the white of D65."""
    c = rgb.astype(np.float64) / 255.0
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    xyz = c @ np.array([[0.4124564, 0.2126729, 0.0193339], [0.3575761, 0.7151522, 0.1191920], [0.1804375, 0.0721750, 0.9503041]])
    t = xyz / np.array([0.95047, 1.0, 1.08883])
    f = np.where(t > 0.008856, np.cbrt(t), 7.787 * t + 16.0 / 116.0)
    return np.stack([116.0 * f[..., 1] - 16.0, 500.0 * (f[..., 0] - f[..., 1]), 200.0 * (f[..., 1] - f[..., 2])], axis=-1)


def nearest(view: str) -> dict | None:
    """The record of the photo of a view that is nearest to the month of the game."""
    records = [p for p in json.loads(STREET_PHOTOS.read_text(encoding="utf-8"))["photos"] if p["view"] == view]
    if view in MAPILLARY:
        sheet, number, date = MAPILLARY[view]
        records.append({"sheet": sheet, "number": number, "date": date, "author": "hoangvietanh, Mapillary", "license": "CC BY-SA 4.0"})
    if not records:
        return None
    return min(records, key=lambda p: abs((datetime.date.fromisoformat(p["date"][:10]) - GAME_DATE).days))


def photo(record: dict) -> Image.Image:
    if "file" in record:
        return Image.open(PHOTOS / record["file"]).convert("RGB")
    sheet = Image.open(SHEETS / record["sheet"]).convert("RGB")
    x, y = record["number"] % 3 * PHOTO[0], TITLE + record["number"] // 3 * (PHOTO[1] + LINE)
    return sheet.crop((x, y, x + PHOTO[0], y + PHOTO[1]))


def measure(view: str, picture: np.ndarray, no_shade: np.ndarray | None) -> dict:
    """The numbers of R5 of one picture."""
    colors = lab(picture)
    light = colors[..., 0]
    out = {"dark": 100.0 * float((light < 20.0).mean()), "median": float(np.median(light))}
    if no_shade is None:
        return out
    h, w = light.shape
    x0, x1, y0, y1 = ROAD_BOX.get(view, ROAD_BOX[""])
    box = np.s_[int(y0 * h):int(y1 * h), int(x0 * w):int(x1 * w)]
    road, bright = colors[box], lab(no_shade)[box]
    # The lines and the vehicles have a color or a strong light: they are not the road.
    plain = (bright[..., 0] < 72.0) & (np.hypot(bright[..., 1], bright[..., 2]) < 14.0)
    shade = plain & (bright[..., 0] - road[..., 0] > SHADE_L)
    for name, cells in (("road_sun", plain & ~shade), ("road_shade", shade)):
        if cells.sum() >= 400:
            middle = np.median(road[cells], axis=0)
            out[name] = (float(middle[0]), float(np.hypot(middle[1], middle[2])))
    return out


def faults(view: str, numbers: dict) -> list[str]:
    """The numbers that are out of the limits of R5."""
    out = []
    if not DARK[0] <= numbers["dark"] <= DARK[1]:
        out.append(f"{view}: {numbers['dark']:.0f} % is darker than L 20 ({DARK[0]:.0f} % to {DARK[1]:.0f} %)")
    if view in MEDIAN and not MEDIAN[view][0] <= numbers["median"] <= MEDIAN[view][1]:
        out.append(f"{view}: the median L is {numbers['median']:.0f} ({MEDIAN[view][0]:.0f} to {MEDIAN[view][1]:.0f})")
    for name, (span, chroma) in (("road_sun", ROAD_SUN), ("road_shade", ROAD_SHADE)):
        if name in numbers and not (span[0] <= numbers[name][0] <= span[1] and numbers[name][1] <= chroma):
            out.append(f"{view}: {name} is L {numbers[name][0]:.0f} with the color {numbers[name][1]:.1f} "
                       f"(L {span[0]:.0f} to {span[1]:.0f}, at most {chroma:.0f})")
    return out


def pictures(folder: pathlib.Path) -> dict[str, pathlib.Path]:
    """The name of each picture (with no number of the phase) and its file."""
    found = {}
    for path in sorted(folder.rglob("*.png")):
        name = re.sub(r"^\d+-", "", path.stem)
        if name != "last":
            found[name] = path
    return found


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("dir", type=pathlib.Path)
    parser.add_argument("--out", type=pathlib.Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    found = pictures(args.dir)
    rows, bad = [], []
    for name, path in found.items():
        if name.endswith("_no_shade"):
            continue
        view = re.sub(r"_\d{4}$", "", name)
        picture = Image.open(path).convert("RGB")
        other = found.get(name + "_no_shade")
        numbers = measure(view, np.asarray(picture), np.asarray(Image.open(other).convert("RGB")) if other else None)
        print(name, {k: tuple(round(x, 1) for x in v) if isinstance(v, tuple) else round(v, 1) for k, v in numbers.items()})
        record = nearest(view)
        real = photo(record) if record else None
        if real is not None:
            print(f"  the photo of {record['date']}:", {k: round(v, 1) for k, v in measure(view, np.asarray(real), None).items()})
        if other:
            bad += faults(view, numbers)
        rows.append((name, record, real, picture))
    for line in bad:
        print("OUT OF R5:", line)
    if args.out and rows:
        height, line = 450, 28
        page = Image.new("RGB", (800 + 800, (height + line) * len(rows)), (20, 20, 20))
        draw = ImageDraw.Draw(page)
        font = ImageFont.truetype(str(FONT), 17)
        for i, (name, record, real, picture) in enumerate(rows):
            y = i * (height + line)
            if real is not None:
                small = ImageOps.contain(real, (796, height), Image.LANCZOS)
                page.paste(small, ((796 - small.width) // 2, y))
                draw.text((10, y + height + 3), f"Photo of {record['date']}: {record['author']}, {record['license']}", fill=(235, 235, 235), font=font)
            else:
                draw.text((20, y + 20), "No photo of this street", fill=(235, 235, 235), font=font)
            page.paste(picture.resize((800, height), Image.LANCZOS), (800, y))
            draw.text((810, y + height + 3), f"The game, January 2019: {name}", fill=(235, 235, 235), font=font)
        page.save(args.out, quality=88)
    return 1 if args.check and bad else 0


if __name__ == "__main__":
    sys.exit(main())

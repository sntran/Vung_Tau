#!/usr/bin/env python3
"""The sheets of the finished models (plan 0040, R9): the photos, the model of before, and the new one.

    python tools/finish/sheet.py cub_50 --today DIR --new DIR --photo FILE "2007-09-16, Plahendriks, CC BY-SA 3.0" --out SHEET.jpg

The pictures are of the play test finished_models (PT-114): one folder for each place, DIR-1 (the sun) and DIR-2 (the shade), or
with --medium DIR-3 and DIR-4. The picture at 2 m has half of its size. The pictures at 5 m, 15 m, and 40 m show the
middle of the screen: at 5 m pixel for pixel, at 15 m two times larger, and at 40 m four times larger.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps

CELL = (640, 360)
#: The distance (m), and how much larger than on the screen the picture is.
DISTANCES = {2: 0.5, 5: 1, 15: 2, 40: 4}
LINE = 26
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"


def picture(folder: str, model: str, place: str, far: int) -> Image.Image:
    found = sorted(Path(folder).glob(f"*-{model}_{place}_{far:02d}.png"))
    if not found:
        sys.exit(f"{folder} has no picture of {model} in the {place} at {far} m")
    image = Image.open(found[0]).convert("RGB")
    wide, tall = (round(side / DISTANCES[far]) for side in CELL)
    x, y = (image.width - wide) // 2, (image.height - tall) // 2
    return image.crop((x, y, x + wide, y + tall)).resize(CELL, Image.LANCZOS)


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("model")
    parser.add_argument("--today", required=True)
    parser.add_argument("--new", required=True)
    parser.add_argument("--medium", action="store_true")
    parser.add_argument("--photo", nargs=2, action="append", default=[])
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args(argv)
    font = ImageFont.truetype(FONT, 17)
    rows = [(f"{name}, in the {place}", folder, place, (1 if place == "sun" else 2) + (2 if args.medium else 0))
            for place in ("sun", "shade") for name, folder in (("TODAY", args.today), ("NEW", args.new))]
    wide = CELL[0] * len(DISTANCES)
    tall = 420 if args.photo else 0
    sheet = Image.new("RGB", (wide, (tall + LINE if tall else 0) + len(rows) * (CELL[1] + LINE)), (20, 20, 20))
    draw = ImageDraw.Draw(sheet)
    if args.photo:
        each = wide // len(args.photo)
        for i, (path, text) in enumerate(args.photo):
            photo = ImageOps.contain(Image.open(path).convert("RGB"), (each - 8, tall), Image.LANCZOS)
            sheet.paste(photo, (i * each + (each - photo.width) // 2, (tall - photo.height) // 2))
            draw.text((i * each + 8, tall + 3), text, fill=(235, 235, 220), font=font)
    y = tall + LINE if tall else 0
    look = "Medium" if args.medium else "Low, web renderer"
    for text, folder, place, phase in rows:
        for i, far in enumerate(DISTANCES):
            draw.text((i * CELL[0] + 8, y + 3), f"{text}, {far} m ({look})" + (f", {size} times larger" if (size := DISTANCES[far]) > 1 else ""), fill=(235, 235, 220), font=font)
            sheet.paste(picture(f"{folder}-{phase}", args.model, place, far), (i * CELL[0], y + LINE))
        y += CELL[1] + LINE
    args.out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(args.out, quality=86, optimize=True)
    print(f"{args.out}: {sheet.width} x {sheet.height}, {args.out.stat().st_size // 1024} KB")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

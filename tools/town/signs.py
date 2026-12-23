#!/usr/bin/env python3
"""Plan 0036, R4: the texts of the signs of the town (data/world/town_signs.json)
as one picture, assets/town/signs.png: white letters on black, 2 columns of 32
rows, each cell 512 x 64. The shader of the houses gives the colors
(town_look.gdshaderinc, letters()). A vertical sign is turned to the left in its
cell. The font is Be Vietnam Pro (assets/fonts, SIL OFL).

Usage: python3 tools/town/signs.py [--check]   (--check: only compare the file)
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
SIGNS = ROOT / "data" / "world" / "town_signs.json"
OUT = ROOT / "assets" / "town" / "signs.png"
FONT = ROOT / "assets" / "fonts" / "BeVietnamPro-Bold.ttf"
CELL = (512, 64)
COLUMNS, ROWS = 2, 32


def flat(text: str) -> Image.Image:
    """A sign with its letters side by side, as large as the cell permits."""
    size = 54
    while True:
        font = ImageFont.truetype(str(FONT), size)
        box = font.getbbox(text)
        if box[2] - box[0] <= CELL[0] - 24 and box[3] - box[1] <= CELL[1] - 6:
            break
        size -= 1
    image = Image.new("L", CELL, 0)
    ImageDraw.Draw(image).text(((CELL[0] - box[2] - box[0]) / 2, (CELL[1] - box[3] - box[1]) / 2), text, fill=255, font=font)
    return image


def down(text: str) -> Image.Image:
    """A sign with one letter under the other, turned to the left."""
    letters = [c for c in text if c != " "]
    step = min(CELL[0] / (len(letters) + 0.4), 62.0)
    font = ImageFont.truetype(str(FONT), int(min(step * 0.8, 46)))
    image = Image.new("L", (CELL[1], CELL[0]), 0)
    draw = ImageDraw.Draw(image)
    first = (CELL[0] - step * len(letters)) / 2
    for i, letter in enumerate(letters):
        # The letters of a column stand on lines at the same distance.
        draw.text((CELL[1] / 2, first + step * (i + 0.5)), letter, fill=255, font=font, anchor="mm")
    return image.transpose(Image.Transpose.ROTATE_90)


def picture(signs: list) -> Image.Image:
    if len(signs) > COLUMNS * ROWS:
        raise SystemExit(f"town_signs.json has {len(signs)} signs: the picture has room for {COLUMNS * ROWS}")
    out = Image.new("L", (CELL[0] * COLUMNS, CELL[1] * ROWS), 0)
    for i, sign in enumerate(signs):
        cell = down(sign["text"]) if sign.get("vertical") else flat(sign["text"])
        out.paste(cell, (i % COLUMNS * CELL[0], i // COLUMNS * CELL[1]))
    return out


def main() -> None:
    made = picture(json.loads(SIGNS.read_text(encoding="utf-8"))["signs"])
    if "--check" in sys.argv:
        old = np.asarray(Image.open(OUT).convert("L"), dtype=int)
        if old.shape != (made.height, made.width) or np.abs(old - np.asarray(made, dtype=int)).mean() > 2.0:
            sys.exit("assets/town/signs.png does not agree with data/world/town_signs.json: run python3 tools/town/signs.py")
        print("The picture of the signs agrees with data/world/town_signs.json.")
        return
    OUT.parent.mkdir(parents=True, exist_ok=True)
    made.save(OUT, optimize=True)
    print(f"{OUT.relative_to(ROOT)}: {len(json.loads(SIGNS.read_text(encoding='utf-8'))['signs'])} signs, {OUT.stat().st_size} bytes")


if __name__ == "__main__":
    main()

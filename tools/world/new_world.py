#!/usr/bin/env python3
"""Puts the review sheets of PT-56 before and after a new lock of World side by
side in docs/world/new-world/ (plan 0033, R1).

    python tools/world/new_world.py BEFORE AFTER --before-commit=e8754d6 --after-commit=e22e001
    python tools/world/new_world.py BEFORE AFTER --before-commit=e22e001 --after-commit=82a4a77 \
        --out=docs/world/new-world/0035 --only aerobics_1 aerobics_2

BEFORE and AFTER are folders with the sheets of PT-56 (sheet_ID.png, the
output of tools/playtest.sh world_models; in CI, the artifact of its part).
For each model of data/world/orders.json (or each model of --only: the
models whose files changed, plan 0035, R4), the tool writes ID.jpg: the sheet
before on the left and the sheet after on the right, each with the commit of
World over it. It prints the mean difference of the pixels of each pair (0
to 1), the largest first, as a help for the review: I look at each pair.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageStat

sys.path.insert(0, str(Path(__file__).resolve().parent))

import worldfiles as wf  # noqa: E402

OUT = wf.ROOT / "docs" / "world" / "new-world"
## The band over each sheet with the commit of World (px), and the gap between the two sheets.
BAND = 28
GAP = 8
QUALITY = 82


def _sheet(folder: Path, model_id: str) -> Path:
    return folder / f"sheet_{model_id}.png"


def missing(before: Path, after: Path, ids: list[str]) -> dict[str, str]:
    """The models with no sheet on a side: id -> "before" or "after"."""
    out = {}
    for model_id in ids:
        if not _sheet(before, model_id).exists():
            out[model_id] = "before"
        elif not _sheet(after, model_id).exists():
            out[model_id] = "after"
    return out


def difference(a: Path, b: Path) -> float:
    """The mean difference of the pixels of two sheets (0 to 1), at the size of the first."""
    first = Image.open(a).convert("RGB")
    second = Image.open(b).convert("RGB").resize(first.size)
    return sum(ImageStat.Stat(ImageChops.difference(first, second)).mean) / (3 * 255.0)


def pairs(before: Path, after: Path, out: Path, ids: list[str], before_commit: str, after_commit: str) -> dict[str, Path]:
    """Writes OUT/ID.jpg for each model with a sheet on the two sides."""
    out.mkdir(parents=True, exist_ok=True)
    font = ImageFont.load_default()
    made: dict[str, Path] = {}
    for model_id in ids:
        a, b = _sheet(before, model_id), _sheet(after, model_id)
        if not a.exists() or not b.exists():
            continue
        left = Image.open(a).convert("RGB")
        right = Image.open(b).convert("RGB").resize(left.size)
        w, h = left.size
        image = Image.new("RGB", (2 * w + GAP, h + BAND), (255, 255, 255))
        image.paste(left, (0, BAND))
        image.paste(right, (w + GAP, BAND))
        draw = ImageDraw.Draw(image)
        draw.text((8, 7), f"{model_id}: before, World {before_commit}", fill=(0, 0, 0), font=font)
        draw.text((w + GAP + 8, 7), f"{model_id}: after, World {after_commit}", fill=(0, 0, 0), font=font)
        path = out / f"{model_id}.jpg"
        image.save(path, "JPEG", quality=QUALITY, optimize=True)
        made[model_id] = path
    return made


def chosen(models: list[dict], only: list[str] | None) -> list[str]:
    """The ids of the models of orders.json, or only the ids of --only (each must be a model)."""
    ids = [m["id"] for m in models]
    if only is None:
        return ids
    unknown = sorted(set(only) - set(ids))
    if unknown:
        raise SystemExit(f"ERROR: no model {unknown} in orders.json")
    return [i for i in ids if i in only]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("--before-commit", required=True)
    parser.add_argument("--after-commit", required=True)
    parser.add_argument("--out", type=Path, default=OUT)
    parser.add_argument("--only", nargs="*", help="only these ids (the models whose files changed)")
    args = parser.parse_args(argv)
    ids = chosen(wf.load_orders(), args.only)
    for model_id, side in missing(args.before, args.after, ids).items():
        print(f"ERROR: {model_id} has no sheet {side}.")
    made = pairs(args.before, args.after, args.out, ids, args.before_commit, args.after_commit)
    rows = sorted(((difference(_sheet(args.before, i), _sheet(args.after, i)), i) for i in made), reverse=True)
    for value, model_id in rows:
        print(f"{model_id}\t{value:.4f}")
    print(f"Wrote {len(made)} pairs in {args.out}.")
    return 0 if len(made) == len(ids) else 1


if __name__ == "__main__":
    sys.exit(main())

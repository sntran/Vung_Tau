#!/usr/bin/env python3
"""Makes the parked motorbikes of the town with Blender as a Python module
(bpy 5.2.3, tools/trees/requirements.txt).

World makes the other models of the game (docs/world-models.md). World has
no motorbike with gears yet, so this game makes two such models itself, for
the parked rows of the town (plan 0009, R13):

- cub_50: a small 50 cc underbone motorbike, a cream leg shield, the body in
  the paint color. It is the motorbike of most families in the 1990s.
- dream_100: a bigger 100 cc underbone motorbike, a long flat seat, a
  telescopic fork, a long chrome muffler.

The shapes are by eye, from photos. Each model is in a Python file of this
folder (cub_50.py, dream_100.py): build.py runs base.py, the file of the
model, and finish.py in one namespace, in a new process for each model.
The joints (names, axes, limits) come from the near level of the scooter of
World (assets/world/scooter_tay_ga_1.glb): the game poses each model as it
poses that scooter.

The files are the files of a model of World in assets/world/: ID.glb,
ID.mid.glb, ID.far.glb, ID.parts.json, and ID.receipt.json. The models are
in data/world/orders.json with "maker": "tools/bikes/build.py" (fetch.py does
not get them from World), and their SHA-256 are in data/world/lock.json.
After a build, run tools/world/impostors.py for their impostors.

Usage:

    python tools/bikes/build.py [--only ID ...]
    python tools/bikes/build.py --check      # make them again and compare with the lock
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tools" / "world"))

import fetch  # noqa: E402
import worldfiles as wf  # noqa: E402

TEMPLATE = wf.ASSETS / "scooter_tay_ga_1.glb"
MAKER = "tools/bikes/build.py"
# The part of the triangles of the shapes in each level. The near level has 70 %: PT-57
# (playtests/parked_rows.gd) has a limit of 300 000 triangles in a frame on Low.
RATIOS = {"near": 0.7, "mid": 0.22, "far": 0.12}

MODELS = {
    "cub_50": {
        "sources": [
            "A 50 cc underbone motorbike of the 1980s and 1990s in Vietnam, with wheels of 17 in.",
            "https://commons.wikimedia.org/wiki/File:HondaC50.JPG (2007-09-16, Plahendriks, CC BY-SA 3.0): the right side",
            "https://commons.wikimedia.org/wiki/File:Red_Honda_C50_(1975%3F)_in_Athens_on_10-13-2023.jpg (2023-10-13, George E. Koronaios, CC BY-SA 4.0): the left side",
            "https://commons.wikimedia.org/wiki/File:Honda_SuperCub_C100.jpg (2006-03-30, John Goetzinger, CC BY-SA 2.0): from the front and the left side",
            "https://commons.wikimedia.org/wiki/File:Honda_Super_Cub_with_watering_can.jpg (2010-12-26, tomohisa suna, CC BY 2.0): the right side and the rack, an old one",
        ],
        "parts": [
            ("frame", "frame_underbone", "An underbone frame of pressed steel."),
            ("body", "leg_shield_cub", "A leg shield of cream plastic."),
            ("engine", "engine_50", "A 50 cc engine, air cooled, the cylinder to the front."),
            ("fork", "fork_leading_link", "A leading link fork."),
            ("wheel", "wheel_17", "Wire wheels, 17 in, drum brakes."),
            ("seat", "seat_long_cub", "A long seat for two persons, with a grab rail and a small rack behind it."),
        ],
    },
    "dream_100": {
        "sources": [
            "A 100 cc underbone motorbike of the 1990s in Vietnam, with wheels of 17 in.",
            "The leg shield, the body, the seat, and the muffler: by eye, from a photo from the left rear.",
        ],
        "parts": [
            ("frame", "frame_underbone", "An underbone frame of pressed steel."),
            ("body", "leg_shield_dream", "A big leg shield of cream plastic, up to the handlebar cover."),
            ("engine", "engine_100", "A 100 cc engine, air cooled, the cylinder to the front."),
            ("fork", "fork_telescopic", "A telescopic fork."),
            ("wheel", "wheel_17", "Wire wheels, 17 in, drum brakes."),
            ("seat", "seat_long", "A long flat seat for two persons, with a chrome grab rail."),
        ],
    },
}


def order(model_id: str) -> dict:
    """The order of a model in orders.json and in its receipt."""
    return {"blueprint": "game", "options": {"name": model_id}}


def build_one(model_id: str, out_dir: Path) -> None:
    """Makes the GLBs of one model in out_dir (in this process: call it in a new process)."""
    namespace = {
        "__name__": "__bikes__",
        "TEMPLATE": str(TEMPLATE),
        "MODEL_ID": model_id,
        "OUT_DIR": str(out_dir),
        "SOURCES": MODELS[model_id]["sources"],
        "RATIOS": RATIOS,
    }
    source = "\n".join((HERE / name).read_text(encoding="utf-8") for name in ("base.py", model_id + ".py", "finish.py"))
    exec(compile(source, str(HERE / (model_id + ".py")), "exec"), namespace)


def parts(model_id: str) -> str:
    entries = [{"count": 1, "kind": kind, "name": name, "params": {}, "sources": [source]}
               for kind, name, source in MODELS[model_id]["parts"]]
    return json.dumps({"name": model_id, "parts": entries}, indent=1, ensure_ascii=False) + "\n"


def make(model_id: str, out_dir: Path) -> dict[str, bytes]:
    """Makes all files of a model in out_dir; gives them by name."""
    subprocess.run([sys.executable, str(Path(__file__).resolve()), "--one", model_id, "--out", str(out_dir)], check=True)
    files = {}
    for level in RATIOS:
        name = model_id + wf.LEVEL_SUFFIX[level]
        files[name] = (out_dir / name).read_bytes()
    full = order(model_id)
    files[model_id + ".receipt.json"] = (wf.receipt(full, files[model_id + ".glb"], "none") + "\n").encode("utf-8")
    files[model_id + ".parts.json"] = parts(model_id).encode("utf-8")
    return files


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--only", nargs="*")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--one", help=argparse.SUPPRESS)
    parser.add_argument("--out", help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    if args.one:
        build_one(args.one, Path(args.out))
        return 0

    chosen = args.only or list(MODELS)
    lock = wf.load_lock()
    problems = []
    with tempfile.TemporaryDirectory() as tmp:
        for model_id in chosen:
            files = make(model_id, Path(tmp))
            hashes = {name: wf.sha256(data) for name, data in sorted(files.items())}
            if args.check:
                locked = lock["models"].get(model_id, {}).get("files", {})
                problems += [f"{model_id}: {name} is not the file of the lock" for name in hashes
                             if locked.get(name) != hashes[name]]
                continue
            for name, data in files.items():
                (wf.ASSETS / name).write_bytes(data)
                if name.endswith(".glb"):
                    fetch.write_import(wf.ASSETS / name, fetch.import_params({"order": order(model_id)}))
            receipt = json.loads(files[model_id + ".receipt.json"])
            lock["models"][model_id] = {"hash": receipt["hash"], "files": hashes}
            print(f"{model_id}: {receipt['hash']}")
    if args.check:
        for problem in problems:
            print(f"ERROR: {problem}")
        if not problems:
            print(f"The {len(chosen)} motorbikes are the files of the lock.")
        return 1 if problems else 0
    wf.write_lock(lock)
    print("Now run: python tools/world/impostors.py --only " + " ".join(chosen))
    return 0


if __name__ == "__main__":
    sys.exit(main())

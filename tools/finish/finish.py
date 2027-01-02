#!/usr/bin/env python3
"""Gives a model of the game a finished surface (plan 0040, R1 to R5).

    python tools/finish/finish.py                 # the models whose source, recipe, or tool changed
    python tools/finish/finish.py cub_50 --force  # one model again
    python tools/finish/finish.py --check         # compares the hashes only (CI): it does not bake

data/look/finish.json has the recipes and the models. For each model the tool takes the heavy model
(heavy.py), puts its materials on pictures with Cycles (recipes.py, bake.py), makes the two forms of
the game with fewer triangles, and puts the pictures on them (forms.py). The fine shape of the heavy model goes into the relief.

The files of assets/finished/:
- ID.near.glb: the form for the nearest vehicles, one mesh. TEXCOORD_1 has the number of the part that moves a point, and the
  number of the thing that the point is in when it does not always show (the two roofs of a xích lô). Its pictures: ID.near.color.png (the alpha says how much of a place has the paint of
  the vehicle), ID.near.shine.png (red: the shade of the corners, green: rough, blue: metal), and ID.near.normal.png.
- ID.low.glb (the meshes "body" and, with the second thing, "body_open") and ID.low.png: the form for the vehicles that are farther away, with one small picture. The metal and the roughness
  of each surface are after the point of the two numbers of TEXCOORD_1.
- finished.json: the facts for the game (the parts that turn, the seat), and the hash of each source and file.

The third form, the card of a far vehicle, comes from these files too: tools/world/impostors.py and
tools/world/wide_level.py make it.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import struct
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))

import heavy  # noqa: E402
from heavy import ll  # noqa: E402

CONFIG = heavy.ROOT / "data" / "look" / "finish.json"
OUT = heavy.ROOT / "assets" / "finished"
MANIFEST = OUT / "finished.json"
VERSION = 1
TOOLS = ["recipes.py", "bake.py", "heavy.py", "forms.py", "finish.py"]
#: What a part does in the shader (shaders/finished.gdshaderinc).
KINDS = {"still": 0, "wheel": 1, "crank": 2, "steer": 3, "stand": 4}
#: Where a rider sits: the seat is under this point (x, z), as in TrafficView.SEAT_POINT.
SEAT_POINT = (0.0, -0.33)


def srgb(linear: np.ndarray) -> np.ndarray:
    c = np.clip(linear, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def save(path: Path, picture: np.ndarray) -> None:
    Image.fromarray(np.round(np.clip(picture, 0.0, 1.0) * 255.0).astype(np.uint8)).save(path, "PNG", optimize=True)


def smaller(picture: np.ndarray, times: int) -> np.ndarray:
    """The mean of each square of "times" pixels."""
    n = len(picture) // times
    return picture.reshape(n, times, n, times, -1).mean((1, 3))


# --- the files ---------------------------------------------------------------------------------

def parts_table(rules: dict, frames: dict, document_axes: dict) -> tuple[list[dict], dict[str, int]]:
    """The parts that turn: {"kind", "at", "axis"} in the axes of the model, and the number of each node. Part 0 stands still."""
    table = [{"node": "", "kind": 0, "at": [0.0, 0.0, 0.0], "axis": [1.0, 0.0, 0.0], "with": 0}]
    number: dict[str, int] = {}
    for node, kind in rules.get("moves", {}).items():
        axis = np.array([1.0, 0.0, 0.0])
        if kind in ("steer", "stand"):
            axis = frames[node][:3, :3] @ np.array(document_axes.get(node, [1.0, 0.0, 0.0]))
        number[node] = len(table)
        table.append({"node": node, "kind": KINDS[kind], "at": np.round(frames[node][:3, 3], 5).tolist(), "axis": np.round(axis / np.linalg.norm(axis), 5).tolist(), "with": 0})
    # The front wheel turns with the fork too.
    steer = rules.get("steer")
    if steer:
        table[number[steer[1]]]["with"] = number[steer[0]]
    return table, number


def glb(meshes: dict[str, list[dict]], frames: dict, number: dict[str, int], apart: list[str]) -> bytes:
    """A GLB with a node for each mesh. TEXCOORD_1 has the number of the part that moves a point, and 0 or the number of its
    thing in "apart"; the values "marks" of a piece come after the point of these numbers."""
    blob = bytearray()
    views, accessors, out = [], [], []

    def add(data: np.ndarray, kind: str, width: str, target: int, limits=False) -> int:
        while len(blob) % 4:
            blob.append(0)
        raw = data.astype(kind).tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target})
        blob.extend(raw)
        entry = {"bufferView": len(views) - 1, "componentType": {"<f4": 5126, "<u2": 5123}[kind], "count": len(data), "type": width}
        if limits:
            entry["min"], entry["max"] = data.astype("<f4").min(0).tolist(), data.astype("<f4").max(0).tolist()
        accessors.append(entry)
        return len(accessors) - 1

    for name, pieces in meshes.items():
        rows = []
        for piece in pieces:
            node = piece["node"]
            turn = frames[node][:3, :3]
            points = ll.moved(piece["corners"].reshape(-1, 3), frames[node])
            tangents = piece["tangents"].reshape(-1, 4)
            strip = "sides" in piece
            mark = np.array([number.get(node, 0), apart.index(node) + 1 if node in apart else 0], dtype=float) + np.round(np.array(piece.get("marks", (0.0, 0.5 if strip else 0.0))) * 0.9, 3)
            mark = np.tile(mark, (len(points), 1))
            if strip:
                # One side of a strip has the first number below 0, and the other side has the second one below 0.
                side = piece["sides"].reshape(-1) > 0.0
                mark[side, 0] *= -1.0
                mark[~side, 1] *= -1.0
            rows.append(np.concatenate([np.round(points, 5), np.round(piece["normals"].reshape(-1, 3) @ turn.T, 3), np.round(tangents[:, :3] @ turn.T, 2),
                                        tangents[:, 3:], np.round(piece["uv"].reshape(-1, 2), 5), mark], axis=1))
        points, index = np.unique(np.concatenate(rows) + 0.0, axis=0, return_inverse=True)
        if len(points) > 65535:
            raise SystemExit(f"{name}: too many points for a mesh ({len(points)}).")
        unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=1), 1e-9)[:, None]
        attributes = {"POSITION": add(points[:, 0:3], "<f4", "VEC3", 34962, True), "NORMAL": add(unit(points[:, 3:6]), "<f4", "VEC3", 34962),
                      "TANGENT": add(np.concatenate([unit(points[:, 6:9]), points[:, 9:10]], axis=1), "<f4", "VEC4", 34962),
                      "TEXCOORD_0": add(points[:, 10:12], "<f4", "VEC2", 34962), "TEXCOORD_1": add(points[:, 12:14], "<f4", "VEC2", 34962)}
        out.append({"name": name, "primitives": [{"attributes": attributes, "indices": add(index.reshape(-1, 1), "<u2", "SCALAR", 34963)}]})
    while len(blob) % 4:
        blob.append(0)
    return ll.glb_bytes({"asset": {"version": "2.0", "generator": "tools/finish/finish.py"}, "scene": 0, "scenes": [{"name": "Scene", "nodes": list(range(len(out)))}],
                         "nodes": [{"name": m["name"], "mesh": i} for i, m in enumerate(out)], "meshes": out, "accessors": accessors, "bufferViews": views,
                         "buffers": [{"byteLength": len(blob)}]}, bytes(blob))


def seat_top(pieces: list[dict], frames: dict) -> float:
    """The highest point of the seat under a rider."""
    top = 0.0
    for piece in pieces:
        if piece["role"] not in ("seat", "saddle"):
            continue
        for a, b, c in ll.moved(piece["corners"].reshape(-1, 3), frames[piece["node"]]).reshape(-1, 3, 3):
            x, z = SEAT_POINT
            under = (b[0] - a[0]) * (c[2] - a[2]) - (c[0] - a[0]) * (b[2] - a[2])
            if abs(under) < 1e-12:
                continue
            v = ((x - a[0]) * (c[2] - a[2]) - (c[0] - a[0]) * (z - a[2])) / under
            w = ((b[0] - a[0]) * (z - a[2]) - (x - a[0]) * (b[2] - a[2])) / under
            if v >= 0 and w >= 0 and v + w <= 1:
                top = max(top, float(a[1] + v * (b[1] - a[1]) + w * (c[1] - a[1])))
    return round(top, 4)


def lamps_of(parts: list, frames: dict, looks: dict) -> list[dict]:
    """The middle of each lamp, its way to the outside, and its radius (m): a play test looks at the lamps there."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components

    out = []
    for part in parts:
        if looks[part.material].get("form") not in ("headlight", "lens"):
            continue
        points = np.round(ll.moved(part.points, frames[part.node]), 5)
        _, same = np.unique(points, axis=0, return_inverse=True)
        faces = same.reshape(-1)[part.faces]
        pairs = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]]])
        _, piece = connected_components(coo_matrix((np.ones(len(pairs)), (pairs[:, 0], pairs[:, 1])), shape=(faces.max() + 1,) * 2), directed=False)
        for one in np.unique(piece[faces[:, 0]]):
            corners = points[part.faces[piece[faces[:, 0]] == one]]
            area = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
            size = np.linalg.norm(area, axis=1)
            middle = (corners.mean(1) * size[:, None]).sum(0) / size.sum()
            out.append({"at": np.round(middle, 3).tolist(), "out": np.round(area.sum(0) / max(np.linalg.norm(area.sum(0)), 1e-9), 2).tolist(),
                        "radius": round(float(np.linalg.norm(corners.reshape(-1, 3) - middle, axis=1).max()), 3), "look": part.material})
    return out


def make(model_id: str, config: dict, out: Path, keep: Path | None = None, only: str = "") -> dict:
    import bake
    import forms
    rules = config["models"][model_id]
    start = time.time()
    note = lambda text: print(f"{model_id}: {text} ({time.time() - start:.0f} s)", flush=True)
    parts, frames = heavy.load(rules)
    pieces = heavy.pieces(parts, frames, rules["wheels"])
    for part, piece in zip(parts, pieces):
        if part.node in rules.get("apart", [])[1:]:
            # It is never there at the same time as the first one: it makes no shade on the others.
            piece["corners"] = piece["corners"] + np.array([20.0, 0.0, 0.0])
    note(f"the heavy model has {sum(len(p.faces) for p in parts)} triangles")
    kept = keep / f"{model_id}.bake.npz" if keep else None
    digest = key_of(model_id, config, ["recipes.py", "bake.py", "heavy.py"], True) + " 1"
    if kept and kept.exists() and str(np.load(kept)["digest"]) == digest:
        baked = {k: v for k, v in np.load(kept).items() if k != "digest"}
        note("the pictures of the last run")
    else:
        baked = bake.bake(pieces, rules["looks"], config["recipes"], int(config["picture"]["bake"]), config["samples"])
        if kept:
            np.savez(kept, digest=np.array(digest), **baked)
        note("the pictures of the heavy model")
    sources, at, groups = {}, 0, {}
    for part, piece in zip(parts, pieces):
        n = len(part.faces)
        groups.setdefault((part.node, part.material), []).append((part.points[part.faces], part.corner_normals, baked["uv"][at:at + n]))
        at += n
    for key, rows in groups.items():
        sources[key] = forms.Source(*(np.concatenate([r[k] for r in rows]) for k in range(3)), baked["shine"][..., 1:2])
    axes = {}
    if "glb" in rules:
        document, _ = ll.read_glb(heavy.ROOT / rules["glb"])
        axes = {n["name"]: n["extras"]["axis"] for n in document["nodes"] if "axis" in n.get("extras", {})}
    table, number = parts_table(rules, frames, axes)
    apart = rules.get("apart", [])
    facts: dict = {"parts": table, "things": apart}
    wheels = [row for row in table if row["kind"] == KINDS["wheel"]]
    every = np.concatenate([ll.moved(p.points, frames[p.node]) for p in parts if p.node not in apart[1:]])
    round_it = np.concatenate([ll.moved(p.points, frames[p.node]) for p in parts if p.node == wheels[0]["node"]]) - np.array(wheels[0]["at"])
    facts["radius"] = round(float(np.hypot(round_it[:, 1], round_it[:, 2]).max()), 4)
    facts["size"] = np.round([np.ptp(every[:, 0]), every[:, 1].max(), np.ptp(every[:, 2])], 3).tolist()
    facts["lamps"] = lamps_of(parts, frames, rules["looks"])
    files: dict[str, str] = {}
    for form in ("near", "low"):
        if only and form != only:
            continue
        some = forms.form_of(parts, frames, rules[form], rules["wheels"], apart)
        note(f"{form}: {sum(len(p['corners']) for p in some)} triangles")
        size = int(config["picture"][form])
        own = forms.unwrap(some, rules["wheels"], 1.5 / size)
        picture = forms.pictures(some, own, sources, baked, frames, size)
        note(f"{form}: its pictures ({100 * picture['used']:.0f} % used)")
        if form == "low":
            for role in {p["role"] for p in some}:
                same = [p for p in some if p["role"] == role]
                shine = np.concatenate([forms.sample(np.stack([picture["metal"], picture["rough"]], axis=2), p["uv"].mean(1)) for p in same])
                area = np.concatenate([np.linalg.norm(np.cross(p["corners"][:, 1] - p["corners"][:, 0], p["corners"][:, 2] - p["corners"][:, 0]), axis=1) for p in same])
                for p in same:
                    p["marks"] = tuple((shine * area[:, None]).sum(0) / max(area.sum(), 1e-9))
        for piece in some:
            if "sides" in piece:
                forms.on_the_middle(piece)
        meshes = {"body": some}
        if form == "low" and apart:
            # A vehicle far away has one of the two things: each form has the triangles that show.
            meshes = {name: [p for p in some if p["node"] not in apart or p["node"] == thing] for name, thing in zip(("body", "body_open"), apart)}
        (out / f"{model_id}.{form}.glb").write_bytes(glb(meshes, frames, number, apart))
        files[f"{model_id}.{form}.glb"] = "glb"
        color = np.concatenate([srgb(picture["color"]), picture["paint"][..., None]], axis=2)
        if form == "near":
            facts["seat_top"] = seat_top(some, frames)
            # A picture with losses has no color where its alpha is 0, and a surface with no paint has that alpha.
            color[..., 3] = np.maximum(color[..., 3], 2.0 / 255.0)
            save(out / f"{model_id}.near.color.png", color)
            # Plan 0040, section 6: at most 1.5 MB for each model. The shape and the shine are softer than the color.
            times = size // int(config["picture"]["near_shape"])
            relief = smaller(picture["relief"], times)
            relief /= np.maximum(np.linalg.norm(relief, axis=2), 1e-9)[..., None]
            save(out / f"{model_id}.near.shine.png", smaller(np.stack([picture["shade"], picture["rough"], picture["metal"]], axis=2), times))
            save(out / f"{model_id}.near.normal.png", relief * 0.5 + 0.5)
            files |= {f"{model_id}.near.{name}.png": name for name in ("color", "shine", "normal")}
        else:
            # The small picture has the shade of the corners in its color: the far form has no other picture.
            shade = (1.0 - LOW_SHADE * (1.0 - picture["shade"]))[..., None]
            save(out / f"{model_id}.low.png", np.concatenate([srgb(picture["color"] * shade), picture["paint"][..., None]], axis=2))
            files[f"{model_id}.low.png"] = "color"
        facts[form] = {"triangles": max(sum(len(p["corners"]) for p in m) for m in meshes.values()), "picture": size}
    for name, kind in files.items():
        write_import(out / name, kind, ".near." in name)
    facts["files"] = {name: hashlib.sha256((out / name).read_bytes()).hexdigest() for name in files}
    facts["key"] = key_of(model_id, config)
    note("done: " + ", ".join(f"{name} {(out / name).stat().st_size // 1024} KB" for name in files))
    return facts


#: How much of the shade of the corners is in the color of the low form.
LOW_SHADE = 0.55


def write_import(path: Path, kind: str, near: bool = False) -> None:
    import fetch
    if kind == "glb":
        fetch.write_import(path)
        return
    params = {**fetch.PICTURE_PARAMS, "compress/normal_map": "1" if kind == "normal" else "2", "process/fix_alpha_border": "false", "process/premult_alpha": "false"}
    if near and kind == "color":
        # The color has the fine marks of the surface. A picture of 1 MB in the pack would be too large (plan 0040, section 6).
        params |= {"compress/mode": "1", "compress/lossy_quality": "0.8"}
    elif near:
        params |= {"compress/rdo_quality_loss": "6.0"}
    fetch._write_import(path, params, ['importer="texture"', 'type="CompressedTexture2D"'])


# --- the run --------------------------------------------------------------------------------------

def key_of(model_id: str, config: dict, tools: list[str] | None = None, heavy_only: bool = False) -> str:
    """The hash of all that the files of a model come from."""
    rules = config["models"][model_id]
    if heavy_only:
        rules = {k: v for k, v in rules.items() if k not in ("near", "low", "moves", "steer")}
    used = sorted({look["recipe"] for look in rules["looks"].values()})
    picture = {"bake": config["picture"]["bake"]} if heavy_only else config["picture"]
    digest = hashlib.sha256(json.dumps([VERSION, rules, [config["recipes"][r] for r in used], picture, config["samples"]], sort_keys=True).encode("utf-8"))
    for path in [Path(__file__).resolve().parent / t for t in tools or TOOLS] + heavy.sources(rules) + ([] if heavy_only else [heavy.ROOT / "tools" / "world" / "low_level.py"]):
        digest.update(path.read_bytes())
    return digest.hexdigest()


def problems_of(config: dict, manifest: dict) -> list[str]:
    out = []
    for model_id in config["models"]:
        entry = manifest["models"].get(model_id)
        if entry is None or entry["key"] != key_of(model_id, config):
            out.append(f"{model_id}: its source, its recipe, or the tool changed: run tools/finish/finish.py {model_id}")
            continue
        for name, digest in entry["files"].items():
            if not (OUT / name).exists() or hashlib.sha256((OUT / name).read_bytes()).hexdigest() != digest:
                out.append(f"{name}: not the file that finish.py made")
    return out


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("ids", nargs="*")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--out", type=Path, default=OUT, help="another folder for the files (a test of the same result)")
    parser.add_argument("--draft", action="store_true", help="a fast look: small pictures with few samples (only with --out)")
    parser.add_argument("--form", default="", choices=["", "near", "low"], help="only one of the forms (only with --out)")
    parser.add_argument("--keep", type=Path, help="a folder that keeps the pictures of the heavy model between two runs")
    args = parser.parse_args(argv)
    config = json.loads(CONFIG.read_text(encoding="utf-8"))
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.exists() else {"models": {}}
    if args.check:
        problems = problems_of(config, manifest)
        for problem in problems:
            print(problem, file=sys.stderr)
        if not problems:
            print(f"The files of {len(config['models'])} finished models have the right sources.")
        return 1 if problems else 0
    if args.out == OUT and (args.draft or args.form):
        parser.error("--draft and --form need --out: a draft is not a file of the game")
    if args.draft:
        config["picture"]["bake"] //= 2
        config["samples"] = {k: max(4, v // 4) for k, v in config["samples"].items()}
    args.out.mkdir(parents=True, exist_ok=True)
    for model_id in config["models"]:
        if (args.ids and model_id not in args.ids) or (not args.force and args.out == OUT and manifest["models"].get(model_id, {}).get("key") == key_of(model_id, config)):
            continue
        manifest["models"][model_id] = make(model_id, config, args.out, args.keep, args.form)
    manifest = {"note": "The finished models (plan 0040): tools/finish/finish.py makes this file and the files of this folder.",
                "models": {m: manifest["models"][m] for m in config["models"] if m in manifest["models"]}}
    (args.out / MANIFEST.name).write_text(json.dumps(manifest, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

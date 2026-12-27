#!/usr/bin/env python3
"""Gets the files of the orders of World to assets/world/ (plan 0023, R2, R3).

    python tools/world/fetch.py --source=checkout --world=PATH   # the files that are not there
    python tools/world/fetch.py --source=factory
    python tools/world/fetch.py --check                          # no network: the files agree with the lock
    python tools/world/fetch.py --update --source=factory        # all files again, from the newest World

The sources:

- factory: POST /orders on https://world.mkfifo.com, then /o/HASH.*.
  The factory has the newest World (/version.json). Without --update, its
  commit must be the commit of the lock.
- checkout: a clone of World at the commit of the lock. A catalog order
  with no colors, no joints, and no targets is a copy of priv/models, with
  no build. Another order needs `mix world.order` in the clone: give the
  command with --mix (CI only, because the workspace cannot get the
  packages of Hex).

The lock (data/world/lock.json) has the commit of World and, for each id,
the hash of the order and the SHA-256 of each file.

A set of orders.json (plan 0033, D3: the people, with one atlas) comes from
a clone with `mix world.set` (World plan 0022, D1; CI only), after its
members. The level files of each member are then the files of the set, and
refer to the pictures of the atlas (SET.LEVEL.MAP.png) and to the photos of
the set (SET.photo.SHA.EXT, World plan 0022, D3), which the lock has under
"sets".
"""

from __future__ import annotations

import argparse
import http.client
import json
import re
import shlex
import subprocess
import sys
import tempfile
import time
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import worldfiles as wf  # noqa: E402

FACTORY = "https://world.mkfifo.com"
## The files of World on GitHub, by commit (the version of the app, for a receipt that fetch.py makes).
WORLD_RAW = "https://raw.githubusercontent.com/sntran/World"
LEVEL_FILES = {"near": "glb", "mid": "mid.glb", "far": "far.glb"}
## The answer of `mix world.set` (the answer of POST /sets): DIR/HASH.json.
SET_ANSWER = re.compile(r"\A[0-9a-f]{32}\.json\Z")


class FetchError(Exception):
    pass


# --- The factory -------------------------------------------------------------------


def _http(url: str, body: bytes | None = None, timeout: float = 600.0, tries: int = 3) -> bytes:
    # The builder of the factory can stop for a moment (503), and the factory
    # can close a connection in the middle of a file: try again.
    for attempt in range(tries):
        try:
            return _http_once(url, body, timeout)
        except FetchError as error:
            if "HTTP 503" not in str(error) or attempt == tries - 1:
                raise
        except (ConnectionError, TimeoutError, http.client.HTTPException) as error:
            if attempt == tries - 1:
                raise FetchError(f"{url}: {error}") from error
        time.sleep(5.0 * (attempt + 1))
    raise FetchError(f"{url}: no answer")


def _http_once(url: str, body: bytes | None, timeout: float) -> bytes:
    headers = {"User-Agent": "vung-tau-fetch/1", "Accept": "*/*"}
    if body is not None:
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(url, data=body, headers=headers, method="POST" if body is not None else "GET")
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:
            return response.read()
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", "replace")[:2000]
        raise FetchError(f"{url}: HTTP {error.code}: {detail}") from error
    except urllib.error.URLError as error:
        raise FetchError(f"{url}: {error.reason}") from error


def factory_commit(base: str = FACTORY) -> str:
    data = json.loads(_http(f"{base}/version.json", timeout=30.0))
    commit = data.get("commit") or data.get("version")
    if not commit:
        raise FetchError(f"{base}/version.json has no commit: {data}")
    return str(commit)


def _refused_for_memory(error: FetchError) -> bool:
    """HTTP 422 of the guard of the memory of the factory (World #76, 2026-11-22)."""
    return "HTTP 422" in str(error) and "memory" in str(error)


def factory_files(model: dict, base: str = FACTORY, refused: list | None = None) -> dict[str, bytes]:
    """The files of an order from the factory, by their names in assets/world/.
    refused: when given, a file that the factory refuses for memory (HTTP 422)
    goes in it as (id, name, message), and the other files come (the test of
    R4, report 0009, D-0009-25); any other error is an error."""
    placed = json.loads(_http(f"{base}/orders", json.dumps(model["order"]).encode("utf-8")))
    hash_ = placed["hash"]
    files: dict[str, bytes] = {}

    def get(name: str, url: str) -> None:
        try:
            files[name] = _http(url)
        except FetchError as error:
            if refused is None or not _refused_for_memory(error):
                raise
            refused.append((model["id"], name, str(error)))
    for level, suffix in wf.LEVEL_SUFFIX.items():
        if level in model["levels"]:
            get(model["id"] + suffix, f"{base}/o/{hash_}.{LEVEL_FILES[level]}")
    get(model["id"] + ".parts.json", f"{base}/o/{hash_}.parts.json")
    try:
        files[model["id"] + ".receipt.json"] = _http(f"{base}/o/{hash_}.receipt.json")
    except FetchError as error:
        if refused is not None and _refused_for_memory(error):
            refused.append((model["id"], model["id"] + ".receipt.json", str(error)))
            return files
        if "near" in model["levels"] or "HTTP 503" not in str(error):
            raise
        # The factory makes the receipt from the near level. The near level of a
        # person can need more memory than the factory has (World 8fbf36c, on
        # 2026-11-16: "the order needs more memory than the edge has"). The game
        # does not use the near level of such a model, so the receipt comes from
        # the first level that it uses: the same keys, the values of that level.
        level = next(name for name in ("mid", "far") if name in model["levels"])
        full = placed["order"]
        if wf.order_hash(full) != hash_:
            raise FetchError(f"{model['id']}: the hash of the full order is not {hash_}") from error
        glb = files[model["id"] + wf.LEVEL_SUFFIX[level]]
        version = factory_world_version(factory_commit(base))
        files[model["id"] + ".receipt.json"] = wf.receipt(full, glb, version, level).encode("utf-8")
        print(f"{model['id']}: the factory has no receipt ({error}); the receipt is from the {level} level.", flush=True)
    return files


def factory_world_version(commit: str) -> str:
    """The version of the app of World at a commit (mix.exs on GitHub)."""
    text = _http(f"{WORLD_RAW}/{commit}/mix.exs", timeout=60.0).decode("utf-8")
    match = re.search(r'version:\s*"([^"]+)"', text)
    if not match:
        raise FetchError(f"no version in mix.exs of World at {commit}")
    return match.group(1)


# --- A clone of World ----------------------------------------------------------------


def clone_commit(clone: Path) -> str:
    result = subprocess.run(["git", "-C", str(clone), "rev-parse", "HEAD"], capture_output=True, text=True)
    if result.returncode != 0:
        raise FetchError(f"{clone} is not a clone of World: {result.stderr.strip()}")
    return result.stdout.strip()


def checkout_files(model: dict, clone: Path, mix: str | None) -> dict[str, bytes]:
    """The files of an order from a clone of World, by their names in assets/world/."""
    order = model["order"]
    files: dict[str, bytes] = {}
    if wf.is_catalog_copy(order):
        name = order["options"]["name"]
        source = clone / "priv" / "models"
        for level, suffix in wf.LEVEL_SUFFIX.items():
            path = source / (name + suffix)
            if not path.exists():
                raise FetchError(f"{model['id']}: {path} is not in the clone: is {name} a model of the catalog?")
            if level in model["levels"]:
                files[model["id"] + suffix] = path.read_bytes()
        files[model["id"] + ".parts.json"] = (source / (name + ".parts.json")).read_bytes()
        full = wf.full_order(order)
        # The receipt has the values of the near level, also for a model with no near level.
        near = (source / (name + ".glb")).read_bytes()
        files[model["id"] + ".receipt.json"] = wf.receipt(full, near, wf.world_version(clone)).encode("utf-8")
        return files
    if not mix:
        raise FetchError(
            f"{model['id']}: the order is not a model of the catalog with no colors, joints, or targets. "
            "It needs `mix world.order` (give --mix=COMMAND, in CI only)."
        )
    with tempfile.TemporaryDirectory() as tmp:
        order_path = Path(tmp) / "order.json"
        order_path.write_text(json.dumps(order), encoding="utf-8")
        out = Path(tmp) / "out"
        command = shlex.split(mix) + ["world.order", str(order_path), "--dir", str(out)]
        result = subprocess.run(command, cwd=clone, capture_output=True, text=True)
        if result.returncode != 0:
            raise FetchError(f"{model['id']}: {' '.join(command)} failed:\n{result.stdout}\n{result.stderr}")
        receipts = list(out.glob("*.receipt.json"))
        if len(receipts) != 1:
            raise FetchError(f"{model['id']}: mix world.order wrote {len(receipts)} receipts")
        hash_ = receipts[0].name.split(".")[0]
        for level, suffix in wf.LEVEL_SUFFIX.items():
            if level in model["levels"]:
                files[model["id"] + suffix] = (out / (hash_ + suffix)).read_bytes()
        files[model["id"] + ".parts.json"] = (out / f"{hash_}.parts.json").read_bytes()
        files[model["id"] + ".receipt.json"] = receipts[0].read_bytes()
    return files


def set_files(entry: dict, members: list[dict], clone: Path, mix: str | None) -> tuple[str, dict[str, bytes]]:
    """The hash of a set of orders.json and its files from a clone of World (`mix world.set`, World plan
    0022, D1), by their names in assets/world/: the level files of each member, the pictures of the
    atlas, and the photos of the set."""
    if not mix:
        raise FetchError(f"{entry['id']}: a set needs `mix world.set` (give --mix=COMMAND, in CI only).")
    with tempfile.TemporaryDirectory() as tmp:
        set_path = Path(tmp) / "set.json"
        set_path.write_text(json.dumps({"orders": [m["order"] for m in members], "atlas": True}), encoding="utf-8")
        out = Path(tmp) / "out"
        out.mkdir()
        command = shlex.split(mix) + ["world.set", str(set_path), str(out)] + list(entry["levels"])
        result = subprocess.run(command, cwd=clone, capture_output=True, text=True)
        if result.returncode != 0:
            raise FetchError(f"{entry['id']}: {' '.join(command)} failed:\n{result.stdout}\n{result.stderr}")
        return set_out(entry, members, out)


def set_out(entry: dict, members: list[dict], out: Path) -> tuple[str, dict[str, bytes]]:
    """The hash and the files of a set in the folder of `mix world.set` (the names of /s/ of World:
    HASH/I.LEVEL.glb, HASH.LEVEL.MAP.png, HASH.photo.SHA.EXT, and HASH.json), by their names in
    assets/world/ (worldfiles.set_variant_glb())."""
    answers = [path for path in out.iterdir() if SET_ANSWER.match(path.name)]
    if len(answers) != 1:
        raise FetchError(f"{entry['id']}: mix world.set wrote {len(answers)} answers (HASH.json)")
    hash_ = answers[0].name.split(".")[0]
    answer = json.loads(answers[0].read_text(encoding="utf-8"))
    if answer.get("set") != hash_ or answer.get("atlas") is not True or len(answer.get("variants", [])) != len(members):
        raise FetchError(f"{entry['id']}: the answer of mix world.set is not a set of {len(members)} with an atlas")
    files: dict[str, bytes] = {}
    for path in sorted(out.iterdir()):
        photo = wf.set_photo(path.name)
        if photo is None or photo[0] != hash_:
            continue
        data = path.read_bytes()
        if wf.sha256(data) != photo[1]:
            raise FetchError(f"{entry['id']}: {path.name} does not have the SHA-256 of its name")
        try:
            files[wf.set_photo_name(entry["id"], photo[1], photo[2])] = data
        except ValueError as error:
            raise FetchError(f"{entry['id']}: {path.name}: {error}") from error
    for level in entry["levels"]:
        suffix = "" if level == "near" else f".{level}"
        for i, member in enumerate(members):
            glb = out / hash_ / f"{i}{suffix}.glb"
            if not glb.exists():
                raise FetchError(f"{entry['id']}: mix world.set wrote no {hash_}/{glb.name} for {member['id']}")
            try:
                files[member["id"] + wf.LEVEL_SUFFIX[level]] = wf.set_variant_glb(glb.read_bytes(), hash_, entry["id"])
            except ValueError as error:
                raise FetchError(f"{entry['id']}: {member['id']} at {level}: {error}") from error
        for map_name in wf.SET_MAPS:
            picture = out / f"{hash_}{suffix}.{map_name}.png"
            if picture.exists():
                files[wf.set_picture_name(entry["id"], level, map_name)] = picture.read_bytes()
    for name, data in files.items():
        if name.endswith(".glb"):
            missing = [uri for uri in wf.set_pictures(data) if uri not in files]
            if missing:
                raise FetchError(f"{entry['id']}: {name} refers to {missing}, which mix world.set did not write")
    return hash_, files


# --- The run -------------------------------------------------------------------------


## The import settings of each GLB of World (R5): World gives the levels, so
## Godot makes no LODs and no shadow meshes. The node names stay (the joints
## of World are nodes, and a name such as "front_wheel" must not become a
## VehicleWheel3D), and the animations import (the routines of people).
IMPORT_PARAMS = {
    "meshes/generate_lods": "false",
    "meshes/create_shadow_meshes": "false",
    # Plan 0033, R1: World gives the tangents of each mesh with a normal map,
    # and a level with no maps has no UVs: Godot cannot make tangents for it
    # (an error for each mesh in the import).
    "meshes/ensure_tangents": "false",
    "nodes/use_name_suffixes": "false",
    "animation/import": "true",
    # The textures of people stay in the imported scene: an extracted picture
    # is a file of Godot in assets/world/, not a file of World.
    "gltf/embedded_image_handling": "3",
}


def import_params(model: dict, in_set: bool = False) -> dict[str, str]:
    """The import settings of the GLBs of a model. Plan 0031, D13: the pictures
    of a person stay compressed in its scenes (Basis Universal): with no
    compression the scenes of the people were three times their files, and
    their pictures took 263 MB of the memory of the textures (docs/web/load.md).
    Plan 0033, R3: a member of a set has no picture in its GLB (plan 0035, D3):
    it refers to the files of the set, which import as Basis Universal
    (PICTURE_PARAMS). Godot 4.7 with form 2 makes a copy of each of those
    files in each scene, so a member imports with form 3."""
    params = dict(IMPORT_PARAMS)
    # Plan 0037, R16: the traffic uses the pictures of the vehicles as they are in the scene.
    compressed = model.get("order", {}).get("blueprint") == "person" or model.get("pictures") == "compressed"
    if compressed and not in_set:
        params["gltf/embedded_image_handling"] = "2"
    return params


## Plan 0033, D3: the pictures of a set import compressed (Basis Universal,
## as the pictures of a person in its scenes, plan 0031, D13), with mipmaps:
## each GLB of a member refers to them, and Godot loads each one time.
PICTURE_PARAMS = {
    "compress/mode": "4",
    "compress/high_quality": "false",
    "mipmaps/generate": "true",
    "detect_3d/compress_to": "0",
}


def write_picture_import(path: Path) -> None:
    """Writes or corrects the .import file of a picture of a set (PICTURE_PARAMS; a normal map is one)."""
    params = dict(PICTURE_PARAMS)
    params["compress/normal_map"] = "1" if ".normal." in path.name else "2"
    _write_import(path, params, ['importer="texture"', 'type="CompressedTexture2D"'])


def write_import(path: Path, params: dict[str, str] | None = None) -> None:
    """Writes or corrects the .import file of a GLB with its params (IMPORT_PARAMS by default)."""
    _write_import(path, IMPORT_PARAMS if params is None else params, ['importer="scene"', "importer_version=1"])


def _write_import(path: Path, params: dict[str, str], head: list[str]) -> None:
    import_path = path.with_name(path.name + ".import")
    if not import_path.exists():
        lines = ["[remap]", ""] + head + ["", "[params]", ""]
        lines += [f"{key}={value}" for key, value in params.items()]
        import_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
        return
    text = import_path.read_text(encoding="utf-8")
    for key, value in params.items():
        if f"\n{key}=" in text:
            text = re.sub(rf"(?m)^{re.escape(key)}=.*$", f"{key}={value}", text)
        else:
            text = text.replace("[params]\n", f"[params]\n\n{key}={value}\n", 1)
    import_path.write_text(text, encoding="utf-8")


def _needs(model: dict, entry: dict | None, assets: Path) -> bool:
    if entry is None:
        return True
    names = wf.file_names(model)
    if sorted(entry.get("files", {})) != sorted(names):
        return True
    for name in names:
        path = assets / name
        if not path.exists() or wf.sha256(path.read_bytes()) != entry["files"][name]:
            return True
    receipt = json.loads((assets / f"{model['id']}.receipt.json").read_text(encoding="utf-8"))
    return not wf.agrees(model["order"], receipt.get("order", {}))


def run(args: argparse.Namespace) -> int:
    models = wf.load_orders(Path(args.orders))
    lock = wf.load_lock(Path(args.lock))
    assets = Path(args.assets)
    if args.only:
        chosen = [m for m in models if m["id"] in args.only]
        missing = set(args.only) - {m["id"] for m in chosen}
        if missing:
            raise FetchError(f"no model {sorted(missing)} in orders.json")
    else:
        chosen = models
    # A model with "maker" is made by a tool of this game (tools/bikes/build.py),
    # not by World: --check checks its files, but this tool does not get them.
    chosen = [m for m in chosen if not m.get("maker")]

    sets = wf.load_sets(Path(args.orders))
    if args.check:
        problems = wf.check(models, lock, assets, sets)
        for problem in problems:
            print(f"ERROR: {problem}")
        if problems:
            print("Run tools/world/fetch.py to get the files again.")
            return 1
        print(f"The {len(models)} models of World agree with the lock (commit {lock['world']['commit']}).")
        return 0

    get_set = None
    if args.source == "factory":
        commit = factory_commit(args.factory)
        get = lambda m: factory_files(m, args.factory)  # noqa: E731
    elif args.source == "checkout":
        if not args.world:
            raise FetchError("--source=checkout needs --world=PATH, a clone of World")
        clone = Path(args.world).resolve()
        commit = clone_commit(clone)
        get = lambda m: checkout_files(m, clone, args.mix)  # noqa: E731
        get_set = lambda e, ms: set_files(e, ms, clone, args.mix)  # noqa: E731
    else:
        raise FetchError("give --source=factory or --source=checkout")

    locked = lock.get("world", {}).get("commit")
    if args.update or not locked:
        lock["world"] = {"commit": commit, "repository": "https://github.com/sntran/World"}
        if locked and locked != commit:
            print(f"World: {locked} to {commit}.")
    elif locked != commit:
        raise FetchError(
            f"the {args.source} has World {commit}, but the lock has {locked}. "
            "Use a clone at the commit of the lock, or --update."
        )

    assets.mkdir(parents=True, exist_ok=True)
    count = 0
    failed: list[str] = []
    for model in chosen:
        if not args.update and not _needs(model, lock["models"].get(model["id"]), assets):
            continue
        try:
            files = get(model)
        except FetchError as error:
            # Report 0026, Q25: one order that World cannot build (World e8754d6
            # stopped at the round bush) stopped the job, and the 30 models that
            # it built before were lost. With --keep-going the others go on.
            if not getattr(args, "keep_going", False):
                raise
            print(f"ERROR: {model['id']}: {error}", flush=True)
            failed.append(model["id"])
            continue
        receipt = json.loads(files[model["id"] + ".receipt.json"])
        for name, data in files.items():
            (assets / name).write_bytes(data)
            if name.endswith(".glb"):
                write_import(assets / name, import_params(model))
        lock["models"][model["id"]] = {
            "hash": receipt["hash"],
            "files": {name: wf.sha256(data) for name, data in sorted(files.items())},
        }
        count += 1
        print(f"{model['id']}: {receipt['hash']}", flush=True)
        # The lock after each model: a stop of the factory keeps the models before it.
        wf.write_lock(lock, Path(args.lock))
    for model_id in list(lock["models"]):
        if model_id not in {m["id"] for m in models}:
            del lock["models"][model_id]
    sets_built = _run_sets(args, sets, models, lock, assets, get_set, failed)
    wf.write_lock(lock, Path(args.lock))
    print(f"Got the files of {count} models and {sets_built} sets from World {commit}.")
    if failed:
        print(f"ERROR: {len(failed)} models did not build: {', '.join(failed)}")
        return 1
    return 0


def _set_needs(entry: dict, lock: dict, assets: Path) -> bool:
    """A set of orders.json needs a build: it is not in the lock, its members or their hashes are not the
    ones of the lock, a picture does not agree, or a level file of a member does not refer to its pictures."""
    got = lock.get("sets", {}).get(entry["id"])
    if got is None or got.get("members") != entry["members"]:
        return True
    if got.get("hash") != wf.set_hash([lock["models"][m]["hash"] for m in entry["members"]]):
        return True
    for name, digest in got.get("files", {}).items():
        path = assets / name
        if not path.exists() or wf.sha256(path.read_bytes()) != digest:
            return True
    for member in entry["members"]:
        for level in entry["levels"]:
            path = assets / (member + wf.LEVEL_SUFFIX[level])
            if not path.exists():
                return True
            data = path.read_bytes()
            if not set(wf.set_pictures(data)) <= set(got.get("files", {})) or wf.has_photo(data):
                return True
    return False


def _run_sets(args: argparse.Namespace, sets: list[dict], models: list[dict], lock: dict, assets: Path,
              get_set, failed: list[str]) -> int:
    """Builds each set that needs it (_set_needs()), after its members. Gives the count of the sets built."""
    by_id = {m["id"]: m for m in models}
    built = 0
    for entry in sets:
        if args.only and not set(entry["members"]) & set(args.only):
            continue
        missing = [m for m in entry["members"] if m not in lock["models"] or m in failed]
        if missing:
            print(f"ERROR: {entry['id']}: the members {missing} did not build", flush=True)
            failed.append(entry["id"])
            continue
        if not args.update and not _set_needs(entry, lock, assets):
            continue
        if get_set is None:
            raise FetchError(f"{entry['id']}: a set needs --source=checkout with --mix (CI only)")
        expected = wf.set_hash([lock["models"][m]["hash"] for m in entry["members"]])
        try:
            hash_, files = get_set(entry, [by_id[m] for m in entry["members"]])
            if hash_ != expected:
                raise FetchError(f"{entry['id']}: World gave the set {hash_}, and its members give {expected}")
        except FetchError as error:
            if not getattr(args, "keep_going", False):
                raise
            print(f"ERROR: {entry['id']}: {error}", flush=True)
            failed.append(entry["id"])
            continue
        pictures: dict[str, str] = {}
        for name, data in files.items():
            path = assets / name
            path.write_bytes(data)
            if name.endswith(".glb"):
                member = name.split(".")[0]
                write_import(path, import_params(by_id[member], in_set=True))
                lock["models"][member]["files"][name] = wf.sha256(data)
            else:
                write_picture_import(path)
                pictures[name] = wf.sha256(data)
        old = lock.setdefault("sets", {}).get(entry["id"], {})
        for name in set(old.get("files", {})) - set(pictures):
            (assets / name).unlink(missing_ok=True)
            (assets / (name + ".import")).unlink(missing_ok=True)
        lock["sets"][entry["id"]] = {"hash": hash_, "members": list(entry["members"]), "files": dict(sorted(pictures.items()))}
        built += 1
        print(f"{entry['id']}: the set {hash_} of {len(entry['members'])} members", flush=True)
        wf.write_lock(lock, Path(args.lock))
    for set_id in list(lock.get("sets", {})):
        if set_id not in {e["id"] for e in sets}:
            del lock["sets"][set_id]
    return built


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--source", choices=["factory", "checkout"])
    parser.add_argument("--world", help="a clone of World (for --source=checkout)")
    parser.add_argument("--mix", help="the command of mix in the clone, for an order that is not a catalog copy (CI)")
    parser.add_argument("--factory", default=FACTORY, help="the URL of the factory")
    parser.add_argument("--check", action="store_true", help="check the files against the lock, with no network")
    parser.add_argument("--update", action="store_true", help="get all files again from the newest World")
    parser.add_argument("--keep-going", action="store_true",
                        help="a model that does not build does not stop the others (the run ends with an error)")
    parser.add_argument("--only", nargs="*", help="only these ids")
    parser.add_argument("--orders", default=str(wf.ORDERS))
    parser.add_argument("--lock", default=str(wf.LOCK))
    parser.add_argument("--assets", default=str(wf.ASSETS))
    args = parser.parse_args(argv)
    try:
        return run(args)
    except FetchError as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())

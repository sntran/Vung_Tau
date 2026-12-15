"""The files of the orders of World (plan 0023, R1 to R4).

The functions here have no network and no clone. fetch.py uses them, and
the tests use them.

- encode() and order_hash() are the JSON and the hash of World
  (World.Orders.encode/1 and hash/1): the keys of each object in order,
  no spaces, and 32 hex digits of the SHA-256.
- full_order() gives the full order of a catalog order with no colors,
  no joints, and no targets. Only such an order can come from the files
  of priv/models of a clone with no build.
- receipt() makes the receipt of such an order from its GLB at the near
  level, as World.Orders makes it.
- load_sets(), set_hash() and set_variant_glb() are the sets of World with
  one atlas (World.Orders.Set, plan 0033, D3): the level files of each
  member of a set come from the set, and refer to the pictures of the set
  (SET.LEVEL.MAP.png in assets/world/). set_photos() makes each photo in
  the GLB of a member (the skin of a person) a file of the set too
  (SET.photo.SHA.EXT), one time for all the members (plan 0033, R3).
"""

from __future__ import annotations

import hashlib
import json
import math
import re
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ORDERS = ROOT / "data" / "world" / "orders.json"
LOCK = ROOT / "data" / "world" / "lock.json"
ASSETS = ROOT / "assets" / "world"

## The suffix of the file of each level, and of the other files.
LEVEL_SUFFIX = {"near": ".glb", "mid": ".mid.glb", "far": ".far.glb"}
OTHER_SUFFIXES = (".parts.json", ".receipt.json")
## The keys of an order (World.Orders, @keys).
ORDER_KEYS = ("blueprint", "options", "colors", "joints", "targets")


def _float(value: float) -> str:
    """A float as Erlang writes it (float_to_binary(F, [short]))."""
    if math.isinf(value) or math.isnan(value):
        raise ValueError("JSON has no infinite or NaN number")
    text = repr(value)
    if "e" not in text:
        return text
    mantissa, exponent = text.split("e")
    if "." not in mantissa:
        mantissa += ".0"
    return f"{mantissa}e{int(exponent)}"


def _string(value: str) -> str:
    # Erlang json:encode/1 escapes the quote, the backslash, and the control
    # characters, and writes the other characters as UTF-8.
    return json.dumps(value, ensure_ascii=False)


def encode(value) -> str:
    """The JSON of a value with the keys of each object in order."""
    if isinstance(value, dict):
        pairs = [f"{_string(str(k))}:{encode(v)}" for k, v in sorted(value.items(), key=lambda kv: str(kv[0]))]
        return "{" + ",".join(pairs) + "}"
    if isinstance(value, (list, tuple)):
        return "[" + ",".join(encode(v) for v in value) + "]"
    if isinstance(value, bool):
        return "true" if value else "false"
    if value is None:
        return "null"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        return _float(value)
    if isinstance(value, str):
        return _string(value)
    raise TypeError(f"cannot encode {type(value).__name__}")


def order_hash(full: dict) -> str:
    """The hash of a full order: 32 hex digits of its SHA-256."""
    return hashlib.sha256(encode(full).encode("utf-8")).hexdigest()[:32]


def is_catalog_copy(order: dict) -> bool:
    """True when the files of priv/models are the files of the order."""
    return (
        order.get("blueprint") == "catalog"
        and set(order.get("options", {})) == {"name"}
        and not order.get("colors")
        and not order.get("joints")
        and not order.get("targets")
    )


def full_order(order: dict) -> dict:
    """The full order of a catalog order (World.Orders.check/1)."""
    if not is_catalog_copy(order):
        raise ValueError("only a catalog order with no colors, joints, or targets has a full order here")
    return {"blueprint": "catalog", "options": {"name": order["options"]["name"]}, "colors": {}, "joints": {}}


def first_difference(given, full, path: str = "") -> str:
    """The path of the first value of the given order that is not in the full order ("" if none)."""
    if isinstance(given, dict):
        if not isinstance(full, dict):
            return path or "/"
        for k, v in given.items():
            if k not in full:
                return f"{path}/{k} (not in the receipt)"
            found = first_difference(v, full[k], f"{path}/{k}")
            if found:
                return found
        return ""
    if isinstance(given, list):
        if not isinstance(full, list) or len(given) != len(full):
            return f"{path} (a list of {len(given)}, the receipt {len(full) if isinstance(full, list) else type(full).__name__})"
        for i, (a, b) in enumerate(zip(given, full)):
            found = first_difference(a, b, f"{path}/{i}")
            if found:
                return found
        return ""
    return "" if agrees(given, full) else f"{path} ({json.dumps(given)[:60]}, the receipt {json.dumps(full)[:60]})"


def agrees(given, full) -> bool:
    """True when each value of the given order is the value in the full order."""
    if isinstance(given, dict):
        if not isinstance(full, dict):
            return False
        return all(k in full and agrees(v, full[k]) for k, v in given.items())
    if isinstance(given, (int, float)) and not isinstance(given, bool) and isinstance(full, (int, float)):
        return float(given) == float(full)
    if isinstance(given, list) and isinstance(full, list):
        return len(given) == len(full) and all(agrees(a, b) for a, b in zip(given, full))
    return given == full


def glb_json(data: bytes) -> dict:
    """The JSON chunk of a GLB file."""
    magic, _version, _length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF":
        raise ValueError("not a GLB file")
    chunk_length, chunk_type = struct.unpack_from("<I4s", data, 12)
    if chunk_type != b"JSON":
        raise ValueError("the first chunk of the GLB is not JSON")
    return json.loads(data[20 : 20 + chunk_length])


def with_glb_json(data: bytes, doc: dict) -> bytes:
    """The GLB with another JSON chunk: the other chunks stay as they are."""
    magic, version, _length = struct.unpack_from("<4sII", data, 0)
    chunk_length, _chunk_type = struct.unpack_from("<I4s", data, 12)
    rest = data[20 + chunk_length :]
    text = json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    text += b" " * (-len(text) % 4)
    chunk = struct.pack("<I4s", len(text), b"JSON") + text
    return struct.pack("<4sII", magic, version, 12 + len(chunk) + len(rest)) + chunk + rest


def scene_extras(data: bytes) -> dict:
    """The extras of the scene of a GLB of World."""
    doc = glb_json(data)
    return doc["scenes"][doc.get("scene", 0)].get("extras", {})


def receipt(full: dict, near_glb: bytes, world_version: str, level: str = "near") -> str:
    """The receipt of an order (World.Orders, receipt/3), from its near GLB.

    With another level, the receipt has the values of that GLB (fetch.py does
    this only when the factory cannot build the near level)."""
    extras = scene_extras(near_glb)
    return encode(
        {
            "order": full,
            "hash": order_hash(full),
            "level": level,
            "world": world_version,
            "name": extras.get("name"),
            "kind": extras.get("kind"),
            "size": extras.get("size"),
            "joints": extras.get("joints"),
            "limbs": extras.get("limbs"),
            "sources": extras.get("sources"),
        }
    )


def world_version(clone: Path) -> str:
    """The version of the app of World (mix.exs)."""
    match = re.search(r'version:\s*"([^"]+)"', (clone / "mix.exs").read_text(encoding="utf-8"))
    if not match:
        raise ValueError(f"no version in {clone / 'mix.exs'}")
    return match.group(1)


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def file_names(model: dict) -> list[str]:
    """The names of the files of a model of orders.json, in assets/world/."""
    names = [model["id"] + LEVEL_SUFFIX[level] for level in ("near", "mid", "far") if level in model["levels"]]
    return names + [model["id"] + suffix for suffix in OTHER_SUFFIXES]


def load_orders(path: Path = ORDERS) -> list[dict]:
    data = json.loads(path.read_text(encoding="utf-8"))
    models = data["models"]
    ids = [m["id"] for m in models]
    if len(ids) != len(set(ids)):
        raise ValueError("orders.json has an id two times")
    for model in models:
        for key in ("id", "order", "levels", "impostor", "uses", "catalog"):
            if key not in model:
                raise ValueError(f"orders.json: the model {model.get('id', '?')} has no \"{key}\"")
        if not model["levels"]:
            raise ValueError(f"orders.json: the model {model['id']} has no level")
        unknown = set(model["levels"]) - set(LEVEL_SUFFIX)
        if unknown:
            raise ValueError(f"orders.json: the model {model['id']} has the levels {sorted(unknown)}")
        bad_keys = set(model["order"]) - set(ORDER_KEYS)
        if bad_keys:
            raise ValueError(f"orders.json: the order of {model['id']} has the keys {sorted(bad_keys)}")
    return models


## World.Orders.Set: the most variants in a set.
SET_MAX = 64
## The maps of the atlas of a set (World.Atlas.names/0).
SET_MAPS = ("color", "normal", "finish", "glow")


def load_sets(path: Path = ORDERS) -> list[dict]:
    """The sets of orders.json ("sets": [{"id", "members", "atlas", "levels"}], plan 0033, D3)."""
    data = json.loads(path.read_text(encoding="utf-8"))
    models = {m["id"]: m for m in data.get("models", [])}
    sets = data.get("sets", [])
    seen: dict[str, str] = {}
    ids: set[str] = set()
    for entry in sets:
        sid = entry.get("id", "?")
        for key in ("id", "members", "atlas", "levels"):
            if key not in entry:
                raise ValueError(f"orders.json: the set {sid} has no \"{key}\"")
        if sid in ids:
            raise ValueError(f"orders.json: the set {sid} is there two times")
        if sid in models:
            raise ValueError(f"orders.json: the set {sid} has the id of a model")
        ids.add(sid)
        if entry["atlas"] is not True:
            raise ValueError(f"orders.json: the set {sid} must have \"atlas\": true (one atlas for its pictures)")
        members = entry["members"]
        if not 1 <= len(members) <= SET_MAX:
            raise ValueError(f"orders.json: the set {sid} must have 1 to {SET_MAX} members")
        if len(set(members)) != len(members):
            raise ValueError(f"orders.json: the set {sid} has a member two times")
        if not entry["levels"] or set(entry["levels"]) - set(LEVEL_SUFFIX):
            raise ValueError(f"orders.json: the set {sid} has the levels {entry['levels']}")
        for member in members:
            if member not in models:
                raise ValueError(f"orders.json: the set {sid} has no model {member}")
            for level in entry["levels"]:
                if level not in models[member]["levels"]:
                    raise ValueError(f"orders.json: the member {member} of the set {sid} has no level {level}")
            if member in seen:
                raise ValueError(f"orders.json: {member} is in two sets ({seen[member]} and {sid})")
            seen[member] = sid
    return sets


def set_hash(member_hashes: list[str], images: str = "png") -> str:
    """The hash of a set with an atlas (World.Orders.Set): of the hashes of its orders, in their order."""
    return order_hash({"set": list(member_hashes), "atlas": True, "images": images})


def set_picture_name(set_id: str, level: str, map_name: str) -> str:
    """The name of a picture of the atlas of a set in assets/world/ (SET.LEVEL.MAP.png; no LEVEL at near)."""
    return f"{set_id}{'' if level == 'near' else '.' + level}.{map_name}.png"


_SET_PICTURE = re.compile(r"\A\.\./([0-9a-f]{32})(?:\.(mid|far))?\.(color|normal|finish|glow)\.png\Z")


def set_variant_glb(data: bytes, hash_: str, set_id: str) -> bytes:
    """The GLB of a variant of a set (World: its pictures at ../HASH.LEVEL.MAP.png) with the names
    of the pictures of the set in assets/world/ (set_picture_name()). An image in the GLB (a
    material that is not in the atlas: a photo, a texture that repeats) stays as it is."""
    doc = glb_json(data)
    for image in doc.get("images", []):
        if "uri" not in image and "bufferView" in image:
            continue
        found = _SET_PICTURE.match(image.get("uri", ""))
        if not found or found.group(1) != hash_:
            raise ValueError(f"{image.get('uri')} is not a picture of the set {hash_}")
        image["uri"] = set_picture_name(set_id, found.group(2) or "near", found.group(3))
    return with_glb_json(data, doc)


_PHOTO_EXTENSIONS = {"image/jpeg": "jpg", "image/png": "png"}


def set_photo_name(set_id: str, data: bytes, mime_type: str) -> str:
    """The name of a photo of a set in assets/world/ (SET.photo.SHA.EXT): the same photo has one name."""
    extension = _PHOTO_EXTENSIONS.get(mime_type)
    if extension is None:
        raise ValueError(f"a photo of the type {mime_type!r}: only JPEG and PNG")
    return f"{set_id}.photo.{sha256(data)[:12]}.{extension}"


def set_photos(data: bytes, set_id: str) -> tuple[bytes, dict[str, bytes]]:
    """Plan 0033, R3: each image in the GLB of a variant of a set (a photo: the skin of a person)
    as a file of the set (set_photo_name()), and the GLB that refers to it by its name, with no
    bytes of the photo in its buffer. Godot 4.7 makes a copy of each picture of a scene that
    imports with Basis Universal, so a picture is shared only when it is a file."""
    doc = glb_json(data)
    images = doc.get("images", [])
    gone = {image["bufferView"] for image in images if "uri" not in image and "bufferView" in image}
    if not gone:
        return data, {}
    views = doc["bufferViews"]
    json_length = struct.unpack_from("<I", data, 12)[0]
    bin_start = 20 + json_length
    bin_length, kind = struct.unpack_from("<I4s", data, bin_start)
    if kind != b"BIN\0":
        raise ValueError("the second chunk of the GLB is not BIN")
    stored = data[bin_start + 8 : bin_start + 8 + bin_length]
    if len(doc.get("buffers", [])) != 1 or any(v.get("buffer", 0) != 0 for v in views):
        raise ValueError("a GLB with more than one buffer")

    def bytes_of(view: dict) -> bytes:
        start = view.get("byteOffset", 0)
        return stored[start : start + view["byteLength"]]

    photos: dict[str, bytes] = {}
    for image in images:
        if "uri" in image or "bufferView" not in image:
            continue
        photo = bytes_of(views[image["bufferView"]])
        name = set_photo_name(set_id, photo, image.get("mimeType", ""))
        photos[name] = photo
        del image["bufferView"]
        image["uri"] = name
    # The other views, in their order, each at a place that is a multiple of 4.
    index: dict[int, int] = {}
    kept: list[dict] = []
    out = bytearray()
    for i, view in enumerate(views):
        if i in gone:
            continue
        out += b"\0" * (-len(out) % 4)
        chunk = bytes_of(view)
        view = dict(view)
        if out:
            view["byteOffset"] = len(out)
        else:
            view.pop("byteOffset", None)
        out += chunk
        index[i] = len(kept)
        kept.append(view)

    def renumber(node) -> None:
        if isinstance(node, dict):
            for key, value in node.items():
                if key == "bufferView" and isinstance(value, int):
                    if value not in index:
                        raise ValueError(f"a photo view {value} that is not only an image")
                    node[key] = index[value]
                else:
                    renumber(value)
        elif isinstance(node, list):
            for value in node:
                renumber(value)

    doc["bufferViews"] = kept
    for key, value in doc.items():
        if key != "bufferViews":
            renumber(value)
    doc["buffers"][0]["byteLength"] = len(out)
    out += b"\0" * (-len(out) % 4)
    magic, version, _length = struct.unpack_from("<4sII", data, 0)
    text = json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    text += b" " * (-len(text) % 4)
    chunks = struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(out), b"BIN\0") + bytes(out)
    return struct.pack("<4sII", magic, version, 12 + len(chunks)) + chunks, photos


def has_photo(data: bytes) -> bool:
    """True when an image of the GLB is in its buffer (no URI): see set_photos()."""
    return any("uri" not in i and "bufferView" in i for i in glb_json(data).get("images", []))


def set_pictures(data: bytes) -> list[str]:
    """The pictures that a GLB refers to by a URI."""
    return [i["uri"] for i in glb_json(data).get("images", []) if "uri" in i]


def load_lock(path: Path = LOCK) -> dict:
    if not path.exists():
        return {"world": {}, "models": {}}
    return json.loads(path.read_text(encoding="utf-8"))


def write_lock(lock: dict, path: Path = LOCK) -> None:
    lock["models"] = dict(sorted(lock["models"].items()))
    if "sets" in lock:
        lock["sets"] = dict(sorted(lock["sets"].items()))
    path.write_text(json.dumps(lock, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")


def _check_sets(models: list[dict], lock: dict, assets: Path, sets: list[dict], problems: list[str]) -> set[str]:
    """The pictures of each set against the lock, the hash of each set against the hashes of its
    members, and the pictures that each level file of a member refers to. Gives the names of the pictures."""
    names: set[str] = set()
    locked = lock.get("sets", {})
    for entry in sets:
        sid = entry["id"]
        got = locked.get(sid)
        if got is None:
            problems.append(f"{sid}: not in lock.json (a set of orders.json)")
            continue
        if got.get("members") != entry["members"]:
            problems.append(f"{sid}: the members of lock.json are not the members of orders.json")
        hashes = [lock["models"].get(m, {}).get("hash", "") for m in entry["members"]]
        if got.get("hash") != set_hash(hashes):
            problems.append(f"{sid}: the hash of the set {sid} is not the hash of its members: run fetch.py")
        files = got.get("files", {})
        names.update(files)
        for name, digest in files.items():
            path = assets / name
            if not path.exists():
                problems.append(f"{sid}: {name} is not in assets/world/")
            elif sha256(path.read_bytes()) != digest:
                problems.append(f"{sid}: {name} does not agree with the SHA-256 of lock.json")
        for member in entry["members"]:
            for level in entry["levels"]:
                name = member + LEVEL_SUFFIX[level]
                path = assets / name
                if not path.exists():
                    continue
                data = path.read_bytes()
                for uri in set_pictures(data):
                    if uri not in files:
                        problems.append(f"{member}: {name} refers to {uri}, not a picture of the set {sid}")
                if has_photo(data):
                    problems.append(f"{member}: {name} has a photo in its GLB (set_photos()): run fetch.py")
    for sid in locked:
        if sid not in {e["id"] for e in sets}:
            problems.append(f"{sid}: in lock.json, but not a set of orders.json")
    return names


def check(models: list[dict], lock: dict, assets: Path = ASSETS, sets: list[dict] | None = None) -> list[str]:
    """The problems of assets/world/ against the lock and the orders (R3), and the sets (plan 0033, R3)."""
    problems: list[str] = []
    sets = sets or []
    if not lock.get("world", {}).get("commit"):
        problems.append("lock.json has no commit of World")
    expected: set[str] = set()
    for model in models:
        mid = model["id"]
        entry = lock["models"].get(mid)
        if entry is None:
            problems.append(f"{mid}: not in lock.json")
            continue
        names = file_names(model)
        expected.update(names)
        if sorted(entry.get("files", {})) != sorted(names):
            problems.append(f"{mid}: the files of lock.json are not the files of the levels: {sorted(entry.get('files', {}))}")
        for name in names:
            path = assets / name
            if not path.exists():
                problems.append(f"{mid}: {name} is not in assets/world/")
                continue
            if sha256(path.read_bytes()) != entry.get("files", {}).get(name):
                problems.append(f"{mid}: {name} does not agree with the SHA-256 of lock.json")
        receipt_path = assets / f"{mid}.receipt.json"
        if receipt_path.exists():
            rec = json.loads(receipt_path.read_text(encoding="utf-8"))
            if rec.get("hash") != entry.get("hash"):
                problems.append(f"{mid}: the hash of the receipt is not the hash of lock.json")
            if not agrees(model["order"], rec.get("order", {})):
                problems.append(f"{mid}: the order of orders.json is not the order of the receipt: "
                                f"{first_difference(model['order'], rec.get('order', {}))}")
            if rec.get("order") and order_hash(rec["order"]) != rec.get("hash"):
                problems.append(f"{mid}: the hash of the receipt is not the hash of its order")
    for model_id in lock["models"]:
        if model_id not in {m["id"] for m in models}:
            problems.append(f"{model_id}: in lock.json, but not in orders.json")
    expected.update(_check_sets(models, lock, assets, sets, problems))
    if assets.exists():
        for path in sorted(assets.iterdir()):
            # The impostors are files of the game (impostors.py), not of World.
            if path.suffix == ".import" or path.name.endswith(("_impostor.png", "_impostor_normal.png")) \
                    or path.name == "impostors.json":
                continue
            if path.name not in expected and not path.name.startswith("."):
                problems.append(f"{path.name}: in assets/world/, but not a file of orders.json")
    return problems

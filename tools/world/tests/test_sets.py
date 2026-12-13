"""Tests of the sets of World in tools/world (plan 0033, D3 and R3).

The people of the game are one set with one atlas (World, POST /sets with
"atlas": true): each member has its level files from the set, and the
pictures of the set are files of their own, which each member refers to.
"""

from __future__ import annotations

import json
import struct
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import fetch  # noqa: E402
import worldfiles as wf  # noqa: E402

HASH = "0123456789abcdef0123456789abcdef"


def _glb(doc: dict, binary: bytes = b"") -> bytes:
    """A GLB with a JSON chunk and, when given, a BIN chunk."""
    text = json.dumps(doc).encode("utf-8")
    text += b" " * (-len(text) % 4)
    chunks = struct.pack("<I4s", len(text), b"JSON") + text
    if binary:
        binary += b"\0" * (-len(binary) % 4)
        chunks += struct.pack("<I4s", len(binary), b"BIN\0") + binary
    return struct.pack("<4sII", b"glTF", 2, 12 + len(chunks)) + chunks


def _person(model_id: str, age: float) -> dict:
    return {"id": model_id, "order": {"blueprint": "person", "options": {"age": age}}, "levels": ["mid", "far"],
            "impostor": False, "uses": [], "catalog": model_id}


def _orders(tmp_path: Path, sets: list, models: list | None = None) -> Path:
    path = tmp_path / "orders.json"
    models = models if models is not None else [_person("a", 30.0), _person("b", 60.0)]
    path.write_text(json.dumps({"models": models, "sets": sets}), encoding="utf-8")
    return path


def test_the_sets_of_orders_json(tmp_path):
    sets = wf.load_sets(_orders(tmp_path, [{"id": "people", "members": ["a", "b"], "atlas": True, "levels": ["mid", "far"]}]))
    assert sets == [{"id": "people", "members": ["a", "b"], "atlas": True, "levels": ["mid", "far"]}]
    # A file with no sets has none.
    path = tmp_path / "none.json"
    path.write_text(json.dumps({"models": []}), encoding="utf-8")
    assert wf.load_sets(path) == []


@pytest.mark.parametrize("bad, message", [
    ({"id": "people", "members": ["a", "x"], "atlas": True, "levels": ["mid"]}, "no model x"),
    ({"id": "people", "members": ["a", "a"], "atlas": True, "levels": ["mid"]}, "two times"),
    ({"id": "people", "members": [], "atlas": True, "levels": ["mid"]}, "1 to 64"),
    ({"id": "people", "members": ["a"], "atlas": True, "levels": ["near"]}, "has no level near"),
    ({"id": "people", "members": ["a"], "atlas": False, "levels": ["mid"]}, "atlas"),
    ({"id": "a", "members": ["a"], "atlas": True, "levels": ["mid"]}, "the id of a model"),
])
def test_a_wrong_set_is_an_error(tmp_path, bad, message):
    with pytest.raises(ValueError, match=message):
        wf.load_sets(_orders(tmp_path, [bad]))


def test_a_model_is_in_one_set_only(tmp_path):
    sets = [{"id": "s1", "members": ["a"], "atlas": True, "levels": ["mid"]},
            {"id": "s2", "members": ["a", "b"], "atlas": True, "levels": ["mid"]}]
    with pytest.raises(ValueError, match="in two sets"):
        wf.load_sets(_orders(tmp_path, sets))


def test_the_hash_of_a_set_is_the_hash_of_world():
    # World.Orders.Set: the hash of a set with an atlas is the hash of
    # %{"set" => the hashes of its orders, "atlas" => true, "images" => "png"}.
    hashes = ["a" * 32, "b" * 32]
    assert wf.set_hash(hashes) == wf.order_hash({"set": hashes, "atlas": True, "images": "png"})
    assert wf.set_hash(hashes) != wf.set_hash(list(reversed(hashes)))


def test_the_file_names_of_a_set():
    assert wf.set_picture_name("people", "mid", "color") == "people.mid.color.png"
    assert wf.set_picture_name("people", "far", "glow") == "people.far.glow.png"
    assert wf.set_picture_name("people", "near", "normal") == "people.normal.png"


def test_a_variant_refers_to_the_pictures_of_the_set_by_their_names():
    binary = bytes(range(10))
    doc = {"asset": {"version": "2.0"}, "images": [{"uri": f"../{HASH}.mid.color.png"},
                                                   {"uri": f"../{HASH}.mid.normal.png"}],
           "buffers": [{"byteLength": 10}]}
    out = wf.set_variant_glb(_glb(doc, binary), HASH, "people")
    assert [i["uri"] for i in wf.glb_json(out)["images"]] == ["people.mid.color.png", "people.mid.normal.png"]
    magic, version, length = struct.unpack_from("<4sII", out, 0)
    assert (magic, version, length) == (b"glTF", 2, len(out))
    json_length, kind = struct.unpack_from("<I4s", out, 12)
    assert kind == b"JSON" and json_length % 4 == 0
    bin_length, bin_kind = struct.unpack_from("<I4s", out, 20 + json_length)
    assert bin_kind == b"BIN\0" and bin_length == 12 and out[28 + json_length:28 + json_length + 10] == binary
    # A picture of another set is an error: the variant is not of this set.
    doc["images"][0]["uri"] = "../" + "f" * 32 + ".mid.color.png"
    with pytest.raises(ValueError, match="not a picture of the set"):
        wf.set_variant_glb(_glb(doc, binary), HASH, "people")


def test_a_variant_keeps_the_images_in_its_glb():
    # World.Atlas: a material that is not a bake (a photo, a texture that
    # repeats: the eyes and the skin of a person) keeps its image in the GLB
    # of the variant, with no URI (the job of the models, 2026-12-13:
    # "aerobics_leader at mid: None is not a picture of the set").
    binary = bytes(range(10))
    doc = {"asset": {"version": "2.0"}, "images": [{"uri": f"../{HASH}.mid.color.png"},
                                                   {"bufferView": 0, "mimeType": "image/png"}],
           "bufferViews": [{"buffer": 0, "byteLength": 10}], "buffers": [{"byteLength": 10}]}
    out = wf.set_variant_glb(_glb(doc, binary), HASH, "people")
    images = wf.glb_json(out)["images"]
    assert images == [{"uri": "people.mid.color.png"}, {"bufferView": 0, "mimeType": "image/png"}]
    assert wf.set_pictures(out) == ["people.mid.color.png"]


def test_a_photo_of_a_variant_is_one_file_of_the_set():
    # Plan 0033, R3: the skin of a person is a photo in the GLB of each
    # member (6 photos in the 52 level files of the sets, 4.9 MB). Godot 4.7
    # makes a copy of each picture of a scene that imports with Basis
    # Universal, so a picture is shared only when it is a file. fetch.py
    # writes each photo one time, as a file of the set, and each GLB refers to it.
    photo = b"\xff\xd8 a photo of a skin"
    first, second = b"A" * 8, b"B" * 6
    binary = first + photo + b"\0" * (-len(photo) % 4) + second
    doc = {"asset": {"version": "2.0"},
           "images": [{"uri": "people.mid.color.png"}, {"bufferView": 1, "mimeType": "image/jpeg"}],
           "bufferViews": [{"buffer": 0, "byteLength": 8},
                           {"buffer": 0, "byteOffset": 8, "byteLength": len(photo)},
                           {"buffer": 0, "byteOffset": 8 + len(photo) + (-len(photo) % 4), "byteLength": 6}],
           "accessors": [{"bufferView": 0, "count": 2}, {"bufferView": 2, "count": 3}],
           "buffers": [{"byteLength": len(binary)}]}
    out, photos = wf.set_photos(_glb(doc, binary), "people")
    name = f"people.photo.{wf.sha256(photo)[:12]}.jpg"
    assert photos == {name: photo}
    got = wf.glb_json(out)
    assert got["images"] == [{"uri": "people.mid.color.png"}, {"uri": name, "mimeType": "image/jpeg"}]
    assert wf.set_pictures(out) == ["people.mid.color.png", name]
    # The other views keep their bytes, at new places in the buffer.
    assert [a["bufferView"] for a in got["accessors"]] == [0, 1]
    json_length = struct.unpack_from("<I", out, 12)[0]
    bin_length, kind = struct.unpack_from("<I4s", out, 20 + json_length)
    stored = out[28 + json_length:28 + json_length + bin_length]
    assert kind == b"BIN\0" and len(out) == 28 + json_length + bin_length
    for view, data in zip(got["bufferViews"], (first, second)):
        assert stored[view.get("byteOffset", 0):view.get("byteOffset", 0) + view["byteLength"]] == data
        assert view.get("byteOffset", 0) % 4 == 0
    assert got["buffers"] == [{"byteLength": 14}]
    # A GLB with no photo stays as it is.
    assert wf.set_photos(out, "people") == (out, {})


def test_set_files_names_the_files_of_each_member(tmp_path, monkeypatch):
    members = [_person("a", 30.0), _person("b", 60.0)]
    entry = {"id": "people", "members": ["a", "b"], "atlas": True, "levels": ["mid", "far"]}
    calls: list = []

    def run(command, cwd=None, capture_output=True, text=True):
        calls.append((command, cwd))
        set_path, out = Path(command[-4]), Path(command[-3])
        given = json.loads(set_path.read_text(encoding="utf-8"))
        assert given == {"orders": [m["order"] for m in members], "atlas": True}
        assert command[-2:] == ["mid", "far"]
        for level in ("mid", "far"):
            for i in range(2):
                images = [{"uri": f"../{HASH}.{level}.color.png"}, {"bufferView": 0, "mimeType": "image/png"}]
                (out / HASH).mkdir(parents=True, exist_ok=True)
                doc = {"asset": {"version": "2.0"}, "images": images, "i": i,
                       "bufferViews": [{"buffer": 0, "byteLength": 4}], "buffers": [{"byteLength": 4}]}
                (out / HASH / f"{i}.{level}.glb").write_bytes(_glb(doc, b"skin"))
            (out / f"{HASH}.{level}.color.png").write_bytes(f"png {level}".encode())
        (out / f"{HASH}.set.json").write_text(json.dumps({"set": HASH, "atlas": True, "images": "png",
                                                           "variants": [{"hash": "h0"}, {"hash": "h1"}]}))

        class Done:
            returncode = 0
            stdout = HASH + "\n"
            stderr = ""
        return Done()

    monkeypatch.setattr(fetch.subprocess, "run", run)
    hash_, files = fetch.set_files(entry, members, tmp_path, "mix.com")
    assert hash_ == HASH
    # The same photo in the four level files is one file of the set.
    photo = f"people.photo.{wf.sha256(b'skin')[:12]}.png"
    assert sorted(files) == ["a.far.glb", "a.mid.glb", "b.far.glb", "b.mid.glb", "people.far.color.png",
                             "people.mid.color.png", photo]
    assert files[photo] == b"skin"
    assert wf.glb_json(files["b.mid.glb"])["i"] == 1
    assert wf.glb_json(files["a.far.glb"])["images"] == [{"uri": "people.far.color.png"},
                                                         {"uri": photo, "mimeType": "image/png"}]
    assert calls[0][0][:2] == ["mix.com", "run"] and calls[0][0][2].endswith("tools/world/set.exs")
    assert calls[0][1] == tmp_path


def _write_set_assets(assets: Path, lock: dict, members: list, set_id="people", hash_=None) -> None:
    """The files of the members (with their receipts) and of the set, and the lock."""
    assets.mkdir(parents=True, exist_ok=True)
    hashes = []
    for m in members:
        full = {"blueprint": "person", "colors": {}, "joints": {}, "options": m["order"]["options"]}
        h = wf.order_hash(full)
        hashes.append(h)
        files = {f"{m['id']}.mid.glb": _glb({"asset": {"version": "2.0"}, "images": [{"uri": f"{set_id}.mid.color.png"}]}),
                 f"{m['id']}.far.glb": _glb({"asset": {"version": "2.0"}, "images": [{"uri": f"{set_id}.far.color.png"}]}),
                 f"{m['id']}.parts.json": b'{"parts": []}',
                 f"{m['id']}.receipt.json": json.dumps({"hash": h, "order": full}).encode()}
        for name, data in files.items():
            (assets / name).write_bytes(data)
        lock["models"][m["id"]] = {"hash": h, "files": {n: wf.sha256(d) for n, d in sorted(files.items())}}
    pictures = {f"{set_id}.mid.color.png": b"mid", f"{set_id}.far.color.png": b"far"}
    for name, data in pictures.items():
        (assets / name).write_bytes(data)
    lock.setdefault("sets", {})[set_id] = {"hash": hash_ or wf.set_hash(hashes), "members": [m["id"] for m in members],
                                           "files": {n: wf.sha256(d) for n, d in sorted(pictures.items())}}


def test_check_knows_the_pictures_of_a_set(tmp_path):
    members = [_person("a", 30.0), _person("b", 60.0)]
    sets = [{"id": "people", "members": ["a", "b"], "atlas": True, "levels": ["mid", "far"]}]
    lock = {"world": {"commit": "abc"}, "models": {}}
    assets = tmp_path / "assets"
    _write_set_assets(assets, lock, members)
    assert wf.check(members, lock, assets, sets) == []
    # A changed picture.
    (assets / "people.mid.color.png").write_bytes(b"other")
    assert any("people.mid.color.png does not agree" in p for p in wf.check(members, lock, assets, sets))
    (assets / "people.mid.color.png").write_bytes(b"mid")
    # A set of other members (the hash of the set is not the hash of its members).
    lock["sets"]["people"]["hash"] = "f" * 32
    assert any("the hash of the set people" in p for p in wf.check(members, lock, assets, sets))
    lock["sets"]["people"]["hash"] = wf.set_hash([lock["models"][m]["hash"] for m in ("a", "b")])
    # A set of orders.json that is not in the lock.
    del lock["sets"]["people"]
    assert any("people: not in lock.json" in p for p in wf.check(members, lock, assets, sets))
    # A set in the lock that is not in orders.json.
    _write_set_assets(assets, lock, members)
    assert any("old: in lock.json" in p for p in wf.check(members, {**lock, "sets": {**lock["sets"], "old": {
        "hash": "x", "members": [], "files": {}}}}, assets, sets))
    # A member that refers to a picture that is not of its set.
    (assets / "a.mid.glb").write_bytes(_glb({"asset": {"version": "2.0"}, "images": [{"uri": "x.png"}]}))
    lock["models"]["a"]["files"]["a.mid.glb"] = wf.sha256((assets / "a.mid.glb").read_bytes())
    assert any("a.mid.glb refers to x.png" in p for p in wf.check(members, lock, assets, sets))
    # A member with a photo in its GLB (the form before fetch.set_photos()): the check
    # fails, and fetch.py builds the set again.
    doc = {"asset": {"version": "2.0"}, "images": [{"uri": "people.mid.color.png"}, {"bufferView": 0}],
           "bufferViews": [{"buffer": 0, "byteLength": 4}], "buffers": [{"byteLength": 4}]}
    (assets / "a.mid.glb").write_bytes(_glb(doc, b"skin"))
    lock["models"]["a"]["files"]["a.mid.glb"] = wf.sha256((assets / "a.mid.glb").read_bytes())
    assert any("a.mid.glb has a photo in its GLB" in p for p in wf.check(members, lock, assets, sets))
    assert fetch._set_needs(sets[0], lock, assets)
    _write_set_assets(assets, lock, members)
    assert not fetch._set_needs(sets[0], lock, assets)


def test_run_builds_the_set_after_its_members_and_keeps_it(tmp_path, monkeypatch):
    members = [_person("a", 30.0), _person("b", 60.0)]
    sets = [{"id": "people", "members": ["a", "b"], "atlas": True, "levels": ["mid", "far"]}]
    orders = _orders(tmp_path, sets, members)
    lock_path = tmp_path / "lock.json"
    lock_path.write_text(json.dumps({"world": {"commit": "abc"}, "models": {}}), encoding="utf-8")
    assets = tmp_path / "assets"

    def model_files(model, clone, mix):
        full = {"blueprint": "person", "colors": {}, "joints": {}, "options": model["order"]["options"]}
        return {f"{model['id']}.mid.glb": b"own mid", f"{model['id']}.far.glb": b"own far",
                f"{model['id']}.parts.json": b'{"parts": []}',
                f"{model['id']}.receipt.json": json.dumps({"hash": wf.order_hash(full), "order": full}).encode()}

    built: list = []

    def set_files(entry, set_members, clone, mix):
        built.append([m["id"] for m in set_members])
        hashes = [json.loads((assets / f"{m['id']}.receipt.json").read_text())["hash"] for m in set_members]
        files = {}
        for m in set_members:
            for level in entry["levels"]:
                files[f"{m['id']}.{level}.glb"] = _glb({"asset": {"version": "2.0"},
                                                        "images": [{"uri": f"people.{level}.color.png"}]})
        for level in entry["levels"]:
            files[f"people.{level}.color.png"] = f"atlas {level}".encode()
        return wf.set_hash(hashes), files

    monkeypatch.setattr(fetch, "checkout_files", model_files)
    monkeypatch.setattr(fetch, "set_files", set_files)
    monkeypatch.setattr(fetch, "clone_commit", lambda clone: "abc")
    monkeypatch.setattr(fetch, "write_import", lambda path, params=None: None)
    monkeypatch.setattr(fetch, "write_picture_import", lambda path: None)
    args = ["--source=checkout", f"--world={tmp_path}", "--mix=mix.com", f"--orders={orders}", f"--lock={lock_path}",
            f"--assets={assets}"]
    assert fetch.main(args) == 0
    assert built == [["a", "b"]]
    lock = json.loads(lock_path.read_text(encoding="utf-8"))
    assert lock["sets"]["people"]["members"] == ["a", "b"]
    assert sorted(lock["sets"]["people"]["files"]) == ["people.far.color.png", "people.mid.color.png"]
    # The level files of a member are the files of the set.
    assert lock["models"]["a"]["files"]["a.mid.glb"] == wf.sha256((assets / "a.mid.glb").read_bytes())
    assert (assets / "a.mid.glb").read_bytes() != b"own mid"
    assert fetch.main(["--check", f"--orders={orders}", f"--lock={lock_path}", f"--assets={assets}"]) == 0
    # A second run builds nothing.
    assert fetch.main(args) == 0
    assert built == [["a", "b"]]
    # A changed member: the member and then its set again.
    members[1]["order"]["options"]["age"] = 62.0
    orders.write_text(json.dumps({"models": members, "sets": sets}), encoding="utf-8")
    assert fetch.main(args) == 0
    assert built == [["a", "b"], ["a", "b"]]
    assert fetch.main(["--check", f"--orders={orders}", f"--lock={lock_path}", f"--assets={assets}"]) == 0


def test_a_member_of_a_set_imports_its_pictures_as_files(tmp_path):
    # Godot 4.7 with Basis Universal in the scene (form 2) makes a copy of each
    # picture in each scene, also of a file of the set. A member of a set imports
    # with form 3: it refers to the files of the set, which import as Basis Universal.
    person = _person("a", 30.0)
    assert fetch.import_params(person)["gltf/embedded_image_handling"] == "2"
    assert fetch.import_params(person, in_set=True)["gltf/embedded_image_handling"] == "3"


def test_the_pictures_of_a_set_import_as_basis_universal(tmp_path):
    picture = tmp_path / "people.mid.normal.png"
    picture.write_bytes(b"")
    fetch.write_picture_import(picture)
    text = (tmp_path / "people.mid.normal.png.import").read_text(encoding="utf-8")
    assert 'importer="texture"' in text and "compress/mode=4" in text and "mipmaps/generate=true" in text
    assert "compress/normal_map=1" in text
    color = tmp_path / "people.mid.color.png"
    color.write_bytes(b"")
    fetch.write_picture_import(color)
    assert "compress/normal_map=2" in (tmp_path / "people.mid.color.png.import").read_text(encoding="utf-8")

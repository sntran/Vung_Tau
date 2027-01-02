#!/usr/bin/env python3
"""Makes the file of each vehicle of the traffic that is not a motorbike (plan 0037, R16).

    python tools/world/wide_level.py            # the files that are not there or are old
    python tools/world/wide_level.py --force    # all files again
    python tools/world/wide_level.py --check    # stop when a file is old or not of this tool (CI)

The traffic draws each part of a vehicle one time for all the vehicles of its kind (a MultiMesh). This
tool puts the parts of World in the form that the game draws, in assets/world/ID.low.glb
(data/world/wide_level.json has the numbers):

- "body": the body. COLOR has the color of each point (sRGB). Its alpha is 1 where the game gives the paint.
- "body" of a car, a truck, a van, or a xe lam has a picture, ID_body.png: the color, and in the alpha the
  mask of the paint (the metal of the picture of World).
- The wheels and the pedals are in the mesh of the body, so that a vehicle near me is one draw call:
  TEXCOORD_1 has the middle that a point turns around (z, and the height with 10 for a wheel or 20 for the crank).
  shaders/vehicle.gdshader turns them: the top goes to the front.
- "wheel_0", "wheel_1", ..., and "crank": their places, with no mesh.
- "driver_0", ...: a person with a skeleton of World, with the hands and the feet in their places, and with no
  skeleton. The feet of a person that pedals go around with the crank: a point is
  mean + cos(turn) * a + sin(turn) * b, with a and b in TEXCOORD_2 to TEXCOORD_5 (CUSTOM0 and CUSTOM1 in the game).
- "load_0", "load_1", ...: the goods of the vehicle (R20): the loads of tools/world/loads.py in one arrangement,
  with the straps that hold them. "body_open": the body with its roof folded, when the goods stand under it.
- "roof": the place of the sign of a taxi.

ID_card.png and ID_card_normal.png are the pictures of the vehicle far away, with its driver: 8 directions in
the columns (column j is the view from the turn 360 * j / 8 of the front), and a row for each driver, and then
one for each load with the first driver. The color
is white where the game gives the paint. The normal is in the axes of the model, with the paint in its alpha
(as tools/world/impostors.py). taxi_sign.png is the sign of a taxi: the word, and no name.

The places of the numbers are the axes of World: x to the right, y to the front, and z up (m).
assets/world/wide_level.json has the hash of each source.
"""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.spatial import cKDTree

sys.path.insert(0, str(Path(__file__).resolve().parent))

import fetch  # noqa: E402
import low_level as ll  # noqa: E402

ASSETS = ll.ASSETS
CONFIG = ll.ROOT / "data" / "world" / "wide_level.json"
MANIFEST = ASSETS / "wide_level.json"
VERSION = 9
#: The pixels for each meter in the far picture of the persons behind a rider.
PEOPLE_PX_PER_M = 64.0
PHASES = 12
VIEWS = 8
#: The mark of a point of a wheel and of a point of the crank (Surface.add_wheel(), shaders/vehicle.gdshader).
WHEEL, CRANK = 10.0, 20.0
#: The picture of a card has this many pixels for each pixel of its sides while the tool draws it.
FINER = 3
#: The picture with the directions of the surfaces is this many times smaller than the picture with the colors.
NORMALS = 2
SIGN = "taxi_sign.png"
#: The height of the sole of a sandal (m), and the color of a foot over it (sRGB).
SOLE_M = 0.035
SKIN = [0.74, 0.55, 0.42]
#: The picture of a body goes into the video memory compressed, and its alpha is a mask, not a cover.
PICTURE_PARAMS = {**fetch.PICTURE_PARAMS, "compress/normal_map": "2", "process/fix_alpha_border": "false", "process/premult_alpha": "false"}

#: A card: its normal and its paint are data, and its cover has a sharp edge. No loss, as the other cards.
CARD_PARAMS = {"compress/mode": "0", "mipmaps/generate": "true", "detect_3d/compress_to": "0", "process/fix_alpha_border": "true"}
HEAD = ['importer="texture"', 'type="CompressedTexture2D"']


def game(p) -> np.ndarray:
    """A place of World in the axes of the game (+Z to the front, +Y up)."""
    return np.array([-p[0], p[2], p[1]], dtype=float)


def srgb(linear: np.ndarray) -> np.ndarray:
    c = np.clip(linear, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1.0 / 2.4) - 0.055)


def linear(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def image_of(document: dict, blob: bytes, texture: dict) -> Image.Image:
    image = document["images"][document["textures"][texture["index"]]["source"]]
    if "uri" in image:
        return Image.open(ASSETS / image["uri"])
    view = document["bufferViews"][image["bufferView"]]
    start = view.get("byteOffset", 0)
    return Image.open(io.BytesIO(bytes(blob[start:start + view["byteLength"]])))


# --- a surface --------------------------------------------------------------------------------

class Surface:
    """Points with their normals, colors (sRGB and the mask of the paint), places in the picture, the way of
    each point around the crank, and the middle that a point of a wheel turns around."""

    def __init__(self) -> None:
        self.points: list = []
        self.normals: list = []
        self.colors: list = []
        self.uvs: list = []
        self.ways: list = []
        self.turns: list = []

    def add(self, corners: np.ndarray, normals: np.ndarray, color, uv=None, way=None) -> None:
        n = len(corners)
        color = np.asarray(color, dtype=float)
        self.points.append(corners)
        self.normals.append(normals)
        self.colors.append(np.broadcast_to(color, (n, 4)) if color.ndim == 1 else color)
        self.uvs.append(np.zeros((n, 2)) if uv is None else uv)
        self.ways.append(np.zeros((n, 6)) if way is None else way)
        self.turns.append(np.zeros((n, 2)))

    def add_wheel(self, wheel: "Surface", pivot: np.ndarray, mark: float) -> None:
        """The points of a wheel or of the crank in the mesh of the body: shaders/vehicle.gdshader turns them
        around the line through "pivot" along x. The second number has the height of the pivot and the mark."""
        for points, normals, colors in zip(wheel.points, wheel.normals, wheel.colors):
            self.add(points + pivot, normals, colors)
            self.turns[-1] = np.broadcast_to([pivot[2], pivot[1] + mark], (len(points), 2))

    def triangles(self) -> int:
        return sum(len(p) for p in self.points) // 3


def surface_of(document: dict, blob: bytes, node: int, frame: np.ndarray, leave_out=()) -> Surface:
    """The mesh of a node, in a frame. A body with a picture keeps its places in the picture."""
    out = Surface()
    for primitive in document["meshes"][document["nodes"][node]["mesh"]]["primitives"]:
        a = primitive["attributes"]
        faces = ll.accessor(document, blob, primitive["indices"]).astype(np.int64).reshape(-1)
        points = ll.moved(ll.accessor(document, blob, a["POSITION"]), frame)[faces]
        normals = (ll.accessor(document, blob, a["NORMAL"]) @ frame[:3, :3].T)[faces]
        material = document["materials"][primitive["material"]]
        if material["name"] in leave_out:
            continue
        surface = material.get("pbrMetallicRoughness", {})
        if "baseColorTexture" in surface:
            out.add(points, normals, [1.0, 1.0, 1.0, 1.0], ll.accessor(document, blob, a["TEXCOORD_0"])[faces])
            continue
        paint = material["name"] == "paint"
        base = np.array(surface.get("baseColorFactor", [1.0, 1.0, 1.0, 1.0])[:3])
        color = np.ones(3) if paint else srgb(base)
        out.add(points, normals, [*color, 1.0 if paint else 0.0])
    return out


def fewer(surface: Surface, most: int) -> Surface:
    """The surface with at most this number of triangles (a body with no picture)."""
    if surface.triangles() <= most:
        return surface
    parts = []
    for points, normals, colors in zip(surface.points, surface.normals, surface.colors):
        name = ",".join(f"{c:.4f}" for c in colors[0])
        parts += ll.split("body", name, np.round(points, 6), np.arange(len(points)).reshape(-1, 3), normals)
    parts = ll.without_hidden(parts, {"body": np.eye(4)}, 48, {})
    mesh = ll.Mesh(parts, 6, {})
    mesh.reduce(most)
    out = Surface()
    for part, corners, normals in mesh.results():
        out.add(corners.reshape(-1, 3), normals.reshape(-1, 3), [float(c) for c in part.material.split(",")])
    return out


# --- a person ---------------------------------------------------------------------------------

def turn_to(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    """The smallest turn from the direction a to the direction b."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), float(a @ b)
    if c < -0.9999:
        return -np.eye(3)
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1.0 + c)


def turn_x(deg: float) -> np.ndarray:
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


class Person:
    """The skeleton of a person of World: the frames of its bones, and the turns of a bone with all after it."""

    def __init__(self, document: dict, blob: bytes) -> None:
        self.document, self.blob = document, blob
        nodes = document["nodes"]
        self.at = [m.copy() for m in ll.globals_of(document)]
        self.index = {n.get("name"): i for i, n in enumerate(nodes)}
        self.children = [n.get("children", []) for n in nodes]

    def copy(self) -> "Person":
        out = object.__new__(Person)
        out.document, out.blob, out.index, out.children = self.document, self.blob, self.index, self.children
        out.at = [m.copy() for m in self.at]
        return out

    def place(self, bone: str) -> np.ndarray:
        return self.at[self.index[bone]][:3, 3].copy()

    def after(self, bone: str) -> list[int]:
        out, todo = [], [self.index[bone]]
        while todo:
            i = todo.pop()
            out.append(i)
            todo += self.children[i]
        return out

    def turn(self, bone: str, turn: np.ndarray) -> None:
        pivot = self.place(bone)
        m = np.eye(4)
        m[:3, :3] = turn
        m[:3, 3] = pivot - turn @ pivot
        for i in self.after(bone):
            self.at[i] = m @ self.at[i]

    def move(self, by: np.ndarray) -> None:
        for m in self.at:
            m[:3, 3] += by

    def reach(self, upper: str, lower: str, end: str, target: np.ndarray, pole: np.ndarray) -> float:
        """Two bones to a place: the joint between them goes toward the pole. The distance that stays (m)."""
        a, b, c = self.place(upper), self.place(lower), self.place(end)
        long_a, long_b = float(np.linalg.norm(b - a)), float(np.linalg.norm(c - b))
        to = target - a
        far = float(np.clip(np.linalg.norm(to), abs(long_a - long_b) + 0.01, long_a + long_b - 0.002))
        way = to / np.linalg.norm(to)
        side = pole - way * float(pole @ way)
        side /= np.linalg.norm(side)
        cos = (long_a ** 2 + far ** 2 - long_b ** 2) / (2.0 * long_a * far)
        joint = a + way * long_a * cos + side * long_a * math.sqrt(max(0.0, 1.0 - cos * cos))
        self.turn(upper, turn_to(b - a, joint - a))
        self.turn(lower, turn_to(self.place(end) - self.place(lower), a + way * far - self.place(lower)))
        return float(np.linalg.norm(target - self.place(end)))

    def surface(self) -> tuple[list, list]:
        """The points and the normals of each primitive of the skin in the pose."""
        node = next(n for n in self.document["nodes"] if "mesh" in n and "skin" in n)
        skin = self.document["skins"][node["skin"]]
        binds = ll.accessor(self.document, self.blob, skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
        bones = np.stack([self.at[j] @ binds[k] for k, j in enumerate(skin["joints"])])
        points, normals = [], []
        for primitive in self.document["meshes"][node["mesh"]]["primitives"]:
            a = primitive["attributes"]
            joints = ll.accessor(self.document, self.blob, a["JOINTS_0"]).astype(np.int64)
            weights = ll.accessor(self.document, self.blob, a["WEIGHTS_0"])
            weights = weights / np.maximum(weights.sum(1), 1e-9)[:, None]
            mixed = np.einsum("nk,nkij->nij", weights, bones[joints])
            p = ll.accessor(self.document, self.blob, a["POSITION"])
            n = ll.accessor(self.document, self.blob, a["NORMAL"])
            points.append(np.einsum("nij,nj->ni", mixed[:, :3, :3], p) + mixed[:, :3, 3])
            m = np.einsum("nij,nj->ni", mixed[:, :3, :3], n)
            normals.append(m / np.maximum(np.linalg.norm(m, axis=1), 1e-9)[:, None])
        return points, normals


#: The form of each hat: the radius and the height over the top of the head for each ring (m).
HATS = {
    # A soft hat with a brim (mũ tai bèo).
    "bucket": [(0.0, 0.012), (0.075, 0.008), (0.1, -0.03), (0.105, -0.075), (0.17, -0.125)],
    # A nón lá: a cone of leaves.
    "non_la": [(0.0, 0.075), (0.11, -0.012), (0.215, -0.095), (0.2, -0.1)],
    # The helmet of a motorbike: a half shell.
    "helmet": [(0.0, 0.026), (0.065, 0.014), (0.104, -0.025), (0.12, -0.085), (0.117, -0.12)],
}


def hat_of(top: np.ndarray, form: str, color: str) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """A hat on the top of a head: the corners, their normals, and the color."""
    rows = HATS[form]
    sides = 12
    points = np.array([[[r * math.sin(2 * math.pi * k / sides), y, (1.12 if form == "bucket" else 1.0) * r * math.cos(2 * math.pi * k / sides)]
                        for k in range(sides)] for r, y in rows]) + top
    faces = []
    for i in range(len(rows) - 1):
        for k in range(sides):
            a, b, c, d = points[i][k], points[i][(k + 1) % sides], points[i + 1][k], points[i + 1][(k + 1) % sides]
            if i > 0:
                faces.append([a, c, b])
            faces.append([b, c, d])
    corners = np.array(faces).reshape(-1, 3)
    out = corners - (top + np.array([0.0, -0.1, 0.0]))
    normals = out / np.linalg.norm(out, axis=1)[:, None]
    rgb = np.array([int(color[i:i + 2], 16) / 255.0 for i in (1, 3, 5)])
    return corners, normals, np.append(rgb, 0.0)


def driver(rules: dict, crank: dict | None) -> tuple[Surface, dict]:
    """The surface of a driver in the place of the vehicle, and the facts (the largest distance of a hand or
    a foot from its place). "scale" makes a smaller person: the pose is that of the full size, and then the
    person and the place get smaller."""
    scale = float(rules.get("scale", 1.0))
    if scale != 1.0:
        rules = rules | {k: [v / scale for v in rules[k]] for k in ("hips", "hands", "feet") if k in rules}
        surface, facts = driver({k: v for k, v in rules.items() if k != "scale"}, crank)
        surface.points = [p * scale for p in surface.points]
        surface.ways = [w * scale for w in surface.ways]
        return surface, {"away_m": round(facts["away_m"] * scale, 3)}
    document, blob = ll.read_glb(ASSETS / f"{rules['model']}.far.glb")
    person = Person(document, blob)
    hips = (person.place("thigh_l") + person.place("thigh_r")) / 2.0
    person.move(game(rules["hips"]) - hips)
    lean = float(rules.get("lean", 0.0))
    person.turn("spine_01", turn_x(lean))
    aside = math.radians(float(rules.get("aside", 0.0)))
    aside = np.array([[math.cos(aside), 0, math.sin(aside)], [0, 1, 0], [-math.sin(aside), 0, math.cos(aside)]])
    person.turn("neck_01", aside @ turn_x(-0.8 * lean + float(rules.get("look", 0.0))))
    away = 0.0
    left = 1.0 if person.place("thigh_l")[0] > 0 else -1.0
    for name, side in (("l", left), ("r", -left)):
        hand = game(rules["hands"])
        hand[0] = side * abs(hand[0])
        away = max(away, person.reach(f"upperarm_{name}", f"lowerarm_{name}", f"hand_{name}", hand,
                                      np.array([side * 0.9, -1.0, -0.4])))
    phases = PHASES if crank else 1
    feet = {}
    for name in ("l", "r"):
        feet[name] = person.at[person.index[f"foot_{name}"]][:3, :3].copy()
    poses = []
    for phase in range(phases):
        pose = person.copy()
        turn = 2.0 * math.pi * phase / phases
        for name, side in (("l", left), ("r", -left)):
            if crank:
                pedal = turn_x(math.degrees(turn)) @ crank["pedals"][0 if side > 0 else 1] + crank["at"]
            else:
                pedal = game(rules["feet"])
                pedal[0] = side * abs(pedal[0])
            # The ankle is over the heel, and the ball of the foot is on the pedal. At the
            # bottom the toe goes down, so that the leg is long enough.
            down = turn_x(18.0 - 16.0 * (pedal - crank["at"])[1] / 0.17) if crank else np.eye(3)
            ankle = pedal + down @ np.array([0.0, 0.085, -0.12 if crank else 0.0])
            away = max(away, pose.reach(f"thigh_{name}", f"calf_{name}", f"foot_{name}", ankle,
                                          np.array([side * float(rules.get("knees", 0.12)), 0.5, 1.0])))
            i = pose.index[f"foot_{name}"]
            pose.turn(f"foot_{name}", down @ feet[name] @ np.linalg.inv(pose.at[i][:3, :3]))
        poses.append(pose.surface())
    # A point goes around with the crank: its mean, and the first wave.
    count = len(poses[0][0])
    means = [sum(p[0][k] for p in poses) / phases for k in range(count)]
    normals = [sum(p[1][k] for p in poses) for k in range(count)]
    waves = []
    for k in range(count):
        a = sum(poses[f][0][k] * math.cos(2 * math.pi * f / phases) for f in range(phases)) * 2.0 / phases if crank else np.zeros_like(means[k])
        b = sum(poses[f][0][k] * math.sin(2 * math.pi * f / phases) for f in range(phases)) * 2.0 / phases if crank else np.zeros_like(means[k])
        waves.append(np.concatenate([a, b], axis=1))
    node = next(n for n in document["nodes"] if "mesh" in n and "skin" in n)
    parts, clouds = [], {}
    head = []
    for k, primitive in enumerate(document["meshes"][node["mesh"]]["primitives"]):
        a = primitive["attributes"]
        material = document["materials"][primitive["material"]]
        if material["name"] in rules.get("leave_out", ["eyes", "hole"]):
            continue
        surface = material.get("pbrMetallicRoughness", {})
        base = np.tile(np.array(surface.get("baseColorFactor", [1.0] * 4)[:3]), (len(means[k]), 1))
        if "COLOR_0" in a:
            base = base * ll.accessor(document, blob, a["COLOR_0"])[:, :3]
        if "baseColorTexture" in surface:
            pixels = np.asarray(image_of(document, blob, surface["baseColorTexture"]).convert("RGB").resize((128, 128), Image.Resampling.BOX), dtype=float) / 255.0
            uv = np.mod(ll.accessor(document, blob, a["TEXCOORD_0"]), 1.0)
            place = np.minimum((uv * 128).astype(np.int64), 127)
            base = base * linear(pixels)[place[:, 1], place[:, 0]]
        for words, color in rules.get("colors", {}).items():
            if words in material["name"]:
                rgb = linear(np.array([int(color[i:i + 2], 16) / 255.0 for i in (1, 3, 5)]))
                base = rgb * (base.mean(1) / max(base.mean(), 1e-6))[:, None]
        if "sandals" in material["name"]:
            # The straps of a sandal are too thin for this level: over the sole the color is the skin.
            height = ll.accessor(document, blob, a["POSITION"])[:, 1]
            base[height > height.min() + SOLE_M] = linear(np.array(SKIN))
        name = f"{k}"
        clouds[name] = (cKDTree(means[k]), srgb(base), waves[k])
        faces = ll.accessor(document, blob, primitive["indices"]).astype(np.int64).reshape(-1, 3)
        m = normals[k] / np.maximum(np.linalg.norm(normals[k], axis=1), 1e-9)[:, None]
        parts += ll.split("driver", name, np.round(means[k], 6), faces, m)
        head.append(means[k])
    parts = [p for p in parts if float(p.size().max()) >= 0.03]
    parts = ll.without_hidden(parts, {"driver": np.eye(4)}, 64, {})
    out = Surface()
    hat = 0
    top = max(np.concatenate(head).tolist(), key=lambda p: p[1])
    crown = np.concatenate(head)
    crown = crown[crown[:, 1] > top[1] - 0.05]
    if rules.get("hat"):
        middle = np.array([crown[:, 0].mean(), top[1], crown[:, 2].mean() - 0.005])
        corners, n, color = hat_of(middle, *rules["hat"])
        out.add(corners, n, color)
        hat = len(corners) // 3
    mesh = ll.Mesh(parts, 8, {})
    mesh.reduce(int(rules["triangles"]) - hat)
    for part, corners, n in mesh.results():
        tree, colors, ways = clouds[part.material]
        p = corners.reshape(-1, 3)
        near, which = tree.query(p, k=3)
        w = 1.0 / np.maximum(near, 1e-4)
        w /= w.sum(1)[:, None]
        color = np.concatenate([np.einsum("nk,nkc->nc", w, colors[which]), np.zeros((len(p), 1))], axis=1)
        out.add(p, n.reshape(-1, 3), color, None, np.einsum("nk,nkc->nc", w, ways[which]))
    return out, {"away_m": round(away, 3)}


# --- the goods --------------------------------------------------------------------------------

def rgb_of(color: str) -> np.ndarray:
    return np.array([int(color[i:i + 2], 16) / 255.0 for i in (1, 3, 5)])


def slab(low, high, color: str) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """A box between two corners (the axes of World): its corners, normals, and color."""
    a, b = np.array(low, dtype=float), np.array(high, dtype=float)
    corners, normals = [], []
    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        for side in (0, 1):
            square = []
            for su, sv in ((0, 0), (1, 0), (1, 1), (0, 1)):
                p = np.zeros(3)
                p[axis], p[u], p[v] = (a, b)[side][axis], (a, b)[su][u], (a, b)[sv][v]
                square.append(p)
            n = np.zeros(3)
            n[axis] = 1.0 if side else -1.0
            order = (0, 1, 2, 0, 2, 3) if side else (0, 2, 1, 0, 3, 2)
            corners += [game(square[i]) for i in order]
            normals += [game(n)] * 6
    return np.array(corners), np.array(normals), np.append(rgb_of(color), 0.0)


def nearest_place(points: np.ndarray, to: np.ndarray) -> np.ndarray:
    """The place on the triangles that is nearest to a point (a grid of places on each triangle: some mm are not important)."""
    a, b, c = (points.reshape(-1, 3, 3)[:, i] for i in range(3))
    n = 24
    u, v = (g.reshape(-1) for g in np.meshgrid(np.arange(n + 1) / n, np.arange(n + 1) / n))
    keep = u + v <= 1.0 + 1e-9
    places = a[:, None] + (b - a)[:, None] * u[keep][None, :, None] + (c - a)[:, None] * v[keep][None, :, None]
    places = places.reshape(-1, 3)
    return places[np.argmin(((places - to) ** 2).sum(axis=1))]


def hold_mirrors(body: Surface) -> int:
    """The mid level of a car has mirrors with no arm: they floated 0.1 m to 0.2 m beside the door (seen in PT-91 on 2026-12-25).
    The inner side of such a mirror goes to the door and becomes a small foot. The number of the mirrors with a new foot."""
    held = 0
    whole = max(float(np.abs(points[:, 0]).max()) for points in body.points)
    for k, points in enumerate(body.points):
        names, corner = np.unique(np.round(points, 3), axis=0, return_inverse=True)
        faces = corner.reshape(-1, 3)
        root = np.arange(len(names))
        while True:
            low = root[faces].min(axis=1)
            new = root.copy()
            np.minimum.at(new, faces.reshape(-1), np.repeat(low, 3))
            new = new[new]
            if (new == root).all():
                break
            root = new
        parts = root[corner.reshape(-1)]
        for part in np.unique(parts):
            mine = parts == part
            x = np.abs(points[mine, 0])
            if mine.sum() > 600 or x.max() < 0.93 * whole or x.min() < 0.5 * whole:
                continue
            middle = (points[mine].min(axis=0) + points[mine].max(axis=0)) / 2.0
            door = nearest_place(points[~mine], middle)
            far = np.linalg.norm(points - door, axis=1)
            if not 0.03 < far[mine].min() < 0.4:
                continue
            inner = mine & (far < far[mine].min() + 0.4 * (far[mine].max() - far[mine].min()))
            moved = points.copy()
            # The foot goes 1 cm into the door, and it is thinner than the mirror.
            moved[inner] = door + (door - middle) / np.linalg.norm(door - middle) * 0.01 + (points[inner] - points[inner].mean(axis=0)) * 0.5
            body.points[k] = points = moved
            held += 1
    return held


def goods(rules: dict) -> Surface:
    """One arrangement of loads (R20): each item with its place, its turn, and its paint, and the straps. "with": persons
    in the vehicle (plan 0038, R12), each at a place and with a turn."""
    out = Surface()
    for person in rules.get("with", []):
        surface, _ = driver({k: v for k, v in person.items() if k not in ("at", "turn")}, None)
        a = math.radians(float(person.get("turn", 0.0)))
        turn = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]])
        for points, normals, colors in zip(surface.points, surface.normals, surface.colors):
            out.add(points @ turn.T + game(person["at"]), normals @ turn.T, colors)
    for item in rules.get("items", []):
        document, blob = ll.read_glb(ASSETS / f"{item['load']}.far.glb")
        at = ll.globals_of(document)
        turn = np.eye(4)
        # turn: around the vertical; lie: around the axis to the right (the front goes up); side: around the front.
        for degrees, axis in ((item.get("side", 0.0), 2), (-item.get("lie", 0.0), 0), (item.get("turn", 0.0), 1)):
            c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
            m = np.eye(4)
            i, j = (axis + 1) % 3, (axis + 2) % 3
            m[i, i], m[i, j], m[j, i], m[j, j] = c, -s, s, c
            turn = m @ turn
        if "long" in item:
            # A longer one of the same load: pipes of 6 m from the bundle of 3.9 m.
            turn = turn @ np.diag([1.0, 1.0, float(item["long"]), 1.0])
        turn[:3, 3] = game(item["at"])
        paint = rgb_of(item.get("paint", "#ffffff"))
        for i, node in enumerate(document["nodes"]):
            if "mesh" not in node:
                continue
            part = surface_of(document, blob, i, turn @ at[i])
            for points, normals, colors in zip(part.points, part.normals, part.colors):
                color = np.append(colors[0][:3] * (paint if colors[0][3] > 0.5 else 1.0), 0.0)
                out.add(points, normals, color)
    for strap in rules.get("straps", []):
        # A strap goes over the goods at a place y, from side to side: x0, x1, the bottom, and the top.
        y, x0, x1, z0, z1 = strap[:5]
        color, wide, thick = (strap[5] if len(strap) > 5 else "#1f1e1d"), 0.02, 0.008
        for low, high in (((x0 - thick, y - wide, z0), (x0, y + wide, z1)), ((x1, y - wide, z0), (x1 + thick, y + wide, z1)),
                          ((x0 - thick, y - wide, z1), (x1 + thick, y + wide, z1 + thick))):
            out.add(*slab(low, high, color))
    return out


def folded(body: Surface, rules: dict) -> Surface:
    """The body with its roof folded behind the seat: without the bars that hold the roof, and with a roll of its cloth."""
    out = Surface()
    low, high = (np.array(v, dtype=float) for v in rules["bars"])
    for points, normals, colors in zip(body.points, body.normals, body.colors):
        faces = points.reshape(-1, 3, 3)
        world = np.stack([np.abs(faces[..., 0]), faces[..., 2], faces[..., 1]], axis=-1)
        bar = ((world >= low) & (world <= high)).all(axis=(1, 2))
        keep = np.repeat(~bar, 3)
        if keep.any():
            out.add(points[keep], normals[keep], colors[0])
    out.add(*slab(*rules["roll"], rules["color"]))
    return out


# --- a finished model (plan 0040) -------------------------------------------------------------

FINISHED = ll.ROOT / "assets" / "finished"
#: How much of the shade of the corners is in the color of a card (LOW_SHADE of tools/finish/finish.py).
CORNERS = 0.55


def finished_facts(model_id: str) -> dict:
    """The facts of a model with a finished surface (tools/finish/finish.py), or {}."""
    path = FINISHED / "finished.json"
    return json.loads(path.read_text(encoding="utf-8"))["models"].get(model_id, {}) if path.exists() else {}


def finished_sources(model_id: str) -> list[Path]:
    return [FINISHED / f"{model_id}.near.{name}" for name in ("glb", "color.png", "shine.png")]


def finished_body(model_id: str, thing: int = 1) -> tuple[Surface, np.ndarray, bytes]:
    """The near form of a finished model with one of its things: its surface, the number of the part of each triangle, and
    its color picture with the shade of the corners. The alpha of the picture is the part of the paint."""
    near, color_path, shine_path = finished_sources(model_id)
    document, blob = ll.read_glb(near)
    primitive = document["meshes"][0]["primitives"][0]
    a = primitive["attributes"]
    faces = ll.accessor(document, blob, primitive["indices"]).astype(np.int64).reshape(-1, 3)
    marks = (np.abs(ll.accessor(document, blob, a["TEXCOORD_1"])) + 0.03).astype(int)[faces[:, 0]]
    shows = (marks[:, 1] == 0) | (marks[:, 1] == thing)
    corners = faces[shows].reshape(-1)
    out = Surface()
    out.add(ll.accessor(document, blob, a["POSITION"])[corners].astype(float), ll.accessor(document, blob, a["NORMAL"])[corners].astype(float),
            [1.0, 1.0, 1.0, 1.0], ll.accessor(document, blob, a["TEXCOORD_0"])[corners].astype(float))
    color = np.asarray(Image.open(color_path).convert("RGBA"), dtype=float) / 255.0
    shade = np.asarray(Image.open(shine_path).convert("RGB").resize(color.shape[1::-1], Image.BILINEAR), dtype=float)[:, :, :1] / 255.0
    color[:, :, :3] = srgb(linear(color[:, :, :3]) * (1.0 - CORNERS * (1.0 - shade)))
    data = io.BytesIO()
    Image.fromarray(np.round(color * 255.0).astype(np.uint8), "RGBA").save(data, "PNG")
    return out, marks[shows, 0], data.getvalue()


def make_finished(model_id: str, rules: dict, file: "File") -> tuple[list, list | None, bytes, dict, dict | None]:
    """For make(): the finished body with its wheels (with its first thing, and with its second one), its picture, the facts,
    and the crank. The game takes the body from assets/finished/, so that the file has only the places of the wheels."""
    made = finished_facts(model_id)
    body, part_of, picture = finished_body(model_id)
    crank = None
    number = 0
    for k, part in enumerate(made["parts"]):
        pivot = np.array(part["at"], dtype=float)
        if part["kind"] == 1:
            file.node(f"wheel_{number}", pivot, None, False)
            number += 1
        elif part["kind"] == 2:
            file.node("crank", pivot, None, False)
            own = Surface()
            own.add(body.points[0][np.repeat(part_of == k, 3)] - pivot, body.normals[0][np.repeat(part_of == k, 3)], [1.0, 1.0, 1.0, 1.0])
            crank = {"at": pivot, "pedals": pedals_of(own)}
    opened = [(finished_body(model_id, 2)[0], np.zeros(3))] if len(made["things"]) > 1 else None
    # The triangles of the low form have the wheels and the crank in them.
    return [(body, np.zeros(3))], opened, picture, {"body": made["low"]["triangles"], "wheels": 0, "drivers": [], "wheel_radius": made["radius"]}, crank


# --- a vehicle --------------------------------------------------------------------------------

def pedals_of(surface: Surface) -> list[np.ndarray]:
    """The middle of each pedal of a crank (the outer parts), the one with x > 0 first."""
    points = np.concatenate(surface.points)
    out = []
    for side in (1.0, -1.0):
        x = points[:, 0] * side
        outer = points[x > x.max() - 0.075]
        out.append((outer.min(0) + outer.max(0)) / 2.0)
    return out


def with_wheels(body: Surface, wheels: list[tuple[Surface, np.ndarray]], marks: list[float]) -> Surface:
    """The body with its wheels and its crank in one surface."""
    out = Surface()
    for name in ("points", "normals", "colors", "uvs", "ways", "turns"):
        setattr(out, name, list(getattr(body, name)))
    for (surface, pivot), mark in zip(wheels, marks):
        out.add_wheel(surface, pivot, mark)
    return out


def make(model_id: str, rules: dict) -> tuple[dict[str, bytes], dict]:
    """The files of a vehicle, and its facts."""
    file = File()
    rows = []
    bare = None
    if rules.get("finished"):
        still, bare, picture, facts, crank = make_finished(model_id, rules, file)
        body = still[0][0]
    else:
        document, blob = ll.read_glb(ASSETS / f"{model_id}{rules.get('body', '.mid')}.glb")
        at = ll.globals_of(document)
        root = next(i for i, n in enumerate(document["nodes"]) if n.get("name") == model_id)
        body = surface_of(document, blob, root, at[root])
        if "body_triangles" in rules:
            body = fewer(body, int(rules["body_triangles"]))
        if rules.get("hold_mirrors"):
            hold_mirrors(body)
        picture = None
        for material in document["materials"]:
            surface = material.get("pbrMetallicRoughness", {})
            if "baseColorTexture" in surface:
                rgb = image_of(document, blob, surface["baseColorTexture"]).convert("RGB")
                metal = image_of(document, blob, surface["metallicRoughnessTexture"]).convert("RGB").split()[2]
                rgba = Image.merge("RGBA", (*rgb.split(), metal.point(lambda v: 255 if v > 127 else 0)))
                data = io.BytesIO()
                rgba.save(data, "PNG", optimize=True)
                picture = data.getvalue()
        # The wheels and the crank, from the level of "wheels".
        document, blob = ll.read_glb(ASSETS / f"{model_id}{rules.get('wheels', '.far')}.glb")
        at = ll.globals_of(document)
        still = [(body, np.zeros(3))]
        facts = {"body": body.triangles(), "wheels": 0, "drivers": []}
        crank = None
        marks: list[float] = []
        small: dict[bytes, Surface] = {}
        for i, node in enumerate(document["nodes"]):
            if "mesh" not in node or node.get("name") == model_id:
                continue
            pivot = at[i][:3, 3].copy()
            frame = at[i].copy()
            frame[:3, 3] = 0.0
            surface = surface_of(document, blob, i, frame)
            if node["name"].startswith("crank"):
                crank = {"at": pivot, "pedals": pedals_of(surface)}
                still.append((surface, pivot))
                marks.append(CRANK)
                facts["crank"] = surface.triangles()
                continue
            key = np.round(np.concatenate(surface.points), 3).tobytes()
            if key in small:
                surface = small[key]
            elif "wheel_triangles" in rules:
                surface = small[key] = fewer(surface, int(rules["wheel_triangles"]))
            still.append((surface, pivot))
            marks.append(WHEEL)
            facts["wheels"] += surface.triangles()
            facts["wheel_radius"] = round(max(float(np.ptp(np.concatenate(surface.points)[:, 1])) / 2.0, 0.05), 4)
        # The wheels and the crank are in the mesh of the body: a vehicle near me is one draw call, not three or four.
        file.node("body", np.zeros(3), with_wheels(body, still[1:], marks), picture is not None)
        # Their places: a node with no mesh for each.
        number = 0
        for (_, pivot), mark in zip(still[1:], marks):
            file.node("crank" if mark == CRANK else f"wheel_{number}", pivot, None, False)
            number += mark == WHEEL
    most = 0
    for k, one in enumerate(rules.get("drivers", [])):
        surface, more = driver(one, crank if one.get("pedals") else None)
        file.node(f"driver_{k}", np.zeros(3), surface, False, bool(one.get("pedals")))
        facts["drivers"].append({"model": one["model"], "triangles": surface.triangles(), **more})
        most = max(most, surface.triangles())
        rows.append([*still, (surface, np.zeros(3))])
    # Plan 0037, R18: the same person in the front seat, while the vehicle waits.
    for k, one in enumerate(rules.get("still", [])):
        surface, more = driver(one, None)
        file.node(f"still_{k}", np.zeros(3), surface, False)
        facts.setdefault("still", []).append({"model": one["model"], "triangles": surface.triangles(), **more})
    # Plan 0037, R20: the goods. With some of them the roof of a xích lô is folded.
    fold = rules.get("fold")
    bare = bare or still
    if fold:
        document, blob = ll.read_glb(ASSETS / f"{model_id}{rules.get('body', '.mid')}.glb")
        frames = ll.globals_of(document)
        opened = folded(surface_of(document, blob, root, frames[root], (fold["material"],)), fold)
        file.node("body_open", np.zeros(3), with_wheels(opened, still[1:], marks), False)
        bare = [(opened, np.zeros(3)), *still[1:]]
    if rules.get("loads"):
        rows = rows or [still]
    first_driver = rows[0][len(still):] if rows else []
    for k, one in enumerate(rules.get("loads", [])):
        surface = goods(one)
        file.node(f"load_{k}", np.zeros(3), surface, False)
        every = np.concatenate(surface.points)
        around = np.concatenate([every, np.concatenate(body.points)])
        facts.setdefault("loads", []).append({
            "name": one["name"], "triangles": surface.triangles(), "open": bool(one.get("open")), "part": float(one.get("part", 1.0)),
            # The box of the vehicle with its goods: its width, its height, and its two ends (the front is +).
            "size": [round(2.0 * float(np.abs(around[:, 0]).max()), 3), round(float(around[:, 1].max()), 3), round(float(np.ptp(around[:, 2])), 3)],
            "middle": round(float(around[:, 2].max() + around[:, 2].min()) / 2.0, 3)})
        rows.append([*(bare if one.get("open") else still), (surface, np.zeros(3)), *first_driver])
    points = np.concatenate(body.points)
    facts["size"] = [round(float(v), 3) for v in (np.ptp(points[:, 0]), points[:, 1].max(), np.ptp(points[:, 2]))]
    middle = points[(np.abs(points[:, 0]) < 0.25)]
    top = middle[:, 1].max()
    over = middle[middle[:, 1] > top - 0.02]
    file.node("roof", np.array([0.0, top, (over[:, 2].min() + over[:, 2].max()) / 2.0]), None, False)
    facts["triangles"] = facts["body"] + facts["wheels"] + facts.get("crank", 0) + most
    files = {f"{model_id}.low.glb": file.bytes()}
    if picture is not None and not rules.get("finished"):
        files[f"{model_id}_body.png"] = picture
    files[f"{model_id}_card.png"], files[f"{model_id}_card_normal.png"], facts["card"] = card(rows or [still], picture, float(rules["card_px_per_m"]), bool(rules.get("finished")))
    return files, facts


def people(rules: dict) -> tuple[dict[str, bytes], dict]:
    """One file with some persons who stay in a place (plan 0037, R19): a node for each of them. A row with "with"
    is some persons in one node: the ones who ride with the rider of a motorbike (R13). It can also have goods
    behind the rider ("items" and "straps", plan 0038, R7). Rows with "with" get a far picture, with one row for each."""
    file = File()
    facts = {"people": []}
    rows = []
    for one in rules["people"]:
        away = 0.0
        every = Surface()
        for person in one.get("with", [one]):
            surface, more = driver(person, None)
            away = max(away, more["away_m"])
            for name in ("points", "normals", "colors", "uvs", "ways", "turns"):
                getattr(every, name).extend(getattr(surface, name))
        if "items" in one:
            carried = goods({k: v for k, v in one.items() if k != "with"})
            for name in ("points", "normals", "colors", "uvs", "ways", "turns"):
                getattr(every, name).extend(getattr(carried, name))
        file.node(one["name"], np.zeros(3), every, False)
        rows.append([(every, np.zeros(3))])
        facts["people"].append({"name": one["name"], "count": len(one.get("with", [one])), "triangles": every.triangles(), "away_m": away}
                               | ({"load": True} if "items" in one else {}) | {k: one[k] for k in ("part", "school", "model") if k in one})
    facts["triangles"] = max(p["triangles"] for p in facts["people"]) if "with" in rules["people"][0] \
        else sum(p["triangles"] for p in facts["people"])
    files = {f"{rules['file']}.low.glb": file.bytes()}
    if "with" in rules["people"][0]:
        name = rules["file"]
        files[f"{name}_card.png"], files[f"{name}_card_normal.png"], facts["card"] = card(rows, None, PEOPLE_PX_PER_M)
    return files, facts


# --- the cards --------------------------------------------------------------------------------

def draw(points: np.ndarray, normals: np.ndarray, colors: np.ndarray, uvs: np.ndarray, picture, turn: float,
         width: int, height: int, per_m: float) -> tuple[np.ndarray, np.ndarray]:
    """The triangles from one direction with no perspective: the color with the cover, and the normal with the paint."""
    c, s = math.cos(turn), math.sin(turn)
    x = (points[:, 0] * c - points[:, 2] * s) * per_m + width / 2.0
    y = height - points[:, 1] * per_m
    z = points[:, 0] * s + points[:, 2] * c
    color = np.zeros((height, width, 4))
    normal = np.zeros((height, width, 4))
    depth = np.full((height, width), -1e9)
    toward = np.array([s, 0.0, c])
    for k in range(0, len(points), 3):
        ax, bx, cx = x[k:k + 3]
        ay, by, cy = y[k:k + 3]
        x0, x1 = max(0, int(min(ax, bx, cx))), min(width - 1, int(max(ax, bx, cx)) + 1)
        y0, y1 = max(0, int(min(ay, by, cy))), min(height - 1, int(max(ay, by, cy)) + 1)
        area = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if x1 < x0 or y1 < y0 or abs(area) < 1e-9:
            continue
        px, py = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        u = ((by - cy) * (px - cx) + (cx - bx) * (py - cy)) / area
        v = ((cy - ay) * (px - cx) + (ax - cx) * (py - cy)) / area
        w = 1.0 - u - v
        far = u * z[k] + v * z[k + 1] + w * z[k + 2]
        window = depth[y0:y1 + 1, x0:x1 + 1]
        seen = (u >= -1e-6) & (v >= -1e-6) & (w >= -1e-6) & (far > window)
        if not seen.any():
            continue
        mix = np.stack([u[seen], v[seen], w[seen]], axis=1)
        window[seen] = far[seen]
        rgba = mix @ colors[k:k + 3]
        if picture is not None and uvs[k:k + 3].any():
            at = mix @ uvs[k:k + 3]
            h, wide = picture.shape[:2]
            rgba = picture[np.clip((at[:, 1] * h).astype(int), 0, h - 1), np.clip((at[:, 0] * wide).astype(int), 0, wide - 1)]
        n = mix @ normals[k:k + 3]
        n = np.where((n @ toward)[:, None] < 0.0, -n, n)
        n /= np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]
        paint = rgba[:, 3:]
        color[y0:y1 + 1, x0:x1 + 1][seen] = np.concatenate([rgba[:, :3], np.ones((len(n), 1))], axis=1)
        normal[y0:y1 + 1, x0:x1 + 1][seen] = np.concatenate([n * 0.5 + 0.5, paint], axis=1)
    return color, normal


def smaller(image: np.ndarray, cover: np.ndarray, last: np.ndarray | None, finer: int = FINER) -> np.ndarray:
    """The mean of each square of "finer" pixels, only of the pixels that show something. The last channel is "last"."""
    h, w = image.shape[0] // finer, image.shape[1] // finer
    square = image.reshape(h, finer, w, finer, 4).transpose(0, 2, 1, 3, 4).reshape(h, w, -1, 4)
    weight = cover.reshape(h, finer, w, finer).transpose(0, 2, 1, 3).reshape(h, w, -1)
    total = weight.sum(2)
    out = (square * weight[..., None]).sum(2) / np.maximum(total, 1e-9)[..., None]
    if last is not None:
        out[..., 3] = total / (finer * finer)
    # The color goes past the edge, so that the small pictures of the mipmaps have no dark edge.
    empty = total <= 0.0
    for _ in range(6):
        if not empty.any():
            break
        around, count = np.zeros((h, w, 4)), np.zeros((h, w))
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            there = np.roll(~empty, (dy, dx), (0, 1))
            around += np.roll(out, (dy, dx), (0, 1)) * there[..., None]
            count += there
        fill = empty & (count > 0)
        alpha = out[..., 3].copy()
        out[fill] = around[fill] / count[fill][:, None]
        if last is not None:
            out[..., 3] = alpha
        empty &= ~fill
    return out


def in_steps(picture: np.ndarray) -> np.ndarray:
    """Plan 0040: the colors of a card in steps of 8 of 255. The marks of a finished surface do not show 40 m away, and the card is
    in the start pack of the web."""
    out = picture.copy()
    out[..., :3] = np.round(picture[..., :3] * 255.0 / 8.0) * 8.0 / 255.0
    return out


def card(pieces: list[list[tuple[Surface, np.ndarray]]], picture: bytes | None, per_m: float, steps: bool = False) -> tuple[bytes, bytes, dict]:
    """The two pictures of a vehicle: the surfaces of each row (a driver) with their places."""
    image = np.asarray(Image.open(io.BytesIO(picture)).convert("RGBA"), dtype=float) / 255.0 if picture else None
    every = np.concatenate([np.concatenate(s.points) + at for row in pieces for s, at in row])
    reach = float(np.hypot(every[:, 0], every[:, 2]).max())
    wide = int(math.ceil(2.04 * reach * per_m / 4.0)) * 4
    high = int(math.ceil(1.03 * float(every[:, 1].max()) * per_m / 4.0)) * 4
    colors = np.zeros((high * len(pieces), wide * VIEWS, 4))
    # The light of a far vehicle needs no fine picture: half the size, a quarter of the bytes (the start pack of the web, 2026-12-26).
    normals = np.zeros((high * len(pieces) // NORMALS, wide * VIEWS // NORMALS, 4))
    for r, row in enumerate(pieces):
        points = np.concatenate([np.concatenate(s.points) + s_ways(s) + at for s, at in row])
        parts = [np.concatenate([np.concatenate(getattr(s, name)) for s, _ in row]) for name in ("normals", "colors", "uvs")]
        for j in range(VIEWS):
            color, normal = draw(points, *parts, image, 2.0 * math.pi * j / VIEWS, wide * FINER, high * FINER, per_m * FINER)
            cover = color[..., 3]
            colors[r * high:(r + 1) * high, j * wide:(j + 1) * wide] = smaller(color, cover, cover)
            h, w = high // NORMALS, wide // NORMALS
            normals[r * h:(r + 1) * h, j * w:(j + 1) * w] = smaller(normal, cover, None, FINER * NORMALS)
    out = []
    for data in (colors, normals):
        data = in_steps(data) if steps else data
        file = io.BytesIO()
        Image.fromarray(np.round(np.clip(data, 0.0, 1.0) * 255.0).astype(np.uint8), "RGBA").save(file, "PNG", optimize=True)
        out.append(file.getvalue())
    return out[0], out[1], {"size": [round(wide / per_m, 4), round(high / per_m, 4)], "views": VIEWS, "rows": len(pieces)}


def s_ways(surface: Surface) -> np.ndarray:
    """The points of a person that pedals, with the crank in its first place."""
    return np.concatenate(surface.ways)[:, :3]


def taxi_sign() -> bytes:
    """The sign on the roof of a taxi."""
    from PIL import ImageDraw, ImageFont  # noqa: PLC0415
    image = Image.new("RGB", (128, 48), "#f4f0d8")
    pen = ImageDraw.Draw(image)
    pen.rectangle((2, 2, 125, 45), outline="#2c4f86", width=3)
    font = ImageFont.truetype(str(ll.ROOT / "assets" / "fonts" / "BeVietnamPro-Bold.ttf"), 34)
    pen.text((64, 24), "TAXI", font=font, fill="#1d2f52", anchor="mm")
    file = io.BytesIO()
    image.save(file, "PNG", optimize=True)
    return file.getvalue()


class File:
    """A GLB with some nodes: a surface for each."""

    def __init__(self) -> None:
        self.blob = bytearray()
        self.views, self.accessors, self.meshes, self.nodes = [], [], [], []

    def _add(self, data: np.ndarray, kind: str, width: str, target: int, limits=False) -> int:
        while len(self.blob) % 4:
            self.blob.append(0)
        raw = data.astype(kind).tobytes()
        self.views.append({"buffer": 0, "byteOffset": len(self.blob), "byteLength": len(raw), "target": target})
        self.blob.extend(raw)
        entry = {"bufferView": len(self.views) - 1, "componentType": {"<f4": 5126, "<u2": 5123, "u1": 5121}[kind], "count": len(data), "type": width}
        if kind == "u1":
            entry["normalized"] = True
        if limits:
            entry["min"], entry["max"] = data.astype("<f4").min(0).tolist(), data.astype("<f4").max(0).tolist()
        self.accessors.append(entry)
        return len(self.accessors) - 1

    def node(self, name: str, at: np.ndarray, surface: Surface | None, picture: bool, moves=False) -> None:
        node = {"name": name, "translation": [round(float(c), 5) for c in at]}
        if surface is not None:
            node["mesh"] = self._mesh(name, surface, picture, moves)
        self.nodes.append(node)

    def _mesh(self, name: str, surface: Surface, picture: bool, moves: bool) -> int:
        points, normals = np.concatenate(surface.points), np.concatenate(surface.normals)
        colors, uvs, ways = np.concatenate(surface.colors), np.concatenate(surface.uvs), np.concatenate(surface.ways)
        turns = np.round(np.concatenate(surface.turns), 5)
        turned = bool(turns.any())
        colors = np.round(np.clip(colors, 0.0, 1.0) * 255.0)
        key = np.concatenate([np.round(points, 5), np.round(normals, 2), colors, np.round(uvs, 5), turns], axis=1) + 0.0
        _, first, index = np.unique(key, axis=0, return_index=True, return_inverse=True)
        a = {"POSITION": self._add(np.round(points[first], 5), "<f4", "VEC3", 34962, True),
             "NORMAL": self._add(np.round(normals[first], 4), "<f4", "VEC3", 34962)}
        if picture or turned:
            a["TEXCOORD_0"] = self._add(np.round(uvs[first], 5), "<f4", "VEC2", 34962)
        if turned or not picture:
            a["COLOR_0"] = self._add(colors[first], "u1", "VEC4", 34962)
        if turned:
            a["TEXCOORD_1"] = self._add(turns[first], "<f4", "VEC2", 34962)
        if moves:
            w = np.round(ways[first], 5)
            zero = np.zeros((len(first), 2))
            a["TEXCOORD_0"] = self._add(zero, "<f4", "VEC2", 34962)
            a["TEXCOORD_1"] = self._add(zero, "<f4", "VEC2", 34962)
            a["TEXCOORD_2"] = self._add(w[:, 0:2], "<f4", "VEC2", 34962)
            a["TEXCOORD_3"] = self._add(w[:, 2:4], "<f4", "VEC2", 34962)
            a["TEXCOORD_4"] = self._add(w[:, 4:6], "<f4", "VEC2", 34962)
            a["TEXCOORD_5"] = self._add(zero, "<f4", "VEC2", 34962)
        self.meshes.append({"name": name, "primitives": [{"attributes": a, "indices": self._add(index.reshape(-1, 1), "<u2", "SCALAR", 34963)}]})
        return len(self.meshes) - 1

    def bytes(self) -> bytes:
        while len(self.blob) % 4:
            self.blob.append(0)
        document = {"asset": {"version": "2.0", "generator": "tools/world/wide_level.py"}, "scene": 0,
                    "scenes": [{"name": "Scene", "nodes": list(range(len(self.nodes)))}], "nodes": self.nodes, "meshes": self.meshes,
                    "accessors": self.accessors, "bufferViews": self.views, "buffers": [{"byteLength": len(self.blob)}]}
        return ll.glb_bytes(document, bytes(self.blob))


# --- the run ----------------------------------------------------------------------------------

def sources(model_id: str, rules: dict) -> list[Path]:
    if "people" in rules:
        persons = [person for one in rules["people"] for person in one.get("with", [one])]
        names = {f"{person['model']}.far.glb" for person in persons}
        names |= {f"{item['load']}.far.glb" for one in rules["people"] for item in one.get("items", [])}
        return [ASSETS / n for n in sorted(names)]
    names = set() if rules.get("finished") else {f"{model_id}{rules.get('body', '.mid')}.glb", f"{model_id}{rules.get('wheels', '.far')}.glb"}
    names |= {f"{one['model']}.far.glb" for one in rules.get("drivers", []) + rules.get("still", [])}
    names |= {f"{item['load']}.far.glb" for one in rules.get("loads", []) for item in one.get("items", [])}
    names |= {f"{person['model']}.far.glb" for one in rules.get("loads", []) for person in one.get("with", [])}
    return [ASSETS / n for n in sorted(names)] + (finished_sources(model_id) + [FINISHED / f"{model_id}.low.glb"] if rules.get("finished") else [])


def key_of(model_id: str, rules: dict) -> str:
    digest = hashlib.sha256(f"{VERSION} {json.dumps(rules, sort_keys=True)}".encode("utf-8"))
    for path in sources(model_id, rules):
        digest.update(path.read_bytes())
    return digest.hexdigest()


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("ids", nargs="*")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args(argv)
    config = json.loads(CONFIG.read_text(encoding="utf-8"))
    models = config["vehicles"] | {i: {"file": i, "people": rows} for i, rows in config.get("people", {}).items()}
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.exists() else {"models": {}}
    problems = []
    for model_id, rules in models.items():
        if args.ids and model_id not in args.ids:
            continue
        key = key_of(model_id, rules)
        entry = manifest["models"].get(model_id, {})
        files = entry.get("files", {})
        old = entry.get("key") != key or not files or any(
            not (ASSETS / n).exists() or hashlib.sha256((ASSETS / n).read_bytes()).hexdigest() != h for n, h in files.items())
        if args.check:
            if old:
                problems.append(f"{model_id}: its sources, its rules, or its files changed: run tools/world/wide_level.py")
            continue
        if not args.force and not old:
            continue
        files, facts = people(rules) if "people" in rules else make(model_id, rules)
        for name, data in files.items():
            (ASSETS / name).write_bytes(data)
            if name.endswith(".glb"):
                fetch.write_import(ASSETS / name)
            elif "_card" in name:
                fetch._write_import(ASSETS / name, CARD_PARAMS, HEAD)
            else:
                fetch._write_import(ASSETS / name, PICTURE_PARAMS, HEAD)
        manifest["models"][model_id] = {"key": key, "files": {n: hashlib.sha256(d).hexdigest() for n, d in files.items()}, **facts}
        if "people" in rules:
            print(f"{model_id}: {facts['people']}", flush=True)
            continue
        print(f"{model_id}: {facts['triangles']} triangles (body {facts['body']}, wheels {facts['wheels']}), "
              f"{', '.join(f'{len(d) / 1024:.0f}' for d in files.values())} KB, {facts['drivers']}, {facts['card']}", flush=True)
    sign = taxi_sign()
    if args.check:
        if not (ASSETS / SIGN).exists():
            problems.append(f"{SIGN} is not there: run tools/world/wide_level.py")
        for problem in problems:
            print(problem, file=sys.stderr)
        if not problems:
            print(f"The files of {len(config['vehicles'])} vehicles and of {len(config.get('people', {}))} groups of people are what wide_level.py makes.")
        return 1 if problems else 0
    manifest = {"note": "The files of the vehicles of the traffic (plan 0037, R16): tools/world/wide_level.py makes them.",
                "models": {m: manifest["models"][m] for m in models if m in manifest["models"]}}
    if not (ASSETS / SIGN).exists() or args.force:
        (ASSETS / SIGN).write_bytes(sign)
        fetch._write_import(ASSETS / SIGN, PICTURE_PARAMS, HEAD)
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

"""The heavy model of a finished model (plan 0040, R1): a GLB of the repository, or a drawing of this folder.

The axes are the axes of a GLB: x to the left, y up, z to the front. Each part is a surface that holds
together, in the frame of its node, with the node, the role of its material, and its normals.
"""

from __future__ import annotations

import importlib
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "world"))
sys.path.insert(0, str(Path(__file__).resolve().parent))

import low_level as ll  # noqa: E402


def from_drawing(points: np.ndarray) -> np.ndarray:
    """A point of a drawing (x right, y front, z up) in the axes of a GLB."""
    return np.stack([-points[..., 0], points[..., 2], points[..., 1]], axis=-1)


def to_blender(points: np.ndarray) -> np.ndarray:
    return np.stack([points[..., 0], -points[..., 2], points[..., 1]], axis=-1)


def soft_normals(points: np.ndarray, faces: np.ndarray, sharp: float) -> np.ndarray:
    """The normal of each corner: the mean of the triangles at its point that turn less than "sharp" degrees."""
    keys = np.round(points / 1e-5).astype(np.int64)
    _, same = np.unique(keys, axis=0, return_inverse=True)
    welded = same.reshape(-1)[faces]
    a, b, c = (points[faces[:, i]] for i in range(3))
    flat = np.cross(b - a, c - a)
    unit = flat / np.maximum(np.linalg.norm(flat, axis=1), 1e-15)[:, None]
    around: dict[int, list[int]] = {}
    for f, row in enumerate(welded.tolist()):
        for i in set(row):
            around.setdefault(i, []).append(f)
    limit = np.cos(np.radians(sharp))
    out = np.empty((len(faces), 3, 3))
    for f, row in enumerate(welded.tolist()):
        for k, i in enumerate(row):
            near = np.array(around[i])
            chosen = near[unit[near] @ unit[f] >= limit]
            n = flat[chosen].sum(0) if len(chosen) else unit[f]
            out[f, k] = n / max(np.linalg.norm(n), 1e-15)
    return out


def load(rules: dict) -> tuple[list, dict[str, np.ndarray]]:
    """The parts (low_level.Part) and the frame of each node (4 x 4)."""
    if "glb" in rules:
        document, blob = ll.read_glb(ROOT / rules["glb"])
        parts, frames = ll.parts_of(document, blob, False)
        for part in parts:
            # At the middle of a round cap a normal of the file can look to the inside: the light makes a black dot there.
            a, b, c = (part.points[part.faces[:, i]] for i in range(3))
            flat = np.cross(b - a, c - a)
            wrong = (part.corner_normals * flat[:, None]).sum(2) < 0.1 * np.linalg.norm(flat, axis=1)[:, None]
            if wrong.any():
                part.corner_normals[wrong] = soft_normals(part.points, part.faces, 60.0)[wrong]
        return parts, frames
    surfaces, places = importlib.import_module(rules["drawing"]).draw()
    frames = {}
    for name, place in places.items():
        frames[name] = np.eye(4)
        frames[name][:3, 3] = from_drawing(place)
    parts = []
    for node, role, points, faces, sharp in surfaces:
        p = from_drawing(points) - frames[node][:3, 3]
        a, b, c = (p[faces[:, i]] for i in range(3))
        faces = faces[np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-12]
        parts.append(ll.Part(node, role, p, faces, soft_normals(p, faces, sharp), None))
    return parts, frames


def sources(rules: dict) -> list[Path]:
    return [ROOT / rules["glb"]] if "glb" in rules else [Path(__file__).resolve().parent / (rules["drawing"] + ".py")]


def pieces(parts: list, frames: dict, wheels: dict) -> list[dict]:
    """What bake.py needs of each part: its corners in the axes of Blender, and the values at each corner."""
    out = []
    for part in parts:
        at = ll.moved(part.points[part.faces].reshape(-1, 3), frames[part.node])
        place = to_blender(at)
        low, high = place.min(0), place.max(0)
        half = np.maximum((high - low) / 2, 1e-4)
        wheel = part.node in wheels
        axle = place - to_blender(frames[part.node][:3, 3])
        normals = to_blender(part.corner_normals.reshape(-1, 3) @ frames[part.node][:3, :3].T)
        out.append({"role": part.material, "wheel": wheel, "corners": place.reshape(-1, 3, 3), "normals": normals.reshape(-1, 3, 3),
                    "own": (place - (low + high) / 2) / half, "axle": axle if wheel else np.zeros_like(place),
                    "ground": np.full(len(place), 0.10) if wheel else place[:, 2]})
    return out

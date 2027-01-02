"""Puts the materials of a heavy model on pictures (plan 0040, R1). finish.py calls it.

The heavy model is a GLB: its nodes are the parts that move, and its materials are the roles. Each
role gets a recipe of data/look/finish.json. Cycles puts the color, the shine, the metal, the shade of
the corners, and the relief on one picture each, with a place of its own for each surface. The result
is a table: for each place of the picture, the point in the model and the values there. forms.py puts
these values on the forms of the game.

Cycles uses the CPU and a fixed count of threads, so the same input gives the same pictures.
"""

from __future__ import annotations

import math
import sys
import time
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))

import recipes  # noqa: E402

THREADS = 4
#: The distance of the shade in the corners (m).
SHADE_M = 0.30


def unwrap(objects: list, angle: float = 66.0, margin: float = 0.0015) -> None:
    """A place on the picture for each surface, with no surface over another one."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
        if not o.data.uv_layers:
            o.data.uv_layers.new(name="UVMap")
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(angle), island_margin=margin, area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def mesh_of(name: str, corners: np.ndarray, normals: np.ndarray):
    """An object with one triangle for each three corners (n, 3, 3), and with the normals of the corners."""
    n = len(corners)
    points, index = np.unique(np.round(corners.reshape(-1, 3), 6), axis=0, return_inverse=True)
    index = index.reshape(-1, 3)
    # Blender stops on a triangle that has one point two times: such a triangle gets its own three points, 0.02 mm apart.
    thin = np.nonzero((index[:, 0] == index[:, 1]) | (index[:, 1] == index[:, 2]) | (index[:, 2] == index[:, 0]))[0]
    if len(thin):
        own = corners[thin] + np.array([[0.0, 0.0, 0.0], [2e-5, 0.0, 0.0], [0.0, 2e-5, 2e-5]])
        index[thin] = len(points) + np.arange(3 * len(thin)).reshape(-1, 3)
        points = np.concatenate([points, own.reshape(-1, 3)])
    mesh = bpy.data.meshes.new(name)
    mesh.vertices.add(len(points))
    mesh.vertices.foreach_set("co", points.astype("f4").reshape(-1))
    mesh.loops.add(3 * n)
    mesh.loops.foreach_set("vertex_index", index.reshape(-1).astype("i4"))
    mesh.polygons.add(n)
    mesh.polygons.foreach_set("loop_start", np.arange(0, 3 * n, 3, dtype="i4"))
    mesh.update(calc_edges=True)
    mesh.polygons.foreach_set("use_smooth", np.ones(n, dtype=bool))
    mesh.normals_split_custom_set(normals.reshape(-1, 3).tolist())
    mesh.update()
    o = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(o)
    return o


def values_on(mesh, pieces: list[dict]) -> None:
    """The values that the recipes read, at each corner of the mesh."""
    for name, width in (("own", 3), ("axle", 3), ("wheel", 1), ("ground", 1)):
        values = np.concatenate([p[name].reshape(-1, width) if name != "wheel" else np.full((3 * len(p["corners"]), 1), float(p["wheel"])) for p in pieces])
        attribute = mesh.attributes.new(name, "FLOAT_VECTOR" if width == 3 else "FLOAT", "CORNER")
        attribute.data.foreach_set("vector" if width == 3 else "value", values.astype("f4").reshape(-1))


def uvs_of(o) -> np.ndarray:
    out = np.empty(2 * len(o.data.loops), "f4")
    o.data.uv_layers[0].data.foreach_get("uv", out)
    return out.reshape(-1, 3, 2).astype("f8")


def start() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.use_denoising = False
    scene.cycles.seed = 0
    scene.cycles.use_animated_seed = False
    scene.render.threads_mode = "FIXED"
    scene.render.threads = THREADS
    scene.world = bpy.data.worlds.new("world")
    scene.world.light_settings.distance = SHADE_M


def bake(pieces: list[dict], looks: dict, all_recipes: dict, size: int, samples: dict) -> dict:
    """The pictures of a heavy model. "pieces": for each part {"role", "wheel" (bool), "corners", "normals", "own", "axle",
    "ground"}, in the axes of Blender. Gives {"uv", "color", "bare" (the color with a black paint), "shine", "relief", "shade"}."""
    start()
    scene = bpy.context.scene
    corners = np.concatenate([p["corners"] for p in pieces])
    normals = np.concatenate([p["normals"] for p in pieces])
    o = mesh_of("heavy", corners, normals)
    mesh = o.data
    values_on(mesh, pieces)
    keys = [(p["role"], int(p.get("look", 0))) for p in pieces]
    names = sorted(set(keys))
    made = {}
    for key in names:
        look = looks[key[0]]
        material = bpy.data.materials.new("%s %d" % key)
        made[key] = recipes.make(material, {**all_recipes[look["recipe"]], **look.get("numbers", {})}, {**look, "seed": look.get("seed", 0.0) + 7.3 * key[1]})
        mesh.materials.append(material)
    index = np.concatenate([np.full(len(p["corners"]), names.index(k), dtype="i4") for p, k in zip(pieces, keys)])
    mesh.polygons.foreach_set("material_index", index)
    unwrap([o])
    out = {"uv": uvs_of(o)}
    # The color goes out over the edge of each surface: a place at an edge never reads the empty part of the picture.
    scene.render.bake.margin = 6
    scene.render.bake.margin_type = "EXTEND"
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    for name in ("color", "bare", "shine", "relief", "shade"):
        t = time.time()
        picture = bpy.data.images.new(name, size, size, alpha=True, float_buffer=True)
        picture.colorspace_settings.name = "Non-Color"
        scene.cycles.samples = int(samples["color" if name == "bare" else name])
        for m in made.values():
            tree = m["tree"]
            target = tree.nodes.get("TARGET") or tree.nodes.new("ShaderNodeTexImage")
            target.name = "TARGET"
            target.image = picture
            tree.nodes.active = target
            m["paint"].outputs[0].default_value = (0.0, 0.0, 0.0, 1.0) if name == "bare" else (1.0, 1.0, 1.0, 1.0)
            if name in ("color", "bare", "shine"):
                tree.links.new(m["shine" if name == "shine" else "color"], m["flat"].inputs[0])
                tree.links.new(m["flat"].outputs[0], m["out"])
            else:
                tree.links.new(m["surface"], m["out"])
        if name == "relief":
            bpy.ops.object.bake(type="NORMAL", normal_space="OBJECT", use_clear=True)
        else:
            bpy.ops.object.bake(type="AO" if name == "shade" else "EMIT", use_clear=True)
        values = np.empty(size * size * 4, "f4")
        picture.pixels.foreach_get(values)
        # The first row of a picture of Blender is its lowest row: v goes up, as the place on the picture.
        out[name] = values.reshape(size, size, 4)[:, :, :3].copy()
        bpy.data.images.remove(picture)
        print(f"  {name}: {time.time() - t:.0f} s", flush=True)
    return out


def places(corners: list[np.ndarray], normals: list[np.ndarray], margin: float) -> list[np.ndarray]:
    """The place on one picture for some pieces: (n, 3, 2) for each. Two pieces never touch here, also when they have the same points."""
    start()
    # A grid of places around the middle, so that the numbers stay small.
    side = math.ceil(math.sqrt(len(corners)))
    apart = [c + 4.0 * np.array([i % side - side // 2, i // side - side // 2, 0.0]) for i, c in enumerate(corners)]
    o = mesh_of("pieces", np.concatenate(apart), np.concatenate(normals))
    unwrap([o], margin=margin)
    uvs, out, at = uvs_of(o), [], 0
    for c in corners:
        out.append(uvs[at:at + len(c)])
        at += len(c)
    return out

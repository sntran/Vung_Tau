"""Pictures of a heavy model with its recipes, without a bake (to look at a drawing while I make it).

    python tools/finish/view.py xich_lo OUT_FOLDER [--hide=roof_up] [--paint=#4f6a80] [--views=side,front]
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bake  # noqa: E402
import heavy  # noqa: E402
import recipes  # noqa: E402

#: The place of the eye and the point that it looks at (the axes of Blender: the front is -y).
VIEWS = {"side": ((4.2, 0.0, 1.0), (0, 0, 0.72), 42), "front": ((0.7, -4.2, 1.25), (0, 0, 0.72), 42), "angle": ((2.3, -2.7, 1.45), (0, -0.05, 0.68), 40),
         "back": ((-2.2, 2.9, 1.6), (0, 0.1, 0.65), 40), "near": ((1.25, -1.5, 1.25), (0, -0.35, 0.70), 42)}


def main(argv: list[str]) -> None:
    name, folder = argv[0], Path(argv[1])
    options = dict(a[2:].split("=", 1) for a in argv[2:])
    folder.mkdir(parents=True, exist_ok=True)
    data = json.loads((heavy.ROOT / "data/look/finish.json").read_text(encoding="utf-8"))
    rules = data["models"][name]
    parts, frames = heavy.load(rules)
    parts = [p for p in parts if p.node not in options.get("hide", "").split(",")]
    print(sum(len(p.faces) for p in parts), "triangles")
    bake.start()
    scene = bpy.context.scene
    groups: dict[str, list] = {}
    for piece in heavy.pieces(parts, frames, rules["wheels"]):
        groups.setdefault(piece["role"], []).append(piece)
    for role, some in groups.items():
        o = bake.mesh_of(role, np.concatenate([p["corners"] for p in some]), np.concatenate([p["normals"] for p in some]))
        bake.values_on(o.data, some)
        look = rules["looks"][role]
        material = bpy.data.materials.new(role)
        made = recipes.make(material, {**data["recipes"][look["recipe"]], **look.get("numbers", {})}, look)
        made["paint"].outputs[0].default_value = recipes.srgb(options.get("paint", "#4f6a80"))
        made["tree"].links.new(made["surface"], made["out"])
        o.data.materials.append(material)
    bpy.ops.mesh.primitive_plane_add(size=60)
    ground = bpy.data.materials.new("ground")
    ground.use_nodes = True
    ground.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.16, 0.16, 0.16, 1)
    ground.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
    bpy.context.object.data.materials.append(ground)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle, sun.data.color = 4.0, 0.01, (1.0, 0.95, 0.86)
    sun.rotation_euler = (math.radians(38), math.radians(20), math.radians(40))
    scene.collection.objects.link(sun)
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.52, 0.66, 1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.75
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.view_settings.view_transform = "AgX"
    scene.render.resolution_x, scene.render.resolution_y = int(options.get("width", 900)), int(options.get("height", 680))
    scene.cycles.samples = int(options.get("samples", 24))
    scene.cycles.use_denoising = True
    for view in options.get("views", "side,front,angle,back").split(","):
        eye, at, lens = VIEWS[view]
        camera.location = eye
        camera.rotation_euler = (Vector(at) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
        camera.data.lens = lens
        scene.render.filepath = str(folder / f"{view}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main(sys.argv[1:])

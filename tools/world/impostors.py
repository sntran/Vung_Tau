#!/usr/bin/env python3
"""Makes the impostor of each model of World with "impostor": true (plan 0023, R8).

    python tools/world/impostors.py            # the pictures that are not there or are old
    python tools/world/impostors.py --force    # all pictures again
    python tools/world/impostors.py --check    # make them again and compare (CI)

Blender 5.2.3 as a Python module (tools/trees/requirements.txt) renders the
near level of the model (assets/world/ID.glb) from 8 directions, as the
impostors of the trees (plan 0020, D3). A model with no near level in the
game (a rider of the traffic, plan 0032) renders its mid level (ID.mid.glb).
A person renders in the pose of its skeleton (the pose "ride" of a rider),
not in the pose of its skin (standing):

- ID_impostor.png: the color of the game material of each role (sRGB, with
  no light), and the cover in the alpha. The paint is white: the game
  multiplies it by the paint color of each model.
- ID_impostor_normal.png: the normal in the axes of the model in Godot
  (x, y, z to 0..1), and the paint in the alpha (1 where the paint shows).

Column j shows the model turned by -360 * j / 8 degrees: column 0 shows the
front (+Z in Godot). The base of the model is at the bottom middle of each
cell. assets/world/impostors.json has the size of the cell of each model.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import shutil
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

import worldfiles as wf  # noqa: E402

MATERIALS = ROOT / "data" / "world" / "materials.json"
MANIFEST = wf.ASSETS / "impostors.json"
VIEWS = 8
CELL_PX = 128
SAMPLES = 16
VERSION = 1


def file_hash(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def role_colors(materials: dict) -> dict:
    """The color of each role (sRGB 0..1) and if it is paint."""

    def material_of(role: str) -> str:
        if role in materials["roles"]:
            return materials["roles"][role]
        for pattern, name in materials.get("patterns", {}).items():
            if pattern.endswith("*") and role.startswith(pattern[:-1]):
                return name
        return ""

    def color(role: str):
        name = material_of(role)
        if not name:
            raise SystemExit(f"ERROR: the role \"{role}\" has no material in {MATERIALS}")
        values = materials["materials"][name]
        if values.get("hidden"):
            return None
        hex_ = values.get("color", "#FFFFFF").lstrip("#")
        rgb = tuple(int(hex_[i : i + 2], 16) / 255.0 for i in (0, 2, 4))
        # The game keeps the color of the GLB for "keep", and for the colors,
        # the maps, and the mean colors of people ("texture", "vertex_mean").
        keep = any(bool(values.get(k, False)) for k in ("keep", "texture", "vertex_mean"))
        return rgb, bool(values.get("paint", False)), keep

    return color


# --- Blender -------------------------------------------------------------------


def _bpy():
    import bpy  # noqa: PLC0415

    return bpy


def reset_scene():
    bpy = _bpy()
    bpy.ops.wm.read_factory_settings(use_empty=True)


def render_setup(width: int, height: int):
    bpy = _bpy()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = SAMPLES
    sc.cycles.use_adaptive_sampling = False
    sc.cycles.use_denoising = False
    sc.cycles.seed = 1
    sc.cycles.max_bounces = 0
    sc.cycles.filter_width = 1.0
    sc.render.film_transparent = True
    sc.render.resolution_x = width
    sc.render.resolution_y = height
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.image_settings.color_depth = "8"
    sc.view_settings.view_transform = "Raw"
    sc.view_settings.look = "None"
    sc.display_settings.display_device = "sRGB"
    sc.render.threads_mode = "FIXED"
    sc.render.threads = 1
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.0
    sc.world = world


def emission(name: str, rgb=None, mode: str = "color"):
    """An emission material: a flat color, the normal of the model, or white (the paint mask)."""
    bpy = _bpy()
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for node in list(nt.nodes):
        nt.nodes.remove(node)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    if mode == "color":
        # The view transform is Raw: the sRGB values go to the picture as they are.
        em.inputs["Color"].default_value = (*rgb, 1.0)
    else:
        # The normal in the axes of the object (Blender), to Godot: (x, z, -y).
        coords = nt.nodes.new("ShaderNodeTexCoord")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(coords.outputs["Normal"], sep.inputs[0])
        neg = nt.nodes.new("ShaderNodeMath")
        neg.operation = "MULTIPLY"
        neg.inputs[1].default_value = -1.0
        nt.links.new(sep.outputs[1], neg.inputs[0])
        comb = nt.nodes.new("ShaderNodeCombineXYZ")
        nt.links.new(sep.outputs[0], comb.inputs[0])
        nt.links.new(sep.outputs[2], comb.inputs[1])
        nt.links.new(neg.outputs[0], comb.inputs[2])
        ma = nt.nodes.new("ShaderNodeVectorMath")
        ma.operation = "MULTIPLY_ADD"
        ma.inputs[1].default_value = (0.5, 0.5, 0.5)
        ma.inputs[2].default_value = (0.5, 0.5, 0.5)
        nt.links.new(comb.outputs[0], ma.inputs[0])
        nt.links.new(ma.outputs[0], em.inputs["Color"])
    return m


def source_emission(name: str, source):
    """An emission material with the base color of the material of the GLB (its
    texture, or its color): for a role whose material of the game keeps the
    material of the GLB ("keep": the parts part_*, plan 0026, D4; "texture" and
    "vertex_mean": the skin, the clothes, and the helmet of a person). With the
    flat color of the table, the impostors of the round bush and of the flowers
    were white (report 0026, the sheet of S2 on Low), and so were the riders."""
    m = emission(name, (1.0, 1.0, 1.0))
    if source is None or source.node_tree is None:
        return m
    bsdf = next((n for n in source.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return m
    nt = m.node_tree
    em = next(n for n in nt.nodes if n.type == "EMISSION")
    base = bsdf.inputs["Base Color"]
    if not base.is_linked:
        # A color socket holds linear values; the view transform is Raw, so the
        # picture needs the sRGB values.
        em.inputs["Color"].default_value = (*(_to_srgb(c) for c in base.default_value[:3]), 1.0)
        return m
    node = base.links[0].from_node
    if node.type != "TEX_IMAGE" or node.image is None or bsdf.inputs["Alpha"].is_linked:
        bpy = _bpy()
        bpy.data.materials.remove(m)
        return graph_emission(name, source)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = node.image
    # The sRGB values of the texture go to the picture as they are (Raw view).
    tex.image.colorspace_settings.name = "Non-Color"
    vector = node.inputs["Vector"]
    if vector.is_linked and vector.links[0].from_node.type == "UVMAP":
        uv = nt.nodes.new("ShaderNodeUVMap")
        uv.uv_map = vector.links[0].from_node.uv_map
        nt.links.new(uv.outputs[0], tex.inputs["Vector"])
    nt.links.new(tex.outputs["Color"], em.inputs["Color"])
    return m


def graph_emission(name: str, source):
    """An emission material with the nodes of the material of the GLB that give
    its base color and its alpha: the colors at the points of a garment of a
    person (Color Attribute), a map times the color of the order (Mix: the
    hair), and the alpha of a map (the edges of the hair, the eyebrows). The
    nodes give linear values, and the picture needs sRGB values (the view
    transform is Raw): a gamma of 1 / 2.2 comes before the emission."""
    m = source.copy()
    m.name = name
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0
    gamma = nt.nodes.new("ShaderNodeGamma")
    gamma.inputs["Gamma"].default_value = 1.0 / 2.2
    nt.links.new(bsdf.inputs["Base Color"].links[0].from_socket, gamma.inputs["Color"])
    nt.links.new(gamma.outputs[0], em.inputs["Color"])
    shader = em.outputs[0]
    alpha = bsdf.inputs["Alpha"]
    if alpha.is_linked:
        mix = nt.nodes.new("ShaderNodeMixShader")
        clear = nt.nodes.new("ShaderNodeBsdfTransparent")
        nt.links.new(alpha.links[0].from_socket, mix.inputs["Fac"])
        nt.links.new(clear.outputs[0], mix.inputs[1])
        nt.links.new(em.outputs[0], mix.inputs[2])
        shader = mix.outputs[0]
    nt.nodes.remove(bsdf)
    nt.links.new(shader, out.inputs["Surface"])
    return m


def _to_srgb(c: float) -> float:
    return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1.0 / 2.4) - 0.055


def source_glb(model_id: str) -> Path:
    """The level that the impostor shows: the near level, else the mid level."""
    near = wf.ASSETS / f"{model_id}.glb"
    return near if near.exists() else wf.ASSETS / f"{model_id}.mid.glb"


def import_model(glb: Path):
    """The model as one mesh object, with the transforms of its nodes and the
    pose of its skeleton applied."""
    bpy = _bpy()
    bpy.ops.import_scene.gltf(filepath=str(glb))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for obj in meshes:
        if any(m.type == "ARMATURE" for m in obj.modifiers):
            # The mesh in the pose of its skeleton, with its materials.
            posed = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph), preserve_all_data_layers=True,
                                                    depsgraph=depsgraph)
            obj.modifiers.clear()
            obj.data = posed
    for obj in meshes:
        matrix = obj.matrix_world.copy()
        if obj.data.users > 1:
            obj.data = obj.data.copy()
        obj.data.transform(matrix)
        if matrix.determinant() < 0.0:
            obj.data.flip_normals()
        obj.parent = None
        obj.matrix_world.identity()
    for obj in list(bpy.context.scene.objects):
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    model = bpy.context.view_layer.objects.active
    return model


def render_to(path: Path):
    bpy = _bpy()
    from PIL import Image  # noqa: PLC0415

    tmp = str(path) + ".tmp.png"
    bpy.context.scene.render.filepath = tmp
    bpy.ops.render.render(write_still=True)
    img = Image.open(tmp)
    img.load()
    os.remove(tmp)
    return img


def make_impostor(model_id: str, color_of, out_dir: Path) -> dict:
    bpy = _bpy()
    from mathutils import Vector  # noqa: PLC0415
    from PIL import Image  # noqa: PLC0415

    reset_scene()
    render_setup(CELL_PX * VIEWS, CELL_PX)
    model = import_model(source_glb(model_id))
    points = [v.co for v in model.data.vertices]
    radius = max(math.hypot(p.x, p.y) for p in points)
    low = min(p.z for p in points)
    high = max(p.z for p in points)
    size = max(2.0 * radius, high - low) * 1.02

    # The materials of the game, the paint mask, and the normal.
    colors, masks = [], []
    for slot in model.material_slots:
        role = slot.material.name.split(".")[0] if slot.material else ""
        found = color_of(role)
        if found is None:
            colors.append(None)
            masks.append(None)
            continue
        rgb, paint, keep = found
        if keep and not paint:
            colors.append(source_emission(f"c_{role}", slot.material))
        else:
            colors.append(emission(f"c_{role}", (1.0, 1.0, 1.0) if paint else rgb))
        masks.append(emission(f"m_{role}", (1.0, 1.0, 1.0) if paint else (0.0, 0.0, 0.0)))
    normal = emission("normal", mode="normal")
    hidden = [i for i, c in enumerate(colors) if c is None]
    if hidden:
        import bmesh  # noqa: PLC0415

        bm = bmesh.new()
        bm.from_mesh(model.data)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in hidden], context="FACES")
        bm.to_mesh(model.data)
        bm.free()

    copies = [model]
    for j in range(1, VIEWS):
        copy = model.copy()
        bpy.context.scene.collection.objects.link(copy)
        copies.append(copy)
    for j, obj in enumerate(copies):
        # The glTF import gives the quaternion mode: the turn needs the Euler mode.
        obj.rotation_mode = "XYZ"
        obj.rotation_euler = (0.0, 0.0, -2.0 * math.pi * j / VIEWS)
        obj.scale = (1.0 / size, 1.0 / size, 1.0 / size)
        obj.location = (j + 0.5, 0.0, -low / size)

    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    cam.ortho_scale = float(VIEWS)
    cam.clip_start = 0.01
    cam.clip_end = 1000.0
    cam_obj = bpy.data.objects.new("c", cam)
    bpy.context.scene.collection.objects.link(cam_obj)
    cam_obj.location = Vector((VIEWS / 2.0, -50.0, 0.5))
    cam_obj.rotation_euler = (math.pi / 2.0, 0.0, 0.0)
    bpy.context.scene.camera = cam_obj

    def set_materials(table):
        for i, slot in enumerate(model.material_slots):
            if table[i] is not None:
                slot.link = "DATA"
                slot.material = table[i]

    set_materials(colors)
    color_img = render_to(out_dir / "c.png")
    set_materials(masks)
    mask_img = render_to(out_dir / "m.png")
    set_materials([normal if c is not None else None for c in colors])
    normal_img = render_to(out_dir / "n.png")

    r, g, b, _a = normal_img.split()
    paint = mask_img.split()[0]
    normal_rgba = Image.merge("RGBA", (r, g, b, paint))
    color_path = out_dir / f"{model_id}_impostor.png"
    normal_path = out_dir / f"{model_id}_impostor_normal.png"
    color_img.save(color_path, optimize=False)
    normal_rgba.save(normal_path, optimize=False)
    return {"size": round(size, 4), "views": VIEWS, "cell_px": CELL_PX}


# --check: as the trees (tools/trees/build.py), a picture at a quarter of its
# size can differ in this part of its pixels by more than CHECK_STEP of 255:
# another processor rounds some edge pixels in another way.
CHECK_PIXELS = 0.01
CHECK_STEP = 24


def make_finished(model_id: str, out_dir: Path) -> dict:
    """Plan 0040, D5: the impostor of a model with a finished surface, from its near form and its pictures."""
    import numpy as np  # noqa: PLC0415
    from PIL import Image  # noqa: PLC0415
    import io  # noqa: PLC0415
    import wide_level as wl  # noqa: PLC0415

    body, _, picture = wl.finished_body(model_id)
    points, normals, colors, uvs = body.points[0].copy(), body.normals[0], np.ones((len(body.points[0]), 4)), body.uvs[0]
    points[:, 1] -= points[:, 1].min()
    size = max(2.0 * float(np.hypot(points[:, 0], points[:, 2]).max()), float(points[:, 1].max())) * 1.02
    image = np.asarray(Image.open(io.BytesIO(picture)).convert("RGBA"), dtype=float) / 255.0
    rows = [[], []]
    for j in range(VIEWS):
        color, normal = wl.draw(points, normals, colors, uvs, image, 2.0 * math.pi * j / VIEWS, CELL_PX * wl.FINER, CELL_PX * wl.FINER, CELL_PX * wl.FINER / size)
        cover = color[..., 3]
        rows[0].append(wl.smaller(color, cover, cover))
        rows[1].append(wl.smaller(normal, cover, None))
    for some, name in zip(rows, ("_impostor.png", "_impostor_normal.png")):
        Image.fromarray(np.round(np.clip(np.concatenate(some, axis=1), 0.0, 1.0) * 255.0).astype(np.uint8), "RGBA").save(out_dir / (model_id + name), optimize=False)
    return {"size": round(size, 4), "views": VIEWS, "cell_px": CELL_PX}


def source_hash(model_id: str) -> str:
    """The hash of the level that the impostor shows, or of the files of its near form (plan 0040)."""
    import wide_level as wl  # noqa: PLC0415

    if not wl.finished_facts(model_id):
        return file_hash(source_glb(model_id))
    return hashlib.sha256("".join(file_hash(p) for p in wl.finished_sources(model_id)).encode("utf-8")).hexdigest()


def compare_picture(made: Path, kept: Path) -> str:
    """The problem of a kept picture against the made one, or ""."""
    import numpy as np  # noqa: PLC0415
    from PIL import Image  # noqa: PLC0415

    if not kept.exists():
        return "it is not in assets/world/"
    a = np.asarray(Image.open(made), dtype=np.int16)
    b = np.asarray(Image.open(kept), dtype=np.int16)
    if a.shape != b.shape:
        return "the size is different"
    h, w = (a.shape[0] // 4) * 4, (a.shape[1] // 4) * 4
    small_a = a[:h, :w].reshape(h // 4, 4, w // 4, 4, -1).mean(axis=(1, 3))
    small_b = b[:h, :w].reshape(h // 4, 4, w // 4, 4, -1).mean(axis=(1, 3))
    part = float((np.abs(small_a - small_b) > CHECK_STEP).any(axis=-1).mean())
    return f"{part * 100.0:.2f} % of the pixels are different" if part > CHECK_PIXELS else ""


## The import of the pictures: no lossy compression (the normal and the paint
## mask are data), and mipmaps for the far cards.
IMPORT_PARAMS = {"compress/mode": "0", "mipmaps/generate": "true", "process/fix_alpha_border": "true"}


def write_import(path: Path) -> None:
    import_path = path.with_name(path.name + ".import")
    if import_path.exists():
        return
    lines = ["[remap]", "", 'importer="texture"', 'type="CompressedTexture2D"', "", "[params]", ""]
    lines += [f"{key}={value}" for key, value in IMPORT_PARAMS.items()]
    import_path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def white_problem(model_id: str) -> str:
    """A problem when the impostor is white where it has no paint: its colors
    were lost (report 0026: the impostors of the round bush and of the flowers
    were white on Low, so the bush and the bed were white in the shot S2)."""
    from PIL import Image  # noqa: PLC0415

    color_path = wf.ASSETS / f"{model_id}_impostor.png"
    normal_path = wf.ASSETS / f"{model_id}_impostor_normal.png"
    if not color_path.exists() or not normal_path.exists():
        return ""
    color = Image.open(color_path).convert("RGBA")
    paint = Image.open(normal_path).convert("RGBA").split()[3]
    seen = white = 0
    rgba = color.tobytes()
    for i, p in enumerate(paint.tobytes()):
        r, g, b, a = rgba[4 * i : 4 * i + 4]
        if a > 128 and p < 128:
            seen += 1
            white += 1 if min(r, g, b) > 245 else 0
    if seen and white > WHITE_PART * seen:
        return f"{model_id}: the impostor is white where it has no paint ({100 * white // seen} %)"
    return ""


## The part of the impostor with no paint that can be white (a white part of a model).
WHITE_PART = 0.5


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--only", nargs="*")
    args = parser.parse_args(argv)

    # The vehicles of the traffic with their drivers have the cards of wide_level.py (plan 0037, R16).
    import wide_level as wl  # noqa: PLC0415

    wide = json.loads((ROOT / "data" / "world" / "wide_level.json").read_text(encoding="utf-8"))["vehicles"]
    models = [m for m in wf.load_orders() if m.get("impostor") and m["id"] not in wide]
    if args.only:
        models = [m for m in models if m["id"] in args.only]
    materials = json.loads(MATERIALS.read_text(encoding="utf-8"))
    color_of = role_colors(materials)
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.exists() else {"models": {}}
    script = file_hash(Path(__file__))
    materials_hash = file_hash(MATERIALS)
    problems = []
    changed = False
    for model in models:
        mid = model["id"]
        source = source_hash(mid)
        key = {"glb": source, "materials": materials_hash, "script": script, "version": VERSION}
        entry = manifest["models"].get(mid, {})
        fresh = all(entry.get(k) == v for k, v in key.items()) and all(
            (wf.ASSETS / f"{mid}{s}").exists() for s in ("_impostor.png", "_impostor_normal.png")
        )
        if fresh and not args.force and not args.check:
            continue
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)
            values = make_finished(mid, out) if wl.finished_facts(mid) else make_impostor(mid, color_of, out)
            files = {}
            for suffix in ("_impostor.png", "_impostor_normal.png"):
                files[mid + suffix] = file_hash(out / (mid + suffix))
            if args.check:
                for name in files:
                    problem = compare_picture(out / name, wf.ASSETS / name)
                    if problem:
                        problems.append(f"{name}: {problem}")
                # The hashes of the pictures can differ on another processor.
                kept = {k: v for k, v in entry.items() if k != "files"}
                if kept != {**key, **values}:
                    problems.append(f"{mid}: impostors.json is not what impostors.py makes")
                continue
            for name in files:
                shutil.copyfile(out / name, wf.ASSETS / name)
                write_import(wf.ASSETS / name)
        manifest["models"][mid] = {**key, **values, "files": files}
        changed = True
        print(f"{mid}: the impostor ({values['size']} m)")
    if args.check:
        for model in models:
            problem = white_problem(model["id"])
            if problem:
                problems.append(problem)
        for problem in problems:
            print(f"ERROR: {problem}")
        if problems:
            return 1
        print(f"The impostors of {len(models)} models are what impostors.py makes.")
        return 0
    for mid in list(manifest["models"]):
        if mid not in {m["id"] for m in models} and not args.only:
            del manifest["models"][mid]
            changed = True
    if changed:
        manifest["models"] = dict(sorted(manifest["models"].items()))
        manifest["note"] = "The impostors of the models of World (plan 0023, R8): tools/world/impostors.py makes them."
        MANIFEST.write_text(json.dumps(manifest, indent="\t") + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())

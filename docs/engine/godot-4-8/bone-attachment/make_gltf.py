"""Writes the glTF of the small project of F1 (docs/engine/godot-4-8.md).

Usage: python3 make_gltf.py bone_hat.gltf

The glTF has a skinned body with two bones, and a hat that is a child of the
bone "head" (at y 1.3). The import of Godot makes a BoneAttachment3D "head"
with the hat in it.
"""
import base64, json, struct, sys

out = sys.argv[1]
body = [(-0.2, 0.0, 0.0), (0.2, 0.0, 0.0), (0.0, 1.5, 0.0)]
joints = [(0, 0, 0, 0), (0, 0, 0, 0), (1, 0, 0, 0)]
weights = [(1.0, 0.0, 0.0, 0.0)] * 3
hat = [(-0.1, 0.0, 0.0), (0.1, 0.0, 0.0), (0.0, 0.1, 0.0)]
ibm = [
    [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],
    [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, -1.3, -0.05, 1],
]
data = b""
views = []
def add(blob, target=None):
    global data
    while len(data) % 4:
        data += b"\0"
    view = {"buffer": 0, "byteOffset": len(data), "byteLength": len(blob)}
    if target:
        view["target"] = target
    views.append(view)
    data += blob
    return len(views) - 1
v_body = add(b"".join(struct.pack("<3f", *p) for p in body), 34962)
v_joints = add(b"".join(struct.pack("<4B", *j) for j in joints), 34962)
v_weights = add(b"".join(struct.pack("<4f", *w) for w in weights), 34962)
v_hat = add(b"".join(struct.pack("<3f", *p) for p in hat), 34962)
v_ibm = add(b"".join(struct.pack("<16f", *m) for m in ibm))
def box(points):
    return [min(p[i] for p in points) for i in range(3)], [max(p[i] for p in points) for i in range(3)]
accessors = [
    {"bufferView": v_body, "componentType": 5126, "count": 3, "type": "VEC3", "min": box(body)[0], "max": box(body)[1]},
    {"bufferView": v_joints, "componentType": 5121, "count": 3, "type": "VEC4"},
    {"bufferView": v_weights, "componentType": 5126, "count": 3, "type": "VEC4"},
    {"bufferView": v_hat, "componentType": 5126, "count": 3, "type": "VEC3", "min": box(hat)[0], "max": box(hat)[1]},
    {"bufferView": v_ibm, "componentType": 5126, "count": 2, "type": "MAT4"},
]
gltf = {
    "asset": {"version": "2.0", "generator": "make_gltf.py"},
    "scene": 0,
    "scenes": [{"nodes": [0, 1]}],
    "nodes": [
        {"name": "body", "mesh": 0, "skin": 0},
        {"name": "hip", "children": [2]},
        {"name": "head", "translation": [0.0, 1.3, 0.05], "children": [3]},
        {"name": "hat", "mesh": 1, "translation": [0.0, 0.1, 0.0]},
    ],
    "meshes": [
        {"name": "body", "primitives": [{"attributes": {"POSITION": 0, "JOINTS_0": 1, "WEIGHTS_0": 2}}]},
        {"name": "hat", "primitives": [{"attributes": {"POSITION": 3}}]},
    ],
    "skins": [{"joints": [1, 2], "inverseBindMatrices": 4}],
    "accessors": accessors,
    "bufferViews": views,
    "buffers": [{"byteLength": len(data), "uri": "data:application/octet-stream;base64," + base64.b64encode(data).decode()}],
}
with open(out, "w") as f:
    json.dump(gltf, f, indent=1)
    f.write("\n")

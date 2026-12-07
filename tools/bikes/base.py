"""The shapes of the parked motorbikes (tools/bikes/build.py runs this file first).

The axes are the axes of Blender: X to the left of the rider, -Y to the front,
Z up, in meters. The joints (their names, axes, and limits) come from the
template TEMPLATE, the near level of the scooter of World: the game moves and
turns the joints of a model in the same way for each scooter.
"""
import bpy, bmesh, math, sys, mathutils
from mathutils import Vector, Matrix

SRC = TEMPLATE  # noqa: F821 (build.py gives it)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
J = {o.name: o for o in bpy.data.objects}
for n in list(J):
    if '/' in n:
        bpy.data.objects.remove(J.pop(n))
ROOT = [o for o in J.values() if o.parent is None][0]

MATS = {}
NAMES = {}
def mat(name):
    if name not in MATS:
        MATS[name] = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    return MATS[name]

FA = Vector((0, -0.63, 0.28))   # front axle
RA = Vector((0, 0.60, 0.28))   # rear axle
STEER_TOP = Vector((0, -0.393, 0.703))
STEER_DIR = (FA - STEER_TOP).normalized()  # down the fork


def se(t, p):
    c, s = math.cos(t), math.sin(t)
    return math.copysign(abs(c) ** (2 / p), c), math.copysign(abs(s) ** (2 / p), s)


class Builder:
    def __init__(self):
        self.parts = {}  # joint -> list of (bm)

    def add(self, joint, bm):
        self.parts.setdefault(joint, []).append(bm)


B = Builder()


def new_bm():
    return bmesh.new()


def loft(rings, mats, cap0=True, cap1=True, smooth=True, subsurf=1, crease_rings=()):
    """rings: list of lists of Vector (same count, closed). mats: fn(center, normal)->name,
    evaluated on the cage (before the subdivision), so the color lines follow the cage."""
    me = bpy.data.meshes.new('tmp')
    verts = [v for r in rings for v in r]
    n = len(rings[0])
    faces = []
    for i in range(len(rings) - 1):
        for k in range(n):
            a = i * n + k; b = i * n + (k + 1) % n
            faces.append((a, b, b + n, a + n))
    if cap0:
        faces.append(tuple(reversed(range(n))))
    if cap1:
        faces.append(tuple((len(rings) - 1) * n + k for k in range(n)))
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    ob = bpy.data.objects.new('tmp', me)
    bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    names = []
    for p in me.polygons:
        nm = mats(Vector(p.center), Vector(p.normal)) if callable(mats) else mats
        if nm not in names:
            names.append(nm)
        p.material_index = names.index(nm)
    if subsurf:
        m = ob.modifiers.new('s', 'SUBSURF'); m.levels = subsurf; m.render_levels = subsurf
        bpy.context.view_layer.objects.active = ob
        with bpy.context.temp_override(object=ob):
            bpy.ops.object.modifier_apply(modifier='s')
    me = ob.data
    for p in me.polygons:
        p.use_smooth = smooth
    bm = bmesh.new(); bm.from_mesh(me)
    bpy.data.objects.remove(ob); bpy.data.meshes.remove(me)
    NAMES[id(bm)] = names
    return bm


def finish(ob, mats, smooth=True):
    me = ob.data
    names = []
    for p in me.polygons:
        nm = mats(Vector(p.center), Vector(p.normal)) if callable(mats) else mats
        if nm not in names:
            names.append(nm)
    for nm in names:
        me.materials.append(mat(nm))
    for p in me.polygons:
        nm = mats(Vector(p.center), Vector(p.normal)) if callable(mats) else mats
        p.material_index = names.index(nm)
        p.use_smooth = smooth
    bm = bmesh.new(); bm.from_mesh(me)
    bpy.data.objects.remove(ob); bpy.data.meshes.remove(me)
    NAMES[id(bm)] = names
    return bm


def from_bmesh(bm, mats, smooth=True, subsurf=0):
    me = bpy.data.meshes.new('tmp'); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new('tmp', me); bpy.context.scene.collection.objects.link(ob)
    if subsurf:
        m = ob.modifiers.new('s', 'SUBSURF'); m.levels = subsurf
        with bpy.context.temp_override(object=ob):
            bpy.ops.object.modifier_apply(modifier='s')
    return finish(ob, mats, smooth)


def ring_xz(y, cx, cz, w, h, p=3.0, n=24, top_flat=0.0):
    pts = []
    for k in range(n):
        t = 2 * math.pi * k / n
        a, b = se(t, p)
        pts.append(Vector((cx + w * a, y, cz + h * b)))
    return pts


def ring_xy(z, cy, cx, w, d, p=3.0, n=24, back_flat=True, front_p=None):
    """A horizontal ring (constant z). front is -Y."""
    pts = []
    for k in range(n):
        t = 2 * math.pi * k / n
        pp = p if (math.sin(t) > 0 or front_p is None) else front_p
        a, b = se(t, pp)
        pts.append(Vector((cx + w * a, cy + d * b, z)))
    return pts


def tube(points, r, mats, n=10, caps=True, smooth=True):
    """A tube along a polyline of Vectors."""
    rings = []
    for i, p in enumerate(points):
        if i == 0:
            t = (points[1] - p).normalized()
        elif i == len(points) - 1:
            t = (p - points[i - 1]).normalized()
        else:
            t = ((points[i + 1] - p).normalized() + (p - points[i - 1]).normalized()).normalized()
        up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
        u = t.cross(up).normalized(); v = t.cross(u).normalized()
        rings.append([p + (u * math.cos(2 * math.pi * k / n) + v * math.sin(2 * math.pi * k / n)) * r for k in range(n)])
    return loft(rings, mats, caps, caps, smooth, subsurf=0)


def revolve(profile, center, axis_x=True, n=32, mats='black', smooth=True):
    """profile: list of (r, x) around an axis along X through center."""
    rings = []
    for k in range(n):
        t = 2 * math.pi * k / n
        rings.append([center + Vector((x, r * math.cos(t), r * math.sin(t))) for r, x in profile])
    # rings around the axis: connect ring k (profile) to k+1, closed both ways
    me = bpy.data.meshes.new('tmp')
    m = len(profile)
    verts = [v for r in rings for v in r]
    faces = []
    for k in range(n):
        for i in range(m - 1):
            a = k * m + i; b = ((k + 1) % n) * m + i
            faces.append((a, a + 1, b + 1, b))
    me.from_pydata([tuple(v) for v in verts], [], faces)
    ob = bpy.data.objects.new('tmp', me); bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    return finish(ob, mats, smooth)


def box(c, size, mats, bevel=0.0, smooth=False):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + c
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges) + list(bm.verts), offset=bevel, segments=2, affect='EDGES')
    return from_bmesh(bm, mats, smooth)


def xf(bm, matrix):
    bmesh.ops.transform(bm, matrix=matrix, verts=bm.verts)
    return bm


def mirror_x(bm):
    c = bm.copy()
    bmesh.ops.scale(c, vec=(-1, 1, 1), verts=c.verts)
    bmesh.ops.reverse_faces(c, faces=c.faces)
    return c



# ================================================================ a Cub-style underbone motorbike
# +X is the left of the rider (the side stand of World is at +X); -X is the right.
STEER_DIR = Vector((0, -math.sin(math.radians(26.5)), -math.cos(math.radians(26.5))))

def move(name, p):
    m = J[name].matrix_world.copy(); m.translation = p; J[name].matrix_world = m
    bpy.context.view_layer.update()

move('front_wheel', FA)
move('rear_wheel', RA)
R_TIRE, R_RIM = 0.28, 0.216
L = 1   # left side sign (+X)

def lerp(a, b, t):
    return a + (b - a) * t

def interp(table, z):
    """table: list of (key, values...) sorted by key; linear."""
    if z <= table[0][0]:
        return table[0][1:]
    for a, b in zip(table, table[1:]):
        if a[0] <= z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return tuple(lerp(x, y, t) for x, y in zip(a[1:], b[1:]))
    return table[-1][1:]

# ---------------------------------------------------------------- helpers for the photo build
def sweep(points, sizes, mats, p=3.0, n=16, subsurf=1):
    """A loft along a path; each ring is a superellipse at right angles to the path.
    sizes: list of (half width in x, half height) for each point."""
    rings = []
    for i, pt in enumerate(points):
        if i == 0:
            t = (points[1] - pt).normalized()
        elif i == len(points) - 1:
            t = (pt - points[i - 1]).normalized()
        else:
            t = ((points[i + 1] - pt).normalized() + (pt - points[i - 1]).normalized()).normalized()
        xa = Vector((1, 0, 0)); up = t.cross(xa).normalized() * -1
        if up.z < 0:
            up = -up
        w, h = sizes[i]
        ring = []
        for k in range(n):
            a, b = se(2 * math.pi * k / n, p)
            ring.append(pt + xa * (w * a) + up * (h * b))
        rings.append(ring)
    return loft(rings, mats, subsurf=subsurf)


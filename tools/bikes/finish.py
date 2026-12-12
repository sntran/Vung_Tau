# tools/bikes/build.py runs this file after the file of the model. It puts the shapes on the
# joints, and writes the levels of the model: the near level, then the mid level and the far
# level with fewer triangles (the decimate modifier of Blender).
# ---------------------------------------------------------------- assemble
JOINT = {'root': ROOT, 'seat': J['seat'], 'fork': J['fork'], 'front_wheel': J['front_wheel'], 'engine': J['engine'],
         'rear_wheel': J['rear_wheel'], 'stand': J['stand'], 'side_stand': J['side_stand']}
for jn, ob in JOINT.items():
    bms = B.parts.get(jn, [])
    old = ob.data
    me = bpy.data.meshes.new(ob.name)
    allm = []
    # join bmeshes with material remap
    big = bmesh.new()
    for bm in bms:
        tmp = bpy.data.meshes.new('t'); bm.to_mesh(tmp)
        remap = []
        for nm in NAMES.get(id(bm), ['black']):
            if nm not in allm:
                allm.append(nm)
            remap.append(allm.index(nm))
        for p in tmp.polygons:
            p.material_index = remap[p.material_index] if remap else 0
        big.from_mesh(tmp); bpy.data.meshes.remove(tmp); bm.free()
    inv = ob.matrix_world.inverted()
    bmesh.ops.transform(big, matrix=inv, verts=big.verts)
    big.to_mesh(me); big.free()
    for nm in allm:
        me.materials.append(mat(nm))
    ob.data = me
    if old and old.users == 0:
        bpy.data.meshes.remove(old)


ROOT.name = MODEL_ID  # noqa: F821 (build.py gives MODEL_ID, OUT_DIR, SOURCES, and RATIOS)
bpy.context.view_layer.update()
lo = Vector((1e9, 1e9, 1e9)); hi = -lo
for ob in JOINT.values():
    for v in ob.data.vertices:
        p = ob.matrix_world @ v.co
        lo = Vector(map(min, lo, p)); hi = Vector(map(max, hi, p))
size = [round(hi.x - lo.x, 3), round(hi.y - lo.y, 3), round(hi.z - lo.z, 3)]
scene = bpy.context.scene
scene['name'] = MODEL_ID
scene['size'] = size
scene['sources'] = SOURCES
mods = {}
for level, ratio in RATIOS.items():
    scene['level'] = level
    for ob in JOINT.values():
        if ratio < 1.0:
            m = mods.get(ob.name) or ob.modifiers.new('decimate', 'DECIMATE')
            mods[ob.name] = m
            m.decimate_type = 'COLLAPSE'
            m.ratio = ratio
            m.use_collapse_triangulate = True
    deps = bpy.context.evaluated_depsgraph_get()
    tris = sum(sum(len(p.vertices) - 2 for p in ob.evaluated_get(deps).data.polygons) for ob in JOINT.values())
    suffix = {'near': '.glb', 'mid': '.mid.glb', 'far': '.far.glb'}[level]
    print(f'{MODEL_ID} {level}: {tris} triangles, size {size}')
    bpy.ops.export_scene.gltf(filepath=OUT_DIR + '/' + MODEL_ID + suffix, export_format='GLB', export_extras=True,
                              export_yup=True, export_apply=True)

import sys; sys.path.insert(0, __file__.rsplit('/', 1)[0] or '.')
import finish as F, bpy, time
F.clear(); bpy.ops.import_scene.gltf(filepath='assets/world/cub_50.glb')
ms=[o for o in bpy.data.objects if o.type=='MESH']
bpy.ops.object.select_all(action='DESELECT')
for o in ms: o.select_set(True)
bpy.context.view_layer.objects.active=ms[0]
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM'); bpy.ops.object.join(); o=bpy.context.view_layer.objects.active
bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
bpy.ops.object.shade_auto_smooth(angle=0.7) if hasattr(bpy.ops.object,'shade_auto_smooth') else None
R={'paint':(F.paint,'#7a1f1c'),'cream':(F.plastic,'#d9d2bd'),'white':(F.plastic,'#e4e1d8'),'aluminum':(F.chrome,'#9ea2a4'),'chrome':(F.chrome,'#c9ccce'),'stainless':(F.chrome,'#b4b7b9'),'steel':(F.chrome,'#7d8082'),
'black':(F.plastic,'#1f2224'),'trim':(F.plastic,'#26282a'),'rubber':(F.rubber,'#1b1b1c'),'tire':(F.rubber,'#19191b'),'seat':(F.vinyl,'#1d1b1a'),'light_back':(F.plastic,'#9c1712',.18),'light_front':(F.plastic,'#ece6d2',.12),
'glass':(F.plastic,'#b9c2c4',.1),'glass_amber':(F.plastic,'#c9731a',.15),'glass_dark':(F.plastic,'#20262a',.1)}
for m in list(o.data.materials):
    k=m.name.split('.')[0]; f,*a=R[k]; F.make(m,f,*a)
F.unwrap(o); print(len(o.data.polygons),'faces'); t=time.time(); F.bake(o,'build/finish/cub',2048); print('all',time.time()-t)
F.stage([o],'build/finish/cub_after.png',cam=(1.9,-1.7,1.15),aim=(0,0,.5))

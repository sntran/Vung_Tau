"""The finishing step (a trial): one atlas of maps for a model with plain colors.
For each material role there is a recipe: color, metal, shine, relief. Cycles bakes them."""
import bpy, math, sys, os, time

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s=bpy.context.scene; s.render.engine='CYCLES'; s.cycles.device='CPU'
    s.cycles.use_denoising=False
    return s

def srgb(h):
    h=h.lstrip('#'); c=[int(h[i:i+2],16)/255 for i in (0,2,4)]
    return tuple(x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in c)+(1,)

class N:
    """A small helper to write node trees as code."""
    def __init__(s,mat):
        mat.use_nodes=True; s.t=mat.node_tree; s.t.nodes.clear(); s.geo=s.new('ShaderNodeNewGeometry')
        s.tc=s.new('ShaderNodeTexCoord'); s.pos=s.geo.outputs['Position']
        s.nz=s.sep(s.geo.outputs['Normal'])[2]; s.z=s.sep(s.pos)[2]
    def new(s,k,**p):
        n=s.t.nodes.new(k)
        for a,b in p.items(): setattr(n,a,b)
        return n
    def put(s,sock,v):
        if isinstance(v,bpy.types.NodeSocket): s.t.links.new(v,sock)
        else: sock.default_value=v
    def m(s,op,a,b=0.0,c=None,clamp=False):
        n=s.new('ShaderNodeMath',operation=op,use_clamp=clamp); s.put(n.inputs[0],a); s.put(n.inputs[1],b)
        if c is not None: s.put(n.inputs[2],c)
        return n.outputs[0]
    def sep(s,v):
        n=s.new('ShaderNodeSeparateXYZ'); s.put(n.inputs[0],v); return n.outputs
    def ramp(s,v,a,b,lo=0.0,hi=1.0):
        n=s.new('ShaderNodeMapRange',interpolation_type='SMOOTHSTEP'); 
        for i,x in enumerate((v,a,b,lo,hi)): s.put(n.inputs[i],x)
        return n.outputs[0]
    def noise(s,scale,detail=4,rough=.55,stretch=None,dist=0.0,seed=0.0):
        p=s.new('ShaderNodeMapping'); s.put(p.inputs[0],s.pos)
        p.inputs['Location'].default_value=(seed,seed*1.7,seed*.6)
        if stretch: p.inputs['Scale'].default_value=stretch
        n=s.new('ShaderNodeTexNoise'); s.put(n.inputs['Vector'],p.outputs[0]); n.inputs['Scale'].default_value=scale
        n.inputs['Detail'].default_value=detail; n.inputs['Roughness'].default_value=rough; n.inputs['Distortion'].default_value=dist
        return n.outputs[0]
    def mix(s,f,a,b,mode='MIX'):
        n=s.new('ShaderNodeMix',data_type='RGBA',blend_type=mode); s.put(n.inputs[0],f); s.put(n.inputs[6],a); s.put(n.inputs[7],b); return n.outputs[2]
    def lerp(s,f,a,b): return s.m('ADD',s.m('MULTIPLY',a,s.m('SUBTRACT',1.0,f)),s.m('MULTIPLY',b,f))
    def edge(s,r=.004):
        b=s.new('ShaderNodeBevel',samples=6); b.inputs[0].default_value=r
        d=s.new('ShaderNodeVectorMath',operation='DOT_PRODUCT'); s.put(d.inputs[0],b.outputs[0]); s.put(d.inputs[1],s.geo.outputs['Normal'])
        return s.ramp(d.outputs['Value'],.999,.90)
    def cavity(s,dist=.05):
        a=s.new('ShaderNodeAmbientOcclusion',samples=12); a.inputs['Distance'].default_value=dist
        return s.ramp(a.outputs['AO'],.85,.25)
    def bump(s,h,strength,dist,under=None):
        b=s.new('ShaderNodeBump'); b.inputs['Strength'].default_value=strength; b.inputs['Distance'].default_value=dist
        s.put(b.inputs['Height'],h)
        if under is not None: s.put(b.inputs['Normal'],under)
        return b.outputs[0]
    def soft(s,r):
        b=s.new('ShaderNodeBevel',samples=8); b.inputs[0].default_value=r; return b.outputs[0]

def dust(n,col,rough,low=.45,amount=.55,color='#9a8b74'):
    """Dust on the faces that look up, in the corners, and mud from the road near the ground."""
    big=n.noise(5,5,.6,seed=3); up=n.ramp(n.nz,.35,1.0); cav=n.cavity(.06)
    near=n.m('MULTIPLY',n.ramp(n.z,low,0.02),n.ramp(n.noise(22,6,.7,seed=8),.35,.65))
    f=n.m('MULTIPLY',n.m('MAXIMUM',n.m('MULTIPLY',up,.55),n.m('MAXIMUM',n.m('MULTIPLY',cav,.8),near)),n.ramp(big,.25,.7,.35,1.0))
    f=n.m('MULTIPLY',f,amount,clamp=True)
    return n.mix(f,col,srgb(color)), n.lerp(f,rough,.92), f

def paint(n,color,age=.5,shine=.32):
    v=n.noise(3.0,4,.6,seed=1); fine=n.noise(60,5,.7,seed=2)
    c=n.mix(n.ramp(v,.3,.7,0,.35*age),srgb(color),n.mix(.7,srgb('#b9b3a4'),srgb(color)))
    c=n.mix(n.m('MULTIPLY',n.ramp(n.nz,.2,1),.12*age),c,srgb('#c9c2b0'))
    chip=n.ramp(n.m('ADD',n.m('MULTIPLY',n.edge(.0035),.62),n.m('MULTIPLY',fine,.62)),.80-.12*age,.86-.12*age)
    spot=n.ramp(n.noise(38,6,.75,seed=5),.70-.03*age,.735-.03*age)
    chip=n.m('MAXIMUM',chip,n.m('MULTIPLY',spot,age),clamp=True)
    rust=n.mix(n.noise(90,4,.7,seed=6),srgb('#4a2413'),srgb('#8a5230'))
    halo=n.ramp(n.m('ADD',n.m('MULTIPLY',n.edge(.009),.55),n.m('MULTIPLY',fine,.6)),.62,.9,0,.45*age)
    c=n.mix(halo,c,srgb('#7d5a3c')); c=n.mix(chip,c,rust)
    r=n.lerp(chip,n.ramp(n.noise(14,6,.7,seed=4),.25,.75,shine-.10,shine+.22),.88)
    met=n.m('MULTIPLY',chip,.15)
    nor=n.bump(n.m('SUBTRACT',n.m('MULTIPLY',fine,.05),chip),.5,.0006,n.soft(.003))
    c,r,_=dust(n,c,r); return c,met,r,nor

def chrome(n,color='#c9ccce',age=.5):
    p=n.ramp(n.noise(120,6,.8,seed=7),.60-.05*age,.70-.05*age); cav=n.cavity(.03)
    f=n.m('MULTIPLY',n.m('MAXIMUM',p,n.m('MULTIPLY',cav,.9)),n.ramp(n.noise(9,4,.6,seed=9),.35,.62),clamp=True)
    c=n.mix(f,srgb(color),n.mix(n.noise(200,3,.7),srgb('#5a3018'),srgb('#93603a')))
    r=n.lerp(f,n.ramp(n.noise(30,6,.7,seed=4),.3,.7,.14,.36),.85); met=n.lerp(f,1.0,.1)
    nor=n.bump(f,.4,.0005,n.soft(.002)); c,r,d=dust(n,c,r,amount=.45); return c,n.m('MULTIPLY',met,n.m('SUBTRACT',1.0,d)),r,nor

def rubber(n,color='#1b1b1c',tread=True):
    c=n.mix(n.ramp(n.noise(12,5,.7),.3,.7,0,.5),srgb(color),srgb('#3a3835'))
    h=n.noise(260,3,.6); nor=n.bump(h,.35,.0006,n.soft(.002))
    c,r,_=dust(n,c,.86,low=.9,amount=.38,color='#6f655a'); return c,0.0,r,nor

def vinyl(n,color,shine=.38):
    grain=n.new('ShaderNodeTexVoronoi',feature='DISTANCE_TO_EDGE'); n.put(grain.inputs['Vector'],n.pos); grain.inputs['Scale'].default_value=420
    g=n.ramp(grain.outputs[0],0,.12)
    crack=n.new('ShaderNodeTexVoronoi',feature='DISTANCE_TO_EDGE'); w=n.new('ShaderNodeVectorMath',operation='ADD')
    nn=n.new('ShaderNodeTexNoise'); n.put(nn.inputs['Vector'],n.pos); nn.inputs['Scale'].default_value=16
    sc=n.new('ShaderNodeVectorMath',operation='SCALE'); n.put(sc.inputs[0],nn.outputs['Color']); sc.inputs['Scale'].default_value=.05
    n.put(w.inputs[0],n.pos); n.put(w.inputs[1],sc.outputs[0]); n.put(crack.inputs['Vector'],w.outputs[0]); crack.inputs['Scale'].default_value=26
    worn=n.ramp(n.noise(6,5,.65,seed=11),.50,.68)
    k=n.m('MULTIPLY',n.ramp(crack.outputs[0],.016,.0),worn)
    c=n.mix(n.ramp(n.noise(4,4,.6),.3,.7,0,.45),srgb(color),n.mix(.35,srgb(color),srgb('#c08d78')))
    c=n.mix(n.m('MULTIPLY',n.edge(.012),.45),c,n.mix(.4,srgb(color),srgb('#d8c3b0')))
    c=n.mix(n.m('MULTIPLY',k,.55),c,srgb('#b89a84')); c=n.mix(n.m('MULTIPLY',n.cavity(.03),.75),c,srgb('#1c100c'))
    r=n.lerp(n.m('SUBTRACT',1.0,g),n.ramp(n.noise(10,5,.7,seed=2),.3,.7,shine-.08,shine+.2),.7)
    nor=n.bump(n.m('SUBTRACT',n.m('MULTIPLY',g,.25),k),.45,.0009,n.soft(.004)); c,r,_=dust(n,c,r,amount=.35); return c,0.0,r,nor

def canvas(n,color):
    x,y,z=n.sep(n.tc.outputs['UV'])[:3]
    wv=n.m('MULTIPLY',n.m('SINE',n.m('MULTIPLY',n.sep(n.pos)[0],2600)),n.m('SINE',n.m('MULTIPLY',n.m('ADD',n.sep(n.pos)[1],n.z),2600)))
    c=n.mix(n.ramp(n.noise(5,6,.65),.3,.7,0,.6),srgb(color),n.mix(.45,srgb(color),srgb('#b8b494')))
    c=n.mix(n.m('MULTIPLY',n.ramp(n.nz,.3,1),.42),c,srgb('#a7a68a'))
    streak=n.ramp(n.noise(9,6,.7,stretch=(6,6,.6),seed=4),.52,.72); c=n.mix(n.m('MULTIPLY',streak,.5),c,srgb('#4b4a38'))
    stain=n.ramp(n.noise(3.4,7,.62,dist=.6,seed=14),.555,.575); ring=n.m('SUBTRACT',stain,n.ramp(n.noise(3.4,7,.62,dist=.6,seed=14),.585,.63))
    c=n.mix(n.m('MULTIPLY',ring,.35),c,srgb('#6a5a3c')); c=n.mix(n.m('MULTIPLY',n.edge(.01),.5),c,srgb('#c2bfa4'))
    c=n.mix(n.m('MULTIPLY',n.cavity(.08),.5),c,srgb('#2a2b20'))
    wr=n.noise(16,4,.6,stretch=(1,2.2,2.2),dist=.4,seed=6)
    nor=n.bump(n.m('MULTIPLY',wv,.12),.5,.0008,n.bump(wr,.55,.010)); c,r,_=dust(n,c,.9,amount=.4); return c,0.0,r,nor

def wood(n,color='#6d4a2e'):
    g=n.noise(20,6,.65,stretch=(1,8,8),dist=.5); c=n.mix(n.ramp(g,.3,.7),srgb(color),srgb('#8f7c66')); c=n.mix(n.m('MULTIPLY',n.edge(.004),.6),c,srgb('#c9b490'))
    c,r,_=dust(n,c,.78,amount=.6); return c,0.0,r,n.bump(g,.5,.001,n.soft(.003))

def plastic(n,color,shine=.45):
    c=n.mix(n.ramp(n.noise(5,4,.6),.3,.7,0,.3),srgb(color),n.mix(.4,srgb(color),srgb('#d8d2c4')))
    s=n.ramp(n.noise(30,6,.8,stretch=(1,5,1)),.62,.7); c=n.mix(n.m('MULTIPLY',s,.25),c,srgb('#cfcabd'))
    r=n.ramp(n.noise(18,6,.7,seed=4),.3,.7,shine-.1,shine+.2); c,r,_=dust(n,c,r,amount=.45); return c,0.0,r,n.bump(n.noise(300,2,.5),.12,.0004,n.soft(.003))

def make(mat,fn,*a,**k):
    n=N(mat); c,met,r,nor=fn(n,*a,**k); t=n.t
    e=n.new('ShaderNodeEmission'); out=n.new('ShaderNodeOutputMaterial'); b=n.new('ShaderNodeBsdfPrincipled')
    n.put(b.inputs['Base Color'],c); n.put(b.inputs['Metallic'],met); n.put(b.inputs['Roughness'],r); n.put(b.inputs['Normal'],nor)
    orm=n.new('ShaderNodeCombineColor'); n.put(orm.inputs[0],1.0); n.put(orm.inputs[1],r); n.put(orm.inputs[2],met)
    t.links.new(b.outputs[0],out.inputs[0]); mat_nodes[mat.name]=(c if isinstance(c,bpy.types.NodeSocket) else None,orm.outputs[0],b,e,out)
mat_nodes={}

def bake(obj,out,size=2048,samples=(4,4,6,12)):
    s=bpy.context.scene; bpy.ops.object.select_all(action='DESELECT'); obj.select_set(True); bpy.context.view_layer.objects.active=obj
    imgs={}
    for k,nc in (('color',False),('orm',True),('normal',True),('ao',True)):
        im=bpy.data.images.new(k,size,size,alpha=False); im.colorspace_settings.name='Non-Color' if nc else 'sRGB'; imgs[k]=im
    s.render.bake.margin=6
    for k,sm in zip(('color','orm','normal','ao'),samples):
        t0=time.time(); s.cycles.samples=sm
        for m in obj.data.materials:
            c,orm,b,e,o=mat_nodes[m.name]; t=m.node_tree
            tex=t.nodes.get('BAKE') or t.nodes.new('ShaderNodeTexImage'); tex.name='BAKE'; tex.image=imgs[k]; t.nodes.active=tex
            if k in('color','orm'):
                t.links.new(c if k=='color' else orm,e.inputs[0]); t.links.new(e.outputs[0],o.inputs[0])
            else: t.links.new(b.outputs[0],o.inputs[0])
        bpy.ops.object.bake(type={'color':'EMIT','orm':'EMIT','normal':'NORMAL','ao':'AO'}[k],use_clear=True)
        print('bake',k,round(time.time()-t0),'s',flush=True)
    import numpy as np
    from PIL import Image
    def arr(im): a=np.empty(size*size*4,'f4'); im.pixels.foreach_get(a); return (np.clip(a.reshape(size,size,4)[::-1,:,:3],0,1)*255+.5).astype('u1')
    col,orm,nor,ao=(arr(imgs[k]) for k in('color','orm','normal','ao')); orm=orm.copy(); orm[...,0]=ao[...,0]
    k=(1-.60*(1-ao[...,:1]/255.0)); col=(col*k).astype('u1'); Image.fromarray(col).save(out+'_color.png'); Image.fromarray(orm).save(out+'_orm.png'); Image.fromarray(nor).save(out+'_normal.png')
    fin=bpy.data.materials.new('finished'); fin.use_nodes=True; t=fin.node_tree; b=t.nodes['Principled BSDF']
    def tx(p,nc):
        i=t.nodes.new('ShaderNodeTexImage'); i.image=bpy.data.images.load(p); 
        if nc: i.image.colorspace_settings.name='Non-Color'
        return i
    t.links.new(tx(out+'_color.png',0).outputs[0],b.inputs['Base Color']); o=tx(out+'_orm.png',1); sp=t.nodes.new('ShaderNodeSeparateColor'); t.links.new(o.outputs[0],sp.inputs[0])
    t.links.new(sp.outputs[1],b.inputs['Roughness']); t.links.new(sp.outputs[2],b.inputs['Metallic'])
    nm=t.nodes.new('ShaderNodeNormalMap'); t.links.new(tx(out+'_normal.png',1).outputs[0],nm.inputs[1]); t.links.new(nm.outputs[0],b.inputs['Normal'])
    g=bpy.data.node_groups.new('glTF Material Output','ShaderNodeTree'); g.interface.new_socket('Occlusion',in_out='INPUT',socket_type='NodeSocketFloat')
    gn=t.nodes.new('ShaderNodeGroup'); gn.node_tree=g; t.links.new(sp.outputs[0],gn.inputs[0])
    fin.use_backface_culling=False
    obj.data.materials.clear(); obj.data.materials.append(fin)
    for p in obj.data.polygons: p.material_index=0
    bpy.ops.export_scene.gltf(filepath=out+'.glb',use_selection=True,export_format='GLB',export_tangents=True,export_yup=True,export_image_format='AUTO')

def unwrap(obj,angle=66,margin=.0015):
    bpy.ops.object.select_all(action='DESELECT'); obj.select_set(True); bpy.context.view_layer.objects.active=obj
    if not obj.data.uv_layers: obj.data.uv_layers.new(name='UVMap')
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(angle),island_margin=margin,area_weight=0.0,correct_aspect=True,scale_to_bounds=False)
    bpy.ops.object.mode_set(mode='OBJECT')

def stage(objs,png,cam=(2.4,2.6,1.5),aim=(0,.1,.7),lens=50,res=(1100,820),samples=48):
    """A plain studio picture: a clear sky, a sun, a grey ground."""
    s=bpy.context.scene
    for k in ('g','c','sun'):
        if k in bpy.data.objects: bpy.data.objects.remove(bpy.data.objects[k])
    w=bpy.data.worlds.new('w'); s.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.45,.58,.8,1); w.node_tree.nodes['Background'].inputs[1].default_value=.7
    l=bpy.data.objects.new('sun',bpy.data.lights.new('sun','SUN')); l.data.energy=3.6; l.data.angle=.012; l.data.color=(1,.94,.84); l.rotation_euler=(math.radians(42),math.radians(12),math.radians(145)); s.collection.objects.link(l)
    me=bpy.data.meshes.new('g'); me.from_pydata([(-20,-20,0),(20,-20,0),(20,20,0),(-20,20,0)],[],[(0,1,2,3)]); g=bpy.data.objects.new('g',me); s.collection.objects.link(g)
    gm=bpy.data.materials.new('gm'); gm.use_nodes=True; gm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.2,.19,.18,1); gm.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.9; me.materials.append(gm)
    from mathutils import Vector
    c=bpy.data.objects.new('c',bpy.data.cameras.new('c')); c.data.lens=lens; c.location=cam; c.rotation_euler=(Vector(aim)-Vector(cam)).to_track_quat('-Z','Y').to_euler(); s.collection.objects.link(c); s.camera=c
    s.render.resolution_x,s.render.resolution_y=res; s.cycles.samples=samples; s.cycles.use_denoising=True; s.view_settings.view_transform='AgX'; s.view_settings.look='AgX - Medium High Contrast'
    s.render.filepath=png; bpy.ops.render.render(write_still=True)

#!/usr/bin/env python3
"""Build the CC0 operator body for Try Hards (Patrick 2026-12-21).

Source: "Special Forces Soldier" by Mint (mint.gg), CC0 1.0 Universal,
https://mint.gg/free-3d-models/special-forces-soldier
(static 19,148-tri GLB, no rig). This script decimates it to the TPV
budget, transfers UAL mannequin skin weights (posed to the source
A-pose), enforces arm/torso/head region weights, and exports a GLB
skinned to the UAL 65-bone skeleton with an A-pose bind (see A-bind
note below) plus an OwnLegs subset mesh for the owner slide/prone view.

Usage:
  blender -b --python tools/build_operator_cc0.py -- \
      <mint-special-forces.glb> \
      assets/characters/character-ual-standard.glb \
      assets/characters/operator-cc0/operator_body.glb [target_tris]
"""
import bpy, sys, math
from mathutils import Vector, Matrix
argv=sys.argv[sys.argv.index('--')+1:]
SF, UAL, OUT = argv[0], argv[1], argv[2]
TARGET_TRIS=int(argv[3]) if len(argv)>3 else 7600
bpy.ops.wm.read_factory_settings(use_empty=True)
# --- UAL rig + mannequin
bpy.ops.import_scene.gltf(filepath=UAL)
arm=[o for o in bpy.context.scene.objects if o.type=='ARMATURE'][0]
man=[o for o in bpy.context.scene.objects if o.type=='MESH' and o.vertex_groups][0]
for o in list(bpy.context.scene.objects):
    if o not in (arm,man): bpy.data.objects.remove(o,do_unlink=True)
print('UAL mannequin polys',len(man.data.polygons))
# --- SF body
before=set(bpy.context.scene.objects)
bpy.ops.import_scene.gltf(filepath=SF)
sf=[o for o in bpy.context.scene.objects if o not in before and o.type=='MESH'][0]
sf.name='OperatorBody'
# scale to 1.83m, feet z=0, centre x=0; front=-Y
vs=[sf.matrix_world@v.co for v in sf.data.vertices]
mins=Vector((min(v[i] for v in vs) for i in range(3))); maxs=Vector((max(v[i] for v in vs) for i in range(3)))
s=1.83/(maxs.z-mins.z)
M=Matrix.Translation(Vector((-(mins.x+maxs.x)/2*s, 0.0, -mins.z*s))) @ Matrix.Scale(s,4)
# y: align depth centre to mannequin torso centre (~ -0.01)
yc=(mins.y+maxs.y)/2*s
M=Matrix.Translation(Vector((0,-0.01-yc,0))) @ M
sf.data.transform(M); sf.matrix_world=Matrix.Identity(4)
vs=[v.co for v in sf.data.vertices]
print('SF scaled bounds x',min(v.x for v in vs),max(v.x for v in vs),'y',min(v.y for v in vs),max(v.y for v in vs),'z',min(v.z for v in vs),max(v.z for v in vs),'polys',len(sf.data.polygons))
# --- decimate to budget (collapse keeps UVs)
ratio=TARGET_TRIS/len(sf.data.polygons)
mod=sf.modifiers.new('dec','DECIMATE'); mod.ratio=ratio; mod.use_collapse_triangulate=True
bpy.context.view_layer.objects.active=sf
bpy.ops.object.modifier_apply(modifier=mod.name)
print('SF decimated polys',len(sf.data.polygons),'verts',len(sf.data.vertices))
# --- pose mannequin arms down to match SF A-pose, bake posed copy for weight transfer
# arm bones point +X (l) / -X (r) in rest; rotate about Y axis (front-back) to swing down.
# In armature local space bones: use pose bone rotation via matrix_basis from axis-angle in armature space.
def set_arm_pose(angle_deg):
    for side,sign in (('l',1),('r',-1)):
        for bone_name,ang in ((f'upperarm_{side}',angle_deg),(f'lowerarm_{side}',6.0)):
            pb=arm.pose.bones[bone_name]
            # rotation in armature space about Y: for +X arm, +Y rotation swings +X down? R_y(+): x-> -z? check: R_y(theta) x=(cos,0,-sin) yes down.
            R=Matrix.Rotation(math.radians(ang*sign),4,'Y')
            # pose bone matrix = parent_pose * rest_local * basis ; want armature-space rotation R about bone head:
            # basis = rest_local_inv * (T(head) R T(-head)) * rest_local ... simpler: use pb.matrix directly then convert
            rest=arm.data.bones[bone_name].matrix_local
            head=arm.data.bones[bone_name].head_local
            target=Matrix.Translation(head) @ R @ Matrix.Translation(-head) @ rest
            # parent pose matrix
            parent=pb.parent.matrix if pb.parent else Matrix.Identity(4)
            # pb.matrix = parent @ rest_local_relative @ basis ; rest_local_relative = parent_rest_inv @ rest
            if pb.parent:
                prel=arm.data.bones[pb.parent.name].matrix_local.inverted() @ rest
            else:
                prel=rest
            pb.matrix_basis=(parent @ prel).inverted() @ target
    bpy.context.view_layer.update()
set_arm_pose(74.0)
# posed mannequin copy with armature applied
man_posed=man.copy(); man_posed.data=man.data.copy(); man_posed.name='MannequinPosed'
bpy.context.scene.collection.objects.link(man_posed)
bpy.context.view_layer.objects.active=man_posed
for m in list(man_posed.modifiers):
    if m.type=='ARMATURE': bpy.ops.object.modifier_apply(modifier=m.name)
vs=[v.co for v in man_posed.data.vertices]
print('posed mannequin bounds x',min(v.x for v in vs),max(v.x for v in vs),'z',min(v.z for v in vs),max(v.z for v in vs))
# hide originals from transfer confusion
man.hide_set(True)
# --- data transfer weights posed mannequin -> SF
for g in man_posed.vertex_groups:
    if g.name not in sf.vertex_groups: sf.vertex_groups.new(name=g.name)
dt=sf.modifiers.new('dt','DATA_TRANSFER')
dt.object=man_posed; dt.use_vert_data=True; dt.data_types_verts={'VGROUP_WEIGHTS'}
dt.vert_mapping='POLYINTERP_NEAREST'
bpy.context.view_layer.objects.active=sf
bpy.ops.object.datalayout_transfer(modifier=dt.name)
bpy.ops.object.modifier_apply(modifier=dt.name)
# --- clean weights in python
groups=[g.name for g in sf.vertex_groups]
gi={n:i for i,n in enumerate(groups)}
W=[]
for v in sf.data.vertices:
    w={}
    for e in v.groups:
        if e.weight>0.001: w[groups[e.group]]=e.weight
    W.append(w)
def collapse_fingers(w):
    for side in ('l','r'):
        tot=0.0
        for k in list(w):
            if k.endswith('_'+side) and any(k.startswith(p) for p in ('index','middle','ring','pinky','thumb')):
                tot+=w.pop(k)
        if tot: w[f'hand_{side}']=w.get(f'hand_{side}',0)+tot
    return w
for i,v in enumerate(sf.data.vertices):
    w=collapse_fingers(W[i]); x,y,z=v.co
    # head/helmet: rigid Head above neck, blend 1.50-1.58
    if z>1.50:
        t=min(1.0,(z-1.50)/0.08)
        w={k:val*(1-t) for k,val in w.items()}; w['Head']=w.get('Head',0)+t
    # torso core (vest/pack/straps): |x|<0.235 and z 0.82..1.52 -> spine by height, keep pelvis low
    if abs(x)<0.235 and 0.82<z<1.52:
        # spine weights by z
        if z<1.05: sp={'pelvis':0.6,'spine_01':0.4}
        elif z<1.20: sp={'spine_01':0.5,'spine_02':0.5}
        elif z<1.36: sp={'spine_02':0.5,'spine_03':0.5}
        else: sp={'spine_03':0.85,'neck_01':0.15}
        # blend factor: full in core, fade at |x| edge
        t=1.0 if abs(x)<0.19 else max(0.0,(0.235-abs(x))/0.045)
        # but keep arm weights out entirely in core
        w2={k:val*(1-t) for k,val in w.items()}
        for k,val in sp.items(): w2[k]=w2.get(k,0)+val*t
        w=w2
    # legs: kill arm/spine leakage below pelvis outside centre
    if z<0.88:
        for k in list(w):
            if any(k.startswith(p) for p in ('upperarm','lowerarm','hand','clavicle','spine_0','neck','Head')):
                w['pelvis']=w.get('pelvis',0)+w.pop(k)
    W[i]=w
# arm zone: hands hang beside thighs, nearest-surface transfer grabs
# thigh/pelvis weights there. Force the arm chain by height in A-pose
# (shoulder z1.44, elbow ~1.17, wrist ~0.92) outside the torso core.
for i,v in enumerate(sf.data.vertices):
    x,y,z=v.co
    if abs(x)>0.24 and 0.68<z<1.52:
        side='l' if x>0 else 'r'
        if z>1.32: armw={f'upperarm_{side}':0.85,f'clavicle_{side}':0.15}
        elif z>1.18: armw={f'upperarm_{side}':0.7,f'lowerarm_{side}':0.3}
        elif z>1.02: armw={f'lowerarm_{side}':0.8,f'upperarm_{side}':0.2}
        elif z>0.94: armw={f'lowerarm_{side}':0.5,f'hand_{side}':0.5}
        else: armw={f'hand_{side}':1.0}
        t=min(1.0,(abs(x)-0.24)/0.06)
        w={k:val*(1-t) for k,val in W[i].items()}
        for k,val in armw.items(): w[k]=w.get(k,0)+val*t
        W[i]=w
# laplacian smooth weights 3 iterations
adj=[set() for _ in sf.data.vertices]
for e in sf.data.edges:
    adj[e.vertices[0]].add(e.vertices[1]); adj[e.vertices[1]].add(e.vertices[0])
for _ in range(3):
    NW=[]
    for i,w in enumerate(W):
        acc=dict(w); n=1.0
        for j in adj[i]:
            for k,val in W[j].items(): acc[k]=acc.get(k,0)+val*0.5
            n+=0.5
        NW.append({k:val/n for k,val in acc.items() if val/n>0.002})
    W=NW
# post-smooth region enforcement: adjacency smoothing leaks torso/thigh
# weights into arms (shredding on T-pose bake). Hard region rules win.
for i,v in enumerate(sf.data.vertices):
    x,y,z=v.co; side='l' if x>0 else 'r'
    if z>1.54:
        W[i]={'Head':1.0}
    elif abs(x)<0.205 and 0.82<z<1.54:
        if z<1.05: W[i]={'pelvis':0.6,'spine_01':0.4}
        elif z<1.20: W[i]={'spine_01':0.5,'spine_02':0.5}
        elif z<1.36: W[i]={'spine_02':0.5,'spine_03':0.5}
        else: W[i]={'spine_03':0.85,'neck_01':0.15}
    elif abs(x)>0.255 and 0.80<z<1.52 or abs(x)>0.29 and 0.68<z<=0.80:
        if z>1.32: W[i]={f'upperarm_{side}':0.85,f'clavicle_{side}':0.15}
        elif z>1.18: W[i]={f'upperarm_{side}':0.7,f'lowerarm_{side}':0.3}
        elif z>1.02: W[i]={f'lowerarm_{side}':0.8,f'upperarm_{side}':0.2}
        elif z>0.94: W[i]={f'lowerarm_{side}':0.5,f'hand_{side}':0.5}
        else: W[i]={f'hand_{side}':1.0}
for _ in range(1):
    NW=[]
    for i,w in enumerate(W):
        acc=dict(w); n=1.0
        for j in adj[i]:
            for k,val in W[j].items(): acc[k]=acc.get(k,0)+val*0.25
            n+=0.25
        NW.append({k:val/n for k,val in acc.items() if val/n>0.002})
    W=NW
# limit 4 influences, normalise, write back
for i,v in enumerate(sf.data.vertices):
    items=sorted(W[i].items(),key=lambda kv:-kv[1])[:4]
    tot=sum(val for _,val in items) or 1.0
    for g in sf.vertex_groups: g.remove([i])
    for name,val in items: sf.vertex_groups[gi[name]].add([i],val/tot,'REPLACE')
# --- A-pose bind: mesh stays authored A-pose; armature rest set to
# matching A-pose so exported inverse bind matrices bind as authored.
# Godot rebinds to main UAL skeleton (T rest) keeping this Skin:
# deformation relative to A bind, hands track hand bones, no T-stretch.
for pb in arm.pose.bones: pb.matrix_basis=Matrix.Identity(4)
bpy.context.view_layer.update()
set_arm_pose(74.0)
bpy.context.view_layer.update()
bpy.context.view_layer.objects.active=arm
bpy.ops.object.mode_set(mode='POSE')
bpy.ops.pose.armature_apply(selected=False)
bpy.ops.object.mode_set(mode='OBJECT')
sf.parent=arm
vs=[v.co for v in sf.data.vertices]
print('A-bind bounds x',min(v.x for v in vs),max(v.x for v in vs),'y',min(v.y for v in vs),max(v.y for v in vs),'z',min(v.z for v in vs),max(v.z for v in vs))
am=sf.modifiers.new('arm','ARMATURE'); am.object=arm
# --- own-legs subset mesh (dominant thigh/calf/foot/ball/pelvis-low faces)
legs=sf.copy(); legs.data=sf.data.copy(); legs.name='OwnLegs'
bpy.context.scene.collection.objects.link(legs)
dom=[]
for v in legs.data.vertices:
    best=max(v.groups,key=lambda e:e.weight) if v.groups else None
    dom.append(groups[best.group] if best else '')
import bmesh
bm=bmesh.new(); bm.from_mesh(legs.data)
kill=[]
for f in bm.faces:
    names=[dom[v.index] for v in f.verts]
    keep=sum(1 for n in names if n.startswith(('thigh','calf','foot','ball')))
    if keep<2: kill.append(f)
bmesh.ops.delete(bm,geom=kill,context='FACES')
bm.to_mesh(legs.data); bm.free()
print('OwnLegs polys',len(legs.data.polygons))
# remove mannequins
for o in (man,man_posed): bpy.data.objects.remove(o,do_unlink=True)
# --- textures: diffuse+normal to 512, drop orm (flat roughness)
for m in sf.data.materials:
    if not m or not m.use_nodes: continue
    for n in list(m.node_tree.nodes):
        if n.type=='TEX_IMAGE' and n.image:
            print('tex',n.image.name,n.image.size[:])
            if n.image.name.lower() in ('orm','roughness','metallic') or 'orm.' in n.image.name.lower():
                # disconnect
                for l in list(m.node_tree.links):
                    if l.from_node==n: m.node_tree.links.remove(l)
            else:
                n.image.scale(512,512)
                if 'diffuse' in n.image.name.lower():
                    # Source kit is near-black; lift + olive-shift so the
                    # silhouette detail reads at PvP distance (ref palette
                    # dark olive #3A4030, not crushed black). Then the
                    # 2026-12-21 colour fix (identical rules in
                    # tools/recolor_operator_glb.py, which patches the
                    # shipped GLB): the source paints the boots pale
                    # yellow/tan -- recolour those texels to a dark
                    # brown-olive ramp keyed to luminance, and take the
                    # kit slightly darker/greener. Boot test on 0..255:
                    # R>100, G>B*1.28, R-G<45 (the R-G gap excludes
                    # skin, whose R-G is ~50+).
                    px=list(n.image.pixels)
                    for i in range(0,len(px),4):
                        r,g,b=(min(1.0,(px[i+c]**0.82)*mul)
                               for c,mul in ((0,1.24),(1,1.36),(2,1.14)))
                        R,G,B=r*255,g*255,b*255
                        if R>100 and G>B*1.28 and (R-G)<45 and R>=G-5:
                            lum=(0.299*R+0.587*G+0.114*B)/255.0
                            k=0.45+1.15*lum
                            px[i],px[i+1],px[i+2]=(52*k/255,46*k/255,34*k/255)
                        else:
                            px[i],px[i+1],px[i+2]=r*0.90,g*0.94,b*0.88
                    n.image.pixels=px
    # roughness 0.88 (faint sun sheen variation across the kit)
    for n in m.node_tree.nodes:
        if n.type=='BSDF_PRINCIPLED':
            n.inputs['Roughness'].default_value=0.88
            if 'Metallic' in n.inputs: n.inputs['Metallic'].default_value=0.0
legs.data.materials.clear()
for m in sf.data.materials: legs.data.materials.append(m)
# --- CC0 backpack (3dassets.dev FPS kit, CC0 1.0) worn on the back:
# source body has no pack; reference silhouette needs one. Optional
# 5th arg = backpack GLB path. Fitted to measured torso (back y~+0.16,
# shoulders z1.44), pocket facing +Y (back), skinned spine_02/03.
if len(argv)>4 and argv[4]:
    before=set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=argv[4])
    pack=[o for o in bpy.context.scene.objects if o not in before and o.type=='MESH']
    for o in list(bpy.context.scene.objects):
        if o not in before and o.type!='MESH':
            bpy.data.objects.remove(o,do_unlink=True)
    for o in pack:
        mw=o.matrix_world.copy(); o.parent=None; o.matrix_world=mw
        o.data.transform(mw); o.matrix_world=Matrix.Identity(4)
    # join pack meshes
    bpy.ops.object.select_all(action='DESELECT')
    for o in pack: o.select_set(True)
    bpy.context.view_layer.objects.active=pack[0]
    if len(pack)>1: bpy.ops.object.join()
    pack=pack[0]; pack.name='Backpack'
    vs=[pack.matrix_world@v.co for v in pack.data.vertices]
    mins=Vector((min(v[i] for v in vs) for i in range(3))); maxs=Vector((max(v[i] for v in vs) for i in range(3)))
    ctr=(mins+maxs)/2; size=maxs-mins
    # target size 0.30 wide, 0.26 deep, 0.42 tall; centre (0, 0.24, 1.14)
    # (2026-12-21 de-slab: narrower/shorter/deeper than the first fit)
    sc=Vector((0.30/size.x,0.26/size.y,0.42/size.z))
    M=Matrix.Translation(Vector((0,0.24,1.14))) @ Matrix.Rotation(math.radians(180),4,'Z') @ Matrix.Diagonal((sc.x,sc.y,sc.z,1)) @ Matrix.Translation(-ctr)
    pack.data.transform(M); pack.matrix_world=Matrix.Identity(4)
    for m in pack.data.materials:
        if m and m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type=='BSDF_PRINCIPLED':
                    for l in list(m.node_tree.links):
                        if l.to_node==n and l.to_socket.name=='Base Color':
                            m.node_tree.links.remove(l)
                    n.inputs['Base Color'].default_value=(0.020,0.026,0.016,1)
                    n.inputs['Roughness'].default_value=0.92
    for gname in ('spine_02','spine_03'):
        if gname not in pack.vertex_groups: pack.vertex_groups.new(name=gname)
    for v in pack.data.vertices:
        t=max(0.0,min(1.0,(v.co.z-1.02)/0.30))
        pack.vertex_groups['spine_03'].add([v.index],t,'REPLACE')
        pack.vertex_groups['spine_02'].add([v.index],1-t,'REPLACE')
    while pack.data.color_attributes:
        pack.data.color_attributes.remove(pack.data.color_attributes[0])
    pack.parent=arm
    am=pack.modifiers.new('arm','ARMATURE'); am.object=arm
    print('Backpack polys',len(pack.data.polygons))
# --- muted rust accent tab on chest (2026-12-21: was saturated
# orange, read cartoon; now a dull patch tone, 20% smaller)
bpy.ops.mesh.primitive_cube_add(location=(0.145,-0.185,1.425))
tab=bpy.context.active_object; tab.name='AccentTab'; tab.scale=(0.013,0.005,0.009)
bpy.ops.object.transform_apply(scale=True)
mat=bpy.data.materials.new('AccentRust'); mat.use_nodes=True
mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(0.18,0.05,0.015,1)
mat.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=0.85
tab.data.materials.append(mat)
tab.vertex_groups.new(name='spine_03')
for v in tab.data.vertices: tab.vertex_groups['spine_03'].add([v.index],1.0,'REPLACE')
tab.parent=arm
am=tab.modifiers.new('arm','ARMATURE'); am.object=arm
for pb in arm.pose.bones: pb.custom_shape=None
for o in list(bpy.data.objects):
    if o.name.startswith('Icosphere'): bpy.data.objects.remove(o,do_unlink=True)
bpy.ops.object.select_all(action='DESELECT')
for o in bpy.context.scene.objects: o.select_set(True)
print('OBJECTS',[o.name for o in bpy.context.scene.objects])
bpy.ops.export_scene.gltf(filepath=OUT,export_format='GLB',use_selection=True,export_animations=False,export_apply=False)
print('EXPORTED',OUT)

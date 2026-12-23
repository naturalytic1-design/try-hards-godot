"""Downtown skyline build (downtown-skyline-dec23).
Quaternius Downtown City MegaKit (CC0) Building_Medium_2 / Large_2 /
Small_1 -> one merged mesh (5,510 tris), one material, one 1K baked
atlas, pre-placed at map 1 north skyline world coords.
Run: blender -b --python tools/build_downtown_skyline.py
Source glTFs expected in ~/workspace/try-hards-assets/downtown-megakit/inspect/
Atlas PNG written to /tmp, converted to
assets/textures/downtown_skyline_atlas_1k.jpg (quality 87).
Note: this Blender build has no OpenImageDenoiser; denoising MUST be
disabled or Cycles bake silently writes a black atlas.
"""
import bpy, bmesh, math, os
SRC='/home/hatch/workspace/try-hards-assets/downtown-megakit/inspect/'
OUT='/home/hatch/workspace/try-hards-downtown-skyline/assets/props/downtown-skyline-north.glb'
ATLAS='/tmp/downtown-skyline-atlas.png'
# (file, godot_x, godot_z, scale, yaw_deg_blender)
SPECS=[('Building_Medium_2_001.gltf',-32.0,-60.0,0.80,0.0),
       ('Building_Large_2.gltf',0.0,-62.0,0.85,0.0),
       ('Building_Small_1.gltf',34.0,-58.0,1.00,0.0)]
DROP=('InteriorWall','InteriorFloor','Asphalt','FakeInterior')  # interiors/slab unseen at 60m; FakeInterior planes z-fight the glass in Godot (checker noise)
# decimate ratios by material family (trim dominates raw tris)
def ratio_for(name):
    # None = planar dissolve (facade shell: collapse decimation
    # destroys flat brick walls with window holes — skeletal
    # building in first render; planar keeps silhouette/windows)
    n=name.lower()
    if 'trim_metalconcrete' in n: return 0.012
    if 'trim' in n: return 0.04
    return None
bpy.ops.wm.read_factory_settings(use_empty=True)
built=[]
for fname,gx,gz,scl,yaw in SPECS:
    before=set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=SRC+fname)
    new=[o for o in bpy.context.scene.objects if o not in before and o.type=='MESH']
    assert len(new)==1, new
    obj=new[0]
    me=obj.data
    # strip vertex colours (red gradient artifact)
    for a in list(me.attributes):
        if a.domain=='POINT' and a.data_type in ('FLOAT_COLOR','BYTE_COLOR'):
            me.attributes.remove(a)
    for layer in list(me.color_attributes):
        try: me.color_attributes.remove(layer)
        except RuntimeError: pass
    # delete dropped-material faces
    bm=bmesh.new(); bm.from_mesh(me)
    drop_idx={i for i,m in enumerate(me.materials) if m and any(d in m.name for d in DROP)}
    faces=[f for f in bm.faces if f.material_index in drop_idx]
    bmesh.ops.delete(bm, geom=faces, context='FACES')
    bm.to_mesh(me); bm.free()
    print(fname,'after drop polys',len(me.polygons))
    # separate by material, decimate each family, rejoin
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True); bpy.context.view_layer.objects.active=obj
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.separate(type='MATERIAL')
    bpy.ops.object.mode_set(mode='OBJECT')
    parts=[o for o in bpy.context.selected_objects if o.type=='MESH'] or [obj]
    # separate() leaves parts selected; also catch unselected siblings by name prefix
    parts=list({o.name:o for o in parts}.values())
    for p in parts:
        mat=p.data.materials[0].name if p.data.materials and p.data.materials[0] else ''
        r=ratio_for(mat)
        print(' ',fname,mat,len(p.data.polygons),'ratio',r)
        mod=p.modifiers.new('dec','DECIMATE')
        if r is None:
            mod.decimate_type='DISSOLVE'; mod.angle_limit=0.14  # 8 deg
        else:
            mod.ratio=r
        bpy.context.view_layer.objects.active=p
        bpy.ops.object.modifier_apply(modifier=mod.name)
        print('   ->',len(p.data.polygons))
    bpy.ops.object.select_all(action='DESELECT')
    for p in parts: p.select_set(True)
    bpy.context.view_layer.objects.active=parts[0]
    bpy.ops.object.join()
    b=bpy.context.view_layer.objects.active
    b.name='Skyline_'+fname.split('.')[0]
    # centre footprint on origin, base at z=0, then scale/place.
    # Blender (x,y,z) -> Godot (x,z,-y): godot z=-60 => blender y=+60.
    # Facade front in source faces -Y (toward viewer in contact sheet);
    # arena is south of buildings = blender -Y side. No yaw needed.
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    xs=[v.co.x for v in b.data.vertices]; ys=[v.co.y for v in b.data.vertices]; zs=[v.co.z for v in b.data.vertices]
    cx,cy,mz=(min(xs)+max(xs))/2,(min(ys)+max(ys))/2,min(zs)
    for v in b.data.vertices:
        v.co.x=(v.co.x-cx)*scl; v.co.y=(v.co.y-cy)*scl; v.co.z=(v.co.z-mz)*scl
    b.location=(gx,-gz,0.0)
    b.rotation_euler=(0,0,math.radians(yaw))
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    print(fname,'final polys',len(b.data.polygons),'height',round(max(v.co.z for v in b.data.vertices),2))
    built.append(b)
# join all three into one mesh (one draw)
bpy.ops.object.select_all(action='DESELECT')
for b in built: b.select_set(True)
bpy.context.view_layer.objects.active=built[0]
bpy.ops.object.join()
sky=bpy.context.view_layer.objects.active
sky.name='DowntownSkylineNorth'
sky.data.calc_loop_triangles()
# planar n-gons triangulate heavy (7.1k); one gentle collapse
# pass on the joined mesh lands under the 6k tri budget
_tri=sky.modifiers.new('tri','TRIANGULATE')
bpy.context.view_layer.objects.active=sky
bpy.ops.object.modifier_apply(modifier=_tri.name)
_dec=sky.modifiers.new('dec','DECIMATE'); _dec.ratio=0.80
bpy.ops.object.modifier_apply(modifier=_dec.name)
sky.data.calc_loop_triangles()
print('JOINED tris',len(sky.data.loop_triangles),'polys',len(sky.data.polygons),'mats',[m.name if m else None for m in sky.data.materials])
# new bake UV layer (smart unwrap), keep original UV for bake source sampling
for layer in list(sky.data.uv_layers)[1:]:
    sky.data.uv_layers.remove(layer)
bake_uv=sky.data.uv_layers.new(name='BakeUV')
sky.data.uv_layers.active=bake_uv
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.01)
bpy.ops.object.mode_set(mode='OBJECT')
# bake diffuse colour (no lighting) from original materials into atlas
img=bpy.data.images.new('downtown-skyline-atlas',1024,1024,alpha=False)
for m in sky.data.materials:
    if not m or not m.use_nodes: continue
    nt=m.node_tree
    # strip COLOR_0 red-gradient multiply: base = texture (Mix A) alone
    bsdf=next((n for n in nt.nodes if n.type=='BSDF_PRINCIPLED'),None)
    mix=next((n for n in nt.nodes if n.type=='MIX'),None)
    if bsdf and mix:
        src=None
        for l in nt.links:
            if l.to_node==mix and l.to_socket.name=='A' and l.from_node.type!='VERTEX_COLOR':
                src=l.from_socket
        for l in list(nt.links):
            if l.to_node==bsdf and l.to_socket.name=='Base Color':
                nt.links.remove(l)
        if src: nt.links.new(src,bsdf.inputs['Base Color'])
        else: bsdf.inputs['Base Color'].default_value=mix.inputs[6].default_value
        # EMIT bake captures albedo exactly (DIFFUSE colour pass came out black)
        em=nt.nodes.new('ShaderNodeEmission')
        if ('glass' in m.name.lower() or 'fakeinterior' in m.name.lower()) and src:
            # distant windows read dark glass, not pale lit panels;
            # also kills atlas-mip checker noise on tiny islands
            mul=nt.nodes.new('ShaderNodeMix'); mul.data_type='RGBA'; mul.blend_type='MULTIPLY'
            mul.inputs[0].default_value=1.0
            mul.inputs[7].default_value=(0.07,0.09,0.13,1.0)
            nt.links.new(src,mul.inputs[6]); src=mul.outputs[2]
        out=next(n for n in nt.nodes if n.type=='OUTPUT_MATERIAL')
        if src: nt.links.new(src,em.inputs['Color'])
        else:
            _c=mix.inputs[6].default_value
            if 'glass' in m.name.lower() or 'fakeinterior' in m.name.lower():
                em.inputs['Color'].default_value=(_c[0]*0.07,_c[1]*0.09,_c[2]*0.13,1.0)
            else: em.inputs['Color'].default_value=_c
        for l in list(nt.links):
            if l.to_node==out: nt.links.remove(l)
        nt.links.new(em.outputs['Emission'],out.inputs['Surface'])
    node=nt.nodes.new('ShaderNodeTexImage'); node.image=img
    nt.nodes.active=node
scene=bpy.context.scene
scene.render.engine='CYCLES'
scene.cycles.samples=1
scene.cycles.use_denoising=False
scene.cycles.device='CPU'
scene.cycles.bake_type='EMIT'
scene.render.bake.use_pass_direct=False
scene.render.bake.use_pass_indirect=False
scene.render.bake.use_pass_color=True
scene.render.bake.margin=16
sky.data.uv_layers.active=bake_uv
bpy.ops.object.select_all(action='DESELECT'); sky.select_set(True)
bpy.context.view_layer.objects.active=sky
_uv=sky.data.uv_layers['BakeUV'].data; _us=[d.uv.x for d in _uv]; _vs=[d.uv.y for d in _uv]
print('BAKEUV range',min(_us),max(_us),min(_vs),max(_vs),'loops',len(_uv))
print('BAKE sel',[o.name for o in bpy.context.selected_objects],'uv',[(l.name,l.active_render) for l in sky.data.uv_layers],'active',sky.data.uv_layers.active.name)
bpy.ops.object.bake(type='EMIT')
print('BAKE done extrema via pixels', min(img.pixels[:4000]), max(img.pixels[:4000]))
img.filepath_raw=ATLAS; img.file_format='PNG'; img.save()
print('ATLAS saved',ATLAS)
# single material with baked atlas; drop other UV layers + colour attrs
sky.data.materials.clear()
mat=bpy.data.materials.new('DowntownSkylineAtlas'); mat.use_nodes=True
bsdf=mat.node_tree.nodes['Principled BSDF']
tex=mat.node_tree.nodes.new('ShaderNodeTexImage'); tex.image=img
mat.node_tree.links.new(tex.outputs['Color'],bsdf.inputs['Base Color'])
bsdf.inputs['Roughness'].default_value=0.9
sky.data.materials.append(mat)
for p in sky.data.polygons: p.material_index=0
for layer in list(sky.data.uv_layers):
    if layer.name!='BakeUV': sky.data.uv_layers.remove(layer)
sky.data.uv_layers.active=sky.data.uv_layers['BakeUV']
for a in list(sky.data.attributes):
    if a.data_type in ('FLOAT_COLOR','BYTE_COLOR'):
        sky.data.attributes.remove(a)
print('EXPORT polys',len(sky.data.polygons),'uv',[l.name for l in sky.data.uv_layers],
      'attrs',[(a.name,a.data_type) for a in sky.data.attributes])
bpy.ops.object.select_all(action='DESELECT'); sky.select_set(True)
os.makedirs(os.path.dirname(OUT),exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT,export_format='GLB',use_selection=True,
    export_apply=True,export_yup=True,export_image_format='NONE')
print('EXPORTED',OUT,os.path.getsize(OUT))

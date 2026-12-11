# Build assets/weapons/car15-fpv.glb from hungdo's Delta CAR-15
# (assets/weapons/delta-car-15.glb, CC-BY): decimate 72,754 -> 21,818
# tris, split mag/trigger/charge part rigs by region, normalize to
# meters with grip at origin and muzzle -Z (BS hardpoint convention).
# Run: blender -b --python tools/car15_fpv_build.py
import bpy, bmesh, os
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
src = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                   "assets/weapons/delta-car-15.glb")
bpy.ops.import_scene.gltf(filepath=os.path.normpath(src))
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)
print("TRIS before", sum(tris(o) for o in meshes))
for o in meshes:
    bpy.context.view_layer.objects.active = o
    mod = o.modifiers.new("dec", "DECIMATE")
    mod.ratio = 0.30
    bpy.ops.object.modifier_apply(modifier=mod.name)
print("TRIS after decimate", sum(tris(o) for o in meshes))

# Separate parts by Blender-space box (x=gltf x, y=-gltf z, z=gltf y).
def separate(name, box):
    (x0, x1, y0, y1, z0, z1) = box
    def inside(f):
        return all(x0 <= v.co.x <= x1 and y0 <= v.co.y <= y1
                   and z0 <= v.co.z <= z1 for v in f.verts)
    new_objs = []
    for o in list(bpy.context.scene.objects):
        if o.type != 'MESH':
            continue
        bm = bmesh.new(); bm.from_mesh(o.data)
        faces = [f for f in bm.faces if inside(f)]
        if not faces:
            bm.free(); continue
        keep = set(faces)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in keep],
                         context='FACES_ONLY')
        me = bpy.data.meshes.new(name + "_mesh")
        bm.to_mesh(me); bm.free()
        for m in o.data.materials:
            me.materials.append(m)
        no = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(no)
        new_objs.append(no)
        bm2 = bmesh.new(); bm2.from_mesh(o.data)
        bmesh.ops.delete(bm2, geom=[f for f in bm2.faces if inside(f)],
                         context='FACES_ONLY')
        bm2.to_mesh(o.data); bm2.free()
    print(name, "parts", len(new_objs), "tris", sum(tris(o) for o in new_objs))
    return new_objs

separate("PartMag", (-95, -15, -40, 40, 60, 242))
separate("PartTrigger", (-12, 38, -25, 25, 222, 288))
separate("PartCharge", (68, 125, -30, 30, 338, 385))
for o in bpy.context.scene.objects:
    if o.type == 'MESH' and not o.name.startswith("Part"):
        o.name = "PartReceiver_" + o.name
# Grip centre Blender (55,0,190) -> origin; muzzle -X -> +Y Blender
# (-> glTF -Z); scale 0.00075 (1040 units -> 0.78 m).
for o in bpy.context.scene.objects:
    if o.type != 'MESH':
        continue
    for v in o.data.vertices:
        p = v.co - Vector((55, 0, 190))
        v.co = Vector((p.y, -p.x, p.z)) * 0.00075
    o.data.update()
print("TRIS final", sum(tris(o) for o in bpy.context.scene.objects
                        if o.type == 'MESH'))
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                   "assets/weapons/car15-fpv.glb")
bpy.ops.export_scene.gltf(filepath=os.path.normpath(out),
                          export_format='GLB', export_apply=True)
print("EXPORTED", out, os.path.getsize(os.path.normpath(out)))

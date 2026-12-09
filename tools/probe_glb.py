import bpy, sys

path = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)

print("=== OBJECTS ===")
for o in bpy.data.objects:
    print(f"{o.type:12s} {o.name}")

print("=== ARMATURES / BONES ===")
for o in bpy.data.objects:
    if o.type == 'ARMATURE':
        print(f"Armature {o.name}: {len(o.data.bones)} bones")
        for b in o.data.bones:
            print(f"  bone: {b.name} parent={b.parent.name if b.parent else '-'}")

print("=== ACTIONS ===")
for a in bpy.data.actions:
    print(f"Action {a.name}: {int(a.frame_range[1] - a.frame_range[0] + 1)} frames ({a.frame_range[0]:.0f}-{a.frame_range[1]:.0f})")
    # count bones moved via fcurves
    bones = set()
    for fc in a.fcurves:
        if fc.data_path.startswith('pose.bones['):
            bones.add(fc.data_path.split('"')[1])
    print(f"  moves {len(bones)} bones")

print("=== MESHES ===")
total_tris = 0
for o in bpy.data.objects:
    if o.type == 'MESH':
        me = o.data
        tris = sum(len(p.vertices) - 2 for p in me.polygons)
        total_tris += tris
        print(f"Mesh {o.name}: {len(me.vertices)} verts, {tris} tris, mats={[m.name if m else '?' for m in me.materials]}")
print(f"TOTAL tris: {total_tris}")

print("=== MATERIALS ===")
for m in bpy.data.materials:
    print(f"Material {m.name}")

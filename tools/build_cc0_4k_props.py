#!/usr/bin/env python3
"""Build CC0 4K-master prop GLBs (cc0-4k-dec23).

Sources are the Poly Haven CC0 4K masters in
~/workspace/cc0-4k-masters/models (out of repo/APK) plus the
yard-dec22 slat-crate/pallet sources. Each mesh is decimated
to its phone tri target, recentred on its base, UVs remapped
into the shared 4x4 yard atlas (tools/make_cc0_4k_derivatives.py
bakes yard_props_atlas tiers; tile order must match ATLAS_TILES
there) and exported texture-less; _yard_mat binds the atlas in
code, so every prop merges into the one yard_props draw.
Decimation is the LOD: merged static props have no per-prop
distance LOD in the arena merge.
Run: blender --background --python tools/build_cc0_4k_props.py
"""
import os

import bpy
from mathutils import Vector

MASTERS = os.path.expanduser("~/workspace/cc0-4k-masters/models/polyhaven")
YARD = os.path.expanduser("~/workspace/yard-assets-dec22/props")
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(REPO, "assets/props/yard-dec22")
TILES = 4

# name, source, atlas tile, tri target
PROPS = [
    ("barrel-blue", f"{MASTERS}/barrel_03/barrel_03_4k.gltf", 0, 550),
    ("barrel-red", f"{MASTERS}/Barrel_01/Barrel_01_4k.gltf", 1, 600),
    ("cement-bag", f"{MASTERS}/cement_bag/cement_bag_4k.gltf", 2, 300),
    ("old-tyre", f"{MASTERS}/old_tyre/old_tyre_4k.gltf", 3, 380),
    ("trashbag", f"{MASTERS}/trashbag/trashbag_4k.gltf", 4, 380),
    ("slat-crate",
     f"{YARD}/oga-crates-pallet-lucian/extracted/Crate_Crate.obj", 5, 700),
    ("pallet",
     f"{YARD}/oga-pallets-jameswhite/extracted/pallets.obj", 6, 240),
    ("generator",
     f"{MASTERS}/portable_generator/portable_generator_4k.gltf", 7, 700),
    ("jerrycan", f"{MASTERS}/metal_jerrycan/metal_jerrycan_4k.gltf",
     8, 350),
    ("military-crate",
     f"{MASTERS}/wooden_military_crate/wooden_military_crate_4k.gltf",
     9, 500),
    ("barrier02",
     f"{MASTERS}/concrete_road_barrier_02"
     "/concrete_road_barrier_02_4k.gltf", 10, 550),
    ("propane", f"{MASTERS}/propane_tank/propane_tank_4k.gltf", 11, 320),
]


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_file(path):
    ext = os.path.splitext(path)[1].lower()
    if ext in (".gltf", ".glb"):
        bpy.ops.import_scene.gltf(filepath=path)
    elif ext == ".obj":
        bpy.ops.wm.obj_import(filepath=path)
    else:
        raise ValueError(path)
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]


def tri_count(objs):
    total = 0
    for o in objs:
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
    return total


def decimate(objs, target):
    current = tri_count(objs)
    if current <= target:
        return
    ratio = target / current
    for o in objs:
        bpy.context.view_layer.objects.active = o
        mod = o.modifiers.new("dec", "DECIMATE")
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)


def bbox(objs):
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        for corner in o.bound_box:
            w = o.matrix_world @ Vector(corner)
            lo = Vector(map(min, lo, w))
            hi = Vector(map(max, hi, w))
    return lo, hi


def recentre_base(objs):
    lo, hi = bbox(objs)
    off = Vector((-(lo.x + hi.x) / 2.0, -(lo.y + hi.y) / 2.0, -lo.z))
    for o in objs:
        o.location += off
    bpy.context.view_layer.update()
    return hi - lo


def remap_uv_tile(objs, tile):
    tx, ty = tile % TILES, tile // TILES
    inset = 0.004
    for o in objs:
        uv = o.data.uv_layers.active
        if uv is None:
            continue
        for loop in uv.data:
            u = min(max(loop.uv.x, 0.0), 1.0)
            v = min(max(loop.uv.y, 0.0), 1.0)
            loop.uv = ((tx + inset + u * (1.0 - 2 * inset)) / TILES,
                       (ty + inset + v * (1.0 - 2 * inset)) / TILES)


def build_prop(name, src, tile, target):
    clear_scene()
    objs = import_file(src)
    before = tri_count(objs)
    decimate(objs, target)
    size = recentre_base(objs)
    remap_uv_tile(objs, tile)
    for o in objs:  # atlas bound in code; ship no material/texture
        o.data.materials.clear()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB",
                              use_selection=True, export_apply=True,
                              export_yup=True)
    print("CC0PROP %s tris %d -> %d size %.2f %.2f %.2f -> %s"
          % (name, before, tri_count(objs), size.x, size.y, size.z, path))


for name, src, tile, target in PROPS:
    build_prop(name, src, tile, target)
print("CC0PROP DONE")

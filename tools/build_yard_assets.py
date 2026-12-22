#!/usr/bin/env python3
"""Build yard-dec22 prop/structure GLBs + prop atlas (2026-12-22).

Sources are the CC0/CC-BY downloads staged outside the repo in
~/workspace/yard-assets-dec22 (see CREDITS.md / SOURCES.md for the
per-asset licence record). This script decimates each mesh to the
phone tri budget, recentres it on its base, remaps prop UVs into one
shared 1024 atlas (one merged draw for every yard prop in
scripts/arena_neon.gd) and exports texture-less GLBs; the atlas is
bound in code. Structures keep their flat material colours, which
arena_neon remaps onto the existing PBR tint-bake families.

Run: blender --background --python tools/build_yard_assets.py
"""
import os
import bpy
from mathutils import Vector

SRC = os.path.expanduser("~/workspace/yard-assets-dec22")
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(REPO, "assets/props/yard-dec22")
ATLAS = os.path.join(REPO, "assets/textures/yard_props_atlas_1k.jpg")
os.makedirs(OUT, exist_ok=True)

# name, source file, diffuse (atlas tile, in order), tri target
PROPS = [
    ("barrel-blue", "props/polyhaven/barrel_03/barrel_03_1k.gltf",
     "props/polyhaven/barrel_03/textures/barrel_03_diff_1k.jpg", 550),
    ("barrel-red", "props/polyhaven/Barrel_01/Barrel_01_1k.gltf",
     "props/polyhaven/Barrel_01/textures/Barrel_01_explosive_diff_1k.jpg", 600),
    ("cement-bag", "props/polyhaven/cement_bag/cement_bag_1k.gltf",
     "props/polyhaven/cement_bag/textures/cement_bag_diff_1k.jpg", 300),
    ("old-tyre", "props/polyhaven/old_tyre/old_tyre_1k.gltf",
     "props/polyhaven/old_tyre/textures/old_tyre_diff_1k.jpg", 380),
    ("trashbag", "props/polyhaven/trashbag/trashbag_1k.gltf",
     "props/polyhaven/trashbag/textures/trashbag_diff_1k.jpg", 380),
    ("slat-crate", "props/oga-crates-pallet-lucian/extracted/Crate_Crate.obj",
     "/tmp/yard-src/Crate_Crate_D.png", 700),
    ("pallet", "props/oga-pallets-jameswhite/extracted/pallets.obj",
     "props/oga-pallets-jameswhite/extracted/pallet_diffuse.png", 240),
]
# name, source file, tri target (0 = keep)
STRUCTURES = [
    ("gantry-crane", "structures/crane_dock-gantry-24m_37932.glb", 0),
    ("floodlight-mast", "structures/floodlight_yard-mast-12m_37939.glb", 750),
    ("scaffold-run", "structures/scaffold_run-4m_37937.glb", 0),
    ("staging-tower", "structures/scaffold_staging-tower-6m_37936.glb", 800),
]
TILES = 3  # 3x3 atlas, tiles filled row-major from bottom-left UV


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
    if target <= 0:
        return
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
    """Centre x/y on origin, base at z=0 (Blender up)."""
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


def export_glb(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB",
                              use_selection=True, export_apply=True,
                              export_yup=True)
    print("YARD %s tris=%d -> %s" % (name, tri_count(objs), path))


def build_prop(name, src, tile, target):
    clear_scene()
    objs = import_file(os.path.join(SRC, src) if not src.startswith("/") else src)
    decimate(objs, target)
    size = recentre_base(objs)
    remap_uv_tile(objs, tile)
    for o in objs:  # atlas bound in code; ship no material/texture
        o.data.materials.clear()
    print("YARD %s size=%.2f %.2f %.2f" % (name, size.x, size.y, size.z))
    export_glb(name, objs)


def build_structure(name, src, target):
    clear_scene()
    objs = import_file(os.path.join(SRC, src))
    decimate(objs, target)
    size = recentre_base(objs)
    for o in objs:  # keep base colours, drop any texture nodes
        for slot in o.material_slots:
            mat = slot.material
            if mat and mat.use_nodes:
                bsdf = next((n for n in mat.node_tree.nodes
                             if n.type == "BSDF_PRINCIPLED"), None)
                if bsdf:
                    col = bsdf.inputs["Base Color"].default_value
                    mat.node_tree.nodes.clear()
                    out = mat.node_tree.nodes.new("ShaderNodeOutputMaterial")
                    new = mat.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
                    new.inputs["Base Color"].default_value = col
                    mat.node_tree.links.new(new.outputs[0], out.inputs[0])
    print("YARD %s size=%.2f %.2f %.2f" % (name, size.x, size.y, size.z))
    export_glb(name, objs)


def build_atlas():
    """Paste each prop diffuse into its 3x3 tile (Blender UV space:
    tile row 0 is the image bottom, matching remap_uv_tile)."""
    size = 1024
    tile_px = size // TILES
    atlas = bpy.data.images.new("yard_atlas", size, size, alpha=False)
    px = [0.5, 0.5, 0.5, 1.0] * (size * size)
    for i, (_name, _src, diffuse, _t) in enumerate(PROPS):
        path = diffuse if diffuse.startswith("/") else os.path.join(SRC, diffuse)
        img = bpy.data.images.load(path)
        img.scale(tile_px, tile_px)
        src_px = list(img.pixels)
        tx, ty = (i % TILES) * tile_px, (i // TILES) * tile_px
        for y in range(tile_px):
            dst = ((ty + y) * size + tx) * 4
            src_off = y * tile_px * 4
            px[dst:dst + tile_px * 4] = src_px[src_off:src_off + tile_px * 4]
        bpy.data.images.remove(img)
    atlas.pixels = px
    atlas.filepath_raw = ATLAS
    atlas.file_format = "JPEG"
    atlas.save()
    print("YARD atlas ->", ATLAS)


for i, (name, src, _diffuse, target) in enumerate(PROPS):
    build_prop(name, src, i, target)
for name, src, target in STRUCTURES:
    build_structure(name, src, target)
clear_scene()
build_atlas()
print("YARD DONE")

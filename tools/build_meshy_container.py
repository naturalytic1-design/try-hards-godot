## Build mobile container LODs from Patrick's Meshy container.
##
## Source: Meshy_AI_Shipping_Container_Lite_20261222 zip supplied
## by Patrick 2026-12-22 (image-to-3D of the reference yard's white
## "tex" container; 172,490 tris, 2K PBR, single mesh/UV set).
## Judged in Blender renders vs the shipped 3dassets CC0 box:
## cleaner corrugation, corner castings, door rods/handles and
## readable lettering at the same near tri count, so it replaces
## it. White albedo = tintable per livery in Godot.
##
## Output: assets/props/container-meshy.glb (near, ~1.38k tris,
## ratio 0.008 -- render-checked near-identical to source) and
## container-meshy-far.glb (backdrop, ~0.35k, ratio 0.002), no
## embedded textures (Godot material owns the downscaled maps in
## assets/textures/meshy_container_*). Origin centred, exact
## 6.1 x 2.6 x 2.44 m arena standard, door end +X.
##
## Run: blender -b --python tools/build_meshy_container.py -- <zip>
import bpy
import glob
import os
import sys
import tempfile
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RATIOS = {"near": 0.008, "far": 0.002}
# Blender dims of source: x length, y depth, z height.
TARGET = (6.1, 2.44, 2.6)


def build(lod, fbx):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=fbx)
    obj = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    # Generated mesh ships inward normals on some faces: Cycles
    # flips them, Godot shades those faces black. Force outward.
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    # Custom split normals survive winding fixes and still shade
    # black in Godot; drop them so export recomputes from faces.
    try:
        obj.data.free_normals_split()
    except Exception:
        pass
    mod = obj.modifiers.new("dec", "DECIMATE")
    mod.ratio = RATIOS[lod]
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    dims = obj.dimensions
    obj.scale = (TARGET[0] / dims.x, TARGET[1] / dims.y,
                 TARGET[2] / dims.z)
    obj.location = (0, 0, 0)
    bpy.ops.object.transform_apply(location=True, rotation=True,
                                   scale=True)
    # White vertex colour: Godot bakes AO + livery tint into it.
    attr = obj.data.color_attributes.new(
        name="Col", type="FLOAT_COLOR", domain="POINT")
    for i in range(len(obj.data.vertices)):
        attr.data[i].color = (1.0, 1.0, 1.0, 1.0)
    obj.name = "panel"
    # Strip material/textures: Godot owns the maps.
    obj.data.materials.clear()
    obj.data.calc_loop_triangles()
    print(lod, "tris", len(obj.data.loop_triangles),
          "dims", tuple(round(d, 3) for d in obj.dimensions))
    path = os.path.join(
        ROOT, "assets/props/container-meshy%s.glb"
        % ("" if lod == "near" else "-far"))
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB",
                              use_selection=True, export_apply=True,
                              export_tangents=True)


def main():
    zip_path = sys.argv[sys.argv.index("--") + 1]
    with tempfile.TemporaryDirectory() as tmp:
        with zipfile.ZipFile(zip_path) as z:
            z.extractall(tmp)
        fbx = glob.glob(os.path.join(tmp, "**", "*.fbx"),
                        recursive=True)[0]
        for lod in ("near", "far"):
            build(lod, fbx)


main()

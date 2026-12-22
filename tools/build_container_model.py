## Build mobile container LODs from the CC0 source model.
##
## Source: "Shipping Container 6 m (FPS Survival Forest Outpost)",
## 3dassets.dev, CC0 1.0 Universal
## (https://3dassets.dev/assets/fps-survival-forest-outpost-shipping-container-9486906f),
## vendored at assets/props/source/shipping-container-6m-3dassets-cc0.glb
## (11,696 tris, 5 materials). Patrick 2026-12-21 pivot: real CC0
## model instead of boxy procedural containers.
##
## Output: assets/props/container-6m.glb (near, ~1.4k tris;
## ref-dec22 panel protected, rivet hardware decimated harder
## so corrugation/doors survive at the same total) and
## container-6m-far.glb (backdrop, ~260 tris), each two objects:
##   panel    - corrugated shell/doors/roof, white vertex colour;
##              Godot applies the tinted Poly Haven steel PBR
##              (triplanar), so tint identity stays per-instance.
##   hardware - frame castings/rails (gunmetal), locking rods,
##              handles, hinges (steel), rust patches, rubber
##              seals; material colours baked into vertex colours,
##              one shared vertex-colour material in Godot.
## Origin centred, exact 6.1 x 2.6 x 2.44 m (arena container
## standard), door end +X, matching the procedural mesh it replaces.
##
## Run: blender -b --python tools/build_container_model.py
import bpy
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets/props/source/shipping-container-6m-3dassets-cc0.glb")

# Per-object decimate ratios, keyed by (material, is_door).
# Door steel (rods/handles) is protected; gunmetal frame carries
# thousands of rivet tris that vanish first.
RATIOS = {
    "near": {("panel", False): 0.38, ("panel", True): 0.34,
             ("gunmetal", False): 0.04, ("steel", False): 0.015,
             ("steel", True): 0.12, ("rubber", False): 0.04},
    "far": {("panel", False): 0.15, ("panel", True): 0.10,
            ("gunmetal", False): 0.015, ("steel", False): 0.02,
            ("steel", True): 0.06, ("rubber", False): 0.04},
}
# Hardware vertex colours (linear-ish, tuned in Godot renders):
# gunmetal frame, galvanised rods, rust, rubber seal.
HW_COLORS = {
    "gunmetal": (0.30, 0.32, 0.35, 1.0),
    "steel": (0.78, 0.81, 0.85, 1.0),
    "rust": (0.30, 0.18, 0.11, 1.0),
    "rubber": (0.05, 0.05, 0.055, 1.0),
}


def build(lod):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for o in objs:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        o.select_set(False)
    panel_parts, hw_parts = [], []
    for o in objs:
        mat = o.data.materials[0].name if o.data.materials else ""
        if mat == "rust":
            # Interior rust lining sheet: exposed as flat orange
            # slabs once the shell decimates. Drop it; the steel
            # PBR carries rust/grime on the panel instead.
            bpy.data.objects.remove(o, do_unlink=True)
            continue
        is_door = o.name.startswith("end-")
        ratio = RATIOS[lod].get((mat, is_door), 0.1)
        bpy.context.view_layer.objects.active = o
        mod = o.modifiers.new("dec", "DECIMATE")
        mod.ratio = ratio
        bpy.ops.object.modifier_apply(modifier=mod.name)
        # Vertex colour: panel white (tint multiplies in Godot),
        # hardware carries its material colour.
        col = (1.0, 1.0, 1.0, 1.0) if mat == "panel" else HW_COLORS.get(mat, (1, 1, 1, 1))
        attr = o.data.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="POINT")
        for d in attr.data:
            d.color = col
        o.data.materials.clear()
        (panel_parts if mat == "panel" else hw_parts).append(o)
    out = []
    for name, parts in (("panel", panel_parts), ("hardware", hw_parts)):
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        bpy.ops.object.join()
        joined = bpy.context.view_layer.objects.active
        joined.name = name
        out.append(joined)
    # Bake object locations into mesh data first (join keeps the
    # active part's origin; recentring math below is world-space).
    for o in out:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        o.select_set(False)
    # Centre origin, scale to exact arena standard 6.1 x 2.44 x 2.6
    # (Blender axes: x length, y depth, z height).
    mins = [1e9] * 3
    maxs = [-1e9] * 3
    for o in out:
        for c in o.bound_box:
            w = o.matrix_world @ __import__("mathutils").Vector(c)
            for i in range(3):
                mins[i] = min(mins[i], w[i])
                maxs[i] = max(maxs[i], w[i])
    size = [maxs[i] - mins[i] for i in range(3)]
    target = [6.1, 2.44, 2.6]
    for o in out:
        o.scale = [target[i] / size[i] for i in range(3)]
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        o.select_set(False)
        # Recentring via mesh translation (origin stays at 0,0,0).
        cx = (mins[0] + maxs[0]) / 2 * target[0] / size[0]
        cy = (mins[1] + maxs[1]) / 2 * target[1] / size[1]
        cz = (mins[2] + maxs[2]) / 2 * target[2] / size[2]
        o.data.transform(__import__("mathutils").Matrix.Translation((-cx, -cy, -cz)))
    tris = 0
    for o in out:
        t = sum(len(p.vertices) - 2 for p in o.data.polygons)
        tris += t
        print("CONTAINER %s %s tris=%d" % (lod, o.name, t))
    print("CONTAINER %s total tris=%d" % (lod, tris))
    path = os.path.join(ROOT, "assets/props/container-6m%s.glb" % ("" if lod == "near" else "-far"))
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB",
                              export_apply=True, export_animations=False)
    print("CONTAINER wrote", path)


for lod in ("near", "far"):
    build(lod)

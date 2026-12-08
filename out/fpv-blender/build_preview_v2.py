"""A2b FPV preview rebuild (Blender 5.3.0, EEVEE).
Fixes diagnosed in out/a2b-audit.md against A2's fpv-preview-scene.blend:
 1. Active action was ads_idle for the whole 240-frame render (no walk bob,
    static hands) -> render ONE action per section, set explicitly.
 2. Camera 0.22 m right of the gun centreline, level, no yaw compensation
    -> gun at the right edge, bottom-clipped, axis steep. Move camera onto
    the gun centreline (X = gun X) and pitch down 15 deg so the gun centre
    sits near frame centre.
 3. Gun offset wrong: right hand sat 0.10 m ahead of the pistol grip and
    0.14-0.22 m above it; left hand 0.07-0.12 m ahead of the handguard and
    0.09 m above it (hands floating above the gun). Shift the gun mesh
    (0, -0.10, +0.06) in armature space so the grip meets the right hand
    and the handguard meets the left hand. Verified by re-probe below.
 4. Grey void + chrome look: world 0.45 grey reflected in the steel.
    Dark world (0.03) + ground plane + key/fill/rim lights so the metals
    read as gunmetal/steel and the walnut shows.
 5. Cycles 16 samples took ~13 min / 32 frames -> EEVEE for the preview.
Sections (gun-hold clips only -- these are the clips the game actually
plays for the FPV arms; run shares the walk clip in-game, see audit):
  idle ads_idle 36f | walk ads_walk 48f | run ads_walk 48f |
  sprint tac_sprint 48f | strafe ads_strafe 48f
Run:  blender -b out/fpv-blender/fpv-preview-scene.blend --python out/fpv-blender/build_preview_v2.py
Output: out/fpv-blender/preview-v2/<section>/frame_%04d.png + fpv-preview-v2.mp4
"""
import bpy
import math
import os
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

BASE = "/home/hatch/workspace/try-hards-fpv-feel/out/fpv-blender"
OUT = os.path.join(BASE, "preview-v2")
LOG = os.path.join(BASE, "preview-v2-build.log")
BLENDER = "5.3.0"

log_lines = []


def log(msg):
    print("[v2]", msg, flush=True)
    log_lines.append(msg)


# ---------------------------------------------------------------- scene fix
sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x = 1280
sc.render.resolution_y = 720
sc.render.fps = 24
sc.render.image_settings.file_format = "PNG"

# Dark world so metals don't reflect a grey void; a little ambient so the
# steel doesn't go black (EEVEE needs something to reflect).
world = bpy.data.worlds["PreviewWorld"]
bg = world.node_tree.nodes["Background"]
bg.inputs[0].default_value = (0.03, 0.03, 0.035, 1.0)
bg.inputs[1].default_value = 0.6

# Ground plane at Z=0 (character stands on Z=0), dark, rough -- gives the
# lower frame something to sit on instead of void.
if "Ground" not in bpy.data.objects:
    bpy.ops.mesh.primitive_plane_add(size=30, location=(0, -3, 0))
    g = bpy.context.active_object
    g.name = "Ground"
    mat = bpy.data.materials.new("GroundMat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.05, 0.05, 0.055, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.95
    g.data.materials.append(mat)
else:
    g = bpy.data.objects["Ground"]
g.hide_render = False

# Lights: keep KeySun + Fill, add a warm rim/area from front-above so the
# walnut + steel get a specular edge instead of flat grey.
sun = bpy.data.objects["KeySun"]
sun.data.energy = 3.0
fill = bpy.data.objects["Fill"]
fill.data.energy = 25.0
if "Rim" not in bpy.data.objects:
    ld = bpy.data.lights.new("Rim", "AREA")
    ld.energy = 120.0
    ld.shape = "DISK"
    ld.size = 1.5
    rim = bpy.data.objects.new("Rim", ld)
    sc.collection.objects.link(rim)
    rim.location = (-0.6, -2.5, 3.2)
    rim.rotation_euler = (math.radians(55), math.radians(-20), 0)

# --- gun offset fix (measured, see audit) ---
gun = bpy.data.objects["AK_Rifle"]
log("gun loc before " + str(tuple(round(v, 3) for v in gun.location)))
gun.location = (gun.location.x, gun.location.y - 0.10, gun.location.z + 0.06)
log("gun loc after  " + str(tuple(round(v, 3) for v in gun.location)))

# --- camera fix: onto the gun centreline, pitched down 15 deg ---
cam = bpy.data.objects["FPV_Cam"]
cam.location = (-0.041, 0.36, 1.951)
cam.rotation_euler = (math.radians(75), 0, math.radians(180))  # X=75 -> 15 deg DOWN (X=105 pitched UP; fixed)
log("cam loc %s rot %s" % (
    tuple(round(v, 3) for v in cam.location),
    tuple(round(math.degrees(v), 1) for v in cam.rotation_euler)))
log("cam forward " + str(tuple(
    round(v, 3) for v in (cam.matrix_world.to_quaternion() @ Vector((0, 0, -1))))))


def set_label(name):
    for o in bpy.data.objects:
        if o.type == "FONT":
            o.hide_render = not o.name.startswith("Label_" + name)


def make_label(name, text):
    src = bpy.data.objects.get("Label_WALK")
    new = src.copy()
    new.data = src.data.copy()
    new.data.body = text
    new.name = "Label_" + name
    sc.collection.objects.link(new)
    return new


if "Label_IDLE" not in bpy.data.objects:
    make_label("IDLE", "IDLE")

# ------------------------------------------------------------- verify fix
arm = bpy.data.objects["SmartRigArmature"]


def probe(action_name, frame):
    arm.animation_data.action = bpy.data.actions[action_name]
    sc.frame_set(frame)
    bpy.context.view_layer.update()
    out = {}
    for bn in ("mixamorig:RightHand", "mixamorig:LeftHand"):
        p = arm.matrix_world @ arm.pose.bones[bn].head
        out[bn] = (tuple(round(v, 3) for v in p),
                   tuple(round(v, 3) for v in world_to_camera_view(sc, sc.camera, p)))
    mw = gun.matrix_world
    bb = [mw @ Vector(c) for c in gun.bound_box]
    out["gun_bbox"] = (
        tuple(round(min(v[i] for v in bb), 3) for i in range(3)),
        tuple(round(max(v[i] for v in bb), 3) for i in range(3)))
    # grip point: walnut verts, rear half, lowest Z band -> grip centre
    # (measured pre-shift at world Y~-0.22, Z~1.66); recompute post-shift.
    return out


for act, fr in (("ads_walk", 1), ("ads_walk", 24), ("tac_sprint", 1),
                ("ads_strafe", 1)):
    r = probe(act, fr)
    log("PROBE %s f%d R hand world %s ndc %s | L hand world %s ndc %s | gun bbox %s..%s" % (
        act, fr, r["mixamorig:RightHand"][0], r["mixamorig:RightHand"][1],
        r["mixamorig:LeftHand"][0], r["mixamorig:LeftHand"][1],
        r["gun_bbox"][0], r["gun_bbox"][1]))

# Sprint framing check with the 40-deg look-down.
cam.rotation_euler = (math.radians(50), 0, math.radians(180))
r = probe("tac_sprint", 1)
log("PROBE tac_sprint f1 pitch40 R hand ndc %s | L hand ndc %s | gun bbox %s..%s" % (
    r["mixamorig:RightHand"][1], r["mixamorig:LeftHand"][1],
    r["gun_bbox"][0], r["gun_bbox"][1]))
cam.rotation_euler = (math.radians(75), 0, math.radians(180))

# gun-follow check: does the gun bbox move with the hand in ads_walk?
bb1 = probe("ads_walk", 1)["gun_bbox"]
bb2 = probe("ads_walk", 12)["gun_bbox"]
bb3 = probe("ads_walk", 24)["gun_bbox"]
log("GUN-FOLLOW ads_walk bbox min f1 %s f12 %s f24 %s" % (bb1[0], bb2[0], bb3[0]))

# ---------------------------------------------------------------- render
# pitch_down_deg: look-down angle for the section. 15 deg centres the
# aim-pose gun; tac_sprint's world pose drops the gun to waist height,
# so it needs 40 deg or the gun leaves the frame (see audit).
SECTIONS = [
    ("idle", "ads_idle", 1, 36, "IDLE", 15),
    ("walk", "ads_walk", 1, 48, "WALK", 15),
    ("run", "ads_walk", 1, 48, "RUN", 15),
    ("sprint", "tac_sprint", 1, 48, "SPRINT", 40),
    ("strafe", "ads_strafe", 1, 48, "STRAFE", 15),
]

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BASE, "fpv-preview-scene-v2.blend"))
log("saved fpv-preview-scene-v2.blend (Blender %s, EEVEE, 1280x720@24)" % BLENDER)

for slug, action_name, f0, f1, label, pitch_down in SECTIONS:
    cam.rotation_euler = (math.radians(90 - pitch_down), 0, math.radians(180))
    arm.animation_data.action = bpy.data.actions[action_name]
    set_label(label)
    sc.frame_start = f0
    sc.frame_end = f1
    d = os.path.join(OUT, slug)
    os.makedirs(d, exist_ok=True)
    sc.render.filepath = os.path.join(d, "frame_")
    log("RENDER %s action=%s frames %d..%d label=%s pitch_down=%d" % (slug, action_name, f0, f1, label, pitch_down))
    bpy.ops.render.render(animation=True)
    log("DONE %s" % slug)

with open(LOG, "w") as f:
    f.write("\n".join(log_lines) + "\n")
log("ALL SECTIONS DONE")

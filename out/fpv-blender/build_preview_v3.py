"""A2b FPV preview v3 (Blender 5.3.0, CYCLES).
Rebuilds on fpv-preview-scene-v2.blend (gun offset + dark world + ground
already in). Fixes found by viewing v2 idle frame_0001/0002:

1. LABELS: v2 showed IDLE + WALK overlapping. Cause: the label FONT
   objects carry ACTIONS (Label_WALKAction etc.) that key their
   visibility per section -- my set_label(hide_render) lost to the
   action evaluation every frame. Fix: hide ALL font objects and clear
   their animation_data; labels are burned in by ffmpeg drawtext at
   concat time instead.
2. CAMERA BEHIND THE HEAD: v2's camera (-0.041, 0.36, 1.951) sits 0.45 m
   BEHIND the head bone (head world (0.013,-0.092,1.757), head verts
   Z 1.77..2.05 -- the camera is inside the head's Z range). The frame
   is filled by the character's own back/shoulders (grey tripo mesh) with
   the gun as a thin foreshortened strip. Fix: camera AT the eye
   (Head-bone head + forward/up offset, +0.12 m right so the barrel reads
   diagonally, Godot HIP-style), looking at the gun bbox centre
   (to_track_quat), and a Mask modifier hiding the head/neck verts
   (union of Neck/Head/HeadTop_End/headfront groups) so the skull --
   which the camera now sits inside -- never renders.
3. ENGINE: lavapipe EEVEE is ~3 min/frame headless (software Vulkan).
   A2's Cycles was ~24 s/frame at 16 samples, so v3 uses CYCLES, 8
   samples, no denoise, limited bounces (~12-15 s/frame expected).
   Sections shortened to 24f idle + 36f each movement = 168 frames.

Usage: one section per invocation (VM restarts lose at most one section):
  blender -b out/fpv-blender/fpv-preview-scene-v2.blend --python out/fpv-blender/build_preview_v3.py -- <section>
  sections: idle walk run sprint strafe
Output: out/fpv-blender/preview-v3/<section>/frame_%04d.png
A 1-frame check: -- <section> check  (renders only the section's mid frame)
"""
import bpy
import math
import os
import sys
from mathutils import Vector

BASE = "/home/hatch/workspace/try-hards-fpv-feel/out/fpv-blender"
OUT = os.path.join(BASE, "preview-v3")
BLENDER = "5.3.0"

argv = sys.argv[sys.argv.index("--") + 1:]
SECTION = argv[0]
CHECK_ONLY = len(argv) > 1 and argv[1] == "check"

SECTIONS = {
    "idle": ("ads_idle", 1, 24),
    "walk": ("ads_walk", 1, 36),
    "run": ("ads_walk", 1, 36),
    "sprint": ("tac_sprint", 1, 36),
    "strafe": ("ads_strafe", 1, 36),
}
action_name, f0, f1 = SECTIONS[SECTION]

sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 8
sc.cycles.use_denoising = True
sc.cycles.max_bounces = 4
sc.cycles.diffuse_bounces = 2
sc.cycles.glossy_bounces = 2
sc.cycles.transmission_bounces = 0
sc.cycles.volume_bounces = 0
sc.render.resolution_x = 1280
sc.render.resolution_y = 720
sc.render.fps = 24
sc.render.image_settings.file_format = "PNG"
cam_data = bpy.data.objects["FPV_Cam"].data
cam_data.lens = 14.3  # 80 deg vertical FOV, matches Godot

arm = bpy.data.objects["SmartRigArmature"]
gun = bpy.data.objects["AK_Rifle"]
cam = bpy.data.objects["FPV_Cam"]
mesh = bpy.data.objects["tripo_node_1c41c632-fff3-4c44-b880-9c95ea64aecb_skinned"]

# --- labels: hide all font objects, strip their actions (they key visibility) ---
for o in bpy.data.objects:
    if o.type == "FONT":
        o.hide_render = True
        o.animation_data_clear()

# --- arms-only mask: render the arm chains + hands only (the game
# viewmodel is arms + gun; the full-body torso/head/legs must not show).
# The head mask from the first check is subsumed (head verts have no arm
# weights, so they are hidden too).
ARM_GROUPS = {
    "mixamorig:LeftForeArm", "mixamorig:LeftHand",
    "mixamorig:RightForeArm", "mixamorig:RightHand",
}
ARM_FINGERS = ("Index", "Middle", "Ring", "Pinky", "Thumb")
if "KeepArms" not in mesh.vertex_groups:
    vg = mesh.vertex_groups.new(name="KeepArms")
    kept = 0
    for v in mesh.data.vertices:
        w = 0.0
        for g in v.groups:
            nm = mesh.vertex_groups[g.group].name
            if nm in ARM_GROUPS or (("Hand" in nm) and any(f in nm for f in ARM_FINGERS)):
                w = max(w, g.weight)
        if w > 0.01:
            vg.add([v.index], w, "REPLACE")
            kept += 1
    mod = mesh.modifiers.new("KeepArmsMask", "MASK")
    mod.vertex_group = "KeepArms"
    print("[v3] KeepArms group: %d verts" % kept, flush=True)

# --- camera: eye position + look at the gun bbox centre (per section) ---
arm.animation_data.action = bpy.data.actions[action_name]
sc.frame_set(f0)
bpy.context.view_layer.update()
head = arm.matrix_world @ arm.pose.bones["mixamorig:Head"].head
eye = Vector((head.x + 0.10, head.y + 0.03, head.z + 0.26))
mw = gun.matrix_world
bb = [mw @ Vector(c) for c in gun.bound_box]
gun_centre = Vector((
    sum(c.x for c in bb) / 8, sum(c.y for c in bb) / 8, sum(c.z for c in bb) / 8))
cam.location = eye
direction = gun_centre - eye
cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
print("[v3] %s action=%s eye=%s gun_centre=%s cam_rot_deg=%s" % (
    SECTION, action_name,
    tuple(round(v, 3) for v in eye),
    tuple(round(v, 3) for v in gun_centre),
    tuple(round(math.degrees(v), 1) for v in cam.rotation_euler)), flush=True)

d = os.path.join(OUT, SECTION)
os.makedirs(d, exist_ok=True)
sc.render.filepath = os.path.join(d, "frame_")
if CHECK_ONLY:
    mid = (f0 + f1) // 2
    sc.frame_set(mid)
    sc.render.filepath = os.path.join(d, "check_%s" % SECTION)
    bpy.ops.render.render(write_still=True)
    print("[v3] CHECK frame rendered: %s/check_%s.png (frame %d)" % (d, SECTION, mid), flush=True)
else:
    sc.frame_start = f0
    sc.frame_end = f1
    bpy.ops.render.render(animation=True)
    print("[v3] DONE %s frames %d..%d" % (SECTION, f0, f1), flush=True)

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BASE, "fpv-preview-scene-v3.blend"))
print("[v3] saved fpv-preview-scene-v3.blend", flush=True)

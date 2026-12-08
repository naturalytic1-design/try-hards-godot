"""Measure arm-chain joint positions in weapon clips (Blender 5.3).

For each action, samples shoulder/elbow/hand positions (armature space)
at a frame, plus the spine/head positions, so reach gaps can be computed
against the gun grip targets.

Gun targets in Blender armature space (derived from viewmodel_arms.gd:
Godot rig-space R grip (-0.063, 1.591, 0.32), L foregrip (-0.063, 1.611,
0.68); Godot->Blender (x,y,z) -> (x,-z,y)):
  R_GRIP   = (-0.063, -0.32, 1.591)
  L_FOREGRIP = (-0.063, -0.68, 1.611)
  L_HANDGUARD_REAR = (-0.063, -0.12, 1.591)  # handguard rear (z -0.12 gun space)

Usage: blender -b --factory-startup -P measure_chain.py -- --glb PATH --actions ads_idle,ads_walk [--frame 12]
"""
import sys
import math

import bpy
from mathutils import Vector

BONES = ["mixamorig:Spine", "mixamorig:Spine1", "mixamorig:Spine2",
         "mixamorig:Neck", "mixamorig:Head",
         "mixamorig:LeftShoulder", "mixamorig:LeftArm", "mixamorig:LeftForeArm", "mixamorig:LeftHand",
         "mixamorig:RightShoulder", "mixamorig:RightArm", "mixamorig:RightForeArm", "mixamorig:RightHand",
         "mixamorig:Hips"]


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    out = {"actions": None, "frame": 12}
    i = 0
    while i < len(argv):
        if argv[i] == "--glb" and i + 1 < len(argv):
            out["glb"] = argv[i + 1]
            i += 2
        elif argv[i] == "--actions" and i + 1 < len(argv):
            out["actions"] = argv[i + 1].split(",")
            i += 2
        elif argv[i] == "--frame" and i + 1 < len(argv):
            out["frame"] = int(argv[i + 1])
            i += 2
        else:
            i += 1
    return out


def main():
    args = parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=args["glb"])
    arm = None
    for ob in bpy.data.objects:
        if ob.type == "ARMATURE" and "SmartRig" in ob.name:
            arm = ob
            break
    if arm is None:
        for ob in bpy.data.objects:
            if ob.type == "ARMATURE":
                arm = ob
                break
    if arm.animation_data is None:
        arm.animation_data_create()
    targets = {
        "R_GRIP": Vector((-0.063, -0.32, 1.591)),
        "L_FOREGRIP": Vector((-0.063, -0.68, 1.611)),
        "L_HANDGUARD": Vector((-0.063, -0.12, 1.591)),
    }
    for act in bpy.data.actions:
        if args["actions"] and act.name not in args["actions"]:
            continue
        arm.animation_data.action = act
        bpy.context.scene.frame_set(args["frame"])
        bpy.context.view_layer.update()
        pos = {}
        for b in BONES:
            pb = arm.pose.bones.get(b)
            if pb is not None:
                pos[b] = Vector(pb.matrix.translation)
        print("CLIP %s @f%d" % (act.name, args["frame"]))
        for b in BONES:
            if b in pos:
                print("  %-28s %s" % (b, [round(v, 4) for v in pos[b]]))
        ls = pos["mixamorig:LeftShoulder"]
        rs = pos["mixamorig:RightShoulder"]
        for name, t in targets.items():
            side = ls if "L_" in name else rs
            print("  REACH %-14s shoulder->target %.4f m (arm max %.4f)" % (
                name, (t - side).length,
                (pos["mixamorig:LeftArm"] - ls).length + (pos["mixamorig:LeftForeArm"] - pos["mixamorig:LeftArm"]).length if "L_" in name else
                (pos["mixamorig:RightArm"] - rs).length + (pos["mixamorig:RightForeArm"] - pos["mixamorig:RightArm"]).length))
        # Elbow angles now.
        for side in ("Left", "Right"):
            s = pos["mixamorig:%sShoulder" % side]
            a = pos["mixamorig:%sArm" % side]
            f = pos["mixamorig:%sForeArm" % side]
            h = pos["mixamorig:%sHand" % side]
            v1 = (a - s).normalized()
            v2 = (f - a).normalized()
            v3 = (h - f).normalized()
            print("  ELBOW %-5s shoulder-arm %5.1f deg arm-fore %5.1f deg" % (
                side, math.degrees(v1.angle(v2)), math.degrees(v2.angle(v3))))


if __name__ == "__main__":
    main()

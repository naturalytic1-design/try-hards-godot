"""Measure hand-bone positions through the weapon clips (Blender 5.3).

Imports character-weapon-clips.glb, and for each action samples the
SmartRig left/right hand bones in ARMATURE space at several frames.
Also prints the rest-pose hand positions and the armature object matrix,
so the Blender<->Godot axis mapping can be derived from the known
Godot numbers (viewmodel_arms.gd header: ads_idle @0.5s R hand
(-0.063, 1.511, 0.358), L hand (-0.085, 1.552, 0.493) in Godot rig space).

Usage: blender -b --factory-startup -P measure_hands.py -- --glb PATH [--actions a,b,c]
"""
import sys
import json
import math

import bpy
from mathutils import Vector


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    out = {"actions": None}
    i = 0
    while i < len(argv):
        if argv[i] == "--glb" and i + 1 < len(argv):
            out["glb"] = argv[i + 1]
            i += 2
        elif argv[i] == "--actions" and i + 1 < len(argv):
            out["actions"] = argv[i + 1].split(",")
            i += 2
        else:
            i += 1
    return out


def bone_arm_space(arm_obj, bone_name):
    pb = arm_obj.pose.bones.get(bone_name)
    if pb is None:
        return None
    # pose bone matrix is in armature-object space already.
    return Vector(pb.matrix.translation)


def main():
    args = parse_args()
    glb = args["glb"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)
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
    print("ARMATURE %s matrix_world=%s" % (arm.name, [round(v, 4) for v in arm.matrix_world.to_translation()]))
    print("ARMATURE rotation=%s scale=%s" % (
        [round(math.degrees(a), 2) for a in arm.rotation_euler], [round(s, 4) for s in arm.scale]))
    # Rest pose hand positions (armature space, frame-independent).
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()
    for b in ("mixamorig:RightHand", "mixamorig:LeftHand",
              "mixamorig:RightShoulder", "mixamorig:LeftShoulder"):
        p = bone_arm_space(arm, b)
        print("REST %-26s %s" % (b, [round(v, 4) for v in p] if p else None))
    # Rest segment lengths (shoulder->elbow->hand) for the IK reach check.
    def rest_len(a, b):
        pa = arm.data.bones[a].matrix_local.translation
        pbv = arm.data.bones[b].matrix_local.translation
        # matrix_local is bone-space; use head positions instead.
        ha = arm.data.bones[a].head_local
        hb = arm.data.bones[b].head_local
        return (hb - ha).length
    print("REST_LEN L upper %0.4f fore %0.4f | R upper %0.4f fore %0.4f" % (
        rest_len("mixamorig:LeftArm", "mixamorig:LeftForeArm"),
        rest_len("mixamorig:LeftForeArm", "mixamorig:LeftHand"),
        rest_len("mixamorig:RightArm", "mixamorig:RightForeArm"),
        rest_len("mixamorig:RightForeArm", "mixamorig:RightHand")))
    if arm.animation_data is None:
        arm.animation_data_create()
    want = args["actions"]
    for act in bpy.data.actions:
        if want and act.name not in want:
            continue
        arm.animation_data.action = act
        # Blender 5.3 auto-picks the slot for a single-slot action.
        f0, f1 = int(act.frame_start), int(act.frame_end)
        frames = sorted(set([f0, 12, 24, 36, f1]))
        rows = []
        for f in frames:
            bpy.context.scene.frame_set(f)
            bpy.context.view_layer.update()
            r = bone_arm_space(arm, "mixamorig:RightHand")
            l = bone_arm_space(arm, "mixamorig:LeftHand")
            rows.append((f, [round(v, 4) for v in r], [round(v, 4) for v in l]))
        # Spread of each hand across the clip (max-min per axis).
        def spread(idx):
            xs = [row[idx][0] for row in rows]
            ys = [row[idx][1] for row in rows]
            zs = [row[idx][2] for row in rows]
            return [round(max(xs) - min(xs), 4), round(max(ys) - min(ys), 4), round(max(zs) - min(zs), 4)]
        print("CLIP %-16s frames %d..%d hand-spread R%s L%s" % (act.name, f0, f1, spread(1), spread(2)))
        for f, r, l in rows:
            print("  f%-3d R %s  L %s" % (f, r, l))


if __name__ == "__main__":
    main()

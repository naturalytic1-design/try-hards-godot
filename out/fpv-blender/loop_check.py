"""Loop-pop check for locomotion loops (Blender 5.3).

For each named action in a GLB, compare the evaluated pose at the first
keyframe vs the last keyframe, per bone: max rotation delta (deg) and max
position delta (m) for bones that have F-curves. A clean loop has
first == last (the last frame duplicates the first); a pop is any bone
whose end pose differs from its start pose.

With --fix, keys the first-frame value onto the last frame for every
F-curve of actions whose max rotation pop exceeds --threshold-deg, and
saves the file to --out (a new .blend; the source GLB is never touched).

Usage:
  blender -b --factory-startup -P loop_check.py -- --glb PATH --actions Walk_Loop,Jog_Fwd_Loop [--fix --out out.blend --threshold-deg 0.5]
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
    out = {"actions": [], "fix": False, "threshold_deg": 0.5, "out": None}
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--glb" and i + 1 < len(argv):
            out["glb"] = argv[i + 1]
            i += 2
        elif a == "--actions" and i + 1 < len(argv):
            out["actions"] = argv[i + 1].split(",")
            i += 2
        elif a == "--fix":
            out["fix"] = True
            i += 1
        elif a == "--out" and i + 1 < len(argv):
            out["out"] = argv[i + 1]
            i += 2
        elif a == "--threshold-deg" and i + 1 < len(argv):
            out["threshold_deg"] = float(argv[i + 1])
            i += 2
        else:
            i += 1
    return out


def iter_channelbags(act):
    for layer in act.layers:
        for strip in layer.strips:
            for slot in act.slots:
                try:
                    cb = strip.channelbag(slot)
                except Exception:
                    continue
                if cb is not None:
                    yield cb


def fcurve_endpoints(fc):
    pts = fc.keyframe_points
    if len(pts) < 2:
        return None
    return pts[0].co, pts[-1].co


def main():
    args = parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=args["glb"])
    arm = None
    for ob in bpy.data.objects:
        if ob.type == "ARMATURE":
            arm = ob
            break
    if arm.animation_data is None:
        arm.animation_data_create()
    results = {}
    for act in bpy.data.actions:
        if args["actions"] and act.name not in args["actions"]:
            continue
        # Frame range from keyframes.
        fmin, fmax = None, None
        curves = []
        for cb in iter_channelbags(act):
            for fc in cb.fcurves:
                curves.append(fc)
                ep = fcurve_endpoints(fc)
                if ep:
                    fmin = ep[0].x if fmin is None else min(fmin, ep[0].x)
                    fmax = ep[1].x if fmax is None else max(fmax, ep[1].x)
        if fmin is None:
            results[act.name] = {"error": "no keyframes"}
            continue
        arm.animation_data.action = act
        # Evaluate first and last frames, per pose bone. Use EXACT float
        # frames: the clip's last keyframe is often fractional (e.g. 22.4),
        # and sampling the nearest integer measures mid-motion, not the seam.
        def eval_at(frame_float: float):
            whole = int(math.floor(frame_float))
            frac = frame_float - whole
            bpy.context.scene.frame_set(whole, subframe=frac)
            bpy.context.view_layer.update()
            return {pb.name: (Vector(pb.matrix.translation), pb.matrix.to_quaternion())
                    for pb in arm.pose.bones}
        first = eval_at(fmin)
        last = eval_at(fmax)
        pops = []
        for pb in arm.pose.bones:
            if pb.name not in first or pb.name not in last:
                continue
            t0, q0 = first[pb.name]
            t1, q1 = last[pb.name]
            dpos = (t1 - t0).length
            # Quaternion angle between (shortest arc).
            dot = max(-1.0, min(1.0, abs(q0.dot(q1))))
            dang = math.degrees(2.0 * math.acos(dot))
            if dang > 0.01 or dpos > 0.0005:
                pops.append({"bone": pb.name, "rot_deg": round(dang, 3), "pos_m": round(dpos, 5)})
        pops.sort(key=lambda p: -p["rot_deg"])
        results[act.name] = {
            "frames": [fmin, fmax],
            "fcurves": len(curves),
            "max_rot_deg": pops[0]["rot_deg"] if pops else 0.0,
            "max_pos_m": max((p["pos_m"] for p in pops), default=0.0),
            "worst": pops[:5],
            "pop_bones": len(pops),
        }
        print("LOOP %-22s frames %s..%s max_rot %6.2f deg max_pos %.4f m pop_bones %d worst %s" % (
            act.name, fmin, fmax, results[act.name]["max_rot_deg"],
            results[act.name]["max_pos_m"], len(pops),
            [(p["bone"], p["rot_deg"]) for p in pops[:3]]))
        # Fix: key first-frame values onto the last frame for every curve.
        if args["fix"] and results[act.name]["max_rot_deg"] > args["threshold_deg"]:
            arm.animation_data.action = act
            bpy.context.scene.frame_set(int(round(fmin)))
            bpy.context.view_layer.update()
            fixed = 0
            for cb in iter_channelbags(act):
                for fc in cb.fcurves:
                    ep = fcurve_endpoints(fc)
                    if not ep:
                        continue
                    v0 = ep[0].y
                    v1 = ep[1].y
                    if abs(v1 - v0) > 1e-6:
                        pts = fc.keyframe_points
                        last = pts[-1]
                        last.co.y = v0
                        last.handle_left.y = v0
                        last.handle_right.y = v0
                        fc.update()
                        fixed += 1
            results[act.name]["fixed_curves"] = fixed
            print("  FIXED %d curves (first-frame values keyed onto last frame)" % fixed)
    print("@@JSON@@ " + json.dumps(results))
    if args["fix"] and args["out"]:
        bpy.ops.wm.save_as_mainfile(filepath=args["out"])
        print("SAVED " + args["out"])


if __name__ == "__main__":
    main()

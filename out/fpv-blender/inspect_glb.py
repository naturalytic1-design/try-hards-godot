"""Inspect a GLB in Blender 5.3 (headless): armatures, bone counts, actions.

Usage:
  blender -b --factory-startup --python-expr "import sys; sys.argv=['x','--glb','PATH']" \
      -P out/fpv-blender/inspect_glb.py
Or via run_in_blender-style: blender -b -P inspect_glb.py -- --glb PATH

Prints @@JSON@@ lines for machine reading and a human summary.
"""
import sys
import json

import bpy


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    out = {}
    i = 0
    while i < len(argv):
        if argv[i] == "--glb" and i + 1 < len(argv):
            out["glb"] = argv[i + 1]
            i += 2
        else:
            i += 1
    return out


def main():
    args = parse_args()
    glb = args.get("glb")
    if not glb:
        print("@@JSON@@ " + json.dumps({"ok": False, "error": "no --glb given"}))
        return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)
    armatures = []
    for ob in bpy.data.objects:
        if ob.type == "ARMATURE":
            arm = ob.data
            armatures.append({
                "object": ob.name,
                "bones": len(arm.bones),
                "bone_names": [b.name for b in arm.bones],
            })
    actions = []
    for act in bpy.data.actions:
        # Frame range from all F-curves (5.x: layers -> strips -> channelbags)
        fmin, fmax = None, None
        ncurves = 0
        slots = []
        try:
            for slot in act.slots:
                slots.append(slot.name)
        except Exception:
            pass
        for layer in act.layers:
            for strip in layer.strips:
                for slot in act.slots:
                    try:
                        cb = strip.channelbag(slot)
                    except Exception:
                        continue
                    if cb is None:
                        continue
                    for fc in cb.fcurves:
                        ncurves += 1
                        try:
                            pts = fc.keyframe_points
                            if len(pts):
                                lo = pts[0].co.x
                                hi = pts[-1].co.x
                                fmin = lo if fmin is None else min(fmin, lo)
                                fmax = hi if fmax is None else max(fmax, hi)
                        except Exception:
                            pass
        actions.append({
            "name": act.name,
            "frame_range": [fmin, fmax],
            "fcurves": ncurves,
            "slots": slots,
            "frame_start": act.frame_start,
            "frame_end": act.frame_end,
        })
    report = {
        "ok": True,
        "glb": glb,
        "objects": [o.name for o in bpy.data.objects],
        "meshes": [m.name for m in bpy.data.meshes],
        "armatures": armatures,
        "actions": actions,
    }
    print("@@JSON@@ " + json.dumps(report))
    print("=== %s ===" % glb)
    print("objects: %d  meshes: %d" % (len(report["objects"]), len(report["meshes"])))
    for a in armatures:
        print("armature %s: %d bones" % (a["object"], a["bones"]))
    for a in actions:
        print("action %-28s frames %s..%s fcurves %d slots %s" % (
            a["name"], a["frame_range"][0], a["frame_range"][1], a["fcurves"], a["slots"]))


if __name__ == "__main__":
    main()

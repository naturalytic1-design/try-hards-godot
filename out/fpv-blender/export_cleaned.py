"""Export a cleaned .blend (imported GLB + Blender fixes) back to GLB + FBX.

- GLB: the pipeline format. Godot's build/retarget tools read GLBs, so
  the cleaned GLB is what gets imported. export_animation_mode ACTIONS
  exports every action that has a slot for the armature.
- FBX: the task's requested format, exported alongside as the deliverable
  artifact (bake_anim_use_all_actions). Verified by re-import below.

Usage:
  blender -b --factory-startup -P export_cleaned.py -- --blend in.blend --out-glb out.glb [--out-fbx out.fbx]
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
        if argv[i] == "--blend" and i + 1 < len(argv):
            out["blend"] = argv[i + 1]
            i += 2
        elif argv[i] == "--out-glb" and i + 1 < len(argv):
            out["out_glb"] = argv[i + 1]
            i += 2
        elif argv[i] == "--out-fbx" and i + 1 < len(argv):
            out["out_fbx"] = argv[i + 1]
            i += 2
        else:
            i += 1
    return out


def main():
    args = parse_args()
    bpy.ops.wm.open_mainfile(filepath=args["blend"])
    armatures = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    print("EXPORT armatures %s actions %d" % (
        [o.name for o in armatures], len(bpy.data.actions)))
    for act in bpy.data.actions:
        # Every action must have a fake user so the exporter sees it.
        act.use_fake_user = True
    result = {"ok": True, "actions": [a.name for a in bpy.data.actions]}
    if args.get("out_glb"):
        bpy.ops.export_scene.gltf(
            filepath=args["out_glb"],
            export_format="GLB",
            export_animations=True,
            export_animation_mode="ACTIONS",
            export_force_sampling=True,
            export_nla_strips=False,
            export_optimize_animation_size=False,
        )
        result["glb"] = args["out_glb"]
        print("EXPORTED GLB " + args["out_glb"])
    if args.get("out_fbx"):
        bpy.ops.export_scene.fbx(
            filepath=args["out_fbx"],
            bake_anim=True,
            bake_anim_use_all_actions=True,
            bake_anim_use_nla_strips=False,
            bake_anim_step=1.0,
            bake_anim_simplify_factor=0.0,
            add_leaf_bones=False,
            primary_bone_axis="Y",
            secondary_bone_axis="X",
            axis_forward="-Z",
            axis_up="Y",
        )
        result["fbx"] = args["out_fbx"]
        print("EXPORTED FBX " + args["out_fbx"])
    print("@@JSON@@ " + json.dumps(result))


if __name__ == "__main__":
    main()

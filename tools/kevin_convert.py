# Convert Kevin Iglesias Human Soldier Animations FREE male FBXs to one
# GLB (all actions on the shared rig) for tools/retarget_kevin_ual.gd.
# Usage: blender -b --python tools/kevin_convert.py -- <extracted Male dir> <out.glb>
# Defaults match the 2026-12-13 download extraction under /tmp/kevin.
import bpy, os
CLIPS=[
 ("kevin_military_idle","Idles/HumanM@MilitaryIdle01.fbx"),
 ("kevin_rifle_aim","Combat/AssaultRifle/HumanM@AssaultRifle_Aim01.fbx"),
 ("kevin_rifle_shoot","Combat/AssaultRifle/HumanM@AssaultRifle_Aim01_Shoot01.fbx"),
 ("kevin_rifle_reload","Combat/AssaultRifle/HumanM@AssaultRifle_Reload01.fbx"),
 ("kevin_run_forward","Movement/Run/HumanM@Run01_Forward.fbx"),
 ("kevin_run_left","Movement/Run/HumanM@Run01_Left.fbx"),
 ("kevin_run_right","Movement/Run/HumanM@Run01_Right.fbx"),
 ("kevin_walk_left","Movement/Walk/HumanM@Walk01_Left.fbx"),
 ("kevin_walk_right","Movement/Walk/HumanM@Walk01_Right.fbx"),
]
import sys
_args=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
BASE=(_args[0].rstrip("/")+"/") if _args else "/tmp/kevin/Animations/Male/"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.fps=30
arm=None
for name,rel in CLIPS:
    before=set(bpy.data.objects); before_act=set(bpy.data.actions)
    bpy.ops.import_scene.fbx(filepath=BASE+rel)
    print(name,"scene fps",bpy.context.scene.render.fps, bpy.context.scene.render.fps_base)
    new=[o for o in bpy.data.objects if o not in before]
    new_act=[a for a in bpy.data.actions if a not in before_act]
    print(name,"new objs",[(o.name,o.type) for o in new],"actions",[(a.name,a.frame_range[:]) for a in new_act])
    for a in new_act:
        a.name=name; a.use_fake_user=True
    if arm is None:
        arm=[o for o in new if o.type=='ARMATURE'][0]
    else:
        for o in new:
            bpy.data.objects.remove(o,do_unlink=True)
print("ARM",arm.name,"scale",tuple(arm.scale),"rot",tuple(arm.rotation_euler))
# apply transform so GLB skeleton in metres
bpy.context.view_layer.objects.active=arm; arm.select_set(True)
pass # no apply: corrupts location fcurves
print("after apply scale",tuple(arm.scale))
for a in bpy.data.actions: print("ACT",a.name,a.frame_range[:])
arm.animation_data.action=bpy.data.actions["kevin_rifle_aim"]
os.makedirs("/tmp/kevin/out",exist_ok=True)
bpy.ops.export_scene.gltf(filepath=(_args[1] if len(_args)>1 else "/tmp/kevin/out/kevin_soldier.glb"),export_format='GLB',export_animations=True,export_animation_mode='ACTIONS',export_frame_range=False,export_yup=True)
print("EXPORTED")

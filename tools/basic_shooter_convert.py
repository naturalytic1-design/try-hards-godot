# Convert Basic Shooter Pack (Mixamo) FBXs to one GLB for
# tools/retarget_basic_shooter_ual.gd. Source FBXs/GLB stay local
# (.gdignore + gitignored: Mixamo licence = royalty-free commercial
# use in finished games, NO raw asset redistribution).
# Usage: blender -b --python tools/basic_shooter_convert.py -- <pack dir> <out.glb>
import bpy, os, sys
CLIPS=[
 ("bs_rifle_run","rifle run.fbx"),
 ("bs_strafe_left","strafe left.fbx"),
 ("bs_strafe_right","strafe right.fbx"),
 ("bs_aim_idle","rifle aiming idle.fbx"),
 ("bs_walk","walking.fbx"),
 ("bs_walk_back","walking backwards.fbx"),
 ("bs_run_back","run backwards.fbx"),
 ("bs_reload","reloading.fbx"),
 ("bs_jump","rifle jump.fbx"),
 ("bs_turn_right45","turning right 45 degrees.fbx"),
 ("bs_turn_left","turn left.fbx"),
 ("bs_hit_reaction","hit reaction.fbx"),
 ("bs_fire","firing rifle.fbx"),
 ("bs_toss_grenade","toss grenade.fbx"),
 ("bs_strafe_run_left","strafe (2).fbx"),
 ("bs_strafe_run_right","strafe.fbx"),
]
_args=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
BASE=(_args[0].rstrip("/")+"/") if _args else "assets/characters/basic-shooter/"
OUT=_args[1] if len(_args)>1 else "assets/characters/basic-shooter/basic_shooter.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.fps=30
arm=None
for name,rel in CLIPS:
    before=set(bpy.data.objects); before_act=set(bpy.data.actions)
    bpy.ops.import_scene.fbx(filepath=BASE+rel)
    new=[o for o in bpy.data.objects if o not in before]
    new_act=[a for a in bpy.data.actions if a not in before_act]
    print(name,"objs",[(o.name,o.type) for o in new],"actions",[(a.name,a.frame_range[:]) for a in new_act],"fps",bpy.context.scene.render.fps)
    for a in new_act:
        a.name=name; a.use_fake_user=True
    if arm is None:
        arm=[o for o in new if o.type=='ARMATURE'][0]
        print("ARM bones",[b.name for b in arm.data.bones][:70])
        print("ARM scale",tuple(arm.scale),"rot",tuple(arm.rotation_euler),"loc",tuple(arm.location))
    else:
        for o in new:
            bpy.data.objects.remove(o,do_unlink=True)
for a in bpy.data.actions: print("ACT",a.name,a.frame_range[:])
# Mixamo FBX armature carries scale 0.01 + rot X90; unapplied, glTF
# export writes centimetre Z-up bones (retarget pitches body flat).
# Bake rotation+scale into the armature before export.
bpy.context.view_layer.objects.active=arm
arm.select_set(True)
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
print("ARM after apply scale",tuple(arm.scale),"rot",tuple(arm.rotation_euler))
arm.animation_data.action=bpy.data.actions["bs_aim_idle"]
bpy.ops.export_scene.gltf(filepath=OUT,export_format='GLB',export_animations=True,export_animation_mode='ACTIONS',export_frame_range=False,export_yup=True)
print("EXPORTED",OUT)

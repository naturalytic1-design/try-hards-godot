extends SceneTree
## TEMP diagnostic (Stream H): why is the baked spine not showing?
## Prints, for the baked AimFixed + JumpFixed clips, each pose bone's
## rotation-track key count + key times, the spine_01 sampled value
## at several times, and the shoulder_L / wrist positions from the
## clip (sample_bone_global) vs the FK-with-overrides.
const RIG_PATH := "res://assets/characters/character-ual-standard.glb"

var _anim: CharacterAnimation
var _skel: Skeleton3D

func _init() -> void:
	var rig_scene: PackedScene = load(RIG_PATH) as PackedScene
	var anim := CharacterAnimation.new()
	root.add_child(anim)
	anim.setup(rig_scene)
	_anim = anim
	_skel = anim.skeleton
	var p: AnimationPlayer = anim.anim_player
	for clip_name in ["aimfix/AimFixed", "jumpfix/JumpFixed", "aimfix/FireFixed"]:
		var clip: Animation = p.get_animation(clip_name)
		print("[diag] === %s len=%.2f ===" % [clip_name, clip.length])
		for bone in ["spine_01", "neck_01", "upperarm_r", "lowerarm_r", "hand_r", "upperarm_l", "lowerarm_l", "hand_l"]:
			var track := -1
			for ti in range(clip.get_track_count()):
				if clip.track_get_type(ti) == Animation.TYPE_ROTATION_3D and str(clip.track_get_path(ti)).ends_with(":" + bone):
					track = ti
					break
			if track < 0:
				print("[diag]   %-12s NO rotation track" % bone)
				continue
			var times: Array = []
			for k in range(clip.track_get_key_count(track)):
				times.append("%.2f" % clip.track_get_key_time(track, k))
			print("[diag]   %-12s keys=%d times=[%s] first=%s" % [bone, clip.track_get_key_count(track), ", ".join(times.slice(0, 8)), str(clip.track_get_key_value(track, 0))])
		# Sample the spine_01 global + shoulder + wrists at several t.
		var base: Animation = p.get_animation("extra/Idle") if clip_name.begins_with("aimfix") else null
		for t in [0.0, 0.08, 0.3, 0.6, 1.0]:
			if t > clip.length:
				continue
			var sh_l := CharacterAnimation.sample_bone_global(clip, base, _skel, "upperarm_l", t).origin
			var hr := CharacterAnimation.sample_bone_global(clip, base, _skel, "hand_r", t).origin
			var hl := CharacterAnimation.sample_bone_global(clip, base, _skel, "hand_l", t).origin
			var sp := CharacterAnimation.sample_bone_global(clip, base, _skel, "spine_01", t).basis
			print("[diag]   t=%.2f spineY=%s shoulderL=%s handR=%s handL=%s" % [t, _f(sp.y), _f(sh_l), _f(hr), _f(hl)])
	print("[diag] DONE")
	quit(0)

func _f(v: Vector3) -> String:
	return "(%.2f,%.2f,%.2f)" % [v.x, v.y, v.z]

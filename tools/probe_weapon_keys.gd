extends SceneTree
# Probe 4: key counts + value ranges per track for all 9 weapon clips,
# and sampled local rotation (via AnimationPlayer seek on the weapon's own
# SmartRig skeleton, reading bone POSE not global) at 0.0/0.25/.../2.0.
func _init() -> void:
	var code := _run()
	quit(code)

func _run() -> int:
	var packed: PackedScene = ResourceLoader.load("res://assets/characters/character-weapon-clips.glb") as PackedScene
	var inst: Node = packed.instantiate()
	root.add_child(inst)
	var skel: Skeleton3D = inst.get_node("SmartRigArmature/Skeleton3D") as Skeleton3D
	var player: AnimationPlayer = inst.get_node("AnimationPlayer") as AnimationPlayer
	for clip_name in player.get_animation_list():
		var anim: Animation = player.get_animation(clip_name)
		var total_keys := 0
		var max_keys := 0
		var min_keys := 999
		var moving_tracks := 0
		for t in range(anim.get_track_count()):
			var kc := anim.track_get_key_count(t)
			total_keys += kc
			max_keys = maxi(max_keys, kc)
			min_keys = mini(min_keys, kc)
			# rotation track: check if values vary
			if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D and kc > 1:
				var first: Quaternion = anim.track_get_key_value(t, 0)
				var varies := false
				for k in range(1, kc):
					var q: Quaternion = anim.track_get_key_value(t, k)
					if first.angle_to(q) > 0.01:
						varies = true
						break
				if varies:
					moving_tracks += 1
		print("[probe4] clip '%s' len=%.2f tracks=%d total_keys=%d keys/track min=%d max=%d moving_rot_tracks=%d" % [clip_name, anim.length, anim.get_track_count(), total_keys, min_keys, max_keys, moving_tracks])
		# per-track key counts for reload only, plus first/last rotation of LeftArm
		if clip_name == "reload" or clip_name == "grenade_throw" or clip_name == "hipfire":
			for t in range(anim.get_track_count()):
				var p: NodePath = anim.track_get_path(t)
				var kc := anim.track_get_key_count(t)
				var first_v: String = str(anim.track_get_key_value(t, 0)) if kc > 0 else "-"
				var last_v: String = str(anim.track_get_key_value(t, kc - 1)) if kc > 0 else "-"
				print("[probe4]   %s track %d '%s' keys=%d first=%s last=%s" % [clip_name, t, str(p), kc, first_v, last_v])
	# Pose sampling via bone pose (local) for reload LeftArm/RightArm/Spine2
	print("[probe4] === reload local pose sampling ===")
	player.play("reload")
	for t in [0.0, 0.25, 0.5, 1.0, 1.5, 1.99]:
		player.seek(t, true)
		# force skeleton update? read pose
		var la: Transform3D = skel.get_bone_pose(skel.find_bone("mixamorig_LeftArm"))
		var ra: Transform3D = skel.get_bone_pose(skel.find_bone("mixamorig_RightArm"))
		var sp: Transform3D = skel.get_bone_pose(skel.find_bone("mixamorig_Spine2"))
		print("[probe4] t=%.2f LeftArm quat=%s RightArm quat=%s Spine2 quat=%s" % [t, str(la.basis.get_rotation_quaternion()), str(ra.basis.get_rotation_quaternion()), str(sp.basis.get_rotation_quaternion())])
	inst.queue_free()
	return 0

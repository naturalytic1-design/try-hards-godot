extends SceneTree
# Probe 5: does an extra_library clip actually play on the main rig?
# Plays 'extra/mantle' and 'extra/crouch_walk', seeks, measures bone move.
func _init() -> void:
	var code := _run()
	quit(code)

func _run() -> int:
	var lib := ResourceLoader.load("res://assets/characters/extra_library.tres") as AnimationLibrary
	var packed: PackedScene = ResourceLoader.load("res://assets/characters/character-cinevva-wz-adjusted.glb") as PackedScene
	var inst: Node = packed.instantiate()
	root.add_child(inst)
	var skel: Skeleton3D = inst.get_node("SmartRigArmature/Skeleton3D") as Skeleton3D
	var player: AnimationPlayer = inst.get_node("AnimationPlayer") as AnimationPlayer
	print("[probe5] player root_node='%s'" % str(player.root_node))
	var first_anim: Animation = lib.get_animation("mantle")
	print("[probe5] extra 'mantle' track0 path='%s'" % str(first_anim.track_get_path(0)))
	player.add_animation_library("extra", lib)
	for clip in ["mantle", "crouch_walk"]:
		var full: String = "extra/" + clip
		print("[probe5] has '%s': %s" % [full, str(player.has_animation(full))])
		player.play(full)
		var first_q: Quaternion = Quaternion.IDENTITY
		var max_move := 0.0
		for t in [0.0, 0.5, 1.0, 1.5, 2.0, 3.0]:
			if t > lib.get_animation(clip).length:
				continue
			player.seek(t, true)
			var q: Quaternion = skel.get_bone_pose(skel.find_bone("mixamorig_LeftArm")).basis.get_rotation_quaternion()
			if t == 0.0:
				first_q = q
			else:
				max_move = maxf(max_move, rad_to_deg(first_q.angle_to(q)))
		print("[probe5] clip '%s' len=%.2f max LeftArm move=%.2f deg" % [clip, lib.get_animation(clip).length, max_move])
	inst.queue_free()
	return 0

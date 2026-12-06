## UAL track-path decisive test (BUILD 11 Stream B): does the merged
## library's "extra/Sprint" actually move the skeleton when played
## directly on the UAL rig's own AnimationPlayer, vs the GLB's own
## "Sprint"? If extra/ is frozen but the GLB clip moves, the merged
## library's track paths are wrong. If both move, the tree is the
## problem, not the library.
extends Node

func _thigh(skel: Skeleton3D) -> float:
	var e: Vector3 = skel.get_bone_global_pose(skel.find_bone("thigh_l")).basis.get_euler()
	return rad_to_deg(e.x)

func _run(skel: Skeleton3D, player: AnimationPlayer, clip: String) -> void:
	player.play(clip)
	var vals: Array = []
	for i in range(13):
		player.seek(float(i) * 0.05, true)
		vals.append(_thigh(skel))
	var lo := 1e9
	var hi := -1e9
	for v in vals:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	print("[UAL-TRACK] %-16s thigh range over 0.6s: %.1f deg (first=%.1f last=%.1f)" % [clip, hi - lo, vals[0], vals[vals.size() - 1]])
	# Print one track path from the clip for inspection.
	var anim: Animation = player.get_animation(clip)
	if anim != null and anim.get_track_count() > 0:
		print("[UAL-TRACK] %-16s track0 path: %s type=%d" % [clip, str(anim.track_get_path(0)), anim.track_get_type(0)])

func _ready() -> void:
	var rig_scene: PackedScene = ResourceLoader.load("res://assets/characters/character-ual-standard.glb") as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load("res://assets/characters/ual_library.tres") as AnimationLibrary
	var inst: Node = rig_scene.instantiate()
	add_child(inst)
	var skel: Skeleton3D = null
	var player: AnimationPlayer = null
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if skel == null and n is Skeleton3D:
			skel = n
		if player == null and n is AnimationPlayer:
			player = n
		for ch in n.get_children():
			stack.append(ch)
	print("[UAL-TRACK] player root_node=%s" % str(player.root_node))
	player.add_animation_library("extra", extra)
	_run(skel, player, "Sprint")
	_run(skel, player, "extra/Sprint")
	_run(skel, player, "extra/Walk")
	print("[UAL-TRACK] DONE")
	get_tree().quit()

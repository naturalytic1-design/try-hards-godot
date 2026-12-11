# STEP 2 gate (v3): play the reload clip with the tree iterating, sample poses.
# v2's seek() in _init never moved the bones (player applies poses during
# its process callback, which had not run yet). This version defers to _run,
# plays the clip, seeks, awaits one frame, then samples.
# Writes results to out/smg-hands/godot_pose.txt.
extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := FileAccess.open("res://out/smg-hands/godot_pose.txt", FileAccess.WRITE)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file("res://assets/viewmodel/smg-hands-base.glb", state)
	out.store_line("STEP2 gate import err: %d" % err)
	if err != OK:
		out.store_line("STEP2 RESULT: FAIL import error")
		out.close()
		quit(1)
		return
	var scene: Node = doc.generate_scene(state)
	var skel: Skeleton3D = _find_first(scene, "Skeleton3D") as Skeleton3D
	var player: AnimationPlayer = _find_first(scene, "AnimationPlayer") as AnimationPlayer
	out.store_line("STEP2 gate: skeleton=%s player=%s" % [str(skel != null), str(player != null)])
	if skel == null or player == null:
		out.store_line("STEP2 RESULT: FAIL missing skeleton or player")
		out.close()
		quit(1)
		return
	for bname in ["Hand_L_016", "Hand_R_00", "UpArm_L_03", "PBody_058"]:
		var bi: int = skel.find_bone(bname)
		var gp: Transform3D = skel.get_bone_global_pose(bi)
		out.store_line("REST bone %s global_pos=%s" % [bname, str(gp.origin)])
	var anim: Animation = player.get_animation("Rig|KDW_Reload_full")
	out.store_line("RELOAD anim tracks=%d length=%.3f" % [anim.get_track_count(), anim.length])
	var ik_in_tracks: bool = false
	for ti in range(anim.get_track_count()):
		if "IK_Hand_Cntrl_L_015" in String(anim.track_get_path(ti)):
			ik_in_tracks = true
	out.store_line("RELOAD IK_L in tracks: %s" % str(ik_in_tracks))
	var root: Node = get_root()
	root.add_child(scene)
	player.current_animation = "Rig|KDW_Reload_full"
	player.play()
	await process_frame
	out.store_line("RELOAD playing=%s pos=%.2f" % [str(player.is_playing()), player.current_animation_position])
	for t in [0.0, 1.0, 2.0, 3.0, 4.398]:
		player.seek(t, true)
		await process_frame
		var bi: int = skel.find_bone("IK_Hand_Cntrl_L_015")
		var gp: Transform3D = skel.get_bone_global_pose(bi)
		var hb: int = skel.find_bone("Hand_L_016")
		var hp: Transform3D = skel.get_bone_global_pose(hb)
		out.store_line("RELOAD t=%.2f IK_L=%s Hand_L=%s" % [t, str(gp.origin), str(hp.origin)])
	out.store_line("STEP2 gate DONE")
	out.close()
	quit(0)


func _find_first(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var found: Node = _find_first(c, cls)
		if found != null:
			return found
	return null

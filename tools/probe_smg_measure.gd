# Measure the SMG base GLB in Godot space: node chain scales, mesh AABBs
# (skeleton space), bone rest global poses. Used as before/after comparison
# for the step-2 scale normalization.
# Run: godot --headless --path . -s res://tools/probe_smg_measure.gd <glb_path> <out_txt>
extends SceneTree


func _init() -> void:
	var args: Array = OS.get_cmdline_user_args()
	var glb_path: String = args[0] if args.size() > 0 else "res://assets/viewmodel/smg-hands-base.glb"
	var out_path: String = args[1] if args.size() > 1 else "res://out/smg-hands/measure.txt"
	var out := FileAccess.open(out_path, FileAccess.WRITE)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file(glb_path, state)
	out.store_line("import err: %d" % err)
	if err != OK:
		out.store_line("RESULT: FAIL import error")
		out.close()
		quit(1)
		return
	var scene: Node = doc.generate_scene(state)
	out.store_line("== node chain to skeleton ==")
	var skel: Skeleton3D = _find_first(scene, "Skeleton3D") as Skeleton3D
	var n: Node = skel
	var chain: Array = []
	while n != null:
		chain.push_front(n.name)
		n = n.get_parent()
	out.store_line("chain: %s" % " / ".join(chain))
	n = skel
	while n != null and n is Node3D:
		out.store_line("  node %s scale=%s pos=%s" % [n.name, str((n as Node3D).scale), str((n as Node3D).position)])
		n = n.get_parent()
	out.store_line("== mesh AABBs (mesh local, as imported) ==")
	var meshes: Array = []
	_collect(scene, "MeshInstance3D", meshes)
	for m in meshes:
		var mi: MeshInstance3D = m
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		var aabb: AABB = mesh.get_aabb()
		var tris := 0
		for si in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(si)
			if arrays.size() > Mesh.ARRAY_INDEX:
				tris += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		out.store_line("MESH %s aabb_pos=%s aabb_size=%s tris~%d node_scale=%s" % [mi.name, str(aabb.position), str(aabb.size), tris, str(mi.scale)])
	out.store_line("== bone rest global poses (skeleton space) ==")
	for bname in ["_rootJoint", "Root_01", "Arm_L_02", "UpArm_L_03", "Forearm_L_04", "Hand_L_016", "Bone_L.006_019", "Hand_R_00", "PBody_058", "Rif_059", "Pmag_061"]:
		var bi: int = skel.find_bone(bname)
		if bi == -1:
			out.store_line("BONE %s MISSING" % bname)
			continue
		var gp: Transform3D = skel.get_bone_global_pose(bi)
		out.store_line("BONE %s pos=%s" % [bname, str(gp.origin)])
	out.store_line("== animations ==")
	var player: AnimationPlayer = _find_first(scene, "AnimationPlayer") as AnimationPlayer
	if player != null:
		for anim_name in player.get_animation_list():
			var a: Animation = player.get_animation(anim_name)
			out.store_line("ANIM %s len=%.3f tracks=%d" % [anim_name, a.length, a.get_track_count()])
	else:
		out.store_line("ANIMPLAYER MISSING")
	# Reload playback samples (same as godot_pose.txt gate)
	var root: Node = get_root()
	root.add_child(scene)
	player.current_animation = "Rig|KDW_Reload_full"
	player.play()
	for t in [0.0, 1.0, 2.0, 4.398]:
		player.seek(t, true)
		await process_frame
		var bi: int = skel.find_bone("IK_Hand_Cntrl_L_015")
		var gp: Transform3D = skel.get_bone_global_pose(bi)
		out.store_line("RELOAD t=%.2f IK_L=%s" % [t, str(gp.origin)])
	out.store_line("MEASURE DONE")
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


func _collect(n: Node, cls: String, out_arr: Array) -> void:
	if n.get_class() == cls:
		out_arr.append(n)
	for c in n.get_children():
		_collect(c, cls, out_arr)

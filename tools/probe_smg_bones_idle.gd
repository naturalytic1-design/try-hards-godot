# At idle mid (fixed file): print global bone positions for hands, IK
# controls, gun bones. If Hand == IK control, the clip's arm tracks carry
# the IK solution and the hands are where the animator put them; if far,
# the IK solution is NOT baked and the hands need Blender baking.
extends SceneTree


func _init() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file("res://assets/viewmodel/smg-hands-fixed.glb", state)
	if err != OK:
		print("BONES import err ", err)
		quit(1)
		return
	var scene: Node = doc.generate_scene(state)
	var root: Node = get_root()
	root.add_child(scene)
	var skel: Skeleton3D = _find_first(scene, "Skeleton3D") as Skeleton3D
	var player: AnimationPlayer = _find_first(scene, "AnimationPlayer") as AnimationPlayer
	var names: Array = ["Hand_L_016", "Hand_R_00", "IK_Hand_Cntrl_L_015", "IK_Hand_Cntrl_R_037", "PBody_058", "Rif_059", "Pmag_061", "Forearm_L_04", "Forearm_R_010", "UpArm_L_03", "UpArm_R_09"]
	# Rest first.
	print("=== REST ===")
	_dump(skel, names)
	# Idle mid — use play() + seek + several frames (the proven pattern from
	# the step-2 reload probe; a single seek+await left the pose at rest).
	player.play("Rig|KDW_DPose_Idle")
	player.seek(player.get_animation("Rig|KDW_DPose_Idle").length * 0.5, true)
	await process_frame
	await process_frame
	await process_frame
	print("=== IDLE MID player pos=%.3f ===" % player.current_animation_position)
	_dump(skel, names)
	var hl: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_L_016")).origin
	var il: Vector3 = skel.get_bone_global_pose(skel.find_bone("IK_Hand_Cntrl_L_015")).origin
	var hr: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_R_00")).origin
	var ir: Vector3 = skel.get_bone_global_pose(skel.find_bone("IK_Hand_Cntrl_R_037")).origin
	print("DIST Hand_L to IK_L = %.4f m" % hl.distance_to(il))
	print("DIST Hand_R to IK_R = %.4f m" % hr.distance_to(ir))
	quit(0)


func _dump(skel: Skeleton3D, names: Array) -> void:
	for n in names:
		var idx: int = skel.find_bone(n)
		var p: Vector3 = skel.get_bone_global_pose(idx).origin
		print("  %s = %s" % [n, str(p)])


func _find_first(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var found: Node = _find_first(c, cls)
		if found != null:
			return found
	return null

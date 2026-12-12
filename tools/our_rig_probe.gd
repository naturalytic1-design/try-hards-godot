extends Node

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var gun_root := Node3D.new()
	gun_root.position = CodVmVariant.MOD_HIP_POS
	add_child(gun_root)
	var rig := TryHardsFpvBsRig.new()
	rig.name = "ModularRig"
	gun_root.add_child(rig)
	await get_tree().physics_frame
	rig.auto_advance = false
	rig.set_process(false)
	rig.force_clip("idle")
	for i in 30:
		rig.advance(1.0 / 30.0)
	for i in 10:
		await get_tree().physics_frame
	for side in ["L", "R"]:
		var arm_name := "L_arm_02" if side == "L" else "R_arm_025"
		var elb_name := "L_elbow_03" if side == "L" else "R_elbow_026"
		var wri_name := "L_wrist_04" if side == "L" else "R_wrist_027"
		var shoulder: Vector3 = rig._bone_rig_xf(rig.skeleton.find_bone(arm_name)).origin
		var elbow: Vector3 = rig._bone_rig_xf(rig.skeleton.find_bone(elb_name)).origin
		var wrist: Vector3 = rig._bone_rig_xf(rig.skeleton.find_bone(wri_name)).origin
		print("ARM ", side, " shoulder=", shoulder, " elbow=", elbow,
			" wrist=", wrist, " l1=", shoulder.distance_to(elbow),
			" l2=", elbow.distance_to(wrist),
			" shoulder_wrist=", shoulder.distance_to(wrist))
	for clip in ["idle", "run", "reload_full"]:
		rig.force_clip(clip, 1.0 / 2.8 if clip == "reload_full" else 1.0)
		var frames := 30 if clip != "reload_full" else int(2.8 * 0.925 * 30)
		for i in frames:
			rig.advance(1.0 / 30.0)
		await get_tree().physics_frame
		await get_tree().physics_frame
		rig.advance(0.0)
		print("PROBE clip=", clip, " palm_errors=", rig.palm_contact_errors(),
			" weights=", rig.interaction_weights(),
			" mesh_L_mag=", rig.mesh_contact_metrics(["L_palm->magazine"]).get("L_palm->magazine"),
			" mesh_R_charge=", rig.mesh_contact_metrics(["R_palm->charge"]).get("R_palm->charge"),
			" index_tip_dist=", rig.fingertip_distance("R", "point", rig.hardpoint_rig_pos("HP_trigger")))
	rig.force_clip("idle")
	for i in 30:
		rig.advance(1.0 / 30.0)
	for bn in ["R_point1_032", "R_point2_033", "R_point3_034", "R_point4_035", "R_palm_040", "R_wrist_027"]:
		print("PROBE finger ", bn, " rig_pos=", rig._bone_rig_xf(rig.skeleton.find_bone(bn)).origin)
	print("PROBE trigger=", rig.hardpoint_rig_pos("HP_trigger"))
	rig.force_clip("run")
	for i in 30:
		rig.advance(1.0 / 60.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	rig.advance(0.0)
	print("PROBE run60 palm_errors=", rig.palm_contact_errors(),
		" clip_pos=", rig.clip_pos, " clip_rot=", rig.clip_rot)
	print("PROBE anatomy=", rig.anatomy_metrics())
	print("PROBE targets=", rig.interaction_targets())
	print("PROBE palm_errors=", rig.palm_contact_errors())
	print("PROBE hand_distances=", rig.hand_distances())
	print("PROBE gun_parts_path=", rig.get_path_to(rig.gun_parts))
	print("PROBE attachment=", rig.weapon_attachment.name,
		" bone=", rig.weapon_attachment.bone_name,
		" path=", rig.get_path_to(rig.weapon_attachment))
	print("PROBE grip_offset_path=", rig.get_path_to(rig.weapon_grip_offset),
		" transform=", rig.weapon_grip_offset.transform)
	print("PROBE left_ik root=", rig.left_arm_ik.root_bone,
		" tip=", rig.left_arm_ik.tip_bone,
		" target=", rig.left_arm_ik.target_node,
		" running=", rig.left_arm_ik.is_running())
	print("PROBE right_ik root=", rig.right_arm_ik.root_bone,
		" tip=", rig.right_arm_ik.tip_bone,
		" target=", rig.right_arm_ik.target_node,
		" running=", rig.right_arm_ik.is_running())
	print("PROBE left_marker_rig=", rig.global_transform.affine_inverse() * rig.left_hand_grip_marker.global_position)
	print("PROBE right_marker_rig=", rig.global_transform.affine_inverse() * rig.right_hand_grip_marker.global_position)
	print("PROBE gun_parts_rig_xf=", rig.global_transform.affine_inverse() * rig.gun_parts.global_transform)
	print("PROBE left_ik_target_xf=", rig.left_arm_ik.target)
	print("PROBE right_ik_target_xf=", rig.right_arm_ik.target)
	print("PROBE left_ik_magnet=", rig.left_arm_ik.magnet, " active=", rig.left_arm_ik.active, " influence=", rig.left_arm_ik.influence, " interpolation=", rig.left_arm_ik.interpolation)
	print("PROBE skeleton_modifier_mode=", rig.skeleton.modifier_callback_mode_process)
	print("PROBE arms_root=", rig._arms_root.transform)
	print("PROBE skeleton_global=", rig.skeleton.global_transform)
	get_tree().quit(0)

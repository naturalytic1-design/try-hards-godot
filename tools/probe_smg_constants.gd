# Print the SMG rig's in-game local transform constants for viewmodel.gd:
# the normalisation basis (M * Rx(90deg), scale 1/1.98) and the rig-local
# position under _gun_root (render rig_pos minus HIP_POS), plus the muzzle
# offset in PBody-local space (for the runtime muzzle node).
extends SceneTree

const RIG := "res://assets/viewmodel/smg-fps-animations.glb"
const HIP_POS := Vector3(0.24, -0.27, -0.80)


func _init() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file(RIG, state)
	if err != OK:
		print("CONST import err ", err)
		quit(1)
		return
	var rig: Node = doc.generate_scene(state)
	get_root().add_child(rig)
	await process_frame
	await process_frame
	var skel: Skeleton3D = _find_first(rig, "Skeleton3D") as Skeleton3D
	var player: AnimationPlayer = _find_first(rig, "AnimationPlayer") as AnimationPlayer
	var pbody_rest: Transform3D = skel.get_bone_global_pose(skel.find_bone("PBody_058"))
	var idle: Animation = player.get_animation("Rig|KDW_DPose_Idle")
	player.play("Rig|KDW_DPose_Idle")
	player.seek(idle.length * 0.5, true)
	await process_frame
	await process_frame
	player.speed_scale = 0.0
	var pb_s: Vector3 = skel.get_bone_global_pose(skel.find_bone("PBody_058")).origin
	var rf_s: Vector3 = skel.get_bone_global_pose(skel.find_bone("Rif_059")).origin
	var hr_s: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_R_00")).origin
	var hl_s: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_L_016")).origin
	var pbody_idle: Transform3D = skel.get_bone_global_pose(skel.find_bone("PBody_058"))
	# Muzzle offset in PBody-local space (rest geometry, PBody-driven mesh).
	var muzzle_rest := Vector3(-0.073556, 0.09811, 0.619737)
	var muzzle_local: Transform3D = pbody_rest.affine_inverse() * Transform3D(Basis(), muzzle_rest)
	print("CONST muzzle_local origin=%s" % str(muzzle_local.origin))
	# M (same construction as render_hip_direct.gd).
	var barrel_skel: Vector3 = (rf_s - pb_s).normalized()
	var barrel_tilt := deg_to_rad(7.7)
	var b_dir := Vector3(0, cos(barrel_tilt), -sin(barrel_tilt))
	var align := Quaternion(barrel_skel, b_dir)
	var m_basis := Basis(b_dir, deg_to_rad(15.0)) * Basis(align)
	var rig_basis: Basis = m_basis * Basis(Vector3(1, 0, 0), deg_to_rad(90.0))
	var rig_scale := 1.0 / 1.980106
	var rig_basis_scaled: Basis = rig_basis * Basis.from_scale(Vector3(rig_scale, rig_scale, rig_scale))
	var cluster_s: Vector3 = (hr_s + hl_s) * 0.5
	var cluster_pre: Vector3 = m_basis * cluster_s
	var target_w := Vector3(-0.005, -0.203, -0.55)
	var rig_pos: Vector3 = target_w - cluster_pre
	var rig_local: Vector3 = rig_pos - HIP_POS
	print("CONST rig_basis_scaled x=%s y=%s z=%s" % [
		str(rig_basis_scaled.x), str(rig_basis_scaled.y), str(rig_basis_scaled.z)])
	print("CONST rig_pos=%s rig_local_under_gun_root=%s" % [str(rig_pos), str(rig_local)])
	print("CONST DONE")
	quit(0)


func _find_first(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var found: Node = _find_first(c, cls)
		if found != null:
			return found
	return null

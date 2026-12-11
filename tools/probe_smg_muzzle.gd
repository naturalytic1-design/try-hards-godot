# Validate the in-game SMG muzzle math: freeze the SMG player at
# idle-mid, then project the muzzle node and both hand bones through
# the viewmodel camera and compare with the v3 render's visible
# muzzle (~(0.55, 0.32)) and hand centre (~(0.497, 0.720)).
# If the projected muzzle lands near the visible muzzle, the
# orthonormalized PBody math is right; if it lands near the render's
# broken full-transform marker (0.308, 0.573), the bone math is wrong
# and the muzzle needs a different anchor.
extends SceneTree


func _init() -> void:
	var vm_script: Script = load("res://scripts/viewmodel.gd")
	var feel_script: Script = load("res://scripts/feel_preset.gd")
	var cam := Camera3D.new()
	cam.fov = 80.0
	get_root().add_child(cam)
	var vm: Node = vm_script.new()
	cam.add_child(vm)
	for i in 10:
		await process_frame
	vm.setup(null, null, feel_script.new(), cam)
	for i in 10:
		await process_frame
	# Force idle-mid and freeze it (setup triggered the Draw clip).
	vm.set("_smg_clip", "")
	vm.get("_smg_player").play("Rig|KDW_DPose_Idle")
	vm.get("_smg_player").seek(0.82)
	vm.get("_smg_player").speed_scale = 0.0
	for i in 10:
		await process_frame
		vm._process(1.0 / 60.0)
	var muzzle: Node3D = vm.get("muzzle")
	var skel: Skeleton3D = vm.get("_smg_skel")
	var mz_screen: Vector2 = _screen(cam, muzzle.global_position)
	print("MUZ muzzle_gunroot=%s muzzle_screen_norm=%s (render visible ~ (0.55, 0.32))" % [
		str(muzzle.position), str(mz_screen)])
	var hr: int = skel.find_bone("Hand_R_00")
	var hl: int = skel.find_bone("Hand_L_016")
	var hr_w: Vector3 = skel.global_transform * skel.get_bone_global_pose(hr).origin
	var hl_w: Vector3 = skel.global_transform * skel.get_bone_global_pose(hl).origin
	var hr_s: Vector2 = _screen(cam, hr_w)
	var hl_s: Vector2 = _screen(cam, hl_w)
	var centre := Vector2((hr_s.x + hl_s.x) * 0.5, (hr_s.y + hl_s.y) * 0.5)
	print("MUZ hand_R_screen_norm=%s hand_L_screen_norm=%s centre=%s (render ~ (0.497, 0.720))" % [
		str(hr_s), str(hl_s), str(centre)])
	print("MUZ PROBE DONE")
	quit(0)


# Manual projection — same as tools/render_hip_direct.gd. Camera3D's
# unproject_position is unreliable in headless (degenerate viewport).
func _screen(cam: Camera3D, p: Vector3) -> Vector2:
	var view: Vector3 = cam.global_transform.affine_inverse() * p
	if view.z >= -0.001:
		return Vector2(-1, -1)
	var tan_half: float = tan(deg_to_rad(cam.fov * 0.5))
	var aspect: float = 1280.0 / 720.0
	var ndc_x: float = (view.x / -view.z) / (tan_half * aspect)
	var ndc_y: float = (view.y / -view.z) / tan_half
	return Vector2(0.5 + ndc_x * 0.5, 0.5 - ndc_y * 0.5)

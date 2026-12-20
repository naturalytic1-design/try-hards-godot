## Camera vs visual recoil decoupling (Patrick 2026-12-20 audit).
## Invariants: 70% of each pattern step kicks the camera, 30% stays
## as ray offset, total = pattern; the viewmodel gun kick is a
## separate spring that neither moves the camera/ray nor is moved
## by them; unapplied (pitch-clamped) camera share returns to the
## ray; prone-ADS mult scales camera+ray+visual equally; respawn
## inherits no recoil state from the previous life.
extends GutTest

const STEP := 1.0 / 60.0
# AK shot 0 pattern step (resources/guns/ak47.tres).
const AK_STEP := Vector2(0.42, 0.02)

func _make_rig(pitch_deg := 0.0) -> Dictionary:
	var m := PlayerMovement.new()
	var rig := Node3D.new()
	rig.name = "ViewRig"
	rig.rotation.x = deg_to_rad(pitch_deg)
	m.add_child(rig)
	m.view_rig = rig
	add_child_autofree(m)
	var c := PlayerCombat.new()
	c.movement = m
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	add_child_autofree(cam)
	c.fps_camera = cam
	c.respawn_teleport = false
	add_child_autofree(c)
	return {"m": m, "c": c, "rig": rig}

func test_split_70_camera_30_ray_total_is_pattern() -> void:
	var r := _make_rig()
	var m: PlayerMovement = r["m"]
	var c: PlayerCombat = r["c"]
	c.try_fire(true, true)
	var cam_pitch := rad_to_deg(m._look_target.y)
	var cam_yaw := -rad_to_deg(m._look_target.x) # kick yaw sign flip
	print("[DECOUPLE] hip AK1 camera=(%.4f,%.4f) ray=%s pattern=%s" % [
		cam_pitch, cam_yaw, c._recoil_offset, AK_STEP])
	assert_almost_eq(cam_pitch, AK_STEP.x * 0.7, 0.001, "70% pitch to camera")
	assert_almost_eq(c._recoil_offset.x, AK_STEP.x * 0.3, 0.001, "30% pitch stays ray")
	assert_almost_eq(cam_yaw, AK_STEP.y * 0.7, 0.001, "70% yaw to camera")
	assert_almost_eq(c._recoil_offset.y, AK_STEP.y * 0.3, 0.001, "30% yaw stays ray")
	assert_almost_eq(cam_pitch + c._recoil_offset.x, AK_STEP.x, 0.001,
		"total climb = pattern, unchanged")

func test_visual_kick_separate_from_camera_and_ray() -> void:
	var r := _make_rig()
	var m: PlayerMovement = r["m"]
	var c: PlayerCombat = r["c"]
	var vm := ViewmodelController.new()
	add_child_autofree(vm)
	# Gun kick alone: big visual motion, zero camera/ray motion.
	vm.add_shot_recoil(1.25) # AK scale
	# Visual kick state is peak+Curve decay (WeaponPoseSystem);
	# peak captured at the shot, curve shapes recovery.
	var peak_pitch: float = vm._recoil_peak_rot.x
	var peak_back: float = vm._recoil_peak_pos.z
	for i in 30:
		vm.update_viewmodel(STEP, Vector2.ZERO, Vector2.ZERO, false, true)
	print("[DECOUPLE] visual AK peak pitch=%.3fdeg back=%.1fmm camera=%.4f ray=%s" % [
		peak_pitch, peak_back * 1000.0, rad_to_deg(m._look_target.y), c._recoil_offset])
	assert_gt(peak_pitch, 2.0, "visual kick pitches gun >2 deg")
	assert_gt(peak_back, 0.025, "visual kick drives gun back >25 mm")
	assert_almost_eq(rad_to_deg(m._look_target.y), 0.0, 0.0001,
		"visual kick does not move camera")
	assert_eq(c._recoil_offset, Vector2.ZERO, "visual kick does not move ray")
	# Camera/ray kick alone (combat fired, no VM hook): gun spring idle.
	var peak_before: Vector3 = vm._recoil_peak_rot
	c.try_fire(true, true)
	assert_almost_eq(rad_to_deg(m._look_target.y), AK_STEP.x * 0.7, 0.001)
	for i in 120:
		vm.update_viewmodel(STEP, Vector2.ZERO, Vector2.ZERO, false, true)
	assert_eq(vm._recoil_peak_rot, peak_before,
		"camera kick does not drive visual kick state")

func test_pitch_clamp_unapplied_camera_share_returns_to_ray() -> void:
	# Looking almost straight up: only 0.1 deg of the 0.294 deg
	# camera share can apply. The other 0.194 must go back to the
	# ray (total stays 0.42) and recovery must only owe 60% of
	# what actually applied, never pull below the pre-shot pitch.
	var r := _make_rig(88.9)
	var m: PlayerMovement = r["m"]
	var c: PlayerCombat = r["c"]
	c.try_fire(true, true)
	var cam_pitch := rad_to_deg(m._look_target.y)
	print("[DECOUPLE] clamp camera=%.4f ray=%s recover=%s total=%.4f" % [
		cam_pitch, c._recoil_offset, m._recoil_recover,
		(cam_pitch - 88.9) + c._recoil_offset.x])
	assert_almost_eq(cam_pitch, 89.0, 0.001, "camera clamped at 89")
	assert_almost_eq(c._recoil_offset.x, AK_STEP.x - 0.1, 0.001,
		"unapplied camera share returns to ray")
	assert_almost_eq((cam_pitch - 88.9) + c._recoil_offset.x, AK_STEP.x, 0.001,
		"total climb conserved at the clamp")
	assert_almost_eq(m._recoil_recover.x, 0.1 * 0.6, 0.001,
		"recovery owes 60% of applied kick only")
	for i in 120:
		m._update_recoil_recovery(STEP)
	assert_almost_eq(rad_to_deg(m._look_target.y), 89.0 - 0.06, 0.01,
		"recovery never pulls below pre-shot pitch + residual")

func test_prone_ads_mult_scales_camera_ray_and_visual_equally() -> void:
	var r := _make_rig()
	var m: PlayerMovement = r["m"]
	var c: PlayerCombat = r["c"]
	assert_true(m.has_method("recoil_pose_mult"), "pose mult helper exists")
	if not m.has_method("recoil_pose_mult"):
		return
	assert_almost_eq(m.recoil_pose_mult(true), 1.0, 0.001, "standing ADS x1")
	m.current_pose = PlayerMovement.Pose.PRONE
	assert_almost_eq(m.recoil_pose_mult(false), 1.0, 0.001, "prone hip x1")
	assert_almost_eq(m.recoil_pose_mult(true),
		GameConfig.PRONE_ADS_RECOIL_MULT, 0.001, "prone ADS x0.6")
	c.is_ads = true
	c.try_fire(true, true)
	var total: float = AK_STEP.x * 0.7 * GameConfig.PRONE_ADS_RECOIL_MULT
	print("[DECOUPLE] prone ADS camera=%.4f ray=%s total=%.4f (was %.4f)" % [
		rad_to_deg(m._look_target.y), c._recoil_offset,
		rad_to_deg(m._look_target.y) + c._recoil_offset.x, AK_STEP.x * 0.7])
	assert_almost_eq(rad_to_deg(m._look_target.y), total * 0.7, 0.001,
		"prone ADS camera share scaled, split kept")
	assert_almost_eq(c._recoil_offset.x, total * 0.3, 0.001,
		"prone ADS ray share scaled, split kept")
	# Visual uses the same pose mult on top of its ADS factor.
	var cod: Script = load("res://scripts/cod_vm_variant.gd")
	assert_true(cod.has_method("shot_visual_scale"), "visual scale helper exists")
	if cod.has_method("shot_visual_scale"):
		assert_almost_eq(
			cod.shot_visual_scale(1.25, true, m.recoil_pose_mult(true)),
			1.25 * 0.55 * GameConfig.PRONE_ADS_RECOIL_MULT, 0.001,
			"visual kick scaled by same prone ADS mult")
		assert_almost_eq(cod.shot_visual_scale(1.25, false, 1.0),
			1.25, 0.001, "hip visual unchanged")

func test_respawn_inherits_no_recoil_state() -> void:
	var r := _make_rig()
	var m: PlayerMovement = r["m"]
	var c: PlayerCombat = r["c"]
	c.try_fire(true, true)
	assert_gt(c._recoil_offset.length(), 0.0, "spray state exists pre-respawn")
	assert_gt(m._recoil_recover.length(), 0.0, "recovery owed pre-respawn")
	c._respawn()
	print("[DECOUPLE] respawn ray=%s shot_index=%d recover=%s" % [
		c._recoil_offset, c._shot_index, m._recoil_recover])
	assert_eq(c._recoil_offset, Vector2.ZERO, "ray remainder cleared on respawn")
	assert_eq(c._shot_index, 0, "pattern index cleared on respawn")
	assert_eq(c._bloom_deg, 0.0, "bloom cleared on respawn")
	assert_eq(m._recoil_recover, Vector2.ZERO,
		"camera recovery queue cleared on respawn")

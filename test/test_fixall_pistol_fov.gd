## Fix-all #5 + #7 (Patrick 2026-12-15).
## #5 Pistol hand scale: ARMS_SCALE was fixed for every weapon, so
## true-scale rifle hands dwarfed the D9/1911 (fingers over the
## slide). Per-weapon hand_scale multiplier: pistols smaller,
## rifles exactly 1.0 (unchanged), palms still land on contacts.
## #7 FOV kick overwritten: movement wrote DEFAULT_FOV+kick in
## physics, then the viewmodel controller overwrote camera FOV
## with the hip/ADS lerp every frame, so sprint/tac/slide kick
## never showed. Movement now exposes fov_kick, CodVmVariant
## passes it through, controller does the single final write
## lerp(hip, ADS) + kick*(1-ads_w).
extends GutTest

const STEP := 1.0 / 60.0


func test_hand_scale_per_weapon() -> void:
	assert_almost_eq(TryHardsFpvBsRig.hand_scale_for("car15"), 1.0, 0.0001,
		"CAR-15 hands unchanged")
	assert_almost_eq(TryHardsFpvBsRig.hand_scale_for("mega_ak"), 1.0, 0.0001,
		"Mega AK hands unchanged")
	for id in ["madson_d9", "colt_1911"]:
		var s := TryHardsFpvBsRig.hand_scale_for(id)
		assert_lt(s, 1.0, "%s hands smaller than rifle scale" % id)
		assert_gt(s, 0.65, "%s hands not shrunk to doll size (%.2f)" % [id, s])


func test_pistol_hand_scale_applies_and_palms_still_land() -> void:
	var rig := TryHardsFpvBsRig.new()
	add_child_autofree(rig)
	rig.auto_advance = false
	rig.set_process(false)
	await wait_frames(3)
	for id in ["car15", "madson_d9", "colt_1911", "car15"]:
		assert_true(rig.set_weapon_viewmodel(id), id)
		var want := TryHardsFpvBsRig.hand_scale_for(id)
		assert_almost_eq(rig.hand_scale, want, 0.0001, id + " hand_scale")
		assert_almost_eq(rig.arms_scale,
			TryHardsFpvBsRig.ARMS_SCALE * want, 0.000001,
			id + " effective arms_scale")
		rig.force_clip("idle")
		for i in 30:
			rig.advance(STEP)
		await get_tree().physics_frame
		await get_tree().physics_frame
		rig.advance(0.0)
		var d := rig.palm_contact_errors()
		assert_lt(d.x, 0.01,
			"%s: right palm on grip at hand_scale %.2f (%.4f m)" % [id, want, d.x])
		assert_lt(d.y, 0.01,
			"%s: left palm on support at hand_scale %.2f (%.4f m)" % [id, want, d.y])


## Movement kick -> controller final write, the live chain
## (CodVmVariant only passes movement.fov_kick through).
func _kick_for(state: int, speed: float, want_tac: bool) -> float:
	var movement := PlayerMovement.new()
	autofree(movement)
	movement.state = state
	movement.speed = speed
	movement._want_tac = want_tac
	# Ramp to target (rate 8 deg/s; slide +10 needs >1 s of ticks).
	for i in 4:
		movement._update_fov_and_roll(0.5)
	return movement.fov_kick


func _camera_fov(kick: float, aiming: bool, hip_fov := 90.0) -> float:
	var cam := Camera3D.new()
	add_child_autofree(cam)
	var pivot := ViewmodelController.new()
	add_child_autofree(pivot)
	pivot.main_camera = cam
	pivot.hip_world_fov = hip_fov
	pivot.set_fov_kick(kick)
	# ads_speed 10 * delta 0.1 = full ADS weight in one update.
	pivot.update_viewmodel(0.1, Vector2.ZERO, Vector2.ZERO, aiming, true)
	return cam.fov


func test_sprint_tac_slide_kick_reaches_camera() -> void:
	var sprint_kick := _kick_for(PlayerMovement.State.SPRINT,
		GameConfig.RUN_SPEED, false)
	assert_almost_eq(sprint_kick, GameConfig.FOV_KICK_SPRINT_DEG, 0.001,
		"sprint kick exposed (+5)")
	assert_almost_eq(_camera_fov(sprint_kick, false),
		90.0 + GameConfig.FOV_KICK_SPRINT_DEG, 0.001,
		"sprint camera FOV = hip base + kick")

	var tac_kick := _kick_for(PlayerMovement.State.TAC_SPRINT,
		GameConfig.RUN_SPEED, true)
	assert_almost_eq(tac_kick, GameConfig.FOV_KICK_TAC_DEG, 0.001,
		"tac kick exposed (+8)")
	assert_almost_eq(_camera_fov(tac_kick, false),
		90.0 + GameConfig.FOV_KICK_TAC_DEG, 0.001,
		"tac camera FOV = hip base + kick")

	var slide_kick := _kick_for(PlayerMovement.State.SLIDE, 6.0, false)
	assert_almost_eq(slide_kick, GameConfig.FOV_KICK_SLIDE_DEG, 0.001,
		"slide kick exposed (+10)")
	assert_almost_eq(_camera_fov(slide_kick, false),
		90.0 + GameConfig.FOV_KICK_SLIDE_DEG, 0.001,
		"slide camera FOV = hip base + kick")

	# Kick rides on the settings hip FOV, not a hardcoded 90.
	assert_almost_eq(_camera_fov(sprint_kick, false, 110.0),
		110.0 + GameConfig.FOV_KICK_SPRINT_DEG, 0.001,
		"sprint kick adds to slider hip FOV")


func test_ads_still_zooms_and_kick_scales_out() -> void:
	assert_almost_eq(_camera_fov(0.0, true), 55.0, 0.001,
		"ADS zooms to ads_world_fov")
	assert_almost_eq(_camera_fov(GameConfig.FOV_KICK_SLIDE_DEG, true),
		55.0, 0.001, "full ADS: kick scaled out, zoom pure")
	assert_almost_eq(_camera_fov(0.0, false), 90.0, 0.001,
		"hip no kick = hip base")

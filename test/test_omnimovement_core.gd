## Omnimovement core — omni sprint/tac directional multipliers,
## diagonal normalisation, per-state accel/friction, capped air
## control, omni slide + cancels, directional dive, coyote/bhop,
## landing tiers, mantle probes, layered camera values.
extends GutTest

const DT := 1.0 / 60.0
var _floor: StaticBody3D

func before_each() -> void:
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	_floor.add_child(shape)
	add_child_autofree(_floor)

func after_each() -> void:
	_floor = null

func _make_movement() -> PlayerMovement:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	var rig := Node3D.new()
	rig.name = "ViewRig"
	rig.position = Vector3(0.0, GameConfig.STAND_VIEW_HEIGHT, 0.0)
	m.add_child(rig)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	m.view_rig = rig
	add_child_autofree(m)
	return m

func _frame(move: Vector2 = Vector2.ZERO, buttons: int = 0, pressed: int = 0) -> InputFrame:
	return InputFrame.new(0, move, Vector2.ZERO, buttons, pressed)

func _step(m: PlayerMovement, frame: InputFrame) -> void:
	m.enqueue_input(frame)
	m._physics_process(DT)

func _step_n(m: PlayerMovement, n: int, move: Vector2, buttons: int = 0) -> void:
	for i in range(n):
		_step(m, _frame(move, buttons))

func _reach_slide(m: PlayerMovement, move: Vector2 = Vector2(0.0, 1.0)) -> void:
	_step_n(m, 120, move)
	assert_gt(m.speed, GameConfig.SLIDE_MIN_SPEED, "setup: sprinting (%.2f)" % m.speed)
	_step(m, _frame(move, InputFrame.Btn.CROUCH, InputFrame.Btn.CROUCH))
	assert_eq(m.state, PlayerMovement.State.SLIDE, "setup: sliding")

# --- Directional multipliers + diagonal ---

func test_directional_multiplier_anchors() -> void:
	var fwd := Vector3(0.0, 0.0, -1.0)
	assert_almost_eq(PlayerMovement.directional_multiplier(fwd, fwd), 1.0, 0.001)
	assert_almost_eq(PlayerMovement.directional_multiplier(Vector3.RIGHT, fwd),
		GameConfig.OMNI_STRAFE_MULT, 0.001, "pure strafe 0.95")
	assert_almost_eq(PlayerMovement.directional_multiplier(-fwd, fwd),
		GameConfig.OMNI_BACK_MULT, 0.001, "pure back 0.92")
	var diag := (Vector3.RIGHT + fwd).normalized()
	var dm: float = PlayerMovement.directional_multiplier(diag, fwd)
	assert_between(dm, GameConfig.OMNI_STRAFE_MULT, 1.0, "fwd-diag between strafe and forward")
	var back_diag := (Vector3.RIGHT - fwd).normalized()
	var bm: float = PlayerMovement.directional_multiplier(back_diag, fwd)
	assert_between(bm, GameConfig.OMNI_BACK_MULT, GameConfig.OMNI_STRAFE_MULT,
		"back-diag between back and strafe")

func test_diagonal_sprint_normalized_not_sqrt2() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 120, Vector2(1.0, 1.0)) # raw diagonal, magnitude sqrt(2)
	assert_lt(m.speed, GameConfig.RUN_SPEED + 0.05,
		"diagonal never exceeds forward sprint (%.2f)" % m.speed)
	assert_gt(m.speed, 5.1, "diagonal still sprints (%.2f)" % m.speed)
	var vel := Vector3(m.velocity.x, 0.0, m.velocity.z).normalized()
	assert_almost_eq(vel.dot(Vector3(1.0, 0.0, -1.0).normalized()), 1.0, 0.02,
		"diagonal direction is 45 deg")

func test_back_and_strafe_tac_speeds() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 120, Vector2(0.0, -1.0), InputFrame.Btn.SPRINT)
	assert_eq(m.state, PlayerMovement.State.TAC_SPRINT, "back tac engages")
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED * GameConfig.OMNI_BACK_MULT, 0.25,
		"back tac = 7.0 x 0.92 (%.2f)" % m.speed)
	var m2 := _make_movement()
	m2.global_position = Vector3(20.0, 0.0, 0.0)
	await get_tree().physics_frame
	_step_n(m2, 120, Vector2(1.0, 0.0), InputFrame.Btn.SPRINT)
	assert_almost_eq(m2.speed, GameConfig.TAC_SPRINT_SPEED * GameConfig.OMNI_STRAFE_MULT, 0.25,
		"strafe tac = 7.0 x 0.95 (%.2f)" % m2.speed)

# --- Per-state accel/friction ---

func test_per_state_accel_friction_table() -> void:
	var S := PlayerMovement.State
	assert_eq(PlayerMovement.accel_friction_for_state(S.WALK, true, false),
		Vector2(GameConfig.ACCEL_WALK, GameConfig.FRICTION_WALK))
	assert_eq(PlayerMovement.accel_friction_for_state(S.SPRINT, true, false),
		Vector2(GameConfig.ACCEL_SPRINT, GameConfig.FRICTION_SPRINT))
	assert_eq(PlayerMovement.accel_friction_for_state(S.TAC_SPRINT, true, true),
		Vector2(GameConfig.ACCEL_TAC, GameConfig.FRICTION_TAC))
	assert_eq(PlayerMovement.accel_friction_for_state(S.CROUCH_WALK, true, false),
		Vector2(GameConfig.ACCEL_CROUCH, GameConfig.FRICTION_CROUCH))
	assert_eq(PlayerMovement.accel_friction_for_state(S.PRONE, true, false),
		Vector2(GameConfig.ACCEL_PRONE, GameConfig.FRICTION_PRONE))
	assert_eq(PlayerMovement.accel_friction_for_state(S.AIR, false, false),
		Vector2(GameConfig.ACCEL_AIR, 0.0), "air: 0.5x accel, zero friction")
	assert_lt(GameConfig.ACCEL_TAC, GameConfig.ACCEL_SPRINT, "tac ramps slowest")
	assert_gt(GameConfig.FRICTION_PRONE, GameConfig.FRICTION_WALK, "prone grips harder")

func test_friction_differs_by_state() -> void:
	var vel := Vector3(5.0, 0.0, 0.0)
	var walk: Vector3 = PlayerMovement.cod_core(vel, Vector3.ZERO, 0.0, DT, true,
		GameConfig.ACCEL_WALK / GameConfig.MOVE_ACCEL, GameConfig.FRICTION_WALK)
	var prone: Vector3 = PlayerMovement.cod_core(vel, Vector3.ZERO, 0.0, DT, true,
		GameConfig.ACCEL_PRONE / GameConfig.MOVE_ACCEL, GameConfig.FRICTION_PRONE)
	assert_lt(prone.length(), walk.length(), "prone friction bleeds speed faster than walk")

# --- Air control capped, no speed gain ---

func test_air_control_band_and_no_gain() -> void:
	assert_between(GameConfig.MOVE_AIR_ACCEL_MULT, 0.45, 0.55, "air control in 0.45-0.55 band")
	var vel := Vector3(GameConfig.RUN_SPEED, 0.0, 0.0)
	var wish := Vector3(0.0, 0.0, -1.0) # perpendicular strafe
	var max_speed := 0.0
	for i in range(180):
		vel = PlayerMovement.cod_core(vel, wish, GameConfig.RUN_SPEED, DT, false,
			GameConfig.MOVE_AIR_ACCEL_MULT)
		max_speed = maxf(max_speed, vel.length())
	assert_lte(max_speed, GameConfig.RUN_SPEED + 0.001,
		"air-strafing never gains speed (max %.3f)" % max_speed)
	assert_gt(vel.normalized().dot(wish), 0.5, "air control still steers toward the wish dir")

# --- Slide: duration, stick direction, cancels ---

func test_slide_duration_in_band() -> void:
	assert_between(GameConfig.SLIDE_SECS, 0.8, 1.1, "slide 0.8-1.1 s")
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	var ticks := 0
	while m.state == PlayerMovement.State.SLIDE and ticks < 180:
		_step(m, _frame(Vector2(0.0, 1.0)))
		ticks += 1
	assert_almost_eq(float(ticks) * DT, GameConfig.SLIDE_SECS, 0.08,
		"measured slide duration matches config")

func test_slide_speed_never_exceeds_entry_on_flat() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	var max_speed := 0.0
	for i in range(50):
		_step(m, _frame(Vector2(0.0, 1.0)))
		max_speed = maxf(max_speed, m.speed)
	assert_lte(max_speed, GameConfig.SLIDE_ENTRY_SPEED + 0.05,
		"flat slide holds entry speed, steer adds none (max %.2f)" % max_speed)

func test_back_slide_in_stick_direction() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m, Vector2(0.0, -1.0))
	assert_gt(m.velocity.z, 6.0, "back slide travels backwards (+Z) at slide speed")
	assert_almost_eq(m.speed, GameConfig.SLIDE_ENTRY_SPEED, 0.4, "slide entry 7.15 any direction")

func test_slide_cancel_jump() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	_step_n(m, 10, Vector2(0.0, 1.0))
	_step(m, _frame(Vector2(0.0, 1.0), InputFrame.Btn.JUMP, InputFrame.Btn.JUMP))
	assert_eq(m.state, PlayerMovement.State.AIR, "jump cancels slide into air")
	assert_gt(m.speed, 6.0, "slide-cancel keeps momentum (%.2f)" % m.speed)

func test_slide_cancel_crouch_tap() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	_step_n(m, 20, Vector2(0.0, 1.0))
	_step(m, _frame(Vector2(0.0, 1.0), InputFrame.Btn.CROUCH, InputFrame.Btn.CROUCH))
	_step(m, _frame(Vector2(0.0, 1.0))) # release = tap
	assert_ne(m.state, PlayerMovement.State.SLIDE, "crouch tap cancels the slide")

func test_slide_cancel_ads_press() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	_step_n(m, 10, Vector2(0.0, 1.0))
	m.set_ads_active(true)
	_step_n(m, 5, Vector2(0.0, 1.0))
	assert_ne(m.state, PlayerMovement.State.SLIDE, "ADS press cancels the slide")
	assert_true(m.ads_active, "ADS survives its own cancel")

func test_ads_held_before_slide_does_not_cancel() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	m.set_ads_active(true)
	_step_n(m, 5, Vector2.ZERO)
	# ADS caps sprint below slide-entry speed, so enter on momentum.
	m.velocity = Vector3(0.0, 0.0, -6.0)
	m.speed = 6.0
	_step(m, _frame(Vector2(0.0, 1.0), InputFrame.Btn.CROUCH, InputFrame.Btn.CROUCH))
	assert_eq(m.state, PlayerMovement.State.SLIDE, "setup: sliding with ADS pre-held")
	_step_n(m, 10, Vector2(0.0, 1.0))
	assert_eq(m.state, PlayerMovement.State.SLIDE, "pre-held ADS slide stays sliding")

# --- Directional dive ---

func test_air_dive_directional_lands_prone() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 90, Vector2(0.0, 1.0))
	_step(m, _frame(Vector2(0.0, 1.0), InputFrame.Btn.JUMP, InputFrame.Btn.JUMP))
	_step_n(m, 5, Vector2(0.0, 1.0))
	assert_eq(m.state, PlayerMovement.State.AIR, "setup airborne")
	_step(m, _frame(Vector2(-1.0, 0.0), InputFrame.Btn.CROUCH, InputFrame.Btn.CROUCH))
	assert_eq(m.current_pose, PlayerMovement.Pose.DIVE, "crouch tap in air dives")
	assert_lt(m.velocity.x, -6.0, "dive launches in stick direction (left, %.2f)" % m.velocity.x)
	assert_lte(m.speed, GameConfig.DIVE_MAX_SPEED + 0.01, "dive launch capped")
	var landed := false
	for i in range(180):
		_step(m, _frame(Vector2(-1.0, 0.0)))
		if m.state == PlayerMovement.State.PRONE:
			landed = true
			break
	assert_true(landed, "dive lands prone")

func test_slide_hold_dive_stick_direction() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	# Hold crouch with stick right: dive launches right, not forward.
	var dived := false
	for i in range(40):
		_step(m, _frame(Vector2(1.0, 0.0), InputFrame.Btn.CROUCH))
		if m.current_pose == PlayerMovement.Pose.DIVE:
			dived = true
			break
	assert_true(dived, "crouch hold mid-slide dives")
	assert_gt(m.velocity.x, 6.0, "dive direction follows the stick (right)")

# --- Coyote + bhop ---

func test_coyote_window() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	m.global_position = Vector3(0.0, 2.0, 0.0)
	m._was_grounded = false
	m._coyote_timer = GameConfig.COYOTE_SECS - 0.02
	_step(m, _frame(Vector2(0.0, 1.0), InputFrame.Btn.JUMP, InputFrame.Btn.JUMP))
	assert_gt(m.velocity.y, 3.0, "jump fires inside coyote window")
	var m2 := _make_movement()
	m2.global_position = Vector3(20.0, 2.0, 0.0)
	await get_tree().physics_frame
	m2._was_grounded = false
	m2._coyote_timer = 0.0
	_step(m2, _frame(Vector2(0.0, 1.0), InputFrame.Btn.JUMP, InputFrame.Btn.JUMP))
	assert_lt(m2.velocity.y, 0.0, "no jump after coyote expires")

func test_bhop_preserves_momentum_capped() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	m.global_position = Vector3(-30.0, 1.0, 0.0) # clear of prior tests' bodies
	m.velocity = Vector3(7.0, 0.0, 0.0)
	m._was_grounded = false
	m._coyote_timer = 0.0
	m._land_slow_timer = 0.0
	_step(m, _frame(Vector2(1.0, 0.0))) # clear stale is_on_floor from settle
	m.velocity = Vector3(7.0, 0.0, 0.0)
	m.gravity_vec.y = 0.0
	m._coyote_timer = 0.0
	var landed_speed := 0.0
	var rejumped := false
	for i in range(180):
		_step(m, _frame(Vector2(1.0, 0.0), InputFrame.Btn.JUMP))
		if m.is_on_floor() and landed_speed == 0.0 and i > 2:
			landed_speed = m.speed
		if landed_speed > 0.0 and m.velocity.y > 3.0:
			rejumped = true
			break
	assert_gt(landed_speed, 6.5,
		"bhop landing preserves momentum past sprint cap (%.2f)" % landed_speed)
	assert_lte(landed_speed, GameConfig.BHOP_MAX_SPEED + 0.01, "bhop momentum capped at 8.0")
	assert_true(rejumped, "held jump re-jumps immediately after landing")

# --- Landing tiers ---

func test_landing_tier_thresholds() -> void:
	assert_eq(PlayerMovement.landing_tier_for_fall(3.0), 0)
	assert_eq(PlayerMovement.landing_tier_for_fall(8.0), 1)
	assert_eq(PlayerMovement.landing_tier_for_fall(15.0), 2)
	assert_gt(GameConfig.LANDING_HARD_DIP_DEPTH, GameConfig.LANDING_SOFT_DIP_DEPTH,
		"hard dip deeper than soft")
	assert_gt(GameConfig.LANDING_HARD_DIP_SECS, GameConfig.LANDING_SOFT_DIP_SECS,
		"hard dip longer than soft")

func _drop(height: float, vx: float) -> Dictionary:
	var m := _make_movement()
	m.global_position = Vector3(height * 10.0, height, 0.0)
	await get_tree().physics_frame
	m.velocity = Vector3(vx, 0.0, 0.0)
	m._was_grounded = false
	var max_dip := 0.0
	var land_speed := 0.0
	for i in range(240):
		_step(m, _frame())
		max_dip = maxf(max_dip, m.landing_dip)
		if m.is_on_floor() and i > 2 and land_speed == 0.0:
			land_speed = m.speed
		if land_speed > 0.0 and i > 40:
			break
	return {"m": m, "max_dip": max_dip, "land_speed": land_speed}

func test_landing_soft_vs_hard_integration() -> void:
	var soft: Dictionary = await _drop(1.0, 5.4) # fall ~7.6
	var sm := soft["m"] as PlayerMovement
	assert_eq(sm.landing_tier, 1, "soft tier")
	assert_almost_eq(float(soft["max_dip"]), GameConfig.LANDING_SOFT_DIP_DEPTH, 0.015)
	var hard: Dictionary = await _drop(3.0, 7.0) # fall ~13.2
	var hm := hard["m"] as PlayerMovement
	assert_eq(hm.landing_tier, 2, "hard tier")
	assert_almost_eq(float(hard["max_dip"]), GameConfig.LANDING_HARD_DIP_DEPTH, 0.02)
	assert_almost_eq(float(hard["land_speed"]), GameConfig.WALK_SPEED, 0.3,
		"hard landing clamps to walk")

# --- Mantle probes ---

func _add_ledge(height: float, ceiling: bool = false) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, height, 2.0)
	shape.shape = box
	shape.position = Vector3(0.0, height / 2.0, -1.6)
	body.add_child(shape)
	add_child_autofree(body)
	if ceiling:
		var cbody := StaticBody3D.new()
		var cshape := CollisionShape3D.new()
		var cbox := BoxShape3D.new()
		cbox.size = Vector3(4.0, 1.2, 3.0) # top above mantle max: cannot climb onto the ceiling itself
		cshape.shape = cbox
		cshape.position = Vector3(0.0, height + 1.0, -1.6)
		cbody.add_child(cshape)
		add_child_autofree(cbody)

func test_mantle_low_and_tall_ledges() -> void:
	_add_ledge(0.75)
	var m := _make_movement()
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(m._try_mantle(), "0.75 m ledge mantles (low probe heights)")
	var m2 := _make_movement()
	m2.global_position = Vector3(20.0, 0.0, 0.0)
	await get_tree().physics_frame
	assert_false(m2._try_mantle(), "no ledge in reach, no mantle")

func test_mantle_blocked_headroom_rejected() -> void:
	_add_ledge(1.0, true)
	var m := _make_movement()
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_false(m._try_mantle(), "ceiling over the landing rejects the mantle")

func test_mantle_stick_direction() -> void:
	_add_ledge(1.0) # ledge toward -Z; camera faces -Z too
	var m := _make_movement()
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_false(m._try_mantle(Vector3.RIGHT), "stick right: no ledge that way")
	assert_true(m._try_mantle(Vector3(0.0, 0.0, -1.0)), "stick forward: mantle found")

# --- Layered camera ---

func test_camera_sprint_offset_returns_to_zero() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 90, Vector2(0.0, 1.0))
	assert_almost_eq(m.camera_offset_layer.y, GameConfig.CAM_OFFSET_SPRINT.y, 0.02,
		"sprint layer applied")
	assert_lt(m.camera_offset.y, 0.0, "total offset dips while sprinting")
	_step_n(m, 90, Vector2.ZERO)
	assert_almost_eq(m.camera_offset.length(), 0.0, 0.005,
		"offset returns to zero at idle (no permanent offset)")
	assert_almost_eq(m.camera_roll_deg, 0.0, 0.05, "roll returns to zero")
	assert_almost_eq(m.fov_kick, 0.0, 0.05, "FOV kick returns to zero")

func test_camera_slide_and_dive_layers() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	_step_n(m, 15, Vector2(0.0, 1.0))
	assert_almost_eq(m.camera_offset_layer.y, GameConfig.CAM_OFFSET_SLIDE.y, 0.02,
		"slide layer applied")
	assert_almost_eq(m.camera_pitch_offset_deg, GameConfig.CAM_PITCH_SLIDE_DEG, 0.5,
		"slide pitch layer exposed")
	assert_almost_eq(m.camera_roll_deg, GameConfig.CAMERA_ROLL_SLIDE_DEG, 0.5, "slide roll")
	var dived := false
	for i in range(40):
		_step(m, _frame(Vector2(0.0, 1.0), InputFrame.Btn.CROUCH))
		if m.current_pose == PlayerMovement.Pose.DIVE:
			dived = true
			break
	assert_true(dived, "setup: diving")
	_step_n(m, 5, Vector2(0.0, 1.0))
	assert_lt(m.camera_offset_layer.y, GameConfig.CAM_OFFSET_SLIDE.y + 0.01,
		"dive layer deeper than slide")
	assert_gt(m.camera_pitch_offset_deg, GameConfig.CAM_PITCH_SLIDE_DEG,
		"dive pitch layer larger than slide")

func test_camera_ads_stable_and_reduced_motion() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 90, Vector2(0.0, 1.0))
	assert_lt(m.camera_offset.y, -0.02, "setup: sprint offset on")
	m.set_ads_active(true)
	_step_n(m, 60, Vector2(0.0, 1.0))
	assert_almost_eq(m.camera_offset.length(), 0.0, 0.005, "ADS zeroes camera layers")
	assert_almost_eq(m.camera_roll_deg, 0.0, 0.05, "ADS zeroes roll")
	assert_almost_eq(m.fov_kick, 0.0, 0.05, "ADS zeroes FOV kick")
	m.set_ads_active(false)
	m.set_reduced_motion(true)
	_step_n(m, 90, Vector2(0.0, 1.0))
	assert_almost_eq(m.camera_offset_layer.y,
		GameConfig.CAM_OFFSET_SPRINT.y * GameConfig.REDUCED_MOTION_SCALE, 0.01,
		"reduced motion scales the sprint layer by 0.25")

func test_camera_landing_layer() -> void:
	var hard: Dictionary = await _drop(3.0, 0.0)
	var hm := hard["m"] as PlayerMovement
	assert_eq(hm.landing_tier, 2, "setup: hard landing")
	# Dip envelope has passed by now; offset must be back to zero.
	_step_n(hm, 60, Vector2.ZERO)
	assert_almost_eq(hm.camera_offset.length(), 0.0, 0.005,
		"landing layer returns to zero")
	assert_almost_eq(hm.landing_dip, 0.0, 0.001, "dip envelope ends at zero")

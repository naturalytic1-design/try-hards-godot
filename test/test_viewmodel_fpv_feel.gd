## FPV feel regression tests — Stream A, 100x fpv-feel; TUNED by Stream
## A2b (2026-12-08) from the Jeh3no study (out/jeh3no-study.md).
## Covers the three parts of the fix, against the LIVE path (a real
## PlayerMovement walking on a floor, the viewmodel stepping in the
## tree — not a hand-driven fake):
##   1. Step bob tied to the stride: phase advances with DISTANCE, and
##      the amplitude scales walk < run < sprint, with the walk bob
##      visible on a 720p frame (>= 8 px of grip-marker travel).
##   2. Movement sway follows the strafe direction at the SHIPPED
##      Jeh3no gains (roll 0.025, yaw 0.012 rad per m/s; max ~7 deg
##      roll at full lateral speed), and snaps back to exactly 0 at rest.
##   3. Framing: both hand markers project inside the viewport in
##      walk, run, tac sprint, strafe, slide, crouch and prone, plus
##      the fill light exists.
## TUNED BOUNDS — the amplitude floor (0.015 m), the 8 px visibility
## floor and the framing bounds (0.04..0.96) are the A2b tuning
## targets, measured against the live path (see scripts/viewmodel.gd
## STEP BOB note for the pixel derivation).
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gtest=res://test/test_viewmodel_fpv_feel.gd \
##     -gjunit_xml_file=res://test/junit-fpv-feel.xml -gexit
extends GutTest

const STEP := 1.0 / 60.0

const AMP_FLOOR_WALK := 0.015
const BOB_PX_FLOOR := 8.0
const FRAME_MIN := 0.04
const FRAME_MAX := 0.96

var _camera: Camera3D
var _vm: TryHardsViewmodel
var _movement: PlayerMovement
var _floor: StaticBody3D


func _make_setup() -> void:
	_camera = Camera3D.new()
	_camera.fov = 80.0
	add_child_autofree(_camera)
	_floor = StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	floor_shape.shape = box
	floor_shape.position = Vector3(0.0, -0.5, 0.0)
	_floor.add_child(floor_shape)
	add_child_autofree(_floor)
	_movement = PlayerMovement.new()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	_movement.add_child(shape)
	_movement.global_position = Vector3(0.0, 1.2, 0.0)
	add_child_autofree(_movement)
	_vm = TryHardsViewmodel.new()
	_camera.add_child(_vm)
	_vm.setup(null, _movement, FeelPreset.new(), _camera)
	_movement.viewmodel = _vm


func before_each() -> void:
	_make_setup()
	# Land on the floor and let the spawn draw finish, so the hip
	# pose is the baseline and is_on_floor() is true for the bob.
	await _await_landed()
	await _await_frames(60)


func after_each() -> void:
	_vm = null
	_camera = null
	_movement = null
	_floor = null


func _await_landed() -> void:
	for i in range(120):
		if _movement.is_on_floor():
			return
		await get_tree().physics_frame


func _await_frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame


func _drive(input: Vector2, sprint: bool, frames: int) -> void:
	_movement.move_input = input
	_movement.sprint_held = sprint
	await _await_frames(frames)


## Sample the grip marker's (index 4) screen-Y range in PIXELS over
## `frames` physics frames: the visible bob on a 720p frame.
func _sample_bob_px(frames: int) -> float:
	var h: float = _camera.get_viewport().get_visible_rect().size.y
	var lo := INF
	var hi := -INF
	for i in range(frames):
		var fracs: Array[Vector2] = _vm.hand_screen_fracs(_camera)
		if fracs.size() > 4:
			lo = minf(lo, fracs[4].y)
			hi = maxf(hi, fracs[4].y)
		await get_tree().physics_frame
	return (hi - lo) * h


## Sample the vertical bob amplitude over `frames` physics frames.
func _sample_bob_amp_y(frames: int) -> float:
	var lo := INF
	var hi := -INF
	for i in range(frames):
		var y: float = _vm._bob_offset.y
		lo = minf(lo, y)
		hi = maxf(hi, y)
		await get_tree().physics_frame
	return 0.5 * (hi - lo)


## Sample the worst (most extreme) hand-marker fraction over frames.
func _sample_frac_extremes(frames: int) -> Vector4:
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for i in range(frames):
		for f in _vm.hand_screen_fracs(_camera):
			mn = mn.min(f)
			mx = mx.max(f)
		await get_tree().physics_frame
	return Vector4(mn.x, mn.y, mx.x, mx.y)


# --- 1. Bob phase advances with the stride (distance), not time ---

func test_bob_phase_advances_with_distance() -> void:
	# Idle first: the phase must NOT advance while standing still.
	var idle_phase: float = _vm._bob_phase
	await _await_frames(30)
	assert_almost_eq(_vm._bob_phase, idle_phase, 0.001,
		"bob phase holds while idle (no phantom bob)")
	# Walk: phase advance must match distance / step length * PI
	# (one step = PI rad of phase) within 25% — the coupling that
	# makes the bob follow the stride instead of a wall clock.
	var start_pos: Vector3 = _movement.global_position
	var start_phase: float = _vm._bob_phase
	await _drive(Vector2(0.0, 0.87), false, 120)
	var dist: float = Vector2(
		_movement.global_position.x - start_pos.x,
		_movement.global_position.z - start_pos.z).length()
	var phase_adv: float = _vm._bob_phase - start_phase
	var expected: float = dist / TryHardsViewmodel.STEP_LENGTH_M * PI
	assert_true(dist > 5.0, "the walk covered ground (dist=%.2f)" % dist)
	assert_true(phase_adv > 0.0, "bob phase advances while walking")
	assert_almost_eq(phase_adv, expected, expected * 0.25,
		"bob phase advances with distance: %.2f rad over %.2f m (expected %.2f)" % [phase_adv, dist, expected])


# --- 1b. Bob amplitude scales with speed: walk < run < sprint ---

func test_bob_amplitude_scales_with_speed() -> void:
	await _drive(Vector2(0.0, 0.87), false, 60)
	var amp_walk: float = await _sample_bob_amp_y(120)
	await _drive(Vector2(0.0, 1.0), false, 60)
	var amp_run: float = await _sample_bob_amp_y(120)
	# Tac drive + sample kept to 2 s of game time: the tac/stamina
	# pool is 3 s, and a lockout mid-sample would drop the speed.
	await _drive(Vector2(0.0, 1.0), true, 30)
	var amp_tac: float = await _sample_bob_amp_y(90)
	assert_true(amp_walk >= AMP_FLOOR_WALK,
		"walk bob reads (amp %.4f >= floor %.3f)" % [amp_walk, AMP_FLOOR_WALK])
	assert_true(amp_run > amp_walk + 0.001,
		"run bobs harder than walk (%.4f > %.4f)" % [amp_run, amp_walk])
	assert_true(amp_tac > amp_run + 0.001,
		"sprint bobs hardest (%.4f > %.4f)" % [amp_tac, amp_run])


# --- 1c. Walk bob is VISIBLE on a 720p frame (pixel floor) ---

func test_bob_visible_in_pixels() -> void:
	await _drive(Vector2(0.0, 0.87), false, 60)
	var px: float = await _sample_bob_px(120)
	assert_true(px >= BOB_PX_FLOOR,
		"walk bob reads on screen (grip travel %.1f px >= floor %.1f px)" % [px, BOB_PX_FLOOR])


# --- 2. Movement sway follows the strafe direction ---

func test_move_sway_follows_strafe_direction() -> void:
	# The SHIPPED gains are the tuned Jeh3no values (roll 0.025, yaw
	# 0.012 rad per m/s); assert on them directly — no test override.
	# Direction wiring: strafe right leans the gun left (muzzle
	# trails), strafe left mirrors it.
	assert_true(_vm.move_sway_roll_gain > 0.0,
		"shipped roll gain is positive (%.4f)" % _vm.move_sway_roll_gain)
	assert_true(_vm.move_sway_yaw_gain > 0.0,
		"shipped yaw gain is positive (%.4f)" % _vm.move_sway_yaw_gain)
	await _drive(Vector2(1.0, 0.0), false, 90)
	var sway_right: Vector3 = _vm.movement_sway()
	assert_true(sway_right.y > 0.005,
		"strafing right yaws the muzzle to trail (sway.y %.4f)" % sway_right.y)
	assert_true(sway_right.z < -0.005,
		"strafing right rolls the gun against the move (sway.z %.4f)" % sway_right.z)
	await _drive(Vector2(-1.0, 0.0), false, 90)
	var sway_left: Vector3 = _vm.movement_sway()
	assert_true(sway_left.y < -0.005,
		"strafing left mirrors the yaw (sway.y %.4f)" % sway_left.y)
	assert_true(sway_left.z > 0.005,
		"strafing left mirrors the roll (sway.z %.4f)" % sway_left.z)


# --- 2b. Sway and bob snap back to EXACTLY 0 at rest ---

func test_sway_and_bob_snap_back_to_zero_at_rest() -> void:
	await _drive(Vector2(1.0, 0.0), false, 90)
	assert_true(_vm.movement_sway() != Vector3.ZERO,
		"sway is live while strafing (precondition)")
	await _drive(Vector2.ZERO, false, 120)
	assert_eq(_vm.movement_sway(), Vector3.ZERO,
		"movement sway is exactly 0 at rest (no lerp hover)")
	assert_eq(_vm._bob_offset, Vector3.ZERO,
		"bob offset is exactly 0 at rest (no phantom bob)")
	assert_eq(_vm._sway_rot, Vector3.ZERO,
		"sway rotation is exactly 0 at rest")


# --- 2c. Sway is a spring-damper, not a lerp (Patrick 2026-12-20) ---

func test_sway_spring_converges_without_overshoot_blowup() -> void:
	# Drive a constant move-sway target through _update_sway:
	# the spring must arrive (~0.3 s), stay bounded near the
	# target (critically damped zeta=1, no overshoot/ringing),
	# and settle back to exactly 0 when the target clears.
	_vm._sway_rot = Vector3.ZERO
	_vm._look_sway = Vector3.ZERO
	_vm._look_sway_vel = Vector3.ZERO
	_vm._move_sway = Vector3(0.0, 0.04, -0.08)
	var peak := 0.0
	for i in range(60):
		_vm._update_sway(STEP)
		peak = maxf(peak, absf(_vm._sway_rot.z))
	assert_almost_eq(_vm._sway_rot.z, -0.08, 0.005, "sway spring arrives at target")
	assert_almost_eq(_vm._sway_rot.y, 0.04, 0.005, "sway spring arrives on yaw axis")
	assert_lt(peak, 0.0805, "critically damped: no overshoot (peak %.4f vs target 0.08)" % peak)
	# Critically damped by construction (analytic spring_critical,
	# zeta=1): step response from rest never overshoots target.
	var sx := 0.0
	var sv := 0.0
	var speak := 0.0
	for i in range(120):
		var r := WeaponPoseSystem.spring_critical(sx, sv, 1.0, 10.0, STEP)
		sx = r.x
		sv = r.y
		speak = maxf(speak, sx)
	assert_lte(speak, 1.0 + 0.000001, "critically damped: no overshoot")
	assert_almost_eq(sx, 1.0, 0.001, "spring arrives at target")
	# Frame-rate independence: 0.3 s of spring at 30 fps lands
	# where 0.3 s at 120 fps lands (substepped integrator).
	_vm._sway_rot = Vector3.ZERO
	_vm._look_sway = Vector3.ZERO
	_vm._look_sway_vel = Vector3.ZERO
	for i in range(9):
		_vm._update_sway(1.0 / 30.0)
	var at_30: float = _vm._sway_rot.z
	_vm._sway_rot = Vector3.ZERO
	_vm._look_sway = Vector3.ZERO
	_vm._look_sway_vel = Vector3.ZERO
	for i in range(36):
		_vm._update_sway(1.0 / 120.0)
	assert_almost_eq(_vm._sway_rot.z, at_30, 0.004,
		"sway spring frame-rate independent (30fps %.4f vs 120fps %.4f)" % [at_30, _vm._sway_rot.z])
	_vm._move_sway = Vector3.ZERO
	for i in range(120):
		_vm._update_sway(STEP)
	assert_eq(_vm._sway_rot, Vector3.ZERO, "sway spring settles to exactly 0")
	assert_eq(_vm._look_sway_vel, Vector3.ZERO, "sway spring velocity pinned at rest")


# --- 3. Framing: both hands project inside the viewport ---

func _assert_hands_in_frame(state_name: String, frames: int) -> void:
	var markers: Array[Vector2] = _vm.hand_screen_fracs(_camera)
	assert_true(markers.size() > 0,
		"%s has hand markers to project (arms rig loaded)" % state_name)
	var ex: Vector4 = await _sample_frac_extremes(frames)
	assert_true(ex.x >= FRAME_MIN and ex.z <= FRAME_MAX,
		"%s hands inside frame horizontally (x %.3f..%.3f, bounds %.2f..%.2f)" % [state_name, ex.x, ex.z, FRAME_MIN, FRAME_MAX])
	assert_true(ex.y >= FRAME_MIN and ex.w <= FRAME_MAX,
		"%s hands inside frame vertically (y %.3f..%.3f, bounds %.2f..%.2f)" % [state_name, ex.y, ex.w, FRAME_MIN, FRAME_MAX])


func test_hands_in_frame_walk() -> void:
	await _drive(Vector2(0.0, 0.87), false, 60)
	await _assert_hands_in_frame("walk", 60)


func test_hands_in_frame_run() -> void:
	await _drive(Vector2(0.0, 1.0), false, 60)
	await _assert_hands_in_frame("run", 60)


func test_hands_in_frame_tac_sprint() -> void:
	await _drive(Vector2(0.0, 1.0), true, 60)
	assert_true(_vm._tac_blend > 0.8, "tac sprint raise is up before measuring framing")
	await _assert_hands_in_frame("tac sprint", 60)


func test_hands_in_frame_strafe() -> void:
	await _drive(Vector2(-1.0, 0.0), false, 60)
	await _assert_hands_in_frame("strafe left", 60)
	await _drive(Vector2(1.0, 0.0), false, 60)
	await _assert_hands_in_frame("strafe right", 60)


func test_hands_in_frame_slide() -> void:
	# Sprint up to speed, then the crouch edge starts the slide.
	await _drive(Vector2(0.0, 1.0), true, 60)
	_movement.crouch_pressed = true
	await _await_frames(5)
	assert_true(_movement.is_sliding, "the slide started before measuring framing")
	await _assert_hands_in_frame("slide", 40)


func test_hands_in_frame_crouch() -> void:
	# Hold crouch from a standstill (no sprint, so no slide): the
	# player drops straight to crouch. The crouch window is SHORT by
	# design — holding Crouch for 0.25 s drops to prone — so sample
	# only 10 frames (frames 5-15 after the hold starts) while the
	# pose is still CROUCH.
	_movement.crouch_held = true
	await _await_frames(5)
	assert_true(_movement.current_pose == PlayerMovement.Pose.CROUCH,
		"the player is crouched before measuring framing (pose %d)" % _movement.current_pose)
	await _assert_hands_in_frame("crouch", 10)


func test_hands_in_frame_prone() -> void:
	# Hold crouch past 0.25 s while crouched to drop to prone.
	_movement.crouch_held = true
	await _await_frames(90)
	assert_true(_movement.current_pose == PlayerMovement.Pose.PRONE,
		"the player is prone before measuring framing (pose %d)" % _movement.current_pose)
	await _assert_hands_in_frame("prone", 60)


# --- 3b. Fill light exists (the hand-readability hook) ---

func test_fill_light_present() -> void:
	assert_not_null(_vm._fill_light, "the viewmodel fill light is built (CAMERA_CHILD mode)")
	assert_almost_eq(_vm._fill_light.light_energy, TryHardsViewmodel.FILL_LIGHT_ENERGY, 0.001,
		"fill light energy is the tuned constant (0.55: hands read against the dark gunmetal)")
	assert_false(_vm._fill_light.shadow_enabled, "fill light casts no shadows (perf)")

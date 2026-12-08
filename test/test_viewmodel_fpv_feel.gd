## FPV feel regression tests — Stream A, 100x fpv-feel.
## Covers the three parts of the fix, against the LIVE path (a real
## PlayerMovement walking on a floor, the viewmodel stepping in the
## tree — not a hand-driven fake):
##   1. Step bob tied to the stride: phase advances with DISTANCE, and
##      the amplitude scales walk < run < sprint.
##   2. Movement sway follows the strafe direction (mechanism test —
##      the gains are PLACEHOLDER 0.0 until Stream S sets them, so the
##      test drives the gains to prove the direction wiring).
##   3. Framing: both hand markers project inside the viewport in
##      walk, run, tac sprint and strafe, plus the fill light exists.
## PLACEHOLDER BOUNDS — Stream S (reference-video study) sets the
## final numbers: the amplitude floor (0.015) and the framing bounds
## (0.04..0.96) below reproduce current behaviour with margin; they
## are NOT the tuned targets. When the study's measurement table
## lands, update the constants here and the anchors in viewmodel.gd.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gtest=res://test/test_viewmodel_fpv_feel.gd \
##     -gjunit_xml_file=res://test/junit-fpv-feel.xml -gexit
extends GutTest

const STEP := 1.0 / 60.0

## PLACEHOLDER — Stream S sets the final targets (see header).
const AMP_FLOOR_WALK := 0.015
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
		"walk bob reads (amp %.4f >= placeholder floor %.3f)" % [amp_walk, AMP_FLOOR_WALK])
	assert_true(amp_run > amp_walk + 0.001,
		"run bobs harder than walk (%.4f > %.4f)" % [amp_run, amp_walk])
	assert_true(amp_tac > amp_run + 0.001,
		"sprint bobs hardest (%.4f > %.4f)" % [amp_tac, amp_run])


# --- 2. Movement sway follows the strafe direction ---

func test_move_sway_follows_strafe_direction() -> void:
	# The shipped gains are PLACEHOLDER 0.0 (Stream S sets them), so
	# drive the mechanism with test gains and prove the DIRECTION
	# wiring: strafe right leans the gun left (muzzle trails), strafe
	# left mirrors it.
	_vm.move_sway_roll_gain = 0.02
	_vm.move_sway_yaw_gain = 0.01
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
	_vm.move_sway_roll_gain = 0.0
	_vm.move_sway_yaw_gain = 0.0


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


# --- 3b. Fill light exists (the hand-readability hook) ---

func test_fill_light_present() -> void:
	assert_not_null(_vm._fill_light, "the viewmodel fill light is built (CAMERA_CHILD mode)")
	assert_almost_eq(_vm._fill_light.light_energy, TryHardsViewmodel.FILL_LIGHT_ENERGY, 0.001,
		"fill light energy is the placeholder constant until Stream S re-tunes it")
	assert_false(_vm._fill_light.shadow_enabled, "fill light casts no shadows (perf)")

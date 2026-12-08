extends GutTest
## TEMPORARY probe (not a regression test): prints the FPV feel
## measurements per movement state (hand fracs, bob px, sway) so the
## tuning values can be set from measured numbers. Delete after the
## numbers are recorded. Run:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gtest=res://test/test_fpv_feel_probe_tmp.gd -gexit
const STEP := 1.0 / 60.0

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
	for i in range(120):
		if _movement.is_on_floor():
			break
		await get_tree().physics_frame
	for i in range(60):
		await get_tree().physics_frame


func _drive(input: Vector2, sprint: bool, frames: int) -> void:
	_movement.move_input = input
	_movement.sprint_held = sprint
	for i in range(frames):
		await get_tree().physics_frame


func _measure(state_name: String, frames: int) -> void:
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	var grip_lo := INF
	var grip_hi := -INF
	var bob_lo := INF
	var bob_hi := -INF
	for i in range(frames):
		var fracs: Array[Vector2] = _vm.hand_screen_fracs(_camera)
		for f in fracs:
			mn = mn.min(f)
			mx = mx.max(f)
		if fracs.size() > 4:
			grip_lo = minf(grip_lo, fracs[4].y)
			grip_hi = maxf(grip_hi, fracs[4].y)
		bob_lo = minf(bob_lo, _vm._bob_offset.y)
		bob_hi = maxf(bob_hi, _vm._bob_offset.y)
		await get_tree().physics_frame
	var h: float = _camera.get_viewport().get_visible_rect().size.y
	var bob_px := (grip_hi - grip_lo) * h
	var sway: Vector3 = _vm.movement_sway()
	gut.p("[probe-fpv] %s speed=%.2f pose=%d frac x[%.3f..%.3f] y[%.3f..%.3f] bob_amp=%.4f m bob_px=%.1f sway=(%.4f, %.4f, %.4f) tac=%.2f cant=%.2f" % [
		state_name, _movement.speed, _movement.current_pose,
		mn.x, mx.x, mn.y, mx.y,
		0.5 * (bob_hi - bob_lo), bob_px,
		sway.x, sway.y, sway.z, _vm._tac_blend, _vm._cant_blend])


func test_probe_all_states() -> void:
	# WALK
	await _drive(Vector2(0.0, 0.87), false, 60)
	await _measure("walk", 60)
	# RUN
	await _drive(Vector2(0.0, 1.0), false, 60)
	await _measure("run", 60)
	# TAC SPRINT
	await _drive(Vector2(0.0, 1.0), true, 60)
	await _measure("tac_sprint", 60)
	# STRAFE RIGHT
	await _drive(Vector2(1.0, 0.0), false, 60)
	await _measure("strafe_right", 60)
	# STRAFE LEFT
	await _drive(Vector2(-1.0, 0.0), false, 60)
	await _measure("strafe_left", 60)
	# SLIDE (sprint to speed, then crouch edge)
	await _drive(Vector2(0.0, 1.0), true, 60)
	_movement.crouch_pressed = true
	await _measure("slide", 45)
	# CROUCH (hold crouch; the slide ends, the player crouches)
	_movement.move_input = Vector2.ZERO
	_movement.sprint_held = false
	_movement.crouch_held = true
	await _measure("crouch", 60)
	# PRONE (crouch held past 0.25 s while crouched)
	await _measure("prone", 60)
	# JUMP / AIRBORNE (stand up, then jump; bob must be 0)
	_movement.crouch_held = false
	_movement.move_input = Vector2(0.0, 0.87)
	_movement.jump_held = true
	await _measure("airborne", 45)
	_movement.jump_held = false
	# IDLE (snap-back: bob must return to exactly 0 at rest)
	_movement.move_input = Vector2.ZERO
	await _measure("idle_rest", 90)
	assert_true(true, "probe complete (see [probe-fpv] lines)")

extends SceneTree
## FPV feel probe — Stream A, 100x fpv-feel.
## Frame-stepped measurement of the viewmodel framing + bob + sway
## against the LIVE path (a real PlayerMovement on a floor, the
## viewmodel stepped in the tree — not a hand-driven fake).
## Measures, per movement state:
##   - hand marker screen fractions (min/max x/y over the sample)
##   - vertical bob in PIXELS at the viewport height (the gun's screen
##     Y range over a full stride, x the viewport height)
##   - movement sway (roll/yaw) during strafe
##   - tac-raise framing (hand fracs at tac blend 0 vs 1)
##   - bob while airborne (must be exactly 0)
## Run headless:
##   godot --headless --path . -s tools/fpv_feel_probe.gd
## The probe prints [probe-fpv] lines and quits 0.
const STEP := 1.0 / 60.0

var _camera: Camera3D
var _vm: TryHardsViewmodel
var _movement: PlayerMovement
var _step := 0
var _phase := 0
var _phase_step := 0
var _sample_mn := Vector2(INF, INF)
var _sample_mx := Vector2(-INF, -INF)
var _bob_lo := INF
var _bob_hi := -INF
var _grip_y_lo := INF
var _grip_y_hi := -INF
var _results := {}


func _init() -> void:
	_camera = Camera3D.new()
	_camera.fov = 80.0
	root.add_child(_camera)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	floor_shape.shape = box
	floor_shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)
	_movement = PlayerMovement.new()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	_movement.add_child(shape)
	_movement.global_position = Vector3(0.0, 1.2, 0.0)
	root.add_child(_movement)
	_vm = TryHardsViewmodel.new()
	_camera.add_child(_vm)
	_vm.setup(null, _movement, FeelPreset.new(), _camera)
	_movement.viewmodel = _vm
	# Deterministic manual stepping: the tree must not also step them.
	_movement.process_mode = Node.PROCESS_MODE_DISABLED
	_vm.process_mode = Node.PROCESS_MODE_DISABLED
	if _vm._arms != null:
		_vm._arms.process_mode = Node.PROCESS_MODE_DISABLED
	# The camera needs a valid viewport size for unproject_position.
	root.size = Vector2i(1280, 720)


func _viewport_h() -> float:
	return float(_camera.get_viewport().get_visible_rect().size.y)


func _step_once() -> void:
	_movement._physics_process(STEP)
	_vm._process(STEP)
	_vm.advance_arms(STEP)


func _reset_sample() -> void:
	_sample_mn = Vector2(INF, INF)
	_sample_mx = Vector2(-INF, -INF)
	_bob_lo = INF
	_bob_hi = -INF
	_grip_y_lo = INF
	_grip_y_hi = -INF


func _sample() -> void:
	var fracs: Array[Vector2] = _vm.hand_screen_fracs(_camera)
	for f in fracs:
		_sample_mn = _sample_mn.min(f)
		_sample_mx = _sample_mx.max(f)
	# The grip marker (index 4: R hand, R palm, L hand, L palm, grip,
	# foregrip) rides the gun root, so its screen-Y range over a full
	# stride IS the visible bob in pixels.
	if fracs.size() > 4:
		_grip_y_lo = minf(_grip_y_lo, fracs[4].y)
		_grip_y_hi = maxf(_grip_y_hi, fracs[4].y)
	_bob_lo = minf(_bob_lo, _vm._bob_offset.y)
	_bob_hi = maxf(_bob_hi, _vm._bob_offset.y)


func _finish_state(name: String) -> void:
	var h := _viewport_h()
	# Visible bob in px: the grip marker's screen-Y range over the
	# sample (the grip rides the gun root, so this is the gun's
	# vertical travel on screen). _bob_offset is reported in metres
	# for the amplitude check.
	var bob_px := (_grip_y_hi - _grip_y_lo) * h
	_results[name] = {
		"frac_min": _sample_mn, "frac_max": _sample_mx,
		"bob_amp_m": 0.5 * (_bob_hi - _bob_lo),
		"bob_px": bob_px,
		"sway": _vm.movement_sway(),
		"tac_blend": _vm._tac_blend,
		"cant_blend": _vm._cant_blend,
		"speed": _movement.speed,
		"pose": _movement.current_pose,
	}
	print("[probe-fpv] %s speed=%.2f pose=%d frac x[%.3f..%.3f] y[%.3f..%.3f] bob_amp=%.4f m bob_px=%.1f sway=(%.4f, %.4f, %.4f) tac=%.2f cant=%.2f" % [
		name, _movement.speed, _movement.current_pose,
		_sample_mn.x, _sample_mx.x, _sample_mn.y, _sample_mx.y,
		0.5 * (_bob_hi - _bob_lo), bob_px,
		_vm.movement_sway().x, _vm.movement_sway().y, _vm.movement_sway().z,
		_vm._tac_blend, _vm._cant_blend])


func _set_drive(input: Vector2, sprint: bool, crouch_held: bool, jump_held: bool) -> void:
	_movement.move_input = input
	_movement.sprint_held = sprint
	_movement.crouch_held = crouch_held
	_movement.jump_held = jump_held


func _process(_delta: float) -> bool:
	_step += 1
	# Phase 0: land on the floor + let the spawn draw finish.
	if _phase == 0:
		_step_once()
		if _movement.is_on_floor() and _step > 90:
			_phase = 1
			_phase_step = 0
			_set_drive(Vector2(0.0, 0.87), false, false, false)
			_reset_sample()
		return false
	_phase_step += 1
	_step_once()
	match _phase:
		1: # WALK — drive 60 frames, sample the last 60
			if _phase_step == 60:
				_reset_sample()
			if _phase_step >= 120:
				_sample()
				_finish_state("walk")
				_phase = 2
				_phase_step = 0
				_set_drive(Vector2(0.0, 1.0), false, false, false)
				_reset_sample()
			elif _phase_step > 60:
				_sample()
		2: # RUN
			if _phase_step == 60:
				_reset_sample()
			if _phase_step >= 120:
				_finish_state("run")
				_phase = 3
				_phase_step = 0
				_set_drive(Vector2(0.0, 1.0), true, false, false)
				_reset_sample()
			elif _phase_step > 60:
				_sample()
		3: # TAC SPRINT (drive 60, sample 60; tac pool is 3 s)
			if _phase_step == 60:
				_reset_sample()
			if _phase_step >= 120:
				_finish_state("tac_sprint")
				_phase = 4
				_phase_step = 0
				_set_drive(Vector2(1.0, 0.0), false, false, false)
				_reset_sample()
			elif _phase_step > 60:
				_sample()
		4: # STRAFE RIGHT
			if _phase_step == 60:
				_reset_sample()
			if _phase_step >= 120:
				_finish_state("strafe_right")
				_phase = 5
				_phase_step = 0
				_set_drive(Vector2(-1.0, 0.0), false, false, false)
				_reset_sample()
			elif _phase_step > 60:
				_sample()
		5: # STRAFE LEFT
			if _phase_step == 60:
				_reset_sample()
			if _phase_step >= 120:
				_finish_state("strafe_left")
				_phase = 6
				_phase_step = 0
				# Sprint up to speed, then slide (crouch edge).
				_set_drive(Vector2(0.0, 1.0), true, false, false)
				_reset_sample()
			elif _phase_step > 60:
				_sample()
		6: # SLIDE — sprint 60 frames, then crouch edge, sample the slide
			if _phase_step == 60:
				_movement.crouch_pressed = true
			if _phase_step == 65:
				_reset_sample()
			if _phase_step >= 110:
				_finish_state("slide")
				_phase = 7
				_phase_step = 0
				_set_drive(Vector2.ZERO, false, true, false)
				_reset_sample()
			elif _phase_step > 65:
				_sample()
		7: # CROUCH (hold crouch; the slide ends, the player crouches)
			if _phase_step == 60:
				_reset_sample()
			if _phase_step >= 120:
				_finish_state("crouch")
				_phase = 8
				_phase_step = 0
				# Hold crouch 0.25 s more to drop to prone.
				_set_drive(Vector2.ZERO, false, true, false)
				_reset_sample()
			elif _phase_step > 60:
				_sample()
		8: # PRONE (crouch held past 0.25 s while crouched)
			if _phase_step == 45:
				_reset_sample()
			if _phase_step >= 105:
				_finish_state("prone")
				_phase = 9
				_phase_step = 0
				# Stand up, then jump (bob must be 0 while airborne).
				_set_drive(Vector2(0.0, 0.87), false, false, true)
				_reset_sample()
			elif _phase_step > 45:
				_sample()
		9: # JUMP / AIRBORNE — sample while off the floor
			if not _movement.is_on_floor():
				_sample()
			if _phase_step >= 60:
				_finish_state("airborne")
				_phase = 10
				_phase_step = 0
				_set_drive(Vector2.ZERO, false, false, false)
				_reset_sample()
			elif _phase_step > 30:
				_sample()
		10: # IDLE (snap-back: bob must return to exactly 0 at rest)
			if _phase_step >= 90:
				_finish_state("idle_rest")
				_print_summary()
				quit(0)
			_sample()
	return false


func _print_summary() -> void:
	print("[probe-fpv] --- SUMMARY (viewport h=%.0f px) ---" % _viewport_h())
	for k in _results:
		var r: Dictionary = _results[k]
		print("[probe-fpv] %-12s frac x[%.3f..%.3f] y[%.3f..%.3f] bob_amp=%.4f m bob_px=%.1f" % [
			k, r["frac_min"].x, r["frac_max"].x, r["frac_min"].y, r["frac_max"].y, r["bob_amp_m"], r["bob_px"]])

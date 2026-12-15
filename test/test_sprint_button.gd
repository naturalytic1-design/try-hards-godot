## Dedicated SPRINT button (Patrick 2026-12-15): tap-toggle sprint in
## stick direction without full deflection; stick edge still
## sprints, past edge still tac; button alone never moves you;
## button is in the customizable HUD layout like every other.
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

func _step_n(m: PlayerMovement, n: int, move: Vector2, buttons: int = 0) -> void:
	for i in range(n):
		m.enqueue_input(InputFrame.new(0, move, Vector2.ZERO, buttons, 0))
		m._physics_process(DT)

func test_button_hold_sprints_without_full_stick() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 120, Vector2(0.0, 0.4), InputFrame.Btn.SPRINT_BTN)
	assert_eq(m.state, PlayerMovement.State.SPRINT, "button hold = SPRINT state")
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3,
		"button sprint reaches 5.5, not tac 7.0 (%.2f)" % m.speed)
	assert_almost_eq(m.stamina, 1.0, 0.01, "plain sprint drains no tac stamina")

func test_half_stick_without_button_walks() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 120, Vector2(0.0, 0.4))
	assert_eq(m.state, PlayerMovement.State.WALK, "half stick alone walks")
	assert_lt(m.speed, GameConfig.RUN_SPEED - 1.0, "walk speed (%.2f)" % m.speed)

func test_button_alone_never_moves_you() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 60, Vector2.ZERO, InputFrame.Btn.SPRINT_BTN)
	assert_lt(m.speed, 0.1, "no stick direction = no movement (%.2f)" % m.speed)

func test_stick_past_edge_still_tac() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 120, Vector2(0.0, 1.16), InputFrame.Btn.SPRINT)
	assert_eq(m.state, PlayerMovement.State.TAC_SPRINT, "past edge still tac")
	assert_gt(m.speed, GameConfig.RUN_SPEED + 0.5, "tac speed kept (%.2f)" % m.speed)

func test_button_sprints_any_direction() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 120, Vector2(-0.4, 0.0), InputFrame.Btn.SPRINT_BTN)
	assert_eq(m.state, PlayerMovement.State.SPRINT, "strafe sprint via button")
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED * GameConfig.OMNI_STRAFE_MULT, 0.3,
		"strafe sprint speed (%.2f)" % m.speed)

func test_sprint_button_in_customizable_layout() -> void:
	assert_true(FeelHudLayout.is_known("SPRINT"), "SPRINT is a known layout button")
	var layout := FeelHudLayout.new()
	assert_eq(layout.button_rect("SPRINT")["pos"], Vector2(330.0, 80.0))
	assert_true(layout.move_button("SPRINT", Vector2(100.0, 200.0)), "movable")
	assert_true(layout.resize_button("SPRINT", 1.5), "resizable")
	var back := FeelHudLayout.from_dict(layout.to_dict())
	assert_eq(back.button_rect("SPRINT")["pos"], Vector2(100.0, 200.0),
		"layout round-trips through settings dict")
	var ui := TouchUI.new()
	add_child_autofree(ui)
	var btn: Button = ui._hud_buttons.get("SPRINT")
	assert_not_null(btn, "HUD builds the SPRINT button")
	assert_not_null(btn.icon, "SPRINT carries its icon")
	assert_false(ui._hud_buttons.has("SLIDE"), "no dedicated slide button")
	btn.button_down.emit()
	assert_true(ui._sprint_toggled, "tap once = sprint on")
	btn.button_up.emit()
	assert_true(ui._sprint_toggled, "lifting thumb keeps sprint on (toggle)")
	btn.button_down.emit()
	assert_false(ui._sprint_toggled, "tap again = sprint off")

func test_crouch_tap_while_running_slides() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 120, Vector2(0.0, 1.0))
	assert_gt(m.speed, GameConfig.SLIDE_MIN_SPEED, "setup sprinting")
	# Crouch button press (held bit rising, no SLIDE edge) slides.
	m.enqueue_input(InputFrame.new(0, Vector2(0.0, 1.0), Vector2.ZERO,
		InputFrame.Btn.CROUCH, 0))
	m._physics_process(DT)
	assert_eq(m.state, PlayerMovement.State.SLIDE, "crouch while running = slide")

func test_triple_tap_jump_dives() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 120, Vector2(0.0, 1.0))
	# First tap jumps.
	m.enqueue_input(InputFrame.new(0, Vector2(0.0, 1.0), Vector2.ZERO,
		InputFrame.Btn.JUMP, InputFrame.Btn.JUMP))
	m._physics_process(DT)
	_step_n(m, 6, Vector2(0.0, 1.0))
	assert_eq(m.state, PlayerMovement.State.AIR, "airborne after jump")
	# Second tap alone does NOT dive.
	m.enqueue_input(InputFrame.new(0, Vector2(1.0, 0.0), Vector2.ZERO,
		InputFrame.Btn.JUMP, InputFrame.Btn.JUMP))
	m._physics_process(DT)
	assert_false(m._diving, "double-tap does not dive")
	_step_n(m, 4, Vector2(1.0, 0.0))
	# Third tap inside the window dives in the stick direction.
	m.enqueue_input(InputFrame.new(0, Vector2(1.0, 0.0), Vector2.ZERO,
		InputFrame.Btn.JUMP, InputFrame.Btn.JUMP))
	m._physics_process(DT)
	assert_true(m._diving, "triple-tap jump = dive")
	assert_gt(m.velocity.x, 1.0, "dive follows stick direction (+x)")

func test_mantle_onto_neon_container() -> void:
	# Neon container blocks top at y=2.0 (BlockC_E centre
	# (5.93, 1.0, 2.69), size 6.72x2.0x2.06, south face z=3.72).
	# Mantle max was 1.4 m, so containers were unclimbable.
	var arena := ArenaNeon.build_arena(self)
	var m := _make_movement()
	m.global_position = Vector3(5.93, 0.0, 4.35)
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Jump press while pushing forward at the container face.
	m.enqueue_input(InputFrame.new(0, Vector2(0.0, 1.0), Vector2.ZERO,
		InputFrame.Btn.JUMP, InputFrame.Btn.JUMP))
	m._physics_process(DT)
	assert_eq(m.state, PlayerMovement.State.MANTLE,
		"jump at container starts mantle (state %s)" % m.state)
	_step_n(m, 58, Vector2(0.0, 1.0)) # climb 0.9 s, stop before walking off
	assert_almost_eq(m.global_position.y, 2.0, 0.15,
		"standing on container top (y=%.2f)" % m.global_position.y)
	assert_lt(m.global_position.z, 3.72, "over the face onto the top")

func test_auto_mantle_running_into_container() -> void:
	# No jump press: sprinting into the container face auto-climbs.
	var arena := ArenaNeon.build_arena(self)
	var m := _make_movement()
	m.global_position = Vector3(18.15, 0.0, 0.5) # south of BlockE_NE (face z=-1.43, no cap above)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var saw_mantle := false
	for i in range(240):
		m.enqueue_input(InputFrame.new(0, Vector2(0.0, 1.0), Vector2.ZERO, 0, 0))
		m._physics_process(DT)
		if m.state == PlayerMovement.State.MANTLE:
			saw_mantle = true
		if saw_mantle and m.global_position.y > 1.9:
			break
	assert_true(saw_mantle, "running into container auto-mantles")
	assert_gt(m.global_position.y, 1.9, "ends on container top (y=%.2f)" % m.global_position.y)

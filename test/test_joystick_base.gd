## Custom joystick regression tests (Patrick 2026-12-15: external
## joystick was sick, old one back). Our follow-thumb stick: centre
## = exact thumb landing point, base recentres under the thumb in
## the left half, drag direction = move direction, deadzone 0.14,
## sprint at edge, past-edge tac. These tests drive the real
## AimArea gui_input path with viewport-space touch events, exactly
## as Godot delivers them, and check direction sign, base-under-
## thumb, release zeroing, and HUD-layout move/resize of the home.
## Run headless:
##   godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://test/test_joystick_base.gd -gexit
extends GutTest

func _make_touch() -> TouchUI:
	var touch := TouchUI.new()
	add_child_autofree(touch)
	return touch

func _press_and_drag(touch: TouchUI, dir: Vector2) -> Vector2:
	var base: Control = touch._stick_base
	var vp: Vector2 = touch.get_viewport().get_visible_rect().size
	var start_vp: Vector2 = Vector2(vp.x * 0.25, vp.y * 0.7)
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.pressed = true
	press.position = start_vp
	touch._on_aim_gui_input(press)
	assert_eq(touch._stick_touch, 0, "left-half press claims the stick")
	assert_eq(touch._stick, Vector2.ZERO,
		"no phantom offset: stick is zero until the thumb drags")
	var centre_after: Vector2 = base.get_global_rect().get_center()
	assert_lt(centre_after.distance_to(start_vp), 2.0,
		"base appears under the thumb, nowhere else")
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = start_vp + dir * touch._stick_radius_px * 0.6
	touch._on_aim_gui_input(drag)
	var stick: Vector2 = touch._stick
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.pressed = false
	release.position = drag.position
	touch._on_aim_gui_input(release)
	assert_eq(touch._stick, Vector2.ZERO, "releasing the thumb zeroes the stick")
	assert_eq(touch._stick_touch, -1, "release frees the touch index")
	return stick

func test_drag_up_moves_forward() -> void:
	var stick: Vector2 = _press_and_drag(_make_touch(), Vector2(0.0, -1.0))
	assert_gt(stick.y, 0.3, "dragging up moves forward (stick.y %.2f)" % stick.y)
	assert_lt(absf(stick.x), 0.15)

func test_drag_down_moves_backward() -> void:
	var stick: Vector2 = _press_and_drag(_make_touch(), Vector2(0.0, 1.0))
	assert_lt(stick.y, -0.3, "dragging down moves backward (stick.y %.2f)" % stick.y)
	assert_lt(absf(stick.x), 0.15)

func test_drag_left_strafes_left() -> void:
	var stick: Vector2 = _press_and_drag(_make_touch(), Vector2(-1.0, 0.0))
	assert_lt(stick.x, -0.3, "dragging left strafes left (stick.x %.2f)" % stick.x)
	assert_lt(absf(stick.y), 0.15)

func test_drag_right_strafes_right() -> void:
	var stick: Vector2 = _press_and_drag(_make_touch(), Vector2(1.0, 0.0))
	assert_gt(stick.x, 0.3, "dragging right strafes right (stick.x %.2f)" % stick.x)
	assert_lt(absf(stick.y), 0.15)

func test_past_edge_is_tac_and_half_push_is_not_sprint() -> void:
	var touch := _make_touch()
	var vp: Vector2 = touch.get_viewport().get_visible_rect().size
	var start := Vector2(vp.x * 0.25, vp.y * 0.7)
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.pressed = true
	press.position = start
	touch._on_aim_gui_input(press)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = start + Vector2(0.0, -0.5) * touch._stick_radius_px
	touch._on_aim_gui_input(drag)
	assert_gt(touch._stick.y, 0.3)
	assert_lt(touch._stick.length(), GameConfig.STICK_SPRINT_THRESHOLD,
		"half push does not sprint")
	drag.position = start + Vector2(0.0, -1.3) * touch._stick_radius_px
	touch._on_aim_gui_input(drag)
	assert_gt(touch._stick.y, TouchUI.STICK_TAC,
		"past-edge push up = forward past tac edge")

func test_hud_layout_moves_and_resizes_joystick() -> void:
	var touch := _make_touch()
	assert_true(touch.move_hud_button("JOYSTICK", Vector2(-600.0, 300.0)))
	assert_true(touch.resize_hud_button("JOYSTICK", 1.5))
	var rect: Dictionary = touch.hud_layout.button_rect("JOYSTICK")
	assert_eq(rect["pos"], Vector2(-600.0, 300.0))
	var centre: Vector2 = touch._stick_base.get_global_rect().get_center()
	assert_lt(centre.distance_to(touch._to_screen(Vector2(-600.0, 300.0))), 2.0,
		"joystick home follows HUD layout position")
	assert_almost_eq(touch._stick_base.size.x, 280.0 * 1.5 * touch._scale, 1.0,
		"joystick base resizes with HUD layout")
	assert_almost_eq(touch._stick_radius_px,
		TouchUI.JOYSTICK_RADIUS * touch._scale * 1.5, 1.0,
		"knob travel scales with the resized stick")
	var back := FeelHudLayout.from_dict(touch.hud_layout.to_dict())
	assert_eq(back.button_rect("JOYSTICK")["pos"], Vector2(-600.0, 300.0))

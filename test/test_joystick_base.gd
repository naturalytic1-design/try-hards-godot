## External joystick regression tests (Patrick 2026-12-13: source an
## external analog). The stick is MarcoFazioRandom's
## Virtual-Joystick-Godot addon (MIT) in DYNAMIC mode over the left
## half; TouchUI polls its output and converts through stick_vector().
## These tests drive the addon's real _input path with viewport-space
## touch events, exactly as Godot delivers them, and check the stick
## vector TouchUI derives — direction sign, base-under-thumb, release
## zeroing, and HUD-layout move/resize of the joystick home.
## Run headless:
##   godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://test/test_joystick_base.gd -gexit
extends GutTest

const DRAG_REF_PX := 60.0

func _make_touch() -> TouchUI:
	var touch := TouchUI.new()
	add_child_autofree(touch)
	return touch

func _press_and_drag(touch: TouchUI, dir: Vector2) -> Vector2:
	var base: Control = touch._stick_base
	var s: float = touch._scale
	# Press inside the left-half joystick area (headless viewport is
	# square, so the layout home can sit off-screen there).
	var vp: Vector2 = touch.get_viewport().get_visible_rect().size
	var start_vp: Vector2 = Vector2(vp.x * 0.25, vp.y * 0.7)
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.pressed = true
	press.position = start_vp
	touch._joystick._input(press)
	var centre_after: Vector2 = base.get_global_rect().get_center()
	assert_lt(centre_after.distance_to(start_vp), 2.0,
		"dynamic base appears under the thumb, nowhere else")
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = start_vp + dir * (30.0 + DRAG_REF_PX) * s
	touch._joystick._input(drag)
	touch._poll_joystick()
	var stick: Vector2 = touch._stick
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.pressed = false
	release.position = drag.position
	touch._joystick._input(release)
	touch._poll_joystick()
	assert_eq(touch._stick, Vector2.ZERO, "releasing the thumb zeroes the stick")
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

func test_output_conversion_sign_and_tac() -> void:
	# Addon output is screen space (y down): up = (0,-1) at full push.
	assert_gt(TouchUI.joystick_output_to_stick(Vector2(0.0, -1.0)).y, 1.15,
		"full push up = forward past tac edge")
	assert_gt(TouchUI.joystick_output_to_stick(Vector2(1.0, 0.0)).x, 1.15)
	assert_eq(TouchUI.joystick_output_to_stick(Vector2.ZERO), Vector2.ZERO)
	var half := TouchUI.joystick_output_to_stick(Vector2(0.0, -0.5))
	assert_gt(half.y, 0.3)
	assert_lt(half.length(), GameConfig.STICK_SPRINT_THRESHOLD,
		"half push does not sprint")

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
	var back := FeelHudLayout.from_dict(touch.hud_layout.to_dict())
	assert_eq(back.button_rect("JOYSTICK")["pos"], Vector2(-600.0, 300.0))

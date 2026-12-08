## Joystick-on-base regression tests (BUILD 13).
## The stick base's gui_input positions are LOCAL to the base control;
## _begin_stick/_update_stick work in VIEWPORT space. A thumb landing
## ON the visible base used to be fed its local position raw, so the
## base recentred to a clamped corner and every drag computed the stick
## vector from the wrong origin — the stick did not follow the drag
## direction (Patrick, BUILD 12 playtest). Drags through the AimArea
## (viewport space) were correct, which is why only the on-base path
## is tested here; the AimArea path is covered by
## test_logic.test_left_half_touch_routes_to_stick.
## Run headless:
##   godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://test/test_joystick_base.gd -gexit
extends GutTest

# 60 px in REFERENCE space: above the 0.12 deadzone (18 px), below tac
# sprint (1.15 * 150 = 172 px), so the stick reads ~0.4 in the drag
# direction. Scaled by touch._scale at drag time — the stick radius is
# _scale * JOYSTICK_RADIUS screen px, so an unscaled 60 screen px
# would read only 0.225 on a tall viewport.
const DRAG_REF_PX := 60.0

func _make_touch() -> TouchUI:
	var touch := TouchUI.new()
	add_child_autofree(touch)
	return touch

# Simulates a real event stream: press ON the base (30 ref px behind
# the drag direction, so the drag crosses the base centre), then drag
# the thumb `dir` (a unit screen vector) across it. Every event
# position is expressed in the base's CURRENT local space, the way
# Godot delivers gui_input — the test converts from screen space with
# the base's live global rect, exactly like the engine does.
# Returns the stick vector after the drag.
func _press_and_drag_on_base(touch: TouchUI, dir: Vector2) -> Vector2:
	var base: Control = touch._stick_base
	var centre0: Vector2 = base.get_global_rect().get_center()
	var s: float = touch._scale
	# Press 30 ref px behind the drag direction (up-left of centre for
	# an up drag, and so on): the thumb starts off-centre, so a raw
	# local-position bug cannot cancel itself out the way a
	# dead-centre press does.
	var start_vp: Vector2 = centre0 + dir * (-30.0) * s
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.pressed = true
	press.position = start_vp - base.get_global_rect().position
	touch._on_stick_gui_input(press)
	assert_eq(touch._stick_touch, 0, "pressing the base grabs the stick")
	# Follow-thumb recentring puts the base CENTRE under the thumb —
	# it must not jump anywhere else. The old bug fed the base-local
	# press position in as viewport space and recentred to a clamped
	# corner (~1500 px away), which is what made the player veer
	# (BUILD 12 Stream C).
	var centre_after: Vector2 = base.get_global_rect().get_center()
	assert_lt(centre_after.distance_to(start_vp), 2.0, "the base recentres under the thumb, nowhere else")
	# Drag the thumb across the centre to 60 ref px past it in `dir`;
	# the event position is in the base's current local space.
	var end_vp: Vector2 = centre0 + dir * DRAG_REF_PX * s
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = end_vp - base.get_global_rect().position
	touch._on_stick_gui_input(drag)
	var stick: Vector2 = touch._stick
	# Release: the stick returns to zero and frees the touch.
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.pressed = false
	release.position = drag.position
	touch._on_stick_gui_input(release)
	assert_eq(touch._stick_touch, -1, "releasing the thumb frees the stick")
	assert_eq(touch._stick, Vector2.ZERO, "releasing the thumb zeroes the stick")
	return stick

func test_drag_up_on_base_moves_forward() -> void:
	var stick: Vector2 = _press_and_drag_on_base(_make_touch(), Vector2(0.0, -1.0))
	assert_gt(stick.y, 0.3, "dragging up on the base moves forward (stick.y %.2f)" % stick.y)
	assert_lt(absf(stick.x), 0.15, "dragging up on the base does not strafe (stick.x %.2f)" % stick.x)

func test_drag_down_on_base_moves_backward() -> void:
	var stick: Vector2 = _press_and_drag_on_base(_make_touch(), Vector2(0.0, 1.0))
	assert_lt(stick.y, -0.3, "dragging down on the base moves backward (stick.y %.2f)" % stick.y)
	assert_lt(absf(stick.x), 0.15, "dragging down on the base does not strafe (stick.x %.2f)" % stick.x)

func test_drag_left_on_base_strafes_left() -> void:
	var stick: Vector2 = _press_and_drag_on_base(_make_touch(), Vector2(-1.0, 0.0))
	assert_lt(stick.x, -0.3, "dragging left on the base strafes left (stick.x %.2f)" % stick.x)
	assert_lt(absf(stick.y), 0.15, "dragging left on the base does not move forward/back (stick.y %.2f)" % stick.y)

func test_drag_right_on_base_strafes_right() -> void:
	var stick: Vector2 = _press_and_drag_on_base(_make_touch(), Vector2(1.0, 0.0))
	assert_gt(stick.x, 0.3, "dragging right on the base strafes right (stick.x %.2f)" % stick.x)
	assert_lt(absf(stick.y), 0.15, "dragging right on the base does not move forward/back (stick.y %.2f)" % stick.y)

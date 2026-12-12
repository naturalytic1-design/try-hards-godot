## Patrick playtest 2026-12-12: "analog uncontrollable, go right it
## goes left or up". Direction mapping must be exact: thumb right =
## move right (+x), thumb up (screen -y) = forward (+y), deadzone
## silent, speed ramps smoothly, tac only past the edge.
extends GutTest

func test_right_is_right() -> void:
	var v := TouchUI.stick_vector(Vector2(1.0, 0.0))
	assert_almost_eq(v.x, 1.0, 0.001)
	assert_almost_eq(v.y, 0.0, 0.001)

func test_left_is_left() -> void:
	var v := TouchUI.stick_vector(Vector2(-1.0, 0.0))
	assert_almost_eq(v.x, -1.0, 0.001)

func test_up_is_forward() -> void:
	var v := TouchUI.stick_vector(Vector2(0.0, -1.0))
	assert_almost_eq(v.y, 1.0, 0.001)

func test_down_is_back() -> void:
	var v := TouchUI.stick_vector(Vector2(0.0, 1.0))
	assert_almost_eq(v.y, -1.0, 0.001)

func test_diagonal_direction_exact() -> void:
	var v := TouchUI.stick_vector(Vector2(0.5, -0.5))
	assert_almost_eq(v.x, v.y, 0.001, "45deg thumb = 45deg move")
	assert_gt(v.x, 0.0)

func test_deadzone_silent() -> void:
	assert_eq(TouchUI.stick_vector(Vector2(0.1, 0.05)), Vector2.ZERO)

func test_speed_ramps_monotonic() -> void:
	var a := TouchUI.stick_vector(Vector2(0.3, 0.0)).length()
	var b := TouchUI.stick_vector(Vector2(0.6, 0.0)).length()
	var c := TouchUI.stick_vector(Vector2(1.0, 0.0)).length()
	assert_lt(a, b)
	assert_lt(b, c)
	assert_almost_eq(c, 1.0, 0.001)

func test_tac_only_past_edge() -> void:
	assert_lte(TouchUI.stick_vector(Vector2(1.0, 0.0)).length(), 1.0)
	assert_gt(TouchUI.stick_vector(Vector2(1.2, 0.0)).length(), 1.15)

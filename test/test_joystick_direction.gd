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

func test_diagonal_never_faster_than_straight() -> void:
	# Diagonal thumb past the edge but short of tac: clamped to 1.0,
	# same top speed as straight full deflection.
	var v := TouchUI.stick_vector(Vector2(0.78, -0.78))
	assert_almost_eq(v.length(), 1.0, 0.001)
	assert_almost_eq(v.x, v.y, 0.001)

func test_deadzone_remap_endpoints() -> void:
	assert_almost_eq(TouchUI.stick_vector(Vector2(0.14, 0.0)).length(), 0.0, 0.001)
	# Response curve (STICK_RESPONSE_EXP 1.15): half travel is
	# finer than linear, endpoints unchanged.
	assert_almost_eq(TouchUI.stick_vector(Vector2(0.57, 0.0)).length(),
		pow(0.5, TouchUI.STICK_RESPONSE_EXP), 0.01)
	assert_almost_eq(TouchUI.stick_vector(Vector2(1.0, 0.0)).length(), 1.0, 0.001)

func test_sprint_threshold_at_near_full_stick() -> void:
	assert_almost_eq(GameConfig.STICK_SPRINT_THRESHOLD, 0.88, 0.001)
	# Full deflection clears it; half stick does not.
	assert_gte(TouchUI.stick_vector(Vector2(0.0, -1.0)).length(), GameConfig.STICK_SPRINT_THRESHOLD)
	assert_lt(TouchUI.stick_vector(Vector2(0.0, -0.5)).length(), GameConfig.STICK_SPRINT_THRESHOLD)

func test_stick_up_is_forward_minus_z() -> void:
	# Sign proof: stick up -> move.y +1 -> wish direction -Z (Godot
	# forward), NOT +Z. Stick right -> +X. Stick down -> +Z (back).
	var up := PlayerMovement.wish_direction(Basis.IDENTITY, TouchUI.stick_vector(Vector2(0.0, -1.0)))
	assert_almost_eq(up.z, -1.0, 0.001)
	assert_almost_eq(up.x, 0.0, 0.001)
	var right := PlayerMovement.wish_direction(Basis.IDENTITY, TouchUI.stick_vector(Vector2(1.0, 0.0)))
	assert_almost_eq(right.x, 1.0, 0.001)
	assert_almost_eq(right.z, 0.0, 0.001)
	var down := PlayerMovement.wish_direction(Basis.IDENTITY, TouchUI.stick_vector(Vector2(0.0, 1.0)))
	assert_almost_eq(down.z, 1.0, 0.001)

func test_wish_direction_follows_yaw() -> void:
	# Yawed +90 deg about Y, forward (-Z local) points along -X world.
	var basis := Basis(Vector3.UP, PI / 2.0)
	var fwd := PlayerMovement.wish_direction(basis, Vector2(0.0, 1.0))
	assert_almost_eq(fwd.x, -1.0, 0.001)
	assert_almost_eq(fwd.z, 0.0, 0.001)

## Corner slice + Intelligent Movement assists (Patrick 2026-12-19).
extends GutTest

func test_settings_defaults_and_roundtrip() -> void:
	var s := TryHardsSettings.new()
	assert_false(s.sprint_assist, "sprint assist default off (Patrick rule)")
	assert_false(s.mantle_assist, "mantle assist default off (jump+forward)")
	assert_true(s.crouch_assist, "crouch assist default on (old behaviour)")
	assert_true(s.corner_slice, "corner slice default on")
	s.sprint_assist = true
	s.mantle_assist = true
	s.crouch_assist = false
	s.corner_slice = false
	var path := "user://test_corner_assists.cfg"
	s.save(path)
	var loaded := TryHardsSettings.load_settings(path)
	assert_true(loaded.sprint_assist)
	assert_true(loaded.mantle_assist)
	assert_false(loaded.crouch_assist)
	assert_false(loaded.corner_slice)

func _controller() -> ViewmodelController:
	var c := ViewmodelController.new()
	add_child_autofree(c)
	c.hip_rotation_deg = Vector3(3.5, 5.0, -4.0)
	c.ads_rotation_deg = Vector3.ZERO
	c.corner_wall_override = 1.0 # touching a corner
	return c

func test_corner_slice_slow_strafe_yaws_capped() -> void:
	var c := _controller()
	# Slow strafe right (move 0.3 => body_speed proxy 1.65 m/s):
	# inverse-speed scale ~0.75, yaw = -0.3*7*0.75 ~ -1.6deg.
	for i in 180:
		c.update_viewmodel(1.0 / 60.0, Vector2.ZERO,
			Vector2(0.3, 0.0), false, true)
	assert_true(c.corner_slice_deg < -1.0,
		"slow corner strafe yaws gun, got %f" % c.corner_slice_deg)
	assert_true(absf(c.corner_slice_deg) <= 7.0, "capped 7deg")
	# No wall => no slice.
	c.corner_wall_override = 0.0
	for i in 180:
		c.update_viewmodel(1.0 / 60.0, Vector2.ZERO,
			Vector2(0.3, 0.0), false, true)
	assert_almost_eq(c.corner_slice_deg, 0.0, 0.05, "no wall, no slice")

func test_corner_slice_ads_zero_and_toggle_off() -> void:
	var c := _controller()
	for i in 180:
		c.update_viewmodel(1.0 / 60.0, Vector2.ZERO,
			Vector2(0.3, 0.0), false, true)
	assert_true(absf(c.corner_slice_deg) > 1.0, "slice engaged at hip")
	for i in 240:
		c.update_viewmodel(1.0 / 60.0, Vector2.ZERO,
			Vector2(0.3, 0.0), true, true)
	assert_almost_eq(c.corner_slice_deg, 0.0, 0.05, "ADS zero slice")
	c.corner_slice_enabled = false
	for i in 180:
		c.update_viewmodel(1.0 / 60.0, Vector2.ZERO,
			Vector2(0.3, 0.0), false, true)
	assert_almost_eq(c.corner_slice_deg, 0.0, 0.05, "toggle off, no slice")

## Phase 3 sens tests (Patrick 2026-12-20): accel curves
## Fixed(default)/Speed/Distance on look + gyro, gyro deadzone +
## calibration, ADS FOV sync, 3 profile slots + share code
## export/import validation. Defaults preserve old behaviour.
extends GutTest

func test_defaults_preserve_current_behaviour() -> void:
	var s := TryHardsSettings.new()
	assert_eq(s.accel_curve, TryHardsSettings.ACCEL_FIXED)
	assert_almost_eq(s.gyro_deadzone, FeelGyroAim.DEADZONE_RAD_S, 0.0001)
	assert_eq(s.gyro_calibration, Vector3.ZERO)
	assert_false(s.ads_fov_sync, "ADS FOV fixed 55 as before")
	assert_false(s.slot_occupied(0))
	# Fixed curve is exactly 1.0 at any speed/distance/strength.
	for curve_strength in [0.0, 1.0, 2.0]:
		assert_almost_eq(FeelSensitivity.curve_multiplier(
			TryHardsSettings.ACCEL_FIXED, 5.0, 1.5, curve_strength), 1.0, 0.0001)
	# Strength 0 collapses Speed/Distance to fixed too.
	assert_almost_eq(FeelSensitivity.curve_multiplier(
		TryHardsSettings.ACCEL_SPEED, 5.0, 0.0, 0.0), 1.0, 0.0001)
	assert_almost_eq(FeelSensitivity.curve_multiplier(
		TryHardsSettings.ACCEL_DISTANCE, 0.0, 1.5, 0.0), 1.0, 0.0001)

func test_speed_curve_slow_fine_fast_hot() -> void:
	var slow := FeelSensitivity.curve_multiplier(TryHardsSettings.ACCEL_SPEED, 0.25, 0.0, 1.0)
	var neutral := FeelSensitivity.curve_multiplier(TryHardsSettings.ACCEL_SPEED, 1.0, 0.0, 1.0)
	var fast := FeelSensitivity.curve_multiplier(TryHardsSettings.ACCEL_SPEED, 4.0, 0.0, 1.0)
	assert_lt(slow, 1.0, "slow thumb = finer")
	assert_almost_eq(neutral, 1.0, 0.001, "reference speed = neutral")
	assert_gt(fast, 1.3, "fast flick = hotter")
	assert_lte(FeelSensitivity.curve_multiplier(TryHardsSettings.ACCEL_SPEED, 100.0, 0.0, 2.0), 2.2)

func test_distance_curve_ramps_over_stroke() -> void:
	var start := FeelSensitivity.curve_multiplier(TryHardsSettings.ACCEL_DISTANCE, 0.0, 0.0, 1.0)
	var mid := FeelSensitivity.curve_multiplier(TryHardsSettings.ACCEL_DISTANCE, 0.0, 0.6, 1.0)
	var end := FeelSensitivity.curve_multiplier(TryHardsSettings.ACCEL_DISTANCE, 0.0, 1.5, 1.0)
	assert_lt(start, 0.85, "stroke start gentle")
	assert_gt(mid, start)
	assert_gt(end, 1.3, "committed swipe hotter")

func test_touch_look_curve_wired() -> void:
	var s := TryHardsSettings.new()
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.settings = s
	# Fixed default: exactly 1.
	assert_almost_eq(ui.accel_multiplier_for(Vector2(100, 0), 0.016), 1.0, 0.0001)
	s.accel_curve = TryHardsSettings.ACCEL_SPEED
	var slow := ui.accel_multiplier_for(Vector2(5, 0), 0.05) # 100 px/s
	ui.reset_look_stroke()
	var fast := ui.accel_multiplier_for(Vector2(80, 0), 0.016) # 5000 px/s
	assert_lt(slow, 1.0)
	assert_gt(fast, 1.2)
	s.accel_curve = TryHardsSettings.ACCEL_DISTANCE
	ui.reset_look_stroke()
	var first := ui.accel_multiplier_for(Vector2(20, 0), 0.016)
	for i in 20:
		ui.accel_multiplier_for(Vector2(50, 0), 0.016)
	var later := ui.accel_multiplier_for(Vector2(50, 0), 0.016)
	assert_gt(later, first, "distance curve ramps within one stroke")
	ui.reset_look_stroke()
	assert_almost_eq(ui.accel_multiplier_for(Vector2(20, 0), 0.016), first, 0.001,
		"finger-up reset restarts the stroke")

func test_gyro_deadzone_calibration_curve() -> void:
	var g := FeelGyroAim.new()
	add_child_autofree(g)
	g.mode = TryHardsSettings.GYRO_ALL
	g.smoothing = 0.0
	# Default deadzone: tiny rate ignored, real rate passes.
	g.inject_gyro(Vector3(0.0, -0.01, 0.0))
	assert_eq(g.gyro_delta(0.016, false, "standard"), Vector2.ZERO)
	g.inject_gyro(Vector3(0.0, -0.5, 0.0))
	assert_gt(g.gyro_delta(0.016, false, "standard").x, 0.0)
	# Wider deadzone (slider max 0.20) swallows a 0.15 rate.
	g.inject_gyro(Vector3(0.0, -0.15, 0.0))
	assert_gt(g.gyro_delta(0.016, false, "standard").x, 0.0)
	g.deadzone = 0.20
	assert_eq(g.gyro_delta(0.016, false, "standard"), Vector2.ZERO)
	g.deadzone = 0.02
	# Calibration: still device reads a constant offset; after
	# capture the same reading produces zero aim.
	g.inject_gyro(Vector3(0.03, -0.04, 0.01))
	g.begin_calibration()
	var done := false
	for i in 20:
		done = g.sample_calibration(Vector3(0.03, -0.04, 0.01), 0.1) or done
	assert_true(done, "calibration completes after 1s of samples")
	assert_almost_eq(g.calibration_offset.y, -0.04, 0.001)
	assert_eq(g.gyro_delta(0.016, false, "standard"), Vector2.ZERO,
		"calibrated still device does not drift")
	# Speed curve on gyro: fast turn hotter than slow turn.
	g.calibration_offset = Vector3.ZERO
	g.accel_curve = TryHardsSettings.ACCEL_SPEED
	g.inject_gyro(Vector3(0.0, -0.3, 0.0))
	var slow := g.gyro_delta(0.016, false, "standard").x
	g.inject_gyro(Vector3(0.0, -3.0, 0.0))
	var fast := g.gyro_delta(0.016, false, "standard").x
	assert_gt(fast / 3.0, slow / 0.3, "per-rad/s gain grows with turn speed")

func test_ads_fov_sync() -> void:
	var c := ViewmodelController.new()
	add_child_autofree(c)
	c.hip_world_fov = 120.0
	assert_almost_eq(c.effective_ads_world_fov(), 55.0, 0.001, "sync OFF = fixed 55")
	c.ads_fov_sync = true
	assert_almost_eq(c.effective_ads_world_fov(), 120.0 * 55.0 / 90.0, 0.01)
	c.hip_world_fov = 90.0
	assert_almost_eq(c.effective_ads_world_fov(), 55.0, 0.001, "at hip 90 sync agrees with fixed")

func test_profile_slots_roundtrip_and_persist() -> void:
	var s := TryHardsSettings.new()
	s.look_sensitivity = 1.6
	s.accel_curve = TryHardsSettings.ACCEL_SPEED
	s.hud_layout = {"FIRE": {"pos": [100.0, -200.0], "scale": 1.3, "opacity": 0.8}}
	assert_true(s.save_slot(1))
	assert_true(s.slot_occupied(1))
	s.look_sensitivity = 0.7
	s.accel_curve = TryHardsSettings.ACCEL_FIXED
	s.hud_layout = {}
	assert_true(s.load_slot(1))
	assert_almost_eq(s.look_sensitivity, 1.6, 0.001)
	assert_eq(s.accel_curve, TryHardsSettings.ACCEL_SPEED)
	assert_true(s.hud_layout.has("FIRE"), "layout restored with sens")
	assert_false(s.load_slot(0), "empty slot refuses")
	assert_false(s.save_slot(3), "only 3 slots")
	var path := "user://test_phase3_profiles.cfg"
	s.save(path)
	var loaded := TryHardsSettings.load_settings(path)
	assert_true(loaded.slot_occupied(1), "slots persist in settings.cfg")
	assert_almost_eq(loaded.accel_strength, s.accel_strength, 0.001)

func test_share_code_roundtrip_and_validation() -> void:
	var a := TryHardsSettings.new()
	a.look_sensitivity = 1.45
	a.camera_sensitivity = 0.8
	a.gyro_mode = TryHardsSettings.GYRO_ADS_ONLY
	a.gyro_deadzone = 0.07
	a.ads_fov_sync = true
	a.hud_layout = {"JUMP": {"pos": [10.0, 20.0], "scale": 1.1, "opacity": 0.9}}
	var code := a.export_share_code()
	assert_true(code.begins_with("TH1."))
	assert_false(code.contains("\n"), "clipboard-safe single line")
	var b := TryHardsSettings.new()
	assert_true(b.import_share_code(code))
	assert_almost_eq(b.look_sensitivity, 1.45, 0.001)
	assert_eq(b.gyro_mode, TryHardsSettings.GYRO_ADS_ONLY)
	assert_almost_eq(b.gyro_deadzone, 0.07, 0.001)
	assert_true(b.ads_fov_sync)
	assert_true(b.hud_layout.has("JUMP"))
	# Garbage / truncated / tampered codes change nothing.
	var before := b.look_sensitivity
	assert_false(b.import_share_code("hello"))
	assert_false(b.import_share_code(code.substr(0, code.length() - 4)))
	var tampered := code.replace("TH1.A", "TH1.B") if code.begins_with("TH1.A") else code + "x"
	assert_false(b.import_share_code(tampered))
	assert_almost_eq(b.look_sensitivity, before, 0.0001, "failed import is all-or-nothing")
	# Out-of-range values clamp, wrong types reject.
	var d := a.snapshot_dict()
	d["look_sensitivity"] = 99.0
	assert_true(b.apply_snapshot_dict(d))
	assert_almost_eq(b.look_sensitivity, 2.0, 0.001, "clamped to slider range")
	d = a.snapshot_dict()
	d["look_sensitivity"] = "fast"
	assert_false(b.apply_snapshot_dict(d), "wrong type rejects whole snapshot")
	d = a.snapshot_dict()
	d["evil_key"] = 1
	assert_false(b.apply_snapshot_dict(d), "unknown key rejects")

func test_settings_panel_profile_and_curve_controls() -> void:
	var s := TryHardsSettings.new()
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	panel.setup(s, Callable())
	panel._set_page(SettingsPanel.PAGE_PROFILE)
	assert_not_null(panel._share_field, "share code field exists")
	panel._on_share_copy()
	assert_true(panel._share_field.text.begins_with("TH1."), "copy fills field with code")
	s.look_sensitivity = 0.6
	panel._on_share_import()
	assert_almost_eq(s.look_sensitivity, 1.0, 0.001, "import restores exported value")
	panel._share_field.text = "TH1.garbage.00000000"
	panel._on_share_import()
	assert_true(panel._profile_status.text.contains("INVALID"))
	panel._set_page(SettingsPanel.PAGE_SENS)
	assert_not_null(panel._curve_button)
	panel._on_curve_pressed()
	assert_eq(s.accel_curve, TryHardsSettings.ACCEL_SPEED)
	panel._set_page(SettingsPanel.PAGE_GYRO)
	assert_not_null(panel._calibrate_button, "calibrate button on GYRO page")

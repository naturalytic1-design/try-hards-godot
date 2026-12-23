## Feel settings tests — TryHardsSettings round-trip for the new
## feel fields (gap #8b/c/e/f data + persistence).
## Uses a scratch cfg path so the real user://settings.cfg is never
## touched; the scratch file is deleted in after_each.
extends GutTest

const TEST_PATH := "user://test_feel_settings.cfg"

func after_each() -> void:
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)


func test_defaults_preserve_old_behaviour() -> void:
	var s := TryHardsSettings.load_settings(TEST_PATH) # missing file -> defaults
	assert_true(s.damage_numbers, "damage numbers on by default")
	assert_true(s.aim_assist, "aim assist on by default")
	assert_true(s.adaptive_quality, "adaptive quality on by default")
	assert_eq(s.gyro_mode, TryHardsSettings.GYRO_OFF, "gyro off by default (safe on devices without one)")
	assert_eq(s.gyro_sensitivity, 1.0)
	assert_eq(s.shadow_distance, 50.0)
	assert_eq(s.animation_rate, 0)
	assert_eq(s.camera_sensitivity, 1.0)
	assert_eq(s.firing_sensitivity, 0.85, "firing sens defaults below camera (2026-12-20)")
	assert_eq(s.aim_assist_magnet_deg, 8.0)
	assert_eq(s.aim_assist_slowdown, 0.5)
	assert_eq(s.aim_assist_snap_deg, 3.0)
	assert_true(s.hud_layout.is_empty(), "no HUD overrides by default")
	# Old fields untouched by the feel work.
	assert_eq(s.look_sensitivity, 1.0)
	# First run: graphics = startup device tier (RAM/cores/GPU probe),
	# not a fixed Medium — assert the contract, not this machine.
	assert_eq(s.graphics, FeelAdaptiveQuality.detect_auto_level())
	assert_eq(s.graphics_persist, s.graphics)
	assert_eq(s.frame_rate, 60)


func test_scope_defaults() -> void:
	var s := TryHardsSettings.new()
	assert_eq(float(s.scope_sens["standard"]), 1.0)
	assert_eq(float(s.scope_sens["ads"]), 0.75, "ADS default matches the viewmodel fallback")
	assert_eq(float(s.scope_sens["x8"]), 0.35, "8x is the slowest scope")
	assert_true(float(s.scope_sens["x8"]) < float(s.scope_sens["x3"]), "higher zoom = lower sens")
	for key in TryHardsSettings.SCOPE_KEYS:
		assert_eq(float(s.gyro_scope_sens[key]), 1.0, "gyro per-scope defaults to 1.0 for %s" % key)


func test_round_trip_saves_and_loads_every_new_field() -> void:
	var s := TryHardsSettings.new()
	s.damage_numbers = false
	s.aim_assist = false
	s.aim_assist_magnet_deg = 12.0
	s.aim_assist_slowdown = 0.3
	s.aim_assist_snap_deg = 5.0
	s.scope_sens["sniper"] = 0.42
	s.scope_sens["x6"] = 0.77
	s.camera_sensitivity = 1.4
	s.firing_sensitivity = 0.8
	s.gyro_mode = TryHardsSettings.GYRO_ADS_ONLY
	s.gyro_sensitivity = 2.0
	s.gyro_scope_sens["sniper"] = 0.6
	s.hud_layout = {"FIRE": {"pos": [10.0, 20.0], "scale": 1.2, "opacity": 0.9}}
	s.shadow_distance = 55.0
	s.animation_rate = 2
	s.adaptive_quality = false
	s.save(TEST_PATH)
	var back := TryHardsSettings.load_settings(TEST_PATH)
	assert_false(back.damage_numbers)
	assert_false(back.aim_assist)
	assert_eq(back.aim_assist_magnet_deg, 12.0)
	assert_eq(back.aim_assist_slowdown, 0.3)
	assert_eq(back.aim_assist_snap_deg, 5.0)
	assert_eq(float(back.scope_sens["sniper"]), 0.42)
	assert_eq(float(back.scope_sens["x6"]), 0.77)
	assert_eq(float(back.scope_sens["standard"]), 1.0, "untouched scopes keep defaults")
	assert_eq(back.camera_sensitivity, 1.4)
	assert_eq(back.firing_sensitivity, 0.8)
	assert_eq(back.gyro_mode, TryHardsSettings.GYRO_ADS_ONLY)
	assert_eq(back.gyro_sensitivity, 2.0)
	assert_eq(float(back.gyro_scope_sens["sniper"]), 0.6)
	assert_eq(back.hud_layout, s.hud_layout, "HUD layout overrides round-trip")
	assert_eq(back.shadow_distance, 55.0)
	assert_eq(back.animation_rate, 2)
	assert_false(back.adaptive_quality)


func test_load_clamps_out_of_range_values() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("sensitivity", "scope_sniper", 99.0)
	cfg.set_value("sensitivity", "camera", -5.0)
	cfg.set_value("gyro", "mode", 99)
	cfg.set_value("gyro", "sensitivity", 0.0)
	cfg.set_value("graphics", "shadow_distance", 500.0)
	cfg.set_value("graphics", "animation_rate", 9)
	cfg.set_value("feel", "aim_assist_magnet_deg", 0.5)
	cfg.save(TEST_PATH)
	var s := TryHardsSettings.load_settings(TEST_PATH)
	assert_eq(float(s.scope_sens["sniper"]), 2.0, "scope sens clamps to the 2.0 ceiling")
	assert_eq(s.camera_sensitivity, 0.5, "camera sens clamps to the 0.5 floor")
	assert_eq(s.gyro_mode, TryHardsSettings.GYRO_ALL, "gyro mode clamps to the max mode")
	assert_eq(s.gyro_sensitivity, 0.1, "gyro sens clamps to the 0.1 floor")
	assert_eq(s.shadow_distance, 50.0, "old save: shadow clamped 60 then safe-default migration caps 50")
	assert_eq(s.animation_rate, 2, "animation rate clamps to 2")
	assert_eq(s.aim_assist_magnet_deg, 2.0, "magnet window clamps to the 2 deg floor")


func test_old_file_without_feel_keys_loads_defaults() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "look_sensitivity", 1.5)
	cfg.set_value("graphics", "level", 0)
	cfg.save(TEST_PATH)
	var s := TryHardsSettings.load_settings(TEST_PATH)
	assert_eq(s.look_sensitivity, 1.5, "old values still load")
	assert_eq(s.graphics, TryHardsSettings.GRAPHICS_LOW)
	assert_true(s.damage_numbers, "missing feel keys fall back to defaults")
	assert_eq(float(s.scope_sens["ads"]), 0.75)
	assert_eq(s.gyro_mode, TryHardsSettings.GYRO_OFF)

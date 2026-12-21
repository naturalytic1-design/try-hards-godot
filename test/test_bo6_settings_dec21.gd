## BO6 settings/controls audit (2026-12-21): vertical sensitivity +
## invert-Y, reverse gyro, brightness, crosshair opacity/thickness,
## HUD-editor button opacity, factory reset. Every default must
## preserve the pre-audit behaviour exactly.
extends GutTest

const PATH := "user://test_bo6_settings_dec21.cfg"

func after_each() -> void:
	var s := TryHardsSettings.new()
	s.apply_volume()
	s.apply_brightness()

func test_defaults_preserve_behaviour() -> void:
	var s := TryHardsSettings.new()
	assert_eq(s.vertical_sensitivity, 1.0)
	assert_false(s.invert_look_y)
	assert_false(s.gyro_invert_x)
	assert_false(s.gyro_invert_y)
	assert_eq(s.brightness, 1.0)
	assert_eq(s.crosshair_opacity, 1.0)
	assert_eq(s.crosshair_thickness, 1.0)

func test_new_fields_persist_and_clamp() -> void:
	var s := TryHardsSettings.new()
	s.vertical_sensitivity = 1.35
	s.invert_look_y = true
	s.gyro_invert_x = true
	s.brightness = 1.18
	s.crosshair_opacity = 0.6
	s.crosshair_thickness = 1.5
	s.save(PATH)
	var loaded := TryHardsSettings.load_settings(PATH)
	assert_almost_eq(loaded.vertical_sensitivity, 1.35, 0.001)
	assert_true(loaded.invert_look_y)
	assert_true(loaded.gyro_invert_x)
	assert_false(loaded.gyro_invert_y)
	assert_almost_eq(loaded.brightness, 1.18, 0.001)
	assert_almost_eq(loaded.crosshair_opacity, 0.6, 0.001)
	assert_almost_eq(loaded.crosshair_thickness, 1.5, 0.001)
	# Hand-edited garbage clamps to slider ranges.
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	cfg.set_value("sensitivity", "vertical", 99.0)
	cfg.set_value("graphics", "brightness", 0.01)
	cfg.set_value("hud", "crosshair_opacity", 5.0)
	cfg.save(PATH)
	var clamped := TryHardsSettings.load_settings(PATH)
	assert_eq(clamped.vertical_sensitivity, 2.0)
	assert_eq(clamped.brightness, 0.7)
	assert_eq(clamped.crosshair_opacity, 1.0)

func test_snapshot_carries_controls_not_brightness() -> void:
	var s := TryHardsSettings.new()
	s.vertical_sensitivity = 0.8
	s.invert_look_y = true
	s.gyro_invert_y = true
	s.crosshair_opacity = 0.5
	s.brightness = 1.25
	var snap := s.snapshot_dict()
	assert_false(snap.has("brightness"),
		"brightness is a device choice, like graphics level")
	var other := TryHardsSettings.new()
	assert_true(other.apply_snapshot_dict(snap))
	assert_almost_eq(other.vertical_sensitivity, 0.8, 0.001)
	assert_true(other.invert_look_y)
	assert_true(other.gyro_invert_y)
	assert_almost_eq(other.crosshair_opacity, 0.5, 0.001)
	assert_eq(other.brightness, 1.0, "import never touches brightness")
	# Share code round-trips the new fields too.
	var third := TryHardsSettings.new()
	assert_true(third.import_share_code(s.export_share_code()))
	assert_true(third.invert_look_y)

func test_factory_reset_keeps_profile_slots() -> void:
	var s := TryHardsSettings.new()
	s.look_sensitivity = 1.9
	s.vertical_sensitivity = 0.5
	s.invert_look_y = true
	s.brightness = 1.3
	s.crosshair_opacity = 0.3
	s.hud_layout = {"FIRE": {"pos": [100.0, -100.0], "scale": 1.5, "opacity": 0.5}}
	assert_true(s.save_slot(0))
	s.reset_to_defaults()
	assert_eq(s.look_sensitivity, 1.0)
	assert_eq(s.vertical_sensitivity, 1.0)
	assert_false(s.invert_look_y)
	assert_eq(s.brightness, 1.0)
	assert_eq(s.crosshair_opacity, 1.0)
	assert_true(s.hud_layout.is_empty(), "layout back to defaults")
	assert_true(s.slot_occupied(0), "saved profile survives reset")
	assert_true(s.load_slot(0), "and still loads after reset")
	assert_almost_eq(s.vertical_sensitivity, 0.5, 0.001)

func test_brightness_applies_to_environment_all_tiers() -> void:
	var we := GraphicsAAA.make_world_environment()
	add_child_autofree(we)
	var s := TryHardsSettings.new()
	s.brightness = 1.2
	s.apply_brightness()
	assert_almost_eq(we.environment.tonemap_exposure, 1.2, 0.001)
	GraphicsAAA.apply_level(0) # Low: no adjustment pass, still bright
	assert_almost_eq(we.environment.tonemap_exposure, 1.2, 0.001,
		"brightness survives adaptive tier step to Low")
	s.brightness = 0.85
	s.apply_brightness()
	assert_almost_eq(we.environment.tonemap_exposure, 0.85, 0.001)
	assert_eq(GraphicsAAA.brightness(), 0.85)

func test_crosshair_opacity_thickness() -> void:
	var h := Hitmarker.new()
	add_child_autofree(h)
	h.apply_customisation(Color.WHITE, 1.0, 0.0, true, true, 0, 0.4, 1.8)
	assert_almost_eq(h.opacity, 0.4, 0.001)
	assert_almost_eq(h.thickness_scale, 1.8, 0.001)
	h.apply_customisation(Color.WHITE, 1.0, 0.0, true, true, 0, 9.0, 0.01)
	assert_eq(h.opacity, 1.0, "opacity clamps")
	assert_eq(h.thickness_scale, 0.5, "thickness clamps")
	# Old 6-arg callers keep the exact old mark.
	h.apply_customisation(Color.WHITE, 1.0, 0.0, true, true, 0)
	assert_eq(h.opacity, 1.0)
	assert_eq(h.thickness_scale, 1.0)

func test_hud_layout_opacity_editor_path() -> void:
	var layout := FeelHudLayout.new()
	assert_true(layout.set_opacity("FIRE", 0.5))
	var rect := layout.button_rect("FIRE")
	assert_eq(rect["opacity"], 0.5)
	assert_eq(rect["pos"], Vector2(770.0, -360.0), "opacity keeps position")
	assert_eq(layout.button_scale("FIRE"), 1.0, "opacity keeps scale")
	assert_true(layout.set_opacity("FIRE", 0.01))
	assert_eq(layout.button_rect("FIRE")["opacity"], 0.2, "floor 0.2, never invisible")
	assert_false(layout.set_opacity("ROCKET", 0.5))
	# Round-trips through persistence form.
	var back := FeelHudLayout.from_dict(layout.to_dict())
	assert_eq(back.button_rect("FIRE")["opacity"], 0.2)

func test_gyro_invert_wiring() -> void:
	var gyro := FeelGyroAim.new()
	add_child_autofree(gyro)
	gyro.mode = TryHardsSettings.GYRO_ALL
	gyro.smoothing = 0.0
	gyro.inject_gyro(Vector3(0.5, 0.5, 0.0))
	var plain: Vector2 = gyro.gyro_delta(0.016, false, "standard")
	gyro.reset()
	gyro.invert_yaw = true
	gyro.invert_pitch = true
	var flipped: Vector2 = gyro.gyro_delta(0.016, false, "standard")
	assert_almost_eq(flipped.x, -plain.x, 0.0001, "reverse X flips yaw")
	assert_almost_eq(flipped.y, -plain.y, 0.0001, "reverse Y flips pitch")

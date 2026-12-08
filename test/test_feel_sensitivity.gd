## Feel sensitivity tests — FeelSensitivity resolver (gap #8b).
## Covers: per-scope multipliers, ADS winning over the weapon scope,
## camera vs firing split, unknown scopes, null settings.
extends GutTest


func _settings() -> TryHardsSettings:
	var s := TryHardsSettings.new()
	s.scope_sens["sniper"] = 0.5
	s.scope_sens["x8"] = 0.35
	s.camera_sensitivity = 1.2
	s.firing_sensitivity = 0.8
	return s


func test_standard_scope_is_identity() -> void:
	var s := _settings()
	assert_eq(FeelSensitivity.multiplier(s, "standard", false, false), 1.0 * 1.2, "standard x camera")


func test_ads_scope_uses_ads_value() -> void:
	var s := _settings()
	assert_eq(FeelSensitivity.multiplier(s, "ads", true, false), 0.75 * 1.2, "ADS scope x camera")


func test_ads_flag_wins_over_standard_key() -> void:
	var s := _settings()
	# The caller passes the weapon scope ("standard" = iron sights);
	# ADS flips it to the ADS value, so the viewmodel fallback (0.75)
	# and the resolver agree.
	assert_eq(FeelSensitivity.multiplier(s, "standard", true, false), 0.75 * 1.2)


func test_high_zoom_is_slowest() -> void:
	var s := _settings()
	assert_eq(FeelSensitivity.multiplier(s, "x8", true, false), 0.35 * 1.2, "8x x camera")


func test_firing_sensitivity_replaces_camera() -> void:
	var s := _settings()
	assert_eq(FeelSensitivity.multiplier(s, "standard", false, true), 1.0 * 0.8, "firing replaces camera while the trigger is held")
	assert_eq(FeelSensitivity.multiplier(s, "standard", false, false), 1.0 * 1.2, "camera when not firing")


func test_unknown_scope_resolves_to_one() -> void:
	var s := _settings()
	assert_eq(FeelSensitivity.scope_value(s, "nope"), 1.0, "unknown scope is 1.0, never a crash")
	assert_eq(FeelSensitivity.multiplier(s, "nope", false, false), 1.0 * 1.2, "unknown scope falls back to standard")


func test_null_settings_resolves_to_one() -> void:
	assert_eq(FeelSensitivity.multiplier(null, "sniper", true, false), 1.0)
	assert_eq(FeelSensitivity.scope_value(null, "sniper"), 1.0)


func test_gyro_scope_value() -> void:
	var s := _settings()
	s.gyro_scope_sens["sniper"] = 0.6
	assert_eq(FeelSensitivity.gyro_scope_value(s, "sniper"), 0.6)
	assert_eq(FeelSensitivity.gyro_scope_value(s, "standard"), 1.0, "gyro per-scope defaults to 1.0")
	assert_eq(FeelSensitivity.gyro_scope_value(s, "nope"), 1.0)

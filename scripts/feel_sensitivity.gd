## FeelSensitivity — per-scope sensitivity resolver (gap #8b).
##
## Data-driven: the numbers live in TryHardsSettings.scope_sens
## (persisted in user://settings.cfg), this class only resolves them.
## Scope list follows the CODM playbook §3 (Standard, Red Dot, ADS,
## Tactical, Sniper, 3x/4x/6x/8x); the multiplier VALUES are our own
## defaults — CODM publishes no numbers, and none are claimed here.
## Camera vs firing sensitivity are separate multipliers (older CODM
## UI split them the same way): camera = look gain, firing = look
## gain while the trigger is held (recoil control).
##
## WIRING (post-prototype, one line each):
##   touch_ui._apply_look_delta: gain *= FeelSensitivity.multiplier(settings, scope, combat.is_ads, firing)
##   viewmodel.get_ads_sensitivity_multiplier: return the ADS-scope
##     value from settings instead of the fixed 0.75 fallback.
## Scope is a String key ("standard", "red_dot", "ads", "tactical",
## "sniper", "x3", "x4", "x6", "x8"); unknown keys resolve to 1.0.
class_name FeelSensitivity
extends RefCounted

const MIN_SENS := 0.1
const MAX_SENS := 2.0

## Resolve the final look multiplier for one frame of aim input.
##   settings: TryHardsSettings (owns scope_sens / camera / firing)
##   scope:    current scope key, or "" for hipfire/standard
##   is_ads:   aiming down sights (ADS scope wins over the weapon scope)
##   is_firing: trigger held — firing sensitivity replaces camera
static func multiplier(settings: TryHardsSettings, scope: String, is_ads: bool, is_firing: bool) -> float:
	var scope_mult := 1.0
	if settings != null:
		var key := scope
		if key == "" or not TryHardsSettings.SCOPE_KEYS.has(key):
			key = "standard"
		if is_ads and key == "standard":
			key = "ads"
		scope_mult = clampf(float(settings.scope_sens.get(key, 1.0)), MIN_SENS, MAX_SENS)
		var mode_mult: float = settings.firing_sensitivity if is_firing else settings.camera_sensitivity
		return scope_mult * clampf(mode_mult, MIN_SENS, MAX_SENS)
	return scope_mult

## Per-scope value for one key (1.0 for unknown keys / null settings).
static func scope_value(settings: TryHardsSettings, scope: String) -> float:
	if settings == null:
		return 1.0
	if not TryHardsSettings.SCOPE_KEYS.has(scope):
		return 1.0
	return clampf(float(settings.scope_sens.get(scope, 1.0)), MIN_SENS, MAX_SENS)

## Gyro per-scope value (same keys, 1.0 default).
static func gyro_scope_value(settings: TryHardsSettings, scope: String) -> float:
	if settings == null:
		return 1.0
	if not TryHardsSettings.SCOPE_KEYS.has(scope):
		return 1.0
	return clampf(float(settings.gyro_scope_sens.get(scope, 1.0)), MIN_SENS, MAX_SENS)

## Acceleration curve multiplier (Phase 3). FIXED (default) = 1.0
## exactly, the pre-Phase-3 linear gain. SPEED: gain follows input
## speed (speed_norm 1.0 = neutral reference speed, slow = finer,
## fast flick = hotter). DISTANCE: gain ramps over one stroke
## (distance_norm 0 = stroke start, 1 = reference travel): gentle
## at the start for micro-adjust, hotter as the swipe commits.
## Strength 0 collapses both curves to 1.0; result is clamped so a
## curve can never make aim unusable at either extreme.
static func curve_multiplier(curve: int, speed_norm: float,
		distance_norm: float, strength: float) -> float:
	var k := clampf(strength, 0.0, 2.0)
	if k <= 0.0:
		return 1.0
	match curve:
		TryHardsSettings.ACCEL_SPEED:
			var n := clampf(speed_norm, 0.05, 8.0)
			return clampf(pow(n, 0.35 * k), 0.45, 2.2)
		TryHardsSettings.ACCEL_DISTANCE:
			var t := clampf(distance_norm, 0.0, 1.5)
			var shape := -0.28 * exp(-2.2 * t) \
				+ 0.45 * clampf(t - 0.6, 0.0, 0.9) / 0.9
			return clampf(1.0 + k * shape, 0.45, 2.2)
		_:
			return 1.0

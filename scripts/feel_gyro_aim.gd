## FeelGyroAim — gyroscope aim, standalone node (gap #8c).
##
## Mode: Off / ADS-only / All (CODM playbook §3), with per-scope gyro
## sensitivity from TryHardsSettings.gyro_scope_sens. Thumb does the
## flicks, gyro does micro-correction and recoil control.
##
## NO-HARDWARE GUARD: Input.get_gyroscope() returns Vector3.ZERO on a
## device with no gyro (and headless). A gyro that reads exactly zero
## for 120 consecutive frames (~2 s at 60 fps) is treated as absent:
## the node disables itself (disabled_no_hardware = true) and never
## polls again — it can never crash, and it can never fight the touch
## look with a phantom zero. A real gyro that is simply held still
## also reads ~zero, so the guard only arms while the mode is not OFF
## and the player is actually aiming (ADS or ALL mode); a still phone
## in the menu never trips it. Tests inject gyro data with
## inject_gyro() instead of hardware.
##
## Output: gyro_delta(delta, is_ads, scope) -> Vector2 yaw/pitch in
## LOOK-DELTA space (same sign convention as the touch drag: positive
## x = look right, positive y = look down), already scaled by
## sensitivity x per-scope multiplier x delta. The caller adds it to
## the rig rotation exactly like a touch delta.
##
## WIRING (post-prototype, in touch_ui._apply_look_delta or _physics_process):
##   var g: Vector2 = gyro_aim.gyro_delta(delta, combat.is_ads, current_scope)
##   movement.view_rig rotation += Vector3(-g.y, -g.x, 0)  # same as touch
class_name FeelGyroAim
extends Node

const ZERO_READS_TO_DISABLE := 120 # ~2 s of exact-zero reads = no gyro
const DEADZONE_RAD_S := 0.02 # ignore sensor noise below this rate

var mode := TryHardsSettings.GYRO_OFF
var sensitivity := 1.0 # global gain, 0.1–3.0
var scope_sens: Dictionary = TryHardsSettings.DEFAULT_GYRO_SCOPE_SENS.duplicate()
var invert_yaw := false # sign conventions are device-dependent; verify on the phone
var invert_pitch := false
var smoothing := 12.0 # exponential smoothing rate (1/s); 0 = no smoothing
var disabled_no_hardware := false # latched by the zero-read guard

var _smoothed := Vector2.ZERO
var _zero_reads := 0
var _use_simulated := false # tests only
var _simulated := Vector3.ZERO

## Test injection: drive the node with fake gyro data (rad/s).
## Production never calls this; it reads Input.get_gyroscope().
func inject_gyro(value: Vector3) -> void:
	_use_simulated = true
	_simulated = value

func clear_simulated() -> void:
	_use_simulated = false
	_simulated = Vector3.ZERO

func reset() -> void:
	_smoothed = Vector2.ZERO
	_zero_reads = 0
	disabled_no_hardware = false

## Is gyro aim live right now (mode on, hardware present, ADS state fits)?
func is_active(is_ads: bool) -> bool:
	if disabled_no_hardware or mode == TryHardsSettings.GYRO_OFF:
		return false
	if mode == TryHardsSettings.GYRO_ADS_ONLY and not is_ads:
		return false
	return true

## Per-scope gyro multiplier (1.0 for unknown keys).
func scope_multiplier(scope: String) -> float:
	if not TryHardsSettings.SCOPE_KEYS.has(scope):
		return 1.0
	return clampf(float(scope_sens.get(scope, 1.0)), 0.1, 2.0)

## One frame of gyro aim. Returns Vector2.ZERO when inactive, when
## there is no hardware, or when the device is still (deadzone).
func gyro_delta(delta: float, is_ads: bool, scope: String) -> Vector2:
	if not is_active(is_ads) or delta <= 0.0:
		_smoothed = _smoothed.lerp(Vector2.ZERO, 1.0 - exp(-smoothing * maxf(delta, 0.001)))
		return Vector2.ZERO
	var raw: Vector3 = _simulated if _use_simulated else Input.get_gyroscope()
	if raw == Vector3.ZERO:
		_zero_reads += 1
		if _zero_reads >= ZERO_READS_TO_DISABLE:
			disabled_no_hardware = true
			_smoothed = Vector2.ZERO
			return Vector2.ZERO
	else:
		_zero_reads = 0
	# Device axes: x = pitch rate, y = yaw rate (rad/s). Deadzone
	# first (sensor noise), then gain, then smoothing.
	var yaw_rate: float = -raw.y
	var pitch_rate: float = -raw.x
	if absf(yaw_rate) < DEADZONE_RAD_S:
		yaw_rate = 0.0
	if absf(pitch_rate) < DEADZONE_RAD_S:
		pitch_rate = 0.0
	if invert_yaw:
		yaw_rate = -yaw_rate
	if invert_pitch:
		pitch_rate = -pitch_rate
	var gain: float = sensitivity * scope_multiplier(scope)
	var target := Vector2(yaw_rate, pitch_rate) * gain * delta
	if smoothing > 0.0:
		_smoothed = _smoothed.lerp(target, 1.0 - exp(-smoothing * delta))
	else:
		_smoothed = target
	return _smoothed

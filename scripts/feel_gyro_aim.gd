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
# Phase 3: player-tunable deadzone (default = old fixed value),
# still-device calibration offset, and the shared accel curve.
var deadzone := DEADZONE_RAD_S
var calibration_offset := Vector3.ZERO
var accel_curve := TryHardsSettings.ACCEL_FIXED
var accel_strength := 1.0
signal calibration_finished(offset: Vector3)
var _calibrating := false
var _cal_sum := Vector3.ZERO
var _cal_time := 0.0
var _cal_samples := 0
var _turn_distance := 0.0 # accumulated turn this continuous motion (rad)
const CALIBRATION_SECS := 1.0
const CURVE_SPEED_REF := 1.2 # rad/s = neutral for SPEED curve
const CURVE_DISTANCE_REF := 1.2 # rad of turn = reference for DISTANCE

## Start capturing the still-device offset: hold the phone still
## for CALIBRATION_SECS while _process samples the raw gyro, then
## calibration_finished fires with the average offset. Works with
## gyro mode OFF (calibrate before enabling). Tests drive
## sample_calibration() directly with injected values.
func begin_calibration() -> void:
	_calibrating = true
	_cal_sum = Vector3.ZERO
	_cal_time = 0.0
	_cal_samples = 0
	set_process(true)

func is_calibrating() -> bool:
	return _calibrating

## One calibration sample. Returns true when capture completed.
func sample_calibration(raw: Vector3, delta: float) -> bool:
	if not _calibrating:
		return false
	_cal_sum += raw
	_cal_samples += 1
	_cal_time += maxf(delta, 0.0)
	if _cal_time >= CALIBRATION_SECS and _cal_samples > 0:
		_calibrating = false
		calibration_offset = _cal_sum / float(_cal_samples)
		_smoothed = Vector2.ZERO
		calibration_finished.emit(calibration_offset)
		return true
	return false

func _process(delta: float) -> void:
	if not _calibrating:
		set_process(false)
		return
	var raw: Vector3 = (_simulated if _use_simulated else Input.get_gyroscope()) - calibration_offset
	sample_calibration(raw, delta)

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
	_turn_distance = 0.0
	disabled_no_hardware = false
	# calibration_offset / deadzone / curve survive reset: they are
	# settings, re-applied by TouchUI.apply_feel_settings.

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
	var raw: Vector3 = (_simulated if _use_simulated else Input.get_gyroscope()) - calibration_offset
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
	var dz := clampf(deadzone, 0.0, 0.20)
	if absf(yaw_rate) < dz:
		yaw_rate = 0.0
	if absf(pitch_rate) < dz:
		pitch_rate = 0.0
	if invert_yaw:
		yaw_rate = -yaw_rate
	if invert_pitch:
		pitch_rate = -pitch_rate
	var rate := Vector2(yaw_rate, pitch_rate).length()
	if rate <= 0.0:
		_turn_distance = 0.0 # still: next turn is a fresh stroke
	else:
		_turn_distance += rate * delta
	var curve := FeelSensitivity.curve_multiplier(accel_curve,
		rate / CURVE_SPEED_REF, _turn_distance / CURVE_DISTANCE_REF,
		accel_strength)
	var gain: float = sensitivity * scope_multiplier(scope) * curve
	var target := Vector2(yaw_rate, pitch_rate) * gain * delta
	if smoothing > 0.0:
		_smoothed = _smoothed.lerp(target, 1.0 - exp(-smoothing * delta))
	else:
		_smoothed = target
	return _smoothed

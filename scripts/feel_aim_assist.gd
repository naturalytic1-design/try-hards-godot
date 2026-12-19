## FeelAimAssist — ADS-only aim assist, pure functions (gap #8d).
##
## Official fact is thin (CODM playbook §3/§12.6): the toggle exists
## and "aids aiming when ADS". No magnet radius, slowdown, or snap
## angle is published for CODM — so these are OUR OWN tunable
## constants, never claimed to be CODM's. Two mechanisms, both
## ADS-only, both with an on/off toggle:
##   1. Tracking slowdown: inside a magnet radius around a target,
##      the look gain eases from 1.0 (edge) to `slowdown` (centre),
##      so the crosshair sticks instead of sliding past.
##   2. Snap: inside a small snap window, the aim is nudged toward
##      the target by the angular offset (capped at the window), so a
##      near-miss becomes a hit without teleporting the crosshair.
## Pure functions over aim direction + target directions (world-space
## Vector3 from the camera), so the whole system is unit-testable
## headless. No nodes, no tree, no input.
##
## WIRING (post-prototype, in touch_ui._apply_look_delta):
##   var dirs: Array = combat.visible_target_dirs()  # live chest dirs, LOS-checked
##   delta = aim_assist.apply_delta(aim_dir, delta, dirs, combat.is_ads)
class_name FeelAimAssist
extends RefCounted

var enabled := true
var ads_only := true # assist only while ADS (CODM's stated behaviour)
var magnet_radius_deg := 8.0 # slowdown window around a target
var slowdown := 0.5 # look gain at the centre of the window (0.1–1.0)
var snap_window_deg := 3.0 # snap window around a target
var snap_strength := 1.0 # 0–1, fraction of the offset applied per frame

## Angle between two directions, in degrees. 0 = same direction.
static func angle_between(a: Vector3, b: Vector3) -> float:
	if a.length_squared() < 0.000001 or b.length_squared() < 0.000001:
		return 180.0
	return rad_to_deg(a.normalized().angle_to(b.normalized()))

## Look-gain multiplier for a target `angle_deg` away: 1.0 outside
## the magnet radius, easing to `slowdown` at the centre.
func slowdown_factor(angle_deg: float) -> float:
	if not enabled or angle_deg >= magnet_radius_deg:
		return 1.0
	var t: float = clampf(angle_deg / magnet_radius_deg, 0.0, 1.0)
	return lerpf(slowdown, 1.0, t)

## Yaw/pitch look-delta (radians, same sign convention as the touch
## drag: positive x = look right, positive y = look down) that nudges
## `aim_dir` toward `target_dir`. Zero when disabled, when not ADS
## (ads_only), or when the target is outside the snap window.
func snap_delta(aim_dir: Vector3, target_dir: Vector3, is_ads: bool) -> Vector2:
	if not enabled:
		return Vector2.ZERO
	if ads_only and not is_ads:
		return Vector2.ZERO
	if angle_between(aim_dir, target_dir) > snap_window_deg:
		return Vector2.ZERO
	var yaw_aim := _yaw_of(aim_dir)
	var yaw_tgt := _yaw_of(target_dir)
	var pitch_aim := _pitch_of(aim_dir)
	var pitch_tgt := _pitch_of(target_dir)
	# Aim minus target: a target to the right needs a positive x
	# delta (look right), a target above needs a negative y delta
	# (look up) — the touch-drag sign convention.
	var d := Vector2(
		wrapf(yaw_aim - yaw_tgt, -PI, PI),
		wrapf(pitch_aim - pitch_tgt, -PI, PI)
	)
	# Cap the nudge at the snap window so a far target can never
	# yank the crosshair.
	var max_rad := deg_to_rad(snap_window_deg)
	d.x = clampf(d.x, -max_rad, max_rad)
	d.y = clampf(d.y, -max_rad, max_rad)
	return d * clampf(snap_strength, 0.0, 1.0)

## Full per-frame assist: slow the raw look delta by the nearest
## target inside the magnet radius, then add the snap nudge.
## `target_dirs` is an Array of Vector3 (camera -> target).
func apply_delta(aim_dir: Vector3, raw_delta: Vector2, target_dirs: Array, is_ads: bool, include_snap: bool = true) -> Vector2:
	if not enabled or (ads_only and not is_ads):
		return raw_delta
	var best_angle := 180.0
	var best_dir := Vector3.ZERO
	for t in target_dirs:
		if t is Vector3:
			var a := angle_between(aim_dir, t)
			if a < best_angle:
				best_angle = a
				best_dir = t
	if best_dir == Vector3.ZERO:
		return raw_delta
	var out: Vector2 = raw_delta * slowdown_factor(best_angle)
	if include_snap and best_angle <= snap_window_deg:
		out += snap_delta(aim_dir, best_dir, is_ads)
	return out

## Snap nudge toward the nearest target, scaled by `strength`
## (0..1 of the remaining offset). The touch wiring calls this ONCE
## per physics tick with a partial strength. It must never run per
## drag event: events arrive many-per-tick at low FPS against a
## not-yet-updated aim direction, so a full-strength snap per event
## stacks and yanks the crosshair past the target, then back —
## the tracking rubber-band Patrick reported 2026-12-19.
func snap_once(aim_dir: Vector3, target_dirs: Array, is_ads: bool, strength: float) -> Vector2:
	if not enabled or (ads_only and not is_ads):
		return Vector2.ZERO
	var best_angle := 180.0
	var best_dir := Vector3.ZERO
	for t in target_dirs:
		if t is Vector3:
			var a := angle_between(aim_dir, t)
			if a < best_angle:
				best_angle = a
				best_dir = t
	if best_dir == Vector3.ZERO or best_angle > snap_window_deg:
		return Vector2.ZERO
	return snap_delta(aim_dir, best_dir, is_ads) * clampf(strength, 0.0, 1.0)

## Yaw of a direction: atan2(-x, -z), so forward (-Z) is 0.
static func _yaw_of(d: Vector3) -> float:
	return atan2(-d.x, -d.z)

## Pitch of a direction: asin(y), so level is 0, up is positive.
static func _pitch_of(d: Vector3) -> float:
	return asin(clampf(d.y, -1.0, 1.0))

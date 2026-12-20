## RecoilCurves — shared, data-driven recoil sampling (curve-recoil prep).
##
## Per-weapon Godot Curve resources (resources/recoil/<gun>_*.tres)
## are the designer-editable form of the recoil pattern that used to
## live only as PackedFloat32Arrays on GunData:
##
##   vertical curve    x = shot index in the spray (0-based),
##                     y = pitch degrees ADDED by that shot
##   horizontal curve  x = shot index, y = yaw degrees added
##   recovery curve    x = seconds spent recovering in this spray,
##                     y = recovery rate, degrees/second toward zero
##
## Sampling past a pattern curve's last point holds that point, which
## is exactly the old array rule ("past the array the last entry
## repeats"). The shipped curves are generated from the current
## arrays / recovery rate by tools/gen_recoil_curves.gd and are
## value-identical to them (test/test_recoil_curves.gd proves it for
## every gun, every shot index, and the recovery walk), so wiring
## combat through here changes no feel. The arrays stay on GunData
## as the fallback for guns without curves and as the equivalence
## oracle: if a curve is retuned away from its array on purpose,
## update the array (or regenerate) in the same commit or the
## equivalence test fails loudly instead of drifting silently.
class_name RecoilCurves
extends RefCounted

## Pattern step (pitch, yaw) degrees added by shot `shot_index`.
## Curves win when present; the legacy arrays are the fallback.
static func pattern_offset(vertical: Curve, horizontal: Curve,
		fallback_pitch: PackedFloat32Array,
		fallback_yaw: PackedFloat32Array,
		shot_index: int) -> Vector2:
	return Vector2(
		sample_pattern(vertical, fallback_pitch, shot_index),
		sample_pattern(horizontal, fallback_yaw, shot_index))

## One axis of the pattern for shot `shot_index` (clamped at both
## ends: negative index reads shot 0, past-the-end holds the last
## entry — the old array behaviour, preserved exactly).
static func sample_pattern(curve: Curve,
		fallback: PackedFloat32Array, shot_index: int) -> float:
	if curve != null and curve.point_count > 0:
		var x := clampf(float(shot_index),
			curve.min_domain, curve.max_domain)
		return curve.sample(x)
	if fallback.is_empty():
		return 0.0
	return fallback[clampi(shot_index, 0, fallback.size() - 1)]

## Recovery rate (deg/sec toward zero) after `elapsed_secs` spent
## recovering in the current spray. No curve = the gun's flat rate,
## which is what every shipped gun's constant curve encodes.
static func recovery_rate(curve: Curve, fallback_rate: float,
		elapsed_secs: float) -> float:
	if curve != null and curve.point_count > 0:
		var x := clampf(elapsed_secs, curve.min_domain, curve.max_domain)
		return maxf(curve.sample(x), 0.0)
	return fallback_rate

## One recovery step: move the accumulated offset toward zero at
## `rate` deg/sec. Identical to the inline move_toward combat used
## before curves existed.
static func recovery_step(offset: Vector2, rate: float,
		delta: float) -> Vector2:
	return offset.move_toward(Vector2.ZERO, rate * delta)

## Build a pattern curve from legacy array values: point i sits at
## (i, values[i]) with linear tangents, so integer-x samples return
## the array values exactly and fractional x interpolates linearly.
static func curve_from_values(values: PackedFloat32Array) -> Curve:
	var curve := Curve.new()
	var lo := 0.0
	var hi := 0.0
	for v in values:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	# Value range first: Curve clamps point y to [min_value, max_value].
	# Headroom past the authored extremes so a designer can drag
	# points further in the editor without hitting the value cap.
	curve.min_value = minf(lo - 0.25, -0.25) if lo < 0.0 else 0.0
	curve.max_value = maxf(hi + 0.25, 0.25)
	curve.min_domain = 0.0
	curve.max_domain = maxf(1.0, float(values.size() - 1))
	for i in values.size():
		curve.add_point(Vector2(float(i), values[i]), 0.0, 0.0,
			Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	return curve

## Build a constant curve (the recovery shape every shipped gun has
## today: a flat deg/sec rate). Two points so the editor shows a
## line a designer can later bend into an ease.
static func constant_curve(value: float, domain_max: float = 1.0) -> Curve:
	var curve := Curve.new()
	curve.min_value = 0.0
	curve.max_value = maxf(value * 2.0, 1.0)
	curve.min_domain = 0.0
	curve.max_domain = maxf(domain_max, 0.001)
	curve.add_point(Vector2(0.0, value), 0.0, 0.0,
		Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	curve.add_point(Vector2(curve.max_domain, value), 0.0, 0.0,
		Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	return curve

## A copy of `curve` with every point's y scaled by `mult` (the
## attachment/perk path: a grip that tames kick tames the curve the
## same way it tamed the array). Always duplicates, so a tuned gun
## can never mutate the shared stock curve resource. Null in, null out.
static func scaled_curve(curve: Curve, mult: float) -> Curve:
	if curve == null:
		return null
	var out := curve.duplicate() as Curve
	# Widen the value range before moving points so scaling up is
	# not clamped back to the stock range.
	out.min_value = minf(curve.min_value, curve.min_value * mult)
	out.max_value = maxf(curve.max_value, curve.max_value * mult)
	for i in out.point_count:
		var p := out.get_point_position(i)
		out.set_point_value(i, p.y * mult)
	return out

## Schema checks for one curve; empty = valid. `non_negative` is for
## the recovery curve (a negative rate would grow the offset).
static func validate_curve(curve: Curve, label: String,
		non_negative: bool = false) -> Array[String]:
	var errors: Array[String] = []
	if curve == null:
		return errors
	if curve.point_count == 0:
		errors.append(label + " curve has no points")
		return errors
	if curve.max_domain <= curve.min_domain:
		errors.append(label + " curve domain empty")
	if non_negative:
		for i in curve.point_count:
			if curve.get_point_position(i).y < 0.0:
				errors.append(label + " curve rate negative")
				break
	return errors

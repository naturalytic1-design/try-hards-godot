## Feel aim-assist tests — FeelAimAssist (gap #8d).
## Covers: slowdown easing inside the magnet radius, snap direction
## (target right -> positive x delta, target above -> negative y
## delta, the touch-drag sign convention), the snap window cap,
## ADS-only gating, and the combined apply_delta.
## Note: the magnet radius / slowdown / snap window are OUR OWN
## tunables, not CODM's — CODM publishes none of them.
extends GutTest

var _aa: FeelAimAssist


func before_each() -> void:
	_aa = FeelAimAssist.new()


func after_each() -> void:
	_aa = null


func _dir(yaw_deg: float, pitch_deg: float) -> Vector3:
	# Forward is -Z. yaw>0 = target to the LEFT (Godot +Y rotation),
	# pitch>0 = target above.
	var yaw := deg_to_rad(yaw_deg)
	var pitch := deg_to_rad(pitch_deg)
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


func test_slowdown_is_one_outside_magnet_radius() -> void:
	assert_eq(_aa.slowdown_factor(8.0), 1.0, "at the edge: no slowdown")
	assert_eq(_aa.slowdown_factor(20.0), 1.0, "outside: no slowdown")
	assert_eq(_aa.slowdown_factor(180.0), 1.0)


func test_slowdown_eases_to_the_floor_at_centre() -> void:
	assert_eq(_aa.slowdown_factor(0.0), 0.5, "dead centre: full slowdown")
	assert_almost_eq(_aa.slowdown_factor(4.0), 0.75, 0.001, "halfway: halfway eased")
	assert_true(_aa.slowdown_factor(2.0) < _aa.slowdown_factor(6.0), "closer = slower")


func test_slowdown_disabled_is_one() -> void:
	_aa.enabled = false
	assert_eq(_aa.slowdown_factor(0.0), 1.0, "disabled assist never slows the look")


func test_snap_zero_outside_window() -> void:
	var aim := Vector3.FORWARD
	var far := _dir(10.0, 0.0) # 10 deg away, window is 3
	assert_eq(_aa.snap_delta(aim, far, true), Vector2.ZERO, "no snap outside the window")


func test_snap_pulls_right_toward_target_on_the_right() -> void:
	var aim := Vector3.FORWARD
	var tgt := _dir(-2.0, 0.0) # 2 deg to the RIGHT (negative yaw)
	var d: Vector2 = _aa.snap_delta(aim, tgt, true)
	assert_true(d.x > 0.0, "target right -> positive x delta (look right)")
	assert_almost_eq(d.x, deg_to_rad(2.0), 0.0001, "snap equals the 2 deg offset")
	assert_almost_eq(d.y, 0.0, 0.0001, "no pitch change for a level target")


func test_snap_pulls_up_toward_target_above() -> void:
	var aim := Vector3.FORWARD
	var tgt := _dir(0.0, 2.0) # 2 deg above
	var d: Vector2 = _aa.snap_delta(aim, tgt, true)
	assert_true(d.y < 0.0, "target above -> negative y delta (look up)")
	assert_almost_eq(d.y, -deg_to_rad(2.0), 0.0001)


func test_snap_caps_at_the_window() -> void:
	_aa.snap_window_deg = 3.0
	var aim := Vector3.FORWARD
	var tgt := _dir(-2.9, 0.0)
	var d: Vector2 = _aa.snap_delta(aim, tgt, true)
	assert_true(absf(d.x) <= deg_to_rad(3.0) + 0.0001, "snap never exceeds the window")


func test_snap_is_ads_only_by_default() -> void:
	var aim := Vector3.FORWARD
	var tgt := _dir(-2.0, 0.0)
	assert_eq(_aa.snap_delta(aim, tgt, false), Vector2.ZERO, "no snap at hipfire")
	_aa.ads_only = false
	assert_true(_aa.snap_delta(aim, tgt, false).x > 0.0, "ads_only=false allows hipfire snap")


func test_apply_delta_slows_and_snaps() -> void:
	var aim := Vector3.FORWARD
	var tgt := _dir(-2.0, 0.0) # 2 deg right, inside magnet (8) and snap (3)
	var raw := Vector2(0.05, 0.0)
	var out: Vector2 = _aa.apply_delta(aim, raw, [tgt], true)
	# Slowdown at 2 deg: lerpf(0.5, 1.0, 2/8) = 0.625 -> raw 0.03125,
	# plus the snap nudge (+0.0349 rad) -> net above raw.
	assert_true(out.x > raw.x, "snap outweighs the slowdown when the target is inside the window")
	assert_almost_eq(out.x, 0.05 * 0.625 + deg_to_rad(2.0), 0.0001)


func test_apply_delta_no_targets_is_identity() -> void:
	var raw := Vector2(0.1, -0.05)
	assert_eq(_aa.apply_delta(Vector3.FORWARD, raw, [], true), raw, "no targets: raw delta untouched")


func test_apply_delta_picks_nearest_target() -> void:
	var aim := Vector3.FORWARD
	var near := _dir(-1.0, 0.0)
	var far := _dir(-7.0, 0.0) # inside magnet, outside snap
	var raw := Vector2(0.1, 0.0)
	var out: Vector2 = _aa.apply_delta(aim, raw, [far, near], true)
	# Nearest (1 deg) drives it: slowdown lerpf(0.5,1,1/8)=0.5625,
	# plus 1 deg snap.
	assert_almost_eq(out.x, 0.1 * 0.5625 + deg_to_rad(1.0), 0.0001, "nearest target wins")


func test_angle_between() -> void:
	assert_almost_eq(FeelAimAssist.angle_between(Vector3.FORWARD, Vector3.FORWARD), 0.0, 0.001)
	assert_almost_eq(FeelAimAssist.angle_between(Vector3.FORWARD, Vector3.BACK), 180.0, 0.001)
	assert_almost_eq(FeelAimAssist.angle_between(Vector3.FORWARD, Vector3.RIGHT), 90.0, 0.001)
	assert_eq(FeelAimAssist.angle_between(Vector3.ZERO, Vector3.FORWARD), 180.0, "zero vector is maximally far, never NaN")

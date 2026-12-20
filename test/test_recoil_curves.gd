## Curve recoil equivalence: the per-weapon Curve resources
## (resources/recoil/) must reproduce the pre-curve feel EXACTLY —
## same pattern step for every shot index (incl. past-the-end hold),
## same cumulative spray, same ADS scaling, same recovery walk as
## the old flat-rate move_toward. If a curve is retuned on purpose,
## update the GunData array/rate oracle in the same commit.
extends GutTest

const EPS := 0.000001
const KINDS := [
	WeaponDefs.WeaponKind.AK, WeaponDefs.WeaponKind.MP5,
	WeaponDefs.WeaponKind.GLOCK, WeaponDefs.WeaponKind.COLT1911]

func _array_offset(gun: GunData, shot_index: int) -> Vector2:
	# The pre-curve implementation, verbatim, as the oracle.
	var p := 0.0
	var y := 0.0
	if not gun.recoil_pattern_pitch_deg.is_empty():
		p = gun.recoil_pattern_pitch_deg[
			mini(shot_index, gun.recoil_pattern_pitch_deg.size() - 1)]
	if not gun.recoil_pattern_yaw_deg.is_empty():
		y = gun.recoil_pattern_yaw_deg[
			mini(shot_index, gun.recoil_pattern_yaw_deg.size() - 1)]
	return Vector2(p, y)

func test_every_gun_has_curves_matching_arrays_exactly() -> void:
	for kind in KINDS:
		var gun := GunData.load_for_kind(kind)
		assert_not_null(gun, "gun loads")
		assert_not_null(gun.recoil_vertical_curve,
			"%s vertical curve wired" % gun.gun_id)
		assert_not_null(gun.recoil_horizontal_curve,
			"%s horizontal curve wired" % gun.gun_id)
		assert_not_null(gun.recoil_recovery_curve,
			"%s recovery curve wired" % gun.gun_id)
		assert_eq(gun.validate().size(), 0,
			"%s validates: %s" % [gun.gun_id, gun.validate()])
		# Every authored index, plus past-the-end hold, plus a full
		# magazine of cumulative spray.
		var curve_sum := Vector2.ZERO
		var array_sum := Vector2.ZERO
		for i in gun.mag_size:
			var from_curve := gun.recoil_offset_for_shot(i)
			var from_array := _array_offset(gun, i)
			assert_almost_eq(from_curve.x, from_array.x, EPS,
				"%s shot %d pitch" % [gun.gun_id, i])
			assert_almost_eq(from_curve.y, from_array.y, EPS,
				"%s shot %d yaw" % [gun.gun_id, i])
			curve_sum += from_curve
			array_sum += from_array
		assert_almost_eq(curve_sum.x, array_sum.x, 0.00001,
			"%s full-mag climb unchanged" % gun.gun_id)
		assert_almost_eq(curve_sum.y, array_sum.y, 0.00001,
			"%s full-mag drift unchanged" % gun.gun_id)
		# ADS scaling path (combat multiplies the step) unchanged.
		var ads_step: Vector2 = gun.recoil_offset_for_shot(2) \
			* gun.ads_recoil_mult
		var ads_oracle: Vector2 = _array_offset(gun, 2) \
			* gun.ads_recoil_mult
		assert_almost_eq(ads_step.x, ads_oracle.x, EPS,
			"%s ADS pitch" % gun.gun_id)
		assert_almost_eq(ads_step.y, ads_oracle.y, EPS,
			"%s ADS yaw" % gun.gun_id)

func test_recovery_curve_is_the_old_flat_rate() -> void:
	for kind in KINDS:
		var gun := GunData.load_for_kind(kind)
		for t in [0.0, 0.05, 0.14, 0.5, 1.0, 5.0]:
			assert_almost_eq(gun.recoil_recovery_rate_at(t),
				gun.recoil_recovery_deg_per_sec, EPS,
				"%s recovery rate at %.2fs" % [gun.gun_id, t])
		# Step-by-step walk identical to the pre-curve inline code.
		var offset := Vector2(2.4, -0.35)
		var oracle := offset
		var elapsed := 0.0
		for step in 240: # 4 s at 60 Hz: fully recovered well before
			offset = RecoilCurves.recovery_step(offset,
				gun.recoil_recovery_rate_at(elapsed), 1.0 / 60.0)
			elapsed += 1.0 / 60.0
			oracle = oracle.move_toward(Vector2.ZERO,
				gun.recoil_recovery_deg_per_sec * (1.0 / 60.0))
			assert_almost_eq(offset.x, oracle.x, EPS,
				"%s recovery walk x step %d" % [gun.gun_id, step])
			assert_almost_eq(offset.y, oracle.y, EPS,
				"%s recovery walk y step %d" % [gun.gun_id, step])
		assert_eq(offset, Vector2.ZERO, "%s fully recovers" % gun.gun_id)

func test_array_fallback_and_curve_only_guns() -> void:
	# Data-only gun with arrays and no curves: old behaviour.
	var g := GunData.new()
	g.gun_id = "fallback"
	g.display_name = "Fallback"
	g.base_damage = 10.0
	g.recoil_pattern_pitch_deg = PackedFloat32Array([0.2, 0.25])
	g.recoil_pattern_yaw_deg = PackedFloat32Array([0.01, -0.01])
	assert_almost_eq(g.recoil_offset_for_shot(0).x, 0.2, EPS)
	assert_almost_eq(g.recoil_offset_for_shot(9).x, 0.25, EPS,
		"past-the-end holds last array entry")
	assert_almost_eq(g.recoil_recovery_rate_at(3.0), 6.0, EPS,
		"no recovery curve = flat default rate")
	# Curve-only gun: curves drive, empty arrays are valid.
	g.recoil_pattern_pitch_deg = PackedFloat32Array()
	g.recoil_pattern_yaw_deg = PackedFloat32Array()
	g.recoil_vertical_curve = RecoilCurves.curve_from_values(
		PackedFloat32Array([0.3, 0.4]))
	g.recoil_horizontal_curve = RecoilCurves.curve_from_values(
		PackedFloat32Array([-0.05, 0.05]))
	assert_eq(g.validate().size(), 0,
		"curve-only gun validates: %s" % [g.validate()])
	assert_almost_eq(g.recoil_offset_for_shot(1).x, 0.4, EPS)
	assert_almost_eq(g.recoil_offset_for_shot(9).y, 0.05, EPS,
		"past-the-end holds last curve point")

func test_attachment_scaling_scales_curves_without_touching_stock() -> void:
	var ak := GunData.load_for_kind(WeaponDefs.WeaponKind.AK)
	var stock_first := ak.recoil_vertical_curve.sample(0.0)
	var stats := ak.to_stats()
	stats["recoil_vertical"] = ak.viewmodel_kick_rot.x * 0.5
	stats["recoil_horizontal"] = ak.viewmodel_kick_rot.y * 2.0
	var tuned := GunData.from_stats(ak, stats)
	for i in 12:
		var oracle := _array_offset(ak, i)
		var step := tuned.recoil_offset_for_shot(i)
		assert_almost_eq(step.x, oracle.x * 0.5, EPS,
			"tuned pitch shot %d halved" % i)
		assert_almost_eq(step.y, oracle.y * 2.0, EPS,
			"tuned yaw shot %d doubled" % i)
	assert_almost_eq(ak.recoil_vertical_curve.sample(0.0), stock_first,
		EPS, "stock curve not mutated by tuning")
	assert_ne(tuned.recoil_vertical_curve, ak.recoil_vertical_curve,
		"tuned gun owns its curve copy")

func test_validate_flags_bad_recovery_curve() -> void:
	var g := GunData.load_for_kind(WeaponDefs.WeaponKind.AK).duplicate() \
		as GunData
	var bad := Curve.new()
	bad.min_value = -5.0
	bad.max_value = 5.0
	bad.max_domain = 1.0
	bad.add_point(Vector2(0.0, -1.0))
	bad.add_point(Vector2(1.0, 6.0))
	g.recoil_recovery_curve = bad
	assert_gt(g.validate().size(), 0, "negative recovery rate flagged")

func test_combat_spray_recovers_through_curves() -> void:
	# In-situ: fire a spray, stop, offset recovers to zero and the
	# pattern index resets — same end state as pre-curve combat.
	var movement := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	movement.add_child(shape)
	add_child_autofree(movement)
	var combat := PlayerCombat.new()
	combat.movement = movement
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	add_child_autofree(cam)
	combat.fps_camera = cam
	add_child_autofree(combat)
	var ak := GunData.load_for_kind(WeaponDefs.WeaponKind.AK) \
		.duplicate() as GunData
	ak.mag_size = 500
	combat.tuned_guns[WeaponDefs.WeaponKind.AK] = ak
	combat.ammo_in_mag = 500
	for i in 5:
		combat.try_fire(true, i == 0)
		combat._process(ak.interval_secs())
	assert_gt(combat._recoil_offset.length(), 0.5,
		"spray accumulated ray offset %.2f deg"
		% combat._recoil_offset.length())
	var t := 0.0
	while t < 3.0 and combat._recoil_offset.length() > 0.0:
		combat._process(1.0 / 60.0)
		t += 1.0 / 60.0
	assert_eq(combat._recoil_offset, Vector2.ZERO, "fully recovered")
	assert_eq(combat._shot_index, 0, "spray index reset")
	assert_eq(combat._recoil_recovery_elapsed, 0.0,
		"recovery clock reset")

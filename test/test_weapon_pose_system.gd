## WeaponPoseSystem validation (Patrick 2026-12-20): single base
## pose per weapon, all FPV states derived, spring not lerp,
## compose moving+strafing+firing+ADS with no double offsets,
## OneShot envelope no pop.
extends GutTest

const _WPS = preload("res://scripts/weapon_pose_system.gd")

func test_spring_critical_no_overshoot_any_dt() -> void:
	for dt in [1.0 / 240.0, 1.0 / 60.0, 1.0 / 20.0, 0.1]:
		var x := 0.0
		var v := 0.0
		for i in range(int(2.0 / dt)):
			var s := _WPS.spring_critical(x, v, 1.0, 10.0, dt)
			x = s.x
			v = s.y
			assert_true(x <= 1.0001, "no overshoot dt=%f x=%f" % [dt, x])
		assert_almost_eq(x, 1.0, 0.01, "settles dt=%f" % dt)

func test_spring_frame_rate_independent() -> void:
	var results: Array = []
	for dt in [1.0 / 120.0, 1.0 / 60.0, 1.0 / 30.0]:
		var x := 0.0
		var v := 0.0
		for i in range(int(0.3 / dt)):
			var s := _WPS.spring_critical(x, v, 1.0, 10.0, dt)
			x = s.x
			v = s.y
		results.append(x)
	assert_almost_eq(results[0], results[2], 0.02, "120Hz vs 30Hz agree")

func test_partition_no_double_offsets() -> void:
	# Moving+strafing+firing at full ADS: sprint/tac/bob/breathing/
	# hip-fire all suppressed, ads exactly 1 — nothing double-applies.
	var w := _WPS.partition(1.0, 1.0, 1.0)
	assert_eq(w["ads"], 1.0)
	assert_eq(w["sprint"], 0.0)
	assert_eq(w["tac"], 0.0)
	assert_eq(w["bob"], 0.0)
	assert_eq(w["hip_fire"], 0.0)
	# Hip sprint: sprint full, tac suppressed by sprint.
	var w2 := _WPS.partition(0.0, 1.0, 1.0)
	assert_eq(w2["sprint"], 1.0)
	assert_eq(w2["tac"], 0.0)
	assert_eq(w2["bob"], 1.0)
	# Half ADS halves the suppressed channels, never exceeds 1 total
	# for ads+sprint.
	var w3 := _WPS.partition(0.5, 1.0, 0.0)
	assert_true(w3["ads"] + w3["sprint"] <= 1.0001)

func test_oneshot_envelope_no_pop() -> void:
	assert_eq(_WPS.oneshot_envelope(0.0), 0.0)
	assert_eq(_WPS.oneshot_envelope(1.0), 0.0)
	assert_eq(_WPS.oneshot_envelope(0.5), 1.0)
	# Endpoint slope ~0: first/last steps are tiny vs mid-attack.
	var first := _WPS.oneshot_envelope(0.01)
	var mid := _WPS.oneshot_envelope(0.10) \
		- _WPS.oneshot_envelope(0.09)
	assert_true(first < mid, "soft attack, no pop")
	var last := _WPS.oneshot_envelope(0.99)
	assert_true(last < 0.01, "soft release, no pop")

func test_recoil_curve_decay() -> void:
	var c := _WPS.default_recoil_curve()
	assert_almost_eq(_WPS.recoil_decay(c, 0.0, 0.35), 1.0, 0.001)
	assert_eq(_WPS.recoil_decay(c, 0.35, 0.35), 0.0)
	assert_eq(_WPS.recoil_decay(c, 9.0, 0.35), 0.0)
	var prev := 1.0
	for i in range(1, 20):
		var w := _WPS.recoil_decay(c, 0.35 * i / 20.0, 0.35)
		assert_true(w <= prev + 0.001, "monotonic decay")
		prev = w
	# Null curve falls back, still bounded.
	assert_true(_WPS.recoil_decay(null, 0.1, 0.35) > 0.0)

func test_breathing_bounded_and_bob_phase() -> void:
	for i in range(2000):
		assert_true(absf(_WPS.breathing(i * 0.05)) <= 1.0001)
	var bob := _WPS.stride_bob(PI * 0.5, 0.02)
	assert_almost_eq(bob.y, 0.0, 0.001, "footfall dip zero crossing")
	assert_true(_WPS.stride_bob(PI * 0.25, 0.02).y > 0.0)

func test_gun_data_base_pose_defaults_preserve_approved_pose() -> void:
	var g := GunData.new()
	assert_eq(g.base_pose_pos, Vector3(0.09, -0.12, -0.44))
	assert_eq(g.ads_pose_pos, Vector3(0.0, -0.175, -0.40))
	var r := WeaponResource.from_gun_data(g, 0)
	assert_eq(r.base_pose_pos, g.base_pose_pos)
	assert_eq(r.recoil_decay_secs, g.recoil_decay_secs)

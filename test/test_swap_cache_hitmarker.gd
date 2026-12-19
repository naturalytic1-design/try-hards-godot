## Swap stutter + AAA hit confirmation (Patrick 2026-12-17).
## Swap: pose JSON + clip library bake once at build (prewarm),
## repeat swaps do zero file IO / zero library bakes.
## Hitmarker: drawn ticks, white/orange-red/red, never yellow/gold.
extends GutTest

func test_swap_caches_prewarm_and_repeat_swaps_are_free() -> void:
	var rig := TryHardsFpvBsRig.new()
	add_child_autofree(rig)
	await wait_frames(2)
	# Prewarm baked every pose gun at build.
	for vid in TryHardsFpvBsRig.POSE_DATA_PATHS.keys():
		assert_true(rig._library_cache.has(vid), "library prewarmed: " + vid)
		assert_true(rig._pose_cache.has(vid), "pose prewarmed: " + vid)
	var loads: int = rig.perf_pose_loads
	var bakes: int = rig.perf_library_bakes
	assert_true(loads <= 3, "pose files read once each at build")
	# Hammer swaps like a player YY-ing: no new IO, no new bakes.
	for i in 6:
		assert_true(rig.set_weapon_viewmodel("madson_d9"))
		assert_true(rig.set_weapon_viewmodel("colt_1911"))
		assert_true(rig.set_weapon_viewmodel("car15"))
	assert_eq(rig.perf_pose_loads, loads, "repeat swaps read no pose files")
	assert_eq(rig.perf_library_bakes, bakes, "repeat swaps bake no libraries")
	assert_eq(rig.weapon_viewmodel_id, "car15")

func test_hitmarker_variants_no_yellow() -> void:
	var hm := Hitmarker.new()
	add_child_autofree(hm)
	hm.set_variant(false, false)
	assert_eq(hm.color, Hitmarker.COL_BODY, "body hit white")
	assert_false(hm.show_dot)
	hm.set_variant(true, false)
	assert_eq(hm.color, Hitmarker.COL_HEADSHOT, "headshot orange-red")
	assert_true(hm.color.g < 0.6, "headshot is not yellow/gold")
	hm.set_variant(false, true)
	assert_eq(hm.color, Hitmarker.COL_KILL, "kill red")
	assert_true(hm.show_dot, "kill shows centre dot")
	for col in [Hitmarker.COL_BODY, Hitmarker.COL_HEADSHOT, Hitmarker.COL_KILL,
			FeelDamageNumbers.COL_HEADSHOT, FeelDamageNumbers.COL_KILL]:
		assert_false(col.r > 0.9 and col.g > 0.7 and col.b < 0.4,
			"no yellow/gold in hit feedback palette")


func test_hitmarker_is_very_small_and_star_arms_bob() -> void:
	var hm := Hitmarker.new()
	add_child_autofree(hm)
	hm.set_variant(false, false)
	assert_true(hm.gap + hm.tick_len <= 13.5, "body hitmarker radius stays small (Patrick 2026-12-19: was meh/invisible at low fps)")
	hm.set_variant(false, true)
	assert_true(hm.gap + hm.tick_len <= 15.5, "kill hitmarker radius stays small")
	hm.set_variant(false, false)
	hm.hit_pulse(true)
	hm._pulse_t = Hitmarker.PULSE_SECS * 0.0625
	var first: Array[float] = []
	for arm in 4:
		first.append(hm.star_arm_bob(arm))
	assert_true(first.max() - first.min() > 1.5,
		"star arms are phase-offset up/down, not one static block")
	hm._pulse_t = Hitmarker.PULSE_SECS * 0.1875
	assert_true(absf(hm.star_arm_bob(1) - first[1]) > 0.5,
		"star arm motion changes through the pulse")
	hm.clear_hit()
	assert_eq(hm.star_arm_bob(0), 0.0, "bob stops when feedback clears")

func test_hitmarker_pulse_is_fast_snap() -> void:
	# Patrick 2026-12-17: previous 70ms morph / 300ms pulse read slow.
	assert_true(Hitmarker.MORPH_SECS <= 0.03, "morph snaps in ~2 frames")
	assert_true(Hitmarker.PULSE_SECS <= 0.24, "pulse life is a snap, not a breath")
	assert_true(Hitmarker.HOLD_SECS >= 0.30, "X hold readable at 15 fps (~5 frames)")
	var hm := Hitmarker.new()
	add_child_autofree(hm)
	hm.hit_pulse()
	hm._process(1.0 / 60.0)
	hm._process(1.0 / 60.0)
	assert_true(hm.morph >= 0.99, "X reached within 2 frames at 60 fps")

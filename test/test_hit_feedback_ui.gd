## Hit feedback pop (crosshair/hitmarker, one Hitmarker control):
## fast pop inside 80-150 ms, distinct body/headshot/kill size,
## rapid hits stack intensity instead of restarting weaker, then
## shrink/fade back to the resting X. Body white, headshot
## orange-red, kill red — never yellow. Settings styles,
## customisation and bloom must survive the pop untouched.
extends GutTest

func _hm(headshot: bool, killed: bool) -> Hitmarker:
	var hm := Hitmarker.new()
	add_child_autofree(hm)
	hm.set_variant(headshot, killed)
	hm.hit_pulse()
	return hm

func test_pop_envelope_inside_80_to_150ms_and_distinct() -> void:
	for rank in 3:
		assert_between(Hitmarker.POP_SECS[rank], 0.08, 0.15,
			"pop total feel inside 80-150 ms, rank %d" % rank)
	assert_lt(Hitmarker.POP_SECS[0], Hitmarker.POP_SECS[1], "head pop outlasts body")
	assert_lt(Hitmarker.POP_SECS[1], Hitmarker.POP_SECS[2], "kill pop outlasts head")
	assert_lt(Hitmarker.POP_AMP[0], Hitmarker.POP_AMP[1], "head pop bigger than body")
	assert_lt(Hitmarker.POP_AMP[1], Hitmarker.POP_AMP[2], "kill pop bigger than head")
	# Resting size is distinct too, and colours stay in palette.
	var sizes: Array[float] = []
	for pair in [[false, false], [true, false], [false, true]]:
		var hm := Hitmarker.new()
		add_child_autofree(hm)
		hm.set_variant(pair[0], pair[1])
		sizes.append(hm.gap + hm.tick_len)
		assert_false(hm.color.r > 0.9 and hm.color.g > 0.7 and hm.color.b < 0.4,
			"no yellow/gold in any variant")
	assert_lt(sizes[0], sizes[1], "headshot mark bigger than body")
	assert_lt(sizes[1], sizes[2], "kill mark bigger than headshot")

func test_single_pop_lands_fast_then_shrinks_to_rest() -> void:
	# Each variant: full amplitude on the hit frame, monotonic
	# shrink, exactly back to rest at its POP_SECS, X still held.
	for rank in 3:
		var hm := _hm(rank == 1, rank == 2)
		assert_almost_eq(hm.pop_intensity(), Hitmarker.POP_AMP[rank], 0.0001,
			"pop lands at full amplitude on the hit frame, rank %d" % rank)
		var prev := hm.pop_scale()
		var steps := int(round(Hitmarker.POP_SECS[rank] / 0.005))
		for i in steps:
			hm._process(0.005)
			assert_lte(hm.pop_scale(), prev + 0.0001,
				"pop only shrinks after landing, rank %d" % rank)
			prev = hm.pop_scale()
		assert_almost_eq(hm.pop_scale(), 1.0, 0.001,
			"pop fully shrunk/faded by %s s, rank %d" % [Hitmarker.POP_SECS[rank], rank])
		assert_false(hm.pop_active(), "pop over, rank %d" % rank)
		assert_true(hm.is_morphed(),
			"X still held at resting size after the pop, rank %d" % rank)

func test_rapid_hits_stack_intensity_not_restart() -> void:
	var hm := _hm(false, false)
	hm._process(0.045) # half the body pop gone
	var before := hm.pop_intensity()
	assert_almost_eq(before, Hitmarker.POP_AMP[0] * 0.5, 0.001)
	hm.set_variant(false, false)
	hm.hit_pulse()
	assert_gt(hm.pop_intensity(), before, "second hit adds, never cancels")
	assert_gt(hm.pop_intensity(), Hitmarker.POP_AMP[0],
		"stacked pop is hotter than a lone first hit")
	# Sustained fire saturates at the cap instead of growing forever.
	for i in 10:
		hm.set_variant(false, false)
		hm.hit_pulse()
	assert_almost_eq(hm.pop_intensity(), Hitmarker.POP_AMP_CAP, 0.0001,
		"stacking caps out")
	hm._process(1.0)
	assert_almost_eq(hm.pop_scale(), 1.0, 0.0001, "stacked pop still settles")

func test_weaker_hit_never_restarts_kill_pop_weaker() -> void:
	var hm := _hm(false, true)
	hm._process(0.05)
	var before := hm.pop_intensity()
	assert_gt(before, Hitmarker.POP_AMP[0], "kill pop still above a body pop")
	hm.set_variant(false, false) # body hit lands mid-kill-pop
	hm.hit_pulse()
	assert_eq(hm.color, Hitmarker.COL_KILL, "kill red not downgraded mid-pop")
	assert_true(hm.show_dot, "kill dot stays mid-pop")
	assert_almost_eq(hm.tick_len, 86.0, 0.0001, "kill star size not shrunk to body")
	assert_gt(hm.pop_intensity(), before, "body hit stacks onto the kill pop")
	# Once the pop is over, the next body hit is a normal body hit.
	hm._process(1.0)
	hm.set_variant(false, false)
	hm.hit_pulse()
	assert_eq(hm.color, Hitmarker.COL_BODY, "body white again after pop ends")
	assert_almost_eq(hm.pop_intensity(), Hitmarker.POP_AMP[0], 0.0001)

func test_stronger_hit_upgrades_mid_pop() -> void:
	var hm := _hm(false, false)
	hm._process(0.03)
	hm.set_variant(true, false)
	hm.hit_pulse()
	assert_eq(hm.color, Hitmarker.COL_HEADSHOT, "headshot upgrades at once")
	assert_gt(hm.pop_intensity(), Hitmarker.POP_AMP[1],
		"upgrade stacks on the live body intensity")
	hm.set_variant(false, true)
	hm.hit_pulse()
	assert_eq(hm.color, Hitmarker.COL_KILL, "kill upgrades at once")
	assert_true(hm.show_dot)

func test_styles_customisation_and_bloom_survive_pop() -> void:
	var hm := Hitmarker.new()
	add_child_autofree(hm)
	hm.apply_customisation(Color(0, 0.9, 1), 1.6, 6.0, false, false, 1) # X only
	hm.set_bloom_px(12.0)
	hm.set_variant(true, false)
	hm.hit_pulse()
	assert_gt(hm.pop_scale(), 1.0, "X-only style still pops")
	hm._process(1.0)
	assert_almost_eq(hm.size_scale, 1.6, 0.0001, "size customisation intact")
	assert_almost_eq(hm.gap_extra, 6.0, 0.0001, "gap customisation intact")
	assert_almost_eq(hm.bloom_px, 12.0, 0.0001, "bloom readout intact")
	assert_false(hm.dot_enabled)
	assert_false(hm.outline_enabled)
	# Plus style: crosshair pops + flashes, never morphs to X.
	hm.apply_customisation(Color.WHITE, 1.0, 0.0, true, true, 2)
	hm.set_variant(true, false)
	hm.hit_pulse(true)
	assert_false(hm.is_morphed(), "plus style stays a crosshair")
	assert_gt(hm.pop_scale(), 1.0, "plus style crosshair still pops")
	hm._process(1.0)
	assert_almost_eq(hm.pop_scale(), 1.0, 0.0001, "plus pop fades out")
	# Off style: no pop, no morph; switching off mid-pop cancels it.
	hm.apply_customisation(Color.WHITE, 1.0, 0.0, true, true, 0)
	hm.set_variant(false, true)
	hm.hit_pulse()
	assert_true(hm.pop_active())
	hm.apply_customisation(Color.WHITE, 1.0, 0.0, true, true, 3)
	assert_false(hm.pop_active(), "off style cancels a live pop")
	hm.hit_pulse()
	assert_false(hm.pop_active(), "off style never pops")

func test_clear_hit_resets_pop_and_variant() -> void:
	var hm := _hm(false, true)
	assert_true(hm.pop_active())
	hm.clear_hit()
	assert_false(hm.pop_active(), "clear ends the pop")
	assert_almost_eq(hm.pop_scale(), 1.0, 0.0001)
	assert_eq(hm.color, Hitmarker.COL_BODY, "clear settles back to body white")
	assert_false(hm.show_dot)
	hm._process(Hitmarker.MORPH_SECS)
	assert_false(hm.is_morphed(), "clear settles back to the + crosshair")

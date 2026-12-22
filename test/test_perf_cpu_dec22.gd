## CPU perf wave 2026-12-22: perception partial-selection + cone
## dot test, off-screen animation culling, pooled-effect descendant
## cache + 30 Hz CPU particles + decal/blood retire throttle,
## combat cancel-table signature cache, bot spawn-hide process off.
## Counts/flags only — phone FPS is Patrick's playtest, not this.
extends GutTest

func _bare_bot(pos: Vector3) -> BotController:
	var bot := BotController.new()
	bot.collision_layer = 2
	bot.collision_mask = 1
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(shape)
	bot.init_bot(BotController.BotPattern.WALK, pos, 0.0)
	add_child_autofree(bot)
	return bot

func _opponent(bot: BotController, pos: Vector3, id: String) -> Node3D:
	var body := Node3D.new()
	body.position = pos
	add_child_autofree(body)
	bot.add_opponent(body, null, id)
	return body

# --- Perception: nearest-6 + player selection, no sort ----------------

func test_perception_cap_picks_nearest_six_plus_player() -> void:
	var bot := _bare_bot(Vector3.ZERO)
	# 9 opponents in front (-Z is aim at yaw 0), 3..27 m; the player
	# is the FARTHEST and must still be rayed (always-pick rule).
	for i in 9:
		_opponent(bot, Vector3(0.0, 0.0, -3.0 - 3.0 * i), "bot-%d" % i)
	_opponent(bot, Vector3(0.0, 0.0, -40.0), "local")
	bot._perception_timer = 0.0
	bot._perceive(0.016)
	var picked := 0
	var visible := 0
	for entry in bot._opponents:
		if bool(entry.get("los_pick", false)):
			picked += 1
		if bool(entry["visible"]):
			visible += 1
	print("[PERF-CPU] perception picked=%d visible=%d of %d opponents" % [
		picked, visible, bot._opponents.size()])
	assert_eq(picked, BotController.PERCEPTION_LOS_CAP + 1,
		"nearest 6 + player picked for LOS rays")
	assert_eq(visible, picked,
		"open ground: every picked opponent visible, unpicked not rayed")
	# The three farthest bots (21/24/27 m) are the unpicked ones.
	for entry in bot._opponents:
		var d := float(entry["dist"])
		if String(entry["id"]) != "local" and d > 19.0:
			assert_false(bool(entry.get("los_pick", false)),
				"far opponent %s at %.0f m not rayed" % [entry["id"], d])

func test_perception_cone_dot_threshold_matches_110_deg() -> void:
	# 54 deg off-axis: inside the 110 deg cone. 56 deg: outside.
	for deg in [54.0, 56.0]:
		var bot := _bare_bot(Vector3.ZERO)
		var a := deg_to_rad(deg)
		_opponent(bot, Vector3(sin(a) * 10.0, 0.0, -cos(a) * 10.0), "local")
		bot._perception_timer = 0.0
		bot._perceive(0.016)
		assert_eq(bool(bot._opponents[0]["visible"]), deg < 55.0,
			"opponent at %.0f deg visible=%s" % [deg, str(deg < 55.0)])
	assert_almost_eq(BotController.VIEW_COS_HALF,
		cos(deg_to_rad(BotController.VIEW_FOV_DEG * 0.5)), 0.000001,
		"cone constant is cos(half-FOV)")

func test_bot_spawn_hide_disables_process() -> void:
	var bot := _bare_bot(Vector3.ZERO)
	bot.visible = false
	bot._hide_frames = 1
	bot.set_process(true)
	bot._process(0.016)
	assert_true(bot.visible, "bind-pose hide lifts after 2 frames")
	assert_false(bot.is_processing(),
		"no per-frame _process callback for the bot's whole life")

# --- Off-screen animation culling --------------------------------------

func test_offscreen_bot_drops_to_far_tier_and_restores() -> void:
	FeelAdaptiveQuality.current_level = 2
	WorldModel.bot_count = 4
	var wm := WorldModel.new()
	add_child_autofree(wm)
	assert_eq(wm.update_lod(5.0, true), 0, "close + on screen: full rate")
	assert_eq(wm.update_lod(5.0, false), 2,
		"close but off screen: far pose rate (update culling)")
	assert_eq(wm.update_lod(5.0, false), 2, "still culled")
	assert_eq(wm.update_lod(5.0, true), 0,
		"re-entering view restores full rate immediately (no hysteresis pin)")
	assert_eq(wm.update_lod(60.0, false), 2, "far + off screen: far")
	assert_eq(wm.update_lod(60.0, true), 2, "far + on screen: still far")
	# Measured pose ticks: 60 frames off-screen at far tier vs full.
	wm.update_lod(5.0, false)
	var before := wm.anim_ticks()
	for i in 60:
		wm.tick_animation(1.0 / 60.0)
	var culled_ticks := wm.anim_ticks() - before
	wm.update_lod(5.0, true)
	before = wm.anim_ticks()
	for i in 60:
		wm.tick_animation(1.0 / 60.0)
	var full_ticks := wm.anim_ticks() - before
	print("[PERF-CPU] anim ticks/s off-screen=%d full=%d" % [culled_ticks, full_ticks])
	assert_between(culled_ticks, 13, 17, "~15 pose ticks/s off-screen")
	assert_eq(full_ticks, 60, "60 pose ticks/s on screen close")
	FeelAdaptiveQuality.current_level = 1

# --- Effects: particle sim rate, descendant cache, retire throttle -----

func test_effect_pools_simulate_at_30hz() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	for pool in [fx._spark_pool, fx._death_pool, fx._smoke_pool,
			fx._cloud_pool, fx._burst_pool, fx._footstep_pool]:
		assert_false(pool.is_empty(), "pool built")
		for p in pool:
			assert_eq(p.fixed_fps, 30,
				"CPUParticles3D sim capped at 30 Hz (Compatibility-safe)")
			assert_false(p is GPUParticles3D, "no GPU particles")

func test_effect_activate_deactivate_cached_descendants() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	var node: Node3D = fx._flash_pool[0]
	assert_gt(node.get_child_count(), 0, "flash pool node has children")
	EffectsManager._activate(node)
	for child in node.get_children():
		assert_eq(child.process_mode, Node.PROCESS_MODE_INHERIT,
			"activate wakes children")
	var cached: Array = EffectsManager._descendants(node)
	assert_same(EffectsManager._descendants(node), cached,
		"descendant list resolved once, then cached (no find_children per shot)")
	EffectsManager._deactivate(node)
	assert_false(node.visible, "deactivate hides")
	for child in node.get_children():
		assert_eq(child.process_mode, Node.PROCESS_MODE_DISABLED,
			"deactivate sleeps children")

func test_decal_retire_throttled_but_exact_on_large_step() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	fx.impact_decal(Vector3.ZERO, Vector3.UP)
	var idx := (fx._decal_next + fx._decal_pool.size() - 1) % fx._decal_pool.size()
	assert_gt(fx._decal_timers[idx], 0.0, "decal live")
	fx._decal_timers[idx] = 0.30
	fx._process(0.1)
	fx._process(0.1)
	assert_almost_eq(fx._decal_timers[idx], 0.30, 0.001,
		"decal slots not scanned every frame (4 Hz retire)")
	fx._process(0.1) # accumulator hits 0.3 >= 0.25: scan retires it
	assert_lte(fx._decal_timers[idx], 0.0, "decal retired on the 4 Hz scan")
	assert_false(fx._decal_pool[idx].visible, "retired decal hidden")
	# Blood-only liveness: _any_live must see blood timers (it did not
	# before this wave, so the manager could sleep with blood live).
	fx._blood_timers[0] = 5.0
	assert_true(fx._any_live(), "blood timer keeps the manager awake")
	fx._blood_timers[0] = 0.0

# --- Combat cancel-table signature cache --------------------------------

func test_cancel_signature_cache_still_cancels_on_change() -> void:
	var movement := PlayerMovement.new()
	add_child_autofree(movement)
	var c := PlayerCombat.new()
	c.movement = movement
	add_child_autofree(c)
	c.ammo_in_mag = 5
	c.start_reload()
	movement.state = PlayerMovement.State.SPRINT
	c._update_sprint_lowered()
	assert_true(c.is_reloading, "regular sprint + reload legal")
	var runs := PlayerCombat.perf_cancel_table_runs
	c._update_sprint_lowered() # unchanged signature: cached skip
	assert_true(c.is_reloading, "cached frame changes nothing")
	assert_eq(PlayerCombat.perf_cancel_table_runs, runs,
		"unchanged signature: zero ActionCancel table evaluations")
	movement.state = PlayerMovement.State.TAC_SPRINT
	c._update_sprint_lowered()
	assert_false(c.is_reloading,
		"signature change re-runs the table: tac sprint cancels reload")

## CPU perf emergency 2026-12-23 (FPS8 flagship, 20 bots
## process 30 ms / physics 37 ms): physics catch-up cap 2,
## bot brain 30 Hz always (20 Hz >12) phase-locked to slot,
## LOD drive throttle, anim point-table + guarded-set caches,
## HUD context scans 10 Hz, audio/combat change-only writes.
## Counts only — phone FPS is Patrick's playtest, not this.
extends GutTest

func _bare_bot(pos: Vector3, slot: int) -> BotController:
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
	bot.set_perception_phase(slot)
	add_child_autofree(bot)
	bot.set_physics_process(false)
	bot.set_process(false)
	return bot

func test_physics_catchup_cap_is_two() -> void:
	assert_eq(int(ProjectSettings.get_setting(
		"physics/common/max_physics_steps_per_frame", -1)), 2,
		"project cap 2 (death-spiral guard)")

func test_brain_rate_30hz_always_20hz_full_lobby() -> void:
	assert_eq(BotController.think_interval_for(0), 2, "0 bots: 30 Hz")
	assert_eq(BotController.think_interval_for(4), 2,
		"default 4 bots: 30 Hz (was 60)")
	assert_eq(BotController.think_interval_for(12), 2, "12 bots: 30 Hz")
	assert_eq(BotController.think_interval_for(13), 3, "13 bots: 20 Hz")
	assert_eq(BotController.think_interval_for(20), 3, "20 bots: 20 Hz")

func test_brain_thinks_halved_and_phase_spread_at_4_bots() -> void:
	WorldModel.bot_count = 4
	var bots: Array = []
	for i in 4:
		bots.append(_bare_bot(Vector3(float(i) * 5.0, 0.9, 0.0), i))
	# Warmup: first think is immediate for every bot.
	for bot in bots:
		bot._physics_process(1.0 / 60.0)
	var before: Array = []
	for bot in bots:
		before.append(bot._frame_tick)
	# Per-tick think counts: phase-locked slots must never think
	# all 4 on one tick (the old reset synchronised the lobby).
	var max_simul := 0
	for t in 120:
		var prev: Array = []
		for bot in bots:
			prev.append(bot._frame_tick)
		for bot in bots:
			bot._physics_process(1.0 / 60.0)
		var simul := 0
		for i in 4:
			if bots[i]._frame_tick > prev[i]:
				simul += 1
		max_simul = maxi(max_simul, simul)
	var thinks := 0
	for i in 4:
		thinks += bots[i]._frame_tick - before[i]
	print("[PERF-CPU-DEC23] 4 bots thinks/120 ticks=%d max_simul=%d" % [
		thinks, max_simul])
	assert_eq(thinks, 240, "30 Hz: 60 thinks/bot over 120 ticks (was 480)")
	assert_lte(max_simul, 2, "slot phases spread thinks, no 4-bot spike")
	WorldModel.bot_count = 4

func test_anim_point_tables_cached() -> void:
	var ca := CharacterAnimation.new()
	add_child_autofree(ca)
	var builds := CharacterAnimation.perf_points_builds
	var first := ca._crouch_points()
	for i in 100:
		assert_same(ca._crouch_points(), first, "crouch table cached")
		ca._prone_points()
	assert_lte(CharacterAnimation.perf_points_builds - builds, 2,
		"one build per table, then cache hits (was rebuild per tick)")

func test_guarded_set_cache_skips_unchanged() -> void:
	var ca := CharacterAnimation.new()
	add_child_autofree(ca)
	var tree := AnimationTree.new()
	ca.add_child(tree)
	ca.anim_tree = tree
	var sets := CharacterAnimation.perf_guarded_sets
	ca._set_guarded("parameters/test_amount", 0.5)
	ca._set_guarded("parameters/test_amount", 0.5005) # inside epsilon
	ca._set_guarded("parameters/test_amount", 0.5)
	assert_eq(CharacterAnimation.perf_guarded_sets - sets, 1,
		"unchanged value: one tree set, no get() traversal")
	ca._set_guarded("parameters/test_amount", 0.75)
	assert_eq(CharacterAnimation.perf_guarded_sets - sets, 2,
		"changed value writes again")

func test_drive_throttle_matches_lod_tier() -> void:
	var movement := PlayerMovement.new()
	add_child_autofree(movement)
	var ca := CharacterAnimation.new()
	movement.add_child(ca)
	movement.character_anim = ca
	# Far tier: drive every 4th tick (pose/state unchanged).
	ca.perf_lod_tier = 2
	var calls := PlayerMovement.perf_drive_calls
	var skips := PlayerMovement.perf_drive_skips
	for i in 40:
		movement._drive_anim()
	var far_calls := PlayerMovement.perf_drive_calls - calls
	print("[PERF-CPU-DEC23] far-tier drive calls/40 ticks=%d skips=%d" % [
		far_calls, PlayerMovement.perf_drive_skips - skips])
	assert_between(far_calls, 9, 12, "~15 Hz drive at far tier (was 40)")
	# Owner tier: full rate, never throttled.
	ca.perf_lod_tier = 0
	calls = PlayerMovement.perf_drive_calls
	for i in 10:
		movement._drive_anim()
	assert_eq(PlayerMovement.perf_drive_calls - calls, 10,
		"tier 0 (owner/close) drives every tick")

func test_can_fire_resolve_cached_by_signature() -> void:
	var movement := PlayerMovement.new()
	add_child_autofree(movement)
	var c := PlayerCombat.new()
	c.movement = movement
	add_child_autofree(c)
	c.ammo_in_mag = 5
	var resolves := PlayerCombat.perf_fire_resolves
	for i in 30:
		c.can_fire()
	assert_lte(PlayerCombat.perf_fire_resolves - resolves, 1,
		"held trigger: one ActionCancel resolve, not one per tick")
	movement.state = PlayerMovement.State.TAC_SPRINT
	c.can_fire()
	assert_eq(PlayerCombat.perf_fire_resolves - resolves, 2,
		"signature change re-resolves same tick")

func test_hud_context_scans_throttled_to_10hz() -> void:
	var ui := TouchUI.new()
	add_child_autofree(ui)
	var c := PlayerCombat.new()
	add_child_autofree(c)
	ui.combat = c
	var scans := TouchUI.perf_context_scans
	for i in 60: # one second of frames
		ui._tick_low_hp(1.0 / 60.0)
	var rounds := TouchUI.perf_context_scans - scans
	print("[PERF-CPU-DEC23] HUD context scans/60 frames=%d" % rounds)
	assert_between(rounds, 9, 12, "~10 Hz context scans (was 60)")

func test_audio_duck_writes_change_only() -> void:
	var am := TryHardsAudioManager.new()
	add_child_autofree(am)
	am._ensure_duck_effects()
	var applies := TryHardsAudioManager.perf_duck_applies
	for i in 60:
		am.advance_duck(1.0 / 60.0) # envelopes idle at 0
	assert_lte(TryHardsAudioManager.perf_duck_applies - applies, 1,
		"idle envelopes: no per-frame bus gain writes")
	am.trigger_duck(1.0, 0.12)
	am.advance_duck(1.0 / 60.0)
	assert_gt(TryHardsAudioManager.perf_duck_applies - applies, 1,
		"envelope move writes again")

## ENGINE-SPEC §7 / §10 (Step 5) — bot perception + pipeline parity,
## measured headless: vision cone, recognition delay by distance
## and tier, occlusion, hearing radii, 8 s memory + search,
## GunData damage/RPM/reload through the shared pipeline, movement
## speeds from the player table, cover, ladder, and a 4-bot soak.
extends GutTest

const DT := 1.0 / 60.0

func _make_floor() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300.0, 1.0, 300.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(shape)
	add_child_autofree(body)

func _make_wall(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	add_child_autofree(body)

func _capsule(parent: Node3D) -> void:
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	parent.add_child(shape)

## Idle player: movement + combat + §6 chest/head hitboxes.
func _make_player(pos: Vector3) -> Array:
	var m := PlayerMovement.new()
	m.collision_layer = 2
	m.collision_mask = 1
	_capsule(m)
	m.position = pos
	add_child_autofree(m)
	var c := PlayerCombat.new()
	c.name = "PlayerCombat"
	c.movement = m
	c.respawn_teleport = false
	c.respawn_delay_secs = 3.0
	m.add_child(c)
	for spec in [["chest", 1.25, 0.21, 0.7], ["head", 1.66, 0.13, 0.3],
			["abdomen", 0.85, 0.2, 0.5], ["limb", 0.4, 0.16, 0.7]]:
		var hb := Hitbox.new()
		hb.setup(spec[0], "bone_" + spec[0], m, c)
		var hs := CollisionShape3D.new()
		var hcap := CapsuleShape3D.new()
		hcap.radius = spec[2]
		hcap.height = spec[3]
		hs.shape = hcap
		hs.position = Vector3(0.0, spec[1], 0.0)
		hb.add_child(hs)
		m.add_child(hb)
	return [m, c]

func _make_bot(pos: Vector3, yaw_deg: float = 180.0,
		tier: int = BotDifficulty.Tier.NORMAL,
		gun: int = WeaponDefs.WeaponKind.AK) -> BotController:
	var bot := BotController.new()
	bot.collision_layer = 2
	bot.collision_mask = 1
	_capsule(bot)
	bot.init_bot(BotController.BotPattern.WALK, pos, yaw_deg, tier, gun)
	# §6 hitboxes (real bots get 11 from WorldModel over the rig;
	# bare test bots get chest/head so pipeline shots can land).
	for spec in [["chest", 1.25, 0.21, 0.7], ["head", 1.66, 0.13, 0.3],
			["abdomen", 0.85, 0.2, 0.5], ["limb", 0.4, 0.16, 0.7]]:
		var hb := Hitbox.new()
		hb.setup(spec[0], "bone_" + spec[0], bot, bot)
		var hs := CollisionShape3D.new()
		var hcap := CapsuleShape3D.new()
		hcap.radius = spec[2]
		hcap.height = spec[3]
		hs.shape = hcap
		hs.position = Vector3(0.0, spec[1], 0.0)
		hb.add_child(hs)
		bot.add_child(hb)
	add_child_autofree(bot)
	bot.set_seed(777)
	return bot

func _step(bot: BotController, frames: int) -> void:
	for i in range(frames):
		bot._physics_process(DT)
		if bot.combat != null:
			bot.combat._process(DT)

func _step_all(bots: Array, frames: int) -> void:
	for i in range(frames):
		for bot in bots:
			bot._physics_process(DT)
			bot.combat._process(DT)

# --- Vision cone + occlusion ------------------------------------------

func test_outside_cone_not_seen_inside_seen() -> void:
	_make_floor()
	var p := _make_player(Vector3.ZERO)
	# 70 deg off-axis: outside the 55 deg half-cone.
	var bot := _make_bot(Vector3(0.0, 0.9, -15.0), 180.0 - 70.0)
	bot.patrol_points = [Vector3(0.0, 0.0, -20.0)]
	bot.target_player = p[0]
	bot.target_combat = p[1]
	await get_tree().physics_frame
	_step(bot, 180)
	assert_false(bot.has_recognized_target(), "70 deg off-axis: outside 110 deg cone")
	# Turn the bot to face the player: recognised after the delay.
	bot.rotation.y = PI
	_step(bot, 120)
	assert_true(bot.has_recognized_target(), "dead ahead: recognised")

func test_recognition_delay_by_distance_and_tier() -> void:
	_make_floor()
	var results := {}
	for tier in [BotDifficulty.Tier.EASY, BotDifficulty.Tier.HARD]:
		for dist in [5.0, 40.0]:
			var p := _make_player(Vector3(0.0, 0.0, 0.0))
			var bot := _make_bot(Vector3(0.0, 0.9, -dist), 180.0, tier)
			bot.target_player = p[0]
			bot.target_combat = p[1]
			await get_tree().physics_frame
			var frames := 0
			while not bot.has_recognized_target() and frames < 300:
				_step(bot, 1)
				frames += 1
			results[[tier, dist]] = frames * DT
			bot.queue_free()
			(p[0] as Node).queue_free()
			await get_tree().physics_frame
	print("[STEP5] recognition s: easy5=%.2f easy40=%.2f hard5=%.2f hard40=%.2f" % [
		results[[BotDifficulty.Tier.EASY, 5.0]], results[[BotDifficulty.Tier.EASY, 40.0]],
		results[[BotDifficulty.Tier.HARD, 5.0]], results[[BotDifficulty.Tier.HARD, 40.0]]])
	assert_lt(results[[BotDifficulty.Tier.HARD, 5.0]],
		results[[BotDifficulty.Tier.EASY, 5.0]], "hard recognises faster than easy")
	assert_lt(results[[BotDifficulty.Tier.EASY, 5.0]],
		results[[BotDifficulty.Tier.EASY, 40.0]], "close recognised faster than far")
	assert_between(results[[BotDifficulty.Tier.EASY, 40.0]], 1.4, 1.8,
		"easy/far delay in de-tox band (1.8 base, Patrick 2026-12-17)")
	assert_between(results[[BotDifficulty.Tier.HARD, 5.0]], 0.55, 0.85,
		"hard/close delay in de-tox band (0.65 s recognition floor)")

# --- Hearing (§6 radii) ------------------------------------------------

func test_hearing_radii_boundaries() -> void:
	_make_floor()
	var cases := [
		# [kind, dist, heard]
		["gunshot", 100.0, true], ["gunshot", 130.0, false],
		["gunshot_suppressed", 100.0, false], ["gunshot_suppressed", 35.0, true],
		["footstep_walk", 15.0, true], ["footstep_walk", 25.0, false],
		["footstep_sprint", 30.0, true], ["footstep_crouch", 6.0, true],
		["footstep_crouch", 10.0, false], ["footstep_slide", 20.0, true],
		["reload", 12.0, true], ["reload", 20.0, false],
		["mantle", 10.0, true], ["mantle", 15.0, false],
	]
	for case in cases:
		var bot := _make_bot(Vector3.ZERO, 0.0)
		await get_tree().physics_frame
		AudioManager.emit_sound_event(case[0], Vector3(0.0, 0.0, -case[1]))
		var heard := bot.brain_state == BotController.BrainState.INVESTIGATE
		print("[STEP5] hear %s at %.0f m: %s (want %s)" % [case[0], case[1], heard, case[2]])
		assert_eq(heard, case[2], "%s at %.0f m heard=%s" % [case[0], case[1], case[2]])
		bot.queue_free()
		await get_tree().physics_frame

func test_hearing_investigates_estimate_not_exact() -> void:
	_make_floor()
	var bot := _make_bot(Vector3.ZERO, 0.0, BotDifficulty.Tier.EASY)
	await get_tree().physics_frame
	AudioManager.emit_sound_event("gunshot", Vector3(0.0, 0.0, -50.0))
	assert_eq(bot.brain_state, BotController.BrainState.INVESTIGATE)
	var err := bot._last_seen_pos.distance_to(Vector3(0.0, 0.0, -50.0))
	print("[STEP5] hearing estimate error=%.1f m (easy sigma 50 deg)" % err)
	assert_gt(err, 0.5, "direction estimate has error, not exact shooter pos")
	assert_lt(err, 75.0, "estimate is in the right neighbourhood")

# --- Memory + search ----------------------------------------------------

func test_memory_search_reaches_last_known_then_expires() -> void:
	_make_floor()
	_make_wall(Vector3(0.0, 1.1, 12.0), Vector3(24.0, 2.2, 0.6))
	var p := _make_player(Vector3.ZERO)
	var bot := _make_bot(Vector3(0.0, 0.9, -15.0))
	bot.target_player = p[0]
	bot.target_combat = p[1]
	await get_tree().physics_frame
	_step(bot, 90) # de-tox recognition ~1.0 s at 15 m (Patrick 2026-12-17)
	assert_true(bot.has_recognized_target(), "recognised before vanishing")
	(p[0] as Node3D).global_position = Vector3(0.0, 0.0, 25.0) # behind wall
	var reached := false
	var searched := false
	var expire_frame := -1
	for i in range(900):
		_step(bot, 1)
		if Vector2(bot.global_position.x, bot.global_position.z).length() < 2.0:
			reached = true
		if bot.brain_state == BotController.BrainState.SEARCH:
			searched = true
		if expire_frame < 0 and not bot._has_last_seen:
			expire_frame = i
	print("[STEP5] memory reached=%s searched=%s expire=%.1fs after vanish" % [
		reached, searched, expire_frame * DT])
	assert_true(reached, "bot moved to the last-known position")
	assert_true(searched, "bot searched there (look-around state)")
	assert_between(expire_frame * DT, 7.0, 9.5, "memory expires ~8 s after last sight")

# --- Pipeline parity -----------------------------------------------------

func test_bot_damage_is_gundata_falloff_zone() -> void:
	_make_floor()
	var p := _make_player(Vector3.ZERO)
	var bot := _make_bot(Vector3(0.0, 0.9, -15.0))
	bot.target_player = p[0]
	bot.target_combat = p[1]
	var dealt: Array = []
	(p[1] as PlayerCombat).health = 100000.0
	bot.combat.damage_dealt.connect(
		func(_v, dmg, zone, _k): dealt.append([dmg, zone]))
	await get_tree().physics_frame
	_step(bot, 600) # 10 s of bursts
	var gun := bot.combat.current_gun()
	print("[STEP5] pipeline shots=%d hits=%d dealt=%s" % [
		bot.combat.shots, bot.combat.hits, str(dealt.slice(0, 6))])
	assert_gt(bot.combat.shots, 6, "bot fired bursts (2-round, long pauses)")
	assert_gt(dealt.size(), 2, "hits landed through the pipeline")
	for entry in dealt:
		var dmg: float = entry[0]
		var zone: String = entry[1]
		# Distance during the fight stays in the strafe band.
		var lo := gun.damage_for(28.0, zone, false) * 0.98
		var hi := gun.damage_for(5.0, zone, false) * 1.02
		assert_between(dmg, lo, hi,
			"damage %.1f = GunData falloff/zone (%s), not fixed" % [dmg, zone])

func test_bot_rpm_matches_gun_data() -> void:
	_make_floor()
	var p := _make_player(Vector3.ZERO)
	var bot := _make_bot(Vector3(0.0, 0.9, -15.0),
		180.0, BotDifficulty.Tier.NORMAL, WeaponDefs.WeaponKind.MP5)
	bot.set_difficulty(BotDifficulty.Tier.NORMAL,
		{"burst_rounds": 20, "burst_pause_secs": 0.0, "aim_error_deg": 0.0})
	bot.target_player = p[0]
	bot.target_combat = p[1]
	(p[1] as PlayerCombat).health = 100000.0
	await get_tree().physics_frame
	var first_frame := -1
	var twentieth_frame := -1
	for i in range(600):
		_step(bot, 1)
		if first_frame < 0 and bot.combat.shots >= 1:
			first_frame = i
		if bot.combat.shots >= 20:
			twentieth_frame = i
			break
	var secs := float(twentieth_frame - first_frame) * DT
	var rpm := 19.0 / secs * 60.0 if secs > 0.0 else 0.0
	print("[STEP5] bot MP5 rpm=%.0f (data %.0f) over %d frames" % [
		rpm, bot.combat.current_gun().rpm, twentieth_frame - first_frame])
	assert_almost_eq(rpm, bot.combat.current_gun().rpm,
		bot.combat.current_gun().rpm * 0.06, "bot RPM = gun data RPM")

func test_bot_reload_via_frame_exact_ammo() -> void:
	_make_floor()
	var p := _make_player(Vector3.ZERO)
	var bot := _make_bot(Vector3(0.0, 0.9, -15.0))
	bot.target_player = p[0]
	bot.target_combat = p[1]
	await get_tree().physics_frame
	_step(bot, 60) # recognised, engaging
	bot.combat.ammo_in_mag = 2
	var saw_reloading := false
	for i in range(600):
		_step(bot, 1)
		if bot.combat.weapon_state == PlayerCombat.WeaponState.RELOADING:
			saw_reloading = true
		if saw_reloading and bot.combat.ammo_in_mag == bot.combat.current_gun().mag_size:
			break
	print("[STEP5] reload saw=%s ammo=%d/%d" % [
		saw_reloading, bot.combat.ammo_in_mag, bot.combat.current_gun().mag_size])
	assert_true(saw_reloading, "bot reloads via frame button")
	assert_eq(bot.combat.ammo_in_mag, bot.combat.current_gun().mag_size,
		"magazine refilled exactly")

func test_bot_headshot_possible() -> void:
	_make_floor()
	var p := _make_player(Vector3.ZERO)
	var bot := _make_bot(Vector3(0.0, 0.9, -10.0),
		180.0, BotDifficulty.Tier.HARD)
	bot.set_difficulty(BotDifficulty.Tier.HARD,
		{"aim_error_deg": 0.0, "burst_rounds": 3, "burst_pause_secs": 0.5})
	bot.aim_height = 1.85 # head line (recoil walks shots down)
	bot.target_player = p[0]
	bot.target_combat = p[1]
	(p[1] as PlayerCombat).health = 100000.0
	var zones: Array = []
	bot.combat.damage_dealt.connect(func(_v, _d, zone, _k): zones.append(zone))
	await get_tree().physics_frame
	_step(bot, 600)
	print("[STEP5] headshot zones=%s kills=%d" % [str(zones), bot.combat.kills])
	assert_true(zones.has("head"), "bot can land a headshot (zone x4 pipeline)")

func test_bot_different_guns_are_data() -> void:
	_make_floor()
	var p := _make_player(Vector3.ZERO)
	var bot := _make_bot(Vector3(0.0, 0.9, -12.0),
		180.0, BotDifficulty.Tier.NORMAL, WeaponDefs.WeaponKind.GLOCK)
	bot.set_difficulty(BotDifficulty.Tier.NORMAL, {"aim_error_deg": 0.5})
	bot.target_player = p[0]
	bot.target_combat = p[1]
	await get_tree().physics_frame
	_step(bot, 420)
	print("[STEP5] glock bot shots=%d hits=%d hp=%.0f" % [
		bot.combat.shots, bot.combat.hits, (p[1] as PlayerCombat).health])
	assert_eq(bot.combat.current_gun().gun_id, "glock")
	assert_gt(bot.combat.shots, 2, "semi Glock fires on press edges from the brain")
	assert_lt((p[1] as PlayerCombat).health, GameConfig.MAX_HEALTH,
		"Glock damage landed")

# --- Movement parity ------------------------------------------------------

func test_bot_speeds_match_player_table() -> void:
	_make_floor()
	var p := _make_player(Vector3(0.0, 0.0, 20.0))
	var bot := _make_bot(Vector3(0.0, 0.9, -20.0)) # 40 m: seek at sprint
	bot.target_player = p[0]
	bot.target_combat = p[1]
	await get_tree().physics_frame
	var max_speed := 0.0
	for i in range(180):
		_step(bot, 1)
		max_speed = maxf(max_speed, bot.speed)
	print("[STEP5] seek max_speed=%.2f state=%s dist=%.1f" % [
		max_speed, bot.state_name(),
		bot.global_position.distance_to((p[0] as Node3D).global_position)])
	assert_between(max_speed, 3.4, 4.3,
		"bot closing speed de-toxed (seek stick 0.7, no sprint-chase)")
	# Patrol walk (no target known): stick 0.6 -> ~3.3 m/s.
	var walker := _make_bot(Vector3(-25.0, 0.9, -25.0), 180.0)
	walker.patrol_points = [Vector3(-25.0, 0.0, 25.0)]
	await get_tree().physics_frame
	_step(walker, 180)
	print("[STEP5] patrol speed=%.2f state=%s" % [walker.speed, walker.state_name()])
	assert_between(walker.speed, 3.0, 3.7, "bot patrol walk de-toxed (stick 0.6)")

func test_no_direct_velocity_writes_in_brain() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/bot_controller.gd")
	# The one legal write is the death reset (velocity = Vector3.ZERO
	# in _physics_process); the brain must never DRIVE velocity.
	var driven := src.replace("velocity = Vector3.ZERO", "")
	assert_false(driven.contains("velocity ="), "brain never drives velocity (death zero-reset only)")
	assert_false(src.contains("velocity.x ="), "brain never writes velocity.x")
	assert_false(src.contains("_try_shoot"), "old fixed-damage path deleted")
	assert_false(src.contains("BOT_SHOT_DAMAGE"), "no fixed bot damage constant")
	assert_false(src.contains("_player_can_see_bot"), "mutual-visibility gate deleted")

# --- Cover -----------------------------------------------------------------

func test_bot_seeks_cover_to_reload() -> void:
	_make_floor()
	# Wall north of the bot: cover behind it from the player.
	_make_wall(Vector3(0.0, 1.1, -19.0), Vector3(10.0, 2.2, 0.6))
	var p := _make_player(Vector3.ZERO)
	var bot := _make_bot(Vector3(0.0, 0.9, -15.0),
		180.0, BotDifficulty.Tier.HARD)
	bot.target_player = p[0]
	bot.target_combat = p[1]
	await get_tree().physics_frame
	_step(bot, 60) # recognised + engaging
	bot.combat.ammo_in_mag = 3 # trigger cover-reload
	var saw_cover := false
	var min_z := 0.0
	for i in range(900):
		_step(bot, 1)
		if bot.brain_state == BotController.BrainState.COVER:
			saw_cover = true
		min_z = minf(min_z, bot.global_position.z)
		if saw_cover and bot.combat.ammo_in_mag == bot.combat.current_gun().mag_size \
				and bot.brain_state != BotController.BrainState.COVER:
			break
	print("[STEP5] cover saw=%s min_z=%.1f ammo=%d state=%d pos=%s" % [
		saw_cover, min_z, bot.combat.ammo_in_mag, bot.brain_state, bot.global_position])
	assert_true(saw_cover, "bot sought cover when low on ammo")
	assert_lt(min_z, -18.0, "bot got behind the wall (cover point occluded)")
	assert_eq(bot.combat.ammo_in_mag, bot.combat.current_gun().mag_size,
		"reloaded at cover")

# --- Ladder ------------------------------------------------------------------

func test_bot_uses_ladder_to_reach_high_patrol() -> void:
	_make_floor()
	# Platform top y=2.0 (above mantle), ladder on its south face.
	_make_wall(Vector3(0.0, 1.0, -6.0), Vector3(6.0, 2.0, 4.0))
	var ladder := LadderVolume.create(
		Vector3(0.0, 1.1, -3.6), Vector3(1.0, 2.2, 0.8), Vector3(0.0, 0.0, -1.0))
	add_child_autofree(ladder)
	var bot := _make_bot(Vector3(0.0, 0.9, 3.0), 0.0) # facing north
	bot.patrol_points = [Vector3(0.0, 2.0, -6.0)]
	await get_tree().physics_frame
	var max_y := 0.0
	var saw_ladder := false
	for i in range(900):
		_step(bot, 1)
		max_y = maxf(max_y, bot.global_position.y)
		if bot.state == PlayerMovement.State.LADDER:
			saw_ladder = true
		if bot.global_position.y > 1.8 and bot.global_position.z < -4.0:
			break
	print("[STEP5] ladder saw=%s max_y=%.2f pos=%s" % [
		saw_ladder, max_y, bot.global_position])
	assert_true(saw_ladder, "bot grabbed the ladder via frame input")
	assert_gt(max_y, 1.8, "bot climbed to the platform top")

# --- Soak: 4 bots + idle player, 60 s ---------------------------------------

func test_soak_four_bots_sixty_seconds() -> void:
	_make_floor()
	# Some cover blocks so LOS breaks and memory/search engage.
	_make_wall(Vector3(-8.0, 1.1, 0.0), Vector3(1.0, 2.2, 10.0))
	_make_wall(Vector3(8.0, 1.1, 0.0), Vector3(1.0, 2.2, 10.0))
	_make_wall(Vector3(0.0, 1.1, -10.0), Vector3(10.0, 2.2, 1.0))
	_make_wall(Vector3(0.0, 1.1, 12.0), Vector3(10.0, 2.2, 1.0))
	var p := _make_player(Vector3(0.0, 0.0, 20.0))
	var bots: Array = []
	var spawns := [Vector3(-18.0, 0.9, -18.0), Vector3(18.0, 0.9, -18.0),
		Vector3(-18.0, 0.9, 18.0), Vector3(18.0, 0.9, 18.0)]
	var tiers := [BotDifficulty.Tier.NORMAL, BotDifficulty.Tier.NORMAL,
		BotDifficulty.Tier.HARD, BotDifficulty.Tier.EASY]
	var guns := [WeaponDefs.WeaponKind.AK, WeaponDefs.WeaponKind.MP5,
		WeaponDefs.WeaponKind.AK, WeaponDefs.WeaponKind.MP5]
	for i in range(4):
		var yaw := rad_to_deg(atan2(spawns[i].x, spawns[i].z))
		var bot := _make_bot(spawns[i], yaw, tiers[i], guns[i])
		bot.roster_id = "bot-%d" % (i + 1)
		bot.set_seed(1000 + i * 137)
		bot.target_player = p[0]
		bot.target_combat = p[1]
		bots.append(bot)
	for a in bots:
		for b in bots:
			if a != b:
				a.add_opponent(b, b.combat, b.roster_id)
	await get_tree().physics_frame
	var min_pos: Array = []
	var max_pos: Array = []
	for bot in bots:
		min_pos.append(bot.global_position)
		max_pos.append(bot.global_position)
	var state_hist := {}
	var t0 := Time.get_ticks_usec()
	var worst_tick_us := 0
	for frame in range(3600): # 60 s at 60 Hz
		var ft0 := Time.get_ticks_usec()
		_step_all(bots, 1)
		if frame > 60: worst_tick_us = maxi(worst_tick_us, Time.get_ticks_usec() - ft0)
		if frame % 30 == 0:
			for bot in bots:
				state_hist[bot.brain_state] = int(state_hist.get(bot.brain_state, 0)) + 1
			for i in range(4):
				var pos: Vector3 = bots[i].global_position
				min_pos[i] = Vector3(minf(min_pos[i].x, pos.x),
					minf(min_pos[i].y, pos.y), minf(min_pos[i].z, pos.z))
				max_pos[i] = Vector3(maxf(max_pos[i].x, pos.x),
					maxf(max_pos[i].y, pos.y), maxf(max_pos[i].z, pos.z))
	var total_us := Time.get_ticks_usec() - t0
	var kills := 0
	var deaths := 0
	var shots := 0
	var hits := 0
	for bot in bots:
		kills += bot.combat.kills
		deaths += bot.combat.deaths
		shots += bot.combat.shots
		hits += bot.combat.hits
	print("[STEP5] soak 60s: kills=%d bot_deaths=%d player_deaths=%d shots=%d hits=%d hitrate=%.2f" % [
		kills, deaths, (p[1] as PlayerCombat).deaths, shots, hits,
		float(hits) / maxf(float(shots), 1.0)])
	print("[STEP5] soak tick avg=%.2f ms worst=%.2f ms (headless manual sim tick, 4 bots+player)" % [
		float(total_us) / 3600.0 / 1000.0, float(worst_tick_us) / 1000.0])
	for i in range(4):
		var span: Vector3 = max_pos[i] - min_pos[i]
		print("[STEP5] soak bot%d span=%s pos=%s hp=%.0f" % [
			i + 1, span, bots[i].global_position, bots[i].health])
		assert_gt(Vector2(span.x, span.z).length(), 5.0,
			"bot %d not stuck (position span)" % (i + 1))
	assert_gt(kills, 0, "kills happen in bot-vs-bot/player soak")
	assert_gt(shots, 50, "sustained fire through the pipeline")

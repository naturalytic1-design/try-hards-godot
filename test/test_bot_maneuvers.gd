## Patrick 2026-12-19: bots get the full movement kit — slide,
## dive, drop-shot prone, YY swap-cancel chains, lean peek,
## knife, grenade — balanced by tier (EASY rare/telegraphed).
## All through InputFrame buttons on the shared sim/combat.
extends GutTest

func _make_floor() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(shape)
	add_child_autofree(body)

func _make_player(pos: Vector3) -> Array:
	var m := PlayerMovement.new()
	m.collision_layer = 2
	m.collision_mask = 1
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	m.position = pos
	add_child_autofree(m)
	var c := PlayerCombat.new()
	c.name = "PlayerCombat"
	c.movement = m
	c.respawn_teleport = false
	m.add_child(c)
	var hb := Hitbox.new()
	hb.setup("chest", "spine_03", m, c)
	var hs := CollisionShape3D.new()
	var hcap := CapsuleShape3D.new()
	hcap.radius = 0.21
	hcap.height = 0.7
	hs.shape = hcap
	hs.position = Vector3(0.0, 1.25, 0.0)
	hb.add_child(hs)
	m.add_child(hb)
	return [m, c]

func _make_bot(pos: Vector3, overrides: Dictionary) -> BotController:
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
	bot.init_bot(BotController.BotPattern.WALK, pos, 180.0,
		BotDifficulty.Tier.HARD)
	add_child_autofree(bot)
	bot.set_difficulty(BotDifficulty.Tier.HARD, overrides)
	bot.set_seed(7)
	bot._maneuver_cooldown = 0.0
	return bot

## Step the bot, returning the set of sim states it passed through.
func _step(bot: BotController, frames: int) -> Dictionary:
	var seen := {}
	for i in range(frames):
		bot._physics_process(1.0 / 60.0)
		if bot.combat != null:
			bot.combat._process(1.0 / 60.0)
		seen[bot.state] = true
	return seen

func _engage_setup(dist: float, overrides: Dictionary) -> Array:
	_make_floor()
	var pc := _make_player(Vector3.ZERO)
	var bot := _make_bot(Vector3(0.0, 0.9, -dist), overrides)
	bot.target_player = pc[0]
	bot.target_combat = pc[1]
	return [bot, pc[0], pc[1]]

func test_easy_maneuvers_stay_detoxed() -> void:
	var easy := BotDifficulty.tier_data(BotDifficulty.Tier.EASY)
	var hard := BotDifficulty.tier_data(BotDifficulty.Tier.HARD)
	assert_lt(float(easy["slide_chance"]), float(hard["slide_chance"]))
	assert_lt(float(easy["yy_chance"]), float(hard["yy_chance"]))
	assert_gt(float(easy["maneuver_cooldown_secs"]),
		float(hard["maneuver_cooldown_secs"]))
	assert_gt(float(easy["knife_cooldown_secs"]),
		float(hard["knife_cooldown_secs"]))

func test_bot_slides_and_yy_chains() -> void:
	var s := await _ready_engage(12.0, {
		"slide_chance": 1.0, "dive_chance": 0.0,
		"dropshot_chance": 0.0, "yy_chance": 1.0, "shoot_chain_chance": 1.0,
		"maneuver_cooldown_secs": 30.0})
	var bot: BotController = s[0]
	var seen := _step(bot, 420) # 7 s: recognise, sprint, slide, YY
	assert_gte(int(bot.maneuver_counts.get("slide", 0)), 1,
		"bot chose a deliberate slide")
	assert_true(seen.has(PlayerMovement.State.SLIDE),
		"sim entered SLIDE state")
	assert_true(int(bot.maneuver_counts.get("slide_yy_shoot", 0)) >= 1,
		"YY + shoot chain mid-slide")
	assert_gt(bot.combat.shots, 0, "shoot chain fired")

func test_bot_dives_to_prone() -> void:
	var s := await _ready_engage(10.0, {
		"slide_chance": 0.0, "dive_chance": 1.0,
		"dropshot_chance": 0.0, "yy_chance": 0.0,
		"maneuver_cooldown_secs": 30.0})
	var bot: BotController = s[0]
	var seen := _step(bot, 420)
	assert_gte(int(bot.maneuver_counts.get("dive", 0)), 1,
		"bot chose a dive")
	assert_true(seen.has(PlayerMovement.State.PRONE),
		"dive landed prone")

func test_bot_dropshots_prone() -> void:
	var s := await _ready_engage(16.0, {
		"slide_chance": 0.0, "dive_chance": 0.0,
		"dropshot_chance": 1.0, "yy_chance": 0.0,
		"maneuver_cooldown_secs": 30.0})
	var bot: BotController = s[0]
	var seen := _step(bot, 420)
	assert_gte(int(bot.maneuver_counts.get("dropshot", 0)), 1,
		"bot chose a drop-shot")
	assert_true(seen.has(PlayerMovement.State.PRONE),
		"drop-shot reached prone")

func test_bot_yy_cancels_reload() -> void:
	var s := await _ready_engage(8.0, {
		"slide_chance": 0.0, "dive_chance": 0.0,
		"dropshot_chance": 0.0, "yy_chance": 1.0,
		"maneuver_cooldown_secs": 30.0})
	var bot: BotController = s[0]
	_step(bot, 120) # recognise first
	var gun_before: int = bot.combat.current_weapon
	bot.combat.ammo_in_mag = 3
	bot.combat.start_reload()
	_step(bot, 180)
	assert_gte(int(bot.maneuver_counts.get("yy", 0)), 1,
		"bot YY-cancelled the reload under pressure")
	assert_eq(bot.combat.current_weapon, gun_before,
		"YY swapped away and back to the same gun")

func test_bot_knifes_point_blank() -> void:
	var s := await _ready_engage(1.5, {
		"slide_chance": 0.0, "dive_chance": 0.0,
		"dropshot_chance": 0.0, "yy_chance": 0.0})
	var bot: BotController = s[0]
	_step(bot, 240)
	assert_gte(int(bot.maneuver_counts.get("knife", 0)), 1,
		"bot knifed at point blank")

func test_bot_grenades_last_known() -> void:
	_make_floor()
	var pc := _make_player(Vector3(0.0, 0.0, 40.0)) # far away, unseen
	var bot := _make_bot(Vector3(0.0, 0.9, 0.0), {
		"grenade_chance": 1.0, "maneuver_cooldown_secs": 30.0})
	bot.target_player = pc[0]
	bot.target_combat = pc[1]
	await get_tree().physics_frame
	_step(bot, 10) # settle on floor
	bot.brain_state = BotController.BrainState.INVESTIGATE
	bot._last_seen_pos = Vector3(0.0, 0.0, -14.0)
	bot._has_last_seen = true
	bot._memory_left = 8.0
	bot._maneuver_cooldown = 0.0
	_step(bot, 120)
	assert_gte(int(bot.maneuver_counts.get("grenade", 0)), 1,
		"bot grenaded the last-known spot")
	assert_eq(bot.combat.grenades, 0, "the one grenade was thrown")

func _ready_engage(dist: float, overrides: Dictionary) -> Array:
	var s := _engage_setup(dist, overrides)
	await get_tree().physics_frame
	return s

## ENGINE-SPEC §7 (Step 5) — bots perceive and fight like players:
## 110 deg vision cone + three-point LOS + recognition delay,
## last-known memory, patrol when they know nothing, and shots
## through the shared GunData pipeline. This replaces the Stream E
## mutual-visibility fire gate + omniscient seek (anti-spec: a bot
## that has recognised you shoots whether or not you look at it;
## a bot that has never seen you patrols instead of hunting).
extends GutTest

const EYE_HEIGHT := 1.6 # mirrors PlayerMovement STAND_VIEW_HEIGHT.

func _make_floor() -> StaticBody3D:
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	floor_shape.shape = box
	floor_shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_shape)
	add_child_autofree(floor_body)
	return floor_body

func _make_wall(pos: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	wall.position = pos
	add_child_autofree(wall)
	return wall

func _make_movement() -> PlayerMovement:
	var m := PlayerMovement.new()
	m.collision_layer = 2 # character layer, as main.gd builds it
	m.collision_mask = 1
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	add_child_autofree(m)
	return m

func _make_combat(movement: PlayerMovement) -> PlayerCombat:
	var c := PlayerCombat.new()
	c.name = "PlayerCombat"
	c.movement = movement
	movement.add_child(c)
	# §6 chest hitbox (the real player gets 11 from WorldModel;
	# shots resolve on hitboxes, not the movement capsule).
	var hb := Hitbox.new()
	hb.setup("chest", "spine_03", movement, c)
	var hs := CollisionShape3D.new()
	var hcap := CapsuleShape3D.new()
	hcap.radius = 0.21
	hcap.height = 0.7
	hs.shape = hcap
	hs.position = Vector3(0.0, 1.25, 0.0)
	hb.add_child(hs)
	movement.add_child(hb)
	return c

## A view rig + camera on the movement, as main.gd builds it (rig at
## eye height, camera fov 80). yaw_deg turns the player's view.
func _give_camera(m: PlayerMovement, yaw_deg: float) -> Camera3D:
	var rig := Node3D.new()
	rig.name = "ViewRig"
	rig.position = Vector3(0.0, EYE_HEIGHT, 0.0)
	rig.rotation = Vector3(0.0, deg_to_rad(yaw_deg), 0.0)
	m.add_child(rig)
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.fov = GameConfig.DEFAULT_FOV
	rig.add_child(cam)
	m.view_rig = rig
	return cam

func _make_bot(pos: Vector3, pattern: int = BotController.BotPattern.WALK,
		yaw_deg: float = 180.0) -> BotController:
	var bot := BotController.new()
	bot.collision_layer = 2
	bot.collision_mask = 1
	var bshape := CollisionShape3D.new()
	var bcap := CapsuleShape3D.new()
	bcap.radius = 0.4
	bcap.height = 1.8
	bshape.shape = bcap
	bshape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(bshape)
	# Init BEFORE entering the tree: a bot enters at the origin, and
	# the player stands at the origin in these tests — entering there
	# overlaps the player's capsule for one physics step and the
	# solver launches the player upward (found while debugging the
	# wall test: the player rose to y = 1.28 and the LOS ray passed
	# OVER the 2.2 m wall). The same order is used by BotSpawner.
	bot.init_bot(pattern, pos, yaw_deg)
	add_child_autofree(bot)
	return bot

func _step_bot(bot: BotController, frames: int) -> void:
	for i in range(frames):
		bot._physics_process(1.0 / 60.0)
		if bot.combat != null:
			bot.combat._process(1.0 / 60.0)

# --- The frustum check itself (pure, no scene) ------------------------

func test_is_visible_from_dead_ahead() -> void:
	assert_true(BotController.is_visible_from(
		Vector3.ZERO, Vector3.FORWARD, Vector3(0.0, 0.0, -10.0), 30.0, 50.0),
		"a bot 10 m dead ahead is visible")

func test_is_visible_from_behind_camera() -> void:
	assert_false(BotController.is_visible_from(
		Vector3.ZERO, Vector3.FORWARD, Vector3(0.0, 0.0, 10.0), 30.0, 50.0),
		"a bot behind the camera is not visible")

func test_is_visible_from_beyond_range() -> void:
	assert_false(BotController.is_visible_from(
		Vector3.ZERO, Vector3.FORWARD, Vector3(0.0, 0.0, -35.0), 30.0, 50.0),
		"a bot 35 m out is past the 30 m visibility range")

func test_is_visible_from_outside_cone() -> void:
	# 45 deg off-axis: inside a 50 deg cone, outside a 40 deg cone.
	assert_true(BotController.is_visible_from(
		Vector3.ZERO, Vector3.FORWARD, Vector3(10.0, 0.0, -10.0), 30.0, 50.0),
		"45 deg off-axis is inside a 50 deg half-FOV")
	assert_false(BotController.is_visible_from(
		Vector3.ZERO, Vector3.FORWARD, Vector3(10.0, 0.0, -10.0), 30.0, 40.0),
		"45 deg off-axis is outside a 40 deg half-FOV")

# --- Perception gate: a bot shoots only what it has recognised ---

func test_bot_does_not_see_player_behind_it() -> void:
	_make_floor()
	var m := _make_movement()
	var c := _make_combat(m)
	# Bot at z -10 facing NORTH (yaw 0): the player at the origin
	# is behind it, outside the 110 deg cone — never recognised,
	# never shot, however clear the line of sight.
	var bot := _make_bot(Vector3(0.0, 0.9, -10.0), BotController.BotPattern.WALK, 0.0)
	bot.patrol_points = [Vector3(-6.0, 0.0, -18.0), Vector3(6.0, 0.0, -18.0)]
	bot.target_player = m
	bot.target_combat = c
	await get_tree().physics_frame
	_step_bot(bot, 180) # 3 s
	assert_false(bot.has_recognized_target(),
		"a player behind the bot is outside the vision cone")
	assert_eq(bot.combat.shots, 0, "an unrecognised player is never shot at")
	assert_eq(c.health, GameConfig.MAX_HEALTH, "no damage from an unseen player")

func test_bot_shoots_recognised_player_facing_away() -> void:
	_make_floor()
	var m := _make_movement()
	var c := _make_combat(m)
	c.respawn_teleport = false
	# Player faces SOUTH (yaw 180), bot 10 m north in clear view of
	# the BOT. Spec §7 has no mutual-visibility gate: once the bot
	# recognises the player it fires through the shared pipeline,
	# for GunData damage (AK ~10 at 10 m), not the old fixed 5.
	_give_camera(m, 180.0)
	var bot := _make_bot(Vector3(0.0, 0.9, -10.0))
	bot.set_seed(42)
	bot.target_player = m
	bot.target_combat = c
	await get_tree().physics_frame
	_step_bot(bot, 300) # 5 s: recognition + bursts
	print("[STEP5] facing-away: shots=%d hits=%d player_hp=%.1f" % [
		bot.combat.shots, bot.combat.hits, c.health])
	assert_true(bot.has_recognized_target() or bot.combat.kills > 0,
		"bot recognised the player in its cone (or already killed them)")
	assert_gt(bot.combat.shots, 0, "bot fired through the shared pipeline")
	assert_lt(c.health, GameConfig.MAX_HEALTH,
		"pipeline damage landed (no mutual-visibility gate)")

func test_bot_does_not_see_through_wall() -> void:
	_make_floor()
	_make_wall(Vector3(0.0, 1.1, -5.0), Vector3(4.0, 2.2, 0.6))
	var m := _make_movement()
	var c := _make_combat(m)
	var bot := _make_bot(Vector3(0.0, 0.9, -10.0))
	bot.patrol_points = [Vector3(-6.0, 0.0, -18.0), Vector3(6.0, 0.0, -18.0)]
	bot.target_player = m
	bot.target_combat = c
	await get_tree().physics_frame
	_step_bot(bot, 180)
	assert_false(bot.has_recognized_target(),
		"a wall blocks head/chest/feet LOS: not recognised")
	assert_eq(bot.combat.shots, 0, "no shots through cover")
	assert_eq(c.health, GameConfig.MAX_HEALTH)

func test_bot_patrols_when_it_knows_nothing() -> void:
	_make_floor()
	var m := _make_movement()
	m.global_position = Vector3(0.0, 0.0, 27.0)
	# Bot facing north at the NW corner: player far behind it.
	var bot := _make_bot(Vector3(-27.0, 0.9, -27.0), BotController.BotPattern.WALK, 0.0)
	bot.patrol_points = [Vector3(-30.0, 0.0, -30.0), Vector3(-20.0, 0.0, -32.0)]
	bot.target_player = m
	await get_tree().physics_frame
	_step_bot(bot, 300) # 5 s of patrol in the NW corner
	assert_false(bot.has_recognized_target(), "no omniscience: never saw the player")
	assert_eq(bot.brain_state, BotController.BrainState.PATROL,
		"a bot that knows nothing patrols (no omniscient seek)")

# --- Hunt + engage: released bots come to the player -------------------

func test_bot_seeks_player_from_beyond_engage_range() -> void:
	_make_floor()
	var m := _make_movement()
	m.global_position = Vector3.ZERO
	var bot := _make_bot(Vector3(0.0, 0.9, -35.0))
	bot.target_player = m
	await get_tree().physics_frame
	# Player dead ahead in the cone: recognised after the delay,
	# then the bot closes to the engage band.
	var start_dist: float = bot.global_position.distance_to(m.global_position)
	_step_bot(bot, 180) # 3 s: de-tox recognition + slower seek.
	var end_dist: float = bot.global_position.distance_to(m.global_position)
	assert_lt(end_dist, start_dist - 5.0,
		"a bot 35 m out closes the distance instead of walking its old fixed line")

func test_engaged_bot_faces_player_and_strafes() -> void:
	_make_floor()
	var m := _make_movement()
	m.global_position = Vector3.ZERO
	var bot := _make_bot(Vector3(0.0, 0.9, -15.0))
	bot.target_player = m
	await get_tree().physics_frame
	_step_bot(bot, 120) # 2 s: line of sight at 15 m, inside the 25 m band.
	assert_true(bot._engaged, "a bot with line of sight at 15 m is engaging, not seeking")
	# The bot strafes sideways while tracking the player, so its
	# forward is the direction from its CURRENT position to the
	# player — not the spawn-to-player line.
	var to_player: Vector3 = m.global_position - bot.global_position
	to_player.y = 0.0
	var expected_fwd := to_player.normalized()
	var fwd: Vector3 = -bot.global_transform.basis.z
	assert_true(fwd.distance_to(expected_fwd) < 0.05,
		"an engaged bot faces the player (its front, rifle and muzzle flash are on screen)")
	assert_true(absf(bot.global_position.x) > 1.0,
		"an engaged bot strafes sideways — visible motion, not a statue")
	var dist: float = bot.global_position.distance_to(m.global_position)
	assert_true(dist > 12.0 and dist < 25.0,
		"an engaged bot holds the fight band instead of walking into the player")

func test_bot_too_close_backs_off() -> void:
	_make_floor()
	var m := _make_movement()
	m.global_position = Vector3.ZERO
	var bot := _make_bot(Vector3(0.0, 0.9, -3.0))
	bot.target_player = m
	await get_tree().physics_frame
	var start_dist: float = bot.global_position.distance_to(m.global_position)
	_step_bot(bot, 150) # 2.5 s: de-tox recognition, then backs off.
	var end_dist: float = bot.global_position.distance_to(m.global_position)
	assert_gt(end_dist, start_dist + 0.5,
		"a bot 3 m out backs off toward the 6 m band instead of hugging the player")

# --- Stream F regression: a stationary south-spawn player is hunted ---
func test_stationary_south_spawn_player_is_hunted() -> void:
	# The NW bot faces south; the south-spawn player sits ~45 deg
	# off its axis, inside the 110 deg cone: recognised, then
	# hunted across the map. (A player it cannot see is patrolled
	# past — see test_bot_patrols_when_it_knows_nothing.)
	_make_floor()
	var m := _make_movement()
	m.global_position = Vector3(0.0, 0.0, 27.0) # the south spawn.
	var bot := _make_bot(Vector3(-27.0, 0.9, -27.0)) # the NW corner spawn.
	bot.target_player = m
	await get_tree().physics_frame
	var start_dist: float = bot.global_position.distance_to(m.global_position)
	_step_bot(bot, 300) # 5 s at walk 4.8 m/s.
	var end_dist: float = bot.global_position.distance_to(m.global_position)
	assert_lt(end_dist, start_dist - 10.0,
		"a bot that sees a stationary player closes on them across the map")

# --- game-ai FSM gotcha: ENGAGE/SEEK hysteresis, no boundary flicker --
# Enter the fight at 25 m, leave it only past 28 m. One threshold
# would toggle the state every perception tick at the boundary (the
# skill's flicker check: >2 transitions/s means missing hysteresis).

func test_engage_hysteresis_enter() -> void:
	_make_floor()
	var m := _make_movement()
	m.global_position = Vector3.ZERO
	var bot := _make_bot(Vector3(0.0, 0.9, -26.0)) # just past the 25 m enter line.
	bot.target_player = m
	await get_tree().physics_frame
	assert_false(bot._engaged, "a bot at 26 m with sight has not entered the fight yet")
	_step_bot(bot, 120) # 2 s: it closes the 1 m gap, then engages.
	assert_true(bot._engaged, "a bot that closes inside 25 m enters ENGAGE")

func test_engage_hysteresis_exit() -> void:
	_make_floor()
	var m := _make_movement()
	m.global_position = Vector3.ZERO
	var bot := _make_bot(Vector3(0.0, 0.9, -27.0)) # between the 25 m enter and 28 m exit lines.
	bot.target_player = m
	bot._engaged = true # force the engaged state: it must HOLD to 28 m.
	await get_tree().physics_frame
	_step_bot(bot, 60) # 1 s of strafing at ~27 m.
	assert_true(bot._engaged, "an engaged bot at 27 m stays engaged — the exit is 28 m, not 25 m")
	var bot2 := _make_bot(Vector3(0.0, 0.9, -29.0)) # past the exit line.
	bot2.target_player = m
	bot2._engaged = true
	await get_tree().physics_frame
	_step_bot(bot2, 90) # de-tox recognition, then past 28 m drops to SEEK.
	assert_false(bot2._engaged, "an engaged bot past 28 m drops back to SEEK")

# --- game-ai omniscience gotcha: hunt the LAST-SEEN spot, not the live player ---
func test_bot_seeks_last_seen_position_after_losing_sight() -> void:
	_make_floor()
	# A long wall (x 4.7..5.3, z -9.7..-1.7) that blocks the bot's
	# sight of the player's NEW spot from anywhere on its path, but
	# not of the OLD one: the ray from (0, -15) to (10, 0) crosses
	# x = 5 inside the wall; the ray from (0, -15) to (0, 0) stays
	# at x = 0, clear of it.
	_make_wall(Vector3(5.0, 1.1, -5.7), Vector3(0.6, 2.2, 8.0))
	var m := _make_movement()
	m.global_position = Vector3.ZERO
	var bot := _make_bot(Vector3(0.0, 0.9, -15.0))
	bot.target_player = m
	await get_tree().physics_frame
	_step_bot(bot, 90) # de-tox recognition delay at 15 m, then sighted.
	assert_true(bot._has_last_seen, "the bot records the last-seen spot while sighted")
	# The player slips behind the wall to (10, 0, 0) — out of sight.
	m.global_position = Vector3(10.0, 0.0, 0.0)
	_step_bot(bot, 90) # 1.5 s of blind seeking.
	# Hunting the last-seen origin (0, 0, 0): the bot moves north
	# (+z) with ~no sideways drift. Hunting the live position
	# (10, 0, 0) would pull it diagonally east (+x).
	assert_true(absf(bot.global_position.x) < 2.5,
		"a blind bot hunts the last-seen spot, not the player's live position")
	assert_true(bot.global_position.z > -10.0,
		"a blind bot closes on the last-seen spot instead of standing still")

# --- Memory: search the last-known spot, expire after 8 s, patrol ---
func test_memory_expires_then_patrols_not_omniscient() -> void:
	_make_floor()
	_make_wall(Vector3(0.0, 1.1, 15.0), Vector3(20.0, 2.2, 0.6))
	var m := _make_movement()
	m.global_position = Vector3.ZERO
	var bot := _make_bot(Vector3(0.0, 0.9, -15.0))
	bot.target_player = m
	await get_tree().physics_frame
	_step_bot(bot, 90) # recognised at the origin (de-tox delay)
	assert_true(bot._has_last_seen, "last-known recorded while sighted")
	# Player vanishes 45 m south. The bot must search the origin,
	# let the 8 s memory expire, and patrol — NOT hunt the live
	# position it never saw.
	m.global_position = Vector3(0.0, 0.0, 30.0)
	var reached_search := false
	for i in range(900): # 15 s
		_step_bot(bot, 1)
		if Vector2(bot.global_position.x, bot.global_position.z).length() < 2.0:
			reached_search = true
	print("[STEP5] memory: reached=%s has_last_seen=%s state=%d bot=%s" % [
		reached_search, bot._has_last_seen, bot.brain_state, bot.global_position])
	assert_true(reached_search, "bot searched the last-known spot")
	assert_false(bot._has_last_seen, "memory expired after 8 s")
	assert_gt(bot.global_position.distance_to(m.global_position), 20.0,
		"bot never hunted the unseen live position")

# --- gamedev-gameplay-systems T-50: nav validation from every spawn ---
# Every spawn slot must be able to reach the player — the skill's own
# stuck check: fail if any agent makes less than 0.5 m of progress
# toward its goal in 2 s.
func test_all_spawn_slots_reach_the_player() -> void:
	_make_floor()
	var m := _make_movement()
	m.global_position = Vector3(0.0, 0.0, 27.0) # the south spawn.
	var bots: Array[BotController] = []
	var starts: Array[float] = []
	for i in range(BotSpawner.BOTS.size()):
		var spec: Array = BotSpawner.BOTS[i]
		var bot := _make_bot(spec[0], spec[2], spec[1])
		bot.target_player = m
		bots.append(bot)
		starts.append(bot.global_position.distance_to(m.global_position))
	await get_tree().physics_frame
	for i in range(bots.size()):
		_step_bot(bots[i], 120) # 2 s each.
	for i in range(bots.size()):
		var end_dist: float = bots[i].global_position.distance_to(m.global_position)
		assert_lt(end_dist, starts[i] - 0.5,
			"spawn slot %d reaches the player (made progress in 2 s, not stuck)" % (i + 1))

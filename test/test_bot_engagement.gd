## Stream E (BUILD 12) — bots fight visibly: the fire gate and the
## hunt/engage movement.
## BUILD 11 playtest: both matches 0-0, player health 100->75 / 100->65
## from bots that were never on screen. These tests pin the two fixes:
## a bot may not shoot a player who cannot see it, and a released bot
## closes distance on the player instead of patrolling a fixed line.
## Damage is NOT lowered and bots are NOT easier to kill — the fight
## is made visible instead.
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
	c.movement = movement
	add_child_autofree(c)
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

func _make_bot(pos: Vector3, pattern: int = BotController.BotPattern.WALK) -> BotController:
	var bot := BotController.new()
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
	bot.init_bot(pattern, pos, 180.0)
	add_child_autofree(bot)
	return bot

func _step_bot(bot: BotController, frames: int) -> void:
	for i in range(frames):
		bot._physics_process(1.0 / 60.0)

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

# --- The fire gate: a bot only shoots a player who can see it --------

func test_bot_does_not_shoot_player_facing_away() -> void:
	_make_floor()
	var m := _make_movement()
	var c := _make_combat(m)
	# Player faces SOUTH (yaw 180): the bot 10 m to the north is
	# behind them, in clear line of sight but off screen.
	_give_camera(m, 180.0)
	var bot := _make_bot(Vector3(0.0, 0.9, -10.0))
	bot.target_player = m
	bot.target_combat = c
	await get_tree().physics_frame # register the bodies before the raycast
	var hp_before: float = c.health
	bot._try_shoot()
	assert_eq(c.health, hp_before,
		"a bot behind the player never shoots — BUILD 11 bled 100->75 from unseen shooters")

func test_bot_shoots_player_facing_it() -> void:
	_make_floor()
	var m := _make_movement()
	var c := _make_combat(m)
	# Player faces NORTH (yaw 0): the bot 10 m north is dead ahead.
	_give_camera(m, 0.0)
	var bot := _make_bot(Vector3(0.0, 0.9, -10.0))
	bot.target_player = m
	bot.target_combat = c
	await get_tree().physics_frame
	var hp_before: float = c.health
	bot._try_shoot()
	assert_eq(c.health, hp_before - BotController.BOT_SHOT_DAMAGE,
		"a bot in view still shoots for exactly 5 — the gate hides shots, it does not weaken them")

func test_bot_does_not_shoot_through_wall() -> void:
	_make_floor()
	# A 2.2 m wall between the bot (z -10) and the player (z 0).
	_make_wall(Vector3(0.0, 1.1, -5.0), Vector3(4.0, 2.2, 0.6))
	var m := _make_movement()
	var c := _make_combat(m)
	_give_camera(m, 0.0) # player faces the bot — but the wall is in the way.
	var bot := _make_bot(Vector3(0.0, 0.9, -10.0))
	bot.target_player = m
	bot.target_combat = c
	await get_tree().physics_frame
	var hp_before: float = c.health
	bot._try_shoot()
	assert_eq(c.health, hp_before,
		"a bot behind cover cannot shoot through it, even when the player looks that way")

func test_bot_does_not_shoot_past_visibility_range() -> void:
	_make_floor()
	var m := _make_movement()
	var c := _make_combat(m)
	_give_camera(m, 0.0) # player faces the bot, 35 m north, in the open.
	var bot := _make_bot(Vector3(0.0, 0.9, -35.0))
	bot.target_player = m
	bot.target_combat = c
	await get_tree().physics_frame
	var hp_before: float = c.health
	bot._try_shoot()
	assert_eq(c.health, hp_before,
		"a bot 35 m out is a speck — it must close in before it may shoot")

# --- Hunt + engage: released bots come to the player -------------------

func test_bot_seeks_player_from_beyond_engage_range() -> void:
	_make_floor()
	var m := _make_movement()
	m.global_position = Vector3.ZERO
	var bot := _make_bot(Vector3(0.0, 0.9, -35.0))
	bot.target_player = m
	await get_tree().physics_frame
	# The player is at z 0 and the bot hunts from the first frame
	# (the Round-6 hold is gone — Stream E) instead of patrolling.
	var start_dist: float = bot.global_position.distance_to(m.global_position)
	_step_bot(bot, 120) # 2 s at walk 4.8 m/s.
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
	_step_bot(bot, 60) # 1 s.
	var end_dist: float = bot.global_position.distance_to(m.global_position)
	assert_gt(end_dist, start_dist + 0.5,
		"a bot 3 m out backs off toward the 6 m band instead of hugging the player")

# --- Stream F regression: a stationary south-spawn player is hunted ---
func test_stationary_south_spawn_player_is_hunted() -> void:
	# Stream F match 1: the player stood still at the south spawn for
	# the full 5 minutes and took NO damage (HEALTH 100 throughout)
	# because the old hold froze every bot north of the keep. With the
	# hold gone, the farthest bot still closes on a stationary player.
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
		"a bot hunts a stationary south-spawn player across the map instead of waiting")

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
	_step_bot(bot2, 30) # 0.5 s: past 28 m it must drop back to SEEK.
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
	_step_bot(bot, 6) # ~0.1 s: the bot sees the player at the origin.
	assert_true(bot._has_last_seen, "the bot records the last-seen spot while sighted")
	# The player slips behind the wall to (10, 0, 0) — out of sight.
	m.global_position = Vector3(10.0, 0.0, 0.0)
	_step_bot(bot, 90) # 1.5 s of blind seeking.
	# Hunting the last-seen origin (0, 0, 0): the bot moves north
	# (+z) with ~no sideways drift. Hunting the live position
	# (10, 0, 0) would pull it diagonally east (+x).
	assert_true(absf(bot.global_position.x) < 0.5,
		"a blind bot hunts the last-seen spot, not the player's live position")
	assert_true(bot.global_position.z > -10.0,
		"a blind bot closes on the last-seen spot instead of standing still")

# --- The last-seen hypothesis is SPENT on arrival (emulator match 1) ---
# The bots killed the stationary player at the south spawn, the player
# respawned at the far spawn, and for ~4 min no bot came into view:
# each bot had hunted the last-seen death spot, arrived, and anchored
# there — the 0.5 s nav retarget kept re-aiming the agent at the empty
# spot, and the direct-steering fallthrough stalls on the fort. Once
# a bot arrives at the last-seen spot without regaining sight it must
# drop the hypothesis and hunt the LIVE position instead.
# Geometry: open floor, no walls. The player is sighted at the origin
# (15 m, inside the 28 m perception range), then teleports to (0, 0,
# 30) — 45 m from the bot, past the exit range, so no LOS ray is ever
# paid and the bot stays blind while it hunts the origin. The path
# from the origin to the live spot is open, so the only thing that can
# strand the bot is the anchor itself. The discard is checked
# frame-by-frame: the bot is evaluated on its pre-move position, so
# the flag only clears on the frame AFTER it first lands inside the
# 1.0 m arrival radius — the assertion waits for the second frame
# inside the radius. (Horizontal distance: the bot's capsule centre
# rides 0.9 m above the floor, so the 3D distance to the origin
# never drops below 0.9 m.)
func test_last_seen_spent_then_hunts_live_position() -> void:
	_make_floor()
	var m := _make_movement()
	m.global_position = Vector3.ZERO
	var bot := _make_bot(Vector3(0.0, 0.9, -15.0))
	bot.target_player = m
	await get_tree().physics_frame
	_step_bot(bot, 6) # ~0.1 s: the bot sees the player at the origin.
	assert_true(bot._has_last_seen, "the bot records the last-seen spot while sighted")
	# The player slips 45 m away, past the perception range — the bot
	# stays blind and must hunt the last-seen origin first.
	m.global_position = Vector3(0.0, 0.0, 30.0)
	var start_dist: float = bot.global_position.distance_to(m.global_position)
	var saw_discard := false
	var arrived_frames := 0
	for i in range(660): # 11 s: ~3.1 s to the origin, then on north.
		bot._physics_process(1.0 / 60.0)
		var flat := Vector2(bot.global_position.x, bot.global_position.z)
		if flat.distance_to(Vector2.ZERO) < 1.0:
			arrived_frames += 1
			if arrived_frames == 2:
				saw_discard = true
				assert_false(bot._has_last_seen,
					"arriving at the last-seen spot without sight spends the hypothesis")
	assert_true(saw_discard, "the bot reached the last-seen spot during the run")
	assert_gt(bot.global_position.z, 2.0,
		"after spending the last-seen spot the bot walks on toward the player's live position instead of anchoring at the origin")
	assert_lt(bot.global_position.distance_to(m.global_position), start_dist - 10.0,
		"the bot closes on the live position after spending the last-seen spot")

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
		var bot := _make_bot(spec[0], spec[2])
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

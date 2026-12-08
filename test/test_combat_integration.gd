## Combat-integration tests (Combat stream, PvP rebuild).
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
## Covers: kill attribution (_victim_id_for: bot roster id, peer id,
## other -> ""), the respawn delay var (_die honours
## respawn_delay_secs), the spawn-protection guard (a real
## MatchController: a protected player takes no damage), the spawner
## slot / target-count logic (set_target_count, despawn_bot, get_bot,
## alive_count, slot re-use), the new PvP spawn positions (none inside
## the fort platform, all facing into the arena), and the grenade
## victim-id param (old 2-arg call still works, 3-arg call attributes).
extends GutTest

const AK := WeaponDefs.WeaponKind.AK

var _mc: MatchController = null


func after_each() -> void:
	if _mc != null and is_instance_valid(_mc):
		_mc.free()
	_mc = null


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


func _set_owner_recursive(node: Node, owner_root: Node) -> void:
	# Mirror of main.gd: only CHILDREN get an owner (the packed root
	# owns itself); setting a node's owner to itself errors.
	for child in node.get_children():
		child.owner = owner_root
		_set_owner_recursive(child, owner_root)


func _make_bot_template() -> PackedScene:
	var bot := BotController.new()
	bot.name = "Bot"
	bot.collision_layer = 2
	bot.collision_mask = 1
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(shape)
	_set_owner_recursive(bot, bot)
	var packed := PackedScene.new()
	var err: Error = packed.pack(bot)
	assert_eq(err, OK, "the test bot template packs")
	bot.free() # free now, not queue_free: the PackedScene holds its own copy.
	return packed


func _make_spawner() -> BotSpawner:
	var spawner := BotSpawner.new()
	spawner.bot_scene = _make_bot_template()
	add_child_autofree(spawner)
	return spawner


func _step_mc(mc: MatchController, secs: float) -> void:
	var remaining := secs
	while remaining > 0.0:
		var dt := minf(remaining, 0.1)
		mc._process(dt)
		remaining -= dt


# --- _victim_id_for ------------------------------------------------------

func test_victim_id_for_bot_returns_roster_id() -> void:
	var c := _make_combat(_make_movement())
	var bot := BotController.new()
	bot.roster_id = "bot-2"
	add_child_autofree(bot)
	assert_eq(c._victim_id_for(bot), "bot-2", "a bot reports its roster id")
	assert_eq(c.last_hit_victim_id, "bot-2", "last_hit_victim_id tracks the bot")
	assert_eq(c.last_hit_victim_name, "BOT-2", "the bot display name reads BOT-2")


func test_victim_id_for_player_sync_returns_peer_id() -> void:
	var c := _make_combat(_make_movement())
	var peer := PlayerSync.new()
	peer.peer_id = 7
	peer.player_name = "Alice"
	add_child_autofree(peer)
	assert_eq(c._victim_id_for(peer), "7", "a remote player reports its peer id as a string")
	assert_eq(c.last_hit_victim_name, "Alice", "the peer display name is its player name")


func test_victim_id_for_other_returns_empty() -> void:
	var c := _make_combat(_make_movement())
	var other := Node3D.new()
	add_child_autofree(other)
	assert_eq(c._victim_id_for(other), "", "world geometry has no victim id")
	assert_eq(c.last_hit_victim_name, "", "and no victim name")


# --- Respawn delay -------------------------------------------------------

func test_respawn_delay_defaults_to_game_config() -> void:
	var c := _make_combat(_make_movement())
	assert_eq(c.respawn_delay_secs, GameConfig.RESPAWN_DELAY_SECS,
		"the delay defaults to the shipped const (0 = instant)")


func test_die_uses_respawn_delay_secs() -> void:
	var c := _make_combat(_make_movement())
	c.respawn_delay_secs = MatchController.RESPAWN_DELAY_SECS
	assert_true(c.apply_damage(200.0, false), "lethal damage kills")
	assert_true(c.is_dead, "the player is dead")
	assert_almost_eq(c._respawn_timer, 3.0, 0.001, "_die arms the 3 s MatchController delay")
	c._process(2.0)
	assert_true(c.is_dead, "still dead 2 s in")
	c._process(1.5)
	assert_false(c.is_dead, "respawned after the delay elapses")
	assert_eq(c.health, GameConfig.MAX_HEALTH, "a fresh life starts at full health")


# --- Spawn protection ----------------------------------------------------

func test_spawn_protected_player_takes_no_damage() -> void:
	_mc = MatchController.new()
	_mc.add_local_player("YOU")
	_mc.start_match()
	# Kill the player in the controller, then step past the respawn
	# delay: _do_respawn grants 3 s of spawn protection.
	assert_true(_mc.record_death("local", AK), "the death records")
	_step_mc(_mc, MatchController.RESPAWN_DELAY_SECS + 0.1)
	assert_true(_mc.is_spawn_protected("local"), "the respawned player is protected")
	var c := _make_combat(_make_movement())
	c.match_controller = _mc
	assert_false(c.apply_damage(50.0, false), "protected damage is refused")
	assert_eq(c.health, GameConfig.MAX_HEALTH, "health is untouched while protected")


func test_unprotected_player_takes_damage() -> void:
	_mc = MatchController.new()
	_mc.add_local_player("YOU")
	_mc.start_match()
	assert_false(_mc.is_spawn_protected("local"), "no protection at match start")
	var c := _make_combat(_make_movement())
	c.match_controller = _mc
	assert_false(c.apply_damage(50.0, false), "50 damage does not kill")
	assert_eq(c.health, 50.0, "unprotected damage lands")


func test_spawn_protected_bot_takes_no_damage() -> void:
	_mc = MatchController.new()
	_mc.add_local_player("YOU")
	_mc.start_match()
	# Bots get protection the same way: a bot death + respawn in the
	# controller grants it (record_death -> _do_respawn).
	assert_true(_mc.record_death("bot-1", AK), "the bot death records")
	_step_mc(_mc, MatchController.RESPAWN_DELAY_SECS + 0.1)
	assert_true(_mc.is_spawn_protected("bot-1"), "the respawned bot is protected")
	var bot := BotController.new()
	bot.roster_id = "bot-1"
	bot.match_controller = _mc
	add_child_autofree(bot)
	assert_false(bot.apply_damage(50.0, false, Vector3.ZERO), "protected bot damage is refused")
	assert_eq(bot.health, GameConfig.MAX_HEALTH, "the bot keeps full health while protected")


# --- Spawner: PvP positions ----------------------------------------------

func test_spawner_positions_clear_of_fort_platform() -> void:
	for spec in BotSpawner.BOTS:
		var pos: Vector3 = spec[0]
		var inside: bool = pos.x > -8.0 and pos.x < 8.0 and pos.z > -8.0 and pos.z < 8.0
		assert_false(inside, "spawn %s must not sit inside the fort platform (x -8..8, z -8..8)" % pos)


func test_spawner_yaws_face_into_arena() -> void:
	for spec in BotSpawner.BOTS:
		var pos: Vector3 = spec[0]
		var yaw: float = deg_to_rad(float(spec[1]))
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var to_centre: Vector3 = (Vector3.ZERO - pos).normalized()
		assert_true(fwd.dot(to_centre) > 0.9, "spawn %s yaw %s must face into the arena" % [pos, spec[1]])


# --- Spawner: slot / target-count logic -----------------------------------

func test_spawner_set_target_count_tops_up_one_per_frame() -> void:
	var spawner := _make_spawner()
	spawner.set_target_count(2)
	assert_eq(spawner.target_count, 2, "target count sticks")
	assert_eq(spawner.alive_count(), 0, "nothing spawned yet")
	spawner._process(0.016)
	assert_eq(spawner.alive_count(), 1, "one bot per _process call")
	spawner._process(0.016)
	assert_eq(spawner.alive_count(), 2, "second frame tops up to the target")
	spawner._process(0.016)
	assert_eq(spawner.alive_count(), 2, "no over-spawn past the target")


func test_spawner_set_target_count_clamps() -> void:
	var spawner := _make_spawner()
	spawner.set_target_count(9)
	assert_eq(spawner.target_count, 4, "target clamps to the 4 slots")
	spawner.set_target_count(-3)
	assert_eq(spawner.target_count, 0, "target clamps to 0")


func test_spawner_bots_get_roster_ids_and_new_map_positions() -> void:
	var spawner := _make_spawner()
	spawner.set_target_count(4)
	for i in range(4):
		spawner._process(0.016)
	assert_eq(spawner.alive_count(), 4, "four bots alive")
	for i in range(4):
		var bot := spawner.get_bot("bot-%d" % (i + 1))
		assert_not_null(bot, "bot-%d exists" % (i + 1))
		assert_eq(bot.global_position, (BotSpawner.BOTS[i] as Array)[0],
			"bot-%d spawns at its PvP slot position" % (i + 1))
	assert_null(spawner.get_bot("bot-5"), "no bot-5 on the roster")


func test_spawner_despawn_frees_slot_for_respawn() -> void:
	var spawner := _make_spawner()
	spawner.set_target_count(4)
	for i in range(4):
		spawner._process(0.016)
	spawner.despawn_bot("bot-2")
	assert_eq(spawner.alive_count(), 3, "despawn drops the live count")
	assert_null(spawner.get_bot("bot-2"), "bot-2 is gone")
	spawner._process(0.016)
	assert_eq(spawner.alive_count(), 4, "the top-up re-spawns into the free slot")
	var bot := spawner.get_bot("bot-2")
	assert_not_null(bot, "the replacement is bot-2 again, not bot-5")
	assert_eq(bot.global_position, (BotSpawner.BOTS[1] as Array)[0],
		"the replacement takes the freed slot's position")


func test_spawner_reset_clears_target_and_counts() -> void:
	var spawner := _make_spawner()
	spawner.set_target_count(2)
	spawner._process(0.016)
	spawner._process(0.016)
	assert_eq(spawner.alive_count(), 2, "two bots before reset")
	spawner.reset()
	assert_eq(spawner.alive_count(), 0, "reset clears the live bots")
	assert_eq(spawner.target_count, 0, "reset clears the target count")
	assert_eq(spawner.spawned_count, 0, "reset clears the spawn counter")
	spawner._process(0.016)
	assert_eq(spawner.alive_count(), 0, "no top-up after reset without a target")


# --- Grenade victim id ----------------------------------------------------

func test_grenade_hit_two_arg_call_still_works() -> void:
	var c := _make_combat(_make_movement())
	var attributed: Array = []
	c.kill_attributed.connect(func(victim_id: String, _w: int): attributed.append(victim_id))
	c.register_grenade_hit(50.0, true)
	assert_eq(c.kills, 1, "the old 2-arg grenade kill still counts")
	assert_true(attributed.is_empty(), "with no victim id nothing is attributed")


func test_grenade_hit_three_arg_call_attributes_kill() -> void:
	var c := _make_combat(_make_movement())
	var attributed: Array = []
	c.kill_attributed.connect(func(victim_id: String, w: int): attributed.append([victim_id, w]))
	c.register_grenade_hit(98.0, true, "bot-3")
	assert_eq(c.kills, 1, "the grenade kill counts")
	assert_eq(attributed.size(), 1, "the kill is attributed once")
	assert_eq(attributed[0][0], "bot-3", "the victim id travels with the kill")
	assert_eq(attributed[0][1], c.current_weapon, "the weapon kind travels with the kill")


func test_grenade_victim_id_for_bot_and_peer() -> void:
	var g := Grenade.new()
	add_child_autofree(g)
	var bot := BotController.new()
	bot.roster_id = "bot-4"
	add_child_autofree(bot)
	assert_eq(g._victim_id_for(bot), "bot-4", "a grenade-hit bot reports its roster id")
	var peer := PlayerSync.new()
	peer.peer_id = 12
	add_child_autofree(peer)
	assert_eq(g._victim_id_for(peer), "12", "a grenade-hit peer reports its peer id")
	var other := Node3D.new()
	add_child_autofree(other)
	assert_eq(g._victim_id_for(other), "", "anything else reports no victim")

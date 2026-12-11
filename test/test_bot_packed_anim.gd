## BUILD 13 — packed-bot animation regression.
## Patrick (BUILD 12 playtest): "the bots movement, the animations was not even there,
## they were just sliding up and down."
## Root cause: BotController.character_anim is a plain var assigned only on the
## pre-pack bot in Main._build_bot_template(); PackedScene.pack() does not serialize
## that reference, so every spawned bot had character_anim == null, drive_bot()
## never ran, and the AnimationTree sat in the "Start" pseudo-state forever
## (its AUTO transition never fires in the real game — character_animation.gd ~1755).
## The bots glided across the plaza in the bind pose while their positions moved.
## The fix: BotController._ready() re-binds character_anim from its own child, and
## CharacterAnimation._ready() travels to "Alive". This test instantiates the
## PACKED template exactly the way BotSpawner does and proves the bot animates.
## It must FAIL on the old code (character_anim null) and PASS on the fix.
extends GutTest

var _packed: PackedScene = null

func before_all() -> void:
	# Build the real template the way Main does — no _ready runs on the
	# out-of-tree instance, so this is just the template builder.
	var main_script: GDScript = load("res://scripts/main.gd")
	var main: Node = main_script.new()
	_packed = main._build_bot_template()
	main.free()
	assert_not_null(_packed, "the bot template packs")

func _make_floor() -> void:
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	floor_shape.shape = box
	floor_shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_shape)
	add_child_autofree(floor_body)

## Instantiate the PACKED template exactly the way BotSpawner.spawn_next()
## does: init before add_child, then enter the tree.
func _spawn_packed_bot() -> BotController:
	var bot: BotController = _packed.instantiate() as BotController
	assert_not_null(bot, "the packed template instantiates a BotController")
	bot.init_bot(BotController.BotPattern.WALK, Vector3(0.0, 0.9, 0.0), 180.0)
	add_child_autofree(bot)
	return bot

## The tree's travel("Alive") only takes effect on the next processed
## frame (see test_remote_rig.gd) — poll for it, the same way.
func _wait_alive(anim: CharacterAnimation, frames: int = 10) -> bool:
	for i in range(frames):
		await get_tree().process_frame
		if anim.current_tree_state() == "Alive":
			return true
	return anim.current_tree_state() == "Alive"

func test_packed_bot_has_character_anim_and_reaches_alive() -> void:
	_make_floor()
	var bot := _spawn_packed_bot()
	assert_not_null(bot.character_anim, "a bot from the packed template has its CharacterAnimation bound — on BUILD 12 it was null and the bot glided in the bind pose")
	if bot.character_anim == null:
		return
	# BUILD 13 — rig duplication: _set_owner_recursive used to overwrite
	# the rig-instance nodes' owner to the bot, so pack() inlined a
	# second copy of the rig alongside the instance reference — two
	# Armatures / two AnimationPlayers, the tree driving the orphan
	# set while the visible body stayed in the bind pose, and 7 leaked
	# nodes per bot on free. One rig set, no orphans.
	assert_eq(_count_nodes_of_class(bot, "Skeleton3D"), 1, "the packed bot has exactly one skeleton (no duplicated rig)")
	assert_eq(_count_nodes_of_class(bot, "AnimationPlayer"), 1, "the packed bot has exactly one AnimationPlayer (no duplicated rig)")
	assert_true(await _wait_alive(bot.character_anim), "the packed bot's tree reaches Alive, not Start")

func _count_nodes_of_class(node: Node, cls: String) -> int:
	var count := 1 if node.get_class() == cls else 0
	for child in node.get_children():
		count += _count_nodes_of_class(child, cls)
	return count

func test_packed_bot_thigh_moves_at_walk_speed() -> void:
	_make_floor()
	var bot := _spawn_packed_bot()
	var anim: CharacterAnimation = bot.character_anim
	if anim == null:
		assert_not_null(anim, "character_anim must be bound for the walk test")
		return
	assert_true(await _wait_alive(anim), "the bot reaches Alive before the walk test")
	var thigh: int = anim.skeleton.find_bone("thigh_l")
	assert_true(thigh >= 0, "the UAL rig has a thigh_l bone")
	# The bot's own _physics_process patrols (no target known) via
	# InputFrame into the shared movement sim, which drives the rig.
	var before: Quaternion = anim.skeleton.get_bone_pose_rotation(thigh)
	var max_swing := 0.0
	for i in range(60):
		await get_tree().physics_frame
		var angle: float = before.angle_to(anim.skeleton.get_bone_pose_rotation(thigh))
		max_swing = maxf(max_swing, angle)
	assert_almost_eq(anim.current_blend(), 4.1, 0.7, "a patrolling bot blends to its walk speed, not 0")
	assert_true(max_swing > 0.3, "the thigh swings at walk speed (max %.2f rad) — a frozen bot reads ~0" % max_swing)

func test_packed_bot_death_and_respawn() -> void:
	_make_floor()
	var bot := _spawn_packed_bot()
	var anim: CharacterAnimation = bot.character_anim
	if anim == null:
		assert_not_null(anim, "character_anim must be bound for the death test")
		return
	assert_true(await _wait_alive(anim), "the bot reaches Alive before the death test")
	var killed: bool = bot.apply_damage(1000.0, false, Vector3.ZERO)
	assert_true(killed, "lethal damage kills the bot")
	var dead := false
	for i in range(10):
		await get_tree().process_frame
		if anim.current_tree_state() == "Dead":
			dead = true
			break
	assert_true(dead, "a killed packed bot travels to Dead")
	# Let the 0.25 s Alive -> Dead xfade finish before reviving: a
	# travel issued mid-xfade finds no Dead -> Respawn transition (the
	# current node is still Alive) and is silently dropped — the same
	# settle wait test_anim uses (it waits out the whole fall first).
	for i in range(20):
		await get_tree().physics_frame
	# Expire the 3 s respawn timer (owned by the shared combat
	# now, §7), then the bot revives.
	bot.combat._process(3.1)
	var respawning := false
	for i in range(10):
		await get_tree().process_frame
		if anim.current_tree_state() == "Respawn":
			respawning = true
			break
	assert_true(respawning, "respawn plays the get-up clip first (Dead -> Respawn), not a snap to Alive")
	# Wait out the 1.53 s LayToIdle clip + 0.10 s get-up xfade, then Alive.
	for i in range(120):
		await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Alive", "a respawned packed bot returns to Alive")

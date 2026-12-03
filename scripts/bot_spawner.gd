## BotSpawner — (position, yaw, pattern), the exact Bevy PLAY bots.
class_name BotSpawner
extends Node3D

const BOTS := [
	[Vector3(0.0, 0.9, 13.0), 180.0, BotController.BotPattern.WALK],
	[Vector3(-3.0, 0.9, 22.0), 90.0, BotController.BotPattern.STRAFE],
	[Vector3(6.0, 0.9, 21.0), -90.0, BotController.BotPattern.RUN],
	[Vector3(-2.0, 0.9, 9.5), 180.0, BotController.BotPattern.CROUCH],
]

var bot_scene: PackedScene # assigned by main.gd (the bot prefab)
var target_player: Node3D = null # set by main.gd (the PlayerMovement)
var target_combat: PlayerCombat = null # set by main.gd (player health)
var tracer_pool: TracerPool = null # set by main.gd (shared tracer pool)
var spawned_count := 0
var spawned_bots: Array[BotController] = []

## Staggered spawn: ONE bot per frame (Chimera quota), called from the
## menu controller when the match starts. No asset I/O here — the
## bot scene's character assets are preloaded behind the menu.
## Returns true while more bots remain to spawn.
func spawn_next() -> bool:
	if spawned_count >= BOTS.size() or bot_scene == null:
		return false
	var spec: Array = BOTS[spawned_count]
	var bot: BotController = bot_scene.instantiate() as BotController
	add_child(bot)
	bot.init_bot(spec[2], spec[0], spec[1])
	bot.target_player = target_player
	bot.target_combat = target_combat
	bot.tracer_pool = tracer_pool
	spawned_bots.append(bot)
	spawned_count += 1
	return spawned_count < BOTS.size()

func reset() -> void:
	spawned_count = 0
	for bot in spawned_bots:
		if is_instance_valid(bot):
			bot.queue_free()
	spawned_bots.clear()

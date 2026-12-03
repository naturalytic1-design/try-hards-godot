## BotController + BotSpawner — port of Unity Assets/Scripts/AI/BotController.cs
## (which ported the Bevy practice bots).
## The 4 bots from menu.rs start_match (Android PLAY) and cfg/bots.cfg:
##   bot 0 0.9 13 180   -> walk     (bot 1)
##   bot -3 0.9 22 90   -> strafe 4 (bot 2)
##   bot 6 0.9 21 -90   -> run 5    (bot 3)
##   bot -2 0.9 9.5 180 -> crouch   (bot 4)
## They walk FIXED PATTERNS and walk through cover; they are targets, not
## real enemy AI. Real AI is build-phase work.
## Same-stack lesson (Chimera): bots spawn ONE PER FRAME via quota, and
## spawning a bot does ZERO asset I/O — character visuals are pre-loaded
## with the map (the menu preloads the GLBs behind the menu).
class_name BotController
extends CharacterBody3D

enum BotPattern { WALK, STRAFE, RUN, CROUCH }

signal died(bot: BotController)
signal revived(bot: BotController)

var pattern: int = BotPattern.WALK
var health := GameConfig.MAX_HEALTH
var bot_speed := GameConfig.WALK_SPEED
var yaw_deg := 0.0

var character_anim: Node # CharacterAnimation driver for this bot's rig
var _strafe_timer := 0.0
var _strafe_dir := 1
var _forward := Vector3.FORWARD
var _down_timer := 0.0

func init_bot(p_bot_pattern: int, pos: Vector3, p_yaw_deg: float) -> void:
	pattern = p_bot_pattern
	yaw_deg = p_yaw_deg
	global_position = pos
	rotation = Vector3(0.0, deg_to_rad(yaw_deg), 0.0)
	_forward = -transform.basis.z
	match pattern:
		BotPattern.RUN:
			bot_speed = GameConfig.RUN_SPEED
		BotPattern.CROUCH:
			bot_speed = GameConfig.CROUCH_WALK_SPEED
		_:
			bot_speed = GameConfig.WALK_SPEED

func _ready() -> void:
	floor_snap_length = 0.5

func _physics_process(delta: float) -> void:
	if health <= 0.0:
		# Down for 3 s, then revive (handled by timer in _process).
		velocity = Vector3.ZERO
		return
	var move := Vector3.ZERO
	match pattern:
		BotPattern.WALK, BotPattern.RUN, BotPattern.CROUCH:
			move = _forward * bot_speed
		BotPattern.STRAFE:
			# Oscillate left/right while facing forward (strafe 4).
			_strafe_timer += delta
			if _strafe_timer > 2.0:
				_strafe_timer = 0.0
				_strafe_dir *= -1
			move = transform.basis.x * (4.0 * _strafe_dir)
	move.y = -0.5 # ground snap
	velocity = move
	move_and_slide()
	# Walk through cover on purpose (Bevy behaviour); keep inside the arena.
	if absf(global_position.x) > GameConfig.ARENA_HALF or absf(global_position.z) > GameConfig.ARENA_HALF:
		global_position.x = clampf(global_position.x, -GameConfig.ARENA_HALF, GameConfig.ARENA_HALF)
		global_position.z = clampf(global_position.z, -GameConfig.ARENA_HALF, GameConfig.ARENA_HALF)
		_forward = -_forward
	if character_anim != null and character_anim.has_method("drive_bot"):
		character_anim.drive_bot(self)

func _process(delta: float) -> void:
	if health <= 0.0:
		_down_timer -= delta
		if _down_timer <= 0.0:
			_revive()

## Returns true if this damage killed the bot.
func apply_damage(amount: float, _headshot: bool, _from_pos: Vector3) -> bool:
	if health <= 0.0:
		return false
	health -= amount
	health = maxf(health, 0.0) # PROPERTY: health never goes negative.
	if health <= 0.0:
		if character_anim != null and character_anim.has_method("play_death"):
			character_anim.play_death()
		_down_timer = 3.0 # DUMMY_DOWN_SECS
		died.emit(self)
		return true
	return false

func _revive() -> void:
	health = GameConfig.MAX_HEALTH
	if character_anim != null and character_anim.has_method("play_respawn"):
		character_anim.play_respawn()
	revived.emit(self)

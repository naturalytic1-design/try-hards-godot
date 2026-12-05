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
signal stepped(pos: Vector3) # Combat stream: a footstep (audio hook) — emitted every 2.2 m of ground travel.

var roster_id: String = "" # "bot-1".."bot-4", set by BotSpawner; "" = not on the match roster.
var match_controller: MatchController = null # set by BotSpawner; null = no damage attribution / spawn protection.
var effects: EffectsManager = null # set by BotSpawner; null = no world-space effects.

var pattern: int = BotPattern.WALK
var health := GameConfig.MAX_HEALTH
var bot_speed := GameConfig.WALK_SPEED
var yaw_deg := 0.0

# Return fire (Build stage): the practice bots shoot back. They are still
# targets, not real AI — a fixed interval, a spread cone, no leading, no
# line-of-sight memory. A dead bot stops shooting with everything else.
const BOT_SHOT_DAMAGE := 5.0
const BOT_SHOT_INTERVAL_MIN := 3.0
const BOT_SHOT_INTERVAL_MAX := 4.0
const BOT_SHOT_RANGE := 40.0
const BOT_SHOT_SPREAD_DEG := 3.0
var target_player: Node3D = null # set by BotSpawner (the PlayerMovement)
var target_combat: PlayerCombat = null # set by BotSpawner (player health)
var tracer_pool: TracerPool = null # set by BotSpawner (shared pool)
var _fire_timer := 0.0

var character_anim: Node # CharacterAnimation driver for this bot's rig
var _strafe_timer := 0.0
var _strafe_dir := 1
var _forward := Vector3.FORWARD
# Round-6 F2: the hold. Bots start behind the keep / on the far side
# and do NOT patrol until the player has advanced past z = 20 (about
# 7 m from the south spawn). While holding they stand still — no
# walking into a stationary player's line of fire — but they still
# return fire when the player is visible (the raycast handles cover,
# so a bot behind the keep cannot hit through it). No target_player
# (e.g. a GUT test bot) means no hold: patrol normally, as before.
# The hold latches off the first frame the player crosses the line.
var _holding := true
const HOLD_RELEASE_Z := 20.0
var _down_timer := 0.0
var _stuck_timer := 0.0
var _stuck_last_pos := Vector3.ZERO
var _step_accum := 0.0 # metres travelled since the last stepped emit.

func init_bot(p_bot_pattern: int, pos: Vector3, p_yaw_deg: float) -> void:
	pattern = p_bot_pattern
	yaw_deg = p_yaw_deg
	global_position = pos
	rotation = Vector3(0.0, deg_to_rad(yaw_deg), 0.0)
	_forward = -transform.basis.z
	_fire_timer = randf_range(BOT_SHOT_INTERVAL_MIN, BOT_SHOT_INTERVAL_MAX)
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
	# Round-6 F2 hold release: the player crossing z = 20 releases
	# the hold for good (latched — walking back south does not re-hold).
	if _holding and target_player != null and target_player.global_position.z < HOLD_RELEASE_Z:
		_holding = false
	var move := Vector3.ZERO
	if _holding and target_player != null:
		# Holding: stand still (move stays ZERO). Return fire and the
		# animation drive below still run, so the bot idles visibly
		# and shoots back when the player is in the open.
		pass
	else:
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
	# A wall stops the bot before the arena clamp does (the east wall's
	# inner face is at 35 m, the clamp at 36 m) — without this the run
	# bot walked into the wall and stayed there pushing for the rest of
	# the match (seen in run11: x=35.6 for 8 s). Bounce off the wall.
	if is_on_wall():
		_forward = -_forward
	# Stuck backstop: the keep ramp's foot wedges the walk bot (its top
	# surface reads as FLOOR, not a wall, so is_on_wall() never fires
	# and the bot pushes north with velocity 0 — seen in run12/probe:
	# pinned at z=12.02, hp 100, fwd north, vel 0). If the bot has
	# barely moved in 1 s while trying to walk, turn it around.
	if _stuck_last_pos == Vector3.ZERO:
		_stuck_last_pos = global_position
	_stuck_timer += delta
	if _stuck_timer >= 1.0:
		_stuck_timer = 0.0
		if global_position.distance_to(_stuck_last_pos) < 0.15:
			_forward = -_forward
		_stuck_last_pos = global_position
	# Return fire: one shot per interval at the player's chest, with spread.
	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire_timer = randf_range(BOT_SHOT_INTERVAL_MIN, BOT_SHOT_INTERVAL_MAX)
		_try_shoot()
	# Walk through cover on purpose (Bevy behaviour); keep inside the arena.
	if absf(global_position.x) > GameConfig.ARENA_HALF or absf(global_position.z) > GameConfig.ARENA_HALF:
		global_position.x = clampf(global_position.x, -GameConfig.ARENA_HALF, GameConfig.ARENA_HALF)
		global_position.z = clampf(global_position.z, -GameConfig.ARENA_HALF, GameConfig.ARENA_HALF)
		_forward = -_forward
	# Footsteps: every 2.2 m of ground travel while alive and moving.
	if is_on_floor():
		var h_speed: float = Vector2(velocity.x, velocity.z).length()
		if h_speed > 0.5:
			_step_accum += h_speed * delta
			if _step_accum >= 2.2:
				_step_accum = 0.0
				stepped.emit(global_position)
	if character_anim != null and character_anim.has_method("drive_bot"):
		character_anim.drive_bot(self)

## One hitscan shot at the player's chest. No target, no combat, a dead
## player or an out-of-range player = no shot. The raycast itself handles
## cover (a wall in the way means the shot stops there), and the tracer
## shows the shot even when it misses.
func _try_shoot() -> void:
	if target_player == null or target_combat == null:
		return
	if target_combat.is_dead:
		return
	var from: Vector3 = global_position + Vector3.UP * 1.4
	var aim: Vector3 = target_player.global_position + Vector3.UP * 1.2
	var dir: Vector3 = (aim - from).normalized()
	if from.distance_to(aim) > BOT_SHOT_RANGE:
		return
	var spread_rad: float = deg_to_rad(BOT_SHOT_SPREAD_DEG)
	dir = dir.rotated(Vector3.UP, randf_range(-spread_rad, spread_rad))
	dir = dir.rotated(Vector3.RIGHT, randf_range(-spread_rad, spread_rad))
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + dir * BOT_SHOT_RANGE)
	query.exclude = [get_rid()] # the shot starts inside this bot's capsule
	var hit: Dictionary = space.intersect_ray(query)
	if tracer_pool != null:
		var tracer_end: Vector3 = from + dir * BOT_SHOT_RANGE
		if not hit.is_empty():
			tracer_end = hit["position"]
		tracer_pool.fire(from, tracer_end)
	if effects != null:
		effects.muzzle_flash(from, dir)
	if hit.is_empty():
		return
	if hit["collider"] == target_player:
		if match_controller != null and roster_id != "":
			match_controller.record_damage("local", roster_id, BOT_SHOT_DAMAGE, WeaponDefs.WeaponKind.AK)
		target_combat.apply_damage(BOT_SHOT_DAMAGE, false, global_position)

var _hide_frames := 2 # Review F3: frames to stay hidden after spawn, so the bind pose is never on screen.

func _process(delta: float) -> void:
	# Review F3: the AnimationTree drives the pose in _process, so
	# the first two frames are the ones that take over from the bind
	# pose. Unhide only after them.
	if _hide_frames > 0:
		_hide_frames -= 1
		if _hide_frames == 0:
			visible = true
	if health <= 0.0:
		_down_timer -= delta
		if _down_timer <= 0.0:
			_revive()

## Returns true if this damage killed the bot.
func apply_damage(amount: float, _headshot: bool, _from_pos: Vector3) -> bool:
	if match_controller != null and roster_id != "" and match_controller.is_spawn_protected(roster_id):
		return false # a protected spawn takes no damage.
	if health <= 0.0:
		return false
	health -= amount
	health = maxf(health, 0.0) # PROPERTY: health never goes negative.
	if health <= 0.0:
		if character_anim != null and character_anim.has_method("play_death"):
			character_anim.play_death()
		if effects != null:
			effects.death_burst(global_position + Vector3.UP * 0.9)
		_down_timer = 3.0 # DUMMY_DOWN_SECS
		died.emit(self)
		return true
	return false

func _revive() -> void:
	health = GameConfig.MAX_HEALTH
	if character_anim != null and character_anim.has_method("play_respawn"):
		character_anim.play_respawn()
	revived.emit(self)

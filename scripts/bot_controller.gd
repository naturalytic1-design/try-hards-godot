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
##
## BUILD 12 Stream E — bots fight VISIBLY. The BUILD 11 playtest (two
## 5-min matches, both 0-0 "YOU WIN" by default, player health 100->75
## and 100->65) showed bots shooting the player without ever being seen:
## a bot fired whenever its raycast to the player was clear — from
## behind the player, from 40 m away, from a lane the player never
## looked down. The player took damage from nowhere and never got a
## fight they could see, so nothing ever resolved. Two fixes here:
## 1. MUTUAL-VISIBILITY FIRE GATE (_try_shoot): a bot only shoots when
##    the player can SEE the bot — line of sight clear AND the bot
##    inside the player's camera frustum AND within 30 m. If a bot
##    fires, it is on screen and the player can shoot back. Damage is
##    NOT lowered and bots are NOT made easier to kill — the fight is
##    made visible instead.
## 2. HUNT + ENGAGE (replaces the fixed patrol patterns once the hold
##    releases): a bot with no line of sight, or too far away, SEEKS
##    the player — NavigationAgent3D on the arena navmesh, direct
##    steering fallback when no nav map exists — until it has line of
##    sight inside 25 m, then ENGAGES: it faces the player, strafes
##    visibly at 6-25 m, backs off if closer than 6 m, and fires
##    through the gate above. Patterns survive as speed/flavour only
##    (RUN hunts faster, CROUCH slower, STRAFE sidesteps at full pace).
class_name BotController
extends CharacterBody3D

enum BotPattern { WALK, STRAFE, RUN, CROUCH }

signal died(bot: BotController)
signal revived(bot: BotController)
signal stepped(pos: Vector3, kind: String) # §6 footstep + gait kind (audio radius) — every 2.2 m of ground travel.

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
# Stream E — engagement spec (gamedev-gameplay-systems Step 1: the
# spec before the code).
# PURPOSE : the player must SEE the fight: every bot shot comes from a
#           bot on screen, and every bot closes in until it is.
# INPUTS  : player position + camera (view rig), line of sight, range.
# STATE   : SEEK (close in) / ENGAGE (strafe + fire in the band) /
#           DEAD (down 3 s, then revive). No hold state any more.
# RULES   : (in evaluation order)
#           1. A bot fires only with line of sight AND inside the
#              player's camera view AND within 30 m (mutual visibility).
#           2. With sight inside 25 m it ENGAGES: faces the player,
#              strafes at 6-25 m, backs off closer than 6 m.
#           3. Past 28 m, or without sight, it SEEKS: navmesh toward
#              the last-seen position (live position while sighted);
#              arriving at the last-seen spot without sight spends
#              the hypothesis — the bot then hunts the live position.
#           4. ENGAGE enter 25 m / exit 28 m (hysteresis — no flicker).
#           5. Damage (5) and fire interval (3-4 s) are UNCHANGED:
#              the fight is made visible, not easier.
# FEEDBACK: the bot itself on screen (facing the player, strafing),
#           muzzle flash + tracer on every shot, health loss only
#           ever from a visible shooter.
const ENGAGE_RANGE_MIN := 6.0
const ENGAGE_RANGE_MAX := 25.0 # ENGAGE enter threshold (see rule 4).
const ENGAGE_RANGE_EXIT := 28.0 # ENGAGE exit threshold: hysteresis
# (game-ai FSM gotcha) — one threshold at 25 m would toggle SEEK /
# ENGAGE every perception tick at the boundary; entering at 25 and
# leaving only past 28 gives the strafe room to breathe.
const VISIBILITY_RANGE_MAX := 30.0
const VISIBILITY_EDGE_MARGIN := 0.85 # the bot must sit inside 85% of
# the camera half-FOV — comfortably in frame, not on the screen edge.
const LOS_CHECK_INTERVAL := 0.2 # s between line-of-sight rechecks:
# perception on a timer at 5 Hz (game-ai: write perception once, on a
# 5-10 Hz timer; decisions read the cached facts, never raycast).
const SEEK_REPATH_SECS := 0.5 # s between nav retargets while seeking
# (game-ai pathfinding: repath every 0.25-0.5 s, staggered per bot).
var target_player: Node3D = null # set by BotSpawner (the PlayerMovement)
var target_combat: PlayerCombat = null # set by BotSpawner (player health)
var tracer_pool: TracerPool = null # set by BotSpawner (shared pool)
var _fire_timer := 0.0

var character_anim: Node # CharacterAnimation driver for this bot's rig
var world_model: WorldModel = null # §6 body: slots + hitboxes + LOD
var outfit_id := "default"
var _strafe_timer := 0.0
var _strafe_dir := 1
var _forward := Vector3.FORWARD
# Stream E (BUILD 12): the Round-6 F2 HOLD is REMOVED. The hold froze
# bots north of the keep until the player crossed z = 20 — a stopgap
# "until the hunting-bot AI arrives", because standing still farmed
# bots that walked into the player's line of fire. Stream E IS that
# hunting AI: a bot now seeks the player from the start and engages
# in the open, so standing still loses the angle instead of farming
# it. Stream F proved the hold's cost: a player who stood still at
# the south spawn for a full 5-minute match took NO damage at all
# (HEALTH 100 throughout) — a silent wait, not a fight. With the
# hold gone, the same stationary player is hunted and engaged
# visibly within seconds.
var _down_timer := 0.0
var _stuck_timer := 0.0
var _stuck_last_pos := Vector3.ZERO
var _step_accum := 0.0 # metres travelled since the last stepped emit.
# Stream E engagement state.
var _nav_agent: NavigationAgent3D = null # SEEK steering; null until _ready.
var _los_cached := false # line of sight to the player, rechecked at LOS_CHECK_INTERVAL.
var _los_timer := 0.0
var _last_seen_pos := Vector3.ZERO # where the player was last SEEN
# (game-ai perception gotcha: never chase the live position after
# sight is lost — hunt the last-known spot, then re-acquire).
var _has_last_seen := false # true once the bot has seen the player.
var _repath_timer := 0.0
var _engaged := false # true while strafing in the 6-25 m fight band.
var _seeking := false # true while closing distance on the player.
var _using_nav := false # true while the nav agent (not fallback steering) drives SEEK.
var _last_seek_dir := Vector3.FORWARD # direction to the player at the last SEEK step.
var _detour_timer := 0.0 # fallback steering only: seconds left sidestepping a wall.
var _detour_vec := Vector3.ZERO # fallback steering only: the sidestep direction.
var _detour_side := 1 # fallback steering only: alternates the detour side per stall.

func init_bot(p_bot_pattern: int, pos: Vector3, p_yaw_deg: float) -> void:
	pattern = p_bot_pattern
	yaw_deg = p_yaw_deg
	# init_bot runs BEFORE add_child (see BotSpawner.spawn_next): the
	# bot must never enter the physics space at the origin. Outside
	# the tree there is no global transform yet, so set the local
	# position (identical while the parent is at the origin, as it is
	# for the spawner and the tests); inside the tree, set global.
	if is_inside_tree():
		global_position = pos
	else:
		position = pos
	rotation = Vector3(0.0, deg_to_rad(yaw_deg), 0.0)
	_forward = -transform.basis.z
	_fire_timer = randf_range(BOT_SHOT_INTERVAL_MIN, BOT_SHOT_INTERVAL_MAX)
	# Stagger the nav retargets (game-ai pathfinding: repath every
	# 0.25-0.5 s, STAGGERED) so the four bots do not all repath on the
	# same frame.
	_repath_timer = randf_range(0.0, SEEK_REPATH_SECS)
	match pattern:
		BotPattern.RUN:
			bot_speed = GameConfig.RUN_SPEED
		BotPattern.CROUCH:
			bot_speed = GameConfig.CROUCH_WALK_SPEED
		_:
			bot_speed = GameConfig.WALK_SPEED

func _ready() -> void:
	floor_snap_length = 0.5
	# BUILD 13 — frozen-bot fix: PackedScene.pack() does not serialize
	# the plain-var character_anim reference (assigned only on the
	# pre-pack bot in Main._build_bot_template), so every spawned bot
	# had character_anim == null, drive_bot() never ran and the bot
	# glided in the bind pose. Re-bind it from our own child on spawn;
	# children already exist when _ready runs.
	if character_anim == null:
		character_anim = get_node_or_null("CharacterAnimation")
	# Stream E: the SEEK leg steers on the arena navmesh (baked by
	# ArenaPvP). No avoidance — four bots do not need it, and it keeps
	# the steering deterministic. With no nav map (headless test, or
	# the bake still running) _seek_move falls back to direct steering.
	# §6 WorldModel over the rig (slots, hitboxes, LOD). Built at
	# spawn, not in the packed template — pack() drops runtime
	# children (BUILD 13 lesson); the slot split is cached static.
	if character_anim != null and get_node_or_null("WorldModel") == null:
		world_model = WorldModel.new()
		world_model.name = "WorldModel"
		add_child(world_model)
		world_model.setup(character_anim as CharacterAnimation, self, self, false)
		world_model.apply_outfit_by_id(outfit_id)
		world_model.set_weapon_id("ak47")
	_nav_agent = NavigationAgent3D.new()
	_nav_agent.path_desired_distance = 0.5
	_nav_agent.target_desired_distance = 1.0
	_nav_agent.avoidance_enabled = false
	add_child(_nav_agent)

func _physics_process(delta: float) -> void:
	if health <= 0.0:
		# Down for 3 s, then revive (handled by timer in _process).
		velocity = Vector3.ZERO
		return
	# Stream E: no hold any more (see above) — a released bot hunts
	# and engages from the first frame, even for a stationary player.
	var move: Vector3 = _engagement_move(delta)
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
	# Stream E: the response depends on what the bot is doing — an
	# engaged bot strafing into a wall flips its strafe, a seeking
	# bot on fallback steering sidesteps around the wall for 1.5 s
	# (the nav agent routes around walls itself, so it needs nothing),
	# and a patrolling bot (no target) flips _forward as before.
	if _stuck_last_pos == Vector3.ZERO:
		_stuck_last_pos = global_position
	_stuck_timer += delta
	if _stuck_timer >= 1.0:
		_stuck_timer = 0.0
		if global_position.distance_to(_stuck_last_pos) < 0.15:
			if _engaged:
				_strafe_dir *= -1
			elif _seeking and not _using_nav:
				_detour_side *= -1
				_detour_vec = Vector3(-_last_seek_dir.z, 0.0, _last_seek_dir.x) * _detour_side
				_detour_timer = 1.5
			elif not _seeking:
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
				var gait := "footstep_crouch" if pattern == BotPattern.CROUCH \
					else ("footstep_sprint" if h_speed > 5.0 else "footstep_walk")
				stepped.emit(global_position, gait)
	if world_model != null:
		# Offline bots feed the same snapshot seam remotes use (§6).
		world_model.drive_from_snapshot(make_snapshot(Time.get_ticks_msec() / 1000.0))
	elif character_anim != null and character_anim.has_method("drive_bot"):
		character_anim.drive_bot(self)

## This bot's replicated state (§6 snapshot; Step 7 wire form).
func make_snapshot(time: float) -> PlayerSnapshot:
	var snap := PlayerSnapshot.new()
	snap.time = time
	snap.position = global_position
	snap.yaw = rotation.y
	snap.speed = bot_speed if health > 0.0 else 0.0
	snap.weapon_id = "ak47"
	snap.outfit_id = outfit_id
	snap.alive = health > 0.0
	if health <= 0.0:
		snap.movement_state = CharacterAnimation.RemoteState.DEAD
		snap.stance = PlayerSnapshot.Stance.PRONE
	elif pattern == BotPattern.CROUCH:
		snap.movement_state = CharacterAnimation.RemoteState.CROUCH
		snap.stance = PlayerSnapshot.Stance.CROUCH
	else:
		snap.movement_state = CharacterAnimation.RemoteState.MOVE
		snap.stance = PlayerSnapshot.Stance.STAND
	var vel_local: Vector3 = global_transform.basis.inverse() * Vector3(velocity.x, 0.0, velocity.z)
	snap.move_dir = Vector2(vel_local.x, -vel_local.z)
	if target_player != null:
		var to_target: Vector3 = target_player.global_position + Vector3.UP * 1.2 \
			- (global_position + Vector3.UP * 1.4)
		var horizontal := Vector2(to_target.x, to_target.z).length()
		snap.pitch = atan2(to_target.y, maxf(horizontal, 0.01))
	return snap

func set_outfit(p_outfit_id: String) -> void:
	outfit_id = p_outfit_id
	if world_model != null:
		world_model.apply_outfit_by_id(p_outfit_id)

## Stream E — engagement movement. A released bot either ENGAGES (line
## of sight inside 25 m: face the player and strafe in the fight band)
## or SEEKS (no line of sight, or too far: close the distance). With no
## target at all (a GUT test bot) it falls back to the old fixed
## patterns, so the no-target behaviour is unchanged.
## Layering (game-ai): perceive (the LOS timer below writes
## _los_cached / _last_seen_pos) -> decide (this function, reading
## only those cached facts) -> path/steer (_seek_move, _engage_move)
## -> animate (drive_bot at the end of _physics_process). Decisions
## never raycast; steering never decides.
func _engagement_move(delta: float) -> Vector3:
	if target_player == null:
		_engaged = false
		_seeking = false
		return _pattern_move(delta)
	var to_player: Vector3 = target_player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	var dir := to_player / dist if dist > 0.001 else Vector3.FORWARD
	_los_timer -= delta
	if _los_timer <= 0.0:
		_los_timer = LOS_CHECK_INTERVAL
		# Perception, cheap to expensive (game-ai): beyond the exit
		# range the decision is SEEK whatever the ray says — don't
		# pay for the raycast. Inside range, one ray to the chest.
		_los_cached = false
		if dist <= ENGAGE_RANGE_EXIT:
			_los_cached = _has_los_to_player()
		if _los_cached:
			_last_seen_pos = target_player.global_position
			_has_last_seen = true
	# Hysteresis (game-ai FSM gotcha): enter the fight at 25 m, leave
	# it only past 28 m. One threshold would toggle SEEK / ENGAGE
	# every perception tick at the boundary; the band also fits the
	# strafe, which stretches the range to ~27.5 m at full sidestep.
	if _engaged:
		if _los_cached and dist <= ENGAGE_RANGE_EXIT:
			return _engage_move(delta, dir, dist)
		return _seek_move(delta, dir, dist)
	if _los_cached and dist <= ENGAGE_RANGE_MAX:
		return _engage_move(delta, dir, dist)
	return _seek_move(delta, dir, dist)

## ENGAGE: face the player and strafe sideways in the 6-25 m band.
## Facing the player is what makes the fight visible — the player sees
## the bot's front, its rifle and its muzzle flash — and drive_bot
## reads body-local velocity, so lateral movement plays the strafe
## clip instead of a forward run. Closer than 6 m the bot backs off
## while strafing, so it never hugs the player.
func _engage_move(delta: float, dir_to_player: Vector3, dist: float) -> Vector3:
	_engaged = true
	_seeking = false
	rotation.y = atan2(-dir_to_player.x, -dir_to_player.z)
	_forward = -transform.basis.z
	_strafe_timer += delta
	if _strafe_timer > 2.0:
		_strafe_timer = 0.0
		_strafe_dir *= -1
	var strafe_speed := bot_speed * 0.6
	if pattern == BotPattern.STRAFE:
		strafe_speed = bot_speed # the strafe bot sidesteps at full pace.
	var move: Vector3 = transform.basis.x * (strafe_speed * _strafe_dir)
	if dist < ENGAGE_RANGE_MIN:
		move += -dir_to_player * bot_speed * 0.5
	return move

## SEEK: close the distance until the bot has line of sight inside
## 25 m. The nav agent routes around the fort platform (a straight
## walk stalls on its face); with no nav map — headless test, or the
## bake still running — direct steering with the wall-bounce, stuck
## detour and arena clamp backstops does the same job in the open.
## The agent computes the path and feeds the next waypoint into
## steering (game-ai steering gotcha: never let the agent AND the
## steering both move the body — the agent only suggests a direction).
func _seek_move(delta: float, dir_to_player: Vector3, _dist: float) -> Vector3:
	_engaged = false
	_seeking = true
	# Last-known position (game-ai omniscience gotcha): sighted, hunt
	# the live position; blind, hunt where the player was LAST SEEN.
	var seek_target: Vector3 = target_player.global_position
	if not _los_cached and _has_last_seen:
		seek_target = _last_seen_pos
	var to_seek: Vector3 = seek_target - global_position
	to_seek.y = 0.0
	# Arriving at the last-seen spot without regaining sight spends
	# the hypothesis: drop it and hunt the LIVE position. Without
	# this the bot anchors on the empty spot — the 0.5 s nav retarget
	# below keeps re-aiming the agent at it, and the direct-steering
	# fallthrough's straight line stalls on the fort platform face.
	# Emulator match 1: the bots sat at the death location ~4 min
	# while the respawned player waited untouched at the far spawn.
	# The 1.0 m arrival radius matches the nav agent's
	# target_desired_distance, so both paths discard at the same spot.
	if not _los_cached and _has_last_seen and to_seek.length() < 1.0:
		_has_last_seen = false
		seek_target = target_player.global_position
		to_seek = seek_target - global_position
		to_seek.y = 0.0
	var seek_dir: Vector3 = to_seek.normalized() if to_seek.length() > 0.001 else dir_to_player
	_last_seek_dir = seek_dir
	_using_nav = false
	if _nav_agent != null and _nav_agent.get_navigation_map().is_valid():
		_repath_timer -= delta
		if _repath_timer <= 0.0:
			_repath_timer = SEEK_REPATH_SECS
			_nav_agent.target_position = seek_target
		if not _nav_agent.is_navigation_finished():
			var next: Vector3 = _nav_agent.get_next_path_position()
			var step: Vector3 = next - global_position
			step.y = 0.0
			if step.length() > 0.2:
				var ndir := step.normalized()
				rotation.y = atan2(-ndir.x, -ndir.z)
				_forward = -transform.basis.z
				_using_nav = true
				return ndir * bot_speed
	if _detour_timer > 0.0:
		# Sidestepping a wall the straight line ran into; the stuck
		# timer set this up, it expires on its own.
		_detour_timer -= delta
		var ddir := _detour_vec.normalized() if _detour_vec.length() > 0.001 else Vector3.RIGHT
		rotation.y = atan2(-ddir.x, -ddir.z)
		_forward = -transform.basis.z
		return ddir * bot_speed
	rotation.y = atan2(-seek_dir.x, -seek_dir.z)
	_forward = -transform.basis.z
	return seek_dir * bot_speed

## The old fixed patterns, kept for the no-target case only: a bot
## with no player to fight still walks its pattern (and the GUT tests
## that drive a target-less bot still see the old behaviour).
func _pattern_move(delta: float) -> Vector3:
	match pattern:
		BotPattern.WALK, BotPattern.RUN, BotPattern.CROUCH:
			return _forward * bot_speed
		BotPattern.STRAFE:
			# Oscillate left/right while facing forward (strafe 4).
			_strafe_timer += delta
			if _strafe_timer > 2.0:
				_strafe_timer = 0.0
				_strafe_dir *= -1
			return transform.basis.x * (4.0 * _strafe_dir)
	return Vector3.ZERO

## Line of sight, bot eye (1.4 m) to player chest (1.2 m). True when
## the first thing the ray hits is the player — or when it hits
## nothing at all (no collider between the two points). False when a
## wall, the fort, a crate or any other body is in the way. The ray
## is the same one _try_shoot fires, minus the spread.
func _has_los_to_player() -> bool:
	if target_player == null:
		return false
	var from: Vector3 = global_position + Vector3.UP * 1.4
	var aim: Vector3 = target_player.global_position + Vector3.UP * 1.2
	if from.distance_to(aim) > BOT_SHOT_RANGE:
		return false
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	# §6 three-point LOS (head/chest/feet) when the target carries a
	# WorldModel; any visible point counts as seen.
	var target_model := target_player.get_node_or_null("WorldModel") as WorldModel
	if target_model != null:
		var exclude: Array = [get_rid()]
		if target_player is CollisionObject3D:
			exclude.append((target_player as CollisionObject3D).get_rid())
		return bool(target_model.line_of_sight(space, from, exclude)["any"])
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, aim)
	query.exclude = [get_rid()] # the shot starts inside this bot's capsule
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return true
	return hit["collider"] == target_player

## The player's camera (ViewRig/Camera3D, built by main.gd). Null in
## a headless test, where the movement has no view rig — the visibility
## gate then fails open (see _player_can_see_bot).
func _player_camera() -> Camera3D:
	if target_player == null:
		return null
	var rig: Node = target_player.get("view_rig") as Node
	if rig == null:
		return null
	return rig.get_node_or_null("Camera3D") as Camera3D

## Stream E — the mutual-visibility half of the fire gate: is this bot
## on the player's screen right now? True when the bot's chest is
## inside the camera frustum (within 85% of the horizontal half-FOV,
## so it is comfortably in frame, not on the screen edge) and within
## 30 m. The camera's live fov is used, so ADS (narrower fov) narrows
## the gate with it. No camera to check against (headless test) =
## true: fail open, so the old no-camera tests still shoot.
func _player_can_see_bot() -> bool:
	var cam := _player_camera()
	if cam == null:
		return true
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	if aspect <= 0.01:
		aspect = 16.0 / 9.0
	var half_v := deg_to_rad(cam.fov) * 0.5
	var half_h := rad_to_deg(atan(tan(half_v) * aspect))
	half_h = clampf(half_h * VISIBILITY_EDGE_MARGIN, 15.0, 60.0)
	return is_visible_from(cam.global_position, -cam.global_transform.basis.z,
		global_position + Vector3.UP * 1.0, VISIBILITY_RANGE_MAX, half_h)

## Pure frustum check, so the gate is unit-testable without a scene:
## the target is visible when it is within max_dist and inside the
## half_fov_deg cone around cam_fwd. cam_fwd and the direction to the
## target are normalised here, so callers may pass raw vectors.
static func is_visible_from(cam_pos: Vector3, cam_fwd: Vector3, target_pos: Vector3, max_dist: float, half_fov_deg: float) -> bool:
	var to: Vector3 = target_pos - cam_pos
	var dist := to.length()
	if dist > max_dist or dist < 0.001:
		return false
	var angle := rad_to_deg(acos(clampf(cam_fwd.normalized().dot(to / dist), -1.0, 1.0)))
	return angle < half_fov_deg

## One hitscan shot at the player's chest. No target, no combat, a dead
## player or an out-of-range player = no shot. The raycast itself handles
## cover (a wall in the way means the shot stops there), and the tracer
## shows the shot even when it misses.
func _try_shoot() -> void:
	if target_player == null or target_combat == null:
		return
	if target_combat.is_dead:
		return
	# Stream E — mutual-visibility fire gate: a bot never shoots a
	# player who cannot see it. Cheap to expensive (game-ai
	# perception): the view-cone + range check first (pure math, no
	# raycast), the line-of-sight raycast only for survivors. No
	# line of sight (behind cover, around a corner, through the fort)
	# = no shot; outside the player's camera view (behind them, out
	# of frame, past 30 m) = no shot. The BUILD 11 playtest bled the
	# player 100->75 / 100->65 from shooters that were never on
	# screen — this gate is what stops that. It does not make bots
	# weaker: a bot in view still shoots on the same 3-4 s interval
	# for the same 5 damage (gamedev-gameplay-systems Step 5: the
	# balance spec — 5 dmg, 3-4 s — is data, unchanged; the fight is
	# made visible, not easier. The visibility itself is the
	# telegraph: the bot must be on screen, facing the player,
	# before it may shoot).
	if not _player_can_see_bot():
		return
	if not _has_los_to_player():
		return
	# §6: flash/tracer originate from the real muzzle marker on the
	# WorldModel gun; the ray itself starts at the eye so cover
	# between eye and muzzle cannot eat the shot.
	var eye: Vector3 = global_position + Vector3.UP * 1.4
	var from: Vector3 = world_model.muzzle_global_position() if world_model != null else eye
	var aim: Vector3 = target_player.global_position + Vector3.UP * 1.2
	var dir: Vector3 = (aim - eye).normalized()
	if eye.distance_to(aim) > BOT_SHOT_RANGE:
		return
	var spread_rad: float = deg_to_rad(BOT_SHOT_SPREAD_DEG)
	dir = dir.rotated(Vector3.UP, randf_range(-spread_rad, spread_rad))
	dir = dir.rotated(Vector3.RIGHT, randf_range(-spread_rad, spread_rad))
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, eye + dir * BOT_SHOT_RANGE)
	query.collision_mask = ShotPipeline.SHOT_MASK # world + hitboxes (§6)
	query.collide_with_areas = true
	var exclude: Array[RID] = [get_rid()]
	if world_model != null and world_model.hitboxes != null:
		for rid in world_model.hitboxes.rids():
			exclude.append(rid)
	query.exclude = exclude
	var hit: Dictionary = space.intersect_ray(query)
	if tracer_pool != null:
		var tracer_end: Vector3 = eye + dir * BOT_SHOT_RANGE
		if not hit.is_empty():
			tracer_end = hit["position"]
		tracer_pool.fire(from, tracer_end)
	if effects != null:
		effects.muzzle_flash(from, dir)
	AudioManager.play_world_event("gunshot", from)
	if hit.is_empty():
		return
	var collider: Object = hit["collider"]
	var hit_player := collider == target_player
	var headshot := false
	if collider is Hitbox:
		hit_player = (collider as Hitbox).owner_body == target_player
		headshot = (collider as Hitbox).zone == "head"
	if hit_player:
		if match_controller != null and roster_id != "":
			match_controller.record_damage("local", roster_id, BOT_SHOT_DAMAGE, WeaponDefs.WeaponKind.AK)
		target_combat.apply_damage(BOT_SHOT_DAMAGE, headshot, global_position)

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

## One-line engagement readout (gamedev-gameplay-systems Step 2:
## every system prints its state on demand — instrumentation, not
## guesswork). For logcat / TICK diagnostics: which state the bot is
## in, whether it has sight, and how far the player is.
func debug_engagement() -> String:
	var d := -1.0
	if target_player != null:
		d = global_position.distance_to(target_player.global_position)
	return "hp=%.0f engaged=%s seeking=%s los=%s dist=%.1f" % [health, _engaged, _seeking, _los_cached, d]

## Returns true if this damage killed the bot.
func apply_damage(amount: float, _headshot: bool, _from_pos: Vector3) -> bool:
	if match_controller != null and roster_id != "" and match_controller.is_spawn_protected(roster_id):
		return false # a protected spawn takes no damage.
	if health <= 0.0:
		return false
	health -= amount
	health = maxf(health, 0.0) # PROPERTY: health never goes negative.
	# §3 Layer C hit flinch (non-lethal; death plays its own clip).
	if health > 0.0 and character_anim != null and character_anim.has_method("play_flinch"):
		character_anim.play_flinch(clampf(amount / 25.0, 0.3, 1.5))
	if health <= 0.0:
		if world_model != null and world_model.hitboxes != null:
			world_model.hitboxes.set_active(false)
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
	if world_model != null and world_model.hitboxes != null:
		world_model.hitboxes.set_active(true)
	if character_anim != null and character_anim.has_method("play_respawn"):
		character_anim.play_respawn()
	revived.emit(self)

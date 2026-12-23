## BotController — ENGINE-SPEC §7: bots on the SAME InputFrame +
## movement sim + weapon SM + ShotPipeline as players.
##
## A bot IS a PlayerMovement (this class extends it) with a
## PlayerCombat child, an eye rig + non-current camera, and a
## brain. The brain is just another InputFrame producer (like
## TouchUI): every physics tick it enqueues one frame — move
## vector, rate-limited look delta, buttons — and the shared sim
## does the rest. There is no bot damage path, no bot speed, no
## direct velocity write: bot damage is GunData falloff/zone/
## armor through ShotPipeline, bot sprint is the player's 5.5,
## bot reload/swap/ADS/slide/crouch/prone/ladder all ride frame
## buttons. The old Stream E model (fixed 5-damage shots, a
## mutual-visibility fire gate, omniscient seek, velocity set
## directly) is deleted, per spec.
##
## Perception (§7): vision cone 110 deg / 120 m checked every
## 0.1 s, phase-staggered per bot (spawner assigns each slot a
## distinct tick of the 6-tick cycle, so 4 bots never raycast on
## the same physics tick); a target is visible when the §6
## three-point LOS (head/chest/feet) reaches it inside the cone —
## rayed chest-first with early-out (WorldModel.los_any_chest), so
## an open-ground target costs 1 ray, not 3;
## recognition delay 0.3-0.8 s by difficulty, shrinking with
## closeness and target speed (BotDifficulty.recognition_delay).
## Hearing reacts to AudioManager.sound_emitted within the §6
## radii with a direction-estimate error. Memory keeps the
## last-known position 8 s and searches there, then patrols.
## Difficulty is data (bot_difficulty.gd): reaction, aim error,
## burst discipline, cover use, hearing error, fire range.
##
## Facing: look delta rotates the view rig (sim-owned); after
## each tick the rig yaw folds into the body yaw so the model,
## hitboxes and move basis face the aim, camera world yaw
## unchanged. The player keeps rig-yaw (body static) — the fold
## is bot-local, one tick of anim lag, no player behaviour change.
class_name BotController
extends PlayerMovement

enum BotPattern { WALK, STRAFE, RUN, CROUCH }
enum BrainState { PATROL, INVESTIGATE, SEARCH, ENGAGE, COVER }

signal died(bot: BotController)
signal revived(bot: BotController)
## §6 footstep + gait kind (audio radius), forwarded from the
## movement sim's stepped_detail notify with this bot's position,
## the surface its downward foot ray detected, the foot that
## landed, and the contact point (particle spawn).
signal bot_stepped(pos: Vector3, kind: String, surface: String,
		left_foot: bool, contact: Vector3)

# §7 vision constants (spec numbers, same for every tier).
const VIEW_FOV_DEG := 110.0
const VIEW_COS_HALF := 0.5735764363510462 # cos(55 deg): cone test without acos
const VIEW_RANGE_M := 120.0
const PERCEPTION_INTERVAL := 0.1 # s base, staggered across bots; spawner stretches it at high bot counts (perf)
const PERCEPTION_LOS_CAP := 6 # LOS-ray only the nearest 6 opponents (+ the player always): 20-bot FFA would otherwise raycast N^2
const MEMORY_SECS := 8.0
const ENGAGE_RANGE_MIN := 6.0 # strafe band (keep the fight readable)
const ENGAGE_RANGE_MAX := 25.0 # enter strafe band at/below this
const ENGAGE_RANGE_EXIT := 28.0 # leave it only past this (hysteresis)

var roster_id := "":
	set(value):
		roster_id = value
		if combat != null:
			combat.roster_id = value if value != "" else "bot"
var match_controller: MatchController = null:
	set(value):
		match_controller = value
		if combat != null:
			combat.match_controller = value
var effects: EffectsManager = null:
	set(value):
		effects = value
		if combat != null:
			combat.effects = value
var tracer_pool: TracerPool = null:
	set(value):
		tracer_pool = value
		if combat != null:
			combat.tracer_pool = value

## Hardpoint team (1/2; 0 = FFA). Set by BotSpawner from the
## MatchController roster before the bot enters the tree; mirrors
## into combat.team_id so friendly-fire + revive rules agree.
var team_id := 0:
	set(value):
		team_id = value
		if combat != null and value != 0:
			combat.team_id = value
## Hardpoint objective: the active hill + this bot's slot offset
## inside it (so five bots do not stack on one point). Fed by
## main/BotSpawner from MatchController; PATROL becomes
## "go to the hill and hold it", ENGAGE still interrupts.
var objective_active := false
var objective_point := Vector3.ZERO
var objective_offset := Vector3.ZERO

func set_objective(point: Vector3, active: bool, offset: Vector3 = Vector3.ZERO) -> void:
	objective_point = point
	objective_active = active
	objective_offset = offset

var pattern: int = BotPattern.WALK # spawn flavour (anim/legacy)
var yaw_deg := 0.0
var outfit_id := "default"
var combat: PlayerCombat = null
var difficulty: Dictionary = BotDifficulty.tier_data(BotDifficulty.Tier.NORMAL)
var tier: int = BotDifficulty.Tier.NORMAL
var gun_kind: int = WeaponDefs.WeaponKind.AK
var secondary_kind: int = WeaponDefs.WeaponKind.GLOCK
## Patrol waypoints (arena spawns; spawner sets them). Default is
## a ring so a bare test bot still patrols sensibly.
var patrol_points: Array[Vector3] = []
## Aim height above the target's feet (chest default; the brain
## raises it toward the head at close range on HARD).
var aim_height := 1.25

var health: float:
	get:
		return combat.health if combat != null else _health_fallback
	set(value):
		_health_fallback = value
		if combat != null:
			combat.health = value
var _health_fallback := GameConfig.MAX_HEALTH

## Legacy read (drive_bot/tests): the sim's real speed now.
var bot_speed: float:
	get:
		return speed

# Opponents: [{body: Node3D, combat: PlayerCombat, id: String,
#   progress: float, recognized: bool, visible: bool,
#   last_known: Vector3, memory_left: float, dist: float}]
var _opponents: Array = []
var _target: Dictionary = {} # current opponent entry (reference)
var brain_state: int = BrainState.PATROL
var _engaged := false # inside the strafe band (hysteresis state)
var _seeking := false # closing distance (debug/readout compat)
var _los_cached := false # target visible at last perception tick
# Fire-gate chest LOS cache: re-rayed at 20 Hz on this bot's
# perception phase, not every physics tick (was 1 ray x 60 Hz x
# every engaged bot; the 0.1 s perception cache already gates
# entry, so 50 ms of chest staleness cannot open fire through a
# wall the bot never saw past — it only delays/extends a burst
# edge by <=2 ticks).
var _chest_cache_body_id := 0
var _chest_cache_result := false
var _chest_cache_tick := -100
const CHEST_LOS_PERIOD_TICKS := 3 # 60 Hz / 3 = 20 Hz
var _ladder_scan_cooldown := 0.0 # group scans are not per-tick
var _has_last_seen := false
var _last_seen_pos := Vector3.ZERO
var _memory_left := 0.0
var _heard_pos := Vector3.ZERO
var _has_heard := false

var _rng := RandomNumberGenerator.new()
var _frame_tick := 0
var _think_phase := 0 # spawner slot: brain phase within the interval
var _think_cache: InputFrame = null
var _think_tick := 0 # own physics-tick counter (manual stepping safe)
var _think_cache_age := 0 # ticks since the cached frame was thought
var _think_interval := 2
var _last_stance := -1 # stance/hitbox writes only on change (perf)
var _last_hitbox_active := true
var _medic_claim_key := 0 # patient id we claimed (no keys() scan)
var _prev_buttons := 0
var _perception_timer := 0.0
var _perception_phase_ticks := -1 # pinned tick phase (-1 = random)
var _perception_ticks := 0 # perf probe: perception sweeps run
var _perception_interval := PERCEPTION_INTERVAL # spawner-scaled (0.1..0.3)
## Perf probe counter: rays this class fires directly (fallback
## LOS, cover search). WorldModel counts its own LOS rays.
static var perf_ray_count := 0
## B2 perf probes: WorldModel tree lookups (cached after first hit
## per body) and NavigationAgent target_position writes (each one
## queues a path query on NavigationServer3D).
static var perf_model_lookups := 0
static var perf_nav_repaths := 0
var _model_cache: Dictionary = {} # body instance id -> WorldModel
var _los_pick_d: Array[float] = [] # perception scratch (reused, no per-sweep alloc)
var _los_pick_e: Array = []
var _ray_query: PhysicsRayQueryParameters3D = null # reused, no per-ray alloc
var _repath_timer := 0.0
var _nav_last_dest := Vector3.INF
var _nav_force_timer := 0.0
var _nav_agent: NavigationAgent3D = null
var _using_nav := false
var _destination := Vector3.ZERO
var _has_destination := false
var _patrol_index := -1
var _idle_timer := 0.0
var _idle_yaw := 0.0
var _search_timer := 0.0
var _search_yaw := 0.0
var _strafe_dir := 1
var _strafe_timer := 0.0
var _burst_left := 0
var _burst_pause := 0.0
var _shots_at_burst_start := 0
var _aim_yaw_err := 0.0 # radians, resampled per burst
var _aim_pitch_err := 0.0
var _cover_pos := Vector3.ZERO
var _cover_timer := 0.0
var _cover_cooldown := 0.0
var _slide_to_cover_done := false
var _stuck_timer := 0.0
var _stuck_last_pos := Vector3.ZERO
var _detour_timer := 0.0
var _detour_dir := Vector3.ZERO
var _ladder_target: LadderVolume = null
var _hide_frames := 2 # bind pose never on screen (Review F3)
# Maneuver layer (Patrick 2026-12-19): slide/dive/drop-shot/YY
# chains, lean peek, knife, grenade, inspect — all as ordinary
# InputFrame buttons through the shared sim/combat. Chance +
# cooldown levers live in BotDifficulty; EASY rare/telegraphed.
var last_maneuver := ""
var maneuver_counts := {}
var _maneuver_kind := ""
var _maneuver_t := 0.0
var _maneuver_dir := Vector3.ZERO
var _maneuver_yy := false
var _maneuver_bhop := false
var _maneuver_shoot := false # chain type: fire during the chain
var _chain_shots_start := 0
var _maneuver_fired := {} # phase flags already sent this sequence
var _maneuver_cooldown := 2.0 # opening grace: no instant chain on spawn
var _knife_cooldown := 0.0
var _lean_roll := 1.0 # re-rolled per strafe flip
# Scratch frame fields the maneuver tick may override.
var _mv_buttons := 0
var _mv_pressed := 0
var _mv_move_world := Vector3.ZERO
var _mv_move_mag := 0.0
var _mv_desired_pitch := 0.0
var _eye_camera: Camera3D = null

func init_bot(p_pattern: int, pos: Vector3, p_yaw_deg: float,
		p_tier: int = -1, p_gun_kind: int = -1) -> void:
	pattern = p_pattern
	yaw_deg = p_yaw_deg
	if is_inside_tree():
		global_position = pos
	else:
		position = pos
	rotation = Vector3(0.0, deg_to_rad(yaw_deg), 0.0)
	# Pattern is spawn flavour; it only picks defaults when the
	# spawner did not assign tier/gun explicitly.
	if p_tier >= 0:
		tier = p_tier
	else:
		tier = BotDifficulty.Tier.HARD if pattern == BotPattern.RUN \
			else BotDifficulty.Tier.EASY if pattern == BotPattern.CROUCH \
			else BotDifficulty.Tier.NORMAL
	difficulty = BotDifficulty.tier_data(tier)
	if p_gun_kind >= 0:
		gun_kind = p_gun_kind
	elif pattern == BotPattern.STRAFE:
		gun_kind = WeaponDefs.WeaponKind.MP5
	_rng.seed = 12345 + int(pos.x * 131.0) + int(pos.z * 17.0) + pattern * 7919
	_perception_timer = _rng.randf_range(0.0, _perception_interval)
	_perception_phase_ticks = -1 # spawner may pin a tick phase
	_repath_timer = _rng.randf_range(0.0, 0.4)
	_strafe_dir = 1 if _rng.randf() < 0.5 else -1

func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value
	if combat != null:
		combat.shot_seed = seed_value

## Pin this bot's perception sweep to a tick phase of the
## PERCEPTION_INTERVAL cycle (0.1 s = 6 physics ticks at 60 Hz).
## The spawner gives each slot a distinct phase, so the 4 bots'
## LOS raycasts land on 4 different ticks instead of colliding
## whenever their random phases drift together. The timer keeps
## the phase forever (_perceive adds the interval, never resets).
func set_perception_phase(tick_phase: int) -> void:
	_perception_phase_ticks = tick_phase
	_think_phase = tick_phase # brain stagger phase (see _physics_process)
	# Nav repaths stagger on the same phase (0.4 s cycle): 4 bots
	# never ask the nav server for a path on the same tick either.
	_repath_timer = float(posmod(tick_phase, 4)) * 0.1
	var cycle_ticks := maxi(1, int(round(_perception_interval * 60.0)))
	# +1 tick: _perceive fires when the timer reaches <= 0, so
	# phase p must start at (p+1) ticks to fire on tick p+1.
	_perception_timer = float(posmod(tick_phase, cycle_ticks) + 1) / 60.0

## Spawner perf scaling: more bots -> slower sweeps (recognition
## progress is interval/delay, so reaction time is unchanged).
func set_perception_interval(secs: float) -> void:
	_perception_interval = clampf(secs, 0.05, 0.5)

func perception_interval() -> float:
	return _perception_interval

func perception_phase_ticks() -> int:
	return _perception_phase_ticks

func perception_ticks() -> int:
	return _perception_ticks

func set_difficulty(p_tier: int, overrides: Dictionary = {}) -> void:
	tier = p_tier
	difficulty = BotDifficulty.tier_data(p_tier)
	for key in overrides:
		difficulty[key] = overrides[key]

## Equip a gun by kind (data: GunData drives rpm/damage/reload).
func set_gun(kind: int, secondary: int = WeaponDefs.WeaponKind.GLOCK) -> void:
	gun_kind = kind
	secondary_kind = secondary
	if combat != null:
		combat.current_weapon = kind
		combat.previous_weapon = secondary
		combat.ammo_by_weapon.clear()
		combat.reserve_by_weapon.clear()
		combat.fire_mode_by_weapon.clear()
		if kind == WeaponDefs.WeaponKind.KNIFE:
			# Gun Game final rung: no GunData row, melee only.
			combat.ammo_in_mag = 0
			combat.reserve_ammo = 0
			return
		var gun := combat.current_gun()
		combat.ammo_in_mag = gun.mag_size
		combat.reserve_ammo = gun.reserve_cap
		combat.fire_mode = gun.default_fire_mode()
		if world_model != null:
			world_model.set_weapon_id(gun.gun_id)

# --- Opponent wiring -------------------------------------------------

var target_player: Node3D = null:
	set(value):
		target_player = value
		_refresh_player_opponent()
var target_combat: PlayerCombat = null:
	set(value):
		target_combat = value
		_refresh_player_opponent()

func _refresh_player_opponent() -> void:
	# Hardpoint: team-1 bots are the local player's teammates and
	# must never perceive/target them. Everyone else (FFA, team 2)
	# keeps the shipped behaviour.
	if team_id == 1:
		remove_opponent("local")
		return
	if target_player != null:
		add_opponent(target_player, target_combat, "local")

func remove_opponent(opp_id: String) -> void:
	for i in range(_opponents.size() - 1, -1, -1):
		if String(_opponents[i].get("id", "")) == opp_id:
			_opponents.remove_at(i)
	if not _target.is_empty() and String(_target.get("id", "")) == opp_id:
		_target = {}

## Register an opponent body (player movement or another bot).
## Perception/memory are tracked per opponent; the brain fights
## the nearest recognised one.
func add_opponent(body: Node3D, opp_combat: PlayerCombat, opp_id: String) -> void:
	if body == null or body == self:
		return
	for entry in _opponents:
		if entry["body"] == body:
			if opp_combat != null:
				entry["combat"] = opp_combat
			return
	_opponents.append({
		"body": body, "combat": opp_combat, "id": opp_id,
		"progress": 0.0, "recognized": false, "visible": false,
		"last_known": Vector3.ZERO, "memory_left": 0.0, "dist": 9999.0,
	})

func clear_opponents() -> void:
	_opponents.clear()
	_target = {}

func opponent_count() -> int:
	return _opponents.size()

# --- Lifecycle -------------------------------------------------------

func _ready() -> void:
	# Eye rig + camera (the combat's fps_camera; never current).
	if view_rig == null:
		var rig := Node3D.new()
		rig.name = "ViewRig"
		rig.position = Vector3(0.0, GameConfig.STAND_VIEW_HEIGHT, 0.0)
		add_child(rig)
		view_rig = rig
	_eye_camera = view_rig.get_node_or_null("Camera3D") as Camera3D
	if _eye_camera == null:
		_eye_camera = Camera3D.new()
		_eye_camera.name = "Camera3D"
		_eye_camera.fov = GameConfig.DEFAULT_FOV
		_eye_camera.current = false
		view_rig.add_child(_eye_camera)
	# Character rig re-bind (packed template drops plain vars).
	if character_anim == null:
		character_anim = get_node_or_null("CharacterAnimation")
	# Combat: the same weapon SM + pipeline the player runs.
	combat = get_node_or_null("PlayerCombat") as PlayerCombat
	if combat == null:
		combat = PlayerCombat.new()
		combat.name = "PlayerCombat"
		combat.current_weapon = gun_kind
		combat.previous_weapon = secondary_kind
		combat.movement = self
		combat.character_anim = character_anim
		combat.fps_camera = _eye_camera
		combat.is_local_player = false
		combat.respawn_teleport = false
		combat.respawn_delay_secs = 3.0
		combat.roster_id = roster_id if roster_id != "" else "bot"
		combat.match_controller = match_controller
		combat.effects = effects
		combat.tracer_pool = tracer_pool
		add_child(combat)
	combat.health = _health_fallback
	# Phase 4: bots share the health system - downed in a match
	# (player/fellow bot can revive), team 2, medic for the player.
	# Hardpoint overrides both: real team, and CODM MP has no
	# downed/revive — death is death, respawn in 3 s.
	combat.team_id = team_id if team_id != 0 else 2
	combat.is_bot_medic = team_id == 0
	combat.can_be_downed = team_id == 0
	combat.died.connect(_on_combat_died)
	combat.respawned.connect(_on_combat_respawned)
	combat.damage_taken.connect(_on_damage_taken)
	combat.damage_dealt.connect(_on_damage_dealt)
	combat.kill_attributed.connect(_on_kill_attributed)
	# §6 WorldModel over the rig (slots, hitboxes, LOD).
	if character_anim != null and get_node_or_null("WorldModel") == null:
		world_model = WorldModel.new()
		world_model.name = "WorldModel"
		add_child(world_model)
		world_model.setup(character_anim as CharacterAnimation, self, self, false)
		world_model.apply_outfit_by_id(outfit_id)
		world_model.set_weapon_id(combat.current_gun().gun_id)
		combat.world_model = world_model
		var muzzle := world_model.muzzle_marker()
		if muzzle != null:
			combat.muzzle = muzzle
	_nav_agent = NavigationAgent3D.new()
	_nav_agent.path_desired_distance = 0.5
	_nav_agent.target_desired_distance = 1.0
	_nav_agent.avoidance_enabled = false
	add_child(_nav_agent)
	# Footsteps: the shared sim notify -> world sound (other bots
	# hear it) + bot_stepped for main's positional audio/particles.
	# stepped_detail carries the raycast surface; the old stepped
	# hook dropped it, so enemy steps always sounded concrete.
	stepped_detail.connect(_on_stepped)
	# Hearing (§7): the §6 sound-event seam.
	if not AudioManager.sound_emitted.is_connected(_on_sound_emitted):
		AudioManager.sound_emitted.connect(_on_sound_emitted)
	if patrol_points.is_empty():
		for i in range(8):
			var a := TAU * float(i) / 8.0
			patrol_points.append(Vector3(cos(a) * 18.0, 0.0, sin(a) * 18.0))
	super._ready()

func _on_stepped(_kind: String, surface: String, left_foot: bool) -> void:
	var kind := TryHardsAudioManager.footstep_kind(state, speed)
	var contact := last_step_position if last_step_hit else global_position
	bot_stepped.emit(global_position, kind, surface, left_foot, contact)
	AudioManager.emit_sound_event(kind, global_position)

func _on_combat_died() -> void:
	# Nearby listeners hear the body fall (22 m radius, positional).
	AudioManager.play_world_event("death_body_fall", global_position)
	if world_model != null and world_model.hitboxes != null:
		world_model.hitboxes.set_active(false)
	_burst_left = 0
	died.emit(self)

func _on_combat_respawned() -> void:
	if world_model != null and world_model.hitboxes != null:
		world_model.hitboxes.set_active(true)
	# Fresh life, fresh mind: no memory of the last fight.
	for entry in _opponents:
		entry["progress"] = 0.0
		entry["recognized"] = false
		entry["visible"] = false
		entry["memory_left"] = 0.0
	_target = {}
	_has_last_seen = false
	_has_heard = false
	_engaged = false
	brain_state = BrainState.PATROL
	_maneuver_kind = ""
	_maneuver_cooldown = 2.0
	_knife_cooldown = 0.0
	revived.emit(self)

func _on_damage_taken(_amount: float, from_pos: Vector3) -> void:
	# Shot from somewhere unseen: investigate the shooter's
	# position (direction is known, exact spot is not — the same
	# estimate error as hearing applies).
	if combat.is_dead or _los_cached:
		return
	_investigate(from_pos, float(difficulty["hearing_error_deg"]) * 0.5)

func _on_damage_dealt(victim_id: String, damage: float, _zone: String, _killed: bool) -> void:
	if match_controller != null and roster_id != "" and victim_id != "":
		match_controller.record_damage(victim_id, roster_id, damage, combat.current_weapon)

func _on_kill_attributed(victim_id: String, weapon_kind: int) -> void:
	if match_controller != null and roster_id != "" and victim_id != "":
		match_controller.record_kill(roster_id, victim_id, weapon_kind)

func set_outfit(p_outfit_id: String) -> void:
	outfit_id = p_outfit_id
	if world_model != null:
		world_model.apply_outfit_by_id(p_outfit_id)

## Damage interface (hitboxes/grenade/player combat call this).
## Delegates to the shared combat: spawn protection, health,
## death, respawn are the player's rules exactly.
func apply_damage(amount: float, headshot: bool, from_pos: Vector3 = Vector3.ZERO, weapon_kind: int = -1) -> bool:
	if combat == null:
		_health_fallback = maxf(0.0, _health_fallback - amount)
		return _health_fallback <= 0.0
	return combat.apply_damage(amount, headshot, from_pos, weapon_kind)

func make_snapshot(time: float) -> PlayerSnapshot:
	if combat != null:
		var snap := combat.make_snapshot(time)
		snap.outfit_id = outfit_id
		return snap
	var snap := PlayerSnapshot.new()
	snap.time = time
	snap.position = global_position
	snap.yaw = rotation.y
	snap.alive = health > 0.0
	snap.outfit_id = outfit_id
	return snap

func debug_engagement() -> String:
	var d := -1.0
	if not _target.is_empty() and is_instance_valid(_target["body"]):
		d = global_position.distance_to((_target["body"] as Node3D).global_position)
	return "hp=%.0f state=%d engaged=%s seeking=%s los=%s dist=%.1f" % [
		health, brain_state, _engaged, _seeking, _los_cached, d]

# --- Hearing (§7) ----------------------------------------------------

func _on_sound_emitted(kind: String, pos: Vector3, radius_m: float) -> void:
	if combat == null or combat.is_dead:
		return
	var dist := global_position.distance_to(pos)
	if dist > radius_m or dist < 2.0:
		return # out of earshot, or our own sound
	if _los_cached and brain_state == BrainState.ENGAGE:
		return # already fighting someone we can see
	_investigate(pos, float(difficulty["hearing_error_deg"]))

## Investigate a heard/shot-from position with direction error:
## the estimate rotates the true direction by a gaussian error
## and jitters the distance, so the bot searches near the sound,
## not on top of the shooter.
func _investigate(true_pos: Vector3, error_deg: float) -> void:
	var to := true_pos - global_position
	to.y = 0.0
	if to.length() < 0.5:
		return
	var err := deg_to_rad(_rng.randfn(0.0, error_deg))
	var estimate := global_position + to.rotated(Vector3.UP, err) \
		* _rng.randf_range(0.85, 1.1)
	estimate.y = true_pos.y
	_heard_pos = estimate
	_has_heard = true
	_last_seen_pos = estimate
	_has_last_seen = true
	_memory_left = MEMORY_SECS
	if brain_state == BrainState.PATROL or brain_state == BrainState.SEARCH:
		brain_state = BrainState.INVESTIGATE

# --- Perception (§7) -------------------------------------------------

func eye_position() -> Vector3:
	return _eye_camera.global_position if _eye_camera != null \
		else global_position + Vector3.UP * GameConfig.STAND_VIEW_HEIGHT

func aim_yaw() -> float:
	return rotation.y + (view_rig.rotation.y if view_rig != null else 0.0)

func _perceive(delta: float) -> void:
	_perception_timer -= delta
	if _perception_timer > 0.0:
		return
	# Flashed (Phase 6): blind - no new recognition, sight memory
	# decays, brain falls back to last-known investigation.
	if combat != null and combat.is_flashed():
		_perception_timer = _perception_interval
		for entry in _opponents:
			entry["visible"] = false
			entry["chest_visible"] = false
			entry["progress"] = maxf(0.0,
				float(entry["progress"]) - _perception_interval)
		_los_cached = false
		return
	# Add, never reset: the pinned phase survives float drift and
	# a long frame cannot re-align two bots onto the same tick.
	_perception_timer += _perception_interval
	if _perception_timer <= 0.0:
		_perception_timer = _perception_interval
	_perception_ticks += 1
	var eye := eye_position()
	var fwd := -Basis(Vector3.UP, aim_yaw()).z
	var space := get_world_3d().direct_space_state
	# Perf cap (20-bot FFA): distance is cheap, LOS rays are not.
	# Only the nearest PERCEPTION_LOS_CAP opponents (plus the
	# player, always) get raycast this sweep; farther opponents
	# read not-visible and their recognition decays as usual.
	# Partial selection into reused scratch: nearest CAP by insertion
	# (was a fresh ranked array + sub-arrays + sort_custom lambda +
	# los_ids Dictionary allocated on every sweep of every bot).
	var capped := _opponents.size() > PERCEPTION_LOS_CAP
	if capped:
		_los_pick_d.clear()
		_los_pick_e.clear()
		for e in _opponents:
			e["los_pick"] = String(e["id"]) == "local" # player always rayed
			var b := e["body"] as Node3D
			if b == null or not is_instance_valid(b):
				continue
			var d2 := eye.distance_squared_to(b.global_position)
			var at := _los_pick_d.size()
			while at > 0 and _los_pick_d[at - 1] > d2:
				at -= 1
			if at < PERCEPTION_LOS_CAP:
				_los_pick_d.insert(at, d2)
				_los_pick_e.insert(at, e)
				if _los_pick_d.size() > PERCEPTION_LOS_CAP:
					_los_pick_d.resize(PERCEPTION_LOS_CAP)
					_los_pick_e.resize(PERCEPTION_LOS_CAP)
		for e in _los_pick_e:
			e["los_pick"] = true
	for entry in _opponents:
		var body := entry["body"] as Node3D
		if body == null or not is_instance_valid(body):
			entry["visible"] = false
			continue
		var opp_combat := entry["combat"] as PlayerCombat
		if opp_combat != null and (opp_combat.is_dead or opp_combat.is_downed):
			entry["visible"] = false
			entry["recognized"] = false
			entry["progress"] = 0.0
			continue
		var to_body := body.global_position + Vector3.UP * 1.2 - eye
		var dist := to_body.length()
		entry["dist"] = dist
		var visible := false
		entry["chest_visible"] = false
		if dist <= VIEW_RANGE_M and dist > 0.01 and (not capped or bool(entry.get("los_pick", false))):
			# Cone via dot threshold: identical to angle <= 55 deg for a
			# unit fwd, without acos/rad_to_deg per opponent per sweep.
			if fwd.dot(to_body / dist) >= VIEW_COS_HALF:
				var los := _los_to(body, eye, space)
				visible = bool(los["any"])
				entry["chest_visible"] = bool(los["chest"])
				# Smoke blocks perception (Phase 6).
				if visible and EffectsManager.smoke_blocks_segment(
						eye, body.global_position + Vector3.UP * 1.2):
					visible = false
					entry["chest_visible"] = false
		entry["visible"] = visible
		if visible:
			var target_speed := 0.0
			if body is CharacterBody3D:
				var v := (body as CharacterBody3D).velocity
				target_speed = Vector2(v.x, v.z).length()
			var delay: float = BotDifficulty.recognition_delay(
				float(difficulty["reaction_secs"]), dist, target_speed)
			entry["progress"] = minf(1.0,
				float(entry["progress"]) + _perception_interval / delay)
			if float(entry["progress"]) >= 1.0:
				entry["recognized"] = true
			if bool(entry["recognized"]):
				entry["last_known"] = body.global_position
				entry["memory_left"] = MEMORY_SECS
		else:
			# Recognition decays when the target breaks sight;
			# memory (last-known) runs its own 8 s clock below.
			entry["progress"] = maxf(0.0, float(entry["progress"]) - _perception_interval * 0.5)
			if float(entry["progress"]) <= 0.0 and float(entry["memory_left"]) <= 0.0:
				entry["recognized"] = false
	# Pick the target: nearest recognised; else nearest remembered.
	var best: Dictionary = {}
	var best_dist := INF
	for entry in _opponents:
		if bool(entry["recognized"]) and float(entry["dist"]) < best_dist:
			best = entry
			best_dist = float(entry["dist"])
	# Target stickiness: keep the current target while recognised
	# and not much farther than the nearest — switching mid-burst
	# throws aim across the arena.
	if not _target.is_empty() and bool(_target.get("recognized", false)) \
			and float(_target["dist"]) <= best_dist * 1.3:
		best = _target
	_target = best
	_los_cached = not _target.is_empty() and bool(_target["visible"])
	if not _target.is_empty() and _los_cached:
		_last_seen_pos = (_target["body"] as Node3D).global_position
		_has_last_seen = true
		_memory_left = MEMORY_SECS

## {any, chest}: any-point visibility is perception (spec §7);
## chest visibility is the fire gate — seeing feet around a
## corner does not make chest shots land.
## Cached WorldModel lookup (B2): perception + chest gate called
## get_node_or_null("WorldModel") per opponent per sweep. Cache the
## first non-null hit per body; a body whose model is added later
## still resolves (null is never cached), a freed model re-resolves.
func _model_for(body: Node3D) -> WorldModel:
	var id := body.get_instance_id()
	var cached = _model_cache.get(id)
	if cached != null and is_instance_valid(cached):
		return cached as WorldModel
	perf_model_lookups += 1
	var model := body.get_node_or_null("WorldModel") as WorldModel
	if model != null:
		_model_cache[id] = model
	return model

func _los_to(body: Node3D, eye: Vector3, space: PhysicsDirectSpaceState3D) -> Dictionary:
	# §6 three-point LOS when the target carries a WorldModel,
	# rayed chest-first with early-out (1 ray in the open).
	var model := _model_for(body)
	if model != null:
		var exclude: Array = [get_rid()]
		if body is CollisionObject3D:
			exclude.append((body as CollisionObject3D).get_rid())
		return model.los_any_chest(space, eye, exclude)
	var aim := body.global_position + Vector3.UP * 1.2
	# B2: one reused query object per bot, mutated per ray.
	if _ray_query == null:
		_ray_query = PhysicsRayQueryParameters3D.create(eye, aim)
	var query := _ray_query
	query.from = eye
	query.to = aim
	query.collision_mask = 1 # world only; capsules don't block sight
	var exclude: Array[RID] = [get_rid()]
	if body is CollisionObject3D:
		exclude.append((body as CollisionObject3D).get_rid())
	query.exclude = exclude
	perf_ray_count += 1
	var hit := space.intersect_ray(query)
	var chest := hit.is_empty() \
		or eye.distance_to(hit["position"]) >= eye.distance_to(aim) - 0.3
	return {"any": chest, "chest": chest}

## Chest ray for the fire gate, cached at 20 Hz staggered by
## perception phase (see _chest_cache_*). A new target body always
## re-rays immediately; the first call always rays.
func _chest_now(body: Node3D) -> bool:
	var body_id := body.get_instance_id()
	var phase := maxi(0, _perception_phase_ticks)
	if body_id == _chest_cache_body_id \
			and _frame_tick - _chest_cache_tick < CHEST_LOS_PERIOD_TICKS \
			and (_frame_tick + phase) % CHEST_LOS_PERIOD_TICKS != 0:
		return _chest_cache_result
	var result := _chest_ray(body)
	_chest_cache_body_id = body_id
	_chest_cache_result = result
	_chest_cache_tick = _frame_tick
	return result

func _chest_ray(body: Node3D) -> bool:
	var space := get_world_3d().direct_space_state
	var eye := eye_position()
	if EffectsManager.smoke_blocks_segment(eye,
			body.global_position + Vector3.UP * 1.2):
		return false # smoke blocks the fire gate too (Phase 6)
	var model := _model_for(body)
	if model != null:
		var exclude: Array = [get_rid()]
		if body is CollisionObject3D:
			exclude.append((body as CollisionObject3D).get_rid())
		return model.chest_visible(space, eye, exclude)
	return bool(_los_to(body, eye, space)["chest"])

## Pure cone check (unit-testable without a scene).
static func is_visible_from(cam_pos: Vector3, cam_fwd: Vector3,
		target_pos: Vector3, max_dist: float, half_fov_deg: float) -> bool:
	var to: Vector3 = target_pos - cam_pos
	var dist := to.length()
	if dist > max_dist or dist < 0.001:
		return false
	var angle := rad_to_deg(acos(clampf(
		cam_fwd.normalized().dot(to / dist), -1.0, 1.0)))
	return angle < half_fov_deg

# --- Brain tick ------------------------------------------------------

## Brain rate by lobby size (perf-cpu-dec23): 30 Hz ALWAYS (was
## 60 Hz at <=6 bots — the default 4-bot match paid full brain
## rate per bot per physics tick, x3 catch-up steps at low FPS),
## 20 Hz above 12 bots. Movement/combat still tick 60 Hz; only
## decisions (perception/nav/aim/fire gating) run at brain rate,
## look delta split across the interval, edges fire once.
static func think_interval_for(bot_count: int) -> int:
	return 3 if bot_count > 12 else 2

func think_interval() -> int:
	return _think_interval

func _physics_process(delta: float) -> void:
	if combat == null:
		super._physics_process(delta)
		return
	if combat.is_dead:
		velocity = Vector3.ZERO
		return
	_think_interval = think_interval_for(WorldModel.bot_count)
	_think_tick += 1
	# Phase-locked to the spawner slot: bots spawned 0.2 s (12
	# ticks) apart used to land on the SAME think tick (the old
	# _think_left reset on first think erased the phase), so the
	# whole lobby thought in one spike. Slot phase spreads them.
	var due := _think_cache == null \
		or (_think_tick + _think_phase) % _think_interval == 0
	var frame: InputFrame
	if due:
		frame = _think(delta * float(_think_interval))
		_think_cache = frame
		_think_cache_age = 0
		frame = InputFrame.new(frame.tick, frame.move,
			frame.look_delta / float(_think_interval),
			frame.buttons, frame.pressed, frame.released)
	else:
		_think_cache_age += 1
		frame = InputFrame.new(_think_cache.tick + _think_cache_age,
			_think_cache.move, _think_cache.look_delta / float(_think_interval),
			_think_cache.buttons, 0, 0)
	enqueue_input(frame)
	super._physics_process(delta)
	# Fold rig yaw into body yaw (see header): model/hitboxes/
	# move basis face the aim; camera world yaw unchanged.
	if view_rig != null and absf(view_rig.rotation.y) > 0.00001:
		rotation.y += view_rig.rotation.y
		view_rig.rotation.y = 0.0
	# Combat consumes the same frame (deduped by consumed count,
	# so the child's own _physics_process later this tick no-ops;
	# manual test stepping still fires through the pipeline).
	combat._physics_process(delta)
	# WorldModel stance/hitboxes follow the sim state. (Anim is
	# driven by the movement sim itself — drive(), not snapshot.)
	if world_model != null:
		var stance := _stance_for_state()
		if stance != _last_stance:
			_last_stance = stance
			world_model.set_stance(stance)
		var hitbox_active := not combat.is_dead
		if world_model.hitboxes != null and hitbox_active != _last_hitbox_active:
			_last_hitbox_active = hitbox_active
			world_model.hitboxes.set_active(hitbox_active)

func _process(delta: float) -> void:
	if _hide_frames > 0:
		_hide_frames -= 1
		if _hide_frames == 0:
			visible = true
			set_process(false) # spawn-hide done: no per-frame callback for life

func _stance_for_state() -> int:
	match state:
		State.CROUCH_IDLE, State.CROUCH_WALK:
			return PlayerSnapshot.Stance.CROUCH
		State.SLIDE:
			return PlayerSnapshot.Stance.SLIDE
		State.PRONE, State.DOWNED, State.DEAD:
			return PlayerSnapshot.Stance.PRONE
		_:
			return PlayerSnapshot.Stance.STAND

static var _medic_claim: Dictionary = {} # target instance id -> bot roster id

## Phase 4 health brain: downed crawl toward help, medic revive
## (one claimed bot per downed combatant, fellow bot or the local
## player), plate up when safe. Returns a frame when health owns
## this tick, else null for the normal brain.
func _health_think(delta: float) -> InputFrame:
	if combat.is_downed:
		# Crawl toward the nearest opponent body (help is that way).
		var dest := global_position
		var best_d := INF
		for entry in _opponents:
			var body := entry["body"] as Node3D
			if body != null and is_instance_valid(body):
				var d := global_position.distance_to(body.global_position)
				if d < best_d:
					best_d = d
					dest = body.global_position
		return _frame_toward(dest, 0.8, 0, delta)
	# Medic: nearest downed eligible combatant within 30 m.
	var patient: PlayerCombat = null
	var patient_d := 30.0
	for entry in _opponents:
		var oc := entry["combat"] as PlayerCombat
		if oc != null and combat.revive_eligible(oc):
			var d := global_position.distance_to(oc.global_position)
			if d < patient_d:
				patient_d = d
				patient = oc
	if patient != null:
		var key := patient.get_instance_id()
		var claim: String = String(_medic_claim.get(key, ""))
		if claim == "" or claim == roster_id:
			_medic_claim[key] = roster_id
			_medic_claim_key = key
			if patient_d <= 2.2:
				return _frame_toward(patient.global_position, 0.0,
					InputFrame.Btn.USE, delta)
			return _frame_toward(patient.global_position, 1.0,
				InputFrame.Btn.SPRINT if patient_d > 12.0 else 0, delta)
	else:
		# Release the claim we hold (tracked key: keys() allocated
		# + scanned the shared table on every think of every bot).
		if _medic_claim_key != 0:
			if String(_medic_claim.get(_medic_claim_key, "")) == roster_id:
				_medic_claim.erase(_medic_claim_key)
			_medic_claim_key = 0
	# Plate up when armour is broken and nobody is shooting at us.
	if combat.plates_enabled() and combat.armor < PlayerCombat.PLATE_ARMOR \
			and combat.plates_carried > 0 and not _los_cached:
		combat.use_plate()
	return null

## Frame moving/looking toward a world point (health brain).
func _frame_toward(dest: Vector3, mag: float, buttons: int, delta: float) -> InputFrame:
	var to := dest - global_position
	to.y = 0.0
	var move := Vector2.ZERO
	if mag > 0.0 and to.length() > 0.3:
		var local := Basis(Vector3.UP, -aim_yaw()) * to.normalized()
		move = Vector2(local.x, -local.z) * mag
	var turn := deg_to_rad(float(difficulty["turn_rate_deg"])) * delta
	var yaw_err := wrapf(_yaw_to(dest) - aim_yaw(), -PI, PI)
	return _make_frame(move, Vector2(-clampf(yaw_err, -turn, turn), 0.0), buttons, 0)

## Decide this tick's frame. Reads only perception-cached facts
## and sim state; writes only the returned InputFrame.
func _think(delta: float) -> InputFrame:
	_frame_tick += 1
	var buttons := 0
	var pressed_extra := 0
	var move_world := Vector3.ZERO # desired world direction
	var move_mag := 0.0
	var desired_yaw := aim_yaw()
	var desired_pitch := view_rig.rotation.x if view_rig != null else 0.0
	_seeking = false
	if combat.is_dead:
		return _make_frame(Vector2.ZERO, Vector2.ZERO, 0, 0)
	var health_frame := _health_think(delta)
	if health_frame != null:
		return health_frame
	_perceive(delta)
	_tick_memory(delta)
	_cover_cooldown = maxf(0.0, _cover_cooldown - delta)
	_burst_pause = maxf(0.0, _burst_pause - delta)
	_maneuver_cooldown = maxf(0.0, _maneuver_cooldown - delta)
	_knife_cooldown = maxf(0.0, _knife_cooldown - delta)

	var target_body: Node3D = null
	var target_dist := INF
	if not _target.is_empty():
		target_body = _target["body"] as Node3D
		target_dist = global_position.distance_to(target_body.global_position)

	# Cover decision (difficulty lever): reload under cover, and
	# on HARD also break off when low. Never while already there.
	var cover_use := int(difficulty["cover_use"])
	var wants_cover := false
	if cover_use > 0 and _cover_cooldown <= 0.0 and brain_state != BrainState.COVER:
		var gun := combat.current_gun()
		if combat.ammo_in_mag <= maxi(2, gun.mag_size / 4) and not _target.is_empty():
			wants_cover = true
		elif cover_use >= 2 and health < 35.0 and not _target.is_empty():
			wants_cover = true
	if wants_cover and target_body != null:
		if _find_cover(target_body.global_position + Vector3.UP * 1.4):
			brain_state = BrainState.COVER
			_cover_timer = 0.0
			_slide_to_cover_done = false
			_burst_left = 0
		else:
			# No cover found: back off instead of re-running the
			# ring search (up to 48 rays) every physics tick until
			# the reload/low-health condition clears.
			_cover_cooldown = 0.5

	match brain_state:
		BrainState.COVER:
			var threat := _last_seen_pos
			if target_body != null:
				threat = target_body.global_position
			desired_yaw = _yaw_to(threat)
			var to_cover := _cover_pos - global_position
			to_cover.y = 0.0
			# Reload on the way in too — the sim allows it, and
			# waiting for a perfect arrival wastes the cover.
			if combat.ammo_in_mag < combat.current_gun().mag_size \
					and combat.weapon_state != PlayerCombat.WeaponState.RELOADING \
					and to_cover.length() <= 3.0:
				pressed_extra |= InputFrame.Btn.RELOAD
			if to_cover.length() > 1.2:
				move_world = _steer_to(_cover_pos, delta)
				move_mag = 1.0
				# Slide into cover when sprinting and close (HARD).
				if cover_use >= 2 and not _slide_to_cover_done \
						and speed > GameConfig.SLIDE_MIN_SPEED \
						and to_cover.length() < 7.0:
					pressed_extra |= InputFrame.Btn.SLIDE
					_slide_to_cover_done = true
			else:
				# At cover: crouch, reload, wait it out.
				buttons |= InputFrame.Btn.CROUCH
				_cover_timer += delta
				if combat.ammo_in_mag < combat.current_gun().mag_size \
						and combat.weapon_state != PlayerCombat.WeaponState.RELOADING:
					pressed_extra |= InputFrame.Btn.RELOAD
				var done := combat.weapon_state != PlayerCombat.WeaponState.RELOADING \
					and combat.ammo_in_mag > combat.current_gun().mag_size / 2
				if done and _cover_timer > 0.6:
					brain_state = BrainState.ENGAGE if not _target.is_empty() \
						else BrainState.INVESTIGATE
					_cover_cooldown = 6.0
				elif _cover_timer > 5.0:
					brain_state = BrainState.PATROL
					_cover_cooldown = 6.0
		BrainState.ENGAGE:
			pass # handled below with the target logic
		_:
			pass

	if brain_state != BrainState.COVER:
		if target_body != null and _los_cached:
			brain_state = BrainState.ENGAGE
		elif target_body != null and _has_last_seen:
			brain_state = BrainState.INVESTIGATE
		elif brain_state == BrainState.ENGAGE:
			brain_state = BrainState.INVESTIGATE if _has_last_seen else BrainState.PATROL

	if brain_state == BrainState.ENGAGE and target_body != null:
		# Aim at the target (lead + per-burst aim error).
		var aim_point := _aim_point(target_body, target_dist)
		desired_yaw = _yaw_to(aim_point) + _aim_yaw_err
		desired_pitch = _pitch_to(aim_point) + _aim_pitch_err
		# Strafe band with hysteresis.
		if _engaged and target_dist > ENGAGE_RANGE_EXIT:
			_engaged = false
		elif not _engaged and target_dist <= ENGAGE_RANGE_MAX:
			_engaged = true
		_strafe_timer += delta
		if _strafe_timer > _rng.randf_range(1.2, 2.2):
			_strafe_timer = 0.0
			_strafe_dir *= -1
			_lean_roll = _rng.randf()
		var to_target := target_body.global_position - global_position
		to_target.y = 0.0
		var dir := to_target.normalized() if to_target.length() > 0.01 else -transform.basis.z
		var side := Vector3(-dir.z, 0.0, dir.x) * float(_strafe_dir)
		# Hardpoint priority: off the hill with the fight still far
		# away, the hill wins the feet (aim/fire below still track
		# the target). Without this, bots duel at spawn lanes and
		# the hill sits empty — verified in capture.
		var hill_dest := objective_point + objective_offset
		var off_hill := objective_active and Vector2(
			hill_dest.x - global_position.x,
			hill_dest.z - global_position.z).length() > 3.5
		if off_hill and target_dist > 16.0:
			_seeking = true
			move_world = _steer_to(hill_dest, delta)
			move_mag = 1.0
			buttons |= InputFrame.Btn.SPRINT
		elif not bool(_target.get("chest_visible", false)):
			# Only a limb/head showing around cover: close in for
			# a chest angle instead of strafing and wasting bursts.
			_seeking = true
			move_world = _steer_to(target_body.global_position, delta)
			move_mag = float(difficulty.get("seek_mag", 1.0))
		elif _engaged:
			move_world = side
			move_mag = float(difficulty.get("strafe_mag", 0.65))
			if target_dist < ENGAGE_RANGE_MIN:
				move_world = (side - dir).normalized()
			elif target_dist > ENGAGE_RANGE_MAX - 2.0:
				move_world = (side + dir * 0.6).normalized()
			# Crouch at long band range on NORMAL+ (smaller target,
			# tighter spread) — held crouch, never a tap.
			if target_dist > 20.0 and int(difficulty["cover_use"]) > 0:
				buttons |= InputFrame.Btn.CROUCH
				move_mag = minf(move_mag, 0.6)
		else:
			_seeking = true
			move_world = _steer_to(target_body.global_position, delta)
			move_mag = float(difficulty.get("seek_mag", 1.0))
			if target_dist > 30.0 and move_mag >= 0.85:
				buttons |= InputFrame.Btn.SPRINT # tac sprint to close (HARD only)
		# Burst discipline through the FIRE button.
		# No firing while sprint-seeking from far: movement spread
		# makes it noise and the gun is lowered anyway.
		var fire := 0
		# Fresh chest-LOS ray before firing: the 0.1 s perception
		# cache is stale by burst time and targets strafe behind
		# cover — ONE ray per tick while engaged (single chest ray,
		# and only when in fire range at all: a far seeker paid the
		# old three-point LOS every tick for a gate it never used).
		var chest_now := (_engaged or target_dist <= 30.0) \
			and bool(_target.get("chest_visible", false)) \
			and _chest_now(target_body)
		if chest_now:
			fire = _fire_buttons(target_dist, desired_yaw, desired_pitch, delta)
		buttons |= fire
		# Plant to shoot: the shared spread model adds a 4.25 deg
		# movement penalty (same for the player), so a strafing
		# burst hits nothing. Strafe between bursts, plant + ADS
		# during them — the trade a human makes.
		if _engaged and (fire != 0 or _burst_left > 0):
			move_mag = minf(move_mag, 0.12)
			if target_dist > 8.0:
				buttons |= InputFrame.Btn.ADS
		elif _engaged and _burst_pause <= 0.0 and speed > 0.8 \
				and target_dist <= float(difficulty["fire_range_m"]):
			# Counter-strafe brake: kill lateral velocity before
			# the burst so the shared movement-spread penalty
			# does not throw the burst wide.
			var vel := Vector3(velocity.x, 0.0, velocity.z)
			if vel.length() > 0.1:
				move_world = -vel.normalized()
				move_mag = 1.0
			if target_dist > 8.0:
				buttons |= InputFrame.Btn.ADS
		elif target_dist > 16.0 and _engaged:
			buttons |= InputFrame.Btn.ADS
		# Reload in the pause when the mag runs low; swap if dry.
		if combat.ammo_in_mag == 0 and combat.reserve_ammo == 0:
			pressed_extra |= InputFrame.Btn.SWAP
		elif combat.ammo_in_mag <= 3 and _burst_left == 0 \
				and combat.weapon_state != PlayerCombat.WeaponState.RELOADING:
			pressed_extra |= InputFrame.Btn.RELOAD
	elif brain_state == BrainState.INVESTIGATE:
		# Hardpoint: a stale investigate never outranks the hill.
		var dest := (objective_point + objective_offset) if objective_active else _last_seen_pos
		desired_yaw = _yaw_to(dest)
		var flat := Vector2(dest.x - global_position.x, dest.z - global_position.z)
		if flat.length() > 1.5:
			_seeking = true
			move_world = _steer_to(dest, delta)
			move_mag = float(difficulty.get("seek_mag", 1.0))
			if flat.length() > 25.0 and move_mag >= 0.85:
				buttons |= InputFrame.Btn.SPRINT
		else:
			# Arrived: search — look around the last-known spot.
			brain_state = BrainState.SEARCH
			_search_timer = 0.0
			_search_yaw = aim_yaw()
	elif brain_state == BrainState.SEARCH:
		_search_timer += delta
		desired_yaw = _search_yaw + sin(_search_timer * 1.4) * 1.2
		if objective_active and _search_timer > 0.8:
			# The hill outranks searching a stale last-known spot.
			brain_state = BrainState.PATROL
			_has_last_seen = false
			_has_heard = false
		elif _search_timer > 2.5:
			brain_state = BrainState.PATROL
			_has_last_seen = false
			_has_heard = false
	elif brain_state == BrainState.PATROL and objective_active:
		# Hardpoint: run the hill, then hold the slot and scan.
		# Sprint the approach (move_mag 1.0 + SPRINT past 8 m);
		# inside the slot, plant and sweep for the push.
		var dest := objective_point + objective_offset
		var flat := Vector2(dest.x - global_position.x, dest.z - global_position.z)
		if flat.length() > 1.2:
			_seeking = true
			move_world = _steer_to(dest, delta)
			move_mag = 1.0
			if flat.length() > 8.0:
				buttons |= InputFrame.Btn.SPRINT
			desired_yaw = _yaw_to(dest)
		else:
			desired_yaw = _idle_yaw + sin(float(_frame_tick) / 40.0 + float(_patrol_index)) * 0.9
			if int(difficulty.get("cover_use", 0)) > 0:
				buttons |= InputFrame.Btn.CROUCH
	elif brain_state == BrainState.PATROL:
		if _idle_timer > 0.0:
			_idle_timer -= delta
			desired_yaw = _idle_yaw + sin(float(_frame_tick) / 55.0 + float(_patrol_index)) * 0.4
		else:
			if not _has_destination or _flat_dist(_destination) < 1.5:
				_pick_patrol_point()
				if _flat_dist(_destination) < 1.5:
					_idle_timer = _rng.randf_range(1.0, 2.0)
					_idle_yaw = aim_yaw()
			if _has_destination and _flat_dist(_destination) >= 1.5:
				move_world = _steer_to(_destination, delta)
				move_mag = float(difficulty.get("patrol_mag", 0.75)) # walk
				desired_yaw = _yaw_to(_destination)

	# Suspicious: a visible but not-yet-recognised opponent stops
	# the bot and draws its aim (recognition is building). Without
	# this a patrolling bot walks through the player it is about
	# to recognise.
	if _target.is_empty() and brain_state != BrainState.COVER:
		for entry in _opponents:
			if bool(entry["visible"]) and is_instance_valid(entry["body"]):
				desired_yaw = _yaw_to((entry["body"] as Node3D).global_position)
				move_world = Vector3.ZERO
				move_mag = 0.0
				break

	# --- Maneuver layer: decide, then execute the sequence ---
	_mv_buttons = buttons
	_mv_pressed = pressed_extra
	_mv_move_world = move_world
	_mv_move_mag = move_mag
	_mv_desired_pitch = desired_pitch
	_maneuver_decide(target_body, target_dist)
	_maneuver_tick(delta, target_body, target_dist)
	buttons = _mv_buttons
	pressed_extra = _mv_pressed
	move_world = _mv_move_world
	move_mag = _mv_move_mag
	desired_pitch = _mv_desired_pitch

	# Prone exit: held crouch drops to prone (sim rule, same as
	# the player); standing back up is sprint + move. Cover and
	# long-range engage keep the prone posture on purpose.
	if state == State.PRONE and move_mag > 0.5:
		var want_prone := brain_state == BrainState.COVER \
			or (brain_state == BrainState.ENGAGE and target_dist > 18.0)
		if not want_prone:
			buttons |= InputFrame.Btn.SPRINT

	# Ladder: destination well above us and a ladder leads there.
	var ladder_move := _ladder_steer(delta)
	if ladder_move != Vector3.ZERO:
		move_world = ladder_move
		move_mag = 1.0
		if _ladder_target != null:
			desired_yaw = atan2(-_ladder_target.climb_dir.x, -_ladder_target.climb_dir.z)
		buttons &= ~InputFrame.Btn.SPRINT

	# Stuck backstop: pushing but not moving -> detour / jump
	# (jump held near a ledge is the sim's mantle).
	if move_mag > 0.3 and is_on_floor() and state != State.LADDER:
		if _stuck_last_pos == Vector3.ZERO:
			_stuck_last_pos = global_position
		_stuck_timer += delta
		if _stuck_timer >= 1.0:
			_stuck_timer = 0.0
			if global_position.distance_to(_stuck_last_pos) < 0.2:
				buttons |= InputFrame.Btn.JUMP
				pressed_extra |= InputFrame.Btn.JUMP
				var side := Vector3(-move_world.z, 0.0, move_world.x)
				_detour_dir = side * (1.0 if _rng.randf() < 0.5 else -1.0)
				_detour_timer = 0.7
			_stuck_last_pos = global_position
	if _detour_timer > 0.0 and state != State.LADDER:
		_detour_timer -= delta
		move_world = _detour_dir
		move_mag = maxf(move_mag, 0.9)

	if combat != null and combat.is_flashed():
		move_mag *= 0.5 # blind shuffle, not a sprint
	# Convert world move to the frame's body-local stick.
	var move := Vector2.ZERO
	if move_mag > 0.0 and move_world.length_squared() > 0.0001:
		var local := Basis(Vector3.UP, -aim_yaw()) * move_world.normalized()
		move = Vector2(local.x, -local.z) * move_mag
	# Rate-limited look (human-like turn). Flashed bots turn
	# slowly too - they are guessing where to face.
	var turn := deg_to_rad(float(difficulty["turn_rate_deg"])) * delta
	if combat != null and combat.is_flashed():
		turn *= 0.35
	var yaw_err := wrapf(desired_yaw - aim_yaw(), -PI, PI)
	var pitch_now := view_rig.rotation.x if view_rig != null else 0.0
	var pitch_err := clampf(desired_pitch, -1.2, 1.2) - pitch_now
	var look := Vector2(-clampf(yaw_err, -turn, turn),
		-clampf(pitch_err, -turn, turn))
	return _make_frame(move, look, buttons, pressed_extra)


## Start a maneuver sequence (counts it, gates the next decision
## behind the tier cooldown). Firing is suppressed for the whole
## sequence except drop-shot — chains are movement, not aim hacks.
func _start_maneuver(kind: String, dir: Vector3) -> void:
	_maneuver_kind = kind
	_maneuver_t = 0.0
	_maneuver_dir = dir
	_maneuver_fired = {}
	_maneuver_yy = _rng.randf() < float(difficulty.get("yy_chance", 0.0))
	_maneuver_bhop = _rng.randf() < 0.5
	# Patrick 2026-12-19: shoot during movements by default.
	# Only a complex chain (YY swap mid-slide/dive) holds fire,
	# and only until the second swap lands — handled by the
	# per-kind fire windows below. Tier balance comes from aim
	# error / burst discipline / fire range, not from not firing.
	_maneuver_shoot = true
	_chain_shots_start = combat.shots if combat != null else 0
	_maneuver_cooldown = float(difficulty.get("maneuver_cooldown_secs", 6.0))
	_burst_left = 0
	last_maneuver = kind
	maneuver_counts[kind] = int(maneuver_counts.get(kind, 0)) + 1

func _maneuver_decide(target_body: Node3D, target_dist: float) -> void:
	if _maneuver_kind != "" or combat.is_dead:
		return
	# Knife: point-blank + lunge range (Phase 6), own long
	# cooldown, never chained. Combat lunges the gap itself.
	if brain_state == BrainState.ENGAGE and target_body != null \
			and _los_cached and target_dist <= 2.8 \
			and _knife_cooldown <= 0.0:
		_knife_cooldown = float(difficulty.get("knife_cooldown_secs", 8.0))
		_mv_pressed |= InputFrame.Btn.KNIFE
		_mv_buttons &= ~InputFrame.Btn.FIRE
		last_maneuver = "knife"
		maneuver_counts["knife"] = int(maneuver_counts.get("knife", 0)) + 1
		return
	if _maneuver_cooldown > 0.0 or not is_on_floor():
		return
	if state in [State.SLIDE, State.PRONE, State.AIR, State.MANTLE, State.LADDER]:
		return
	if brain_state == BrainState.ENGAGE and target_body != null and _los_cached:
		var to_t := target_body.global_position - global_position
		to_t.y = 0.0
		var dir := to_t.normalized() if to_t.length() > 0.01 else camera_forward()
		var side := Vector3(-dir.z, 0.0, dir.x) * float(_strafe_dir)
		# YY reload-cancel: target pushing while we reload — swap,
		# swap back inside the YY window, fight with the other gun
		# instead of dying mid-reload. Same rules as the player.
		if combat.weapon_state == PlayerCombat.WeaponState.RELOADING \
				and target_dist < 10.0 \
				and _rng.randf() < float(difficulty.get("yy_chance", 0.0)):
			_start_maneuver("yy", dir)
			return
		if combat.weapon_state == PlayerCombat.WeaponState.SWAPPING \
				or combat.weapon_state == PlayerCombat.WeaponState.RELOADING:
			return
		if _engaged and target_dist >= 7.0 and target_dist <= 18.0 \
				and _rng.randf() < float(difficulty.get("slide_chance", 0.0)):
			# Slide diagonally across the target's aim, not into it.
			_start_maneuver("slide", (dir * 0.6 + side).normalized())
			return
		if _engaged and target_dist >= 6.0 and target_dist <= 14.0 \
				and _rng.randf() < float(difficulty.get("dive_chance", 0.0)):
			_start_maneuver("dive", dir)
			return
		if _engaged and target_dist >= 12.0 and target_dist <= float(difficulty["fire_range_m"]) \
				and bool(_target.get("chest_visible", false)) \
				and _rng.randf() < float(difficulty.get("dropshot_chance", 0.0)):
			_start_maneuver("dropshot", dir)
			return
	elif brain_state == BrainState.INVESTIGATE and _has_last_seen \
			and combat.grenades > 0:
		# Grenade the last-known spot from mid range. One per life
		# (combat count), aim error comes free from the estimate.
		var flat := Vector2(_last_seen_pos.x - global_position.x,
			_last_seen_pos.z - global_position.z).length()
		if flat >= 8.0 and flat <= 22.0:
			if _rng.randf() < float(difficulty.get("grenade_chance", 0.0)):
				var dir := (_last_seen_pos - global_position)
				dir.y = 0.0
				_start_maneuver("grenade", dir.normalized())
			else:
				_maneuver_cooldown = 3.0 # no per-tick re-roll
	elif brain_state == BrainState.PATROL and _idle_timer > 0.0 \
			and _rng.randf() < float(difficulty.get("inspect_chance", 0.0)) * 0.016:
		_mv_pressed |= InputFrame.Btn.INSPECT
		_maneuver_cooldown = float(difficulty.get("maneuver_cooldown_secs", 6.0))
		last_maneuver = "inspect"
		maneuver_counts["inspect"] = int(maneuver_counts.get("inspect", 0)) + 1

## Execute the active sequence into the scratch frame fields.
## Timings ride the player's own rules: slide needs speed > 5
## (sprint build-up first), dive is triple-tap jump airborne,
## YY is two SWAP edges inside GameConfig.YY_WINDOW_MS, grenade
## is hold-then-release, drop-shot is held crouch + ADS + fire.
func _maneuver_tick(delta: float, target_body: Node3D, target_dist: float) -> void:
	# Lean peek (continuous, not a sequence): chest hidden around
	# cover but something showing — lean toward the strafe side
	# to peek the angle instead of walking fully out.
	if _maneuver_kind == "" and brain_state == BrainState.ENGAGE \
			and target_body != null and _los_cached \
			and not bool(_target.get("chest_visible", false)) \
			and _lean_roll < float(difficulty.get("lean_chance", 0.0)):
		_mv_buttons |= InputFrame.Btn.LEAN_RIGHT if _strafe_dir > 0 \
			else InputFrame.Btn.LEAN_LEFT
	# Lean-shoot: planted ADS burst already firing — lean into it.
	if _maneuver_kind == "" and brain_state == BrainState.ENGAGE \
			and (_mv_buttons & InputFrame.Btn.ADS) != 0 \
			and (_mv_buttons & InputFrame.Btn.FIRE) != 0 \
			and _lean_roll < float(difficulty.get("lean_chance", 0.0)):
		_mv_buttons |= InputFrame.Btn.LEAN_RIGHT if _strafe_dir > 0 \
			else InputFrame.Btn.LEAN_LEFT
		last_maneuver = "lean_shoot"
	if _maneuver_kind == "":
		return
	_maneuver_t += delta
	var t := _maneuver_t
	match _maneuver_kind:
		"slide":
			_mv_move_world = _maneuver_dir
			_mv_move_mag = 1.0
			if not _maneuver_fired.has("slide"):
				# ADS caps speed + suppresses sprint-btn: drop it.
				_mv_buttons &= ~(InputFrame.Btn.FIRE | InputFrame.Btn.ADS \
					| InputFrame.Btn.CROUCH)
				_mv_buttons |= InputFrame.Btn.SPRINT_BTN # build slide speed
				# Slide only once the sim's speed gate can pass;
				# sprint accel needs ~0.7 s from stand.
				if t >= 0.55 and speed > GameConfig.SLIDE_MIN_SPEED + 0.2:
					_maneuver_fired["slide"] = true
					_maneuver_fired["slide_t"] = t
					_mv_pressed |= InputFrame.Btn.SLIDE
				elif t >= 1.3:
					_maneuver_kind = "" # never got speed: abort clean
			else:
				var st: float = t - float(_maneuver_fired["slide_t"])
				# YY chain mid-slide: swap, swap back, gun ready.
				if _maneuver_yy and st >= 0.15 and not _maneuver_fired.has("yy1"):
					_maneuver_fired["yy1"] = true
					_mv_pressed |= InputFrame.Btn.SWAP
				if _maneuver_yy and st >= 0.27 and not _maneuver_fired.has("yy2"):
					_maneuver_fired["yy2"] = true
					_mv_pressed |= InputFrame.Btn.SWAP
					last_maneuver = "slide_yy_shoot" if _maneuver_shoot else "slide_yy"
					maneuver_counts[last_maneuver] = int(maneuver_counts.get(last_maneuver, 0)) + 1
				# Shoot chain: fire through the slide (after YY if
				# chained), short window, chest LOS + fire range.
				if _maneuver_shoot and st >= (0.55 if _maneuver_yy else 0.1) \
						and st <= 1.0 and target_body != null and _los_cached \
						and target_dist <= float(difficulty["fire_range_m"]) \
						and bool(_target.get("chest_visible", false)):
					_mv_buttons |= InputFrame.Btn.FIRE
					if not _maneuver_yy:
						last_maneuver = "slide_shoot"
				else:
					_mv_buttons &= ~InputFrame.Btn.FIRE
				if st >= 1.05:
					if _maneuver_bhop:
						_mv_pressed |= InputFrame.Btn.JUMP # slide-jump exit
						_mv_buttons |= InputFrame.Btn.JUMP
						# Bhop-shoot: one airborne burst window.
						if _maneuver_shoot and target_body != null and _los_cached:
							_mv_buttons |= InputFrame.Btn.FIRE
							last_maneuver = "bhop_shoot"
							maneuver_counts["bhop_shoot"] = int(maneuver_counts.get("bhop_shoot", 0)) + 1
					_maneuver_kind = ""
		"dive":
			_mv_buttons &= ~InputFrame.Btn.FIRE
			_mv_move_world = _maneuver_dir
			_mv_move_mag = 1.0
			if t < 0.35:
				_mv_buttons &= ~(InputFrame.Btn.ADS | InputFrame.Btn.CROUCH)
				_mv_buttons |= InputFrame.Btn.SPRINT_BTN
			# Triple-tap jump: tap 1 jumps, taps 2-3 airborne dive.
			for i in range(3):
				var key := "tap%d" % i
				if t >= 0.35 + float(i) * 0.07 and not _maneuver_fired.has(key):
					_maneuver_fired[key] = true
					_mv_pressed |= InputFrame.Btn.JUMP
					_mv_buttons |= InputFrame.Btn.JUMP
			if _maneuver_yy and t >= 0.75 and not _maneuver_fired.has("yy1"):
				_maneuver_fired["yy1"] = true
				_mv_pressed |= InputFrame.Btn.SWAP
			if _maneuver_yy and t >= 0.87 and not _maneuver_fired.has("yy2"):
				_maneuver_fired["yy2"] = true
				_mv_pressed |= InputFrame.Btn.SWAP
				last_maneuver = "dive_yy"
			if _maneuver_shoot and t >= 0.6 and t <= 1.05 \
					and target_body != null and _los_cached \
					and target_dist <= float(difficulty["fire_range_m"]) \
					and bool(_target.get("chest_visible", false)):
				_mv_buttons |= InputFrame.Btn.FIRE # dive-shoot
				if not _maneuver_yy:
					last_maneuver = "dive_shoot"
			if t >= 1.3:
				_mv_buttons |= InputFrame.Btn.SPRINT # prone exit, get moving
			if t >= 1.7:
				_maneuver_kind = ""
		"dropshot":
			# Held crouch drops to prone while ADS-firing (burst
			# logic above keeps shooting; only posture changes).
			_mv_buttons |= InputFrame.Btn.CROUCH | InputFrame.Btn.ADS
			_mv_move_mag = minf(_mv_move_mag, 0.12)
			if _lean_roll < float(difficulty.get("lean_chance", 0.0)):
				_mv_buttons |= InputFrame.Btn.LEAN_RIGHT if _strafe_dir > 0 \
					else InputFrame.Btn.LEAN_LEFT
			if t >= 1.4:
				_mv_buttons &= ~InputFrame.Btn.CROUCH
				_mv_buttons |= InputFrame.Btn.SPRINT # stand and move
				_maneuver_kind = ""
		"yy":
			_mv_buttons &= ~InputFrame.Btn.FIRE
			if not _maneuver_fired.has("yy1"):
				_maneuver_fired["yy1"] = true
				_mv_pressed |= InputFrame.Btn.SWAP
			if t >= 0.12 and not _maneuver_fired.has("yy2"):
				_maneuver_fired["yy2"] = true
				_mv_pressed |= InputFrame.Btn.SWAP
			if _maneuver_shoot and t >= 0.3 and target_body != null \
					and _los_cached \
					and target_dist <= float(difficulty["fire_range_m"]):
				_mv_buttons |= InputFrame.Btn.FIRE # YY-shoot
				last_maneuver = "yy_shoot"
			if t >= 0.75:
				_maneuver_kind = ""
		"grenade":
			_mv_buttons &= ~InputFrame.Btn.FIRE
			_mv_move_mag = minf(_mv_move_mag, 0.4) # keep closing
			_mv_desired_pitch = 0.38 # lob arc toward last-known
			if t < 0.45:
				_mv_buttons |= InputFrame.Btn.GRENADE # charging
			elif not _maneuver_fired.has("throw"):
				_maneuver_fired["throw"] = true
				_mv_buttons &= ~InputFrame.Btn.GRENADE # release = throw
			if t >= 0.65:
				_maneuver_kind = ""
		_:
			_maneuver_kind = ""

func _make_frame(move: Vector2, look: Vector2, buttons: int,
		pressed_extra: int) -> InputFrame:
	# Edges from the held-mask diff; CROUCH pressed is masked out
	# (held crouch is not a tap — same rule as the touch producer;
	# slide entry rides the SLIDE button edge explicitly).
	var pressed := ((buttons & ~_prev_buttons) & ~InputFrame.Btn.CROUCH) | pressed_extra
	var released := _prev_buttons & ~buttons
	_prev_buttons = buttons
	return InputFrame.new(_frame_tick, move, look, buttons, pressed, released, _frame_tick)

func _tick_memory(delta: float) -> void:
	for entry in _opponents:
		if float(entry["memory_left"]) > 0.0 and not bool(entry["visible"]):
			entry["memory_left"] = maxf(0.0, float(entry["memory_left"]) - delta)
	if _memory_left > 0.0 and not _los_cached:
		_memory_left -= delta
		if _memory_left <= 0.0:
			_has_last_seen = false
			_has_heard = false
			if brain_state == BrainState.INVESTIGATE or brain_state == BrainState.SEARCH:
				brain_state = BrainState.PATROL

func _aim_point(body: Node3D, dist: float) -> Vector3:
	var point := body.global_position + Vector3.UP * aim_height
	# HARD aims higher (head line) at close range.
	if tier == BotDifficulty.Tier.HARD and dist < 12.0:
		point = body.global_position + Vector3.UP * maxf(aim_height, 1.5)
	# Lead only for projectile guns: hitscan arrives instantly,
	# so leading a strafing target is aiming at empty air.
	var lead := float(difficulty["lead_factor"]) \
		if combat.current_gun().hit_type == GunData.HitType.PROJECTILE else 0.0
	if lead > 0.0 and body is CharacterBody3D:
		var v := (body as CharacterBody3D).velocity
		point += Vector3(v.x, 0.0, v.z) * (dist / 400.0) * lead * 4.0
	return point

## Burst discipline: FIRE held for burst_rounds shots (counted on
## the combat's own shot counter), then a pause. Semi guns get a
## fresh press edge per shot. Aim error resamples per burst.
func _fire_buttons(target_dist: float, desired_yaw: float,
		desired_pitch: float, _delta: float) -> int:
	if combat != null and combat.is_flashed():
		_burst_left = 0
		return 0 # blind: no firing at what it cannot see
	if target_dist > float(difficulty["fire_range_m"]):
		_burst_left = 0
		return 0
	if combat.weapon_state == PlayerCombat.WeaponState.RELOADING \
			or combat.weapon_state == PlayerCombat.WeaponState.SWAPPING:
		_burst_left = 0
		return 0
	# Don't fire while the aim is still swinging onto the target.
	var yaw_err := absf(wrapf(desired_yaw - aim_yaw(), -PI, PI))
	var pitch_now := view_rig.rotation.x if view_rig != null else 0.0
	if yaw_err > deg_to_rad(4.0) or absf(desired_pitch - pitch_now) > deg_to_rad(4.0):
		return 0
	if _burst_left <= 0:
		if _burst_pause > 0.0:
			return 0
		if speed > 0.8:
			return 0 # settle first: movement spread is 4.25 deg
		_burst_left = int(difficulty["burst_rounds"])
		_shots_at_burst_start = combat.shots
		var sigma := deg_to_rad(float(difficulty["aim_error_deg"]))
		_aim_yaw_err = _rng.randfn(0.0, sigma)
		_aim_pitch_err = _rng.randfn(0.0, sigma * 0.7)
	var fired := combat.shots - _shots_at_burst_start
	if fired >= _burst_left:
		_burst_left = 0
		_burst_pause = float(difficulty["burst_pause_secs"]) * _rng.randf_range(0.85, 1.2)
		return 0
	if combat.fire_mode == GunData.FireMode.SEMI:
		# Press edge per shot: alternate held on/off ticks; the
		# frame diff produces the edge, the gun's rpm gates it.
		return InputFrame.Btn.FIRE if (_frame_tick % 2 == 0) else 0
	return InputFrame.Btn.FIRE

## Cover search: sample a ring around the bot, keep points the
## threat cannot see (LOS ray to crouch height blocked), prefer
## near ones. Honest and map-agnostic — arena blocks, crates and
## walls all count because the ray decides.
func _find_cover(threat_eye: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var best := Vector3.ZERO
	var best_score := INF
	# Angles first (same RNG sequence as the old angle-outer loop),
	# then rings inner-to-outer with early exit: score = r + dist*0.1
	# with dist ~= r, so every r=4 candidate (score <= 4.4) beats
	# every r=7 candidate (score >= 7) — once a ring yields cover,
	# outer rings cannot win and their rays are never fired. Same
	# candidates, same best point; 16 rays instead of 48 when near
	# cover exists.
	var angles: Array[float] = []
	for i in range(16):
		angles.append(TAU * float(i) / 16.0 + _rng.randf_range(-0.1, 0.1))
	# B2: one query object for the whole ring search (was one
	# PhysicsRayQueryParameters3D allocation per candidate).
	if _ray_query == null:
		_ray_query = PhysicsRayQueryParameters3D.create(threat_eye, threat_eye)
	var query := _ray_query
	query.collision_mask = 1
	query.exclude = [get_rid()]
	for r in [4.0, 7.0, 10.0]:
		for a in angles:
			var cand := global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)
			cand.x = clampf(cand.x, -GameConfig.ARENA_HALF + 1.0, GameConfig.ARENA_HALF - 1.0)
			cand.z = clampf(cand.z, -GameConfig.ARENA_HALF + 1.0, GameConfig.ARENA_HALF - 1.0)
			query.from = threat_eye
			query.to = cand + Vector3.UP * 0.7
			perf_ray_count += 1
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				continue # threat sees this point: not cover
			if threat_eye.distance_to(hit["position"]) >= threat_eye.distance_to(cand + Vector3.UP * 0.7) - 0.5:
				continue
			var score: float = r + global_position.distance_to(cand) * 0.1
			if score < best_score:
				best_score = score
				best = cand
		if best_score != INF:
			break # inner ring won; outer rings cannot beat it
	if best_score == INF:
		return false
	_cover_pos = best
	return true

## Navmesh steering toward a destination (agent suggests, brain
## converts to stick; fallback is direct steering). Returns the
## desired world direction.
func _steer_to(dest: Vector3, delta: float) -> Vector3:
	_destination = dest
	_has_destination = true
	_using_nav = false
	if _nav_agent != null and _nav_agent.get_navigation_map().is_valid():
		_repath_timer -= delta
		_nav_force_timer -= delta
		if _repath_timer <= 0.0:
			_repath_timer = 0.4
			# B2: writing target_position queues a NavigationServer3D
			# path query. A static dest (patrol/cover point) does not
			# need re-pathing 2.5x/s per bot; repath only when the
			# dest actually moved, plus a 2 s force-refresh so a
			# stale/blocked path still recovers.
			if dest.distance_squared_to(_nav_last_dest) > 0.5625 \
					or _nav_force_timer <= 0.0:
				_nav_force_timer = 2.0
				_nav_last_dest = dest
				perf_nav_repaths += 1
				_nav_agent.target_position = dest
		if not _nav_agent.is_navigation_finished():
			var next := _nav_agent.get_next_path_position()
			var step := next - global_position
			step.y = 0.0
			if step.length() > 0.2:
				_using_nav = true
				return step.normalized()
	var flat := dest - global_position
	flat.y = 0.0
	return flat.normalized() if flat.length() > 0.01 else Vector3.ZERO

## Ladder steering: when the destination is well above us, route
## via the nearest ladder whose top reaches it — walk to its
## base facing the climb direction (the sim grabs), then hold
## forward to climb; the sim's top-exit steps off. Returns the
## move direction override, or ZERO when no ladder is needed.
func _ladder_steer(delta: float) -> Vector3:
	_ladder_scan_cooldown = maxf(0.0, _ladder_scan_cooldown - delta)
	if state == State.LADDER:
		return Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, aim_yaw())
	if not _has_destination:
		return Vector3.ZERO
	if _destination.y - global_position.y < 1.2:
		_ladder_target = null
		return Vector3.ZERO
	if (_ladder_target == null or not is_instance_valid(_ladder_target)) \
			and _ladder_scan_cooldown <= 0.0:
		# get_nodes_in_group allocates + scans: at most 2x/s while
		# hunting a ladder, not every physics tick.
		_ladder_scan_cooldown = 0.5
		var best: LadderVolume = null
		var best_dist := INF
		for node in get_tree().get_nodes_in_group(LadderVolume.GROUP):
			var ladder := node as LadderVolume
			if ladder == null:
				continue
			if ladder.top_y() < _destination.y - 0.3:
				continue
			var d := global_position.distance_to(ladder.global_position)
			if d < best_dist:
				best_dist = d
				best = ladder
		_ladder_target = best
	if _ladder_target == null:
		return Vector3.ZERO
	var base := _ladder_target.global_position \
		- _ladder_target.climb_dir * (_ladder_target.size.z * 0.5 + 0.5)
	base.y = global_position.y
	var to_base := base - global_position
	to_base.y = 0.0
	# Align laterally with the volume before pushing in, or the
	# bot shoves the wall beside the ladder and never grabs.
	var lateral := Vector3(-_ladder_target.climb_dir.z, 0.0,
		_ladder_target.climb_dir.x)
	var lateral_off := absf((global_position
		- _ladder_target.global_position).dot(lateral))
	if lateral_off > 0.25 or to_base.dot(_ladder_target.climb_dir) > 0.35:
		return to_base.normalized()
	return _ladder_target.climb_dir # push in: sim grabs + climbs

func _pick_patrol_point() -> void:
	if patrol_points.is_empty():
		return
	var best := -1
	var best_dist := -1.0
	for i in range(patrol_points.size()):
		if i == _patrol_index:
			continue
		var d := _flat_dist(patrol_points[i]) * _rng.randf_range(0.6, 1.4)
		if d > best_dist:
			best_dist = d
			best = i
	_patrol_index = best
	_destination = patrol_points[best]
	_has_destination = true

func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

func _yaw_to(p: Vector3) -> float:
	var d := p - global_position
	return atan2(-d.x, -d.z)

func _pitch_to(p: Vector3) -> float:
	var d := p - eye_position()
	var horiz := Vector2(d.x, d.z).length()
	return atan2(d.y, maxf(horiz, 0.01))

## Recognised-target readout for tests/diagnostics.
func has_recognized_target() -> bool:
	return not _target.is_empty()

func target_visible() -> bool:
	return _los_cached

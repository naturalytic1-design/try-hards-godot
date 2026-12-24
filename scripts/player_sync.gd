## PlayerSync — one networked player puppet.
##
## Every peer in a match has one PlayerSync node per player, all under
## NetManager/Players/<peer_id>, so RPCs route by identical paths:
##   - The LOCAL player's node (is_local=true) is logic-only: no body, no
##     visual, collision layer 0 (it sits inside the real PlayerMovement
##     and must never catch the local player's own hitscan). It is the
##     endpoint that sends state to the server and receives health.
##   - A REMOTE player's node is a visible hittable puppet: capsule body
##     on collision layer 2 (same as bots, so player_combat.gd's hitscan
##     hits it), the real Cinevva character rig + name label, and it
##     interpolates toward the state the server relays. Its apply_damage()
##     is the interface the local hitscan already calls — in a match it
##     routes to the server instead of applying locally.
##     The rig is driven from the replicated omnimovement state:
##     state packets carry pos/yaw/pitch + movement_state (RemoteState:
##     slide/dive/prone/crouch/sprint-as-MOVE), move_dir (strafe,
##     forward relative to yaw) and speed, fed through the snapshot
##     buffer to CharacterAnimation.drive_remote() / WorldModel — so a
##     remote player sliding, diving, prone or tac-sprinting backward
##     LOOKS like it on your screen. Legacy packets without the omni
##     fields (movement_state -1) fall back to speed derived from the
##     position delta + IDLE/MOVE. The collision capsule is the
##     HITBOX, not the visual: it stays, the capsule MESH is gone.
##
## Authority: the host (peer 1) owns all health/kills. State flows
## client -> server -> all (the server relays _rpc_state); health/kills
## flow server -> all via _rpc_health / _rpc_score. State packets never
## carry health — a stale unreliable packet must never resurrect a player
## after a reliable health update.
class_name PlayerSync
extends CharacterBody3D

signal health_changed(health: float)
signal fired # remote started firing: minimap reveal (firing reveals you)
signal died
## The server says WE were killed by <shooter_peer_id>. Fires BEFORE the
## local death flow (combat.apply_damage(0.0) -> died), so the lead can
## record the attacker first and the MatchController credits the right
## killer instead of "WORLD". Only fires on the local node.
signal killed_by(shooter_peer_id: int)
## Server death event for THIS player (params only: killer,
## attacker pos, headshot, weapon, chest-velocity impulse).
## Fires on every peer before the health mirror, so the victim's
## ragdoll/killcam and every remote puppet's corpse agree.
signal death_event(killer_peer_id: int, from_pos: Vector3,
	headshot: bool, weapon_kind: int, impulse: Vector3)

var peer_id := 0
var player_name := "Player"
var is_local := false
var net_manager: TryHardsNetManager = null

var health := GameConfig.MAX_HEALTH
var armor := 0.0 # Phase 4 server mirror
var is_downed := false # Phase 4: bleeding, revivable (visible, prone)
var kills := 0

## Set while mirroring a server health update into the local combat, so
## NetManager's health watcher does not echo it back to the server.
var _applying_server_health := false

var _target_position := Vector3.ZERO
var _target_yaw := 0.0
var _target_pitch := 0.0
## Replicated omnimovement state (sanitized by NetManager):
## RemoteState (-1 = unknown/legacy packet), unit move direction
## (strafe, forward) relative to yaw, horizontal speed (-1 unknown).
var _target_movement_state := -1
var _target_move_dir := Vector2.ZERO
var _target_speed := -1.0
var _has_target := false
var _shape: CollisionShape3D = null
var _label: Label3D = null
## The CharacterAnimation driver for this remote player's rig (null on
## the local node, which is logic-only and has no visual).
var character_anim: CharacterAnimation = null
## §6 WorldModel (slots/hitboxes/LOD) over the rig; null when local.
var world_model: WorldModel = null
## Optional effects for remote muzzle flash (main assigns; §6 origin
## is the WorldModel muzzle marker).
var effects: EffectsManager = null
## §6 interpolation buffer (100 ms behind, extrapolate ≤150 ms).
var _buffer := PlayerSnapshot.Buffer.new()
var _clock := 0.0
var _last_pushed: PlayerSnapshot = null
var _full_snapshots := false # apply_snapshot() in use (Step 7 seam)
var _teleport_pending := false # respawn: next snapshot resets buffer
## Phase A: newest relayed state seq applied to this puppet;
## reordered unreliable relays at/behind it are dropped.
var _last_relay_seq := -1
var _prev_weapon_state := 0
var _prev_sample_yaw := 0.0
var _has_prev_sample_yaw := false
var _smooth_turn_rate := 0.0 # low-passed remote yaw rate (banking/turn clips)
var _prev_movement_state := 0
## The rig starts hidden and is revealed once its AnimationTree has
## entered Alive (see _reveal_rig_when_ready): the tree's travel() only
## takes effect on the next processed frame, so the first frames would
## show the bind pose — the same Review F3 lesson the bots carry
## (BotController._hide_frames).
var _rig_revealed := false
## Death-event corpse state (remote puppet): while true the body
## stays visible ragdolling/procedural-dead and non-hittable
## until the respawn health broadcast clears it. The impulse is
## the server event's chest velocity (diagnostics/tests).
var death_event_active := false
var death_impulse := Vector3.ZERO
var death_killer_peer_id := 0
var _death_ragdoll: RagdollDeath = null
var ragdoll_active := false # diagnostics/tests

## Legacy constants kept for reference; smoothing is the §6 snapshot
## buffer now (100 ms interpolation, never snap in-stream).
const INTERP_RATE := 12.0
const SNAP_DISTANCE := 6.0

## Rig assets — the same paths main.gd uses for the player and the bots.
## UAL (BUILD 11): no weapon library (Cinevva-skeleton clips cannot play
## on the UAL rig; rifle ADS/reload is a Stage 2 retarget).
const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
const WEAPON_LIBRARY_PATH := ""

## Shared rig assets, loaded ONCE and reused by every remote player:
## main already loads RIG_PATH at startup (player + bot template), so by
## the time a remote player spawns the resource is cached and load()
## does zero asset I/O; this static holds it for the whole match so a
## spawn is only an instantiate + setup, like the bots (Chimera lesson).
static var _rig_scene: PackedScene = null
static var _extra_library: AnimationLibrary = null
static var _weapon_library: AnimationLibrary = null
static var _assets_loaded := false

static func _load_shared_assets() -> void:
	if _assets_loaded:
		return
	_assets_loaded = true
	_rig_scene = load(RIG_PATH) as PackedScene
	if _rig_scene == null:
		push_error("[TryHards] PlayerSync: could not load rig: %s" % RIG_PATH)
	# ResourceLoader.exists — NEVER FileAccess.file_exists() on .tres
	# paths in an export (BUILD 7: it returns FALSE in an APK and the
	# load silently never happens).
	_extra_library = SharedAnimLibraries.shared_library("extra")
	if ResourceLoader.exists(WEAPON_LIBRARY_PATH):
		_weapon_library = load(WEAPON_LIBRARY_PATH) as AnimationLibrary

## The cached rig scene shared by all remote players (null until the
## first remote player loads it). Tests use this to prove the share.
static func shared_rig_scene() -> PackedScene:
	return _rig_scene

func _ready() -> void:
	collision_mask = 0
	if is_local:
		# Logic-only endpoint: never hittable, never visible.
		collision_layer = 0
		return
	collision_layer = 2
	_build_body()
	_build_visual()

func _process(delta: float) -> void:
	if is_local:
		return
	_reveal_rig_when_ready()
	if death_event_active:
		# Corpse: physics/procedural death owns the body. The
		# interpolation buffer must not drag the puppet origin
		# (and with it the ragdoll skeleton) or re-drive DEAD.
		_clock += delta
		return
	if not _has_target:
		return
	_clock += delta
	# Packet path (pos/yaw/pitch + omnimovement state): a changed
	# target is a new snapshot on the local clock. The omni fields
	# count as changes on their own — going prone or starting a
	# slide at (nearly) the same spot must still reach the puppet.
	# Full snapshots (apply_snapshot) push themselves and skip this.
	if not _full_snapshots:
		if _last_pushed == null or _target_position != _last_pushed.position \
				or not is_equal_approx(_target_yaw, _last_pushed.yaw) \
				or not is_equal_approx(_target_pitch, _last_pushed.pitch) \
				or _target_movement_state != _last_pushed.movement_state \
				or _target_move_dir != _last_pushed.move_dir \
				or not is_equal_approx(_target_speed, _last_pushed.speed):
			var snap := PlayerSnapshot.new()
			snap.time = _clock
			snap.position = _target_position
			snap.yaw = _target_yaw
			snap.pitch = _target_pitch
			snap.movement_state = _target_movement_state
			snap.move_dir = _target_move_dir
			snap.speed = _target_speed
			snap.stance = stance_for_state(_target_movement_state)
			snap.alive = health > 0.0 or is_downed
			snap.downed = is_downed
			_push_snapshot(snap)
	var sample := _buffer.sample(_clock)
	if sample == null:
		return
	var prev_pos: Vector3 = global_position
	global_position = sample.position
	rotation.y = sample.yaw
	# Smoothed turn rate from the interpolated yaw: raw 20 Hz steps
	# would spike banking; cap + low-pass keeps it a body turn.
	if _has_prev_sample_yaw and delta > 0.001:
		var raw_rate: float = clampf(wrapf(sample.yaw - _prev_sample_yaw, -PI, PI) / delta, -6.0, 6.0)
		_smooth_turn_rate = lerpf(_smooth_turn_rate, raw_rate, clampf(10.0 * delta, 0.0, 1.0))
	_prev_sample_yaw = sample.yaw
	_has_prev_sample_yaw = true
	_drive_from_snapshot(sample, prev_pos, delta)

## Push one snapshot into the interpolation buffer (respawn resets).
func _push_snapshot(snap: PlayerSnapshot) -> void:
	if _teleport_pending:
		_buffer.reset(snap)
		_teleport_pending = false
		global_position = snap.position
		rotation.y = snap.yaw
	else:
		_buffer.push(snap)
	_last_pushed = snap.duplicate_snapshot()

## Step 7 seam: a full replicated snapshot (movement/weapon state,
## stance, speed, outfit). Reload/mantle/fire transitions play the
## body anim + §6 world sound from the real muzzle marker.
func apply_snapshot(snap: PlayerSnapshot) -> void:
	if snap == null or is_local:
		return
	_full_snapshots = true
	if snap.time <= 0.0:
		snap.time = _clock
	_target_position = snap.position
	_target_yaw = snap.yaw
	_target_pitch = snap.pitch
	_has_target = true
	_push_snapshot(snap)
	if snap.weapon_state == PlayerCombat.WeaponState.RELOADING \
			and _prev_weapon_state != PlayerCombat.WeaponState.RELOADING:
		if character_anim != null:
			character_anim.play_reload(snap.weapon_id != "glock")
		AudioManager.play_world_event("reload_" + snap.weapon_id, snap.position)
	if snap.weapon_state == PlayerCombat.WeaponState.FIRING \
			and _prev_weapon_state != PlayerCombat.WeaponState.FIRING:
		if character_anim != null:
			character_anim.play_fire()
		if effects != null and world_model != null:
			var muzzle_pos := world_model.muzzle_global_position()
			effects.muzzle_flash(muzzle_pos, -global_transform.basis.z)
		fired.emit()
		AudioManager.play_world_event("gunshot_" + snap.weapon_id,
			world_model.muzzle_global_position() if world_model != null else snap.position)
	if snap.movement_state == CharacterAnimation.RemoteState.MANTLE \
			and _prev_movement_state != CharacterAnimation.RemoteState.MANTLE:
		AudioManager.play_world_event("mantle", snap.position)
	_prev_weapon_state = snap.weapon_state
	_prev_movement_state = snap.movement_state

## Reveal the rig once its AnimationTree has entered Alive. The tree
## is still in Start on the first frames after setup (travel() applies
## on the next processed frame), and a Start tree plays no animation —
## the rig would stand in its bind pose. Hidden until Alive, like the
## bots' two-frame hide, so the bind pose is never on screen. Runs
## before the _has_target early return, so the reveal does not wait for
## the first state packet.
func _reveal_rig_when_ready() -> void:
	if _rig_revealed or character_anim == null:
		return
	if character_anim.current_tree_state() == "Alive":
		character_anim.visible = true
		_rig_revealed = true

## Hitbox/anim stance for a replicated movement state (WorldModel
## stance: slide/prone/crouch bodies sit lower than standing).
## DIVE is PRONE stance: the dive eye height already equals
## PRONE_VIEW_HEIGHT (player_movement), and a diving body is
## horizontal — recording it as STAND gave dive samples standing
## capsules (scale 1.0) in the lag-comp history (audit G1).
static func stance_for_state(movement_state: int) -> int:
	match movement_state:
		CharacterAnimation.RemoteState.SLIDE:
			return PlayerSnapshot.Stance.SLIDE
		CharacterAnimation.RemoteState.PRONE, \
		CharacterAnimation.RemoteState.DIVE, \
		CharacterAnimation.RemoteState.DEAD:
			return PlayerSnapshot.Stance.PRONE
		CharacterAnimation.RemoteState.CROUCH:
			return PlayerSnapshot.Stance.CROUCH
		_:
			return PlayerSnapshot.Stance.STAND

## Drive the rig from the interpolated snapshot: replicated
## movement_state/move_dir/speed when the packet carried them
## (slide/dive/prone/crouch/omni-sprint animate as themselves),
## else the legacy derivation — speed from the horizontal position
## delta, IDLE/MOVE only. Dead drives the DEAD state so the tree
## is back in Alive on respawn (the node is hidden while dead —
## apply_remote_health — so the fall itself is not seen, but the
## state machine stays correct across death/respawn).
## Movement-capsule height for a replicated stance — mirrors
## PlayerMovement._update_pose_height so a remote crouch/prone/
## slide/dive body does not keep a standing 1.8 m capsule (audit B:
## the remote capsule never shrank at all).
static func capsule_height_for_stance(stance: int) -> float:
	match stance:
		PlayerSnapshot.Stance.CROUCH:
			return 1.34
		PlayerSnapshot.Stance.SLIDE:
			return GameConfig.SLIDE_CAPSULE_HEIGHT
		PlayerSnapshot.Stance.PRONE:
			return GameConfig.PRONE_CAPSULE_HEIGHT
		_:
			return 1.8

func _update_capsule(delta: float, stance: int) -> void:
	if _shape == null or not (_shape.shape is CapsuleShape3D):
		return
	var capsule := _shape.shape as CapsuleShape3D
	capsule.height = move_toward(capsule.height,
		capsule_height_for_stance(stance), delta * 4.0)
	# Radius rewrite: height/2 clamp would otherwise stick at 0.34
	# after prone (see PlayerMovement._update_pose_height).
	capsule.radius = minf(0.4, capsule.height / 2.0)
	_shape.position.y = capsule.height / 2.0

func _drive_from_snapshot(sample: PlayerSnapshot, prev_pos: Vector3, delta: float) -> void:
	_update_capsule(delta, PlayerSnapshot.Stance.PRONE if is_downed
		or health <= 0.0 else stance_for_state(sample.movement_state)
		if sample.movement_state >= 0 else sample.stance)
	if character_anim == null:
		return
	if health <= 0.0 and not is_downed:
		character_anim.drive_remote(0.0, CharacterAnimation.RemoteState.DEAD)
		return
	if is_downed:
		# Downed crawl reads as prone; speed from snapshot.
		sample.movement_state = CharacterAnimation.RemoteState.PRONE
		sample.stance = PlayerSnapshot.Stance.PRONE
	# Speed: replicated when present (>= 0; a replicated 0 is a
	# stationary prone/crouch, not missing data), else derived from
	# the interpolated movement.
	var speed := sample.speed
	if speed < 0.0:
		speed = 0.0
		if delta > 0.0:
			var moved: Vector3 = global_position - prev_pos
			moved.y = 0.0
			speed = moved.length() / delta
		sample.speed = speed
	if sample.movement_state < 0:
		sample.movement_state = CharacterAnimation.RemoteState.IDLE \
			if speed < 0.1 else CharacterAnimation.RemoteState.MOVE
		sample.stance = stance_for_state(sample.movement_state)
	# Pitch feeds the spine aim-offset (§6 aim visibility) — the
	# replicated pitch was stored but never applied before Step 4.
	if world_model != null:
		world_model.drive_from_snapshot(sample, _smooth_turn_rate)
	else:
		character_anim.drive_remote(speed, sample.movement_state, sample.ads,
			sample.move_dir, sample.pitch, sample.lean, sample.ladder_dir,
			_smooth_turn_rate)

func _build_body() -> void:
	_shape = CollisionShape3D.new()
	_shape.name = "CollisionShape3D"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	_shape.shape = capsule
	_shape.position = Vector3(0.0, 0.9, 0.0)
	add_child(_shape)

## The real UAL character rig (65 joints) + floating name label.
## Mirrors the bot template in main.gd exactly: CharacterAnimation
## setup with the shared rig scene + extra library (no weapon library
## on UAL), rig rotated PI (UAL rigs face +Z, the body faces -Z), meshes
## VISIBLE (unlike the local first-person player, whose meshes are
## hidden). There is deliberately NO fallback visual here: if the rig
## fails to load, the error above is loud and the puppet has no body —
## Patrick's rule is never to ship a placeholder stand-in.
## The collision capsule is the HITBOX and lives in _build_body(); it
## is NOT a mesh and is untouched by this function.
func _build_visual() -> void:
	_load_shared_assets()
	character_anim = CharacterAnimation.new()
	character_anim.name = "CharacterAnimation"
	add_child(character_anim)
	if _rig_scene != null:
		character_anim.setup(_rig_scene, _extra_library, _weapon_library)
		# BUILD 13 Stream V: a remote player always carries a second
		# weapon, so the stowed one is slung on the back. The local
		# node never builds a visual, and bots never enable it.
		character_anim.build_slung_prop()
		character_anim.set_slung_weapon_visible(true)
		var rig: Node = character_anim.get_child(0)
		if rig is Node3D:
			(rig as Node3D).rotation.y = PI
		# Hidden until the tree enters Alive (see _reveal_rig_when_ready).
		character_anim.visible = false
		# §6 WorldModel: modular slots + bone hitboxes + LOD over the rig.
		world_model = WorldModel.new()
		world_model.name = "WorldModel"
		add_child(world_model)
		world_model.setup(character_anim, self, self, false)
	_label = Label3D.new()
	_label.name = "NameLabel"
	_label.text = player_name
	_label.position = Vector3(0.0, 2.2, 0.0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 64
	_label.modulate = Color.WHITE
	_label.outline_size = 12
	_label.outline_modulate = Color.BLACK
	add_child(_label)

## Called by the owning peer every physics tick (throttled to 20 Hz by
## NetManager). Clients send to the server; the server relays to all.
## The omnimovement fields (movement_state/move_dir/speed) ride the
## same unreliable packet; defaults are the legacy unknown values.
func broadcast_state(pos: Vector3, yaw: float, pitch: float,
		weapon_kind: int = -1, movement_state: int = -1,
		move_dir: Vector2 = Vector2.ZERO, speed: float = -1.0,
		seq: int = -1) -> void:
	if net_manager == null or not net_manager.is_in_match():
		return
	if net_manager.is_server():
		rpc("_rpc_state", peer_id, pos, yaw, pitch, weapon_kind,
			movement_state, move_dir, speed, seq)
	else:
		rpc_id(1, "_rpc_state_to_server", pos, yaw, pitch, weapon_kind,
			movement_state, move_dir, speed, seq)

## Broadcast a weapon swap (BUILD 13 Stream V): the draw is a
## transient event (~0.5 s), not continuous state, so it travels as a
## reliable RPC event like health/score — not in the 20 Hz unreliable
## state packets, where it could be dropped and the remote would show
## the gun appearing in the hands. The server relays it to all peers;
## each remote puppet applies it via apply_remote_swap().
func broadcast_swap(weapon_kind: int = -1) -> void:
	if net_manager == null or not net_manager.is_in_match():
		return
	if net_manager.is_server():
		rpc("_rpc_swap", peer_id, weapon_kind)
	else:
		rpc_id(1, "_rpc_swap_to_server", weapon_kind)


## Apply a swap that arrived over the network (or a direct test call):
## the puppet plays the third-person draw — the arm reaches over the
## shoulder and the gun travels from the back into the hands. The
## slung prop stays visible: it is the other weapon, still on the back.
func apply_remote_swap() -> void:
	if character_anim != null:
		character_anim.play_draw()

## Snap to a state immediately (tests + first sighting of a remote player).
func set_state_direct(pos: Vector3, yaw: float, pitch: float,
		movement_state: int = -1, move_dir: Vector2 = Vector2.ZERO,
		speed: float = -1.0) -> void:
	global_position = pos
	rotation.y = yaw
	_target_position = pos
	_target_yaw = yaw
	_target_pitch = pitch
	_target_movement_state = movement_state
	_target_move_dir = move_dir
	_target_speed = speed
	_has_target = true
	# Teleport/respawn exception: reset the buffer at the new spot.
	var snap := PlayerSnapshot.new()
	snap.time = _clock
	snap.position = pos
	snap.yaw = yaw
	snap.pitch = pitch
	snap.movement_state = movement_state
	snap.move_dir = move_dir
	snap.speed = speed
	snap.stance = stance_for_state(movement_state)
	snap.alive = health > 0.0
	_buffer.reset(snap)
	_last_pushed = snap.duplicate_snapshot()
	_teleport_pending = false

## Gun hit reported by the local player's combat with full claim
## geometry (eye origin + hit point + zone). In a match this is a
## CLAIM the server validates/recomputes; standalone it applies
## locally like apply_damage. Returns killed (false in a match: the
## kill is confirmed async via _rpc_health).
func report_gun_hit(amount: float, headshot: bool, origin: Vector3,
		hit_position: Vector3, zone: String,
		pellets_hit: int = 1) -> bool:
	if net_manager != null and net_manager.is_in_match():
		net_manager.report_hit(peer_id, amount, headshot, {
			"kind": "gun", "origin": origin,
			"hit_position": hit_position, "zone": zone,
			"pellets_hit": pellets_hit})
		return false
	return apply_damage(amount, headshot, origin)

## Melee hit reported by the local player's combat (claim geometry
## is the hit point; the server checks reach/LOS/backstab itself).
func report_melee_hit(amount: float, hit_position: Vector3, stab: bool) -> bool:
	if net_manager != null and net_manager.is_in_match():
		net_manager.report_hit(peer_id, amount, false, {
			"kind": "melee", "hit_position": hit_position,
			"melee_stab": stab})
		return false
	return apply_damage(amount, false, hit_position)

## Grenade blast reported by Grenade._explode with the SERVER
## grenade id from registration. In a match this is a claim the
## server checks against its tracked grenade (thrower, fuse window,
## blast travel bound); an id of 0 (registration refused) cannot
## damage remote players. Standalone/bots apply locally.
func report_grenade_hit(amount: float, blast_position: Vector3,
		grenade_id: int) -> bool:
	if net_manager != null and net_manager.is_in_match():
		net_manager.report_hit(peer_id, amount, false, {
			"kind": "other", "blast_position": blast_position,
			"grenade_id": grenade_id})
		return false
	return apply_damage(amount, false, blast_position)

## The hitscan interface (player_combat.gd calls collider.apply_damage).
## Gun/melee hits arrive via report_gun_hit/report_melee_hit with
## claim geometry; grenade blasts via report_grenade_hit. Anything
## landing here in a match is a bare "other" claim with no tracked
## grenade behind it, which the server now rejects. Standalone it
## applies here.
func apply_damage(amount: float, _headshot: bool, _from_pos: Vector3 = Vector3.ZERO, _weapon_kind: int = -1) -> bool:
	if net_manager != null and net_manager.is_in_match():
		net_manager.report_hit(peer_id, amount, _headshot, {
			"kind": "other", "blast_position": _from_pos})
		return false # kill (if any) is confirmed async via _rpc_health
	health = maxf(health - amount, 0.0)
	health_changed.emit(health)
	if health <= 0.0:
		died.emit()
		return true
	return false

## Apply the server death event for this player. Broadcast
## BEFORE the killing health update, params only (killer,
## attacker pos, headshot, weapon, impulse — no bone transforms):
## - Local victim: stash the params on the combat so the
##   force_die that follows ragdolls away from the real killer,
##   and emit death_event (killcam attribution in main).
## - Remote puppet: stay VISIBLE as a corpse — procedural death
##   clip first, then the physics ragdoll with the event impulse
##   (cap/rig fallback keeps the clip) — non-hittable until the
##   respawn health broadcast clears it in apply_remote_health.
func apply_death_event(killer_peer_id: int, from_pos: Vector3,
		headshot: bool, weapon_kind: int, impulse: Vector3) -> void:
	var clean_impulse := impulse.limit_length(6.0) \
		if impulse.is_finite() else Vector3.ZERO
	death_killer_peer_id = killer_peer_id
	death_impulse = clean_impulse
	death_event.emit(killer_peer_id, from_pos, headshot,
		weapon_kind, clean_impulse)
	if net_manager != null:
		net_manager.player_death_event.emit(peer_id, killer_peer_id,
			from_pos, headshot, weapon_kind, clean_impulse)
	if is_local:
		if net_manager != null and net_manager._combat != null:
			net_manager._combat.set_pending_death(from_pos, headshot,
				clean_impulse)
		return
	if death_event_active:
		return # one corpse per death; duplicate event changes nothing
	death_event_active = true
	health = 0.0
	is_downed = false
	visible = true
	if _label != null:
		_label.visible = false
	if _shape != null:
		_shape.disabled = true
	if world_model != null and world_model.hitboxes != null:
		world_model.hitboxes.set_active(false)
	if character_anim != null:
		character_anim.visible = true
		_rig_revealed = true
		character_anim.play_death(from_pos, headshot)
		# Nearby listeners hear the remote body fall (22 m radius).
		AudioManager.play_world_event("death_body_fall", global_position)
		_death_ragdoll = RagdollDeath.start_for(character_anim,
			from_pos, headshot, clean_impulse)
		ragdoll_active = _death_ragdoll != null
	died.emit()

## Respawn/revive clears the corpse: stop the ragdoll, hand the
## skeleton back, label + hitboxes live again. The get-up clip
## plays via drive_remote's DEAD -> alive transition.
func _clear_death_event() -> void:
	if _death_ragdoll != null and is_instance_valid(_death_ragdoll):
		_death_ragdoll.stop()
	_death_ragdoll = null
	ragdoll_active = false
	death_event_active = false
	death_impulse = Vector3.ZERO
	death_killer_peer_id = 0
	if _label != null:
		_label.visible = true
	if character_anim != null:
		character_anim.play_respawn()

## Apply a server health update (mirror into the local combat when this
## node is the local player; dead remote puppets stay visible as
## death-event corpses, disabled until respawn).
func apply_remote_health(new_health: float, killed: bool, _shooter_peer_id: int,
		new_armor: float = -1.0, new_downed: bool = false) -> void:
	var was_alive := health > 0.0 or is_downed
	health = new_health
	if new_armor >= 0.0:
		armor = new_armor
	is_downed = new_downed and not killed
	if is_local and net_manager != null and net_manager._combat != null:
		var combat: PlayerCombat = net_manager._combat
		_applying_server_health = true
		combat.server_health_authority = true
		if new_armor >= 0.0:
			combat.armor = new_armor
			combat.armor_changed.emit(combat.armor, combat.plates_carried)
		if is_downed and not combat.is_downed and not combat.is_dead:
			combat.health = 0.0
			combat.force_downed()
		elif not is_downed and combat.is_downed and not killed and new_health > 0.0:
			combat.force_revived(new_health)
		else:
			combat.health = new_health
			combat.health_changed.emit(new_health)
		if killed and not combat.is_dead:
			killed_by.emit(_shooter_peer_id)
			combat.force_die()
		_applying_server_health = false
	if not is_local and was_alive and new_health <= 0.0 and not is_downed:
		_teleport_pending = true # respawn lands elsewhere: reset buffer
	if not is_local and death_event_active and new_health > 0.0:
		_clear_death_event() # respawn: corpse ends, body is live again
	# Downed stays visible + hittable (finishing / revive target);
	# a death-event corpse stays visible but non-hittable (below).
	visible = new_health > 0.0 or is_downed or death_event_active
	if _shape != null:
		_shape.disabled = new_health <= 0.0 and not is_downed
	if world_model != null and world_model.hitboxes != null:
		world_model.hitboxes.set_active(new_health > 0.0 or is_downed)
	if net_manager != null:
		net_manager.player_health_updated.emit(peer_id, new_health)

# ---------------------------------------------------------------- RPCs
# Client -> server calls are "any_peer" (the caller is not the node's
# authority); server -> all calls are "any_peer" too, and their handlers
# only accept the server (sender id 1) — or 0 for direct test calls.

## Client -> server: my new state CLAIM. The server validates it
## against the sender's last validated position (state-aware
## speed/teleport caps in NetManager._server_accept_state) and
## relays only the accepted (possibly clamped) position plus the
## sanitized omnimovement state; a rejected teleport moves nothing.
## The sender may only move its OWN node.
@rpc("any_peer", "unreliable")
func _rpc_state_to_server(pos: Vector3, yaw: float, pitch: float,
		weapon_kind: int = -1, movement_state: int = -1,
		move_dir: Vector2 = Vector2.ZERO, speed: float = -1.0,
		seq: int = -1) -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var remote_sender := multiplayer.get_remote_sender_id()
	var sender := remote_sender
	if sender <= 0:
		sender = peer_id
	if sender != peer_id:
		return
	var verdict := net_manager._server_accept_state(sender, pos, yaw,
		pitch, weapon_kind, -1, movement_state, move_dir, speed, seq)
	# Phase A ack: seq + authoritative position back to the sender
	# ONLY (its local node has this same path), so it can correct
	# prediction drift. Sent for clamped/teleport-rejected claims
	# too — that ack is the correction. Never for stale/dead/
	# legacy verdicts, and never on a direct test call (no remote
	# sender to ack to).
	if bool(verdict.get("ack", false)) and remote_sender > 0:
		rpc_id(remote_sender, "_rpc_state_ack", seq,
			verdict["position"], String(verdict.get("reason", "")))
	if not bool(verdict.get("ok", false)):
		return
	var accepted: Vector3 = verdict["position"]
	_target_position = accepted
	_target_yaw = yaw
	_target_pitch = pitch
	_target_movement_state = int(verdict["movement_state"])
	_target_move_dir = verdict["move_dir"]
	_target_speed = float(verdict["speed"])
	_has_target = true
	rpc("_rpc_state", sender, accepted, yaw, pitch, weapon_kind,
		_target_movement_state, _target_move_dir, _target_speed, seq)
	# Killcam remote samples: the host records every client's
	# validated aim path from the same packets it relays.
	net_manager._feed_remote_sample(sender, accepted, yaw, pitch,
		weapon_kind)

## Server -> sender only: your state <seq> validated at
## <auth_position> (reason: accepted / clamped_speed /
## spawn_reset / teleport_rejected). The client measures its
## predicted position at that seq against this and applies the
## drift as a correction delta (NetManager.handle_state_ack).
## Only the server (sender 1, or 0 for direct test calls) may ack,
## and only our own local node consumes it.
@rpc("any_peer", "unreliable")
func _rpc_state_ack(seq: int, auth_position: Vector3,
		reason: String = "") -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	if net_manager == null or peer_id != net_manager.local_peer_id():
		return
	net_manager.handle_state_ack(seq, auth_position, reason)

## Client -> server: I threw a grenade from <origin> at <velocity>.
## Sender is the thrower; the server registers it (origin checked
## against the thrower's validated position) and acks the grenade
## id the explosion claim must later name. A direct call with no
## sender is not trusted.
@rpc("any_peer", "reliable")
func _rpc_grenade_throw_to_server(origin: Vector3, velocity: Vector3,
		kind: int = Grenade.Kind.FRAG, fuse_secs: float = -1.0) -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0 or sender != peer_id:
		return
	var grenade_id := net_manager.register_grenade_throw(sender, origin,
		velocity, -1, kind, fuse_secs)
	rpc_id(sender, "_rpc_grenade_registered", grenade_id)

## Client -> server: my non-frag equipment detonated here
## (Phase 6). Sender is the thrower; server validates against
## the tracked throw before broadcasting any effect.
@rpc("any_peer", "reliable")
func _rpc_equipment_detonation_to_server(grenade_id: int, kind: int,
		pos: Vector3) -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0 or sender != peer_id:
		return
	net_manager._handle_equipment_detonation(sender, grenade_id, kind, pos)

## Server -> this peer: validated flash/stun effect (Phase 6),
## duration computed by the host.
@rpc("any_peer", "reliable")
func _rpc_equipment_effect(kind: int, pos: Vector3, duration: float) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	if net_manager != null and peer_id == net_manager.local_peer_id():
		net_manager.equipment_effect.emit(kind, pos, duration)

## Server -> this peer: another player's smoke cloud (Phase 6).
@rpc("any_peer", "reliable")
func _rpc_smoke_cloud(pos: Vector3) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	if net_manager != null and peer_id == net_manager.local_peer_id():
		net_manager.smoke_cloud.emit(pos)

## Server -> thrower only: your grenade id (0 = registration refused).
@rpc("any_peer", "reliable")
func _rpc_grenade_registered(grenade_id: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	if net_manager != null:
		net_manager._on_grenade_registered(grenade_id)

## Weapon drops (Patrick 2026-12-21): client death -> server
## registers + broadcasts; pickup claim -> server validates.
@rpc("any_peer", "reliable")
func _rpc_weapon_drop_to_server(kind: int, mag: int, reserve: int,
		pos: Vector3) -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0 or sender != peer_id:
		return
	net_manager._server_register_drop(sender, kind, mag, reserve, pos)

@rpc("any_peer", "reliable")
func _rpc_weapon_drop(id: int, kind: int, mag: int, reserve: int,
		pos: Vector3) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	if net_manager != null and peer_id == net_manager.local_peer_id():
		net_manager._spawn_weapon_drop(id, kind, mag, reserve, pos)

@rpc("any_peer", "reliable")
func _rpc_weapon_pickup_to_server(id: int, left_kind: int,
		left_mag: int, left_reserve: int, pos: Vector3) -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0 or sender != peer_id:
		return
	net_manager._server_weapon_pickup(sender, id, left_kind,
		left_mag, left_reserve, pos)

@rpc("any_peer", "reliable")
func _rpc_weapon_drop_swap(id: int, kind: int, mag: int,
		reserve: int, claimant_peer: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	if net_manager != null and peer_id == net_manager.local_peer_id():
		net_manager._apply_weapon_drop_swap(id, kind, mag, reserve,
			claimant_peer)

## Server relay -> all: peer <peer_id> is at (pos, yaw, pitch) in
## omnimovement state <movement_state> moving <move_dir> at <speed>.
@rpc("any_peer", "unreliable")
func _rpc_state(relayed_peer_id: int, pos: Vector3, yaw: float, pitch: float,
		weapon_kind: int = -1, movement_state: int = -1,
		move_dir: Vector2 = Vector2.ZERO, speed: float = -1.0,
		seq: int = -1) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return # only the server relays state
	if net_manager == null or relayed_peer_id == net_manager.local_peer_id():
		return # our own echo; the local player is driven by input, not net
	# Phase A: unreliable relays can reorder; an older seq must
	# never overwrite newer puppet state. Legacy relays (seq -1)
	# keep the old last-arrival-wins behaviour.
	if seq >= 0:
		if seq <= _last_relay_seq:
			return
		_last_relay_seq = seq
	# Relayed state is server-sanitized already; sanitize again so a
	# direct/legacy call can never poison the puppet with NaN/huge
	# direction or an out-of-range state.
	var omni := TryHardsNetManager.sanitize_omni(movement_state, move_dir, speed)
	_target_position = pos
	_target_yaw = yaw
	_target_pitch = pitch
	_target_movement_state = int(omni["movement_state"])
	_target_move_dir = omni["move_dir"]
	_target_speed = float(omni["speed"])
	_has_target = true
	net_manager._update_registry_state(relayed_peer_id, pos, yaw, pitch,
		weapon_kind, _target_movement_state, _target_move_dir, _target_speed)
	# Killcam remote samples: clients record every other peer's
	# relayed aim path (host included) for a killer-POV replay.
	net_manager._feed_remote_sample(relayed_peer_id, pos, yaw, pitch,
		weapon_kind)

## Client -> server: I swapped weapons. Server applies it locally
## (its own puppet for this peer) and relays it to all.
@rpc("any_peer", "reliable")
func _rpc_swap_to_server(weapon_kind: int = -1) -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		sender = peer_id
	# The server tracks the sender's equipped gun for damage caps.
	net_manager._update_registry_weapon(sender, weapon_kind)
	apply_remote_swap()
	rpc("_rpc_swap", sender, weapon_kind)

## Server relay -> all: peer <relayed_peer_id> swapped weapons — play
## the draw on this puppet so the other phone sees the gun come from
## the back instead of appearing in the hands.
@rpc("any_peer", "reliable")
func _rpc_swap(relayed_peer_id: int, weapon_kind: int = -1) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return # only the server relays swaps
	if net_manager == null or relayed_peer_id == net_manager.local_peer_id():
		return # our own echo; the local draw is driven by our own swap
	net_manager._update_registry_weapon(relayed_peer_id, weapon_kind)
	apply_remote_swap()

## Server -> all: peer <peer_id>'s health is now new_health.
@rpc("any_peer", "reliable")
func _rpc_health(new_health: float, killed: bool, shooter_peer_id: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	apply_remote_health(new_health, killed, shooter_peer_id)

## Server -> all: full health state (Phase 4 armour/downed).
@rpc("any_peer", "reliable")
func _rpc_health_state(new_health: float, new_armor: float, new_downed: bool,
		killed: bool, shooter_peer_id: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	apply_remote_health(new_health, killed, shooter_peer_id, new_armor, new_downed)

## Client -> server: USE held near downed <target_peer_id> (revive
## heartbeat; server validates range/team/alive and channels).
@rpc("any_peer", "reliable")
func _rpc_revive_hold(target_peer_id: int) -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	net_manager._handle_revive_hold(sender, target_peer_id)

## Client -> server: my plate channel finished (bounded trust:
## server checks mode/armour/rate before granting armour).
@rpc("any_peer", "reliable")
func _rpc_plate_used() -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	net_manager._handle_plate_used(sender)

## Server -> all: peer <peer_id> has <new_kills> kills.
@rpc("any_peer", "reliable")
func _rpc_score(scored_peer_id: int, new_kills: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	kills = new_kills
	if net_manager != null:
		net_manager._update_registry_kills(scored_peer_id, new_kills)
		net_manager.score_updated.emit(scored_peer_id, new_kills)

## Any peer -> server: a damage CLAIM. The shooter is the RPC
## sender, full stop — <shooter_peer_id> is a legacy argument the
## server ignores (a client naming someone else changes nothing),
## and a direct call with no sender (sender 0) is not trusted.
## <damage>/<headshot> are advisory; the server validates <claim>
## and recomputes both (see NetManager.validate_damage_request).
@rpc("any_peer", "reliable")
func _rpc_damage_request(target_peer_id: int, damage: float, headshot: bool,
		_shooter_peer_id: int, claim: Dictionary = {}) -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	net_manager._handle_damage_request(target_peer_id, damage, headshot,
		sender, claim)

## Server -> shooter only: your shot landed (hitmarker + score feed).
## victim_peer_id names the player the shot killed (0 when it did not
## kill) — the client records the kill from this id.
@rpc("any_peer", "reliable")
func _rpc_hit_confirmed(damage: float, headshot: bool, killed: bool, victim_peer_id: int) -> void:
	if net_manager == null or peer_id != net_manager.local_peer_id():
		return
	net_manager.remote_hit_confirmed.emit(damage, headshot, killed, victim_peer_id)

## Client -> server: my health changed locally (grenade self-damage).
## Sender is the identity; the server bounds it (decrease-only).
@rpc("any_peer", "reliable")
func _rpc_report_health(new_health: float) -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	net_manager._handle_report_health(sender, new_health)

## Client -> server: I respawned, reset my health. Server only
## honours this for a player it believes is dead.
@rpc("any_peer", "reliable")
func _rpc_respawned() -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	net_manager._handle_respawned(sender)

## Client -> server: I fired a shot along origin->end (suppression
## relay). Sender is the shooter; the server validates origin/
## rate and recomputes near-miss from validated positions — the
## claimed segment alone never suppresses anyone. Unreliable:
## a dropped shot event loses one crack/tracer, never state.
@rpc("any_peer", "unreliable")
func _rpc_shot_to_server(origin: Vector3, end: Vector3,
		weapon_kind: int, hit_peer_id: int) -> void:
	if net_manager == null or not net_manager.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0 or sender != peer_id:
		return
	net_manager._handle_shot_event(sender, origin, end,
		weapon_kind, hit_peer_id)

## Server -> this peer: <shooter_peer_id> fired along origin->end;
## near_miss_dist >= 0 means the bullet passed that close to OUR
## eye (server-computed) and suppression applies locally.
@rpc("any_peer", "unreliable")
func _rpc_remote_shot(shooter_peer_id: int, origin: Vector3,
		end: Vector3, weapon_kind: int, near_miss_dist: float) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return # only the server relays shots
	if net_manager != null:
		net_manager._on_remote_shot(shooter_peer_id, origin, end,
			weapon_kind, near_miss_dist)

## Server -> all: this player died (params only — killer,
## attacker pos, headshot, weapon, impulse). Sent BEFORE the
## killing health update so corpses/killcam agree everywhere.
@rpc("any_peer", "reliable")
func _rpc_death_event(killer_peer_id: int, from_pos: Vector3,
		headshot: bool, weapon_kind: int, impulse: Vector3) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return # only the server declares deaths
	apply_death_event(killer_peer_id, from_pos, headshot,
		weapon_kind, impulse)

## Server -> all but the thrower: spawn the visual replica of a
## tracked throw (origin/velocity/kind/fuse params only). The
## thrower's own handler ignores it — they have the real body.
@rpc("any_peer", "reliable")
func _rpc_grenade_replica(grenade_id: int, thrower_peer_id: int,
		kind: int, origin: Vector3, velocity: Vector3,
		fuse_secs: float) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return # only the server relays throws
	if net_manager != null:
		net_manager._spawn_grenade_replica(grenade_id,
			thrower_peer_id, kind, origin, velocity, fuse_secs)

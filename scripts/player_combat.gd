## PlayerCombat — weapon state machine + shot pipeline driver
## (ENGINE-SPEC §4, Step 3).
##
## Gun stats come from GunData (resources/guns/*.tres, tuned by the
## loadout's attachments/perks). The weapon state machine
## (READY/FIRING/RELOADING/SWAPPING/SPRINTING_LOWERED/INSPECTING/
## EMPTY) gates fire: only READY/FIRING may shoot. Shots resolve
## through the shared ShotPipeline (spread cone + deterministic
## recoil pattern -> raycast -> zone/falloff/armor); client effects
## (tracer/flash/decal/casing/sound/hitmarker) play from the result
## and the shot_fired / hit_confirmed / damage_dealt signals.
##
## Input arrives ONLY as InputFrame buttons (Step 1); the direct
## methods remain the sim API (bots/netcode/demo/tests call them).
## Death/respawn/ADS talk to movement by signals, never by writing
## its internals. is_reloading/is_inspecting are kept as synced
## mirrors of the state for existing readers (viewmodel/tests).
class_name PlayerCombat
extends Node3D

enum WeaponState { READY, FIRING, RELOADING, SWAPPING, SPRINTING_LOWERED, INSPECTING, EMPTY }

const _ActionCancel = preload("res://scripts/action_cancel.gd")

signal ammo_changed(ammo_in_mag: int, mag_size: int)
signal weapon_changed(weapon_kind: int)
signal grenades_changed(grenades: int)
signal health_changed(health: float)
signal died
signal respawned
signal fired # legacy: viewmodel fire anim/flash hook
signal shot_fired(info: Dictionary) # §4: full shot result
signal hit_confirmed(damage: float, headshot: bool, killed: bool)
signal damage_dealt(victim_id: String, damage: float, zone: String, killed: bool)
signal kill_attributed(victim_id: String, weapon_kind: int)
signal score_changed(kills: int)
signal ads_changed(on: bool)
signal inspect_changed(on: bool)
signal weapon_state_changed(from_state: int, to_state: int)
signal mag_released # reload notify: mag out (ammo/sound/fire-lock)
signal mag_seated # reload notify: mag in, ammo refilled
signal shell_loaded(ammo: int) # tube reload: one shell in
signal pump_started # pump shotgun cycle OneShot began
## §6 hit feedback: damage taken + where it came from (direction
## indicator). from_pos is the attacker's world position.
signal damage_taken(amount: float, from_pos: Vector3)
# Health system (Phase 4): armour/plates/downed/revive.
signal armor_changed(armor: float, plates_carried: int)
signal downed
signal revived
signal plate_used

@export var movement: PlayerMovement:
	set(value):
		movement = value
		_bind_movement_signals()
@export var character_anim: Node
@export var viewmodel: Node3D # CoD VM variant
@export var muzzle: Node3D
@export var fps_camera: Camera3D
## §6 own WorldModel (hitbox exclusion + stance), wired by main.
var world_model: WorldModel = null
## Equipped loadout (suppressor check for §6 gunshot radius).
var loadout: Loadout = null
## Roster identity for spawn protection + kill attribution
## (§7: bots run this same combat; the local player is "local",
## a bot sets its roster id, e.g. "bot-1").
var roster_id := "local"
## Local player hears own gun/reload in 2D; a bot's sounds are
## world events (positional + §6 hearing radius for other bots).
var is_local_player := true
## Respawn teleports to a random spawn (local player; main then
## overrides with the match pick). Bots revive in place and the
## MatchController's respawn_ready moves them to its pick.
var respawn_teleport := true

var current_weapon: int = WeaponDefs.WeaponKind.AK
var previous_weapon: int = WeaponDefs.WeaponKind.MP5
## Gun Game: the ladder owns the weapon — swap + ground pickup are
## locked out, main force-equips each rung (force_equip).
var weapon_locked := false
var ammo_in_mag := 30
var reserve_ammo := -1 # -1 = unlimited (stock guns); finite when GunData caps it
var grenades := 1 # count of the equipped equipment kind (Phase 6)
var equipment_kind: int = Grenade.Kind.FRAG
var arc_preview_enabled := true # settings toggle (Phase 6)
var health := GameConfig.MAX_HEALTH
# Flash/stun state (Phase 6): timers in seconds. Flash drives
# the local whiteout + audio muffle and blinds bot perception;
# stun slows movement and turning via movement multipliers.
var flash_left := 0.0
var flash_total := 0.0
var stun_left := 0.0
var stun_total := 0.0
# Cook state: pin pulled, fuse burning in the hand.
var cooking := false
var cook_elapsed := 0.0
var _cook_tick_left := 0.0
var _lunge_cooldown := 0.0
var _pending_melee: Dictionary = {} # {damage, stab, timer}
# --- Health system (Patrick 2026-12-20 Phase 4) ---
# Mode from settings (main/bot wiring): REGEN default / PLATES /
# BOTH / OFF (TryHardsSettings.HEALTH_*). Regen: CODM-style, starts
# REGEN_DELAY_SECS after last damage, REGEN_RATE HP/s. Plates:
# BS-style, one plate = +PLATE_ARMOR armour (absorbs damage first),
# MAX_ARMOR worn cap, channelled use, carried inventory + pickups.
# Downed: lethal damage downs instead of killing ONLY when a
# reviver can exist (can_be_downed, set by match wiring: local
# player with bots present, bots in a match, LAN players) and the
# hit is not massive overkill; bleed timer then runs, revive hold
# by a teammate/bot brings them back at REVIVE_HEALTH, bleed-out
# or finishing damage kills. Direct-constructed combat (tests,
# dummies) keeps instant death exactly as before.
var health_mode := TryHardsSettings.HEALTH_REGEN
static var shared_health_mode := TryHardsSettings.HEALTH_REGEN
var armor := 0.0
var plates_carried := 0
var is_downed := false
var bleed_left := 0.0
var can_be_downed := false
var team_id := 0 # 0 = FFA/no team; revive needs same team or training-medic exception
var is_bot_medic := false # bots may revive the local player (training)
var server_health_authority := false # LAN: server owns regen/bleed/armour; local tick mirrors only
const REGEN_DELAY_SECS := 4.0
const REGEN_RATE := 25.0 # HP/s once regen starts
const PLATE_ARMOR := 50.0
const MAX_ARMOR := 100.0
const MAX_PLATES_CARRIED := 5
const PLATE_USE_SECS := 1.6
const BLEED_SECS := 20.0
const REVIVE_SECS := 3.0
const REVIVE_HEALTH := 50.0
const REVIVE_RANGE_M := 2.6
const DOWNED_OVERKILL := 200.0 # single hit at/above this = instant death, no downed
var _since_damage := 99.0
var _plate_channel := -1.0 # >=0 = seconds left plating up
var _revive_target: PlayerCombat = null
var revive_progress := 0.0 # 0..1 on the current revive channel (HUD)
var _being_revived_by: PlayerCombat = null
# --- Suppression (Patrick 2026-12-20 Phase 5) ---
# Bullets passing within SUPPRESSION_RADIUS_M of the eye build
# suppression 0..1: local player gets the grey vignette wash +
# crack + shake (TouchUI/AudioManager), everyone (bots included)
# takes a spread penalty while suppressed, so pinning fire is
# real. Decays after a short hold. Intensity from settings
# (0 = off); shared default mirrors the health-mode pattern.
const SUPPRESSION_RADIUS_M := 1.25
const SUPPRESSION_HOLD_SECS := 0.35
const SUPPRESSION_DECAY_PER_SEC := 0.40
const SUPPRESSION_SPREAD_DEG := 1.6 # at full suppression, hip
var suppression := 0.0
var suppression_intensity := 1.0
static var shared_suppression_intensity := 1.0
var _suppression_hold := 0.0
var near_miss_count := 0 # diagnostics/tests
var last_near_miss_dist := -1.0

## Eye point for near-miss geometry (camera when wired).
func eye_position() -> Vector3:
	if fps_camera != null:
		return fps_camera.global_position
	if movement != null:
		return movement.global_position + Vector3.UP * 1.55
	return global_position + Vector3.UP * 1.55

## A bullet passed `dist` metres from the eye. Returns the
## suppression added (0 when off/dead/out of radius).
func register_near_miss(dist: float, _from_pos: Vector3 = Vector3.ZERO,
		_weapon_kind: int = -1) -> float:
	if is_dead or is_downed or suppression_intensity <= 0.0:
		return 0.0
	if dist < 0.0 or dist > SUPPRESSION_RADIUS_M:
		return 0.0
	var closeness := clampf(1.0 - dist / SUPPRESSION_RADIUS_M, 0.0, 1.0)
	var added := (0.18 + 0.50 * closeness) * suppression_intensity
	suppression = clampf(suppression + added, 0.0, 1.0)
	_suppression_hold = SUPPRESSION_HOLD_SECS
	near_miss_count += 1
	last_near_miss_dist = dist
	add_screen_shake(0.05 + 0.13 * closeness)
	if is_local_player:
		AudioManager.play_near_miss_crack(closeness)
	return added

## Direct suppression (explosions): no crack, caller shakes.
func add_suppression(amount: float) -> void:
	if is_dead or suppression_intensity <= 0.0 or amount <= 0.0:
		return
	suppression = clampf(suppression + amount * suppression_intensity, 0.0, 1.0)
	_suppression_hold = SUPPRESSION_HOLD_SECS

func tick_suppression(delta: float) -> void:
	if delta <= 0.0:
		return
	_suppression_hold -= delta
	if _suppression_hold <= 0.0 and suppression > 0.0:
		suppression = maxf(0.0, suppression - SUPPRESSION_DECAY_PER_SEC * delta)

## Screen-shake feed (explosion/near-miss/damage; landing is
## movement's own). Trauma lives in PlayerMovement.
func add_screen_shake(amount: float) -> void:
	if movement != null:
		movement.add_trauma(amount)

## --- Equipment (Phase 6) ---
func equipment_name() -> String:
	return Grenade.name_for_kind(equipment_kind)

## Switch equipped kind. refill grants the spawn count (loadout /
## settings change); without it the carried count carries over,
## capped at the new kind's max.
func set_equipment(p_kind: int, refill: bool = false) -> void:
	if not Grenade.is_valid_kind(p_kind):
		return
	equipment_kind = p_kind
	if refill:
		grenades = Grenade.SPAWN_COUNTS[p_kind]
	else:
		grenades = mini(grenades, Grenade.MAX_COUNTS[p_kind])
	grenades_changed.emit(grenades)

## Walk-over equipment pickup: same kind tops up to the cap;
## a different kind is taken only with empty hands (never
## silently swaps the loadout choice away).
func pickup_equipment(p_kind: int) -> bool:
	if is_dead or not Grenade.is_valid_kind(p_kind):
		return false
	if p_kind == equipment_kind:
		if grenades >= Grenade.MAX_COUNTS[p_kind]:
			return false
		grenades += 1
	elif grenades <= 0:
		equipment_kind = p_kind
		grenades = 1
	else:
		return false
	grenades_changed.emit(grenades)
	_play_pickup_reach()
	return true

func _play_pickup_reach() -> void:
	if viewmodel != null and viewmodel.has_method("play_pickup_reach"):
		viewmodel.play_pickup_reach()

## Weapon pickup (Patrick 2026-12-21): swap the gun in hand for
## a dropped one, ammo carried. Same kind = ammo top-up only
## (returns {} so the pickup stays). Returns the swapped-out
## gun {kind, mag, reserve} for the pickup to become, or {}.
func pickup_weapon(p_kind: int, p_mag: int, p_reserve: int) -> Dictionary:
	if weapon_locked:
		return {}
	if is_dead or is_downed or not GunData.GUN_PATHS.has(p_kind):
		return {}
	if p_kind == current_weapon:
		# Top up reserve from the dropped gun; pickup stays.
		if reserve_ammo >= 0 and p_reserve > 0:
			reserve_ammo += p_reserve
		return {}
	if not _apply_action_cancel("swap"):
		return {}
	_cancel_pump()
	var dropped := {"kind": current_weapon, "mag": ammo_in_mag,
		"reserve": reserve_ammo}
	# Stash the outgoing gun's state under its kind is wrong here:
	# it leaves our hands entirely (it is the ground pickup now).
	ammo_by_weapon.erase(current_weapon)
	reserve_by_weapon.erase(current_weapon)
	current_weapon = p_kind
	var gun := current_gun()
	ammo_in_mag = clampi(p_mag, 0, gun.mag_size + 1)
	reserve_ammo = p_reserve
	fire_mode = int(fire_mode_by_weapon.get(current_weapon,
		gun.default_fire_mode()))
	_shot_index = 0
	_recoil_offset = Vector2.ZERO
	_bloom_deg = 0.0
	_draw_timer = clampf(gun.swap_time_secs, 0.5, 0.65) \
		* (0.5 if quick_switch else 1.0)
	_set_weapon_state(WeaponState.SWAPPING)
	ammo_changed.emit(ammo_in_mag, gun.mag_size)
	weapon_changed.emit(current_weapon)
	if character_anim != null and character_anim.has_method("play_swap"):
		character_anim.play_swap()
	if world_model != null and world_model.has_method("set_weapon_id"):
		world_model.set_weapon_id(gun.gun_id)
	_play_pickup_reach()
	return dropped

## Gun Game rung equip: instant ladder weapon, full mag + reserve,
## no secondary to swap to. Knife rung = melee only (try_fire
## swings); the held-gun viewmodel stays, exactly like the shipped
## melee-while-holding-a-gun swing in every other mode.
func force_equip(p_kind: int) -> void:
	current_weapon = p_kind
	previous_weapon = p_kind
	ammo_by_weapon.clear()
	reserve_by_weapon.clear()
	fire_mode_by_weapon.clear()
	_cancel_pump()
	if p_kind == WeaponDefs.WeaponKind.KNIFE:
		ammo_in_mag = 0
		reserve_ammo = 0
	else:
		var gun := current_gun()
		ammo_in_mag = gun.mag_size
		reserve_ammo = gun.reserve_cap
		fire_mode = gun.default_fire_mode()
	_shot_index = 0
	_recoil_offset = Vector2.ZERO
	_bloom_deg = 0.0
	_draw_timer = 0.35
	_set_weapon_state(WeaponState.SWAPPING)
	ammo_changed.emit(ammo_in_mag,
		0 if p_kind == WeaponDefs.WeaponKind.KNIFE else current_gun().mag_size)
	weapon_changed.emit(current_weapon)
	if character_anim != null and character_anim.has_method("play_swap"):
		character_anim.play_swap()
	if world_model != null and world_model.has_method("set_weapon_id") \
			and GunData.GUN_PATHS.has(p_kind):
		world_model.set_weapon_id(current_gun().gun_id)

## Nearest dropped gun in USE range, or null (HUD prompt + tap).
func weapon_pickup_candidate() -> WeaponPickup:
	if is_dead or is_downed or not is_inside_tree():
		return null
	return WeaponPickup.nearest(get_tree(), global_position)

## --- Flash / stun (Phase 6) ---
func is_flashed() -> bool:
	return flash_left > 0.05

func is_stunned() -> bool:
	return stun_left > 0.05

## Whiteout alpha for the HUD: full while >0.9 s remains, then
## fades. 0 when not flashed.
func flash_alpha() -> float:
	if flash_left <= 0.0:
		return 0.0
	return clampf(flash_left / 0.9, 0.0, 1.0)

## Stun strength 0..1 (full until the last 2 s, then easing).
func stun_strength() -> float:
	return clampf(stun_left / 2.0, 0.0, 1.0)

func apply_flash(duration: float) -> void:
	if is_dead or duration <= 0.0:
		return
	flash_left = maxf(flash_left, duration)
	flash_total = maxf(flash_total, flash_left)
	if is_ads:
		toggle_ads(false)

func apply_stun(duration: float) -> void:
	if is_dead or duration <= 0.0:
		return
	stun_left = maxf(stun_left, duration)
	stun_total = maxf(stun_total, stun_left)

func tick_flash_stun(delta: float) -> void:
	if delta <= 0.0:
		return
	if flash_left > 0.0:
		flash_left = maxf(0.0, flash_left - delta)
		if flash_left <= 0.0:
			flash_total = 0.0
	if stun_left > 0.0:
		stun_left = maxf(0.0, stun_left - delta)
		if stun_left <= 0.0:
			stun_total = 0.0
	# Writes only on change (perf-cpu-dec23): this ran every
	# _process of every combatant, rewriting multipliers and —
	# for the local player — the muffle filter cutoff (pow +
	# AudioServer property) even with no flash/stun active.
	if movement != null:
		var s := stun_strength()
		var speed_mult := 1.0 - 0.55 * s
		if movement.external_speed_mult != speed_mult:
			movement.external_speed_mult = speed_mult
			movement.external_look_mult = 1.0 - 0.60 * s
	if is_local_player:
		var muffle := clampf(flash_left / 1.5, 0.0, 1.0) * 0.9
		if muffle != _last_muffle:
			_last_muffle = muffle
			AudioManager.set_muffle(muffle)

## Closest distance from point p to segment a-b (+ segment t).
static func segment_point_closest(a: Vector3, b: Vector3, p: Vector3) -> Dictionary:
	var ab := b - a
	var len2 := ab.length_squared()
	var t := 0.0
	if len2 > 0.000001:
		t = clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	var closest := a + ab * t
	return {"dist": closest.distance_to(p), "t": t, "point": closest}

## After a shot resolves: every other combatant whose eye the
## bullet passed close to (but did not hit) is suppressed.
## LAN remote puppets are not combatants: their near-miss runs
## through the shot event relay (_report_shot_event -> server
## recomputes from validated positions -> targeted suppression
## event), never from a client-claimed distance.
func _notify_near_misses(origin: Vector3, end: Vector3, hit_collider: Object) -> void:
	if not is_inside_tree():
		return
	var victim := _combat_for_collider(hit_collider)
	for node in get_tree().get_nodes_in_group("combatants"):
		var c := node as PlayerCombat
		if c == null or c == self or c == victim or c.is_dead or c.is_downed:
			continue
		var eye := c.eye_position()
		if origin.distance_to(eye) < 2.0:
			continue # point-blank muzzle, not a passing bullet
		var near := segment_point_closest(origin, end, eye)
		if float(near["t"]) <= 0.01:
			continue # behind the shooter
		if float(near["dist"]) <= SUPPRESSION_RADIUS_M:
			c.register_near_miss(float(near["dist"]), origin, current_weapon)

## The PlayerCombat a collider belongs to, or null.
func _combat_for_collider(collider: Object) -> PlayerCombat:
	if collider == null:
		return null
	if collider is Hitbox:
		var target: Node = (collider as Hitbox).damage_target
		if target is PlayerCombat:
			return target as PlayerCombat
		if target is BotController:
			return (target as BotController).combat
		collider = (collider as Hitbox).owner_body
	if collider is BotController:
		return (collider as BotController).combat
	if collider is Node:
		for child in (collider as Node).get_children():
			if child is PlayerCombat:
				return child as PlayerCombat
	return null

func regen_enabled() -> bool:
	return health_mode == TryHardsSettings.HEALTH_REGEN \
		or health_mode == TryHardsSettings.HEALTH_BOTH

func plates_enabled() -> bool:
	return health_mode == TryHardsSettings.HEALTH_PLATES \
		or health_mode == TryHardsSettings.HEALTH_BOTH

## Apply the settings health mode + spawn armour/plates for it.
## Called on spawn/respawn and when the setting changes mid-match
## (armour is topped to the mode's spawn state only on respawn;
## a mid-match switch keeps current armour, grants carried plates
## so PLATES is usable immediately).
func set_health_mode(mode: int, fresh_spawn: bool = false) -> void:
	health_mode = clampi(mode, TryHardsSettings.HEALTH_REGEN, TryHardsSettings.HEALTH_OFF)
	if plates_enabled():
		if fresh_spawn:
			armor = PLATE_ARMOR
			plates_carried = 2
		elif plates_carried <= 0 and armor <= 0.0:
			plates_carried = 2
	else:
		armor = 0.0
		plates_carried = 0
		_plate_channel = -1.0
	armor_changed.emit(armor, plates_carried)

func pickup_plate() -> bool:
	if not plates_enabled() or is_dead or plates_carried >= MAX_PLATES_CARRIED:
		return false
	plates_carried += 1
	armor_changed.emit(armor, plates_carried)
	_play_pickup_reach()
	return true

## Start plating up (channel). Returns false when it cannot start.
func use_plate() -> bool:
	if not plates_enabled() or is_dead or is_downed or _plate_channel >= 0.0:
		return false
	if plates_carried <= 0 or armor >= MAX_ARMOR:
		return false
	_plate_channel = PLATE_USE_SECS
	return true

func plate_channel_frac() -> float:
	return 0.0 if _plate_channel < 0.0 else 1.0 - _plate_channel / PLATE_USE_SECS

## Can this combat revive `target` right now (alive, in range,
## teammate or training-medic exception)?
func can_revive(target: PlayerCombat) -> bool:
	if target == null or target == self or is_dead or is_downed:
		return false
	if not target.is_downed or target.is_dead:
		return false
	if global_position.distance_to(target.global_position) > REVIVE_RANGE_M:
		return false
	return revive_eligible(target)

## Team/medic eligibility ignoring range (bot medic pathing).
func revive_eligible(target: PlayerCombat) -> bool:
	if target == null or target == self or is_dead or is_downed:
		return false
	if not target.is_downed or target.is_dead:
		return false
	if team_id != 0 and team_id == target.team_id:
		return true
	# Training exceptions (no TDM yet): a bot medic revives the
	# local player, and the local player may revive a downed bot.
	if is_bot_medic and target.is_local_player:
		return true
	if is_local_player and not target.is_local_player:
		return true
	return false

## Nearest downed combatant this combat could revive, or null.
func revive_candidate() -> PlayerCombat:
	if not is_inside_tree():
		return null
	var best: PlayerCombat = null
	var best_d := REVIVE_RANGE_M
	for node in get_tree().get_nodes_in_group("combatants"):
		var c := node as PlayerCombat
		if c != null and can_revive(c):
			var d := global_position.distance_to(c.global_position)
			if d < best_d:
				best_d = d
				best = c
	return best

## Hold-to-revive tick: call every frame USE is held (player) or
## the bot brain channels. Progress resets when the channel breaks.
func revive_tick(delta: float) -> bool:
	var target := revive_candidate()
	if target == null:
		revive_progress = 0.0
		_revive_target = null
		return false
	if target != _revive_target:
		_revive_target = target
		revive_progress = 0.0
	target._being_revived_by = self
	revive_progress += delta / REVIVE_SECS
	if revive_progress >= 1.0:
		revive_progress = 0.0
		_revive_target = null
		target.complete_revive()
		return true
	return false

func complete_revive() -> void:
	if not is_downed or is_dead:
		return
	is_downed = false
	bleed_left = 0.0
	_being_revived_by = null
	health = REVIVE_HEALTH
	_since_damage = 0.0 # regen delay restarts from revive
	if movement != null:
		movement.revive()
	health_changed.emit(health)
	revived.emit()

## Net mirror entry points (server-authoritative LAN health).
func force_downed(bleed_secs: float = BLEED_SECS) -> void:
	if is_dead or is_downed:
		return
	_enter_downed()
	bleed_left = bleed_secs

func force_revived(new_health: float) -> void:
	is_downed = false
	bleed_left = 0.0
	health = clampf(new_health, 1.0, GameConfig.MAX_HEALTH)
	if movement != null:
		movement.revive()
	health_changed.emit(health)
	revived.emit()

func force_die() -> void:
	if not is_dead:
		_die()

func _enter_downed() -> void:
	is_downed = true
	bleed_left = BLEED_SECS
	health = 0.0
	_plate_channel = -1.0
	_burst_remaining = 0
	_cancel_reload()
	if is_ads:
		toggle_ads(false)
	if movement != null:
		movement.enter_downed()
	health_changed.emit(health)
	downed.emit()
var kills := 0
var deaths := 0
var shots := 0
var hits := 0
var ammo_by_weapon: Dictionary = {}
var reserve_by_weapon: Dictionary = {}
var fire_mode_by_weapon: Dictionary = {}
## Loadout-tuned GunData per kind (empty = stock .tres).
var tuned_guns: Dictionary = {}
## Derived WeaponResource view per kind (main/viewmodel compat).
var tuned_resources: Dictionary = {}
var weapon_state: int = WeaponState.READY
var fire_mode: int = GunData.FireMode.AUTO
## Deterministic spread seed base (same seed + shot = same ray).
var shot_seed := 1

func accuracy() -> float:
	if shots <= 0:
		return 0.0
	return float(hits) / float(shots)

## §6: suppressor equipped on the current gun (gunsmith muzzle slot)?
func is_suppressed() -> bool:
	return TryHardsItemDB.is_suppressed(loadout, current_weapon)

## This player's replicated state (§6/§8 snapshot). Step 7 sends
## this; offline it is the same struct bots/remotes drive from.
func make_snapshot(time: float) -> PlayerSnapshot:
	var snap := PlayerSnapshot.new()
	snap.time = time
	snap.weapon_id = current_gun().gun_id if current_gun() != null else ""
	snap.weapon_state = weapon_state
	snap.ads = is_ads
	snap.alive = not is_dead
	snap.health = int(health)
	snap.armor = int(armor)
	snap.downed = is_downed
	snap.outfit_id = loadout.outfit_id if loadout != null else "default"
	if movement != null:
		snap.position = movement.global_position
		snap.yaw = movement.rotation.y
		snap.pitch = movement.view_rig.rotation.x if movement.view_rig != null else 0.0
		snap.speed = movement.speed
		snap.lean = movement.lean_effective # wall-clamped: remotes see the lean that actually happened
		var vel_local: Vector3 = movement.transform.basis.inverse() \
			* Vector3(movement.velocity.x, 0.0, movement.velocity.z)
		snap.move_dir = Vector2(vel_local.x, -vel_local.z)
		match movement.state:
			PlayerMovement.State.CROUCH_IDLE, PlayerMovement.State.CROUCH_WALK:
				snap.movement_state = CharacterAnimation.RemoteState.CROUCH
				snap.stance = PlayerSnapshot.Stance.CROUCH
			PlayerMovement.State.SLIDE:
				snap.movement_state = CharacterAnimation.RemoteState.SLIDE
				snap.stance = PlayerSnapshot.Stance.SLIDE
			PlayerMovement.State.PRONE, PlayerMovement.State.DOWNED:
				snap.movement_state = CharacterAnimation.RemoteState.PRONE
				snap.stance = PlayerSnapshot.Stance.PRONE
			PlayerMovement.State.AIR:
				snap.movement_state = CharacterAnimation.RemoteState.JUMP
			PlayerMovement.State.MANTLE:
				snap.movement_state = CharacterAnimation.RemoteState.MANTLE
			PlayerMovement.State.LADDER:
				snap.movement_state = CharacterAnimation.RemoteState.LADDER
				snap.ladder_dir = 1 if movement.velocity.y >= 0.0 else -1
			PlayerMovement.State.DEAD:
				snap.movement_state = CharacterAnimation.RemoteState.DEAD
				snap.stance = PlayerSnapshot.Stance.PRONE
			_:
				snap.movement_state = CharacterAnimation.RemoteState.MOVE \
					if movement.speed >= 0.1 else CharacterAnimation.RemoteState.IDLE
	return snap

## §6 gunshot sound kind for the current gun (radius differs).
func gunshot_sound_kind() -> String:
	# Per-gun world sound (far layer of that gun's real recording);
	# suppressed keeps the short radius kind.
	return "gunshot_suppressed" if is_suppressed() else "gunshot_" + current_gun().gun_id

## Shot-ray exclusions: own movement capsule + own hitboxes, so the
## shooter never hits themselves (§6).
func shot_exclude_rids() -> Array:
	var exclude: Array = []
	if movement != null:
		exclude.append(movement.get_rid())
	if world_model != null and world_model.hitboxes != null:
		for rid in world_model.hitboxes.rids():
			exclude.append(rid)
	return exclude

## Aim-assist target provider (audit 2026-12-19: the assist math
## was wired in TouchUI but this method never existed, so the
## assist was inert in game). Directions from the fps camera to
## each live enemy's chest hitbox, within SHOT_RANGE, roughly in
## front of the camera, with a clear world LOS ray to the chest —
## an enemy behind a wall must not magnetise the crosshair.
## Source is the "hitbox" group (bots + remote players both carry
## chest hitboxes; dummies have none), deduped by owner body.
## Cached ~30 Hz: TouchUI asks on every look-drag event.
const AIM_ASSIST_CACHE_SECS := 1.0 / 30.0
const AIM_ASSIST_CONE_DEG := 30.0 # magnet is 8 deg; 30 = headroom
var _aim_dirs_cache: Array = []
var _aim_dirs_cache_msec := -100000

func visible_target_dirs() -> Array:
	if fps_camera == null or is_dead or not is_inside_tree():
		return []
	var now := Time.get_ticks_msec()
	if now - _aim_dirs_cache_msec < int(AIM_ASSIST_CACHE_SECS * 1000.0):
		return _aim_dirs_cache
	_aim_dirs_cache_msec = now
	var out: Array = []
	var eye := fps_camera.global_position
	var fwd: Vector3 = -fps_camera.global_transform.basis.z
	var space := get_world_3d().direct_space_state
	var seen: Dictionary = {}
	for node in get_tree().get_nodes_in_group("hitbox"):
		var box := node as Hitbox
		if box == null or box.zone != "chest":
			continue
		var owner_body: Node = box.owner_body
		if owner_body == null or seen.has(owner_body.get_instance_id()):
			continue
		seen[owner_body.get_instance_id()] = true
		# Never assist onto ourselves (own TPS hitboxes).
		if owner_body == movement or box.damage_target == self:
			continue
		# Live only: dead bots/remotes keep their hitboxes in tree.
		var dt: Node = box.damage_target
		if dt != null:
			if "is_dead" in dt and bool(dt.get("is_dead")):
				continue
			if "health" in dt and float(dt.get("health")) <= 0.0:
				continue
		var chest := box.global_position
		var to: Vector3 = chest - eye
		var dist := to.length()
		if dist < 0.5 or dist > GameConfig.SHOT_RANGE:
			continue
		var dir: Vector3 = to / dist
		if rad_to_deg(fwd.angle_to(dir)) > AIM_ASSIST_CONE_DEG:
			continue
		# Obstruction: world-only ray to the chest; cover in front
		# of the chest (beyond a small tolerance for the hitbox
		# sitting proud of the body) blocks the assist.
		var query := PhysicsRayQueryParameters3D.create(eye, chest)
		query.collision_mask = 1 # world only, same as bot LOS
		query.collide_with_areas = false
		var exclude: Array[RID] = []
		if movement != null:
			exclude.append(movement.get_rid())
		if owner_body is CollisionObject3D:
			exclude.append((owner_body as CollisionObject3D).get_rid())
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if not hit.is_empty() \
				and eye.distance_to(hit["position"]) < dist - 0.35:
			continue
		if EffectsManager.smoke_blocks_segment(eye, chest):
			continue # smoke blocks aim assist too (Phase 6)
		out.append(dir)
	_aim_dirs_cache = out
	return out

var is_dead := false
var is_reloading := false # mirror of weapon_state == RELOADING
var is_ads := false
# Button modes (Phase 2, main._apply_settings writes these;
# defaults = current behaviour).
var fast_throw := false # grenade tap = full-power throw
var quick_switch := false # swap draw time halved
var reload_interrupts_ads := false # reload start drops ADS
var _ads_suppressed := false # reload cut ADS; wait for ADS release
var is_inspecting := false # mirror of weapon_state == INSPECTING
var _inspect_timer := 0.0
var tracer_pool: TracerPool = null
var effects: EffectsManager = null
var match_controller: MatchController = null
@export var respawn_delay_secs: float = GameConfig.RESPAWN_DELAY_SECS
var last_hit_victim_id: String = ""
var last_hit_victim_name: String = ""
## Last confirmed hit's zone/armour for hit-feedback audio
## (main reads these in the hit_confirmed handler, same stack).
var last_hit_zone: String = "torso"
var last_hit_armored: bool = false
var last_hit_armour_broken: bool = false

var _fire_timer := 0.0
var _reload_timer := 0.0
const RELOAD_MAG_SEAT_FRAC := 0.80
const RELOAD_MAG_RELEASE_FRAC := 0.25
var _reload_secs_total := 0.0
var _reload_refilled := false
var _reload_released := false
var _reload_ammo_snapshot := 0 # exact mag state if interrupted pre-seat
# Shotgun cycle / tube reload (Mega wiring 2026-12-21).
var _pump_timer := 0.0 # >0 while the pump rack OneShot runs
var _needs_chamber_by_weapon: Dictionary = {} # kind -> bool
var _shell_timer := 0.0 # countdown to the next shell insert
var _reload_was_empty := false # shell reload started from empty
var _draw_timer := 0.0
var _melee_timer := 0.0
var _slide_melee_queued: Dictionary = {} # {damage, secs, stab} waiting for full slide/contact or exit
var _yy_cooldown := 0.0
var _yy_fire_delay := 0.0
var _sprint_out_timer := 0.0
var _sprint_was_tac := false # tac sprint-out is slower (below)
## BO6 sprint-to-fire differential (2026-12-21): leaving regular
## sprint costs the gun's sprint_out_time_secs; leaving TAC sprint
## (gun fully lowered, one-handed) costs 1.6x + 40 ms — tac is a
## rotation tool, not a free entry. Pure + testable.
static func sprint_out_secs(base_secs: float, was_tac: bool) -> float:
	return base_secs * 1.6 + 0.04 if was_tac else base_secs
var _last_swap_time := -10.0
var _respawn_timer := 0.0
var _last_input_count := -1
var _ads_desired := false
var _grenade_press_tick := -1
var _stock_guns: Dictionary = {}
# Spray state: deterministic pattern index + accumulated offset/bloom.
var _shot_index := 0
var _recoil_offset := Vector2.ZERO # degrees (pitch, yaw), ray-only remainder
# Seconds spent recovering in the current spray: the x input to the
# gun's recovery curve (constant on shipped guns = the old flat rate).
var _recoil_recovery_elapsed := 0.0
# Share of each pattern step that kicks the CAMERA instead of the
# ray (local player only; bots keep the full ray offset). Total
# climb = camera share + ray remainder = the pattern, unchanged.
const CAMERA_RECOIL_SHARE := 0.7
var _bloom_deg := 0.0
var _trigger_held := false
var _burst_remaining := 0
var _burst_cooldown := 0.0
var _since_last_shot := 99.0

func _ready() -> void:
	add_to_group("combatants")
	suppression_intensity = shared_suppression_intensity
	set_health_mode(shared_health_mode, true)
	ammo_in_mag = current_gun().mag_size
	reserve_ammo = current_gun().reserve_cap
	fire_mode = current_gun().default_fire_mode()
	_bind_movement_signals()

func _bind_movement_signals() -> void:
	if movement == null:
		return
	if not died.is_connected(movement.on_combat_died):
		died.connect(movement.on_combat_died)
	if not respawned.is_connected(movement.on_combat_respawned):
		respawned.connect(movement.on_combat_respawned)
	if not ads_changed.is_connected(movement.set_ads_active):
		ads_changed.connect(movement.set_ads_active)

## The GunData in hand: loadout-tuned if present, else stock .tres.
func current_gun() -> GunData:
	return gun_for_kind(current_weapon)

func gun_for_kind(kind: int) -> GunData:
	if tuned_guns.has(kind):
		return tuned_guns[kind]
	if not _stock_guns.has(kind):
		_stock_guns[kind] = GunData.load_for_kind(kind)
	return _stock_guns[kind]

## Legacy stat dict view (HUD/tests), derived from GunData.
func _def() -> Dictionary:
	return WeaponDefs.dict_for_gun(current_gun())

func apply_loadout(p_loadout: Loadout) -> void:
	loadout = p_loadout
	tuned_guns.clear()
	tuned_resources.clear()
	if loadout == null:
		return
	current_weapon = loadout.primary_kind
	previous_weapon = loadout.secondary_kind
	set_equipment(loadout.equipment_kind, true)
	for kind in [loadout.primary_kind, loadout.secondary_kind]:
		var gun: GunData = loadout.effective_gun_data(kind)
		if gun != null:
			tuned_guns[kind] = gun
			tuned_resources[kind] = WeaponResource.from_gun_data(gun, kind)
	ammo_by_weapon.clear()
	reserve_by_weapon.clear()
	fire_mode_by_weapon.clear()
	ammo_in_mag = current_gun().mag_size
	reserve_ammo = current_gun().reserve_cap
	fire_mode = current_gun().default_fire_mode()
	_set_weapon_state(WeaponState.READY)

## Weapon SM transition: single writer, mirrors + signal.
func _set_weapon_state(to_state: int) -> void:
	if weapon_state == to_state:
		return
	var from_state := weapon_state
	weapon_state = to_state
	is_reloading = to_state == WeaponState.RELOADING
	is_inspecting = to_state == WeaponState.INSPECTING
	weapon_state_changed.emit(from_state, to_state)

func _process(delta: float) -> void:
	_fire_timer -= delta
	_melee_timer -= delta
	_yy_cooldown -= delta
	_yy_fire_delay -= delta
	_sprint_out_timer -= delta
	_burst_cooldown -= delta
	_since_last_shot += delta
	# Recoil/bloom recovery (§4): offset decays at the gun's rate;
	# spray index resets once recovered.
	var gun := current_gun()
	if _recoil_offset.length() > 0.0 and _since_last_shot > gun.interval_secs():
		var rate: float = gun.recoil_recovery_rate_at(_recoil_recovery_elapsed)
		_recoil_offset = RecoilCurves.recovery_step(_recoil_offset, rate, delta)
		_recoil_recovery_elapsed += delta
		if _recoil_offset.length() <= 0.001:
			_recoil_offset = Vector2.ZERO
			_shot_index = 0
			_recoil_recovery_elapsed = 0.0
	if _bloom_deg > 0.0 and _since_last_shot > gun.interval_secs():
		_bloom_deg = maxf(0.0, _bloom_deg - gun.bloom_recovery_deg_per_sec * delta)
	# Burst continuation: burst shots fire on cadence even if the
	# trigger was released mid-burst.
	if _burst_remaining > 0 and _fire_timer <= 0.0 and can_fire():
		_fire_one_shot()
	if _pump_timer > 0.0:
		_pump_timer -= delta
		if _pump_timer <= 0.0:
			_pump_timer = 0.0
			_needs_chamber_by_weapon[current_weapon] = false
			# The rack IS the cycle: its finish re-arms the trigger
			# (the rpm interval alone would double-gate the pump).
			_fire_timer = minf(_fire_timer, 0.0)
	if weapon_state == WeaponState.RELOADING:
		if gun.reload_style == "shell":
			_tick_shell_reload(delta)
		else:
			_reload_timer -= delta
			if not _reload_released and _reload_timer <= (1.0 - RELOAD_MAG_RELEASE_FRAC) * _reload_secs_total:
				_release_magazine()
			if not _reload_refilled and _reload_timer <= (1.0 - RELOAD_MAG_SEAT_FRAC) * _reload_secs_total:
				_seat_magazine()
			if _reload_timer <= 0.0:
				_finish_reload()
	if weapon_state == WeaponState.SWAPPING:
		_draw_timer -= delta
		if _draw_timer <= 0.0:
			_set_weapon_state(WeaponState.EMPTY if ammo_in_mag <= 0 else WeaponState.READY)
	if weapon_state == WeaponState.INSPECTING:
		_inspect_timer -= delta
		if _inspect_timer <= 0.0:
			cancel_inspect()
	if weapon_state == WeaponState.FIRING and not _trigger_held and _burst_remaining <= 0:
		_set_weapon_state(WeaponState.EMPTY if ammo_in_mag <= 0 else WeaponState.READY)
	_update_sprint_lowered()
	tick_suppression(delta)
	tick_flash_stun(delta)
	tick_cook(delta)
	_tick_pending_melee(delta)
	_tick_slide_melee_queue()
	_lunge_cooldown = maxf(0.0, _lunge_cooldown - delta)
	_tick_health(delta)
	if is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()

## Sprint lowers the gun (§4): READY/FIRING -> SPRINTING_LOWERED
## while sprinting; leaving sprint restores READY after the gun's
## sprint-out time. Tac sprint also sprint-cancels a reload (§3:
## reload interrupted only by swap or sprint-cancel).
var _cancel_sig := -1 # last _active_actions() input signature
var _last_muffle := -1.0 # last muffle written (change-only)
var _fire_sig := -2 # can_fire resolve cache signature
var _fire_allowed := false
static var perf_fire_resolves := 0 # probe: ActionCancel resolves in can_fire
static var perf_cancel_table_runs := 0 # probe: table evaluations

func _update_sprint_lowered() -> void:
	if movement == null or is_dead:
		return
	# Movement-entry cancels (mantle/ladder/death lock, tac-sprint
	# reload-cancel, sprint inspect/fire, slide inspect) all come
	# from the ActionCancel table, applied idempotently per frame.
	# Perf: _active_actions() + resolve() allocate arrays/strings/
	# dictionaries, and this ran every _process of every combatant
	# (21 in a full lobby) even standing idle. The cancels are a pure
	# function of the signature below and idempotent, so an unchanged
	# signature skips the table entirely; any state/pose/weapon/flag
	# change re-runs it the same frame as before.
	var sig := movement.state | (movement.current_pose << 6) \
		| (weapon_state << 12) \
		| ((1 if is_downed else 0) << 18) \
		| ((1 if _burst_remaining > 0 else 0) << 19) \
		| ((1 if is_ads else 0) << 20) \
		| ((1 if _melee_timer > 0.0 else 0) << 21) \
		| ((1 if _pump_timer > 0.0 else 0) << 22) \
		| ((1 if cooking else 0) << 23)
	if sig != _cancel_sig:
		_cancel_sig = sig
		perf_cancel_table_runs += 1
		for a in _active_actions():
			if a in ["mantle", "ladder", "death", "tac_sprint", "sprint", "slide", "dive"]:
				_apply_action_cancel(a)
	var sprinting: bool = movement.state == PlayerMovement.State.SPRINT \
		or movement.state == PlayerMovement.State.TAC_SPRINT
	if sprinting:
		_sprint_was_tac = movement.state == PlayerMovement.State.TAC_SPRINT
	if sprinting and (weapon_state == WeaponState.READY or weapon_state == WeaponState.FIRING):
		_burst_remaining = 0
		_set_weapon_state(WeaponState.SPRINTING_LOWERED)
	elif not sprinting and weapon_state == WeaponState.SPRINTING_LOWERED:
		_sprint_out_timer = sprint_out_secs(
			current_gun().sprint_out_time_secs, _sprint_was_tac)
		_set_weapon_state(WeaponState.EMPTY if ammo_in_mag <= 0 else WeaponState.READY)

## Ability arbitration (movement x weapon, FPSSample matrix):
## MANTLE/LADDER = hands on ledge/ladder, DOWNED/DEAD = out of the
## fight: every weapon action is locked (fire/reload/swap/ADS/
## inspect/knife), and entering one cancels a reload/inspect/ADS
## in flight. SPRINT/TAC_SPRINT lower the gun: no fire (checked
## here directly, not only via SPRINTING_LOWERED, so the physics
## fire pass cannot beat the _process lowering pass), no ADS in
## tac. Legal by design: slide+ADS, slide+fire, prone+swap,
## air+fire, sprint+reload (tac sprint cancels it, §3).
func _weapon_locked_by_movement() -> bool:
	return movement != null and movement.state in [
		PlayerMovement.State.MANTLE, PlayerMovement.State.LADDER,
		PlayerMovement.State.DOWNED, PlayerMovement.State.DEAD]

## --- ActionCancel table wiring (Patrick 2026-12-21) ---
## Every weapon/movement cancel decision goes through
## _ActionCancel.resolve; entry points below never hand-roll a
## cancel again. Shotgun/sniper/LMG inherit this table as-is.
var _applying_cancel := false

func _active_actions() -> Array:
	var active: Array = []
	if is_dead or is_downed:
		active.append("death")
	if movement != null:
		match movement.state:
			PlayerMovement.State.MANTLE: active.append("mantle")
			PlayerMovement.State.LADDER: active.append("ladder")
			PlayerMovement.State.SLIDE: active.append("slide")
			PlayerMovement.State.TAC_SPRINT: active.append("tac_sprint")
			PlayerMovement.State.SPRINT: active.append("sprint")
			PlayerMovement.State.AIR: active.append("jump_air")
	if movement != null and movement.current_pose == PlayerMovement.Pose.DIVE:
		active.append("dive")
	match weapon_state:
		WeaponState.RELOADING: active.append("reload")
		WeaponState.SWAPPING: active.append("swap")
		WeaponState.INSPECTING: active.append("inspect")
		WeaponState.FIRING: active.append("fire")
	if _burst_remaining > 0 and not active.has("fire"):
		active.append("fire")
	if is_ads:
		active.append("ads")
	if _melee_timer > 0.0:
		active.append("melee")
	if _pump_timer > 0.0:
		active.append("pump")
	if cooking:
		active.append("grenade")
	return active

## Ask the table whether `action` may start; if so, apply exactly
## the cancels it returns. Returns allowed.
func _apply_action_cancel(action: String) -> bool:
	if _applying_cancel:
		return true
	var decision := _ActionCancel.resolve(action, _active_actions())
	if not bool(decision["allowed"]):
		return false
	_applying_cancel = true
	for cancelled in decision["cancels"]:
		match String(cancelled):
			"inspect": cancel_inspect()
			"reload": _cancel_reload()
			"ads":
				if is_ads:
					toggle_ads(false)
			"fire": _burst_remaining = 0
			"melee":
				# Pending hit dies; cooldown NOT refunded (mech-oneshot).
				_pending_melee = {}
				_slide_melee_queued = {}
			"grenade": cancel_cook()
			"pump":
				_cancel_pump()
	_applying_cancel = false
	return true

## Signature of every _active_actions() input (perf-cpu-dec23):
## can_fire() is polled every physics tick while the trigger is
## held (and per burst tick), and resolve() allocates arrays/
## strings/dictionaries. The table answer is a pure function of
## this signature, so cache it; timers/ammo stay live checks.
func _action_signature() -> int:
	var sig := weapon_state << 12 \
		| ((1 if is_dead or is_downed else 0) << 18) \
		| ((1 if _burst_remaining > 0 else 0) << 19) \
		| ((1 if is_ads else 0) << 20) \
		| ((1 if _melee_timer > 0.0 else 0) << 21) \
		| ((1 if _pump_timer > 0.0 else 0) << 22) \
		| ((1 if cooking else 0) << 23)
	if movement != null:
		sig |= movement.state | (movement.current_pose << 6)
	return sig

func can_fire() -> bool:
	if weapon_state != WeaponState.READY and weapon_state != WeaponState.FIRING:
		return false
	if is_dead or is_downed or _sprint_out_timer > 0.0 \
			or _yy_fire_delay > 0.0 or ammo_in_mag <= 0:
		return false
	var sig := _action_signature()
	if sig != _fire_sig:
		_fire_sig = sig
		perf_fire_resolves += 1
		_fire_allowed = bool(_ActionCancel.resolve(
			"fire", _active_actions())["allowed"])
	return _fire_allowed

func _physics_process(_delta: float) -> void:
	if movement == null or movement.current_frame == null:
		return
	var frame: InputFrame = movement.current_frame
	if movement.consumed_frames == _last_input_count:
		return
	_last_input_count = movement.consumed_frames
	var ads_held: bool = frame.is_held(InputFrame.Btn.ADS)
	if _ads_suppressed:
		# Reload interrupted ADS: stay out until the ADS input
		# cycles off, so a held/toggled ADS does not re-engage
		# mid-reload.
		_ads_desired = ads_held
		if not ads_held:
			_ads_suppressed = false
	elif ads_held != _ads_desired:
		_ads_desired = ads_held
		toggle_ads(ads_held)
	# Arbitration: ADS held into tac sprint drops; when tac ends
	# with the button still held, ADS returns without a re-press.
	if is_ads and movement.is_tac_sprinting:
		toggle_ads(false)
	elif _ads_desired and not is_ads and not _ads_suppressed and not movement.is_tac_sprinting \
			and not _weapon_locked_by_movement() \
			and weapon_state != WeaponState.INSPECTING \
			and weapon_state != WeaponState.SWAPPING:
		toggle_ads(true)
	if frame.was_pressed(InputFrame.Btn.INSPECT):
		start_inspect()
	_trigger_held = frame.is_held(InputFrame.Btn.FIRE)
	if _trigger_held:
		try_fire(true, frame.was_pressed(InputFrame.Btn.FIRE))
	if frame.was_pressed(InputFrame.Btn.RELOAD):
		start_reload()
	if frame.was_pressed(InputFrame.Btn.SWAP):
		swap_weapon()
	if frame.was_pressed(InputFrame.Btn.KNIFE):
		knife_slash()
	if frame.was_pressed(InputFrame.Btn.THROW):
		throw_grenade(0.0, true) # split-throw: instant, full power, uncooked
	if frame.was_pressed(InputFrame.Btn.GRENADE):
		_grenade_press_tick = frame.tick
		start_cook()
	if frame.was_released(InputFrame.Btn.GRENADE) and _grenade_press_tick >= 0:
		if cooking:
			release_cook()
		else:
			throw_grenade(float(frame.tick - _grenade_press_tick) / 60.0)
		_grenade_press_tick = -1
	# USE (Phase 4): hold near a downed teammate = revive channel;
	# tap with no revive target = plate up.
	if frame.is_held(InputFrame.Btn.USE) and not is_dead and not is_downed:
		if revive_candidate() != null:
			revive_tick(1.0 / 60.0)
		elif frame.was_pressed(InputFrame.Btn.USE):
			# Tap USE: dropped gun first, plate otherwise.
			var drop := weapon_pickup_candidate()
			if drop == null or not drop.try_swap(self):
				use_plate()
	elif revive_progress > 0.0:
		revive_progress = 0.0
		_revive_target = null

func start_inspect() -> void:
	if not _apply_action_cancel("inspect"):
		return
	if weapon_state != WeaponState.READY \
			and not (weapon_state == WeaponState.FIRING and not _trigger_held and _burst_remaining <= 0):
		return
	var duration := 2.0
	if viewmodel != null and viewmodel.has_method("play_inspect"):
		duration = viewmodel.play_inspect()
		if duration <= 0.0:
			return
	_set_weapon_state(WeaponState.INSPECTING)
	_inspect_timer = duration
	if character_anim != null and character_anim.has_method("set_inspecting"):
		character_anim.set_inspecting(true)
	inspect_changed.emit(true)

func cancel_inspect() -> void:
	if weapon_state != WeaponState.INSPECTING:
		return
	_inspect_timer = 0.0
	_set_weapon_state(WeaponState.EMPTY if ammo_in_mag <= 0 else WeaponState.READY)
	if viewmodel != null and viewmodel.has_method("cancel_inspect"):
		viewmodel.cancel_inspect()
	if character_anim != null and character_anim.has_method("set_inspecting"):
		character_anim.set_inspecting(false)
	inspect_changed.emit(false)

## Select a fire mode the gun supports (§4). Returns success.
func set_fire_mode(mode: int) -> bool:
	if not current_gun().fire_modes.has(mode):
		return false
	fire_mode = mode
	_burst_remaining = 0
	return true

func cycle_fire_mode() -> int:
	var modes := current_gun().fire_modes
	var idx := modes.find(fire_mode)
	set_fire_mode(int(modes[(idx + 1) % modes.size()]))
	return fire_mode

func try_fire(held: bool, pressed: bool = false) -> void:
	_trigger_held = held
	if not held:
		return
	# Gun Game final rung: the trigger swings the knife.
	if current_weapon == WeaponDefs.WeaponKind.KNIFE:
		if pressed:
			knife_slash()
		return
	# A fire mode the gun does not support (weapon assigned
	# directly, stale per-weapon mode) falls back to the gun's
	# default — the Glock is semi no matter how it was equipped.
	if not current_gun().fire_modes.has(fire_mode):
		fire_mode = current_gun().default_fire_mode()
	# Draw finished but the state lagging a frame behind the timer
	# (manual ticks, pause edges): finish the swap before gating.
	if weapon_state == WeaponState.SWAPPING and _draw_timer <= 0.0:
		_set_weapon_state(WeaponState.EMPTY if ammo_in_mag <= 0 else WeaponState.READY)
	if pressed and weapon_state == WeaponState.INSPECTING:
		_apply_action_cancel("fire") # §4: fire cancels inspect, shot still fires
	# Tube reload interrupt: fire stops feeding shells and shoots
	# what is loaded (the shotgun mechanic; mag guns stay locked).
	# From empty the first shell still needs the pump to chamber.
	if pressed and weapon_state == WeaponState.RELOADING \
			and current_gun().reload_style == "shell" and ammo_in_mag > 0:
		_cancel_reload()
		if _needs_chamber():
			_start_pump()
			return
	if weapon_state == WeaponState.EMPTY and pressed:
		if is_local_player:
			AudioManager.play_dry_fire() # §4 dry fire on empty click
		return
	if pressed and _needs_chamber() and _pump_timer <= 0.0 \
			and weapon_state in [WeaponState.READY, WeaponState.FIRING]:
		_start_pump() # rack a shell in before this trigger can fire
		return
	if not can_fire() or _fire_timer > 0.0:
		return
	match fire_mode:
		GunData.FireMode.SEMI:
			if not pressed:
				return
			_fire_one_shot()
		GunData.FireMode.BURST:
			if not pressed or _burst_remaining > 0 or _burst_cooldown > 0.0:
				return
			_burst_remaining = mini(current_gun().burst_count, ammo_in_mag)
			_fire_one_shot()
		_: # AUTO
			_fire_one_shot()

func _fire_one_shot() -> void:
	var gun := current_gun()
	_set_weapon_state(WeaponState.FIRING)
	# Carry the timer remainder so cadence is exact rpm, not
	# frame-quantised (0.1 s at 60 Hz otherwise drifts to 7 frames).
	_fire_timer = gun.interval_secs() + clampf(_fire_timer, -gun.interval_secs(), 0.0)
	_since_last_shot = 0.0
	_recoil_recovery_elapsed = 0.0
	ammo_in_mag -= 1
	ammo_changed.emit(ammo_in_mag, gun.mag_size)
	if _burst_remaining > 0:
		_burst_remaining -= 1
		if _burst_remaining == 0:
			_burst_cooldown = gun.burst_delay_secs
	if movement != null and movement.crouch_held:
		movement.drop_shot()
	# Recoil pattern offset for shot N (deterministic, learnable);
	# ADS scales it. The accumulated offset aims this shot, then
	# this shot's pattern step is added for the next.
	var ads_mult: float = gun.ads_recoil_mult if is_ads else 1.0
	# Prone ADS steadiness scales the whole step before the
	# camera/ray split, so both shares (and the visual kick,
	# which reads the same helper) shrink in proportion.
	var pose_mult: float = movement.recoil_pose_mult(is_ads) \
		if movement != null else 1.0
	var pattern_step: Vector2 = gun.recoil_offset_for_shot(_shot_index) \
		* ads_mult * pose_mult
	var aim_offset := _recoil_offset
	_shot_index += 1
	# Camera kick AFTER this shot resolves (below, post-_shoot):
	# the step aims the NEXT shot via camera + ray remainder.
	var camera_step := Vector2.ZERO
	if is_local_player and movement != null:
		camera_step = pattern_step * CAMERA_RECOIL_SHARE
	_recoil_offset += pattern_step - camera_step
	var spread: float = gun.spread_deg(is_ads,
		movement != null and movement.speed > 0.5,
		movement != null and not movement.is_on_floor(),
		movement != null and movement.current_pose == PlayerMovement.Pose.CROUCH,
		_bloom_deg) + suppression_spread_deg()
	_bloom_deg = minf(gun.bloom_max_deg, _bloom_deg + gun.bloom_per_shot_deg)
	_shoot(gun, aim_offset, spread)
	if camera_step != Vector2.ZERO and movement != null:
		# Whatever the camera could not take (no view rig, or the
		# pitch clamp ate part of it) returns to the ray, so
		# camera + ray always equals the pattern step.
		var applied: Vector2 = movement.add_recoil_kick_applied(
			camera_step.x, camera_step.y)
		_recoil_offset += camera_step - applied
	if character_anim != null and character_anim.has_method("play_fire"):
		character_anim.play_fire()
	fired.emit()
	if is_local_player:
		AudioManager.play_shot_gun(gun.fire_near, gun.fire_pitch, is_suppressed())
		AudioManager.play_casing_delayed()
		AudioManager.emit_sound_event(gunshot_sound_kind(), global_position)
	else:
		# §6/§7: a bot's shot is a world sound — positional for
		# the local listener, and the hearing event other bots
		# react to (radius by suppressor, same as the player's).
		AudioManager.play_world_event(gunshot_sound_kind(), global_position)
	if ammo_in_mag == 0:
		if gun.cycle_action == "pump":
			_needs_chamber_by_weapon[current_weapon] = true
		if reserve_ammo == 0:
			_set_weapon_state(WeaponState.EMPTY)
		else:
			start_reload()
	elif gun.cycle_action == "pump":
		_start_pump()

## One shot through the shared pipeline (§4). Hitscan resolves now;
## projectile guns spawn a pooled travelling shot (or stepped
## segment raycasts when no effects manager exists).
## Live spread (base + movement/air/crouch + bloom) for the HUD
## bloom crosshair. Same inputs _fire_one_shot feeds the pipeline.
func current_spread_deg() -> float:
	var gun := current_gun()
	return gun.spread_deg(is_ads,
		movement != null and movement.speed > 0.5,
		movement != null and not movement.is_on_floor(),
		movement != null and movement.current_pose == PlayerMovement.Pose.CROUCH,
		_bloom_deg) + suppression_spread_deg()

## Spread added by suppression (ADS braces against it, half).
func suppression_spread_deg() -> float:
	return suppression * SUPPRESSION_SPREAD_DEG * (0.5 if is_ads else 1.0)

func bloom_deg() -> float:
	return _bloom_deg

func _shoot(gun: GunData, recoil_offset: Vector2, spread_deg: float) -> void:
	if fps_camera == null:
		return
	shots += 1
	var origin := fps_camera.global_position
	var basis := fps_camera.global_transform.basis
	var exclude: Array = shot_exclude_rids()
	if gun.hit_type == GunData.HitType.PROJECTILE:
		var dir: Vector3 = -basis.z
		dir = dir.rotated(basis.x, deg_to_rad(-recoil_offset.x))
		dir = dir.rotated(basis.y, deg_to_rad(-recoil_offset.y)).normalized()
		shot_fired.emit({"direction": dir, "projectile": true, "hit": false})
		_play_shot_effects(origin, dir, origin + dir * GameConfig.SHOT_RANGE, {})
		# Near-miss along the flight line, clamped at the first
		# wall so a projectile never suppresses through cover.
		var nm_end := origin + dir * GameConfig.SHOT_RANGE
		var wall_q := PhysicsRayQueryParameters3D.create(origin, nm_end)
		wall_q.collision_mask = 1 # world only
		wall_q.collide_with_areas = false
		var wall_hit := get_world_3d().direct_space_state.intersect_ray(wall_q)
		if not wall_hit.is_empty():
			nm_end = wall_hit["position"]
		_notify_near_misses(origin, nm_end, null)
		_report_shot_event(origin, nm_end, 0)
		if effects != null:
			effects.fire_projectile(origin, dir, gun.projectile_speed_mps,
				gun.projectile_gravity, GameConfig.SHOT_RANGE, exclude,
				func(hit: Dictionary) -> void: _resolve_projectile_hit(gun, origin, hit))
		else:
			_simulate_projectile(gun, origin, dir, exclude)
		return
	# Pellets: one ray per pellet (single-bullet guns resolve one).
	# Effects/tracers per pellet; damage aggregates per victim in
	# _apply_pellet_results so hitmarker/kill fire once per victim.
	var pellets := ShotPipeline.resolve_pellets(gun, {
		"origin": origin, "basis": basis,
		"recoil_offset_deg": recoil_offset,
		"spread_deg": spread_deg,
		"ads": is_ads,
		"seed_value": shot_seed * 1000003 + shots,
		"space": get_world_3d().direct_space_state,
		"exclude": exclude,
		"range_m": GameConfig.SHOT_RANGE,
	})
	var result: Dictionary = pellets[0]
	result["origin"] = origin
	result["pellets"] = pellets
	result["pellet_count"] = pellets.size()
	var any_hit := false
	for pellet in pellets:
		pellet["origin"] = origin
		any_hit = any_hit or bool(pellet.get("hit", false))
		_play_shot_effects(origin, pellet["direction"],
			pellet["position"], pellet)
	result["hit"] = any_hit
	shot_fired.emit(result)
	_notify_near_misses(origin, result["position"],
		result.get("collider") if bool(result.get("hit", false)) else null)
	# LAN shot event: the server relays tracer/sound to everyone
	# else and recomputes near-miss suppression from validated
	# positions. hit_peer_id names the peer actually hit (excluded
	# from suppression — they take damage instead); -1 = hit a
	# non-peer combatant (bot), 0 = hit world / missed.
	var hit_peer_id := 0
	if bool(result.get("hit", false)):
		var hit_sync := _sync_for(result.get("collider"))
		if hit_sync != null:
			hit_peer_id = hit_sync.peer_id
		elif _combat_for_collider(result.get("collider")) != null:
			hit_peer_id = -1
	_report_shot_event(origin, result["position"], hit_peer_id)
	_apply_pellet_results(pellets, origin)

## Relay one fired shot to the LAN server (local player only;
## bots/offline no-op). Params only: segment + weapon + hit peer.
func _report_shot_event(origin: Vector3, end: Vector3,
		hit_peer_id: int) -> void:
	if not is_local_player or not is_inside_tree():
		return
	var net := get_tree().get_first_node_in_group("tryhards_net_manager")
	if net != null and net.has_method("report_shot"):
		net.report_shot(origin, end, current_weapon, hit_peer_id)

func _simulate_projectile(gun: GunData, origin: Vector3, dir: Vector3, exclude: Array) -> void:
	var points := ShotPipeline.projectile_points(origin, dir,
		gun.projectile_speed_mps, gun.projectile_gravity, GameConfig.SHOT_RANGE)
	var space := get_world_3d().direct_space_state
	for i in range(1, points.size()):
		var query := PhysicsRayQueryParameters3D.create(points[i - 1], points[i])
		query.collision_mask = ShotPipeline.SHOT_MASK
		query.collide_with_areas = true
		var ex: Array[RID] = []
		for rid in exclude:
			ex.append(rid)
		query.exclude = ex
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			_resolve_projectile_hit(gun, origin, hit)
			return

func _resolve_projectile_hit(gun: GunData, origin: Vector3, hit: Dictionary) -> void:
	var zone: String = ShotPipeline.resolve_zone(hit["collider"], "")
	var armored: bool = ShotPipeline.resolve_armored(hit["collider"], -1.0)
	var dist: float = origin.distance_to(hit["position"])
	var surf: String = ShotPipeline.resolve_surface(hit["collider"])
	if effects != null:
		effects.hit_spark(hit["position"], hit["normal"],
			surf == "flesh", zone == "head", hit["collider"] as Node, zone)
		if surf != "flesh":
			effects.impact_decal(hit["position"], hit["normal"])
	if surf != "flesh":
		AudioManager.play_bullet_impact(surf, hit["position"], hit["normal"],
			(hit["position"] - origin).normalized())
	_apply_shot_result({
		"hit": true, "position": hit["position"], "normal": hit["normal"],
		"collider": hit["collider"], "distance_m": dist, "zone": zone,
		"surface": ShotPipeline.resolve_surface(hit["collider"]),
		"armored": armored, "damage": gun.damage_for(dist, zone, armored),
		"origin": origin,
	})

func _play_shot_effects(origin: Vector3, dir: Vector3, end: Vector3, result: Dictionary) -> void:
	var muzzle_pos: Vector3 = muzzle.global_position if muzzle != null else origin
	if tracer_pool != null:
		tracer_pool.fire(muzzle_pos, end)
	if effects != null:
		effects.muzzle_flash(muzzle_pos, dir,
			clampf(current_gun().viewmodel_kick_rot.x / 0.05, 0.6, 1.3)
			* current_gun().muzzle_flash_mult, current_gun().gun_id,
			current_gun().muzzle_flash_mult < 0.35)
		# Shell casing from the EjectPort marker (§4).
		if viewmodel != null and viewmodel.eject_port != null:
			var cam_basis := fps_camera.global_transform.basis
			effects.eject_casing(viewmodel.eject_port.global_position,
				cam_basis.x, cam_basis.y)
		if bool(result.get("hit", false)):
			var flesh: bool = String(result.get("surface", "")) == "flesh"
			effects.hit_spark(result["position"], result["normal"],
				flesh, String(result.get("zone", "")) == "head",
				result.get("collider") as Node, String(result.get("zone", "")))
			if flesh:
				# Blood on the body + splatter on the wall behind.
				var body_node: Node3D = null
				var col: Object = result.get("collider")
				if col is Hitbox:
					body_node = (col as Hitbox).owner_body as Node3D
				elif col is Node3D:
					body_node = col as Node3D
				effects.blood_decal(result["position"], result["normal"], body_node)
				_blood_on_wall_behind(result["position"], dir)
			else:
				effects.impact_decal(result["position"], result["normal"])
	# Surface impact sound (metal/concrete/wood/dirt + ricochet),
	# positional with sound-travel delay. Flesh = hit sound only.
	if bool(result.get("hit", false)) and String(result.get("surface", "")) != "flesh":
		AudioManager.play_bullet_impact(String(result.get("surface", "concrete")),
			result["position"], result["normal"], dir)

## Wall blood splatter: raycast past the victim for the surface
## behind them; no wall within 3 m = no decal (never floating).
func _blood_on_wall_behind(at: Vector3, dir: Vector3) -> void:
	if effects == null or not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(at + dir * 0.3, at + dir * 3.0)
	query.collision_mask = 1 # world only
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		effects.blood_decal(hit["position"], hit["normal"])

## Aggregate pellet hits per victim: summed damage, one hitmarker,
## one kill check, pellets_hit carried for the server claim cap.
func _apply_pellet_results(pellets: Array, origin: Vector3) -> void:
	if pellets.size() <= 1:
		if not pellets.is_empty():
			_apply_shot_result(pellets[0])
		return
	var by_victim: Dictionary = {}
	for pellet in pellets:
		if not bool(pellet.get("hit", false)):
			continue
		var collider: Object = pellet.get("collider")
		if collider == null:
			continue
		var key := collider.get_instance_id()
		if not by_victim.has(key):
			var agg: Dictionary = pellet.duplicate()
			agg["damage"] = 0.0
			agg["pellets_hit"] = 0
			by_victim[key] = agg
		var agg2: Dictionary = by_victim[key]
		agg2["damage"] = float(agg2["damage"]) + float(pellet["damage"])
		agg2["pellets_hit"] = int(agg2["pellets_hit"]) + 1
		if String(pellet.get("zone", "")) == "head":
			agg2["zone"] = "head"
		agg2["origin"] = origin
	for key in by_victim:
		_apply_shot_result(by_victim[key])


## Pump cycle (pump shotgun): rack OneShot + fire lock via the
## ActionCancel "pump" action. Chambers a shell on completion.
func _needs_chamber() -> bool:
	return bool(_needs_chamber_by_weapon.get(current_weapon, false)) \
		and current_gun().cycle_action == "pump"


func is_pumping() -> bool:
	return _pump_timer > 0.0


func _start_pump() -> void:
	var gun := current_gun()
	if gun.cycle_action != "pump" or _pump_timer > 0.0 or is_dead:
		return
	_pump_timer = maxf(gun.cycle_time_secs, 0.05)
	pump_started.emit()
	if viewmodel != null and viewmodel.has_method("play_pump"):
		viewmodel.play_pump(_pump_timer)
	if is_local_player:
		AudioManager.play_action("pump_rack", -8.0)
		AudioManager.emit_sound_event("pump_rack", global_position)


func _cancel_pump() -> void:
	if _pump_timer <= 0.0:
		return
	_pump_timer = 0.0
	# Interrupted rack never chambered: next trigger press racks
	# first (melee/swap cannot skip the cycle).
	if ammo_in_mag > 0 and current_gun().cycle_action == "pump":
		_needs_chamber_by_weapon[current_weapon] = true
	if viewmodel != null and viewmodel.has_method("cancel_pump"):
		viewmodel.cancel_pump()


## Hardpoint friendly fire is OFF (CODM MP): a teammate collider
## takes no damage, no hitmarker, no kill credit. FFA is untouched
## (bot combat team_id 2 is the revive-medic convention there, so
## the guard keys off the match mode, not team alone).
func _is_teammate_collider(collider: Object) -> bool:
	if match_controller == null or not match_controller.is_hardpoint():
		return false
	if team_id == 0:
		return false
	var victim := _combat_for_collider(collider)
	return victim != null and victim != self and victim.team_id == team_id

func _apply_shot_result(result: Dictionary) -> void:
	if not bool(result.get("hit", false)):
		return
	var collider: Object = result["collider"]
	if collider != null and _is_teammate_collider(collider):
		return # friendly fire off: the shot stops, nothing registers.
	if collider != null and collider.has_method("apply_damage"):
		hits += 1
		var dmg: float = float(result["damage"])
		var zone: String = String(result["zone"])
		var head: bool = zone == "head"
		var victim_id: String = _victim_id_for(collider)
		last_hit_zone = zone
		last_hit_armored = bool(result.get("armored", false))
		last_hit_armour_broken = false
		var victim_combat := _combat_for_collider(collider)
		var armour_before: float = victim_combat.armor if victim_combat != null else 0.0
		# PvP victim: report a claim with geometry — the server
		# validates/recomputes instead of trusting this damage.
		# Bots/offline keep the direct apply_damage path.
		var sync := _sync_for(collider)
		var killed: bool
		if sync != null:
			var origin: Vector3 = result.get("origin", global_position)
			killed = sync.report_gun_hit(dmg, head, origin,
				result["position"], zone,
				int(result.get("pellets_hit", 1)))
		else:
			killed = collider.apply_damage(dmg, head, global_position, current_weapon)
		if victim_combat != null and armour_before > 0.0 \
				and victim_combat.armor <= 0.0:
			last_hit_armour_broken = true
		if killed:
			_on_kill()
			if victim_id != "":
				kill_attributed.emit(victim_id, current_weapon)
		hit_confirmed.emit(dmg, head, killed)
		damage_dealt.emit(victim_id, dmg, zone, killed)
	elif collider is Node and (collider as Node).is_in_group("dummy"):
		_register_dummy_hit(collider as Node)

## The PlayerSync a collider belongs to (directly or via its
## Hitbox), or null for bots/dummies/offline bodies.
func _sync_for(collider: Object) -> PlayerSync:
	if collider is PlayerSync:
		return collider as PlayerSync
	if collider is Hitbox:
		var owner: Node = (collider as Hitbox).owner_body
		if owner is PlayerSync:
			return owner as PlayerSync
		var target: Node = (collider as Hitbox).damage_target
		if target is PlayerSync:
			return target as PlayerSync
	return null

func _victim_id_for(collider: Object) -> String:
	# §6: shots land on Hitbox areas; identity is the owning body.
	if collider is Hitbox:
		collider = (collider as Hitbox).owner_body
	if collider is BotController:
		var bot := collider as BotController
		last_hit_victim_id = bot.roster_id
		last_hit_victim_name = bot.roster_id.to_upper()
		return bot.roster_id
	if collider is PlayerSync:
		var peer := collider as PlayerSync
		last_hit_victim_id = str(peer.peer_id)
		last_hit_victim_name = peer.player_name
		return str(peer.peer_id)
	# §7: any body carrying a PlayerCombat reports that combat's
	# roster id (local player "local", bots "bot-N") — this is
	# how a bot's damage_dealt names the player it hit.
	if collider is Node:
		var victim_combat := (collider as Node).get_node_or_null("PlayerCombat") as PlayerCombat
		if victim_combat != null and victim_combat != self:
			last_hit_victim_id = victim_combat.roster_id
			last_hit_victim_name = victim_combat.roster_id.to_upper()
			return victim_combat.roster_id
	last_hit_victim_id = ""
	last_hit_victim_name = ""
	return ""

func _register_dummy_hit(dummy: Node) -> void:
	hits += 1
	last_hit_victim_id = "dummy"
	last_hit_victim_name = "DUMMY"
	last_hit_zone = "torso"
	last_hit_armored = false
	last_hit_armour_broken = false
	hit_confirmed.emit(0.0, false, false)
	var disc: Node3D = dummy.get_node_or_null("TargetDisc") as Node3D
	if disc != null:
		var tw: Tween = disc.create_tween()
		tw.tween_property(disc, "scale", Vector3(1.4, 1.4, 1.4), 0.06)
		tw.tween_property(disc, "scale", Vector3.ONE, 0.12)

func register_grenade_hit(dmg: float, killed: bool, victim_id: String = "") -> void:
	hits += 1
	last_hit_zone = "torso"
	last_hit_armored = false
	last_hit_armour_broken = false
	if victim_id != "":
		last_hit_victim_id = victim_id
		last_hit_victim_name = victim_id.to_upper()
	if killed:
		_on_kill()
		if victim_id != "":
			kill_attributed.emit(victim_id, current_weapon)
	hit_confirmed.emit(dmg, false, killed)
	damage_dealt.emit(victim_id, dmg, "torso", killed)

func _on_kill() -> void:
	kills += 1
	score_changed.emit(kills)

## Reload (§4): tactical vs empty time from GunData; ammo seats at
## the mag-seat fraction (0.80, clip rescaled to match). Reserve and
## chambered round honoured exactly.
func start_reload() -> void:
	if current_weapon == WeaponDefs.WeaponKind.KNIFE:
		return
	if not _apply_action_cancel("reload"):
		return
	var gun := current_gun()
	var target := gun.mag_size + (1 if gun.chambered_round and ammo_in_mag > 0 else 0)
	if ammo_in_mag >= target or reserve_ammo == 0:
		return
	if is_local_player:
		AudioManager.play_reload_gun(gun.gun_id)
		AudioManager.emit_sound_event("reload_" + gun.gun_id, global_position)
	else:
		AudioManager.play_world_event("reload_" + gun.gun_id, global_position)
	_reload_ammo_snapshot = ammo_in_mag
	_reload_was_empty = ammo_in_mag <= 0
	if gun.reload_style == "shell":
		# One shell per shell_reload_secs; empty tube then pumps.
		var needed: int = target - ammo_in_mag
		if reserve_ammo >= 0:
			needed = mini(needed, reserve_ammo)
		_reload_secs_total = needed * gun.shell_reload_secs \
			+ (gun.cycle_time_secs if _reload_was_empty \
				and gun.cycle_action == "pump" else 0.0)
		_shell_timer = gun.shell_reload_secs
	else:
		_reload_secs_total = gun.reload_tactical_secs if ammo_in_mag > 0 else gun.reload_empty_secs
	_reload_timer = _reload_secs_total
	_reload_refilled = false
	_reload_released = false
	_burst_remaining = 0
	if reload_interrupts_ads and is_ads:
		toggle_ads(false)
		_ads_suppressed = true
		_ads_desired = false
	_set_weapon_state(WeaponState.RELOADING)
	if character_anim != null and character_anim.has_method("play_reload"):
		character_anim.play_reload(
			gun.category != GunData.Category.PISTOL,
			_reload_secs_total)
	if viewmodel != null:
		if gun.reload_style == "shell" \
				and viewmodel.has_method("play_shell_reload"):
			viewmodel.play_shell_reload(_reload_secs_total,
				gun.shell_reload_secs)
		elif ammo_in_mag > 0:
			viewmodel.play_reload(_reload_secs_total)
		else:
			viewmodel.play_reload_full(_reload_secs_total)

## Reload notify (UE5 AnimNotify equivalent): exact mag-out moment.
func _release_magazine() -> void:
	_reload_released = true
	mag_released.emit()
	if is_local_player:
		AudioManager.emit_sound_event("reload_mag_out", global_position)

func _seat_magazine() -> void:
	_reload_refilled = true
	mag_seated.emit()
	if is_local_player:
		AudioManager.emit_sound_event("reload_mag_seat", global_position)
	var gun := current_gun()
	var target := gun.mag_size + (1 if gun.chambered_round and _reload_ammo_snapshot > 0 else 0)
	var need: int = maxi(0, target - ammo_in_mag)
	if reserve_ammo >= 0:
		need = mini(need, reserve_ammo)
		reserve_ammo -= need
	ammo_in_mag += need
	ammo_changed.emit(ammo_in_mag, gun.mag_size)

## Tube reload tick: a shell lands every shell_reload_secs, ammo
## and reserve move then (never before), fire/swap keeps loaded
## shells. Empty start chambers with the pump at the end.
func _tick_shell_reload(delta: float) -> void:
	var gun := current_gun()
	_shell_timer -= delta
	if _shell_timer > 0.0:
		return
	_shell_timer = gun.shell_reload_secs
	var target := gun.mag_size
	if ammo_in_mag < target and reserve_ammo != 0:
		ammo_in_mag += 1
		if reserve_ammo > 0:
			reserve_ammo -= 1
		ammo_changed.emit(ammo_in_mag, gun.mag_size)
		shell_loaded.emit(ammo_in_mag)
		if is_local_player:
			AudioManager.play_action("shell_insert", -10.0)
	if ammo_in_mag >= target or reserve_ammo == 0:
		_reload_refilled = true
		_finish_reload()
		if _reload_was_empty and gun.cycle_action == "pump" \
				and ammo_in_mag > 0:
			_start_pump()


func _finish_reload() -> void:
	if not _reload_refilled:
		_seat_magazine()
	_set_weapon_state(WeaponState.EMPTY if ammo_in_mag <= 0 else WeaponState.READY)

## Reload interrupt (swap / sprint-cancel only, §3): magazine state
## restored exactly — pre-seat the snapshot stands, no free ammo;
## post-seat the seated mag is physical and stays.
func _cancel_reload() -> void:
	if weapon_state != WeaponState.RELOADING:
		return
	# Shell style: shells already fed stay fed (no snapshot restore).
	if not _reload_refilled and current_gun().reload_style != "shell":
		ammo_in_mag = _reload_ammo_snapshot
	_reload_timer = 0.0
	_set_weapon_state(WeaponState.EMPTY if ammo_in_mag <= 0 else WeaponState.READY)
	# Tell the animation layers the reload is over NOW (swap /
	# tac-sprint / death): without this the body OneShot and the
	# viewmodel clip kept reloading to the original duration under
	# the draw/sprint. The viewmodel poll remains as a fallback.
	if character_anim != null and character_anim.has_method("cancel_reload"):
		character_anim.cancel_reload()
	if viewmodel != null and viewmodel.has_method("cancel_reload"):
		viewmodel.cancel_reload()

## Weapon swap (YY double-tap rules unchanged). Cancels a reload in
## flight with exact magazine restore; mag/reserve/fire-mode travel
## with each weapon.
func swap_weapon() -> void:
	if weapon_locked:
		return
	if not _apply_action_cancel("swap"):
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	var yy: bool = (now - _last_swap_time) * 1000.0 <= GameConfig.YY_WINDOW_MS \
		and weapon_state == WeaponState.SWAPPING and _yy_cooldown <= 0.0
	_last_swap_time = now
	if yy:
		_yy_cooldown = GameConfig.YY_COOLDOWN_SECS
		_yy_fire_delay = GameConfig.YY_FIRE_DELAY_SECS
	_cancel_pump() # rack belongs to the gun being put away
	ammo_by_weapon[current_weapon] = ammo_in_mag
	reserve_by_weapon[current_weapon] = reserve_ammo
	fire_mode_by_weapon[current_weapon] = fire_mode
	var tmp: int = current_weapon
	current_weapon = previous_weapon
	previous_weapon = tmp
	var gun := current_gun()
	ammo_in_mag = int(ammo_by_weapon.get(current_weapon, gun.mag_size))
	reserve_ammo = int(reserve_by_weapon.get(current_weapon, gun.reserve_cap))
	fire_mode = int(fire_mode_by_weapon.get(current_weapon, gun.default_fire_mode()))
	_shot_index = 0
	_recoil_offset = Vector2.ZERO
	_recoil_recovery_elapsed = 0.0
	_bloom_deg = 0.0
	# Fire locked for the whole back-swing (Patrick 2026-12-13):
	# visual swing is 0.5-0.65s, lock matches it exactly.
	_draw_timer = clampf(gun.swap_time_secs, 0.5, 0.65) * (0.5 if quick_switch else 1.0)
	_set_weapon_state(WeaponState.SWAPPING)
	ammo_changed.emit(ammo_in_mag, gun.mag_size)
	weapon_changed.emit(current_weapon)
	if character_anim != null and character_anim.has_method("play_swap"):
		character_anim.play_swap()

func toggle_ads(on: bool) -> void:
	if on and not _apply_action_cancel("ads"):
		on = false # table blocks ADS here (swap/tac/mantle/death)
	is_ads = on and not movement.is_tac_sprinting \
		and not _weapon_locked_by_movement()
	ads_changed.emit(is_ads)
	if character_anim != null and character_anim.has_method("set_ads"):
		character_anim.set_ads(is_ads)
	if viewmodel != null:
		viewmodel.set_ads(is_ads)

# Melee lunge (Phase 6): a target inside the cone but beyond
# knife reach pulls a lunge - burst toward them with partial
# aim assist, hit re-checked on arrival. Own cooldown so lunges
# cannot chain; whiffing still spends it.
const MELEE_LUNGE_RANGE_M := 3.4
const MELEE_LUNGE_CONE_DEG := 38.0
const MELEE_LUNGE_COOLDOWN_SECS := 0.9
const MELEE_LUNGE_HIT_DELAY_SECS := 0.13
const BACKSTAB_MULT := 2.0
var lunge_count := 0 # diagnostics/tests

## Damage lands at swing CONTACT, never at swing start: the FPV
## swing curve peaks at FpvUpperLayers.MELEE_CONTACT_AT (0.42) of
## the swing duration (slash 0.4 s -> 0.168 s, stab 1.0 s ->
## 0.42 s). No Call Method track exists on the procedural swing,
## so the pending-hit timer is the contact notify.
static func melee_contact_delay(secs: float) -> float:
	return secs * FpvUpperLayers.MELEE_CONTACT_AT

func knife_slash() -> void:
	_start_melee(GameConfig.KNIFE_SLASH_DAMAGE, GameConfig.KNIFE_SLASH_SECS, false)

func knife_stab() -> void:
	_start_melee(GameConfig.KNIFE_STAB_DAMAGE, GameConfig.KNIFE_STAB_SECS, true)

func _start_melee(damage: float, secs: float, stab: bool) -> void:
	if _melee_timer > 0.0 or not _apply_action_cancel("melee"):
		return
	# Slide-melee timing (FpvUpperLayers gate): knife pressed in
	# slide entry queues — hit + swing fire together at full
	# slide/contact or slide exit. Legs/slide never touched.
	if movement != null and not FpvUpperLayers.melee_gate_open(
			movement.is_sliding, movement.slide_progress):
		_slide_melee_queued = {"damage": damage, "secs": secs, "stab": stab}
		_melee_timer = secs # cooldown from press: no double-queue
		return
	_execute_melee(damage, secs, stab)


func _tick_slide_melee_queue() -> void:
	if _slide_melee_queued.is_empty() or is_dead or is_downed:
		if is_dead or is_downed:
			_slide_melee_queued = {}
		return
	var sliding := movement != null and movement.is_sliding
	var progress := movement.slide_progress if movement != null else 1.0
	if FpvUpperLayers.melee_gate_open(sliding, progress):
		var q := _slide_melee_queued
		_slide_melee_queued = {}
		_execute_melee(float(q["damage"]), float(q["secs"]), bool(q["stab"]))


func is_slide_melee_queued() -> bool:
	return not _slide_melee_queued.is_empty()


func _execute_melee(damage: float, secs: float, stab: bool) -> void:
	cancel_inspect()
	_melee_timer = secs
	# Swing presentation starts NOW (FPV + third-person knife);
	# damage waits for contact below.
	if viewmodel != null and viewmodel.has_method("play_melee"):
		viewmodel.play_melee(secs)
	if character_anim != null and character_anim.has_method("play_knife"):
		character_anim.play_knife()
	var contact := melee_contact_delay(secs)
	var target := _find_melee_target()
	if target != null and movement != null and _lunge_cooldown <= 0.0:
		var dist := eye_position().distance_to(
			target.global_position + Vector3.UP * 1.2)
		if dist > GameConfig.KNIFE_REACH:
			_lunge_cooldown = MELEE_LUNGE_COOLDOWN_SECS
			lunge_count += 1
			movement.face_toward(target.global_position + Vector3.UP * 1.2, 0.55)
			movement.lunge_toward(target.global_position)
			# Lunge arrival AND swing contact must both have
			# happened: whichever is later gates the hit.
			_pending_melee = {"damage": damage, "stab": stab,
				"timer": maxf(MELEE_LUNGE_HIT_DELAY_SECS, contact)}
			return
	_pending_melee = {"damage": damage, "stab": stab, "timer": contact}

func _tick_pending_melee(delta: float) -> void:
	if _pending_melee.is_empty():
		return
	_pending_melee["timer"] = float(_pending_melee["timer"]) - delta
	if float(_pending_melee["timer"]) <= 0.0:
		var damage := float(_pending_melee["damage"])
		var stab := bool(_pending_melee["stab"])
		_pending_melee = {}
		if not is_dead:
			_melee_attack(damage, stab)

## Nearest live combatant inside the lunge cone with clear LOS.
func _find_melee_target() -> PlayerCombat:
	if fps_camera == null or not is_inside_tree():
		return null
	var eye := fps_camera.global_position
	var fwd := -fps_camera.global_transform.basis.z
	var best: PlayerCombat = null
	var best_dist := MELEE_LUNGE_RANGE_M
	for node in get_tree().get_nodes_in_group("combatants"):
		var c := node as PlayerCombat
		if c == null or c == self or c.is_dead or c.is_downed:
			continue
		if match_controller != null and match_controller.is_hardpoint() \
				and team_id != 0 and c.team_id == team_id:
			continue # never lunge at a teammate.
		var chest := c.global_position + Vector3.UP * 1.2
		if c.movement != null:
			chest = c.movement.global_position + Vector3.UP * 1.2
		var to := chest - eye
		var dist := to.length()
		if dist < 0.2 or dist > best_dist:
			continue
		if rad_to_deg(fwd.angle_to(to / dist)) > MELEE_LUNGE_CONE_DEG:
			continue
		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(eye, chest)
		query.collision_mask = 1 # world only
		query.collide_with_areas = false
		var exclude: Array[RID] = []
		if movement != null:
			exclude.append(movement.get_rid())
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and eye.distance_to(hit["position"]) < dist - 0.35:
			continue
		best = c
		best_dist = dist
	return best

func _melee_attack(damage: float, stab: bool = false) -> void:
	if fps_camera == null:
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		fps_camera.global_position,
		fps_camera.global_position + (-fps_camera.global_transform.basis.z) * GameConfig.KNIFE_REACH)
	query.collision_mask = ShotPipeline.SHOT_MASK
	query.collide_with_areas = true
	var melee_exclude: Array[RID] = []
	for rid in shot_exclude_rids():
		melee_exclude.append(rid)
	query.exclude = melee_exclude
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return
	var collider: Object = hit["collider"]
	if collider != null and _is_teammate_collider(collider):
		return # friendly fire off (melee).
	if effects != null:
		effects.hit_spark(hit["position"], hit["normal"],
			collider != null and collider.has_method("apply_damage"))
	if collider != null and collider.has_method("apply_damage"):
		# Backstab: attacker behind the victim's FACING (view rig
		# for the local player, whose body rotation is identity).
		var victim := _combat_for_collider(collider)
		var facing := Vector3.FORWARD
		var victim_pos := global_position
		if victim != null:
			facing = Grenade._look_dir(victim)
			victim_pos = victim.movement.global_position \
				if victim.movement != null else victim.global_position
		elif collider is Node3D:
			facing = -(collider as Node3D).global_transform.basis.z
			victim_pos = (collider as Node3D).global_position
		facing.y = 0.0
		var to_attacker := eye_position() - victim_pos
		to_attacker.y = 0.0
		var backstab := facing.length() > 0.01 and to_attacker.length() > 0.01 \
			and to_attacker.normalized().dot(facing.normalized()) < -0.3
		var dmg: float = damage * BACKSTAB_MULT if backstab else damage
		var victim_id: String = _victim_id_for(collider)
		last_hit_zone = ShotPipeline.resolve_zone(collider, "")
		last_hit_armored = ShotPipeline.resolve_armored(collider, -1.0)
		last_hit_armour_broken = false
		var armour_before: float = victim.armor if victim != null else 0.0
		var sync := _sync_for(collider)
		var killed: bool
		if sync != null:
			killed = sync.report_melee_hit(dmg, hit["position"], stab)
		else:
			killed = collider.apply_damage(dmg, false, global_position,
				WeaponDefs.WeaponKind.KNIFE)
		if victim != null and armour_before > 0.0 and victim.armor <= 0.0:
			last_hit_armour_broken = true
		if killed:
			_on_kill()
			if victim_id != "":
				kill_attributed.emit(victim_id, current_weapon)
		hit_confirmed.emit(dmg, false, killed)
		damage_dealt.emit(victim_id, dmg, "torso", killed)
	# play_knife fires at swing start in _execute_melee, not here:
	# this runs at contact, a full windup late for presentation.

## Grenade launch speed from charge hold (pure): tap 8 m/s, full
## 1 s charge 22 m/s. Fast-throw makes every throw full power.
static func grenade_speed(hold_secs: float, fast: bool = false) -> float:
	if fast:
		return 22.0
	return lerpf(8.0, 22.0, clampf(hold_secs, 0.0, 1.0))

## Throw the equipped equipment. hold_secs is BOTH the charge
## (throw power) and the cook (fuse already burned); instant =
## split-throw (full power, full fuse). Holding past the fuse
## overcooks - tick_cook bursts it in the hand before release.
func throw_grenade(hold_secs: float, instant: bool = false) -> void:
	if grenades <= 0 or not _apply_action_cancel("grenade"):
		return
	if fps_camera == null:
		return
	var fuse_total := Grenade.fuse_for_kind(equipment_kind)
	if not instant and hold_secs >= fuse_total:
		_overcook()
		return
	grenades -= 1
	grenades_changed.emit(grenades)
	var grenade: Grenade = Grenade.new()
	grenade.kind = equipment_kind
	var parent: Node = get_tree().current_scene
	if parent == null:
		parent = get_parent()
	parent.add_child(grenade)
	grenade.global_position = muzzle.global_position if muzzle != null else eye_position()
	var dir: Vector3 = -fps_camera.global_transform.basis.z
	var power_hold := 1.0 if instant else hold_secs
	var fuse_left := fuse_total if instant else fuse_total - hold_secs
	grenade.init(dir * grenade_speed(power_hold, fast_throw), self,
		equipment_kind, fuse_left)
	if character_anim != null and character_anim.has_method("play_grenade"):
		character_anim.play_grenade()
	if grenades == 0 and weapon_state != WeaponState.RELOADING:
		swap_weapon()

## --- Cooking (Phase 6): pin pulled on press, fuse burns while
## held, ticks accelerate, arc preview shows the flight, release
## throws with what fuse is left, holding too long bursts it in
## the hand (frag self-damage / self-flash / self-stun / smoke
## at the feet - all through the normal grenade explode path).
func start_cook() -> bool:
	if grenades <= 0 or cooking or not _apply_action_cancel("grenade"):
		return false
	cooking = true
	cook_elapsed = 0.0
	_cook_tick_left = 0.0
	return true

func cook_frac() -> float:
	if not cooking:
		return 0.0
	return clampf(cook_elapsed / Grenade.fuse_for_kind(equipment_kind), 0.0, 1.0)

func tick_cook(delta: float) -> void:
	if not cooking or delta <= 0.0:
		return
	cook_elapsed += delta
	if is_local_player:
		_cook_tick_left -= delta
		if _cook_tick_left <= 0.0:
			AudioManager.play_cook_tick(cook_frac())
			_cook_tick_left = lerpf(0.5, 0.12, cook_frac())
		_update_arc_preview()
	if cook_elapsed >= Grenade.fuse_for_kind(equipment_kind):
		_overcook()

func release_cook() -> void:
	if not cooking:
		return
	cooking = false
	_hide_arc_preview()
	throw_grenade(cook_elapsed)
	cook_elapsed = 0.0

func cancel_cook() -> void:
	cooking = false
	cook_elapsed = 0.0
	_hide_arc_preview()

func _overcook() -> void:
	cooking = false
	cook_elapsed = 0.0
	_hide_arc_preview()
	if grenades <= 0 or fps_camera == null:
		return
	grenades -= 1
	grenades_changed.emit(grenades)
	var grenade: Grenade = Grenade.new()
	grenade.kind = equipment_kind
	var parent: Node = get_tree().current_scene
	if parent == null:
		parent = get_parent()
	parent.add_child(grenade)
	grenade.global_position = muzzle.global_position if muzzle != null else eye_position()
	grenade.init(Vector3.ZERO, self, equipment_kind, 0.05)

## Dotted throw arc while cooking (local player): ballistic
## steps under project gravity, world ray per step, one bounce
## estimate with the grenade's own restitution/friction.
func _update_arc_preview() -> void:
	if effects == null or not arc_preview_enabled or fps_camera == null:
		return
	var origin := muzzle.global_position if muzzle != null else eye_position()
	var dir: Vector3 = -fps_camera.global_transform.basis.z
	var velocity := dir * grenade_speed(cook_elapsed, fast_throw)
	var fuse_left := Grenade.fuse_for_kind(equipment_kind) - cook_elapsed
	var sim := simulate_arc(origin, velocity, fuse_left,
		get_world_3d().direct_space_state, shot_exclude_rids())
	effects.show_arc_preview(sim["points"], sim["bounces"])

func _hide_arc_preview() -> void:
	if effects != null:
		effects.hide_arc_preview()

## Pure arc simulation (space may be null = no bounce checks).
## Returns {points: Array[Vector3], bounces: Array[int]}.
static func simulate_arc(origin: Vector3, velocity: Vector3,
		fuse_left: float, space: PhysicsDirectSpaceState3D = null,
		exclude: Array = []) -> Dictionary:
	var points: Array = []
	var bounces: Array = []
	var pos := origin
	var vel := velocity
	var dt := 0.07
	var steps := mini(28, maxi(2, int(fuse_left / dt)))
	for i in steps:
		vel.y -= GameConfig.GRAVITY * dt
		var next := pos + vel * dt
		if space != null:
			var query := PhysicsRayQueryParameters3D.create(pos, next)
			query.collision_mask = 1 # world only
			query.collide_with_areas = false
			var ex: Array[RID] = []
			for rid in exclude:
				ex.append(rid)
			query.exclude = ex
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				next = hit["position"]
				points.append(next)
				bounces.append(points.size() - 1)
				var normal: Vector3 = hit["normal"]
				vel = vel.bounce(normal) * Grenade.BOUNCE_RESTITUTION
				# Tangential friction on the bounce.
				var tangent := vel - normal * vel.dot(normal)
				vel = normal * vel.dot(normal) + tangent * Grenade.BOUNCE_FRICTION
				pos = next + normal * 0.05
				if vel.length() < 1.2:
					break
				continue
		pos = next
		points.append(pos)
	return {"points": points, "bounces": bounces}

## Regen / plate channel / bleed tick (Phase 4). Public so tests
## and the bot brain can step it deterministically.
func tick_health(delta: float) -> void:
	_tick_health(delta)

func _tick_health(delta: float) -> void:
	if delta <= 0.0 or is_dead:
		return
	_since_damage += delta
	if is_downed:
		if server_health_authority:
			return # server bleed clock broadcasts the state
		# Bleeding: timer runs unless a revive channel is active
		# on us this frame (reviver sets _being_revived_by; it is
		# cleared here each tick so a broken channel resumes bleed).
		if _being_revived_by == null:
			bleed_left -= delta
		_being_revived_by = null
		if bleed_left <= 0.0:
			bleed_left = 0.0
			_die()
		return
	if _plate_channel >= 0.0:
		_plate_channel -= delta
		if _plate_channel <= 0.0:
			_plate_channel = -1.0
			if plates_carried > 0:
				plates_carried -= 1
				armor = minf(MAX_ARMOR, armor + PLATE_ARMOR)
				armor_changed.emit(armor, plates_carried)
				plate_used.emit()
	if regen_enabled() and not server_health_authority and health > 0.0 and health < GameConfig.MAX_HEALTH \
			and _since_damage >= REGEN_DELAY_SECS:
		health = minf(GameConfig.MAX_HEALTH, health + REGEN_RATE * delta)
		health_changed.emit(health)

var _last_hit_from := Vector3.ZERO
var _last_hit_headshot := false
## LAN death event params (server-computed chest-velocity impulse
## + attacker pos), stashed before the health mirror force-dies
## us so the local ragdoll falls away from the real killer.
## Vector3.ZERO = none pending (offline/bot deaths derive their
## own from _last_hit_from exactly as before).
var _pending_death_impulse := Vector3.ZERO

## Record the killing hit's origin/headshot/impulse (LAN death
## event). Called BEFORE force_die, never after.
func set_pending_death(from_pos: Vector3, headshot: bool,
		impulse: Vector3) -> void:
	_last_hit_from = from_pos
	_last_hit_headshot = headshot
	_pending_death_impulse = impulse.limit_length(6.0) \
		if impulse.is_finite() else Vector3.ZERO

func pending_death_impulse() -> Vector3:
	return _pending_death_impulse
# Phase 7: live ragdoll for this body (null = procedural death:
# cap full or rig unresolved). Stopped on respawn.
var _ragdoll: RagdollDeath = null
var ragdoll_active := false # diagnostics/tests

## Attacker position of the killing/last hit (death cam/killcam).
func last_hit_from() -> Vector3:
	return _last_hit_from
func apply_damage(amount: float, _headshot: bool, _from_pos: Vector3 = Vector3.ZERO, weapon_kind: int = -1) -> bool:
	_last_hit_from = _from_pos
	_last_hit_headshot = _headshot
	if match_controller != null and match_controller.is_spawn_protected(roster_id):
		return false
	if is_dead:
		return false
	if amount > 0.0:
		_since_damage = 0.0 # regen delay + plate channel interrupt
		_plate_channel = -1.0
	if is_downed:
		# Finishing damage burns the bleed timer down fast.
		if amount > 0.0:
			bleed_left -= amount * 0.15
			damage_taken.emit(amount, _from_pos)
			# Same micro-shake + damage sound as a standing hit
			# (WZ feel pass: this branch used to return before the
			# feedback below, so finishing fire on a downed player
			# only moved the bleed timer). No aim punch: downed
			# look is not aiming, and the punch would fight the
			# revive/death-cam camera.
			add_screen_shake(clampf(amount / 90.0, 0.06, 0.40))
			if is_local_player:
				AudioManager.play_damage_taken(_from_pos, amount)
			if bleed_left <= 0.0:
				bleed_left = 0.0
				_die()
				return true
		return false
	# Armour absorbs first (plates modes); overflow hits health.
	var remaining := amount
	if armor > 0.0 and remaining > 0.0:
		var absorbed := minf(armor, remaining)
		armor -= absorbed
		remaining -= absorbed
		armor_changed.emit(armor, plates_carried)
		if armor <= 0.0 and is_local_player:
			AudioManager.play_action("armour_plate_break", -4.0)
	health -= remaining
	health = maxf(health, 0.0)
	health_changed.emit(health)
	if amount > 0.0:
		damage_taken.emit(amount, _from_pos)
		add_screen_shake(clampf(amount / 90.0, 0.06, 0.40))
		if is_local_player:
			AudioManager.play_damage_taken(_from_pos, amount)
		_camera_flinch(amount, _from_pos, weapon_kind, _headshot)
	if character_anim != null and character_anim.has_method("play_flinch"):
		character_anim.play_flinch(clampf(amount / 25.0, 0.3, 1.5))
	if health <= 0.0:
		if can_be_downed and amount < DOWNED_OVERKILL:
			_enter_downed()
			return false # downed, not killed: no kill credit yet
		_die()
		return true
	return false

## Aim punch when hit (Phase 5): directional kick scaled by
## damage, weapon and headshot; ADS braces (0.55x) vs hip. Front
## hit punches up, back hit punches down, side hit yaws away
## from the attacker. Rides movement's kick queue so most of it
## recovers instead of permanently offsetting the aim (the old
## flinch wrote the rig rotation directly and never recovered).
var flinch_kick_deg := 0.0 # last kick magnitude (tests/diagnostics)
var last_aim_punch := Vector2.ZERO # (pitch, yaw) deg, +yaw = right

## Per-weapon punch weight: heavy rifles/explosives punch hardest.
static func weapon_punch_mult(weapon_kind: int) -> float:
	match weapon_kind:
		WeaponDefs.WeaponKind.AK:
			return 1.0
		WeaponDefs.WeaponKind.MP5:
			return 0.8
		WeaponDefs.WeaponKind.GLOCK:
			return 0.65
		WeaponDefs.WeaponKind.COLT1911:
			return 0.85
		WeaponDefs.WeaponKind.PUMP_SHOTGUN, \
				WeaponDefs.WeaponKind.MAG_SHOTGUN, \
				WeaponDefs.WeaponKind.SEMI_SHOTGUN:
			return 1.25
		WeaponDefs.WeaponKind.CHASSIS_SNIPER:
			return 1.4
		WeaponDefs.WeaponKind.WOOD_SNIPER:
			return 1.5
		WeaponDefs.WeaponKind.BATTLE_MARKSMAN:
			return 1.2
		WeaponDefs.WeaponKind.GPMG:
			return 1.15
		WeaponDefs.WeaponKind.BULLPUP_SMG, WeaponDefs.WeaponKind.CLASSIC_SMG, WeaponDefs.WeaponKind.FOLDING_SMG:
			return 0.8
		WeaponDefs.WeaponKind.MEGA_AR:
			return 0.95
		WeaponDefs.WeaponKind.SHORT_CARBINE:
			return 0.85
		WeaponDefs.WeaponKind.SERVICE_PISTOL:
			return 0.7
		WeaponDefs.WeaponKind.KNIFE:
			return 0.5
		WeaponDefs.WeaponKind.GRENADE:
			return 1.3
		_:
			return 1.0

## Pure punch math: front/side are dot products of the attacker
## direction with camera forward/right (front 1 = dead ahead,
## side +1 = attacker on the right).
static func aim_punch_for(amount: float, weapon_kind: int, headshot: bool,
		ads: bool, front: float, side: float) -> Vector2:
	var base := clampf(amount * 0.055, 0.20, 1.60) \
		* weapon_punch_mult(weapon_kind) \
		* (1.25 if headshot else 1.0) \
		* (0.55 if ads else 1.0)
	var pitch := base * (0.90 * clampf(front, -1.0, 1.0) + 0.15)
	var yaw := -base * 0.80 * clampf(side, -1.0, 1.0)
	return Vector2(pitch, yaw)

func _camera_flinch(amount: float, from_pos: Vector3,
		weapon_kind: int = -1, headshot: bool = false) -> void:
	if movement == null:
		return
	var front := 1.0
	var side := 0.0
	if from_pos != Vector3.ZERO:
		var to_atk := from_pos - eye_position()
		to_atk.y = 0.0
		if to_atk.length() > 0.01:
			var dir := to_atk.normalized()
			front = dir.dot(movement.camera_forward())
			side = dir.dot(movement.camera_right())
	var punch := aim_punch_for(amount, weapon_kind, headshot, is_ads, front, side)
	last_aim_punch = punch
	flinch_kick_deg = punch.length()
	movement.add_aim_punch(punch.x, punch.y)

## Death drops one carried plate as a world pickup (plates modes).
func _drop_plate_pickup() -> void:
	if not plates_enabled() or plates_carried <= 0 or not is_inside_tree():
		return
	plates_carried -= 1
	var pickup := ArmourPlatePickup.new()
	pickup.one_shot = true
	var parent: Node = get_tree().current_scene
	if parent == null:
		parent = get_parent()
	if parent == null:
		return
	parent.add_child(pickup)
	LootToss.scatter(pickup, global_position + Vector3.UP * 0.5,
		2.1, 1.1) # tight scatter, plate slot

## Death drops one carried equipment as a world pickup.
func _drop_equipment_pickup() -> void:
	if grenades <= 0 or not is_inside_tree():
		return
	var pickup := EquipmentPickup.new()
	pickup.kind = equipment_kind
	pickup.one_shot = true
	var parent: Node = get_tree().current_scene
	if parent == null:
		parent = get_parent()
	if parent == null:
		return
	parent.add_child(pickup)
	LootToss.scatter(pickup, global_position + Vector3.UP * 0.5,
		4.2, 1.2) # tight scatter, equipment slot

## Death drops the gun in hand with its ammo (Patrick
## 2026-12-21). LAN local player: NetManager tracks the drop
## so every phone sees/claims the same gun. Bots/offline:
## local drop only. Remote puppets have no combat, so no dupes.
func _drop_weapon_pickup() -> void:
	if not is_inside_tree() or not GunData.GUN_PATHS.has(current_weapon):
		return
	var net := get_tree().get_first_node_in_group("tryhards_net_manager")
	var drop_id := 0
	if is_local_player and net != null and net.has_method("report_weapon_drop") \
			and net.is_in_match():
		drop_id = net.report_weapon_drop(current_weapon, ammo_in_mag,
			reserve_ammo, _loot_scatter_pos(0.0, 0.9))
		if drop_id < 0:
			return # server owns the spawn (host relay will create it)
	var pickup := WeaponPickup.new()
	pickup.setup(current_weapon, ammo_in_mag, reserve_ammo, drop_id)
	var parent: Node = get_tree().current_scene
	if parent == null:
		parent = get_parent()
	if parent == null:
		pickup.queue_free()
		return
	parent.add_child(pickup)
	LootToss.scatter(pickup, global_position + Vector3.UP * 0.5,
		0.0, 0.9) # tight scatter, gun slot

func _loot_scatter_pos(angle: float, dist: float) -> Vector3:
	var d := clampf(dist, 0.0, LootToss.MAX_SCATTER_M)
	return global_position + Vector3.UP * 0.5 \
		+ Vector3(cos(angle), 0.0, sin(angle)) * d

func _die() -> void:
	_apply_action_cancel("death")
	_pending_melee = {}
	flash_left = 0.0
	stun_left = 0.0
	_drop_weapon_pickup()
	_drop_equipment_pickup()
	is_dead = true
	is_downed = false
	bleed_left = 0.0
	_plate_channel = -1.0
	health = 0.0
	_drop_plate_pickup()
	deaths += 1
	_respawn_timer = respawn_delay_secs
	if character_anim != null and character_anim.has_method("play_death"):
		character_anim.play_death(_last_hit_from, _last_hit_headshot)
	# Phase 7 ragdoll over the procedural death; null (cap/rig)
	# keeps the clip+tilt exactly as before. A LAN death event's
	# impulse (params only) overrides the locally derived one.
	_ragdoll = RagdollDeath.start_for(character_anim, _last_hit_from,
		_last_hit_headshot, _pending_death_impulse)
	_pending_death_impulse = Vector3.ZERO
	ragdoll_active = _ragdoll != null
	if movement != null:
		movement.begin_death_cam(_last_hit_from)
	if effects != null:
		effects.death_burst(global_position + Vector3.UP)
	died.emit()

## MatchController owns the respawn clock (flat delay, or the
## TDM/Domination wave). Main calls this on player_died so the
## BODY revives on the same tick the roster does, instead of the
## flat respawn_delay_secs _die() seeded the timer with.
func override_respawn_wait(secs: float) -> void:
	if is_dead:
		_respawn_timer = maxf(0.0, secs)

func _respawn() -> void:
	if _ragdoll != null and is_instance_valid(_ragdoll):
		_ragdoll.stop()
	_ragdoll = null
	ragdoll_active = false
	_pending_death_impulse = Vector3.ZERO
	is_dead = false
	is_downed = false
	bleed_left = 0.0
	suppression = 0.0
	_suppression_hold = 0.0
	health = GameConfig.MAX_HEALTH
	set_health_mode(health_mode, true)
	grenades = Grenade.SPAWN_COUNTS[equipment_kind]
	grenades_changed.emit(grenades)
	flash_left = 0.0
	flash_total = 0.0
	stun_left = 0.0
	stun_total = 0.0
	# Spray state dies with the life: ray remainder, pattern index
	# and bloom reset, and the camera recovery queue clears (the
	# respawned signal also clears it; explicit = order-proof).
	_shot_index = 0
	_recoil_offset = Vector2.ZERO
	_bloom_deg = 0.0
	_since_last_shot = 99.0
	if movement != null:
		movement.clear_recoil_recovery()
	cancel_cook()
	is_ads = false
	ads_changed.emit(false)
	if viewmodel != null:
		viewmodel.set_ads(false)
	if character_anim != null and character_anim.has_method("set_ads"):
		character_anim.set_ads(false)
	ammo_by_weapon.clear()
	reserve_by_weapon.clear()
	# Respawn with the loadout, not a picked-up gun (it dropped).
	if loadout != null:
		current_weapon = loadout.primary_kind
		previous_weapon = loadout.secondary_kind
		weapon_changed.emit(current_weapon)
	var gun := current_gun()
	ammo_in_mag = gun.mag_size
	reserve_ammo = gun.reserve_cap
	fire_mode = gun.default_fire_mode()
	_set_weapon_state(WeaponState.READY)
	if movement != null and respawn_teleport:
		movement.global_position = ArenaNeon.random_spawn()
	health_changed.emit(health)
	ammo_changed.emit(ammo_in_mag, gun.mag_size)
	if character_anim != null and character_anim.has_method("play_respawn"):
		character_anim.play_respawn()
	respawned.emit()

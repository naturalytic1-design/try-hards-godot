## PlayerCombat — port of Unity Assets/Scripts/Player/PlayerCombat.cs
## (which ported wz-rust/src/weapon/* + src/server/combat.rs + grenades.rs).
## Numbers are the Bevy defs: AK 30/34dmg/2.3s reload, MP5 30/24/2.0s.
## Hitscan with spread; YY swap-cancel; knife; grenade; instant respawn.
##
## ENGINE-SPEC Step 1: combat input arrives ONLY as InputFrame
## buttons (consumed in _physics_process from the frame movement
## consumed this tick, deduped by consumed count) — TouchUI no longer calls
## try_fire/start_reload/swap/knife/grenade/ADS directly. The
## direct methods remain the sim API (bots/netcode/demo/tests call
## them; the frame consumer is one caller). Death/respawn/ADS talk
## to the movement state machine by signals (died/respawned/
## ads_changed), never by writing movement fields.
class_name PlayerCombat
extends Node3D

signal ammo_changed(ammo_in_mag: int, mag_size: int)
signal weapon_changed(weapon_kind: int) # Round-3 F7: the HUD names the weapon (AK • AUTO) — emitted on every swap.
signal grenades_changed(grenades: int) # Round-3 F6: the NADES button shows the count — emitted on throw and on respawn.
signal health_changed(health: float)
signal died
signal respawned
signal fired
signal hit_confirmed(damage: float, headshot: bool, killed: bool)
signal kill_attributed(victim_id: String, weapon_kind: int) # Combat stream: the shooter names the victim (bot roster id / peer id) so MatchController can record_kill.
signal score_changed(kills: int)
signal ads_changed(on: bool) # movement listens: tilt zero + ADS move mult
signal inspect_changed(on: bool)

@export var movement: PlayerMovement:
	set(value):
		movement = value
		_bind_movement_signals()
@export var character_anim: Node
@export var viewmodel: TryHardsViewmodel
@export var muzzle: Node3D
@export var fps_camera: Camera3D

var current_weapon: int = WeaponDefs.WeaponKind.AK
var previous_weapon: int = WeaponDefs.WeaponKind.MP5
var ammo_in_mag := 30
var spare_mags := 999 # FFA: unlimited spare
var grenades := 1 # 1 grenade per life
var health := GameConfig.MAX_HEALTH
var kills := 0 # bot kills this match (score); gun, knife and grenade kills all count (Review F9).
var ammo_by_weapon: Dictionary = {} # Review F5: the mag each weapon holds, so swapping cannot refill it. Keyed by WeaponKind; a weapon never fired yet starts full.
## Gunsmith (BUILD 10): the equipped loadout's tuned resources, keyed
## by WeaponKind. When a resource exists for the current weapon, its
## tuned stats override the stock WeaponDefs numbers (damage, fire
## rate, mag, reload, draw, spread, automatic); falloff and head
## multiplier stay stock. Empty = stock stats exactly.
var deaths := 0 # times the player died this match (Pass 3 answer: stats row)
var shots := 0 # shots fired this match (Pass 3 answer: accuracy)
var hits := 0 # shots that hit a damageable collider (Pass 3 answer: accuracy)

## Accuracy this match (0.0 when nothing has been fired yet).
func accuracy() -> float:
	if shots <= 0:
		return 0.0
	return float(hits) / float(shots)
var is_dead := false
var is_reloading := false
var is_ads := false
var is_inspecting := false # §4 INSPECTING (minimal weapon-state interplay; full weapon SM is Step 3)
var _inspect_timer := 0.0
var tracer_pool: TracerPool = null # set by main.gd; null = no tracers
var effects: EffectsManager = null # set by main.gd; null = no world-space effects
var match_controller: MatchController = null # set by main.gd; null = no spawn protection
@export var respawn_delay_secs: float = GameConfig.RESPAWN_DELAY_SECS # MatchController sets this to 3.0 s; 0 = instant, as shipped.
var last_hit_victim_id: String = "" # roster id ("bot-N") or peer id of the last damageable collider hit.
var last_hit_victim_name: String = "" # display name of that victim ("BOT-N" / player name).

var _fire_timer := 0.0
var _reload_timer := 0.0
## Reload notify timing (audit #8, 2026-12-11): the ammo refills at
## the clip's MAG-SEAT frame, not at the timer end. The viewmodel's
## mag trapezoid seats at t = 0.80 of the reload (mag_curve back to 0
## at 0.80), so the refill lands there; is_reloading stays true until
## the timer ends, so the player still cannot fire early. The refill
## is a one-shot per reload (_reload_refilled); _finish_reload only
## clears is_reloading (with a fallback refill if the seat point was
## somehow missed).
const RELOAD_MAG_SEAT_FRAC := 0.80
var _reload_secs_total := 0.0
var _reload_refilled := false
var _draw_timer := 0.0
var _melee_timer := 0.0 # Round-2 judge M1: the knife had no rate limit — mashing KNIFE was a melee machine gun (~400 DPS vs the intended 125). KNIFE_SLASH_SECS / KNIFE_STAB_SECS were defined and never enforced.
var _yy_cooldown := 0.0
var _yy_fire_delay := 0.0
var _last_swap_time := -10.0
var _respawn_timer := 0.0
var _last_input_count := -1 # movement consumed-frame count already handled (dedupe)
var _ads_desired := false # ADS button held state from frames
var _grenade_press_tick := -1 # tick the GRENADE button went down

var tuned_resources: Dictionary = {}

func _ready() -> void:
	ammo_in_mag = _def()["mag"]
	_bind_movement_signals()

## §1 signal wiring: combat state changes drive the movement
## state machine (DEAD/respawn/ADS) without touching its internals.
func _bind_movement_signals() -> void:
	if movement == null:
		return
	if not died.is_connected(movement.on_combat_died):
		died.connect(movement.on_combat_died)
	if not respawned.is_connected(movement.on_combat_respawned):
		respawned.connect(movement.on_combat_respawned)
	if not ads_changed.is_connected(movement.set_ads_active):
		ads_changed.connect(movement.set_ads_active)

## The stat dict for the current weapon: stock WeaponDefs, overridden
## with the equipped loadout's tuned resource when one exists for it.
func _def() -> Dictionary:
	var d: Dictionary = WeaponDefs.for_kind(current_weapon).duplicate()
	var res: WeaponResource = tuned_resources.get(current_weapon, null)
	if res != null:
		d["damage"] = res.damage
		d["interval_secs"] = res.fire_rate
		d["automatic"] = res.can_auto_shoot
		d["mag"] = res.total_ammo_in_mag
		d["reload_secs"] = res.reload_secs
		d["draw_secs"] = res.draw_secs
		d["spread_stand"] = res.spread_degrees
	return d

## Apply an equipped loadout: the tuned resource for each weapon in
## it, and the starting weapons. Call at match start only (the
## loadout screen is menu-only, never mid-match). A fresh match starts
## with full tuned mags; with no loadout the stock numbers stand.
func apply_loadout(loadout: Loadout) -> void:
	tuned_resources.clear()
	if loadout == null:
		return
	current_weapon = loadout.primary_kind
	previous_weapon = loadout.secondary_kind
	for kind in [loadout.primary_kind, loadout.secondary_kind]:
		var res: WeaponResource = loadout.effective_resource(kind)
		if res != null:
			tuned_resources[kind] = res
	ammo_by_weapon.clear()
	ammo_in_mag = _def()["mag"]

func _process(delta: float) -> void:
	_fire_timer -= delta
	_melee_timer -= delta
	_yy_cooldown -= delta
	_yy_fire_delay -= delta
	if is_reloading:
		_reload_timer -= delta
		# Reload notify (audit #8): refill at the mag-seat frame
		# (0.80 of the reload), not at the timer end. is_reloading
		# stays true until the timer ends, so no early fire.
		if not _reload_refilled and _reload_timer <= (1.0 - RELOAD_MAG_SEAT_FRAC) * _reload_secs_total:
			_reload_refilled = true
			ammo_in_mag = _def()["mag"]
			ammo_changed.emit(ammo_in_mag, _def()["mag"])
		if _reload_timer <= 0.0:
			_finish_reload()
	if _draw_timer > 0.0:
		_draw_timer -= delta
	if is_inspecting:
		_inspect_timer -= delta
		if _inspect_timer <= 0.0:
			cancel_inspect()
	if is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()

func can_fire() -> bool:
	return not is_dead and not is_reloading and _draw_timer <= 0.0 and _yy_fire_delay <= 0.0 \
		and not movement.is_tac_sprinting and ammo_in_mag > 0 \
		and movement.state != PlayerMovement.State.DOWNED \
		and movement.state != PlayerMovement.State.LADDER \
		and movement.state != PlayerMovement.State.DEAD

## InputFrame consumer (§1): one frame per physics tick, the same
## frame movement consumed (parent body ticks before this child).
## Buttons only — move/look are movement's half of the frame.
func _physics_process(_delta: float) -> void:
	if movement == null or movement.current_frame == null:
		return
	var frame: InputFrame = movement.current_frame
	if movement.consumed_frames == _last_input_count:
		return
	_last_input_count = movement.consumed_frames
	# ADS is a held button; toggle only on change so a tac sprint
	# refusing ADS does not re-engage it when the sprint ends
	# (the old button-down/up call semantics, preserved).
	var ads_held: bool = frame.is_held(InputFrame.Btn.ADS)
	if ads_held != _ads_desired:
		_ads_desired = ads_held
		toggle_ads(ads_held)
	if frame.was_pressed(InputFrame.Btn.INSPECT):
		start_inspect()
	if frame.is_held(InputFrame.Btn.FIRE):
		# §4: fire press cancels inspect — same tick, the shot still fires.
		if is_inspecting and frame.was_pressed(InputFrame.Btn.FIRE):
			cancel_inspect()
		try_fire(true, frame.was_pressed(InputFrame.Btn.FIRE))
	if frame.was_pressed(InputFrame.Btn.RELOAD):
		start_reload()
	if frame.was_pressed(InputFrame.Btn.SWAP):
		swap_weapon()
	if frame.was_pressed(InputFrame.Btn.KNIFE):
		knife_slash()
	if frame.was_pressed(InputFrame.Btn.GRENADE):
		_grenade_press_tick = frame.tick
	if frame.was_released(InputFrame.Btn.GRENADE) and _grenade_press_tick >= 0:
		# Sim times the hold from frame ticks (60 Hz), not wall clock.
		throw_grenade(float(frame.tick - _grenade_press_tick) / 60.0)
		_grenade_press_tick = -1

## Weapon inspect (§5): plays the SMG Inspect clip on the viewmodel.
## Refused while dead/reloading/drawing/ADS/tac-sprinting; cancelled
## by fire (§4), reload, swap, knife, grenade, ADS, death.
func start_inspect() -> void:
	if is_dead or is_inspecting or is_reloading or is_ads or _draw_timer > 0.0:
		return
	if movement != null and movement.is_tac_sprinting:
		return
	var duration := 2.0
	if viewmodel != null and viewmodel.has_method("play_inspect"):
		duration = viewmodel.play_inspect()
		if duration <= 0.0:
			return
	is_inspecting = true
	_inspect_timer = duration
	if character_anim != null and character_anim.has_method("set_inspecting"):
		character_anim.set_inspecting(true)
	inspect_changed.emit(true)

func cancel_inspect() -> void:
	if not is_inspecting:
		return
	is_inspecting = false
	_inspect_timer = 0.0
	if viewmodel != null and viewmodel.has_method("cancel_inspect"):
		viewmodel.cancel_inspect()
	if character_anim != null and character_anim.has_method("set_inspecting"):
		character_anim.set_inspecting(false)
	inspect_changed.emit(false)

func try_fire(held: bool, pressed: bool = false) -> void:
	if not held or not can_fire() or _fire_timer > 0.0:
		return
	var def: Dictionary = _def()
	# Review F5: a semi-auto weapon fires only on the rising edge of
	# the FIRE button. Every call site used to pass held=true, so the
	# old `not held` guard was dead code and the Glock fired full-auto.
	if not def["automatic"] and not pressed:
		return
	_fire_timer = def["interval_secs"]
	ammo_in_mag -= 1 # PROPERTY: firing lowers ammo by exactly 1.
	ammo_changed.emit(ammo_in_mag, def["mag"])
	# Drop shot: firing + Crouch held drops to prone while still shooting.
	if movement.crouch_held:
		movement.drop_shot()
	_fire_hitscan(def)
	if character_anim != null and character_anim.has_method("play_fire"):
		character_anim.play_fire()
	fired.emit()
	AudioManager.play_shot()
	if ammo_in_mag == 0:
		start_reload()

## Kill attribution: the roster id of the collider just hit, so the
## shooter can report the kill to MatchController. Also records the
## victim's display name ("BOT-N" for bots, the player name for a
## remote peer). Anything else (world, dummy) is "" / "".
func _victim_id_for(collider: Object) -> String:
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
	last_hit_victim_id = ""
	last_hit_victim_name = ""
	return ""

func _fire_hitscan(def: Dictionary) -> void:
	if fps_camera == null:
		return
	shots += 1 # Pass 3 answer: every trigger pull counts toward accuracy.
	var spread: float = def["spread_stand"]
	if movement.speed > 0.5:
		spread = def["spread_moving"]
	if not movement.is_on_floor():
		spread = def["spread_airborne"]
	if movement.current_pose == PlayerMovement.Pose.CROUCH:
		spread *= def["crouch_mult"]
	if is_ads:
		spread *= 0.3
	var dir: Vector3 = -fps_camera.global_transform.basis.z
	# Apply random spread in the camera's local pitch/yaw.
	var spread_rad: float = deg_to_rad(spread)
	dir = dir.rotated(fps_camera.global_transform.basis.x, randf_range(-spread_rad, spread_rad))
	dir = dir.rotated(Vector3.UP, randf_range(-spread_rad, spread_rad))
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		fps_camera.global_position, fps_camera.global_position + dir * GameConfig.SHOT_RANGE)
	if movement != null:
		query.exclude = [movement.get_rid()] # the camera sits inside the player's capsule
	var hit: Dictionary = space.intersect_ray(query)
	# Fake tracer (Ask 12): muzzle to the hit point, or to max range on a
	# miss — shown even when nothing is hit.
	if tracer_pool != null:
		var tracer_end: Vector3 = fps_camera.global_position + dir * GameConfig.SHOT_RANGE
		if not hit.is_empty():
			tracer_end = hit["position"]
		var tracer_from: Vector3 = muzzle.global_position if muzzle != null else fps_camera.global_position
		tracer_pool.fire(tracer_from, tracer_end)
	if effects != null:
		var flash_from: Vector3 = muzzle.global_position if muzzle != null else fps_camera.global_position
		effects.muzzle_flash(flash_from, dir)
	if hit.is_empty():
		return
	if effects != null:
		effects.hit_spark(hit["position"], hit["normal"])
	var collider: Object = hit["collider"]
	if collider != null and collider.has_method("apply_damage"):
		hits += 1 # Pass 3 answer: a ray that reaches a damageable target.
		var dmg: float = WeaponDefs.damage_at(def, (hit["position"] as Vector3).distance_to(fps_camera.global_position))
		var head: bool = false
		if collider is Node:
			head = (collider as Node).is_in_group("head")
		if head:
			dmg *= def["head_mult"]
		var victim_id: String = _victim_id_for(collider)
		var killed: bool = collider.apply_damage(dmg, head, global_position)
		if killed:
			_on_kill()
			if victim_id != "":
				kill_attributed.emit(victim_id, current_weapon)
		hit_confirmed.emit(dmg, head, killed)
	elif collider is Node and (collider as Node).is_in_group("dummy"):
		# Round-6 F7: a practice dummy is not damageable, but a hit
		# on one is still a hit — hitmarker, no damage, no score.
		_register_dummy_hit(collider as Node)

## Round-6 F7: a dummy hit shows the hitmarker (0 damage, never a
## kill) and pulses the red target disc, so shooting a practice
## target is not silent. Counts toward accuracy (hits) — the player
## hit what they aimed at — but never toward score.
func _register_dummy_hit(dummy: Node) -> void:
	hits += 1
	hit_confirmed.emit(0.0, false, false)
	var disc: Node3D = dummy.get_node_or_null("TargetDisc") as Node3D
	if disc != null:
		var tw: Tween = disc.create_tween()
		tw.tween_property(disc, "scale", Vector3(1.4, 1.4, 1.4), 0.06)
		tw.tween_property(disc, "scale", Vector3.ONE, 0.12)

## Grenade kills count (Review F9): the thrower's combat is passed
## in init, and a kill is reported back to it (_on_kill + the
## hitmarker) instead of silently leaving the score at 0.
func register_grenade_hit(dmg: float, killed: bool, victim_id: String = "") -> void:
	hits += 1
	if killed:
		_on_kill()
		if victim_id != "":
			kill_attributed.emit(victim_id, current_weapon)
	hit_confirmed.emit(dmg, false, killed)
func _on_kill() -> void:
	kills += 1
	score_changed.emit(kills)

func start_reload() -> void:
	cancel_inspect()
	AudioManager.play_reload()
	if is_reloading or is_dead:
		return
	var def: Dictionary = _def()
	if ammo_in_mag == def["mag"]:
		return
	is_reloading = true
	_reload_timer = def["reload_secs"]
	_reload_secs_total = def["reload_secs"]
	_reload_refilled = false
	if character_anim != null and character_anim.has_method("play_reload"):
		# Rifle (AK/MP5) reloads play the weapon-library clip; the Glock
		# keeps Cinevva's "Pistol Reload".
		character_anim.play_reload(current_weapon != WeaponDefs.WeaponKind.GLOCK, def["reload_secs"])

func _finish_reload() -> void:
	is_reloading = false
	# The ammo normally refilled at the mag-seat frame (0.80); this
	# is only a fallback if the seat point was missed (e.g. a reload
	# shorter than one frame). It never double-refills: _reload_refilled
	# is true once the seat refill fired.
	if not _reload_refilled:
		_reload_refilled = true
		ammo_in_mag = _def()["mag"]
		ammo_changed.emit(ammo_in_mag, _def()["mag"])

## Weapon swap. Single tap = normal swap. Rapid double-tap within 200 ms,
## before the draw animation ends = YY: 0.5 s cooldown, 0.25 s fire delay.
## ANY swap cancels a reload in flight and loses the progress (round-2
## break-it: the old code only cancelled on YY, so a plain swap mid-reload
## left the timer running and _finish_reload refilled whatever weapon was
## current when it expired — a free full mag on a weapon never reloaded).
func swap_weapon() -> void:
	if is_dead:
		return
	cancel_inspect()
	var now: float = Time.get_ticks_msec() / 1000.0
	var yy: bool = (now - _last_swap_time) * 1000.0 <= GameConfig.YY_WINDOW_MS \
		and _draw_timer > 0.0 and _yy_cooldown <= 0.0
	_last_swap_time = now
	is_reloading = false # a swap ends the reload for the old weapon
	_reload_timer = 0.0
	if yy:
		_yy_cooldown = GameConfig.YY_COOLDOWN_SECS
		_yy_fire_delay = GameConfig.YY_FIRE_DELAY_SECS
	var tmp: int = current_weapon
	current_weapon = previous_weapon
	previous_weapon = tmp
	# Review F5: the mag travels with the weapon. Swapping away stores
	# the rounds left; swapping back restores them (a weapon never
	# fired yet starts full). The old code refilled to a full mag on
	# every swap — fire one round, swap twice, never reload.
	ammo_by_weapon[previous_weapon] = ammo_in_mag
	if ammo_by_weapon.has(current_weapon):
		ammo_in_mag = int(ammo_by_weapon[current_weapon])
	else:
		ammo_in_mag = _def()["mag"]
	_draw_timer = _def()["draw_secs"]
	ammo_changed.emit(ammo_in_mag, _def()["mag"])
	weapon_changed.emit(current_weapon)
	# BUILD 13 Stream V: every swap animates the third-person rig —
	# the old YY-only call meant a normal swap showed no draw at all
	# on the character. play_swap() fires the Swap OneShot when the
	# rig has one (Cinevva) and starts the procedural over-the-shoulder
	# draw when it does not (UAL). The first-person draw is the
	# viewmodel's weapon_changed listener, unchanged.
	if character_anim != null and character_anim.has_method("play_swap"):
		character_anim.play_swap()

func toggle_ads(on: bool) -> void:
	if on:
		cancel_inspect()
	is_ads = on and not movement.is_tac_sprinting
	ads_changed.emit(is_ads)
	if character_anim != null and character_anim.has_method("set_ads"):
		character_anim.set_ads(is_ads)
	if viewmodel != null:
		viewmodel.set_ads(is_ads)

## Knife: slash 50 dmg / 0.4 s, stab 65 dmg / 1.0 s, reach 1.8 m.
## Round-2 judge M1: one shared swing timer, like _fire_timer for the
## gun — a swing sets it, a swing while it runs is refused, so mashing
## KNIFE cannot beat the intended cadence (and a stab cannot bypass a
## slash's cooldown, or the other way round).
func knife_slash() -> void:
	if is_dead or _melee_timer > 0.0:
		return
	cancel_inspect()
	_melee_timer = GameConfig.KNIFE_SLASH_SECS
	_melee_attack(GameConfig.KNIFE_SLASH_DAMAGE)

func knife_stab() -> void:
	if is_dead or _melee_timer > 0.0:
		return
	_melee_timer = GameConfig.KNIFE_STAB_SECS
	_melee_attack(GameConfig.KNIFE_STAB_DAMAGE)

func _melee_attack(damage: float) -> void:
	if fps_camera == null:
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		fps_camera.global_position,
		fps_camera.global_position + (-fps_camera.global_transform.basis.z) * GameConfig.KNIFE_REACH)
	if movement != null:
		query.exclude = [movement.get_rid()] # the camera sits inside the player's capsule
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return
	if effects != null:
		effects.hit_spark(hit["position"], hit["normal"])
	var collider: Object = hit["collider"]
	if collider != null and collider.has_method("apply_damage"):
		var backstab := false
		if collider is Node3D:
			var to_attacker: Vector3 = (global_position - (collider as Node3D).global_position).normalized()
			backstab = to_attacker.dot((collider as Node3D).global_transform.basis.z) > 0.3
		var dmg: float = damage * 2.0 if backstab else damage
		var victim_id: String = _victim_id_for(collider)
		var killed: bool = collider.apply_damage(dmg, false, global_position)
		if killed:
			_on_kill()
			if victim_id != "":
				kill_attributed.emit(victim_id, current_weapon)
		hit_confirmed.emit(dmg, false, killed)
	if character_anim != null and character_anim.has_method("play_knife"):
		character_anim.play_knife()

## Grenade: fuse 2.5 s, radius 7 m, 98 dmg centre falling linearly,
## hold-to-charge throw strength, hurts the thrower, 1 per life.
func throw_grenade(hold_secs: float) -> void:
	if is_dead or grenades <= 0:
		return
	cancel_inspect()
	if fps_camera == null:
		return
	grenades -= 1
	grenades_changed.emit(grenades)
	var grenade: Grenade = Grenade.new()
	# Round-3: the throw used to add the grenade to current_scene —
	# which is null in the GUT harness (and in any scene-less run),
	# so the throw crashed with "Cannot call method 'add_child' on a
	# null value" (caught by the new NADES GUT test). Fall back to the
	# combat's parent when there is no current scene.
	var parent: Node = get_tree().current_scene
	if parent == null:
		parent = get_parent()
	parent.add_child(grenade)
	grenade.global_position = muzzle.global_position if muzzle != null else global_position + Vector3.UP * 1.4
	var dir: Vector3 = -fps_camera.global_transform.basis.z
	grenade.init(dir * lerpf(8.0, 22.0, clampf(hold_secs, 0.0, 1.0)), self)
	if character_anim != null and character_anim.has_method("play_grenade"):
		character_anim.play_grenade()
	# Round-2 judge m1: the auto-swap used to fire even mid-reload, and
	# the round-2 fix (every swap cancels a reload) turned it into a
	# silent reload-cancel the player never asked for. Reloading keeps
	# the current weapon; the swap still happens when not reloading.
	if grenades == 0 and not is_reloading:
		swap_weapon() # auto-switch back to the rifle

func apply_damage(amount: float, _headshot: bool, _from_pos: Vector3 = Vector3.ZERO) -> bool:
	# Returns true if this damage killed the player.
	# The third arg exists so grenades (which call apply_damage with 3
	# args, like the bot's) can hurt the player too.
	if match_controller != null and match_controller.is_spawn_protected("local"):
		return false # a protected spawn takes no damage.
	if is_dead:
		return false
	health -= amount
	health = maxf(health, 0.0) # PROPERTY: health never goes negative.
	health_changed.emit(health)
	# §3 Layer C hit flinch on the body (strength by damage fraction).
	if character_anim != null and character_anim.has_method("play_flinch"):
		character_anim.play_flinch(clampf(amount / 25.0, 0.3, 1.5))
	if health <= 0.0:
		_die()
		return true
	return false

func _die() -> void:
	cancel_inspect()
	is_dead = true
	health = 0.0
	deaths += 1 # Pass 3 answer: the stats row counts deaths.
	# Round-2 judge n2: a reload left running ticks on the corpse and
	# _finish_reload refills a dead player's mag. Clear it here (the
	# respawn refill already covers the new life), so no reload is ever
	# in flight while dead.
	is_reloading = false
	_reload_timer = 0.0
	_respawn_timer = respawn_delay_secs # 0 = instant, as shipped; MatchController sets 3.0 s.
	if character_anim != null and character_anim.has_method("play_death"):
		character_anim.play_death()
	if effects != null:
		effects.death_burst(global_position + Vector3.UP)
	died.emit()

func _respawn() -> void:
	is_dead = false
	health = GameConfig.MAX_HEALTH
	grenades = 1
	grenades_changed.emit(grenades)
	# Round-2 break-it: dying mid-reload left is_reloading true, so
	# the abandoned timer fired later and refilled the mag a second
	# time. A fresh life starts with full mags and no reload in flight.
	is_reloading = false
	_reload_timer = 0.0
	# Round-2 judge n1: ADS survived death — a player holding ADS when
	# they died respawned still aimed-down-sights. Clear the flag and
	# tell the viewmodel / animation to leave the ADS pose.
	is_ads = false
	ads_changed.emit(false)
	if viewmodel != null:
		viewmodel.set_ads(false)
	if character_anim != null and character_anim.has_method("set_ads"):
		character_anim.set_ads(false)
	ammo_by_weapon.clear() # a fresh life starts with full mags
	ammo_in_mag = _def()["mag"]
	# Combat is a child of the player — move the PLAYER (movement), not
	# this node, or the combat node would teleport off the player.
	if movement != null:
		movement.global_position = ArenaPvP.random_spawn()
	health_changed.emit(health)
	ammo_changed.emit(ammo_in_mag, _def()["mag"])
	if character_anim != null and character_anim.has_method("play_respawn"):
		character_anim.play_respawn()
	respawned.emit()

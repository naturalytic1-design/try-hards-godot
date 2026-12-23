## EffectsManager — all visual effects for Try Hards (Effects stream).
##
## RENDERER RULE (the whole file exists because of it): the game runs on
## the Compatibility renderer, where GPUParticles3D SILENTLY RENDER
## NOTHING. So every effect here is either CPUParticles3D (CPU-simulated,
## renders fine on Compatibility) or a pooled mesh (quad / box / ring).
## There is intentionally NO GPUParticles3D anywhere in this file — a
## GUT test (test/test_effects.gd) greps this source and scans the live
## node tree for it.
##
## PERFORMANCE: every effect is pooled (no allocation per shot), capped
## (see the MAX_* consts; per-level budgets below them scale the
## amounts down on Low/Medium via set_graphics_level), short-lived,
## and self-terminating — _process()
## retires each effect when its timer expires, so nothing ever emits
## forever. A pooled (inactive) node is hidden AND process_mode
## DISABLED (no _process/_physics_process, no internal CPUParticles
## update) and never casts a shadow; the manager itself set_process(false)
## while idle, so an idle pool costs zero callbacks per frame (measured:
## 90 descendants, all process-enabled + manager scanning 72 slots/frame
## before this; 0 callbacks idle after). Total worst-case live particles:
## 6 sparks x 10 + 4 deaths x 24 + 4 smoke x 12 = 216, briefly.
##
## THE LOCAL MUZZLE FLASH already exists in the viewmodel (Gun stream:
## viewmodel.gd flash pool, camera-child quads). muzzle_flash() here is
## the WORLD-SPACE flash — for REMOTE players (their gun tip, seen by
## you) and for any world-space shot. Do not rewire the local flash.
##
## INTEGRATION (for the rebuild lead — the manager is NOT wired in yet;
## main.gd must create it and hand the reference to the call sites):
##
##   main.gd _ready(), next to the TracerPool creation:
##     var effects := EffectsManager.new()
##     effects.name = "EffectsManager"
##     add_child(effects)
##     _combat.effects = effects          # needs one new `var effects`
##                                        # line in player_combat.gd
##     _spawner.effects = effects        # bots' deaths + tracers
##
##   Call sites (one line each):
##   1. muzzle_flash — scripts/player_combat.gd _fire_hitscan(), right
##      after the tracer block:
##        if effects != null: effects.muzzle_flash(muzzle.global_position, dir)
##      Remote players: Net stream, wherever a remote shot is applied
##      (player_sync / bot fire): effects.muzzle_flash(their_muzzle, dir).
##   2. hit_spark — scripts/player_combat.gd _fire_hitscan(), after
##      `if hit.is_empty(): return`:
##        if effects != null: effects.hit_spark(hit["position"], hit["normal"])
##      Flesh hits also spawn the zone-scaled billboard pop + additive
##      flinch nudge on the target body (resolved internally; the
##      optional target/zone args only sharpen that resolution).
##      (Also covers knife: _melee_attack() after a hit — same one line
##      with the ray hit position/normal.)
##   3. tracer — scripts/player_combat.gd already calls tracer_pool.fire().
##      Either leave it (the shared TracerPool IS the tracer), or route
##      it through here: effects.tracer(from, to) forwards to the shared
##      pool when main.gd sets effects.tracer_pool, else uses its own
##      internal pool. Bots already use the shared pool the same way.
##   4. death_burst — scripts/player_combat.gd _die(), before died.emit():
##        if effects != null: effects.death_burst(global_position + Vector3.UP)
##      scripts/bot_controller.gd apply_damage(), where died.emit(self):
##        effects.death_burst(global_position + Vector3.UP * 0.9)
##      (BotController gets the ref from the spawner, same as tracer_pool.)
##   5. kill_confirm — scripts/touch_ui.gd _on_hit_confirmed(), inside
##      `if killed:` (next to kill_feed_add):
##        if effects != null: effects.kill_confirm()
##      Distinct from the hitmarker by design: the hitmarker is a white
##      "X" for 0.12 s; this is a white/red "ELIMINATED" banner for 1.0 s.
##   6. smoke_puff — scripts/grenade.gd _explode(), first line:
##        var fx = get_tree().get_first_node_in_group("effects")
##        if fx != null: fx.smoke_puff(global_position)
##      (Grenade has no effects ref; the group lookup is the fallback.
##      death_burst() also calls smoke_puff() internally, so every
##      death already leaves a smoke puff.)
##   Fallback lookup anywhere: get_tree().get_first_node_in_group("effects")
##   — the manager adds itself to that group in _ready().
class_name EffectsManager
extends Node3D

## --- Performance caps (hard limits, enforced by construction) ---
const MAX_SPARK_PARTICLES := 10   # per hit-spark burst (capped 2026-12-23)
const MAX_DEATH_PARTICLES := 18   # per death burst
const MAX_SMOKE_PARTICLES := 10   # per smoke puff
const MAX_TOTAL_PARTICLES := 320  # hard cap incl. flash pool; profile worst case High 266 + flash 36 = 302
const SMOKE_CLOUD_POOL_SIZE := 3
const SMOKE_CLOUD_PARTICLES := 18 # per cloud (per-burst cap), scaled by level
const FLASH_BURST_POOL_SIZE := 2
const FOOTSTEP_POOL_SIZE := 4 # dust puffs at footfalls (all surfaces)
const FOOTSTEP_PARTICLES := [2, 3, 4] # per puff by level; High profile total 266 <= cap
const FLASH_BURST_PARTICLES := 12 # capped 2026-12-23 (was 16)
const ARC_DOT_POOL_SIZE := 28
const FLASH_POOL_SIZE := 4
const SPARK_POOL_SIZE := 6
const HIT_FLASH_POOL_SIZE := 8 # pooled billboard pop at a flesh hit point
const HIT_FLASH_SIZE := 0.24 # quad metres at torso scale (head x1.5)
const TRACER_POOL_SIZE := 6
const DEATH_POOL_SIZE := 4
const SMOKE_POOL_SIZE := 4
const DECAL_POOL_SIZE := 24
const BLOOD_DECAL_POOL_SIZE := 32 # Phase 4: body + wall blood, capped pool
const BLOOD_DECAL_LIFETIME := 12.0
const CASING_POOL_SIZE := 16
const PROJECTILE_POOL_SIZE := 8
const DECAL_LIFETIME := 6.0
const CASING_LIFETIME := 1.6

const FLASH_VISIBLE_SECS := 0.04 # Patrick 2026-12-17: flash drastically reduced
const FLASH_QUAD_SIZE := 0.10 # was 0.30 — blocked the screen
const FLASH_CORE_RADIUS := 0.02 # was 0.06
const TRACER_LIFETIME := 0.14 # matches TracerPool fade life
const TRACER_THICKNESS := 0.004 # as thin as possible, still visible
const KILL_CONFIRM_SECS := 1.6
## Multi-kill medals (BO6 feel, 2026-12-21): kills chained inside
## the window escalate the banner's second line. Window is BO6's
## ~4 s multi-kill chain. Cyan accent (Patrick), never yellow.
const KILL_STREAK_WINDOW_SECS := 4.0
const KILL_MEDAL_COLOR := Color(1.0, 0.48, 0.08, 1.0)
const KILL_HEADSHOT_COLOR := Color(1.0, 0.35, 0.15, 1.0)

## Medal line for a chained-kill count ("" below a double).
## DEDUPE (merge 2026-12-21): RewardLayer owns medal definitions,
## points and the announcer; this banner only echoes the same
## rapid-medal title under ELIMINATED, so names can never drift
## (feel alone called 4 FURY / 5 FRENZY / 6 RAMPAGE; RewardLayer
## calls them QUAD / FURY and caps the rapid chain at 5, so a
## 6+ chain keeps showing FURY KILL). Window matches
## RewardLayer.RAPID_WINDOW_SECS (4 s).
static func medal_for_streak(count: int) -> String:
	if count < 2:
		return ""
	var id := String(RewardLayer.RAPID_MEDALS.get(mini(count, 5), ""))
	return String(RewardLayer.MEDALS[id]["title"]) if id != "" else ""

## Next streak count: chain inside the window, else restart at 1.
static func streak_next(prev_count: int, secs_since_last: float) -> int:
	return prev_count + 1 if secs_since_last <= KILL_STREAK_WINDOW_SECS else 1

## Optional shared tracer pool (main.gd's TracerPool). When set,
## tracer() forwards to it so there is exactly one tracer system in
## the game; when null, the internal pool below is used instead.
var tracer_pool: TracerPool = null

var _flash_pool: Array[Node3D] = []
var _flash_timers: Array[float] = []
var _flash_life: Array[float] = []
var _flash_next := 0
var _spark_pool: Array[CPUParticles3D] = []
var _spark_timers: Array[float] = []
var _spark_next := 0
var _hit_flash_pool: Array[MeshInstance3D] = []
var _hit_flash_timers: Array[float] = []
var _hit_flash_life: Array[float] = []
var _hit_flash_scale: Array[float] = []
var _hit_flash_next := 0
## Last flesh-hit reaction resolved (tests/diagnostics): zone, scale,
## flinch strength, spark amount, whether a target anim was nudged.
var last_hit_reaction: Dictionary = {}
var _tracers: Array[MeshInstance3D] = []
var _tracer_timers: Array[float] = []
var _tracer_next := 0
var _death_pool: Array[CPUParticles3D] = []
var _death_timers: Array[float] = []
var _death_next := 0
var _death_rings: Array[MeshInstance3D] = []
var _smoke_pool: Array[CPUParticles3D] = []
var _smoke_timers: Array[float] = []
var _smoke_next := 0

var _decal_pool: Array[MeshInstance3D] = []
var _decal_timers: Array[float] = []
var _decal_next := 0
var _blood_pool: Array[MeshInstance3D] = []
var _blood_timers: Array[float] = []
var _blood_next := 0
var _casing_pool: Array[MeshInstance3D] = []
var _casing_vel: Array[Vector3] = []
var _casing_spin: Array[Vector3] = []
var _casing_timers: Array[float] = []
var _casing_next := 0
var _projectile_pool: Array[MeshInstance3D] = []
var _projectile_state: Array[Dictionary] = []
var _projectile_next := 0
var _cloud_pool: Array[CPUParticles3D] = []
var _cloud_timers: Array[float] = []
var _cloud_next := 0
var _burst_pool: Array[CPUParticles3D] = []
var _burst_timers: Array[float] = []
var _burst_next := 0
var _footstep_pool: Array[CPUParticles3D] = []
var _footstep_timers: Array[float] = []
var _footstep_next := 0
## Last footstep puff resolved (tests/diagnostics): surface, colour,
## amount, position — recorded even if the pool is somehow empty.
var last_footstep_puff: Dictionary = {}
var _arc_dots: Array[MeshInstance3D] = []
var _long_fx_acc := 0.0 # decal/blood retire accumulator (4 Hz scan)
var _anim_group_cache: Array[Node] = []
var _anim_group_msec := -100000
var _arc_visible := false

# Smoke volumes (Phase 6): gameplay registry, static so bot
# perception / aim assist can query without an effects instance.
# {pos, radius, until_msec}. Visual clouds are pooled below;
# the registry is what blocks sight.
static var _smoke_volumes: Array[Dictionary] = []

static func register_smoke_volume(pos: Vector3, radius: float, secs: float) -> void:
	_prune_smoke_volumes()
	_smoke_volumes.append({"pos": pos, "radius": radius,
		"until_msec": Time.get_ticks_msec() + int(secs * 1000.0)})

static func clear_smoke_volumes() -> void:
	_smoke_volumes.clear()

static func smoke_volume_count() -> int:
	_prune_smoke_volumes()
	return _smoke_volumes.size()

static func _prune_smoke_volumes() -> void:
	var now := Time.get_ticks_msec()
	for i in range(_smoke_volumes.size() - 1, -1, -1):
		if now >= int(_smoke_volumes[i]["until_msec"]):
			_smoke_volumes.remove_at(i)

## Does an active smoke cloud block sight along segment a-b?
## The segment must pass through the cloud's core (0.85 radius),
## so grazing the edge does not blind anyone.
static func smoke_blocks_segment(a: Vector3, b: Vector3) -> bool:
	if _smoke_volumes.is_empty():
		return false
	_prune_smoke_volumes()
	for vol in _smoke_volumes:
		var near := PlayerCombat.segment_point_closest(a, b, vol["pos"])
		if float(near["dist"]) < float(vol["radius"]) * 0.85:
			return true
	return false
## Nodes ever allocated by this manager (pool builds only). The §4
## pool test asserts this stays flat during sustained fire.
var allocated_nodes := 0
var _graphics_level := 1 # Medium amounts until main applies settings (safe default, never High)
# Effects quality (Patrick 2026-12-20 Phase 8): -1 = AUTO (follow
# the graphics tier, the old behaviour), else 0/1/2 particle
# budget chosen by the player regardless of tier.
var _effects_quality := -1
var _applied_particle_level := 1

## Particle budget per level (FeelAdaptiveQuality profile:
## Low 140 / Medium 206 / High 266 worst-case live, all pools). Amounts apply
## to the NEXT burst (a live burst keeps its count); guarded so a
## same-level settings re-apply writes nothing.
func set_graphics_level(level: int) -> void:
	_graphics_level = clampi(level, 0, 2)
	_apply_particle_level()

func set_effects_quality(quality: int) -> void:
	_effects_quality = clampi(quality, -1, 2)
	_apply_particle_level()

func effects_quality() -> int:
	return _effects_quality

## The level whose particle counts are live right now.
func particle_level() -> int:
	return _effects_quality if _effects_quality >= 0 else _graphics_level

func _apply_particle_level() -> void:
	var level := particle_level()
	if level == _applied_particle_level and not _spark_pool.is_empty():
		return
	_applied_particle_level = level
	var profile := FeelAdaptiveQuality.profile_for(level)
	for p in _spark_pool:
		p.amount = int(profile["particle_spark"])
	for p in _death_pool:
		p.amount = int(profile["particle_death"])
	for p in _smoke_pool:
		p.amount = int(profile["particle_smoke"])
	for p in _cloud_pool:
		p.amount = int(profile["particle_cloud"])
	for p in _burst_pool:
		p.amount = int(profile["particle_burst"])
	for p in _footstep_pool:
		p.amount = int(profile["particle_footstep"])
	for node in _flash_pool:
		(node.get_node("Sparks") as CPUParticles3D).amount = [2, 4, 6][level]
		(node.get_node("Smoke") as CPUParticles3D).amount = [1, 2, 3][level]

func graphics_level() -> int:
	return _graphics_level

var _kill_layer: CanvasLayer
var _kill_root: Control
var _kill_label: Label
var _kill_victim: Label
var _kill_sub_label: Label # medal / HEADSHOT second line (feel), under the UI plate
var _kill_t := 0.0
var _kill_streak := 0
var _last_kill_msec := -100000


func _ready() -> void:
	add_to_group("effects")
	_build_flash_pool()
	_build_spark_pool()
	_build_hit_flash_pool()
	_build_tracer_pool()
	_build_death_pool()
	_build_smoke_pool()
	_build_decal_pool()
	_build_blood_pool()
	_build_casing_pool()
	_build_projectile_pool()
	_build_cloud_pool()
	_build_burst_pool()
	_build_footstep_pool()
	_build_arc_pool()
	_build_kill_confirm()
	allocated_nodes = find_children("*", "", true, false).size()
	set_process(false) # idle pool: zero callbacks until the first spawn


## --- Pool activation: inactive = hidden + process-disabled ---
## visible=false alone still leaves CPUParticles3D in the process list
## (internal update called every frame) and every node in the tree's
## process/physics iteration. DISABLED removes the whole subtree from
## both; rendering is governed by `visible`, so re-activating is just
## process_mode back to INHERIT + visible. No pooled node has a physics
## body (projectiles raycast from the manager), so DISABLED also covers
## the physics side.
# Pooled-node descendant lists, resolved once per node: _activate/
# _deactivate run on every spawn/retire (every shot/hit/footstep)
# and find_children() allocated + scanned the subtree each time.
# Keyed by instance id with a weakref guard so a freed node's id
# being reused can never resurrect a stale child list.
static var _desc_cache: Dictionary = {} # id -> [WeakRef, Array[Node]]

static func _descendants(node: Node) -> Array:
	var id := node.get_instance_id()
	var hit: Array = _desc_cache.get(id, [])
	if hit.size() == 2 and (hit[0] as WeakRef).get_ref() == node:
		return hit[1]
	var kids: Array = node.find_children("*", "", true, false)
	_desc_cache[id] = [weakref(node), kids]
	return kids

static func _activate(node: Node) -> void:
	node.process_mode = Node.PROCESS_MODE_INHERIT
	for child in _descendants(node):
		child.process_mode = Node.PROCESS_MODE_INHERIT
	if node is Node3D:
		(node as Node3D).visible = true
	elif node is CanvasItem:
		(node as CanvasItem).visible = true


static func _deactivate(node: Node) -> void:
	if node is Node3D:
		(node as Node3D).visible = false
	elif node is CanvasItem:
		(node as CanvasItem).visible = false
	node.process_mode = Node.PROCESS_MODE_DISABLED
	for child in _descendants(node):
		child.process_mode = Node.PROCESS_MODE_DISABLED


func _wake() -> void:
	set_process(true)


static func _timers_live(timers: Array[float]) -> bool:
	for t in timers:
		if t > 0.0:
			return true
	return false

func _any_live() -> bool:
	# No array-of-arrays literal: this runs every _process frame.
	if _kill_t > 0.0:
		return true
	return _timers_live(_flash_timers) or _timers_live(_spark_timers) \
		or _timers_live(_hit_flash_timers) or _timers_live(_tracer_timers) \
		or _timers_live(_death_timers) or _timers_live(_smoke_timers) \
		or _timers_live(_decal_timers) or _timers_live(_blood_timers) \
		or _timers_live(_casing_timers) or _timers_live(_cloud_timers) \
		or _timers_live(_burst_timers) or _timers_live(_footstep_timers) \
		or active_projectile_count() > 0


## WZ decay: peak on frame 1, then shrink toward the tip + light
## falls off squared — longer visible life without blocking aim.
static func decay_flash_node(node: Node3D, frac_left: float) -> void:
	var f := clampf(frac_left, 0.0, 1.0)
	var base: Vector3 = node.get_meta("flash_base_scale", Vector3.ONE)
	node.scale = base * (0.45 + 0.55 * f)
	var fl := node.get_node_or_null("FlashLight") as OmniLight3D
	if fl != null:
		fl.light_energy = float(node.get_meta("flash_base_light", 0.0)) * f * f


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	for i in _flash_pool.size():
		if _flash_timers[i] > 0.0:
			_flash_timers[i] -= delta
			var fl := _flash_pool[i].get_node_or_null("FlashLight") as OmniLight3D
			if i < _flash_life.size() and _flash_life[i] > 0.0:
				decay_flash_node(_flash_pool[i],
					_flash_timers[i] / _flash_life[i])
			if _flash_timers[i] <= 0.0:
				if fl != null:
					fl.light_energy = 0.0
				# Retire fully inert: emitting flag off, not just
				# hidden/process-disabled (pool contract).
				for kind in ["Sparks", "Smoke"]:
					var p := _flash_pool[i].get_node_or_null(kind) as CPUParticles3D
					if p != null:
						p.emitting = false
				_deactivate(_flash_pool[i])
	for i in _spark_pool.size():
		if _spark_timers[i] > 0.0:
			_spark_timers[i] -= delta
			if _spark_timers[i] <= 0.0:
				_spark_pool[i].emitting = false
				# Zone scaling shrinks amount per burst; restore the
				# profile budget so max_total_particles() stays exact.
				_spark_pool[i].amount = _spark_base_amount()
				_deactivate(_spark_pool[i])
	for i in _hit_flash_pool.size():
		if _hit_flash_timers[i] > 0.0:
			_hit_flash_timers[i] -= delta
			var node := _hit_flash_pool[i]
			if _hit_flash_timers[i] <= 0.0:
				_deactivate(node)
			else:
				# Expand + fade over the pop life (billboard quad).
				var t: float = 1.0 - _hit_flash_timers[i] / _hit_flash_life[i]
				var s: float = _hit_flash_scale[i] * (1.0 + 0.6 * t)
				node.scale = Vector3(s, s, s)
				var mat := node.material_override as StandardMaterial3D
				if mat != null:
					var c: Color = mat.albedo_color
					c.a = 0.85 * (1.0 - t)
					mat.albedo_color = c
	for i in _tracers.size():
		if _tracer_timers[i] > 0.0:
			_tracer_timers[i] -= delta
			if _tracer_timers[i] <= 0.0:
				_deactivate(_tracers[i])
	for i in _death_pool.size():
		if _death_timers[i] > 0.0:
			_death_timers[i] -= delta
			var t: float = clampf(_death_timers[i] / _death_pool[i].lifetime, 0.0, 1.0)
			# The ring expands and fades as the burst dies.
			var ring: MeshInstance3D = _death_rings[i]
			var s: float = 1.0 + (1.0 - t) * 2.5
			ring.scale = Vector3(s, 1.0, s)
			var mat := ring.material_override as StandardMaterial3D
			if mat != null:
				var c: Color = mat.albedo_color
				c.a = 0.55 * t
				mat.albedo_color = c
			if _death_timers[i] <= 0.0:
				_death_pool[i].emitting = false
				_deactivate(_death_pool[i])
				_deactivate(ring)
	for i in _smoke_pool.size():
		if _smoke_timers[i] > 0.0:
			_smoke_timers[i] -= delta
			if _smoke_timers[i] <= 0.0:
				_smoke_pool[i].emitting = false
				_deactivate(_smoke_pool[i])
	# Decals/blood live 6-12 s with no per-frame visual update:
	# scanning 56 slots every frame to decrement them is waste.
	# Accumulate and retire at 4 Hz (expiry lands <=0.25 s late on a
	# 6 s+ decal — invisible). A single large delta still retires in
	# one call, so tests stepping _process(6.1) see the same result.
	_long_fx_acc += delta
	if _long_fx_acc >= 0.25:
		var step := _long_fx_acc
		_long_fx_acc = 0.0
		for i in _decal_pool.size():
			if _decal_timers[i] > 0.0:
				_decal_timers[i] -= step
				if _decal_timers[i] <= 0.0:
					_deactivate(_decal_pool[i])
		for i in _blood_pool.size():
			if _blood_timers[i] > 0.0:
				_blood_timers[i] -= step
				if _blood_timers[i] <= 0.0:
					_release_blood(i)
	for i in _casing_pool.size():
		if _casing_timers[i] > 0.0:
			_casing_timers[i] -= delta
			var casing := _casing_pool[i]
			_casing_vel[i].y -= 9.8 * delta
			casing.global_position += _casing_vel[i] * delta
			casing.rotation += _casing_spin[i] * delta
			if casing.global_position.y < 0.02 and _casing_vel[i].y < 0.0:
				casing.global_position.y = 0.02
				_casing_vel[i].y *= -0.35
				_casing_vel[i].x *= 0.6
				_casing_vel[i].z *= 0.6
			if _casing_timers[i] <= 0.0:
				_deactivate(casing)
	for i in _cloud_pool.size():
		if _cloud_timers[i] > 0.0:
			_cloud_timers[i] -= delta
			if _cloud_timers[i] <= 0.0:
				_cloud_pool[i].emitting = false
				_deactivate(_cloud_pool[i])
	for i in _burst_pool.size():
		if _burst_timers[i] > 0.0:
			_burst_timers[i] -= delta
			if _burst_timers[i] <= 0.0:
				_burst_pool[i].emitting = false
				_deactivate(_burst_pool[i])
	for i in _footstep_pool.size():
		if _footstep_timers[i] > 0.0:
			_footstep_timers[i] -= delta
			if _footstep_timers[i] <= 0.0:
				_footstep_pool[i].emitting = false
				_deactivate(_footstep_pool[i])
	_update_projectiles(delta)
	if _kill_t > 0.0:
		_kill_t -= delta
		_update_kill_confirm(delta)
	if not _any_live():
		set_process(false) # idle again: zero callbacks until next spawn


## Basis whose -Z points along `dir`, safe for near-vertical directions
## (Basis.looking_at() degenerates when dir is parallel to its up).
static func _basis_along(dir: Vector3) -> Basis:
	var d: Vector3 = dir.normalized()
	if d.length_squared() < 0.01:
		d = Vector3.FORWARD
	var up := Vector3.UP
	if absf(d.dot(Vector3.UP)) > 0.9:
		up = Vector3.FORWARD
	return Basis.looking_at(d, up)


## --- 1. Muzzle flash (world-space; local flash lives in viewmodel) ---
##
## Two crossed unshaded quads + a bright core sphere, so the flash
## reads from any angle (a single quad vanishes edge-on). Random roll
## per shot so repeated shots do not look stamped.
func muzzle_flash(at: Vector3, direction: Vector3, scale_mult: float = 1.0,
		weapon_id: String = "", suppressed: bool = false) -> void:
	if _flash_pool.is_empty():
		return
	var idx: int = _flash_next
	_flash_next = (_flash_next + 1) % FLASH_POOL_SIZE
	var node: Node3D = _flash_pool[idx]
	var dir: Vector3 = direction.normalized()
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	# Legacy callers encode suppressor/flash-hider in scale_mult.
	var prof := MuzzleFlashProfile.profile_for(weapon_id,
		suppressed or scale_mult < 0.35)
	node.global_transform = Transform3D(_basis_along(dir), at)
	node.scale = Vector3.ONE * clampf(scale_mult, 0.35, 1.3) \
		if not bool(prof["suppressed"]) else Vector3.ONE
	_activate(node)
	apply_flash_profile(node, prof)
	var lvl := particle_level()
	(node.get_node("Sparks") as CPUParticles3D).amount = \
		mini((node.get_node("Sparks") as CPUParticles3D).amount, [2, 4, 6][lvl])
	(node.get_node("Smoke") as CPUParticles3D).amount = \
		mini((node.get_node("Smoke") as CPUParticles3D).amount, [1, 2, 3][lvl])
	_flash_timers[idx] = float(prof["secs"])
	_flash_life[idx] = float(prof["secs"])
	_wake()


## --- 2. Hit spark / flesh burst at the impact point ---
## Wall hits: white-hot sparks. Flesh hits (Patrick 2026-12-19:
## feedback was meh): a distinct dark-red burst, bigger and slower,
## so a body hit reads instantly vs a wall hit. Same pool/budget —
## per-emitter material + particle scale/velocity switch per burst.
##
## CHARACTER REACTION (flesh only, same frame, no extra wiring):
## the burst is zone-scaled (head > torso > limb: particle count,
## size, speed), a pooled billboard pop flashes at the hit point,
## and the target body gets an additive flinch nudge
## (CharacterAnimation.play_hit_nudge — Layer C envelope, no clip).
## Audit: bots/local already flinch via PlayerCombat.apply_damage
## (trigger_flinch restarts, never stacks, so no double amplitude);
## remote puppets never apply damage locally (server claim), so
## this nudge is their only visible hit reaction. `target`/`zone`
## are optional precision overrides for the coordinator (pass the
## collider's owner_body + result zone); without them the zone
## derives from `headshot` and the target resolves to the nearest
## "character_anim" body axis within 0.55 m of the hit point.

## Canonical reaction zone: explicit zone wins, else head/torso
## from the headshot flag (the only zone data old callers pass).
static func hit_reaction_zone(zone: String, headshot: bool) -> String:
	match zone:
		"head", "neck", "chest", "abdomen", "torso", \
		"upper_arm", "lower_arm", "hand", "thigh", "calf":
			return zone
		_:
			return "head" if headshot else "torso"

## Visual scale per zone (head pops hardest, limbs least).
static func hit_zone_scale(zone: String, headshot: bool) -> float:
	match hit_reaction_zone(zone, headshot):
		"head":
			return 1.5
		"neck":
			return 1.25
		"chest", "abdomen", "torso":
			return 1.0
		_:
			return 0.65 # arms / hand / thigh / calf

## Additive flinch strength per zone (head snaps, torso jolts,
## limb twitches). Distinct head-vs-torso is the point.
static func hit_flinch_strength(zone: String, headshot: bool) -> float:
	match hit_reaction_zone(zone, headshot):
		"head":
			return 1.4
		"neck":
			return 1.15
		"chest", "abdomen", "torso":
			return 0.85
		_:
			return 0.5

func _spark_base_amount() -> int:
	return int(FeelAdaptiveQuality.profile_for(particle_level())["particle_spark"])

func hit_spark(at: Vector3, normal: Vector3, flesh := false,
		headshot := false, target: Node = null, zone := "") -> void:
	if _spark_pool.is_empty():
		return
	var idx: int = _spark_next
	_spark_next = (_spark_next + 1) % SPARK_POOL_SIZE
	var p: CPUParticles3D = _spark_pool[idx]
	var n: Vector3 = normal.normalized()
	if n.length_squared() < 0.01:
		n = Vector3.UP
	p.global_transform = Transform3D(_basis_along(n), at)
	var mat := (p.mesh as QuadMesh).material as StandardMaterial3D
	if flesh:
		var rzone := hit_reaction_zone(zone, headshot)
		var zscale := hit_zone_scale(zone, headshot)
		mat.albedo_color = Color(0.55, 0.04, 0.04)
		mat.emission = Color(0.45, 0.02, 0.02)
		mat.emission_energy_multiplier = 0.7
		# Zone-scaled count, scaled DOWN from the profile budget
		# (head = full budget, torso 2/3, limb ~43%) so the
		# particle cap never grows.
		p.amount = clampi(int(round(float(_spark_base_amount())
			* zscale / 1.5)), 3, MAX_SPARK_PARTICLES)
		p.scale_amount_min = 1.2 * zscale
		p.scale_amount_max = 1.7 * zscale
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 4.5 * zscale
		p.gravity = Vector3(0, -14.0, 0)
		p.spread = 75.0
		_spawn_hit_flash(at, n, rzone, zscale)
		var strength := hit_flinch_strength(zone, headshot)
		var nudged := _nudge_target(at, target, strength)
		last_hit_reaction = {"zone": rzone, "scale": zscale,
			"strength": strength, "amount": p.amount,
			"nudged": nudged, "position": at}
	else:
		# Wall hit: pale grey-white dust/sparks, faint orange tail.
		# Never yellow (Patrick 2026-12-20).
		mat.albedo_color = Color(0.82, 0.82, 0.85)
		mat.emission = Color(0.85, 0.38, 0.12)
		mat.emission_energy_multiplier = 0.9
		p.amount = _spark_base_amount()
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.1
		p.initial_velocity_min = 4.0
		p.initial_velocity_max = 8.0
		p.gravity = Vector3(0, -9.8, 0)
		p.spread = 60.0
	_activate(p) # before restart(): a disabled emitter does not update
	p.restart()
	_spark_timers[idx] = p.lifetime + 0.1
	_wake()

## Pooled billboard pop at the flesh hit point: one quad, expands
## and fades, head bigger/brighter/longer than torso than limb.
## Billboard material (Compatibility-safe, no GPUParticles3D).
func _spawn_hit_flash(at: Vector3, normal: Vector3, rzone: String,
		zscale: float) -> void:
	if _hit_flash_pool.is_empty():
		return
	var idx: int = _hit_flash_next
	_hit_flash_next = (_hit_flash_next + 1) % HIT_FLASH_POOL_SIZE
	var node := _hit_flash_pool[idx]
	node.global_position = at + normal * 0.04
	_hit_flash_scale[idx] = zscale
	node.scale = Vector3(zscale, zscale, zscale)
	var mat := node.material_override as StandardMaterial3D
	if mat != null:
		mat.albedo_color = Color(0.78, 0.07, 0.05, 0.85) \
			if rzone == "head" else Color(0.52, 0.03, 0.03, 0.85)
	_hit_flash_life[idx] = 0.20 if rzone == "head" \
		else (0.15 if zscale >= 1.0 else 0.12)
	_hit_flash_timers[idx] = _hit_flash_life[idx]
	_activate(node)

func active_hit_flashes() -> int:
	var count := 0
	for t in _hit_flash_timers:
		if t > 0.0:
			count += 1
	return count

## Additive flinch nudge on the hit body. Explicit target first
## (CharacterAnimation itself, or a body exposing character_anim /
## a CharacterAnimation child); else nearest registered body axis.
func _nudge_target(at: Vector3, target: Node, strength: float) -> bool:
	var anim := _anim_for_target(target)
	if anim == null and is_inside_tree():
		var best_dist := 0.55 # hit sits on the body: axis is close
		# get_nodes_in_group allocates + scans per flesh hit; the
		# roster only changes on spawn/despawn, so cache 250 ms
		# (stale entries are validity-checked in the loop below).
		var now := Time.get_ticks_msec()
		if now - _anim_group_msec >= 250:
			_anim_group_msec = now
			_anim_group_cache = get_tree().get_nodes_in_group("character_anim")
		for node in _anim_group_cache:
			var body := node as Node3D
			if body == null or not is_instance_valid(body):
				continue
			var rel: Vector3 = at - body.global_position
			if rel.y < -0.3 or rel.y > 2.2:
				continue
			var dist := Vector2(rel.x, rel.z).length()
			if dist < best_dist:
				best_dist = dist
				anim = body
	if anim != null and anim.has_method("play_hit_nudge"):
		return bool(anim.play_hit_nudge(strength))
	return false

static func _anim_for_target(target: Node) -> Node:
	if target == null or not is_instance_valid(target):
		return null
	if target.has_method("play_hit_nudge"):
		return target
	var owned: Variant = target.get("character_anim")
	if owned is Node and (owned as Node).has_method("play_hit_nudge"):
		return owned
	var child := target.get_node_or_null("CharacterAnimation")
	if child != null and child.has_method("play_hit_nudge"):
		return child
	return null


## --- 3. Bullet tracer: a brief stretched quad from gun to hit point ---
func tracer(from: Vector3, to: Vector3) -> void:
	if tracer_pool != null:
		tracer_pool.fire(from, to)
		return
	if _tracers.is_empty():
		return
	var dist: float = from.distance_to(to)
	if dist < 0.5:
		return
	var idx: int = _tracer_next
	_tracer_next = (_tracer_next + 1) % TRACER_POOL_SIZE
	var t: MeshInstance3D = _tracers[idx]
	var mid: Vector3 = (from + to) * 0.5
	t.global_transform = Transform3D(_basis_along(to - from), mid)
	t.scale = Vector3(1.0, 1.0, dist)
	_activate(t)
	_tracer_timers[idx] = TRACER_LIFETIME
	_wake()


## --- 4. Death burst: red/orange burst + expanding ground ring + smoke ---
func death_burst(at: Vector3) -> void:
	if _death_pool.is_empty():
		return
	var idx: int = _death_next
	_death_next = (_death_next + 1) % DEATH_POOL_SIZE
	var p: CPUParticles3D = _death_pool[idx]
	p.global_position = at
	_activate(p)
	p.restart()
	_death_timers[idx] = p.lifetime + 0.1
	_wake()
	var ring: MeshInstance3D = _death_rings[idx]
	ring.global_position = Vector3(at.x, 0.06, at.z)
	ring.scale = Vector3.ONE
	var mat := ring.material_override as StandardMaterial3D
	if mat != null:
		var c: Color = mat.albedo_color
		c.a = 0.55
		mat.albedo_color = c
	_activate(ring)
	# Every death leaves a short smoke puff at the body.
	smoke_puff(at + Vector3.UP * 0.4)


## --- 5. Kill confirm: white/red ELIMINATED banner, distinct from hitmarker ---
func kill_confirm(victim_name: String = "", headshot: bool = false) -> void:
	if _kill_label == null:
		return
	var now := Time.get_ticks_msec()
	_kill_streak = streak_next(_kill_streak,
		float(now - _last_kill_msec) / 1000.0)
	_last_kill_msec = now
	_kill_label.text = "ELIMINATED  +100"
	_kill_victim.text = victim_name.to_upper()
	_kill_victim.visible = false # twin: victim rides the sub-line
	# Second line: medal wins over HEADSHOT (rarer); a lone
	# headshot kill still calls itself out. Medal names come from
	# RewardLayer (single source — see medal_for_streak).
	var medal := medal_for_streak(_kill_streak)
	if _kill_sub_label != null:
		# Medal name rides the RewardHud medal banner; sub-line is
		# HEADSHOT or the victim only (no duplicate medal text).
		_kill_sub_label.text = "HEADSHOT" if headshot else victim_name.to_upper()
		_kill_sub_label.add_theme_color_override("font_color",
			KILL_MEDAL_COLOR if medal != "" else KILL_HEADSHOT_COLOR)
		_kill_sub_label.visible = _kill_sub_label.text != ""
	_layout_kill_confirm()
	_kill_t = KILL_CONFIRM_SECS
	_activate(_kill_layer) # layer was process-disabled pooled
	_kill_root.visible = true
	_kill_label.visible = true
	_wake()
	_kill_root.scale = Vector2(1.06, 1.06)
	_kill_root.modulate = Color(1, 1, 1, 1)


## Current chained-kill count (tests/HUD diagnostics).
func kill_streak() -> int:
	return _kill_streak


## Banner second line as shown ("" when none).
func kill_confirm_sub_text() -> String:
	return _kill_sub_label.text if _kill_sub_label != null \
		and _kill_sub_label.visible else ""


func is_kill_confirm_visible() -> bool:
	return _kill_label != null and _kill_label.visible


## --- 6. Smoke puff: slow grey CPU particles, e.g. grenade / death ---
func smoke_puff(at: Vector3) -> void:
	if _smoke_pool.is_empty():
		return
	var idx: int = _smoke_next
	_smoke_next = (_smoke_next + 1) % SMOKE_POOL_SIZE
	var p: CPUParticles3D = _smoke_pool[idx]
	p.global_position = at
	_activate(p)
	p.restart()
	_smoke_timers[idx] = p.lifetime + 0.1
	_wake()


## --- 6b. Smoke cloud (Phase 6): the tactical smoke visual.
## Big soft grey billboards, slow rise, ~12 s life matching the
## registered LOS volume. Pooled, amount scales with graphics.
func smoke_cloud(at: Vector3) -> void:
	if _cloud_pool.is_empty():
		return
	var idx: int = _cloud_next
	_cloud_next = (_cloud_next + 1) % SMOKE_CLOUD_POOL_SIZE
	var p: CPUParticles3D = _cloud_pool[idx]
	p.global_position = at + Vector3.UP * 0.4
	_activate(p)
	p.restart()
	_cloud_timers[idx] = Grenade.SMOKE_SECS + 0.5
	_wake()

func active_smoke_clouds() -> int:
	var n := 0
	for t in _cloud_timers:
		if t > 0.0:
			n += 1
	return n

## --- 6c. Flash burst (Phase 6): white pop at the detonation.
func flash_burst(at: Vector3) -> void:
	if _burst_pool.is_empty():
		return
	var idx: int = _burst_next
	_burst_next = (_burst_next + 1) % FLASH_BURST_POOL_SIZE
	var p: CPUParticles3D = _burst_pool[idx]
	p.global_position = at
	_activate(p)
	p.restart()
	_burst_timers[idx] = p.lifetime + 0.1
	_wake()

## --- 6d. Footstep dust: surface-tinted puff at the contact point.
## One pooled CPUParticles3D set serves every surface; the look
## (colour/speed/life/rise) comes from FootstepSurface.profile(),
## the count from the graphics-level budget. `intensity` scales
## speed/life by gait (crouch < walk < sprint) without new pools.
func footstep_puff(at: Vector3, surface: String,
		intensity: float = 1.0) -> Dictionary:
	var prof := FootstepSurface.profile(surface)
	var amount: int = FOOTSTEP_PARTICLES[particle_level()]
	last_footstep_puff = {"surface": prof["surface"],
		"color": prof["color"], "amount": amount, "position": at}
	if _footstep_pool.is_empty():
		return last_footstep_puff
	var idx: int = _footstep_next
	_footstep_next = (_footstep_next + 1) % FOOTSTEP_POOL_SIZE
	var p: CPUParticles3D = _footstep_pool[idx]
	p.global_position = at + Vector3.UP * 0.03
	p.amount = amount
	p.color = prof["color"]
	p.lifetime = float(prof["lifetime"]) * clampf(intensity, 0.6, 1.4)
	p.initial_velocity_min = float(prof["speed"]) * 0.5 * intensity
	p.initial_velocity_max = float(prof["speed"]) * intensity
	p.gravity = Vector3(0.0, float(prof["rise"]), 0.0)
	_activate(p)
	p.restart()
	_footstep_timers[idx] = p.lifetime + 0.1
	_wake()
	return last_footstep_puff

## --- 6e. Throw arc preview (Phase 6): dotted trajectory while
## cooking. White-cyan dots, bounce points orange and larger.
## Combat recomputes points each tick; hide on throw/overcook.
func show_arc_preview(points: Array, bounce_indices: Array = []) -> void:
	_arc_visible = true
	for i in _arc_dots.size():
		var dot := _arc_dots[i]
		if i < points.size():
			dot.global_position = points[i]
			var is_bounce := bounce_indices.has(i)
			dot.scale = Vector3.ONE * (2.0 if is_bounce else 1.0)
			var mat := dot.material_override as StandardMaterial3D
			if mat != null:
				mat.albedo_color = Color(1.0, 0.45, 0.10) if is_bounce \
					else Color(0.55, 0.95, 1.0)
			_activate(dot)
		else:
			_deactivate(dot)

func hide_arc_preview() -> void:
	_arc_visible = false
	for dot in _arc_dots:
		_deactivate(dot)

func arc_preview_visible() -> bool:
	return _arc_visible

func arc_dots_shown() -> int:
	var n := 0
	for dot in _arc_dots:
		if dot.visible:
			n += 1
	return n

## --- 7. Impact decal: pooled quad on the hit surface (§4) ---
## Compatibility renderer has no Decal node support path we trust,
## so a pooled oriented quad with a procedural radial scorch
## texture (original, generated in code) stands in — same pooling
## contract: no instantiation during fire.
func impact_decal(at: Vector3, normal: Vector3) -> void:
	if particle_level() == 0: # CODM low cut (effects quality): decals die first
		return
	if _decal_pool.is_empty():
		return
	var idx: int = _decal_next
	_decal_next = (_decal_next + 1) % DECAL_POOL_SIZE
	var d := _decal_pool[idx]
	var n: Vector3 = normal.normalized()
	if n.length_squared() < 0.01:
		n = Vector3.UP
	d.global_transform = Transform3D(_basis_along(n), at + n * 0.01)
	d.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	var sc: float = randf_range(0.8, 1.3)
	d.scale = Vector3(sc, sc, sc)
	_activate(d)
	_decal_timers[idx] = DECAL_LIFETIME
	_wake()

## --- 7b. Blood decal (Phase 4): dark-red blotch on body or wall.
## Pooled + capped (BLOOD_DECAL_POOL_SIZE, oldest reused). Body
## decals reparent onto the victim body so they ride the rig;
## wall decals sit on the surface behind the victim. Never yellow.
func blood_decal(at: Vector3, normal: Vector3, body: Node3D = null) -> void:
	if _blood_pool.is_empty():
		return
	var idx: int = _blood_next
	_blood_next = (_blood_next + 1) % BLOOD_DECAL_POOL_SIZE
	var d := _blood_pool[idx]
	if d.get_parent() != self:
		d.reparent(self, false)
	var n: Vector3 = normal.normalized()
	if n.length_squared() < 0.01:
		n = Vector3.UP
	d.global_transform = Transform3D(_basis_along(n), at + n * 0.015)
	d.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	var sc: float = randf_range(0.9, 1.6)
	d.scale = Vector3(sc, sc, sc)
	if body != null and is_instance_valid(body):
		d.reparent(body, true) # keep world transform, ride the body
	_activate(d)
	_blood_timers[idx] = BLOOD_DECAL_LIFETIME
	_wake()

func active_blood_decals() -> int:
	var n := 0
	for t in _blood_timers:
		if t > 0.0:
			n += 1
	return n

func _release_blood(idx: int) -> void:
	var d := _blood_pool[idx]
	_deactivate(d)
	if d.get_parent() != self and is_inside_tree():
		d.reparent(self, false)

## --- 8. Shell casing: pooled brass, ejected from EjectPort (§4) ---
func eject_casing(at: Vector3, right: Vector3, up: Vector3) -> void:
	if particle_level() == 0: # CODM low cut (effects quality): shell drop off
		return
	if _casing_pool.is_empty():
		return
	var idx: int = _casing_next
	_casing_next = (_casing_next + 1) % CASING_POOL_SIZE
	var c := _casing_pool[idx]
	c.global_position = at
	c.rotation = Vector3(randf() * TAU, randf() * TAU, 0.0)
	_activate(c)
	_casing_vel[idx] = right.normalized() * randf_range(1.2, 1.8) \
		+ up.normalized() * randf_range(1.6, 2.2)
	_casing_spin[idx] = Vector3(randf_range(-14.0, 14.0), randf_range(-10.0, 10.0), 0.0)
	_casing_timers[idx] = CASING_LIFETIME
	_wake()

## --- 9. Projectile: pooled travelling shot (§4 projectile guns) ---
## Integrates the same ballistic math as ShotPipeline.
## projectile_points; raycasts each step segment and calls
## on_hit(hit_dict) once. State lives in preallocated dictionaries.
func fire_projectile(origin: Vector3, direction: Vector3, speed_mps: float,
		gravity: float, range_m: float, exclude: Array, on_hit: Callable) -> void:
	if _projectile_pool.is_empty():
		return
	var idx: int = _projectile_next
	_projectile_next = (_projectile_next + 1) % PROJECTILE_POOL_SIZE
	var node := _projectile_pool[idx]
	node.global_position = origin
	_activate(node)
	_wake()
	_projectile_state[idx] = {
		"active": true, "vel": direction.normalized() * speed_mps,
		"gravity": gravity, "left": range_m, "exclude": exclude,
		"on_hit": on_hit,
	}

func _update_projectiles(delta: float) -> void:
	for i in _projectile_pool.size():
		var st: Dictionary = _projectile_state[i]
		if not bool(st.get("active", false)):
			continue
		var node := _projectile_pool[i]
		var vel: Vector3 = st["vel"]
		vel.y -= float(st["gravity"]) * delta
		st["vel"] = vel
		var from := node.global_position
		var to := from + vel * delta
		st["left"] = float(st["left"]) - from.distance_to(to)
		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.collision_mask = ShotPipeline.SHOT_MASK # world + hitboxes (§6)
		query.collide_with_areas = true
		var ex: Array[RID] = []
		for rid in st["exclude"]:
			ex.append(rid)
		query.exclude = ex
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			st["active"] = false
			_deactivate(node)
			node.global_position = hit["position"]
			var cb: Callable = st["on_hit"]
			if cb.is_valid():
				cb.call(hit)
		elif float(st["left"]) <= 0.0:
			st["active"] = false
			_deactivate(node)
		else:
			node.global_position = to

func active_projectile_count() -> int:
	var n := 0
	for st in _projectile_state:
		if bool(st.get("active", false)):
			n += 1
	return n

func pool_sizes() -> Dictionary:
	return {
		"flash": _flash_pool.size(), "spark": _spark_pool.size(),
		"hit_flash": _hit_flash_pool.size(),
		"tracer": _tracers.size(), "death": _death_pool.size(),
		"smoke": _smoke_pool.size(), "decal": _decal_pool.size(),
		"casing": _casing_pool.size(), "projectile": _projectile_pool.size(),
		"blood": _blood_pool.size(), "smoke_cloud": _cloud_pool.size(),
		"flash_burst": _burst_pool.size(), "arc": _arc_dots.size(),
		"footstep": _footstep_pool.size(),
	}

## --- Introspection (tests + probes; also the no-GPU-particles proof) ---

## True while any effect node is currently visible/emitting.
func active_effect_count() -> int:
	var n := 0
	for f in _flash_pool:
		if f.visible:
			n += 1
	for p in _spark_pool:
		if p.visible:
			n += 1
	for f in _hit_flash_pool:
		if f.visible:
			n += 1
	for t in _tracers:
		if t.visible:
			n += 1
	for p in _death_pool:
		if p.visible:
			n += 1
	for p in _smoke_pool:
		if p.visible:
			n += 1
	for p in _cloud_pool:
		if p.visible:
			n += 1
	for p in _burst_pool:
		if p.visible:
			n += 1
	for p in _footstep_pool:
		if p.visible:
			n += 1
	if is_kill_confirm_visible():
		n += 1
	return n


## Total particles this manager can ever have alive at once.
func max_total_particles() -> int:
	var total := 0
	for p in _spark_pool:
		total += p.amount
	for p in _death_pool:
		total += p.amount
	for p in _smoke_pool:
		total += p.amount
	for p in _cloud_pool:
		total += p.amount
	for p in _burst_pool:
		total += p.amount
	for p in _footstep_pool:
		total += p.amount
	for node in _flash_pool:
		total += (node.get_node("Sparks") as CPUParticles3D).amount
		total += (node.get_node("Smoke") as CPUParticles3D).amount
	return total


## Walks the whole subtree: must be 0 (Compatibility renderer rule).
func gpu_particles_count() -> int:
	var n := 0
	for child in find_children("*", "GPUParticles3D", true, false):
		n += 1
	return n


# --- Builders (all materials unshaded/emissive: they must read in
# daylight on the Compatibility renderer with no light baking) ---

## Procedural soft round sprite (original, generated): alpha falls
## off radially so particles/flash never read as hard squares.
## Patrick 2026-12-20: the solid yellow flash quad at 0.6 m from
## the camera was a giant yellow BOX centre-screen — banned Dec 17,
## still shipping. Every feedback quad now carries a falloff texture.
static var _soft_tex: ImageTexture = null
static var _star_tex: ImageTexture = null
static var _petal_tex: ImageTexture = null
static var _smoke_tex: ImageTexture = null

## Flame petal: bright base at u=0 tapering to a torn tip at u=1,
## hollow-feeling edges — layered petals read as real muzzle blast
## without a solid ball covering the muzzle (Patrick 2026-12-22).
static func petal_texture() -> ImageTexture:
	if _petal_tex != null:
		return _petal_tex
	var w := 128; var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var u := float(x) / float(w - 1)
			var v := absf(float(y) / float(h - 1) - 0.5) * 2.0
			# Neck at u=0 is ~1/4 width (attaches at tip without
			# covering muzzle/sight), bulges by u=0.35, torn tip.
			var bulge := 0.22 + 0.78 * sin(minf(u * 2.6, 1.0) * PI * 0.5)
			var half := pow(1.0 - u, 0.55) * bulge
			var tear := 0.82 + 0.18 * sin(u * 23.0 + v * 7.0) \
				+ 0.10 * sin(u * 41.0 - v * 3.0)
			var a := clampf((half * tear - v) * 4.5, 0.0, 1.0)
			a *= clampf(1.25 - u * 1.15, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_petal_tex = ImageTexture.create_from_image(img)
	return _petal_tex

## Irregular smoke blob (multi-lobe falloff, not a soft circle).
static func smoke_texture() -> ImageTexture:
	if _smoke_tex != null:
		return _smoke_tex
	var size := 96
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var lobes := [Vector3(0.5,0.52,0.34), Vector3(0.34,0.4,0.24),
		Vector3(0.66,0.42,0.26), Vector3(0.44,0.66,0.22), Vector3(0.62,0.64,0.2)]
	for y in size:
		for x in size:
			var uv := Vector2(float(x)/size, float(y)/size)
			# Smooth summed lobes (max() read as dotted flowers).
			var a := 0.0
			for l in lobes:
				var d: float = uv.distance_to(Vector2(l.x, l.y)) / l.z
				a += clampf(1.0 - d * d, 0.0, 1.0)
			a = clampf(a * 0.55, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a * 0.8))
	_smoke_tex = ImageTexture.create_from_image(img)
	return _smoke_tex

## Build one layered flagship flash node (shared viewmodel+world):
## 3 forward petals + tiny offset core + side vents + spark cone +
## smoke cone + Omni light. ALL geometry starts forward of the
## muzzle tip (profile gap) — nothing covers/fills the muzzle.
static func build_flash_node() -> Node3D:
	var node := Node3D.new()
	node.name = "LayeredFlash"
	var petal_mat := StandardMaterial3D.new()
	petal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	petal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	petal_mat.albedo_color = Color(1.0, 0.45, 0.08)
	petal_mat.emission_enabled = true
	petal_mat.emission = Color(1.0, 0.38, 0.05)
	petal_mat.emission_energy_multiplier = 3.6
	petal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	petal_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	petal_mat.albedo_texture = petal_texture()
	petal_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for j in 3:
		var holder := Node3D.new()
		holder.name = "Petal%d" % j
		holder.rotation.z = float(j) * PI / 3.0
		var quad := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.46, 0.145)
		quad.mesh = qm
		quad.material_override = petal_mat
		quad.rotation.y = PI / 2.0
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(quad)
		node.add_child(holder)
	# Inner white-yellow petals: the blown-out WZ core mass, shorter
	# and narrower than the orange outer cone, offset in roll.
	var inner_mat := petal_mat.duplicate() as StandardMaterial3D
	inner_mat.albedo_color = Color(1.0, 0.82, 0.42)
	inner_mat.emission = Color(1.0, 0.72, 0.28)
	inner_mat.emission_energy_multiplier = 5.0
	for j in 3:
		var holder := Node3D.new()
		holder.name = "InnerPetal%d" % j
		holder.rotation.z = PI / 6.0 + float(j) * PI / 3.0
		var quad := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.3, 0.09)
		quad.mesh = qm
		quad.material_override = inner_mat
		quad.rotation.y = PI / 2.0
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(quad)
		node.add_child(holder)
	# Muzzle-brake side vents: two short angled jets (WZ brake read).
	for j in 2:
		var vent := MeshInstance3D.new()
		vent.name = "Vent%d" % j
		var vm := QuadMesh.new()
		vm.size = Vector2(0.16, 0.05)
		vent.mesh = vm
		vent.material_override = inner_mat
		vent.rotation.y = PI / 2.0
		vent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var vh := Node3D.new()
		vh.name = "VentHolder%d" % j
		vh.rotation.z = (PI / 2.0) if j == 0 else (-PI / 2.0)
		vh.add_child(vent)
		node.add_child(vh)
	var core_mat := petal_mat.duplicate() as StandardMaterial3D
	core_mat.albedo_color = Color(1.0, 0.94, 0.82)
	core_mat.emission = Color(1.0, 0.82, 0.5)
	core_mat.emission_energy_multiplier = 6.0
	core_mat.albedo_texture = soft_texture()
	# Crossed core quads: white-hot mass reads shooter + side-on.
	for j in 2:
		var core := MeshInstance3D.new()
		core.name = "Core" if j == 0 else "CoreSide"
		var cm := QuadMesh.new()
		cm.size = Vector2(0.12, 0.12)
		core.mesh = cm
		core.material_override = core_mat
		core.rotation.y = float(j) * PI / 2.0
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(core)
	for kind in ["Sparks", "Smoke"]:
		var p := CPUParticles3D.new()
		p.name = kind
		# AAA perf: flash sparks/smoke were the only pooled particles
		# still cast_shadow=ON (shadow-pass draws for a 40 ms flash).
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.one_shot = true
		p.explosiveness = 0.92
		p.local_coords = true
		p.direction = Vector3(0, 0.12, -1)
		p.spread = 16.0 if kind == "Sparks" else 17.0
		p.gravity = Vector3(0, -1.2, 0) if kind == "Sparks" else Vector3(0, 0.35, 0)
		p.initial_velocity_min = 2.6 if kind == "Sparks" else 0.7
		p.initial_velocity_max = 5.5 if kind == "Sparks" else 1.6
		p.lifetime = 0.28 if kind == "Sparks" else 0.85
		p.amount = 7 if kind == "Sparks" else 4
		var pm := QuadMesh.new()
		pm.size = Vector2(0.02, 0.02) if kind == "Sparks" else Vector2(0.14, 0.14)
		var pmat := StandardMaterial3D.new()
		pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pmat.albedo_texture = soft_texture() if kind == "Sparks" else smoke_texture()
		if kind == "Sparks":
			pmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			pmat.albedo_color = Color(1.0, 0.62, 0.25, 0.95)
			pmat.emission_enabled = true
			pmat.emission = Color(1.0, 0.5, 0.15)
			pmat.emission_energy_multiplier = 2.0
		else:
			pmat.albedo_color = Color(0.58, 0.57, 0.56, 0.17)
		pm.material = pmat
		p.mesh = pm
		p.emitting = false
		node.add_child(p)
	var light := OmniLight3D.new()
	light.name = "FlashLight"
	light.light_color = Color(1.0, 0.55, 0.22)
	light.omni_range = 4.5
	light.light_energy = 0.0
	light.shadow_enabled = false
	node.add_child(light)
	return node

## Apply a MuzzleFlashProfile: petals/core/sparks/smoke/light all
## offset forward by gap — muzzle device itself stays uncovered.
static func apply_flash_profile(node: Node3D, prof: Dictionary) -> void:
	var gap := float(prof.get("gap", 0.045))
	var length := float(prof.get("length", 0.24)) * randf_range(0.85, 1.12)
	var width := float(prof.get("width", 0.07)) * randf_range(0.85, 1.1)
	var roll := randf() * TAU
	for j in 3:
		var holder := node.get_node_or_null("Petal%d" % j) as Node3D
		if holder == null:
			continue
		holder.rotation.z = roll + float(j) * PI / 3.0
		holder.position = Vector3(0, 0, -(gap + length * 0.5))
		var quad := holder.get_child(0) as MeshInstance3D
		(quad.mesh as QuadMesh).size = Vector2(length, width)
	for j in 3:
		var ih := node.get_node_or_null("InnerPetal%d" % j) as Node3D
		if ih == null:
			continue
		ih.rotation.z = roll + PI / 6.0 + float(j) * PI / 3.0
		ih.position = Vector3(0, 0, -(gap + length * 0.32))
		((ih.get_child(0) as MeshInstance3D).mesh as QuadMesh).size = \
			Vector2(length * 0.64, width * 0.62)
	for j in 2:
		var vh := node.get_node_or_null("VentHolder%d" % j) as Node3D
		if vh == null:
			continue
		# Vent jets angle up/out from just ahead of the tip.
		vh.rotation.z = roll + (PI / 3.4 if j == 0 else -PI / 3.4)
		vh.position = Vector3(0, 0, -(gap + length * 0.08))
		var vent := vh.get_child(0) as MeshInstance3D
		vent.position = Vector3(length * 0.05, 0, 0)
		(vent.mesh as QuadMesh).size = Vector2(length * 0.24, width * 0.30)
	for cname in ["Core", "CoreSide"]:
		var core := node.get_node_or_null(cname) as MeshInstance3D
		if core == null:
			continue
		core.position = Vector3(0, 0, -(gap + length * 0.14))
		var cs := width * 0.85
		(core.mesh as QuadMesh).size = Vector2(cs, cs)
	node.set_meta("flash_base_scale", node.scale)
	for kind in ["Sparks", "Smoke"]:
		var p := node.get_node_or_null(kind) as CPUParticles3D
		if p == null:
			continue
		p.position = Vector3(0, 0, -(gap + length * 0.35))
		if kind == "Sparks":
			p.amount = maxi(1, int(prof.get("sparks", 6)))
		else:
			p.amount = maxi(1, int(round(8.0 * float(prof.get("smoke", 0.5)))))
		p.restart()
	var light := node.get_node_or_null("FlashLight") as OmniLight3D
	if light != null:
		light.position = Vector3(0, 0, -(gap + length * 0.3))
		light.light_energy = float(prof.get("light", 1.3))
		node.set_meta("flash_base_light", light.light_energy)


static func soft_texture() -> ImageTexture:
	if _soft_tex != null:
		return _soft_tex
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := Vector2(x - size / 2, y - size / 2).length() / (size / 2.0)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	_soft_tex = ImageTexture.create_from_image(img)
	return _soft_tex

## 4-spike star burst for muzzle flash: bright core, thin spikes,
## transparent elsewhere — reads as flash, never as a box.
static func star_texture() -> ImageTexture:
	if _star_tex != null:
		return _star_tex
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var v := Vector2(x - size / 2, y - size / 2) / (size / 2.0)
			var d := v.length()
			var core := clampf(1.0 - d * 2.6, 0.0, 1.0)
			var spike_h := clampf(1.0 - absf(v.y) * 14.0, 0.0, 1.0) * clampf(1.0 - absf(v.x), 0.0, 1.0)
			var spike_v := clampf(1.0 - absf(v.x) * 14.0, 0.0, 1.0) * clampf(1.0 - absf(v.y), 0.0, 1.0)
			var diag := clampf(1.0 - absf(absf(v.x) - absf(v.y)) * 18.0, 0.0, 1.0) * clampf(1.0 - d * 1.4, 0.0, 1.0) * 0.55
			var a := clampf(core * core + maxf(spike_h, spike_v) * 0.85 + diag, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_star_tex = ImageTexture.create_from_image(img)
	return _star_tex

func _unshaded(albedo: Color, emission: Color, energy: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# CULL_DISABLED: these quads must read from EVERY angle — a
	# muzzle flash seen from the front, or a spark burst whose
	# emitter is rotated to face the impact normal, puts the quad's
	# front face away from the camera, and back-face culling would
	# make the whole effect vanish (caught by the probe: the hit
	# spark rendered nothing until this was set).
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = albedo
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = energy
	return mat


func _build_flash_pool() -> void:
	# Layered flagship flash (Patrick 2026-12-22): forward petals +
	# core + sparks + smoke + light, gap in front of muzzle tip.
	for i in FLASH_POOL_SIZE:
		var node := build_flash_node()
		node.name = "WorldFlash%d" % i
		add_child(node)
		_deactivate(node)
		_flash_pool.append(node)
		_flash_timers.append(0.0)
		_flash_life.append(FLASH_VISIBLE_SECS)


func _build_spark_pool() -> void:
	# Patrick 2026-12-17: the yellow hit box is gone — small
	# white-hot sparks with an orange tail, never a yellow quad.
	for i in SPARK_POOL_SIZE:
		# Per-emitter mesh+material: flesh/wall switch per burst.
		var mat := _unshaded(Color(0.82, 0.82, 0.85), Color(0.85, 0.38, 0.12), 0.9)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = soft_texture()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.034, 0.034)
		quad.material = mat
		var p := CPUParticles3D.new()
		p.name = "HitSpark%d" % i
		p.amount = MAX_SPARK_PARTICLES
		p.lifetime = 0.25
		p.one_shot = true
		p.fixed_fps = 30 # CPU particles: 30 Hz sim, half the per-particle CPU
		p.explosiveness = 0.9
		p.direction = Vector3(0, 0, -1)
		p.spread = 60.0
		p.initial_velocity_min = 4.0
		p.initial_velocity_max = 8.0
		p.gravity = Vector3(0, -9.8, 0)
		p.damping_min = 1.0
		p.damping_max = 3.0
		# CPUParticles3D takes ONE mesh (p.mesh) — it has no draw_pass_1
		# like GPUParticles3D; assigning draw_pass_1 is a runtime
		# script error and the burst never renders. The mesh's
		# material carries the colour (no per-particle material slot).
		p.mesh = quad
		p.emitting = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_deactivate(p)
		_spark_pool.append(p)
		_spark_timers.append(0.0)


func _build_hit_flash_pool() -> void:
	# One billboard quad per flesh hit (per-node material: alpha
	# fades independently). Soft falloff texture, dark red, depth
	# tested so it never reads through a wall. No shadow, pooled
	# inert like every other effect node.
	for i in HIT_FLASH_POOL_SIZE:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.52, 0.03, 0.03, 0.85)
		mat.albedo_texture = soft_texture()
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var quad := QuadMesh.new()
		quad.size = Vector2(HIT_FLASH_SIZE, HIT_FLASH_SIZE)
		var node := MeshInstance3D.new()
		node.name = "HitFlash%d" % i
		node.mesh = quad
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_deactivate(node)
		_hit_flash_pool.append(node)
		_hit_flash_timers.append(0.0)
		_hit_flash_life.append(0.15)
		_hit_flash_scale.append(1.0)


func _build_tracer_pool() -> void:
	var mat := _unshaded(Color(1.0, 0.62, 0.30), Color(1.0, 0.48, 0.16), 1.5)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(TRACER_THICKNESS, TRACER_THICKNESS, 1.0) # 1 m long, scaled to the shot
	for i in TRACER_POOL_SIZE:
		var t := MeshInstance3D.new()
		t.name = "InternalTracer%d" % i
		t.mesh = mesh
		t.material_override = mat
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(t)
		_deactivate(t)
		_tracers.append(t)
		_tracer_timers.append(0.0)


func _build_death_pool() -> void:
	# Red -> orange over the burst life, via a colour ramp.
	# (CPUParticles3D.color_ramp takes a Gradient directly — NOT a
	# GradientTexture1D; assigning the texture is a parse error.)
	var grad := Gradient.new()
	grad.set_color(0, Color(0.85, 0.16, 0.08))
	grad.set_color(1, Color(0.45, 0.05, 0.04))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var dmat := _unshaded(Color(0.8, 0.18, 0.10), Color(0.7, 0.14, 0.06), 1.4)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.albedo_texture = soft_texture()
	quad.material = dmat
	for i in DEATH_POOL_SIZE:
		var p := CPUParticles3D.new()
		p.name = "DeathBurst%d" % i
		p.amount = MAX_DEATH_PARTICLES
		p.lifetime = 0.7
		p.one_shot = true
		p.fixed_fps = 30 # CPU particles: 30 Hz sim, half the per-particle CPU
		p.explosiveness = 1.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.3
		p.direction = Vector3(0, 1, 0)
		p.spread = 180.0
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 5.0
		p.gravity = Vector3(0, -4.0, 0)
		p.damping_min = 1.0
		p.damping_max = 2.0
		p.color_ramp = grad
		p.mesh = quad
		p.emitting = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_deactivate(p)
		_death_pool.append(p)
		_death_timers.append(0.0)
		# Expanding ground ring: "someone died here" marker.
		var ring := MeshInstance3D.new()
		ring.name = "DeathRing%d" % i
		var torus := TorusMesh.new()
		torus.inner_radius = 0.42
		torus.outer_radius = 0.5
		torus.rings = 24
		torus.ring_segments = 8
		ring.mesh = torus
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color = Color(1.0, 0.25, 0.15, 0.55)
		rmat.emission_enabled = true
		rmat.emission = Color(1.0, 0.2, 0.1)
		rmat.emission_energy_multiplier = 1.5
		ring.material_override = rmat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_deactivate(ring)
		_death_rings.append(ring)


func _build_smoke_pool() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED # see _unshaded()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.55, 0.55, 0.58, 0.45)
	mat.albedo_texture = soft_texture()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(0.35, 0.35)
	quad.material = mat
	for i in SMOKE_POOL_SIZE:
		var p := CPUParticles3D.new()
		p.name = "SmokePuff%d" % i
		p.amount = MAX_SMOKE_PARTICLES
		p.lifetime = 1.4
		p.one_shot = true
		p.fixed_fps = 30 # CPU particles: 30 Hz sim, half the per-particle CPU
		p.explosiveness = 0.7
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.25
		p.direction = Vector3(0, 1, 0)
		p.spread = 45.0
		p.initial_velocity_min = 0.4
		p.initial_velocity_max = 1.0
		p.gravity = Vector3(0, 0.6, 0) # smoke RISES slowly
		p.damping_min = 0.5
		p.damping_max = 1.0
		p.mesh = quad
		p.emitting = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_deactivate(p)
		_smoke_pool.append(p)
		_smoke_timers.append(0.0)


func _build_cloud_pool() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.62, 0.64, 0.66, 0.58)
	mat.albedo_texture = soft_texture()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(3.6, 3.6)
	quad.material = mat
	for i in SMOKE_CLOUD_POOL_SIZE:
		var p := CPUParticles3D.new()
		p.name = "SmokeCloud%d" % i
		p.amount = SMOKE_CLOUD_PARTICLES
		p.lifetime = Grenade.SMOKE_SECS
		p.one_shot = true
		p.fixed_fps = 30 # CPU particles: 30 Hz sim, half the per-particle CPU
		p.explosiveness = 0.9 # billows out at once, lingers full life
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 1.5
		p.direction = Vector3(0, 1, 0)
		p.spread = 70.0
		p.initial_velocity_min = 0.7
		p.initial_velocity_max = 1.6
		p.gravity = Vector3(0, 0.25, 0)
		p.damping_min = 0.6
		p.damping_max = 1.1
		p.scale_amount_min = 1.0
		p.scale_amount_max = 1.9
		p.mesh = quad
		p.emitting = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_deactivate(p)
		_cloud_pool.append(p)
		_cloud_timers.append(0.0)

func _build_burst_pool() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.95)
	mat.albedo_texture = soft_texture()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.9)
	quad.material = mat
	for i in FLASH_BURST_POOL_SIZE:
		var p := CPUParticles3D.new()
		p.name = "FlashBurst%d" % i
		p.amount = FLASH_BURST_PARTICLES
		p.lifetime = 0.35
		p.one_shot = true
		p.fixed_fps = 30 # CPU particles: 30 Hz sim, half the per-particle CPU
		p.explosiveness = 0.95
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.2
		p.direction = Vector3(0, 1, 0)
		p.spread = 180.0
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 7.0
		p.gravity = Vector3.ZERO
		p.damping_min = 2.0
		p.damping_max = 3.0
		p.mesh = quad
		p.emitting = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_deactivate(p)
		_burst_pool.append(p)
		_burst_timers.append(0.0)

func _build_footstep_pool() -> void:
	# White soft sprite; per-spawn CPUParticles colour tints it to
	# the surface (grey concrete, brown dirt, green grass...).
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.9)
	mat.albedo_texture = soft_texture()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	quad.material = mat
	for i in FOOTSTEP_POOL_SIZE:
		var p := CPUParticles3D.new()
		p.name = "FootstepPuff%d" % i
		p.amount = FOOTSTEP_PARTICLES[2]
		p.lifetime = 0.45
		p.one_shot = true
		p.fixed_fps = 30 # CPU particles: 30 Hz sim, half the per-particle CPU
		p.explosiveness = 0.85
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.09
		p.direction = Vector3(0, 1, 0)
		p.spread = 70.0
		p.initial_velocity_min = 0.25
		p.initial_velocity_max = 0.55
		p.gravity = Vector3(0, 0.25, 0)
		p.damping_min = 1.5
		p.damping_max = 2.5
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.4
		p.mesh = quad
		p.emitting = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_deactivate(p)
		_footstep_pool.append(p)
		_footstep_timers.append(0.0)

func _build_arc_pool() -> void:
	for i in ARC_DOT_POOL_SIZE:
		var dot := MeshInstance3D.new()
		dot.name = "ArcDot%d" % i
		var ball := SphereMesh.new()
		ball.radius = 0.045
		ball.height = 0.09
		ball.radial_segments = 8
		ball.rings = 4
		dot.mesh = ball
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.55, 0.95, 1.0)
		dot.material_override = mat
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(dot)
		_deactivate(dot)
		_arc_dots.append(dot)

## BO6/WZ kill banner: slanted black plate under the crosshair,
## orange edge, ELIMINATED in condensed bold white, victim name in
## cyan. Viewport-scaled (ref 1080) — the old banner was Godot's
## default font at fixed 36 px with a red outline (debug text).
func _build_kill_confirm() -> void:
	_kill_layer = CanvasLayer.new()
	_kill_layer.name = "KillConfirmLayer"
	_kill_layer.layer = 10
	add_child(_kill_layer)
	_kill_root = Control.new()
	_kill_root.name = "KillConfirmRoot"
	_kill_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kill_layer.add_child(_kill_root)
	var plate := KillPlate.new()
	plate.name = "KillPlate"
	plate.set_anchors_preset(Control.PRESET_FULL_RECT)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kill_root.add_child(plate)
	var row := HBoxContainer.new()
	row.name = "KillRow"
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kill_root.add_child(row)
	_kill_label = Label.new()
	_kill_label.name = "KillConfirm"
	_kill_label.text = "ELIMINATED"
	_kill_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_kill_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_kill_label)
	_kill_victim = Label.new()
	_kill_victim.name = "KillVictim"
	_kill_victim.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_kill_victim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_kill_victim)
	_kill_root.visible = false
	_kill_label.visible = false
	# Feel sub-line (medal/HEADSHOT) hangs under the UI plate,
	# inside the root so pop/fade apply to the whole banner.
	_kill_sub_label = Label.new()
	_kill_sub_label.name = "KillConfirmSub"
	_kill_sub_label.add_theme_color_override("font_color", KILL_MEDAL_COLOR)
	_kill_sub_label.add_theme_color_override("font_outline_color",
		Color(0.02, 0.08, 0.10, 0.95))
	_kill_sub_label.add_theme_constant_override("outline_size", 6)
	_kill_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kill_sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kill_root.add_child(_kill_sub_label)
	_kill_sub_label.visible = false
	_layout_kill_confirm()
	_deactivate(_kill_layer)

func _layout_kill_confirm() -> void:
	if _kill_root == null or not is_inside_tree():
		return
	var vp := get_viewport().get_visible_rect().size
	var sc := maxf(vp.y / 1080.0, 0.25)
	# Twin kill notification (reference): skull + "ELIMINATED +100"
	# centre-top, thin line under with orange segment, no plate.
	var w := 560.0 * sc
	var h := 92.0 * sc
	_kill_root.size = Vector2(w, h)
	_kill_root.position = Vector2(vp.x / 2.0 - w / 2.0, vp.y / 2.0 - 352.0 * sc)
	_kill_root.pivot_offset = Vector2(w, h) / 2.0
	var medium: Font = preload("res://fonts/BarlowCondensed-Medium.ttf")
	var tracked := FontVariation.new()
	tracked.base_font = medium
	tracked.spacing_glyph = 4
	_kill_label.add_theme_font_override("font", tracked)
	_kill_label.add_theme_font_size_override("font_size", int(42 * sc))
	_kill_label.add_theme_color_override("font_color", Color(0.97, 0.98, 0.99))
	_kill_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	_kill_label.add_theme_constant_override("shadow_offset_x", 1)
	_kill_label.add_theme_constant_override("shadow_offset_y", 1)
	_kill_victim.add_theme_font_override("font", medium)
	_kill_victim.add_theme_font_size_override("font_size", int(24 * sc))
	_kill_victim.add_theme_color_override("font_color", Color(1.0, 0.55, 0.20))
	_kill_victim.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	var row := _kill_root.get_node("KillRow") as HBoxContainer
	row.add_theme_constant_override("separation", int(14 * sc))
	row.offset_left = 52.0 * sc # skull glyph gutter
	row.offset_bottom = -34.0 * sc # line + sub-line below the text
	if _kill_sub_label != null:
		_kill_sub_label.add_theme_font_override("font", medium)
		_kill_sub_label.add_theme_font_size_override("font_size", int(24 * sc))
		_kill_sub_label.position = Vector2(0, h - 30.0 * sc)
		_kill_sub_label.size = Vector2(w, 30.0 * sc)

func _update_kill_confirm(_delta: float) -> void:
	if _kill_label == null:
		return
	if _kill_t <= 0.0:
		_kill_label.visible = false
		if _kill_sub_label != null:
			_kill_sub_label.visible = false
		_kill_root.visible = false
		_deactivate(_kill_layer)
		_kill_root.scale = Vector2.ONE
		return
	# Pop in fast, hold, fade out over the last 0.3 s.
	var age: float = KILL_CONFIRM_SECS - _kill_t
	var pop: float = minf(age / 0.08, 1.0)
	_kill_root.scale = Vector2.ONE * lerpf(1.06, 1.0, pop)
	var a: float = clampf(_kill_t / 0.3, 0.0, 1.0)
	var m: Color = _kill_root.modulate
	m.a = a
	_kill_root.modulate = m

## Twin kill-notification drawing: white skull glyph left of the
## text, thin white line under it with an orange centre segment.
## No plate/background (reference).
class KillPlate:
	extends Control
	func _draw() -> void:
		var sc := size.y / 92.0
		# skull
		var c := Vector2(size.x / 2.0 - 168.0 * sc, 26.0 * sc)
		var u := 21.0 * sc
		draw_circle(c + Vector2(0, -0.16) * u + Vector2(0, 1.5 * sc), u * 0.52, Color(0, 0, 0, 0.45))
		draw_circle(c + Vector2(0, -0.16) * u, u * 0.52, Color(0.97, 0.98, 0.99))
		draw_rect(Rect2(c + Vector2(-0.30, 0.18) * u, Vector2(0.60, 0.44) * u), Color(0.97, 0.98, 0.99))
		var dark := Color(0.04, 0.05, 0.06, 0.9)
		draw_circle(c + Vector2(-0.22, -0.10) * u, u * 0.14, dark)
		draw_circle(c + Vector2(0.22, -0.10) * u, u * 0.14, dark)
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(0, 0.06) * u, c + Vector2(0.10, 0.28) * u,
			c + Vector2(-0.10, 0.28) * u]), dark)
		for i in range(-1, 2):
			draw_line(c + Vector2(float(i) * 0.18, 0.38) * u,
				c + Vector2(float(i) * 0.18, 0.60) * u, dark, maxf(1.2, u * 0.06), true)
		# line with orange segment
		var y := 58.0 * sc
		var x0 := size.x / 2.0 - 210.0 * sc
		var x1 := size.x / 2.0 + 210.0 * sc
		draw_line(Vector2(x0, y + 1.5 * sc), Vector2(x1, y + 1.5 * sc), Color(0, 0, 0, 0.4), 3.0 * sc, true)
		draw_line(Vector2(x0, y), Vector2(x1, y), Color(1, 1, 1, 0.75), 2.5 * sc, true)
		draw_line(Vector2(size.x / 2.0 - 58.0 * sc, y), Vector2(size.x / 2.0 + 58.0 * sc, y),
			Color(1.0, 0.48, 0.08, 0.95), 3.5 * sc, true)

func _build_decal_pool() -> void:
	# Procedural scorch texture: dark radial blotch, alpha falloff.
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := Vector2(x - size / 2, y - size / 2).length() / (size / 2.0)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.05, 0.04, 0.03, a * a * 0.85))
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	quad.material = mat
	for i in DECAL_POOL_SIZE:
		var d := MeshInstance3D.new()
		d.name = "ImpactDecal%d" % i
		d.mesh = quad
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(d)
		_deactivate(d)
		allocated_nodes += 1
		_decal_pool.append(d)
		_decal_timers.append(0.0)


func _build_blood_pool() -> void:
	# Irregular dark-red blotch: radial falloff broken by noise
	# blobs so it never reads as a stamped circle. Original,
	# generated in code.
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var blobs: Array = []
	for i in 7:
		blobs.append([rng.randf_range(14.0, 50.0), rng.randf_range(14.0, 50.0),
			rng.randf_range(7.0, 17.0)])
	for y in size:
		for x in size:
			var a := 0.0
			for b in blobs:
				var dist := Vector2(x - float(b[0]), y - float(b[1])).length()
				a = maxf(a, clampf(1.0 - dist / float(b[2]), 0.0, 1.0))
			img.set_pixel(x, y, Color(0.32, 0.02, 0.02, a * a * 0.92))
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(0.30, 0.30)
	quad.material = mat
	for i in BLOOD_DECAL_POOL_SIZE:
		var d := MeshInstance3D.new()
		d.name = "BloodDecal%d" % i
		d.mesh = quad
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(d)
		_deactivate(d)
		allocated_nodes += 1
		_blood_pool.append(d)
		_blood_timers.append(0.0)

func _build_casing_pool() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.44, 0.20)
	mat.metallic = 0.8
	mat.roughness = 0.35
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.006
	cyl.bottom_radius = 0.007
	cyl.height = 0.045
	cyl.radial_segments = 8
	cyl.material = mat
	for i in CASING_POOL_SIZE:
		var c := MeshInstance3D.new()
		c.name = "ShellCasing%d" % i
		c.mesh = cyl
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)
		_deactivate(c)
		allocated_nodes += 1
		_casing_pool.append(c)
		_casing_vel.append(Vector3.ZERO)
		_casing_spin.append(Vector3.ZERO)
		_casing_timers.append(0.0)


func _build_projectile_pool() -> void:
	var mat := _unshaded(Color(1.0, 0.62, 0.30), Color(1.0, 0.48, 0.16), 2.0)
	var sphere := SphereMesh.new()
	sphere.radius = 0.02
	sphere.height = 0.04
	sphere.material = mat
	for i in PROJECTILE_POOL_SIZE:
		var n := MeshInstance3D.new()
		n.name = "Projectile%d" % i
		n.mesh = sphere
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
		_deactivate(n)
		allocated_nodes += 1
		_projectile_pool.append(n)
		_projectile_state.append({"active": false})

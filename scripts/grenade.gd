## Grenade — thrown equipment (Patrick 2026-12-20 Phase 6).
## One RigidBody system, four kinds: FRAG (fuse 2.5 s, radius 7 m,
## 98 dmg centre falling linearly to 0 at the edge, hurts the
## thrower), FLASH (whiteout + audio muffle by facing/distance/
## occlusion), SMOKE (pooled cloud that blocks bot perception and
## aim assist), STUN (slow + turn penalty, small damage). Cooking
## is combat's job: it passes the REMAINING fuse to init(), so a
## cooked grenade bursts sooner after the throw and an overcooked
## one bursts in the hand (combat spawns it at the hand).
## LAN: the throw registers with the server (kind + remaining
## fuse); frag/stun damage claims and flash/smoke/stun
## detonations are validated against that tracked grenade. The
## server also relays a visual REPLICA event (origin/velocity/
## kind/fuse params only) to every other peer, so a thrown
## grenade is seen flying and bouncing on every phone — the
## replica is visual-only: it never registers, never damages,
## and its frag expiry only puffs + shakes/suppresses the LOCAL
## player (health stays server-authoritative).
class_name Grenade
extends RigidBody3D

enum Kind { FRAG, FLASH, SMOKE, STUN }

const KIND_NAMES: Array[String] = ["FRAG", "FLASH", "SMOKE", "STUN"]
const KIND_FUSES: Array[float] = [2.5, 1.8, 1.2, 1.8]
const SPAWN_COUNTS: Array[int] = [1, 2, 1, 2]
const MAX_COUNTS: Array[int] = [2, 3, 2, 3]
const FLASH_RADIUS_M := 18.0
const FLASH_MAX_SECS := 3.6
const SMOKE_RADIUS_M := 2.8
const SMOKE_SECS := 12.0
const STUN_RADIUS_M := 7.5
const STUN_MAX_SECS := 3.2
const STUN_DAMAGE := 8.0
## Bounce the arc preview estimates; the physics material uses
## the same numbers so preview and flight agree.
const BOUNCE_RESTITUTION := 0.35
const BOUNCE_FRICTION := 0.7

var kind: int = Kind.FRAG
var _thrower: Node3D
var _fuse := GameConfig.GRENADE_FUSE_SECS
var _exploded := false
## Server grenade id from throw registration (0 = offline/bots, or
## registration refused: the blast then cannot damage remote players,
## the server rejects claims with no tracked grenade behind them).
var _net_grenade_id := 0
var _in_match := false
var _net: Node = null
## Visual-only LAN replica of another peer's throw (see header).
var is_replica := false
var replica_grenade_id := 0 # server grenade id it mirrors
var replica_thrower_peer_id := 0
var _visual_kind := -1
var _visual_root: Node3D = null

## Remaining fuse seconds (cook/HUD/tests).
func fuse_left() -> float:
	return _fuse

static func fuse_for_kind(p_kind: int) -> float:
	return KIND_FUSES[clampi(p_kind, Kind.FRAG, Kind.STUN)]

static func name_for_kind(p_kind: int) -> String:
	return KIND_NAMES[clampi(p_kind, Kind.FRAG, Kind.STUN)]

static func is_valid_kind(p_kind: int) -> bool:
	return p_kind >= Kind.FRAG and p_kind <= Kind.STUN

## Flash whiteout duration: distance falloff x facing factor x
## occlusion. facing_dot = victim look dir . dir-to-blast
## (1 = staring at it, -1 = back turned). Pure; client and LAN
## server compute the same number from the same inputs.
static func flash_duration_for(dist: float, facing_dot: float,
		occluded: bool) -> float:
	if dist >= FLASH_RADIUS_M:
		return 0.0
	var base := FLASH_MAX_SECS * clampf(1.0 - dist / FLASH_RADIUS_M, 0.0, 1.0)
	# Close flashes saturate: inside 4 m the full duration holds.
	if dist <= 4.0:
		base = FLASH_MAX_SECS
	var facing := 0.25 + 0.75 * pow(clampf((facing_dot + 0.2) / 1.2, 0.0, 1.0), 1.5)
	var duration := base * facing
	if occluded:
		duration *= 0.15
	return duration

## Stun duration by distance/occlusion (facing does not matter:
## it is concussion, not light). Pure, shared with the server.
static func stun_duration_for(dist: float, occluded: bool) -> float:
	if dist >= STUN_RADIUS_M + 1.5:
		return 0.0
	var duration := STUN_MAX_SECS * clampf(1.0 - dist / (STUN_RADIUS_M + 1.5), 0.0, 1.0)
	if occluded:
		duration *= 0.2
	return duration

func _ready() -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.15
	shape.shape = sphere
	add_child(shape)
	var phys := PhysicsMaterial.new()
	phys.bounce = BOUNCE_RESTITUTION
	phys.friction = BOUNCE_FRICTION
	physics_material_override = phys
	_build_visual()

## Code-built per-kind body: frag olive ball, flash silver
## cylinder, smoke grey-green canister with orange stripe, stun
## dark slate cylinder. No yellow, no placeholder.
func _build_visual() -> void:
	if _visual_root != null:
		_visual_root.queue_free()
	_visual_root = Node3D.new()
	_visual_root.name = "EquipmentVisual"
	add_child(_visual_root)
	_visual_kind = kind
	var mesh := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.45
	match kind:
		Kind.FLASH:
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.09
			cyl.bottom_radius = 0.09
			cyl.height = 0.26
			mesh.mesh = cyl
			mat.albedo_color = Color(0.75, 0.78, 0.82)
			mat.metallic = 0.7
		Kind.SMOKE:
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.10
			cyl.bottom_radius = 0.10
			cyl.height = 0.30
			mesh.mesh = cyl
			mat.albedo_color = Color(0.32, 0.38, 0.33)
			mat.metallic = 0.3
		Kind.STUN:
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.09
			cyl.bottom_radius = 0.09
			cyl.height = 0.24
			mesh.mesh = cyl
			mat.albedo_color = Color(0.16, 0.22, 0.34)
			mat.metallic = 0.5
		_:
			var ball := SphereMesh.new()
			ball.radius = 0.15
			ball.height = 0.3
			mesh.mesh = ball
			mat.albedo_color = Color(0.15, 0.3, 0.15)
			mat.metallic = 0.25
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(mesh)
	if kind == Kind.SMOKE:
		var stripe := MeshInstance3D.new()
		var band := CylinderMesh.new()
		band.top_radius = 0.105
		band.bottom_radius = 0.105
		band.height = 0.07
		stripe.mesh = band
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(1.0, 0.30, 0.0)
		smat.emission_enabled = true
		smat.emission = Color(1.0, 0.30, 0.0)
		smat.emission_energy_multiplier = 0.6
		stripe.material_override = smat
		stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_root.add_child(stripe)

## fuse_secs < 0 = the kind's full fuse; cooking passes what is
## left, overcook passes ~0.05 (bursts in the hand).
func init(throw_velocity: Vector3, thrower: Node3D,
		p_kind: int = Kind.FRAG, fuse_secs: float = -1.0) -> void:
	kind = clampi(p_kind, Kind.FRAG, Kind.STUN)
	if is_inside_tree() and _visual_kind != kind:
		_build_visual() # _ready ran with the default frag body
	_fuse = fuse_for_kind(kind) if fuse_secs < 0.0 \
		else clampf(fuse_secs, 0.03, fuse_for_kind(kind))
	linear_velocity = throw_velocity
	_thrower = thrower
	# In a match, register the throw with the server NOW (origin is
	# already set by the thrower): the explosion claim later names
	# the acked grenade id, and the server bounds the blast by this
	# tracked origin/velocity/fuse. Offline/bots skip this entirely.
	if is_inside_tree():
		var net := get_tree().get_first_node_in_group("tryhards_net_manager")
		if net != null and net.has_method("is_in_match") and net.is_in_match():
			_in_match = true
			_net = net
			net.report_grenade_throw(global_position, throw_velocity,
				Callable(self, "_on_net_grenade_registered"), kind, _fuse)

func _on_net_grenade_registered(grenade_id: int) -> void:
	_net_grenade_id = grenade_id

## Spawn as the visual replica of a remote throw. Same body,
## same bounce material, same fuse — but on collision layer 0
## (bounces off the world, nothing collides with it, shots pass
## through) and with no registration/damage path at all.
func init_replica(throw_velocity: Vector3, p_kind: int,
		fuse_secs: float, grenade_id: int = 0,
		thrower_peer_id: int = 0) -> void:
	is_replica = true
	replica_grenade_id = grenade_id
	replica_thrower_peer_id = thrower_peer_id
	kind = clampi(p_kind, Kind.FRAG, Kind.STUN)
	if is_inside_tree() and _visual_kind != kind:
		_build_visual()
	_fuse = clampf(fuse_secs, 0.03, fuse_for_kind(kind))
	linear_velocity = throw_velocity
	collision_layer = 0
	collision_mask = 1 # world only: bounce, never block a body/shot

func _physics_process(delta: float) -> void:
	_fuse -= delta
	if _fuse <= 0.0 and not _exploded:
		_explode()

## Detonate immediately (tests / scripted bursts).
func explode_now() -> void:
	_explode()

func _explode() -> void:
	if _exploded:
		return
	_exploded = true
	if is_replica:
		_explode_replica()
		queue_free()
		return
	match kind:
		Kind.FLASH:
			_explode_flash()
		Kind.SMOKE:
			_explode_smoke()
		Kind.STUN:
			_explode_stun()
		_:
			_explode_frag()
	# LAN: the server validates the detonation against the tracked
	# grenade and broadcasts the effect (per-peer flash/stun
	# duration, smoke cloud to everyone else). Frag damage claims
	# already flow through report_grenade_hit.
	if _in_match and kind != Kind.FRAG and _net != null \
			and _net.has_method("report_equipment_detonation"):
		_net.report_equipment_detonation(_net_grenade_id, kind, global_position)
	queue_free()

## Replica fuse expiry: visual + local feel only. Frag puffs and
## shakes/suppresses the LOCAL player by distance (the same
## numbers as _explode_frag; health itself arrives via the
## server damage claim, never from here). Flash/smoke/stun
## visuals come from the server-validated detonation broadcast,
## so the replica just disappears — no double effect.
func _explode_replica() -> void:
	if kind != Kind.FRAG:
		return
	var fx = _effects()
	if fx != null:
		fx.smoke_puff(global_position)
	AudioManager.play_equipment_detonation(kind, global_position)
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group("combatants"):
		var c := node as PlayerCombat
		if c == null or not c.is_local_player or c.is_dead:
			continue
		var dist := global_position.distance_to(c.eye_position())
		if dist < 16.0:
			c.add_screen_shake(clampf(0.75 * (1.0 - dist / 16.0), 0.0, 0.75))
		if dist < GameConfig.GRENADE_RADIUS + 4.0:
			c.add_suppression(0.55 * (1.0 - dist / (GameConfig.GRENADE_RADIUS + 4.0)))

func _effects() -> Node:
	return get_tree().get_first_node_in_group("effects") \
		if is_inside_tree() else null

## World-occlusion between the blast and a victim eye.
func _occluded_to(eye: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(global_position, eye)
	query.collision_mask = 1 # world only
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	return not hit.is_empty() \
		and global_position.distance_to(hit["position"]) \
			< global_position.distance_to(eye) - 0.4

## Victim look direction (camera when wired, else body forward).
static func _look_dir(c: PlayerCombat) -> Vector3:
	if c.fps_camera != null:
		return -c.fps_camera.global_transform.basis.z
	if c.movement != null:
		return c.movement.camera_forward()
	return -c.global_transform.basis.z

func _explode_flash() -> void:
	var fx = _effects()
	if fx != null and fx.has_method("flash_burst"):
		fx.flash_burst(global_position)
	AudioManager.play_equipment_detonation(kind, global_position)
	for node in get_tree().get_nodes_in_group("combatants"):
		var c := node as PlayerCombat
		if c == null or c.is_dead:
			continue
		# LAN: the local player's flash comes from the server
		# broadcast (validated duration), never double-applied.
		if _in_match and c.is_local_player:
			continue
		var eye := c.eye_position()
		var to_blast := global_position - eye
		var dist := to_blast.length()
		var facing := _look_dir(c).dot(to_blast / dist) if dist > 0.01 else 1.0
		var duration := flash_duration_for(dist, facing, _occluded_to(eye))
		if duration > 0.15:
			c.apply_flash(duration)

func _explode_smoke() -> void:
	AudioManager.play_equipment_detonation(kind, global_position)
	EffectsManager.register_smoke_volume(global_position,
		SMOKE_RADIUS_M, SMOKE_SECS)
	var fx = _effects()
	if fx != null and fx.has_method("smoke_cloud"):
		fx.smoke_cloud(global_position)

func _explode_stun() -> void:
	var fx = _effects()
	if fx != null:
		fx.smoke_puff(global_position)
	AudioManager.play_equipment_detonation(kind, global_position)
	for node in get_tree().get_nodes_in_group("combatants"):
		var c := node as PlayerCombat
		if c == null or c.is_dead:
			continue
		if _in_match and c.is_local_player:
			continue # server broadcast applies it (validated)
		var eye := c.eye_position()
		var dist := global_position.distance_to(eye)
		var duration := stun_duration_for(dist, _occluded_to(eye))
		if duration > 0.2:
			c.apply_stun(duration)
	# Small concussion damage through the same claim path as frag
	# (server recomputes stun damage from the tracked kind).
	_apply_blast_damage(STUN_RADIUS_M, STUN_DAMAGE)

func _explode_frag() -> void:
	var fx = _effects()
	if fx != null:
		fx.smoke_puff(global_position)
	_apply_blast_damage(GameConfig.GRENADE_RADIUS, GameConfig.GRENADE_DAMAGE)
	# Explosion shake + suppression (Phase 5): everyone near the
	# blast feels it, damage radius or not, fading with distance.
	for node in get_tree().get_nodes_in_group("combatants"):
		var c := node as PlayerCombat
		if c == null or c.is_dead:
			continue
		var dist := global_position.distance_to(c.eye_position())
		if dist < 16.0:
			c.add_screen_shake(clampf(0.75 * (1.0 - dist / 16.0), 0.0, 0.75))
		if dist < GameConfig.GRENADE_RADIUS + 4.0:
			c.add_suppression(0.55 * (1.0 - dist / (GameConfig.GRENADE_RADIUS + 4.0)))

## Shared blast damage: one application per character (movement
## capsule + hitboxes answer for the same person), linear
## falloff, thrower hurt but not credited, remote players via
## the tracked-grenade claim.
func _apply_blast_damage(radius: float, centre_damage: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	query.shape = sphere
	query.transform = Transform3D(Basis(), global_position)
	var hits: Array[Dictionary] = space.intersect_shape(query, 32)
	var by_root: Dictionary = {}
	for hit in hits:
		var c0: Object = hit["collider"]
		if c0 == null or not c0.has_method("apply_damage"):
			continue
		var root: Object = c0
		if c0 is Hitbox and (c0 as Hitbox).damage_target != null:
			root = (c0 as Hitbox).damage_target
		if not by_root.has(root) or by_root[root] is Hitbox:
			by_root[root] = c0
	for root in by_root:
		var collider: Object = by_root[root]
		var is_thrower_body: bool = _thrower is PlayerCombat \
			and root == (_thrower as PlayerCombat).movement
		# Hardpoint friendly fire off: teammates (not the thrower)
		# take no blast damage. FFA unchanged.
		if _thrower is PlayerCombat and not is_thrower_body:
			var tc := _thrower as PlayerCombat
			if tc.match_controller != null and tc.match_controller.is_hardpoint() and tc.team_id != 0:
				var vc: PlayerCombat = null
				if root is Node:
					vc = (root as Node).get_node_or_null("PlayerCombat") as PlayerCombat
				if vc != null and vc != tc and vc.team_id == tc.team_id:
					continue
		var dist: float = global_position.distance_to((collider as Node3D).global_position)
		var dmg: float = centre_damage * (1.0 - dist / radius)
		if dmg > 0.0:
			var killed: bool
			if _in_match and root is PlayerSync:
				killed = (root as PlayerSync).report_grenade_hit(
					dmg, global_position, _net_grenade_id)
			else:
				killed = collider.apply_damage(dmg, false, global_position,
					WeaponDefs.WeaponKind.GRENADE)
			if _thrower != null and _thrower.has_method("register_grenade_hit") and collider != _thrower and not is_thrower_body:
				_thrower.register_grenade_hit(dmg, killed, _victim_id_for(collider))

## Kill attribution, same rule as PlayerCombat._victim_id_for: a bot
## reports its roster id, a remote player its peer id, anything else "".
func _victim_id_for(collider: Object) -> String:
	if collider is BotController:
		return (collider as BotController).roster_id
	if collider is PlayerSync:
		return str((collider as PlayerSync).peer_id)
	return ""

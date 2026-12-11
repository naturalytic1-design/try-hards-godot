## Grenade — port of Unity PlayerCombat.Grenade.
## Fuse 2.5 s, radius 7 m, 98 dmg centre falling linearly to 0 at the edge.
## Hurts the thrower too.
class_name Grenade
extends RigidBody3D

var _thrower: Node3D
var _fuse := GameConfig.GRENADE_FUSE_SECS
var _exploded := false

func _ready() -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.15
	shape.shape = sphere
	add_child(shape)
	var mesh := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.15
	ball.height = 0.3
	mesh.mesh = ball
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.3, 0.15)
	mesh.material_override = mat
	add_child(mesh)

func init(throw_velocity: Vector3, thrower: Node3D) -> void:
	linear_velocity = throw_velocity
	_thrower = thrower

func _physics_process(delta: float) -> void:
	_fuse -= delta
	if _fuse <= 0.0 and not _exploded:
		_explode()

func _explode() -> void:
	var fx = get_tree().get_first_node_in_group("effects")
	if fx != null:
		fx.smoke_puff(global_position)
	_exploded = true
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = GameConfig.GRENADE_RADIUS
	query.shape = sphere
	query.transform = Transform3D(Basis(), global_position)
	var hits: Array[Dictionary] = space.intersect_shape(query, 32)
	# One application per character: the movement capsule and the
	# §6 hitboxes all answer apply_damage for the same person.
	# Prefer the body collider over a hitbox for distance/id.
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
		# The thrower's own body takes damage (hurts the thrower
		# too) but is not a hit to credit — the movement capsule
		# is the same person as the combat node, not a victim.
		var is_thrower_body: bool = _thrower is PlayerCombat \
			and root == (_thrower as PlayerCombat).movement
		var dist: float = global_position.distance_to((collider as Node3D).global_position)
		var dmg: float = GameConfig.GRENADE_DAMAGE * (1.0 - dist / GameConfig.GRENADE_RADIUS)
		if dmg > 0.0:
			# Review F9: report the result back to the thrower's
			# combat — a grenade kill counts, shows the hitmarker and
			# credits accuracy, like a gun kill. The thrower hurting
			# itself is not a kill for it (its own apply_damage
			# handles its death).
			var killed: bool = collider.apply_damage(dmg, false, global_position)
			if _thrower != null and _thrower.has_method("register_grenade_hit") and collider != _thrower and not is_thrower_body:
				_thrower.register_grenade_hit(dmg, killed, _victim_id_for(collider))
	queue_free()

## Kill attribution, same rule as PlayerCombat._victim_id_for: a bot
## reports its roster id, a remote player its peer id, anything else "".
func _victim_id_for(collider: Object) -> String:
	if collider is BotController:
		return (collider as BotController).roster_id
	if collider is PlayerSync:
		return str((collider as PlayerSync).peer_id)
	return ""

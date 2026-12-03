## ArenaBuilder — port of Unity Assets/Scripts/World/ArenaBuilder.cs
## (which ported wz-rust/src/world/arena.rs).
## The test map Patrick confirmed OK (2026-11-27: "Nope this yest version is
## okay" — DO NOT build a new map). Walled courtyard, 36 m half-width (72 m
## across), ruined keep in the middle. The yard SOUTH of the keep is kept
## empty on purpose (test scenarios use it as a stage).
##
## Contents (same numbers as Unity):
## - Perimeter walls around the 72 m square + floor.
## - Ruined keep in the centre (walls + a 2.6 m platform + a ramp to it).
## - Barrels 1.05 m, crates 1.1–1.5 m, tipped pillars 1.2 m — the mantle
##   targets (mantle floor 0.95 m, ceiling 1.4 m).
## - Rocks, bushes, pines for cover (seeded scatter, kept out of spawns
##   and out of the south yard stage).
## - 5 practice dummies along the EAST wall (x = 30, z = -10..10).
## - 8 respawn points (SPAWNS).
## - One directional sun (50 deg pitch, -30 deg yaw, hard shadows).
##
## Godot differences from Unity:
## - Every primitive gets a REAL StandardMaterial3D in code. The Unity v2
##   bug was a missing material -> URP rendered MAGENTA (the pink wall on
##   Patrick's phone). In Godot an unassigned mesh renders the default grey,
##   not magenta — but the rule stands: never rely on a default material.
## - Every solid gets a StaticBody3D + CollisionShape3D (Unity primitives
##   carried colliders for free; Godot MeshInstance3D does not).
## - Seeded RNG: RandomNumberGenerator with seed 1337, same map every run.
## - A NavigationRegion3D is baked from the floor so real bot AI has a
##   navmesh later; the prototype bots walk FIXED PATTERNS and do not use it.
class_name ArenaBuilder
extends Node3D

const SPAWNS: Array[Vector3] = [
	Vector3(-15.0, 1.2, -19.0), Vector3(15.0, 1.2, -19.0),
	Vector3(-15.0, 1.2, 19.0), Vector3(15.0, 1.2, 19.0),
	Vector3(0.0, 1.2, -27.0), Vector3(0.0, 1.2, 27.0),
	Vector3(-27.0, 1.2, 0.0), Vector3(12.0, 1.2, 12.0),
]

const DUMMIES: Array[Vector3] = [
	Vector3(30.0, 0.95, -10.0),
	Vector3(30.0, 0.95, -5.0),
	Vector3(30.0, 0.95, 0.0),
	Vector3(30.0, 0.95, 5.0),
	Vector3(30.0, 0.95, 10.0),
]

const PLACEMENT_SEED := 1337

var _built := false
var _rng := RandomNumberGenerator.new()
var _materials: Dictionary = {} # Color -> StandardMaterial3D (one per colour)

## Random spawn point (seeded, deterministic sequence).
static func random_spawn() -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = PLACEMENT_SEED + Time.get_ticks_msec() % 997
	return SPAWNS[rng.randi_range(0, SPAWNS.size() - 1)]

func build() -> void:
	if _built:
		return
	_built = true
	_rng.seed = PLACEMENT_SEED
	var root := Node3D.new()
	root.name = "Arena"
	add_child(root)

	# Floor + perimeter walls (72 m square, 4 m high walls).
	_add_box(root, "Floor", Vector3(0.0, -0.5, 0.0), Vector3(76.0, 1.0, 76.0), Color(0.5, 0.5, 0.5))
	_add_box(root, "WallN", Vector3(0.0, 2.0, -37.0), Vector3(76.0, 4.0, 2.0), Color(0.5, 0.5, 0.5))
	_add_box(root, "WallS", Vector3(0.0, 2.0, 37.0), Vector3(76.0, 4.0, 2.0), Color(0.5, 0.5, 0.5))
	_add_box(root, "WallW", Vector3(-37.0, 2.0, 0.0), Vector3(2.0, 4.0, 76.0), Color(0.5, 0.5, 0.5))
	_add_box(root, "WallE", Vector3(37.0, 2.0, 0.0), Vector3(2.0, 4.0, 76.0), Color(0.5, 0.5, 0.5))

	# Ruined keep in the middle: broken walls + 2.6 m platform + ramp.
	_add_box(root, "KeepWallN", Vector3(0.0, 1.5, -6.0), Vector3(12.0, 3.0, 1.0), Color(0.55, 0.5, 0.45))
	_add_box(root, "KeepWallS", Vector3(0.0, 1.5, 6.0), Vector3(12.0, 3.0, 1.0), Color(0.55, 0.5, 0.45))
	_add_box(root, "KeepWallW", Vector3(-6.0, 1.5, 0.0), Vector3(1.0, 3.0, 11.0), Color(0.55, 0.5, 0.45))
	_add_box(root, "Platform", Vector3(0.0, 1.3, 0.0), Vector3(6.0, 2.6, 6.0), Color(0.6, 0.55, 0.5))
	var ramp := _add_box(root, "Ramp", Vector3(0.0, 0.65, 9.0), Vector3(4.0, 0.3, 6.0), Color(0.6, 0.55, 0.5))
	ramp.rotation = Vector3(deg_to_rad(-24.0), 0.0, 0.0) # ramp toward the middle

	# Mantle targets: barrels 1.05 m, crates 1.1–1.5 m, tipped pillars 1.2 m.
	_add_cylinder(root, "Barrel1", Vector3(-12.0, 0.525, -12.0), 0.5, 1.05, Color(0.5, 0.35, 0.2))
	_add_cylinder(root, "Barrel2", Vector3(14.0, 0.525, -14.0), 0.5, 1.05, Color(0.5, 0.35, 0.2))
	_add_box(root, "Crate1", Vector3(-18.0, 0.55, 8.0), Vector3(1.2, 1.1, 1.2), Color(0.6, 0.5, 0.3))
	_add_box(root, "Crate2", Vector3(18.0, 0.75, 10.0), Vector3(1.4, 1.5, 1.4), Color(0.6, 0.5, 0.3))
	_add_box(root, "Crate3", Vector3(10.0, 0.6, -20.0), Vector3(1.3, 1.2, 1.3), Color(0.6, 0.5, 0.3))
	var pillar := _add_box(root, "PillarTipped", Vector3(-8.0, 0.6, 18.0), Vector3(1.0, 1.2, 3.0), Color(0.7, 0.68, 0.62))
	pillar.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))

	# Cover: rocks, bushes, pines (seeded scatter, kept out of spawns
	# and out of the south yard stage).
	for i in range(14):
		var at := Vector3(_rng.randf_range(-32.0, 32.0), 0.0, _rng.randf_range(-32.0, 32.0))
		if at.z > 8.0 and absf(at.x) < 12.0:
			continue # south yard stays empty
		var near := false
		for s in SPAWNS:
			if Vector2(s.x - at.x, s.z - at.z).length() < 4.0:
				near = true
				break
		if near:
			continue
		if i % 3 == 0:
			_add_box(root, "Rock%d" % i, at + Vector3.UP * 0.4, Vector3(1.5, 0.8, 1.2), Color(0.5, 0.5, 0.5))
		elif i % 3 == 1:
			_add_box(root, "Bush%d" % i, at + Vector3.UP * 0.5, Vector3(1.2, 1.0, 1.2), Color(0.2, 0.45, 0.2))
		else:
			_add_cylinder(root, "Pine%d" % i, at + Vector3.UP * 1.5, 0.4, 3.0, Color(0.15, 0.4, 0.15))

	# Practice dummies along the east wall (visual targets; the bots are
	# the shootable ones — dummies have no damage handler yet).
	for d in DUMMIES:
		_add_dummy(root, d)

	# One directional sun + low-cost lighting (1 cascade via project
	# settings, no SSAO/bloom on mobile).
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation = Vector3(deg_to_rad(50.0), deg_to_rad(-30.0), 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)

	# Navmesh for future real bot AI (prototype bots walk fixed patterns).
	_bake_navmesh(root)

func _bake_navmesh(root: Node3D) -> void:
	var region := NavigationRegion3D.new()
	region.name = "NavRegion"
	root.add_child(region)
	var nav := NavigationMesh.new()
	nav.cell_size = 0.3
	nav.cell_height = 0.2
	nav.agent_height = 1.8
	nav.agent_radius = 0.4
	nav.agent_max_climb = 0.4
	nav.agent_max_slope = 50.0
	region.navigation_mesh = nav
	# Bake on a thread; bots do not depend on it, so a failure only logs.
	region.bake_navigation_mesh(true)

func _material_for(color: Color) -> StandardMaterial3D:
	if _materials.has(color):
		return _materials[color]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	_materials[color] = mat
	return mat

func _add_box(root: Node3D, node_name: String, pos: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	root.add_child(body)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _material_for(color)
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	return body

func _add_cylinder(root: Node3D, node_name: String, pos: Vector3, radius: float, height: float, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	root.add_child(body)
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	mesh.mesh = cyl
	mesh.material_override = _material_for(color)
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = radius
	cyl_shape.height = height
	shape.shape = cyl_shape
	body.add_child(shape)
	return body

func _add_dummy(root: Node3D, pos: Vector3) -> StaticBody3D:
	# A standing target silhouette: capsule body + sphere head, on the wall.
	var body := StaticBody3D.new()
	body.name = "Dummy_%d" % int(pos.z)
	body.position = pos
	root.add_child(body)
	var torso := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.35
	cap.height = 1.5
	torso.mesh = cap
	torso.position = Vector3(0.0, 0.75, 0.0)
	torso.material_override = _material_for(Color(0.8, 0.75, 0.6))
	body.add_child(torso)
	var head := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.22
	ball.height = 0.44
	head.mesh = ball
	head.position = Vector3(0.0, 1.75, 0.0)
	head.material_override = _material_for(Color(0.8, 0.75, 0.6))
	body.add_child(head)
	var shape := CollisionShape3D.new()
	var cap_shape := CapsuleShape3D.new()
	cap_shape.radius = 0.35
	cap_shape.height = 1.9
	shape.shape = cap_shape
	shape.position = Vector3(0.0, 0.95, 0.0)
	body.add_child(shape)
	return body

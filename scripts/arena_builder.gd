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
	Vector3(30.0, 0.0, -10.0),
	Vector3(30.0, 0.0, -5.0),
	Vector3(30.0, 0.0, 0.0),
	Vector3(30.0, 0.0, 5.0),
	Vector3(30.0, 0.0, 10.0),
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
	_add_floor(root)
	_add_box(root, "WallN", Vector3(0.0, 2.0, -37.0), Vector3(76.0, 4.0, 2.0), Color(0.5, 0.5, 0.5), true)
	_add_box(root, "WallS", Vector3(0.0, 2.0, 37.0), Vector3(76.0, 4.0, 2.0), Color(0.5, 0.5, 0.5), true)
	_add_box(root, "WallW", Vector3(-37.0, 2.0, 0.0), Vector3(2.0, 4.0, 76.0), Color(0.5, 0.5, 0.5), true)
	_add_box(root, "WallE", Vector3(37.0, 2.0, 0.0), Vector3(2.0, 4.0, 76.0), Color(0.5, 0.5, 0.5), true)

	# Ruined keep in the middle: broken walls + 2.6 m platform + ramp.
	# Round-6 F4: the stone was (0.55, 0.5, 0.45) and rendered as a
	# near-black silhouette against the sky on the menu — the first
	# screen did not sell the courtyard. Brighter warm stone now so
	# the keep reads as stone, not shadow.
	_add_box(root, "KeepWallN", Vector3(0.0, 1.5, -6.0), Vector3(12.0, 3.0, 1.0), Color(0.72, 0.66, 0.58), true)
	_add_box(root, "KeepWallS", Vector3(0.0, 1.5, 6.0), Vector3(12.0, 3.0, 1.0), Color(0.72, 0.66, 0.58), true)
	_add_box(root, "KeepWallW", Vector3(-6.0, 1.5, 0.0), Vector3(1.0, 3.0, 11.0), Color(0.72, 0.66, 0.58), true)
	_add_box(root, "Platform", Vector3(0.0, 1.3, 0.0), Vector3(6.0, 2.6, 6.0), Color(0.75, 0.70, 0.62), true)
	# No ramp here any more (phone test, 2026-12-04): the ramp slab was
	# built BACKWARDS (rotation -24 deg put its high end at the south,
	# z = 12) so it stood as a 1.9 m wall across the centre lane — the
	# player walked north from spawn, wedged at z = 12.02 and the view
	# juddered against it. The keep's south wall blocks the platform
	# anyway, so a ramp leads nowhere useful; the courtyard stays flat
	# and walkable. A proper keep entrance is a follow-up, not a slab.
	# Ruined parapet (Pass 2 answer, major 2): broken segments on the
	# keep's north and south walls, so the top edge is not one clean
	# horizontal line — a ground bot's head crossing it no longer reads
	# as standing on the wall. (Verified: all 4 bots are on the
	# ground, TICK log — it was perspective, not a bot on the wall.)
	for px in [-4.0, 0.0, 4.0]:
		_add_box(root, "ParapetN%d" % int(px), Vector3(px, 3.25, -6.0), Vector3(2.0, 0.5, 1.0), Color(0.72, 0.66, 0.58), true)
		_add_box(root, "ParapetS%d" % int(px), Vector3(px, 3.25, 6.0), Vector3(2.0, 0.5, 1.0), Color(0.72, 0.66, 0.58), true)
	_add_clouds(root)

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
	# SIGN FIX (Stream D, BUILD 12): rotation.x was +50 deg, but Godot
	# lights shine along -Z — positive X pitched the sun UP, so no
	# direct sun ever reached the ground (the slate-blue ground in
	# every BUILD 11 screenshot). Negative X pitches it down.
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(-30.0), 0.0)
	sun.shadow_enabled = false # baked sun (Patrick 2026-12-20)
	root.add_child(sun)

	# Navmesh for future real bot AI (prototype bots walk fixed patterns).
	_bake_navmesh(root)

func _bake_navmesh(root: Node3D) -> void:
	var region := NavigationRegion3D.new()
	region.name = "NavRegion"
	root.add_child(region)
	var nav := NavigationMesh.new()
	nav.cell_size = 0.3
	nav.cell_height = 0.25 # Review F4: matches the navigation map's cell height (0.2 vs 0.25 warned on every run).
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

## Ground texture (Pass 2): the old flat-grey floor read as a void in
## the frame. A 256 px tile (4 m on the ground, 1 m grid lines, seeded
## speckle) so the ground reads as a surface with scale. Generated in
## code — no asset to ship, and the seed keeps it identical every run.
## Cached: one texture, reused by every textured surface.
var _ground_texture: ImageTexture
func _make_ground_texture() -> ImageTexture:
	if _ground_texture != null:
		return _ground_texture
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var base := Color(0.60, 0.50, 0.38) # Warm sandy dirt, not slate:
	# the first warm stone (0.55,0.52,0.47) still rendered blue
	# (57,74,88) because the sky ambient is blue and the sun reaches
	# the floor weakly — the texture has to be clearly warm (R-B 0.22)
	# for the rendered ground to read as dirt, not water (Pass 2
	# answer, blocker 2 — second attempt, measured by pixel sample).
	var line := Color(0.54, 0.45, 0.34)
	for y in range(size):
		for x in range(size):
			var c := base
			# 1 m grid (64 px per metre at 4 m per tile).
			if x % 64 == 0 or y % 64 == 0:
				c = line
			# Speckle: +-0.04 brightness, seeded.
			var n: float = rng.randf_range(-0.04, 0.04)
			c = Color(clampf(c.r + n, 0.0, 1.0), clampf(c.g + n, 0.0, 1.0), clampf(c.b + n, 0.0, 1.0))
			img.set_pixel(x, y, c)
	_ground_texture = ImageTexture.create_from_image(img)
	return _ground_texture

## Clouds (Pass 2 answer, major 3): the sky was a flat gradient with
## a disc sun. Six flattened white puffs (overlapping boxes, no
## collision — decoration only) at 35–55 m, so the sky has something
## in it and the horizon stops reading as a painted backdrop.
func _add_clouds(root: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	# Higher (70–90 m, not 38–55) and softer (0.5 alpha): the first
	# version sat low and solid and read as floating white slabs — and
	# the boxes CAST SHADOWS by default, which darkened the whole
	# arena (the answers-game shot). Clouds cast no shadow now.
	var spots: Array = [
		[Vector3(-20.0, 75.0, -30.0), Vector3(14.0, 2.0, 6.0)],
		[Vector3(15.0, 85.0, -25.0), Vector3(18.0, 2.5, 7.0)],
		[Vector3(28.0, 70.0, 10.0), Vector3(12.0, 1.8, 5.0)],
		[Vector3(-28.0, 80.0, 15.0), Vector3(16.0, 2.2, 6.0)],
		[Vector3(0.0, 90.0, 30.0), Vector3(20.0, 2.5, 8.0)],
		[Vector3(-8.0, 72.0, 32.0), Vector3(10.0, 1.6, 5.0)],
	]
	for i in range(spots.size()):
		var mi := MeshInstance3D.new()
		mi.name = "Cloud%d" % i
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var box := BoxMesh.new()
		box.size = spots[i][1]
		mi.mesh = box
		mi.material_override = mat
		mi.position = spots[i][0]
		root.add_child(mi)

func _add_floor(root: Node3D) -> StaticBody3D:
	var body := _add_box(root, "Floor", Vector3(0.0, -0.5, 0.0), Vector3(76.0, 1.0, 76.0), Color(0.5, 0.5, 0.5))
	var mesh := body.get_child(0) as MeshInstance3D
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _make_ground_texture()
	mat.uv1_scale = Vector3(19.0, 19.0, 1.0) # 76 m / 4 m per tile.
	mat.roughness = 0.95
	mesh.material_override = mat
	return body

## Textured material for a box (Pass 2 answer, major 1): the keep and
## the perimeter walls were flat greybox. The ground texture (tinted
## by the box's colour, so a green crate stays green) gives them a
## surface. uv1_scale comes from the box's face size (4 m per tile).
func _textured_material(color: Color, size: Vector3) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	# albedo_color is WHITE: the texture carries the colour. (The first
	# version multiplied the box colour (0.5) by the texture (0.55) and
	# the keep/walls went nearly black — the answers-game shot.)
	# The `color` param is kept for the API but not used as a tint:
	# every textured surface is the same warm stone.
	mat.albedo_color = Color.WHITE
	mat.albedo_texture = _make_ground_texture()
	mat.uv1_scale = Vector3(maxf(size.x, 1.0) / 4.0, maxf(size.y, 1.0) / 4.0, 1.0)
	mat.roughness = 0.95
	return mat

func _add_box(root: Node3D, node_name: String, pos: Vector3, size: Vector3, color: Color, textured: bool = false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	root.add_child(body)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	# Pass 2 answer (major 1): textured=true gives the box the ground
	# texture (tinted by its colour) instead of a flat colour — the
	# keep and the perimeter walls were flat greybox.
	mesh.material_override = _textured_material(color, size) if textured else _material_for(color)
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
	# A standing target silhouette: capsule body + sphere head, on the
	# ground by the wall (feet at y 0 — the body origin is the feet).
	# Round-1 fresh eyes: DUMMIES used y 0.95 (the collision-shape
	# offset copied into the position), so every dummy floated 0.95 m
	# above the ground and read as a toy stuck on the wall top.
	# Round-5 F12: the pale cream (0.8, 0.75, 0.6) read as white chess
	# pawns at a glance. Now olive drab with a red target disc on the
	# chest (facing west, toward the player) — a practice target, not
	# a pawn. Round-6 F7: dummies are in group "dummy" and a hitscan
	# hit on one shows the hitmarker + pulses the disc (see
	# player_combat._register_dummy_hit) — they take no damage and
	# give no score, but shooting one is no longer silent.
	var body := StaticBody3D.new()
	body.name = "Dummy_%d" % int(pos.z)
	body.add_to_group("dummy")
	body.position = pos
	root.add_child(body)
	var torso := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.35
	cap.height = 1.5
	torso.mesh = cap
	torso.position = Vector3(0.0, 0.75, 0.0)
	torso.material_override = _material_for(Color(0.30, 0.32, 0.18))
	body.add_child(torso)
	var head := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.22
	ball.height = 0.44
	head.mesh = ball
	head.position = Vector3(0.0, 1.75, 0.0)
	head.material_override = _material_for(Color(0.30, 0.32, 0.18))
	body.add_child(head)
	# Red target disc on the chest, facing west (-X, toward the arena).
	var disc := MeshInstance3D.new()
	var dcyl := CylinderMesh.new()
	dcyl.top_radius = 0.15
	dcyl.bottom_radius = 0.15
	dcyl.height = 0.02
	dcyl.radial_segments = 16
	disc.mesh = dcyl
	disc.rotation.z = PI / 2.0
	disc.position = Vector3(-0.36, 1.0, 0.0)
	disc.material_override = _material_for(Color(0.85, 0.15, 0.10))
	disc.name = "TargetDisc" # Round-6 F7: the hit handler pulses this node by name.
	body.add_child(disc)
	var shape := CollisionShape3D.new()
	var cap_shape := CapsuleShape3D.new()
	cap_shape.radius = 0.35
	cap_shape.height = 1.9
	shape.shape = cap_shape
	shape.position = Vector3(0.0, 0.95, 0.0)
	body.add_child(shape)
	return body

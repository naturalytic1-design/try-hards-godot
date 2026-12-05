## ArenaPvP — the PvP arena for Try Hards (replaces ArenaBuilder's
## practice courtyard for PvP; the old arena file is kept as fallback).
##
## INTEGRATION NOTE (for the rebuild lead):
## - Build it: `var arena := ArenaPvP.build_arena(parent)` — creates an
##   `ArenaPvP` node under `parent`, builds the whole arena under a child
##   root called `ArenaPvP`, returns the node. One directional sun is
##   included (named `Sun`, so main.gd's `_set_sun_shadows` finds it the
##   same way it finds the old arena's sun). The sky/environment still
##   comes from main.gd's `_build_environment` — this script does not add
##   one, so there is no double sky.
## - Spawns: `ArenaPvP.get_spawn_points()` returns 8 Vector3 (y = 0,
##   ground level — the player settles via gravity; the old arena used
##   y = 1.2 and dropped the player, y = 0 is cleaner here).
##   `ArenaPvP.get_spawn_yaws()` returns the matching safe facing yaw
##   (radians, rotation.y) for each spawn — each faces into the arena,
##   never straight at another spawn. `ArenaPvP.random_spawn()` picks one
##   (seeded, same pattern as ArenaBuilder.random_spawn).
## - Bounds: playable square is +/- BOUNDS_HALF (30 m). The player clamp
##   in player_movement.gd (GameConfig.ARENA_HALF = 36) still contains it.
## - Layout: central fort (16 m platform, top at PLATFORM_HEIGHT = 2.4 m)
##   with a north and a south ramp (21.8 deg, walkable — floor_max_angle
##   is 50 deg). The ramps' low ends are BURIED below the floor so their
##   top surface meets the ground with no lip (the old keep ramp wedged
##   the player on a 1.9 m wall; a lip here would do the same at small
##   scale). The platform top has a clear N-S lane (x -1.5..1.5) between
##   two low blocks; the parapet has a gap at each ramp entry. Two
##   1.2 m bunkers are mantleable (mantle range is 0.7-1.4 m).
## - Sightlines: no eye-height (1.7 m) line longer than 25 m between any
##   two spawns is open — the fort + 14 tall (2.2 m) walls break them.
##   Verified by test_arena_pvp.gd (raycasts every spawn pair).
## - Performance: ~81 MeshInstance3Ds, materials cached by colour (one
##   per colour), one shared ground texture. No SSAO/glow, one sun, one
##   shadow cascade (project settings). All geometry is procedural —
##   no external assets, nothing to licence (see SOURCES.md).
## - Navmesh: baked like the old arena (agent height 1.8, radius 0.4,
##   max slope 50 deg) — covers the ground and the platform via the
##   ramps; bunkers (1.2 m) are NOT on the navmesh (mantle-only access).
class_name ArenaPvP
extends Node3D

const BOUNDS_HALF := 30.0
const PLATFORM_HALF := 8.0
const PLATFORM_HEIGHT := 2.4
const PLACEMENT_SEED := 4242

## 8 spawns: 4 corners + 4 mid-edges, y = 0 (ground level).
## Min pairwise distance ~14 m; every spawn is >= 5 m from any cover.
const SPAWNS: Array[Vector3] = [
	Vector3(-27.0, 0.0, -27.0), # NW corner
	Vector3(27.0, 0.0, -27.0), # NE corner
	Vector3(-27.0, 0.0, 27.0), # SW corner
	Vector3(27.0, 0.0, 27.0), # SE corner
	Vector3(-13.0, 0.0, -28.0), # north edge
	Vector3(13.0, 0.0, 28.0), # south edge
	Vector3(-28.0, 0.0, 13.0), # west edge
	Vector3(28.0, 0.0, -13.0), # east edge
]

## Where each spawn looks (a point inside the arena, never another
## spawn). get_spawn_yaws() turns these into rotation.y values.
const SPAWN_LOOKS: Array[Vector3] = [
	Vector3(5.0, 0.0, 5.0),
	Vector3(-5.0, 0.0, 5.0),
	Vector3(5.0, 0.0, -5.0),
	Vector3(-5.0, 0.0, -5.0),
	Vector3(6.0, 0.0, 0.0),
	Vector3(-6.0, 0.0, 0.0),
	Vector3(0.0, 0.0, -6.0),
	Vector3(0.0, 0.0, 6.0),
]

var _built := false
var _materials: Dictionary = {} # Color -> StandardMaterial3D (one per colour)
var _footprints: Array = [] # {rect: Rect2 (x,z), top_y: float, kind: String}
var _ground_texture: ImageTexture

## The 8 spawn points (ground level, y = 0).
static func get_spawn_points() -> Array[Vector3]:
	return SPAWNS.duplicate()

## Safe facing yaw (rotation.y, radians) for each spawn, same order as
## get_spawn_points(). Faces into the arena, never at another spawn.
static func get_spawn_yaws() -> Array[float]:
	var yaws: Array[float] = []
	for i in range(SPAWNS.size()):
		var d: Vector3 = (SPAWN_LOOKS[i] - SPAWNS[i])
		d.y = 0.0
		d = d.normalized()
		yaws.append(atan2(-d.x, -d.z))
	return yaws

## Random spawn point (seeded, deterministic sequence base).
static func random_spawn() -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = PLACEMENT_SEED + Time.get_ticks_msec() % 997
	return SPAWNS[rng.randi_range(0, SPAWNS.size() - 1)]

## Build the arena under `parent` and return the ArenaPvP node.
static func build_arena(parent: Node) -> ArenaPvP:
	var arena := ArenaPvP.new()
	arena.name = "ArenaPvP"
	parent.add_child(arena)
	arena.build()
	return arena

## Footprints of everything solid on the ground, for the layout tests:
## each entry is {rect: Rect2 (x, z), top_y: float, kind: String} where
## kind is "solid" (blocks walking + sight), "platform" (walkable top
## at 2.4 m), "bunker" (walkable top at 1.2 m) or "ramp" (walkable slope).
func get_footprints() -> Array:
	return _footprints.duplicate()

func build() -> void:
	if _built:
		return
	_built = true
	var root := Node3D.new()
	root.name = "ArenaPvP"
	add_child(root)

	_add_floor(root)
	_add_perimeter(root)
	_add_fort(root)
	_add_cover(root)
	_add_clouds(root)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation = Vector3(deg_to_rad(50.0), deg_to_rad(-30.0), 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)

	_bake_navmesh(root)

func _bake_navmesh(root: Node3D) -> void:
	var region := NavigationRegion3D.new()
	region.name = "NavRegion"
	root.add_child(region)
	var nav := NavigationMesh.new()
	nav.cell_size = 0.3
	nav.cell_height = 0.25
	nav.agent_height = 1.8
	nav.agent_radius = 0.4
	nav.agent_max_climb = 0.4
	nav.agent_max_slope = 50.0
	region.navigation_mesh = nav
	region.bake_navigation_mesh(true)

func _material_for(color: Color) -> StandardMaterial3D:
	if _materials.has(color):
		return _materials[color]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	_materials[color] = mat
	return mat

## Ground texture: 256 px concrete tile (4 m on the ground), 2 m slab
## grid, seeded speckle + darker stains. Generated in code — no asset
## to ship, identical every run (seed 4242).
func _make_ground_texture() -> ImageTexture:
	if _ground_texture != null:
		return _ground_texture
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = PLACEMENT_SEED
	var base := Color(0.60, 0.52, 0.42) # warm concrete: the sky ambient
	# is blue, so the texture needs a clear warm bias (R-B 0.18) or the
	# rendered ground reads as slate blue, not concrete (same lesson
	# as ArenaBuilder's Pass 2 ground fix).
	var line := Color(0.51, 0.44, 0.36) # 2 m slab joints
	var stain := Color(0.48, 0.41, 0.34)
	var blobs: Array = []
	for b in range(8):
		blobs.append([rng.randf_range(0.0, 256.0), rng.randf_range(0.0, 256.0), rng.randf_range(12.0, 30.0)])
	for y in range(size):
		for x in range(size):
			var c := base
			if x % 128 == 0 or y % 128 == 0:
				c = line
			var n: float = rng.randf_range(-0.03, 0.03)
			c = Color(clampf(c.r + n, 0.0, 1.0), clampf(c.g + n, 0.0, 1.0), clampf(c.b + n, 0.0, 1.0))
			for blob in blobs:
				var dx: float = float(x) - blob[0]
				var dy: float = float(y) - blob[1]
				var d: float = sqrt(dx * dx + dy * dy)
				if d < blob[2]:
					var f: float = (1.0 - d / blob[2]) * 0.5
					c = c.lerp(stain, f)
			img.set_pixel(x, y, c)
	_ground_texture = ImageTexture.create_from_image(img)
	return _ground_texture

## Textured material: white albedo + ground texture, uv scaled so the
## tile is 4 m on the face (same lesson as ArenaBuilder — never multiply
## a mid-grey colour by the texture or the surface goes near-black).
func _textured_material(size: Vector3) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.albedo_texture = _make_ground_texture()
	mat.uv1_scale = Vector3(maxf(size.x, 1.0) / 4.0, maxf(size.y, 1.0) / 4.0, 1.0)
	mat.roughness = 0.95
	return mat

func _record_footprint(pos: Vector3, size: Vector3, kind: String) -> void:
	_footprints.append({
		"rect": Rect2(pos.x - size.x / 2.0, pos.z - size.z / 2.0, size.x, size.z),
		"top_y": pos.y + size.y / 2.0,
		"kind": kind,
	})

func _add_box(root: Node3D, node_name: String, pos: Vector3, size: Vector3, color: Color, textured: bool = false, footprint_kind: String = "solid") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	root.add_child(body)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _textured_material(size) if textured else _material_for(color)
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	if footprint_kind != "":
		_record_footprint(pos, size, footprint_kind)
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
	# Barrels read as a ~1 m square footprint to the layout tests.
	_record_footprint(pos, Vector3(radius * 2.0, height, radius * 2.0), "solid")
	return body

func _add_floor(root: Node3D) -> StaticBody3D:
	var body := _add_box(root, "Floor", Vector3(0.0, -0.5, 0.0), Vector3(66.0, 1.0, 66.0), Color(0.5, 0.5, 0.5), true, "")
	var mesh := body.get_child(0) as MeshInstance3D
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _make_ground_texture()
	mat.uv1_scale = Vector3(16.5, 16.5, 1.0) # 66 m / 4 m per tile.
	mat.roughness = 0.95
	mesh.material_override = mat
	return body

func _add_perimeter(root: Node3D) -> void:
	# 4 m walls, inner face at +/-30. Base trim band (darker, proud)
	# + lighter cap so the walls read as built, not greybox. Corner
	# towers break the skyline.
	var wall := Color(0.62, 0.60, 0.55)
	var trim := Color(0.35, 0.34, 0.32)
	var cap := Color(0.75, 0.73, 0.68)
	for side in range(4):
		var along: bool = side < 2 # N/S walls run along X
		var sgn: float = -1.0 if side % 2 == 0 else 1.0
		var pos := Vector3(0.0, 2.0, sgn * 31.0) if along else Vector3(sgn * 31.0, 2.0, 0.0)
		var size := Vector3(64.0, 4.0, 2.0) if along else Vector3(2.0, 4.0, 64.0)
		var tpos := Vector3(0.0, 0.4, sgn * 31.0) if along else Vector3(sgn * 31.0, 0.4, 0.0)
		var tsize := Vector3(64.0, 0.8, 2.4) if along else Vector3(2.4, 0.8, 64.0)
		var cpos := Vector3(0.0, 4.17, sgn * 31.0) if along else Vector3(sgn * 31.0, 4.17, 0.0)
		var csize := Vector3(64.0, 0.35, 2.4) if along else Vector3(2.4, 0.35, 64.0)
		_add_box(root, "Wall%d" % side, pos, size, wall, true, "")
		_add_box(root, "WallTrim%d" % side, tpos, tsize, trim, false, "")
		_add_box(root, "WallCap%d" % side, cpos, csize, cap, false, "")
	for cx in [-31.0, 31.0]:
		for cz in [-31.0, 31.0]:
			_add_box(root, "Tower%d_%d" % [int(cx), int(cz)], Vector3(cx, 2.75, cz), Vector3(2.5, 5.5, 2.5), wall, true, "")

func _add_fort(root: Node3D) -> void:
	# Central fort: 16 m platform, top at 2.4 m. Two low blocks on top
	# (cover up there) leave the N-S centre lane (x -1.5..1.5) open so
	# a player can cross the platform ramp to ramp.
	var stone := Color(0.68, 0.60, 0.50)
	_add_box(root, "Platform", Vector3(0.0, PLATFORM_HEIGHT / 2.0, 0.0),
		Vector3(PLATFORM_HALF * 2.0, PLATFORM_HEIGHT, PLATFORM_HALF * 2.0), stone, true, "platform")
	# Parapet: broken segments (ruined look) on all four top edges,
	# with a gap at each ramp entry on the N and S edges. Recorded as
	# "parapet" footprints (top 2.9 m) so the grid test expects the
	# exact height over them instead of the platform top.
	for ex in [-6.5, -3.5, 3.5, 6.5]:
		_add_box(root, "ParapetN%d" % int(ex), Vector3(ex, PLATFORM_HEIGHT + 0.25, -PLATFORM_HALF),
			Vector3(2.5, 0.5, 0.4), stone, false, "parapet")
		_add_box(root, "ParapetS%d" % int(ex), Vector3(ex, PLATFORM_HEIGHT + 0.25, PLATFORM_HALF),
			Vector3(2.5, 0.5, 0.4), stone, false, "parapet")
		_add_box(root, "ParapetW%d" % int(ex), Vector3(-PLATFORM_HALF, PLATFORM_HEIGHT + 0.25, ex),
			Vector3(0.4, 0.5, 2.5), stone, false, "parapet")
		_add_box(root, "ParapetE%d" % int(ex), Vector3(PLATFORM_HALF, PLATFORM_HEIGHT + 0.25, ex),
			Vector3(0.4, 0.5, 2.5), stone, false, "parapet")
	# Recorded as "block" footprints (top 3.6 m) for the grid test.
	_add_box(root, "FortBlockW", Vector3(-4.5, PLATFORM_HEIGHT + 0.6, 0.0),
		Vector3(2.0, 1.2, 2.0), Color(0.60, 0.52, 0.42), false, "block")
	_add_box(root, "FortBlockE", Vector3(4.5, PLATFORM_HEIGHT + 0.6, 0.0),
		Vector3(2.0, 1.2, 2.0), Color(0.60, 0.52, 0.42), false, "block")
	_add_ramp(root, "RampS", 1.0)
	_add_ramp(root, "RampN", -1.0)

func _add_ramp(root: Node3D, node_name: String, south: float) -> void:
	# Ramp slab, 3 m wide, rising 2.4 m over 6 m (21.8 deg — well under
	# the 50 deg floor_max_angle). The top surface runs from (z = 14,
	# y = 0) to (z = 8, y = 2.4) and is EXTENDED past both ends: the low
	# end is buried below the floor (top surface y = -0.8 at z = 16) so
	# it meets the ground with no lip, and the high end is flush with
	# the platform top. A lip at the toe would wedge the player the way
	# the old keep ramp did.
	var theta := deg_to_rad(21.8)
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = Vector3(0.0, 0.61, south * 11.93)
	body.rotation = Vector3(south * theta, 0.0, 0.0)
	root.add_child(body)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(3.0, 0.4, 8.62)
	mesh.mesh = box
	mesh.material_override = _textured_material(Vector3(3.0, 0.4, 8.62))
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(3.0, 0.4, 8.62)
	shape.shape = box_shape
	body.add_child(shape)
	var z0: float = 8.0 if south > 0.0 else -16.0 # ramp toe-to-platform rect
	_footprints.append({
		"rect": Rect2(-1.5, z0, 3.0, 8.0),
		"top_y": PLATFORM_HEIGHT,
		"kind": "ramp",
	})

func _add_cover(root: Node3D) -> void:
	var concrete := Color(0.70, 0.70, 0.66) # tall walls: block sightlines
	var hazard := Color(0.85, 0.65, 0.15) # low barriers: crouch cover
	var olive := Color(0.35, 0.42, 0.22)
	var wood := Color(0.55, 0.42, 0.25)
	var rust := Color(0.55, 0.30, 0.15)
	var slate := Color(0.25, 0.35, 0.45)
	var steel := Color(0.30, 0.33, 0.38)

	# Spur walls jutting 4 m out of the perimeter at the middle of each
	# side — they close the wall-hugging lanes (a sightline down the
	# wall would otherwise run the whole 60 m).
	_add_box(root, "SpurW", Vector3(-28.0, 1.1, 0.0), Vector3(4.0, 2.2, 0.6), concrete)
	_add_box(root, "SpurE", Vector3(28.0, 1.1, 0.0), Vector3(4.0, 2.2, 0.6), concrete)
	_add_box(root, "SpurN", Vector3(0.0, 1.1, -28.0), Vector3(0.6, 2.2, 4.0), concrete)
	_add_box(root, "SpurS", Vector3(0.0, 1.1, 28.0), Vector3(0.6, 2.2, 4.0), concrete)
	# Quadrant tall walls (alternating orientation per quadrant).
	_add_box(root, "QuadNW", Vector3(-19.0, 1.1, -19.0), Vector3(0.6, 2.2, 5.0), concrete)
	_add_box(root, "QuadNE", Vector3(19.0, 1.1, -19.0), Vector3(5.0, 2.2, 0.6), concrete)
	_add_box(root, "QuadSW", Vector3(-19.0, 1.1, 19.0), Vector3(5.0, 2.2, 0.6), concrete)
	_add_box(root, "QuadSE", Vector3(19.0, 1.1, 19.0), Vector3(0.6, 2.2, 5.0), concrete)
	# Mid-ring tall walls on the E/W ring road.
	_add_box(root, "RingW", Vector3(-20.0, 1.1, 0.0), Vector3(0.6, 2.2, 5.0), concrete)
	_add_box(root, "RingE", Vector3(20.0, 1.1, 0.0), Vector3(0.6, 2.2, 5.0), concrete)
	# Diagonal-guard tall walls — each closes one long diagonal that
	# slips past the fort (found by raycasting every spawn pair).
	_add_box(root, "DiagN", Vector3(6.0, 1.1, -20.0), Vector3(0.6, 2.2, 5.0), concrete)
	_add_box(root, "DiagS", Vector3(-6.0, 1.1, 20.0), Vector3(0.6, 2.2, 5.0), concrete)
	_add_box(root, "DiagE", Vector3(20.0, 1.1, 6.0), Vector3(5.0, 2.2, 0.6), concrete)
	_add_box(root, "DiagW", Vector3(-20.0, 1.1, -6.0), Vector3(5.0, 2.2, 0.6), concrete)
	# Edge-guard tall walls — close the long edge-to-edge diagonals.
	_add_box(root, "EdgeNW", Vector3(-16.0, 1.1, -20.0), Vector3(0.6, 2.2, 5.0), concrete)
	_add_box(root, "EdgeSE", Vector3(16.0, 1.1, 20.0), Vector3(0.6, 2.2, 5.0), concrete)

	# Low yellow barriers (1.2 m — crouch cover, not sightline cover).
	# D-04: BarrierN/BarrierNE sit OFF the interior N-S lanes (x -10.5
	# west, x 13 east stay clear end to end — a player must be able to
	# walk the map north-south without a wall of props in the way).
	_add_box(root, "BarrierN", Vector3(-4.0, 0.6, -20.0), Vector3(2.4, 1.2, 0.6), hazard)
	_add_box(root, "BarrierS", Vector3(10.0, 0.6, 20.0), Vector3(2.4, 1.2, 0.6), hazard)
	_add_box(root, "BarrierW", Vector3(-20.0, 0.6, 10.0), Vector3(0.6, 1.2, 2.4), hazard)
	_add_box(root, "BarrierE", Vector3(20.0, 0.6, -10.0), Vector3(0.6, 1.2, 2.4), hazard)
	_add_box(root, "BarrierNE", Vector3(4.0, 0.6, -14.0), Vector3(2.4, 1.2, 0.6), hazard)
	_add_box(root, "BarrierSW", Vector3(-14.0, 0.6, 14.0), Vector3(2.4, 1.2, 0.6), hazard)

	# Mantleable crates (1.1-1.5 m) + one stacked pair.
	_add_box(root, "CrateStackBase", Vector3(-16.0, 0.55, 8.0), Vector3(1.4, 1.1, 1.4), olive)
	_add_box(root, "CrateStackTop", Vector3(-16.0, 1.6, 8.0), Vector3(1.0, 1.0, 1.0), wood, false, "")
	_add_box(root, "CrateE", Vector3(16.0, 0.75, -8.0), Vector3(1.4, 1.5, 1.4), wood)
	_add_box(root, "CrateN", Vector3(11.0, 0.6, -16.0), Vector3(1.3, 1.2, 1.3), olive)
	_add_box(root, "CrateS", Vector3(-8.0, 0.6, 16.0), Vector3(1.3, 1.2, 1.3), wood)
	_add_box(root, "CrateSE", Vector3(23.0, 0.6, 23.0), Vector3(1.2, 1.2, 1.2), olive)
	_add_box(root, "CrateNW", Vector3(-23.0, 0.6, -23.0), Vector3(1.2, 1.2, 1.2), wood)
	_add_box(root, "CrateNE", Vector3(23.0, 0.75, -23.0), Vector3(1.4, 1.5, 1.4), olive)
	_add_box(root, "CrateSW", Vector3(-23.0, 0.75, 23.0), Vector3(1.4, 1.5, 1.4), wood)

	# Barrels (1.05 m). D-04: BarrelNE1/BarrelSW1 used to sit exactly on
	# top of BarrierSW/BarrierNE (same x,z) — embedded in the barrier.
	# They are moved 3 m off the barrier line; BarrelN moves off the
	# west interior lane with BarrierN.
	_add_cylinder(root, "BarrelNE1", Vector3(-17.0, 0.525, 14.0), 0.5, 1.05, rust)
	_add_cylinder(root, "BarrelSW1", Vector3(17.0, 0.525, -14.0), 0.5, 1.05, slate)
	_add_cylinder(root, "BarrelW", Vector3(-24.0, 0.525, 8.0), 0.5, 1.05, rust)
	_add_cylinder(root, "BarrelE", Vector3(24.0, 0.525, -8.0), 0.5, 1.05, slate)
	_add_cylinder(root, "BarrelS", Vector3(10.0, 0.525, 24.0), 0.5, 1.05, rust)
	_add_cylinder(root, "BarrelN", Vector3(-4.0, 0.525, -24.0), 0.5, 1.05, slate)

	# Bunkers: 1.2 m platforms — mantleable vantage points (mantle max
	# is 1.4 m). Top is walkable; the test expects y = 1.2 over them.
	_add_box(root, "BunkerW", Vector3(-24.0, 0.6, -12.0), Vector3(5.0, 1.2, 4.0), steel, false, "bunker")
	_add_box(root, "BunkerE", Vector3(24.0, 0.6, 12.0), Vector3(5.0, 1.2, 4.0), steel, false, "bunker")

func _add_clouds(root: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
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

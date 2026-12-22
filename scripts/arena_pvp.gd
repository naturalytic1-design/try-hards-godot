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
## - Performance: 34 MeshInstance3Ds + 30 MultiMeshes (77 instances;
##   headless census tools/perf_lod_census.gd, draw proxy 87 -> 64,
##   tris identical 17,521 — AAA perf 2026-12-22). Merged groups:
##   trim, cap, towers, parapets, tall walls, barriers, crates,
##   barrels, bunkers, fort blocks, road strips, clouds, and the
##   repeated GLTF props (sandbag x4, jersey x2) — one draw call
##   per group instead of one per prop. Unbatched meshes carry
##   size-based visibility ranges (GraphicsAAA: medium 70 m,
##   structure 110 m here; small solid cover is all batched, and
##   MultiMesh groups take the structure range — see
##   _queue_merged). Materials cached
##   by colour (one per colour), shared procedural textures (ground,
##   block, wood, metal, hazard, sandbag, plate — generated in code,
##   no assets to ship). No SSAO/glow, one sun, one shadow cascade
##   (project settings). Shadow casters are the big structures only (walls, towers, fort, ramps, tall cover
##   walls, bunkers — 14 casting nodes): the shadow pass costs ~2
##   draws per caster, so small props do not cast. Geometry is
##   procedural except the Kenney GLB crates/barrels (CC0, see
##   SOURCES.md).
## - Navmesh: baked like the old arena (agent height 1.8, radius 0.4,
##   max slope 50 deg) — covers the ground and the platform via the
##   ramps; bunkers (1.2 m) are NOT on the navmesh (mantle-only access).
class_name ArenaPvP
extends Node3D
const GraphicsAAA := preload("res://scripts/graphics_aaa.gd")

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
	_add_buildings(root)
	_add_checkpoint(root)
	_add_props(root)
	_add_roads(root)
	_add_clouds(root)
	_flush_merged(root)

	# Late-afternoon combat light (Stream D art pass): a warm low sun
	# for long shadows. One shadow-casting light only; there is no
	# SSAO/glow/GI on mobile.
	# NO FILL LIGHT (Stream D): a second DirectionalLight3D was tried
	# to lift shadow faces, but ProceduralSkyMaterial draws a sun
	# disc per directional light — the dim fill's disc rendered as a
	# dark smudge in the NE sky (probe_skyblob_d: hiding the fill
	# removes it, hiding the sun does not). Shadow faces are lit by
	# the sky ambient instead, as before.
	# SIGN FIX (Stream D): the Unity port used rotation.x = +50 deg,
	# but Godot lights shine along -Z — positive X pitched the sun
	# UP, so no direct sun ever reached the ground and every
	# horizontal surface was lit only by the blue zenith ambient
	# (the slate-blue ground in every BUILD 11 screenshot). Negative
	# X pitches it down: -38 deg is the sun 38 deg above the horizon.
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(-35.0), 0.0)
	sun.light_color = Color(1.0, 0.88, 0.72)
	sun.light_energy = 1.4
	sun.shadow_enabled = false # baked sun (Patrick 2026-12-20)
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

## Ground texture: 256 px concrete/dirt tile (4 m on the ground), 2 m
## slab grid with per-slab tone, seeded speckle, darker stains and
## cracks. Generated in code — no asset to ship, identical every run
## (seed 4242). Stream D: the old version was one flat tone + faint
## joints, so under the blue sky ambient the whole floor rendered as
## flat slate blue; the per-slab tones, stains and cracks give the
## ground something to read at a glance.
func _make_ground_texture() -> ImageTexture:
	if _ground_texture != null:
		return _ground_texture
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = PLACEMENT_SEED
	var base := Color(0.70, 0.58, 0.43) # warm dirt-concrete: the sky
	# the sky ambient is blue and hits horizontal surfaces hardest,
	# so a mid-tone warm base still rendered as slate blue — the
	# ground has to be light AND warm (R-B 0.28) to read as dirt
	# under it (measured on the shot-2 render, Stream D tuning).
	var line := Color(0.55, 0.46, 0.35) # 2 m slab joints, darker now
	# Per-slab tone: each 2 m slab (128 px) gets its own offset so the
	# floor reads as laid slabs, not one flat pour.
	var slab_tone: Array[float] = []
	for s in range(4):
		slab_tone.append(rng.randf_range(-0.05, 0.05))
	for y in range(size):
		for x in range(size):
			var tone: float = slab_tone[(y / 128) * 2 + (x / 128)]
			var c := Color(base.r + tone, base.g + tone, base.b + tone)
			if x % 128 == 0 or y % 128 == 0:
				c = line
			var n: float = rng.randf_range(-0.05, 0.05)
			c = Color(clampf(c.r + n, 0.0, 1.0), clampf(c.g + n, 0.0, 1.0), clampf(c.b + n, 0.0, 1.0))
			img.set_pixel(x, y, c)
	# Stains: dark blotches, drawn per-blob over their bounding box
	# (not per-pixel over the whole image — that is the slow path).
	var stain := Color(0.55, 0.47, 0.38)
	for b in range(10):
		var cx := rng.randf_range(0.0, 256.0)
		var cy := rng.randf_range(0.0, 256.0)
		var r := rng.randf_range(10.0, 28.0)
		for y in range(maxi(0, int(cy - r)), mini(size, int(cy + r) + 1)):
			for x in range(maxi(0, int(cx - r)), mini(size, int(cx + r) + 1)):
				var dx: float = float(x) - cx
				var dy: float = float(y) - cy
				var d := sqrt(dx * dx + dy * dy)
				if d < r:
					var f := (1.0 - d / r) * 0.45
					img.set_pixel(x, y, img.get_pixel(x, y).lerp(stain, f))
	# Cracks: dark random-walk polylines.
	var crack := Color(0.48, 0.40, 0.30)
	for c in range(5):
		var px := rng.randf_range(0.0, 256.0)
		var py := rng.randf_range(0.0, 256.0)
		var ang := rng.randf_range(0.0, TAU)
		for step in range(60):
			ang += rng.randf_range(-0.5, 0.5)
			px += cos(ang) * 2.0
			py += sin(ang) * 2.0
			if px < 0.0 or px >= 256.0 or py < 0.0 or py >= 256.0:
				break
			img.set_pixel(int(px), int(py), crack)
	_ground_texture = ImageTexture.create_from_image(img)
	return _ground_texture

## Deterministic 0..1 hash for per-block / per-plank tone variation
## (no RNG state to thread through the pixel loops).
func _hash01(n: int) -> float:
	var s := sin(float(n) * 12.9898) * 43758.5453
	return s - floor(s)

## --- Procedural texture library (Stream D art pass) ---
## Every base below is LIGHT-valued: StandardMaterial3D multiplies
## albedo_color (tint) by the texture, so a mid-grey texture under a
## mid-grey tint goes near-black (the old ArenaBuilder lesson). Tints
## at the call sites are chosen against these light bases. All
## textures are cached: one generation per texture per run.
var _block_texture: ImageTexture
var _wood_texture: ImageTexture
var _metal_texture: ImageTexture
var _hazard_texture: ImageTexture
var _sandbag_texture: ImageTexture
var _plate_texture: ImageTexture

## Concrete block: 256 px = 4 m tile, 8 courses of 0.5 m, blocks 1 m
## long, staggered half a block per row, per-block tone + mortar.
func _make_block_texture() -> ImageTexture:
	if _block_texture != null:
		return _block_texture
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = PLACEMENT_SEED + 11
	var mortar := Color(0.58, 0.56, 0.52)
	for y in range(size):
		var row: int = y / 32
		var off: int = 32 if row % 2 == 1 else 0
		for x in range(size):
			var bx: int = (x + off) / 64
			var jitter := _hash01(bx * 31 + row * 17) * 0.08 - 0.04
			var n: float = rng.randf_range(-0.03, 0.03)
			var tone := 0.86 + jitter + n
			var c := Color(tone, tone * 0.98, tone * 0.94)
			if y % 32 == 0 or (x + off) % 64 == 0:
				c = mortar
			img.set_pixel(x, y, c)
	# A few soft stains so long walls are not one repeating course.
	var stain := Color(0.62, 0.60, 0.56)
	for b in range(6):
		var cx := rng.randf_range(0.0, 256.0)
		var cy := rng.randf_range(0.0, 256.0)
		var r := rng.randf_range(14.0, 34.0)
		for y in range(maxi(0, int(cy - r)), mini(size, int(cy + r) + 1)):
			for x in range(maxi(0, int(cx - r)), mini(size, int(cx + r) + 1)):
				var dx: float = float(x) - cx
				var dy: float = float(y) - cy
				if sqrt(dx * dx + dy * dy) < r:
					img.set_pixel(x, y, img.get_pixel(x, y).lerp(stain, 0.3))
	_block_texture = ImageTexture.create_from_image(img)
	return _block_texture

## Wood planks: 256 px = 1.2 m tile, 4 horizontal planks, grain
## streaks + dark gaps. Tinted olive for crates, warm for wood.
func _make_wood_texture() -> ImageTexture:
	if _wood_texture != null:
		return _wood_texture
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = PLACEMENT_SEED + 22
	for y in range(size):
		var plank: int = y / 64
		var pj := _hash01(plank * 7 + 3) * 0.10 - 0.05
		for x in range(size):
			var grain := sin(float(x) * 0.15 + float(plank) * 2.0) * 0.03 + rng.randf_range(-0.03, 0.03)
			var c := Color(0.78 + pj + grain, 0.60 + pj + grain, 0.40 + pj * 0.8 + grain)
			if y % 64 == 0:
				c = Color(0.35, 0.26, 0.16) # plank gap
			img.set_pixel(x, y, c)
	# Dark grain streaks: wavy horizontal lines inside planks.
	for s in range(8):
		var y0 := rng.randi_range(4, 250)
		for x in range(size):
			var yy := y0 + int(sin(float(x) * 0.05 + float(s)) * 2.0)
			if yy < 0 or yy >= size:
				continue
			img.set_pixel(x, yy, img.get_pixel(x, yy).lerp(Color(0.30, 0.22, 0.13), 0.45))
	_wood_texture = ImageTexture.create_from_image(img)
	return _wood_texture

## Barrel metal: 128 px wraps once around the barrel — 8 vertical
## ribs, rust streaks running down, darker top/bottom bands.
func _make_metal_texture() -> ImageTexture:
	if _metal_texture != null:
		return _metal_texture
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = PLACEMENT_SEED + 33
	for y in range(size):
		for x in range(size):
			var rib := 0.0
			if x % 16 < 5:
				rib = -0.08 # rib groove
			elif x % 16 < 8:
				rib = 0.05 # rib highlight edge
			var band := 0.0
			if y < 6 or y > size - 7:
				band = -0.12
			var v := 0.82 + rib + band
			img.set_pixel(x, y, Color(v, v, v + 0.02))
	for s in range(6):
		var sx := rng.randf_range(0.0, 128.0)
		var sw := rng.randf_range(2.0, 5.0)
		var sy := rng.randf_range(0.0, 40.0)
		var sl := rng.randf_range(30.0, 90.0)
		for y in range(int(sy), mini(size, int(sy + sl))):
			for x in range(int(sx - sw), int(sx + sw) + 1):
				if x < 0 or x >= size:
					continue
				var f := 0.5 * (1.0 - float(y - int(sy)) / sl)
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(Color(0.45, 0.28, 0.14), f))
	_metal_texture = ImageTexture.create_from_image(img)
	return _metal_texture

## Hazard stripes: diagonal yellow/black, 128 px = 1 m tile.
func _make_hazard_texture() -> ImageTexture:
	if _hazard_texture != null:
		return _hazard_texture
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = PLACEMENT_SEED + 44
	for y in range(size):
		for x in range(size):
			var stripe: int = (x + y) / 16 % 2
			var n: float = rng.randf_range(-0.02, 0.02)
			if stripe == 0:
				img.set_pixel(x, y, Color(0.92 + n, 0.72 + n, 0.10 + n))
			else:
				img.set_pixel(x, y, Color(0.10 + n, 0.10 + n, 0.10 + n))
	_hazard_texture = ImageTexture.create_from_image(img)
	return _hazard_texture

## Sandbags: 256 px = 2 m tile, 4 rows of bag lumps, staggered;
## each bag is shaded light on top, dark at the edges, with a dark
## gap between bags.
func _make_sandbag_texture() -> ImageTexture:
	if _sandbag_texture != null:
		return _sandbag_texture
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = PLACEMENT_SEED + 55
	for y in range(size):
		var row: int = y / 64
		var off: int = 32 if row % 2 == 1 else 0
		for x in range(size):
			var lx: int = (x + off) % 64
			var ly: int = y % 64
			var dx := (float(lx) - 32.0) / 32.0
			var dy := (float(ly) - 32.0) / 32.0
			var d := dx * dx + dy * dy * 1.6
			var s := clampf(1.05 - d * 0.35, 0.55, 1.05)
			if d > 0.9:
				s = 0.58 # gap between bags
			var n: float = rng.randf_range(-0.03, 0.03)
			img.set_pixel(x, y, Color(0.74 * s + n, 0.66 * s + n, 0.50 * s + n))
	_sandbag_texture = ImageTexture.create_from_image(img)
	return _sandbag_texture

## Steel plate: 256 px = 2 m tile, 0.5 m panels, dark seams, rivet
## dots at the panel corners, rust stains.
func _make_plate_texture() -> ImageTexture:
	if _plate_texture != null:
		return _plate_texture
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = PLACEMENT_SEED + 66
	var corners: Array[Vector2i] = [Vector2i(8, 8), Vector2i(56, 8), Vector2i(8, 56), Vector2i(56, 56)]
	for y in range(size):
		for x in range(size):
			var n: float = rng.randf_range(-0.03, 0.03)
			var c := Color(0.72 + n, 0.72 + n, 0.74 + n) # neutral steel,
			# not blue: the old blue-grey base (0.70,0.72,0.76) under
			# the dark tint rendered the bunkers navy (shot-3 tuning).
			if x % 64 == 0 or y % 64 == 0:
				c = Color(0.42, 0.44, 0.48) # panel seam
			var rx := x % 64
			var ry := y % 64
			for corner in corners:
				var ddx := rx - corner.x
				var ddy := ry - corner.y
				if ddx * ddx + ddy * ddy < 9:
					c = Color(0.45, 0.47, 0.51) # rivet
			img.set_pixel(x, y, c)
	var stain := Color(0.55, 0.42, 0.30)
	for b in range(4):
		var cx := rng.randf_range(0.0, 256.0)
		var cy := rng.randf_range(0.0, 256.0)
		var r := rng.randf_range(10.0, 24.0)
		for y in range(maxi(0, int(cy - r)), mini(size, int(cy + r) + 1)):
			for x in range(maxi(0, int(cx - r)), mini(size, int(cx + r) + 1)):
				var dx: float = float(x) - cx
				var dy: float = float(y) - cy
				if sqrt(dx * dx + dy * dy) < r:
					img.set_pixel(x, y, img.get_pixel(x, y).lerp(stain, 0.25))
	_plate_texture = ImageTexture.create_from_image(img)
	return _plate_texture

## Textured material: light-base texture tinted by `tint`, uv scaled
## so one tile is `tile_m` metres on the face (same lesson as
## ArenaBuilder — never multiply a mid-grey colour by a mid-grey
## texture or the surface goes near-black). Metallic stays 0: in
## gl_compatibility a metallic surface with no env map renders dark.
func _textured_material(size: Vector3, tex_kind: String = "block", tint: Color = Color.WHITE, tile_m: float = 4.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	match tex_kind:
		"ground":
			mat.albedo_texture = _make_ground_texture()
		"wood":
			mat.albedo_texture = _make_wood_texture()
		"metal":
			mat.albedo_texture = _make_metal_texture()
		"hazard":
			mat.albedo_texture = _make_hazard_texture()
		"sandbag":
			mat.albedo_texture = _make_sandbag_texture()
		"plate":
			mat.albedo_texture = _make_plate_texture()
		_:
			mat.albedo_texture = _make_block_texture()
	mat.uv1_scale = Vector3(maxf(size.x, 1.0) / tile_m, maxf(size.y, 1.0) / tile_m, 1.0)
	if tex_kind == "metal" or tex_kind == "plate":
		mat.roughness = 0.6
	elif tex_kind == "hazard":
		mat.roughness = 0.8
	else:
		mat.roughness = 0.95
	return mat

func _record_footprint(pos: Vector3, size: Vector3, kind: String) -> void:
	_footprints.append({
		"rect": Rect2(pos.x - size.x / 2.0, pos.z - size.z / 2.0, size.x, size.z),
		"top_y": pos.y + size.y / 2.0,
		"kind": kind,
	})

## Merged visuals (Stream D): repeated identical boxes share one
## MultiMeshInstance3D — one draw call per group instead of one per
## box (the shadow pass costs ~2 draws per caster, so merging the 16
## tall walls also cuts 24 shadow draws). Collision bodies are
## unaffected: each merged box still gets its own StaticBody3D +
## shape + footprint; only the VISUAL moves into the shared mesh.
## The transform of every instance is the body's position, so the
## visual and its collision can never drift apart.
var _merged_groups: Dictionary = {}

## Queue one instance into a MultiMesh group. `range_end` < 0 means
## the MultiMesh default (structure range, see _flush_merged);
## 0 means infinite (clouds). MultiMesh instances spread across
## the map share one origin/AABB, so a small-prop range on the
## group would fade near instances with far ones — batching trades
## per-instance culling for one draw, which wins for box/cylinder
## props (12-256 tris) on a CPU-bound 2019 phone. Per-instance
## size ranges apply to the unbatched meshes (GLTF props, walls).
func _queue_merged(group: String, mesh: Mesh, material: Material, shadow: bool, xf: Transform3D, range_end: float = -1.0) -> void:
	if not _merged_groups.has(group):
		_merged_groups[group] = {"mesh": mesh, "material": material,
			"shadow": shadow, "transforms": [], "range_end": range_end}
	(_merged_groups[group]["transforms"] as Array).append(xf)

func _add_merged_box(root: Node3D, node_name: String, pos: Vector3, size: Vector3, material: Material, footprint_kind: String, shadow: bool, group: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	root.add_child(body)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	if footprint_kind != "":
		_record_footprint(pos, size, footprint_kind)
	var bm := BoxMesh.new()
	bm.size = size
	_queue_merged(group, bm, material, shadow, Transform3D(Basis(), pos))
	return body

## Merged barrel: same contract as _add_cylinder (body, shape,
## footprint) with the visual in a per-tint MultiMesh group.
func _add_merged_cylinder(root: Node3D, node_name: String, pos: Vector3, radius: float, height: float, tint: Color, group: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	root.add_child(body)
	var shape := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = radius
	cyl_shape.height = height
	shape.shape = cyl_shape
	body.add_child(shape)
	_record_footprint(pos, Vector3(radius * 2.0, height, radius * 2.0), "solid")
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	_queue_merged(group, cyl,
		_textured_material(Vector3(radius * 2.0, height, radius * 2.0), "metal", tint, 1.0),
		false, Transform3D(Basis(), pos))
	return body

## Visual-only merged instance (roads, clouds): no body, no footprint.
func _add_merged_visual(group: String, mesh: Mesh, material: Material, xf: Transform3D, range_end: float = -1.0) -> void:
	_queue_merged(group, mesh, material, false, xf, range_end)

func _flush_merged(root: Node3D) -> void:
	for key in _merged_groups:
		var g: Dictionary = _merged_groups[key]
		var transforms: Array = g["transforms"]
		if transforms.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g["mesh"]
		mm.instance_count = transforms.size()
		for i in range(transforms.size()):
			mm.set_instance_transform(i, transforms[i])
		var mi := MultiMeshInstance3D.new()
		mi.name = "Merged_%s" % key
		mi.multimesh = mm
		mi.material_override = g["material"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if g["shadow"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Structure range (never culls inside this map) unless the
		# group asked for infinite (clouds): see _queue_merged.
		var range_end := float(g.get("range_end", -1.0))
		mi.visibility_range_end = GraphicsAAA.VIS_STRUCTURE_END if range_end < 0.0 else range_end
		mi.visibility_range_end_margin = 12.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(mi)
	_merged_groups.clear()
	_flush_gltf_batches(root)

func _add_box(root: Node3D, node_name: String, pos: Vector3, size: Vector3, color: Color, textured: bool = false, footprint_kind: String = "solid", tex_kind: String = "block", tint: Color = Color.WHITE, tile_m: float = 4.0, shadow: bool = true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	root.add_child(body)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _textured_material(size, tex_kind, tint, tile_m) if textured else _material_for(color)
	# Shadow discipline (Stream D): only big structures cast — the
	# shadow pass costs ~2 draws per caster, and a 1 m crate's shadow
	# is not worth 2 draw calls on a 2019 phone.
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	GraphicsAAA.apply_visibility_range(mesh, size, true)
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	if footprint_kind != "":
		_record_footprint(pos, size, footprint_kind)
	return body

func _add_cylinder(root: Node3D, node_name: String, pos: Vector3, radius: float, height: float, tint: Color, shadow: bool = false) -> StaticBody3D:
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
	# Barrels wear the ribbed metal texture; `tint` is the old colour
	# (rust / slate) reinterpreted as the tint over the light base.
	mesh.material_override = _textured_material(Vector3(radius * 2.0, height, radius * 2.0), "metal", tint, 1.0)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	GraphicsAAA.apply_visibility_range(mesh, Vector3(radius * 2.0, height, radius * 2.0), true)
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
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # the ground never casts
	return body

func _add_perimeter(root: Node3D) -> void:
	# 4 m walls, inner face at +/-30. Base trim band (darker, proud)
	# + lighter cap so the walls read as built, not greybox. Corner
	# towers break the skyline. Trim, cap and towers are merged
	# visuals (one MultiMesh per size) — see _add_merged_box.
	var wall := Color(0.62, 0.60, 0.55)
	var trim_mat_x := _textured_material(Vector3(64.0, 0.8, 2.4), "block", Color(0.50, 0.49, 0.47))
	var trim_mat_z := _textured_material(Vector3(2.4, 0.8, 64.0), "block", Color(0.50, 0.49, 0.47))
	var cap_mat_x := _textured_material(Vector3(64.0, 0.35, 2.4), "block", Color(0.95, 0.93, 0.88))
	var cap_mat_z := _textured_material(Vector3(2.4, 0.35, 64.0), "block", Color(0.95, 0.93, 0.88))
	var tower_mat := _textured_material(Vector3(2.5, 5.5, 2.5), "block", Color(0.78, 0.76, 0.70))
	for side in range(4):
		var along: bool = side < 2 # N/S walls run along X
		var sgn: float = -1.0 if side % 2 == 0 else 1.0
		var pos := Vector3(0.0, 2.0, sgn * 31.0) if along else Vector3(sgn * 31.0, 2.0, 0.0)
		var size := Vector3(64.0, 4.0, 2.0) if along else Vector3(2.0, 4.0, 64.0)
		var tpos := Vector3(0.0, 0.4, sgn * 31.0) if along else Vector3(sgn * 31.0, 0.4, 0.0)
		var tsize := Vector3(64.0, 0.8, 2.4) if along else Vector3(2.4, 0.8, 64.0)
		var cpos := Vector3(0.0, 4.17, sgn * 31.0) if along else Vector3(sgn * 31.0, 4.17, 0.0)
		var csize := Vector3(64.0, 0.35, 2.4) if along else Vector3(2.4, 0.35, 64.0)
		# Shadow discipline (Stream D, KayKit rework): the sun sits in
		# the SW and shadows stretch NE, so only the S (side 1) and W
		# (side 2) walls throw shadows INTO the arena — the N and E
		# walls' shadows fall outside the map and are wasted draws
		# (~2 shadow draws per caster on a 2019 phone).
		_add_box(root, "Wall%d" % side, pos, size, wall, true, "", "block", Color(0.78, 0.76, 0.70), 4.0, side == 1 or side == 2)
		_add_merged_box(root, "WallTrim%d" % side, tpos, tsize, trim_mat_x if along else trim_mat_z, "", false, "TrimX" if along else "TrimZ")
		_add_merged_box(root, "WallCap%d" % side, cpos, csize, cap_mat_x if along else cap_mat_z, "", false, "CapX" if along else "CapZ")
	for cx in [-31.0, 31.0]:
		for cz in [-31.0, 31.0]:
			# Towers do not cast (Stream D, KayKit rework): the four
			# corner towers sit at the map edge and two of their four
			# shadows fall outside the arena entirely; the other two
			# are thin edge shadows the S/W wall shadows already
			# cover. ~3 shadow draws saved (lighting skill: cull
			# casters by relevance, not by type).
			_add_merged_box(root, "Tower%d_%d" % [int(cx), int(cz)], Vector3(cx, 2.75, cz), Vector3(2.5, 5.5, 2.5), tower_mat, "", false, "Tower")

func _add_fort(root: Node3D) -> void:
	# Central fort: 16 m platform, top at 2.4 m. Two low blocks on top
	# (cover up there) leave the N-S centre lane (x -1.5..1.5) open so
	# a player can cross the platform ramp to ramp.
	var stone := Color(0.68, 0.60, 0.50)
	_add_box(root, "Platform", Vector3(0.0, PLATFORM_HEIGHT / 2.0, 0.0),
		Vector3(PLATFORM_HALF * 2.0, PLATFORM_HEIGHT, PLATFORM_HALF * 2.0), stone, true, "platform", "block", Color(0.88, 0.80, 0.68))
	# Thin top slab (Stream D): a BoxMesh maps one UV space to every
	# face, so the platform box's own material (uv 4 x 0.6) stretches
	# the block courses into long planks across the 16 m top. The slab
	# wears the same block texture with uv (4, 4) — correct 0.5 m
	# courses on the walking surface — while the platform box below
	# keeps correct courses on its sides. Visual only, no collision
	# and no footprint: the player still walks on the platform top
	# (2.4 m) and the grid test still reads 2.4; the slab sits 5 mm
	# above it, invisible as a gap, no z-fight, no lip.
	var top_slab := MeshInstance3D.new()
	top_slab.name = "PlatformTop"
	var top_box := BoxMesh.new()
	top_box.size = Vector3(PLATFORM_HALF * 2.0, 0.02, PLATFORM_HALF * 2.0)
	top_slab.mesh = top_box
	var top_mat := StandardMaterial3D.new()
	top_mat.albedo_color = Color(0.88, 0.80, 0.68)
	top_mat.albedo_texture = _make_block_texture()
	top_mat.uv1_scale = Vector3(4.0, 4.0, 1.0)
	top_mat.roughness = 0.95
	top_slab.material_override = top_mat
	top_slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	GraphicsAAA.apply_visibility_range(top_slab, top_box.size, true)
	top_slab.position = Vector3(0.0, PLATFORM_HEIGHT + 0.005, 0.0)
	root.add_child(top_slab)
	# Parapet: broken segments (ruined look) on all four top edges,
	# with a gap at each ramp entry on the N and S edges. Recorded as
	# "parapet" footprints (top 2.9 m) so the grid test expects the
	# exact height over them instead of the platform top. Merged
	# visuals (one MultiMesh per orientation) — see _add_merged_box.
	var parapet_mat_ns := _textured_material(Vector3(2.5, 0.5, 0.4), "block", Color(0.88, 0.80, 0.68))
	var parapet_mat_we := _textured_material(Vector3(0.4, 0.5, 2.5), "block", Color(0.88, 0.80, 0.68))
	for ex in [-6.5, -3.5, 3.5, 6.5]:
		_add_merged_box(root, "ParapetN%d" % int(ex), Vector3(ex, PLATFORM_HEIGHT + 0.25, -PLATFORM_HALF),
			Vector3(2.5, 0.5, 0.4), parapet_mat_ns, "parapet", false, "ParapetNS")
		_add_merged_box(root, "ParapetS%d" % int(ex), Vector3(ex, PLATFORM_HEIGHT + 0.25, PLATFORM_HALF),
			Vector3(2.5, 0.5, 0.4), parapet_mat_ns, "parapet", false, "ParapetNS")
		_add_merged_box(root, "ParapetW%d" % int(ex), Vector3(-PLATFORM_HALF, PLATFORM_HEIGHT + 0.25, ex),
			Vector3(0.4, 0.5, 2.5), parapet_mat_we, "parapet", false, "ParapetWE")
		_add_merged_box(root, "ParapetE%d" % int(ex), Vector3(PLATFORM_HALF, PLATFORM_HEIGHT + 0.25, ex),
			Vector3(0.4, 0.5, 2.5), parapet_mat_we, "parapet", false, "ParapetWE")
	# Recorded as "block" footprints (top 3.6 m) for the grid test.
	var fort_block_mat := _textured_material(Vector3(2.0, 1.2, 2.0), "block", Color(0.85, 0.78, 0.66), 4.0)
	_add_merged_box(root, "FortBlockW", Vector3(-4.5, PLATFORM_HEIGHT + 0.6, 0.0),
		Vector3(2.0, 1.2, 2.0), fort_block_mat, "block", false, "FortBlock")
	_add_merged_box(root, "FortBlockE", Vector3(4.5, PLATFORM_HEIGHT + 0.6, 0.0),
		Vector3(2.0, 1.2, 2.0), fort_block_mat, "block", false, "FortBlock")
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
	mesh.material_override = _textured_material(Vector3(3.0, 0.4, 8.62), "block", Color(0.86, 0.82, 0.74))
	# Ramps do not cast: they are low slabs at the fort and their
	# short shadows are hidden by the platform's own shadow.
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	GraphicsAAA.apply_visibility_range(mesh, Vector3(3.0, 0.4, 8.62), true)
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
	var rust := Color(0.55, 0.30, 0.15)
	var slate := Color(0.25, 0.35, 0.45)

	# Spur walls jutting 4 m out of the perimeter at the middle of each
	# side — they close the wall-hugging lanes (a sightline down the
	# wall would otherwise run the whole 60 m).
	# Tall walls wear the block texture and DO cast shadows: their
	# long shadows are the arena's cover language. Merged visuals
	# (one MultiMesh per size) — see _add_merged_box.
	var tall_tint := Color(0.85, 0.85, 0.80)
	var tall_mat_x := _textured_material(Vector3(0.6, 2.2, 5.0), "block", tall_tint)
	var tall_mat_z := _textured_material(Vector3(5.0, 2.2, 0.6), "block", tall_tint)
	var spur_mat_x := _textured_material(Vector3(0.6, 2.2, 4.0), "block", tall_tint)
	var spur_mat_z := _textured_material(Vector3(4.0, 2.2, 0.6), "block", tall_tint)
	# SpurZ (W/E spurs) do not cast (Stream D, KayKit rework): the E
	# spur's shadow falls outside the map and the W spur's is a thin
	# edge shadow the W wall's shadow already covers. ~3 shadow
	# draws saved. SpurX (N/S spurs) still casts — the S spur's long
	# shadow runs up the golden path and is part of the read.
	_add_merged_box(root, "SpurW", Vector3(-28.0, 1.1, 0.0), Vector3(4.0, 2.2, 0.6), spur_mat_z, "solid", false, "SpurZ")
	_add_merged_box(root, "SpurE", Vector3(28.0, 1.1, 0.0), Vector3(4.0, 2.2, 0.6), spur_mat_z, "solid", false, "SpurZ")
	_add_merged_box(root, "SpurN", Vector3(0.0, 1.1, -28.0), Vector3(0.6, 2.2, 4.0), spur_mat_x, "solid", true, "SpurX")
	_add_merged_box(root, "SpurS", Vector3(0.0, 1.1, 28.0), Vector3(0.6, 2.2, 4.0), spur_mat_x, "solid", true, "SpurX")
	# The other 10 tall-wall slots are NOT walls any more (KayKit
	# rework): QuadNW/NE/SW/SE + DiagN/S/E/W are KayKit buildings
	# (see _add_buildings — 5x5 m, taller than the 2.2 m walls, so
	# they block the same sightlines and more), and RingW/RingE are
	# the shipping-container barricade / overturned bus (see
	# _add_checkpoint). Only the spurs and edge guards stay as block
	# walls: they sit on the perimeter where a building would poke
	# out of bounds.
	# Edge-guard tall walls — close the long edge-to-edge diagonals.
	_add_merged_box(root, "EdgeNW", Vector3(-16.0, 1.1, -20.0), Vector3(0.6, 2.2, 5.0), tall_mat_x, "solid", true, "TallX")
	_add_merged_box(root, "EdgeSE", Vector3(16.0, 1.1, 20.0), Vector3(0.6, 2.2, 5.0), tall_mat_x, "solid", true, "TallX")

	var barrier_mat_ns := _textured_material(Vector3(2.4, 1.2, 0.6), "hazard", Color.WHITE, 1.0)
	var barrier_mat_we := _textured_material(Vector3(0.6, 1.2, 2.4), "hazard", Color.WHITE, 1.0)
	# Low yellow barriers (1.2 m — crouch cover, not sightline cover).
	# AAA perf: 6 barrier draws -> 2 MultiMesh groups (per orientation,
	# hazard UV differs by size.x so the materials stay distinct).
	# D-04: BarrierN/BarrierNE sit OFF the interior N-S lanes (x -10.5
	# west, x 13 east stay clear end to end — a player must be able to
	# walk the map north-south without a wall of props in the way).
	# Hazard-stripe texture now, so they read as barriers, not yellow
	# boxes; they do not cast shadows (small props, draw budget).
	_add_merged_box(root, "BarrierN", Vector3(-4.0, 0.6, -20.0), Vector3(2.4, 1.2, 0.6), barrier_mat_ns, "solid", false, "BarrierNS")
	_add_merged_box(root, "BarrierS", Vector3(10.0, 0.6, 20.0), Vector3(2.4, 1.2, 0.6), barrier_mat_ns, "solid", false, "BarrierNS")
	_add_merged_box(root, "BarrierW", Vector3(-20.0, 0.6, 10.0), Vector3(0.6, 1.2, 2.4), barrier_mat_we, "solid", false, "BarrierWE")
	_add_merged_box(root, "BarrierE", Vector3(20.0, 0.6, -10.0), Vector3(0.6, 1.2, 2.4), barrier_mat_we, "solid", false, "BarrierWE")
	_add_merged_box(root, "BarrierNE", Vector3(4.0, 0.6, -14.0), Vector3(2.4, 1.2, 0.6), barrier_mat_ns, "solid", false, "BarrierNS")
	_add_merged_box(root, "BarrierSW", Vector3(-14.0, 0.6, 14.0), Vector3(2.4, 1.2, 0.6), barrier_mat_ns, "solid", false, "BarrierNS")

	# Mantleable crates (1.1-1.5 m) + one stacked pair. Wood-plank
	# texture, olive-drab or warm-wood tint; no shadow (small props).
	var olive_tint := Color(0.55, 0.62, 0.35)
	var wood_tint := Color(0.90, 0.75, 0.50)
	# AAA perf: crates batch per exact size+tint (wood UV is size-
	# dependent, so no unit-box scaling): 9 draws -> 8 groups, the
	# two 1.4x1.5 wood crates share one. Singleton groups cost the
	# same one draw as before.
	var crate_mat_olive_1411 := _textured_material(Vector3(1.4, 1.1, 1.4), "wood", olive_tint, 1.2)
	var crate_mat_wood_111 := _textured_material(Vector3(1.0, 1.0, 1.0), "wood", wood_tint, 1.2)
	var crate_mat_wood_145 := _textured_material(Vector3(1.4, 1.5, 1.4), "wood", wood_tint, 1.2)
	var crate_mat_olive_145 := _textured_material(Vector3(1.4, 1.5, 1.4), "wood", olive_tint, 1.2)
	var crate_mat_olive_1312 := _textured_material(Vector3(1.3, 1.2, 1.3), "wood", olive_tint, 1.2)
	var crate_mat_wood_1312 := _textured_material(Vector3(1.3, 1.2, 1.3), "wood", wood_tint, 1.2)
	var crate_mat_olive_1212 := _textured_material(Vector3(1.2, 1.2, 1.2), "wood", olive_tint, 1.2)
	var crate_mat_wood_1212 := _textured_material(Vector3(1.2, 1.2, 1.2), "wood", wood_tint, 1.2)
	_add_merged_box(root, "CrateStackBase", Vector3(-16.0, 0.55, 8.0), Vector3(1.4, 1.1, 1.4), crate_mat_olive_1411, "solid", false, "CrateOlive1411")
	_add_merged_box(root, "CrateStackTop", Vector3(-16.0, 1.6, 8.0), Vector3(1.0, 1.0, 1.0), crate_mat_wood_111, "", false, "CrateWood111")
	_add_merged_box(root, "CrateE", Vector3(16.0, 0.75, -8.0), Vector3(1.4, 1.5, 1.4), crate_mat_wood_145, "solid", false, "CrateWood145")
	_add_merged_box(root, "CrateN", Vector3(11.0, 0.6, -16.0), Vector3(1.3, 1.2, 1.3), crate_mat_olive_1312, "solid", false, "CrateOlive1312")
	_add_merged_box(root, "CrateS", Vector3(-8.0, 0.6, 16.0), Vector3(1.3, 1.2, 1.3), crate_mat_wood_1312, "solid", false, "CrateWood1312")
	_add_merged_box(root, "CrateSE", Vector3(23.0, 0.6, 23.0), Vector3(1.2, 1.2, 1.2), crate_mat_olive_1212, "solid", false, "CrateOlive1212")
	_add_merged_box(root, "CrateNW", Vector3(-23.0, 0.6, -23.0), Vector3(1.2, 1.2, 1.2), crate_mat_wood_1212, "solid", false, "CrateWood1212")
	_add_merged_box(root, "CrateNE", Vector3(23.0, 0.75, -23.0), Vector3(1.4, 1.5, 1.4), crate_mat_olive_145, "solid", false, "CrateOlive145")
	_add_merged_box(root, "CrateSW", Vector3(-23.0, 0.75, 23.0), Vector3(1.4, 1.5, 1.4), crate_mat_wood_145, "solid", false, "CrateWood145")

	# Barrels (1.05 m). D-04: BarrelNE1/BarrelSW1 used to sit exactly on
	# top of BarrierSW/BarrierNE (same x,z) — embedded in the barrier.
	# They are moved 3 m off the barrier line; BarrelN moves off the
	# west interior lane with BarrierN.
	_add_merged_cylinder(root, "BarrelNE1", Vector3(-17.0, 0.525, 14.0), 0.5, 1.05, rust, "BarrelRust")
	_add_merged_cylinder(root, "BarrelSW1", Vector3(17.0, 0.525, -14.0), 0.5, 1.05, slate, "BarrelSlate")
	_add_merged_cylinder(root, "BarrelW", Vector3(-24.0, 0.525, 8.0), 0.5, 1.05, rust, "BarrelRust")
	_add_merged_cylinder(root, "BarrelE", Vector3(24.0, 0.525, -8.0), 0.5, 1.05, slate, "BarrelSlate")
	_add_merged_cylinder(root, "BarrelS", Vector3(10.0, 0.525, 24.0), 0.5, 1.05, rust, "BarrelRust")
	_add_merged_cylinder(root, "BarrelN", Vector3(-4.0, 0.525, -24.0), 0.5, 1.05, slate, "BarrelSlate")

	# Bunkers: 1.2 m platforms — mantleable vantage points (mantle max
	# is 1.4 m). Top is walkable; the test expects y = 1.2 over them.
	# Riveted steel-plate texture; they DO cast (5 m slabs, the shadow
	# is the contact cue for a platform this big).
	var bunker_mat := _textured_material(Vector3(5.0, 1.2, 4.0), "plate", Color(0.78, 0.79, 0.82), 2.0)
	_add_merged_box(root, "BunkerW", Vector3(-24.0, 0.6, -12.0), Vector3(5.0, 1.2, 4.0), bunker_mat, "bunker", true, "Bunker")
	_add_merged_box(root, "BunkerE", Vector3(24.0, 0.6, 12.0), Vector3(5.0, 1.2, 4.0), bunker_mat, "bunker", true, "Bunker")

## Stream D KayKit rework: GLTF models are loaded at RUNTIME via
## GLTFDocument, not the editor import — the editor import in this
## environment never writes .import files for .gltf (headless
## --import scans but exits before the async import lands; the
## xvfb editor cannot create a Vulkan surface). GLTFDocument reads
## both KayKit .gltf (atlas texture resolves from the .gltf dir)
## and the converted Zombie .glb files. Templates are parsed ONCE
## per process (static cache) and duplicated per placement, so the
## 12+ GUT arena builds do not re-parse. The Zombie GLBs were
## converted by tools/convert_zombie_glb_d.py (extensionsRequired
## KHR_mesh_quantization stripped — Godot reads the quantized data
## fine but rejects the "required" flag). Kenney props are GONE
## (no mixing pack families in one map — the research file warns
## against it); the cover is KayKit + Zombie Quarantine Streets.
const KAYKIT_DIR := "res://assets/props/kaykit-city-builder-bits/"
const ZOMBIE_DIR := "res://assets/props/zombie-quarantine-streets/"
const POLYHAVEN_ASPHALT := "res://assets/textures/polyhaven/clean_asphalt_diff_1k.jpg"

const Z_SANDBAG := "zombie-quarantine-streets-sandbag-wall-6c08585c.glb"
const Z_JERSEY := "zombie-quarantine-streets-concrete-jersey-barrier-fe81cf2f.glb"
const Z_GATE := "zombie-quarantine-streets-checkpoint-gate-b1b5f991.glb"
const Z_BOOTH := "zombie-quarantine-streets-guard-booth-0f9d35d9.glb"
const Z_TOWER := "zombie-quarantine-streets-searchlight-tower-a4ecd9f5.glb"
const Z_CONTAINER := "zombie-quarantine-streets-shipping-container-barricade-f9f58463.glb"
const Z_BUS := "zombie-quarantine-streets-overturned-bus-shell-4aed8bc3.glb"
const Z_CAR := "zombie-quarantine-streets-burned-car-shell-609d7782.glb"

static var _gltf_templates: Dictionary = {} # path -> {scene, aabb}
static var _asphalt_tex: Texture2D = null

## Combined AABB of a parsed GLTF scene, with node transforms
## composed by hand (global_transform is stale right after
## generate_scene in a headless build). All KayKit/Zombie models sit
## on y = 0; the AABB centre is used to centre the visual on its
## collision box (several models are offset from their origin).
static func _gltf_scene_aabb(scene: Node3D) -> AABB:
	var aabb := AABB()
	var first := true
	for m in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var t := Transform3D.IDENTITY
		var n := mi as Node3D
		while n != null and n != scene:
			t = n.transform * t
			n = n.get_parent() as Node3D
		var ga: AABB = t * mi.get_aabb()
		if first:
			aabb = ga
			first = false
		else:
			aabb = aabb.merge(ga)
	return aabb

## Parse a GLTF/GLB once per process; returns {scene, aabb} or {}.
## Export-safe (2026-12-11 bug class, ArenaNeon.load_map_visual):
## exported packs ship no raw .glb/.gltf, only the imported .scn +
## .import remap — PackedScene via ResourceLoader first, raw
## GLTFDocument fallback for the source tree.
static func _gltf_template(path: String) -> Dictionary:
	if _gltf_templates.has(path):
		return _gltf_templates[path]
	var scene: Node3D = null
	if ResourceLoader.exists(path, "PackedScene"):
		var packed := ResourceLoader.load(path, "PackedScene") as PackedScene
		if packed != null:
			scene = packed.instantiate() as Node3D
		if scene == null:
			push_error("[ArenaPvP] imported PackedScene load failed, trying raw GLB: %s" % path)
	if scene == null:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(path, state) == OK:
			scene = doc.generate_scene(state) as Node3D
	if scene == null:
		push_error("[ArenaPvP] GLTF FAILED TO LOAD (both PackedScene and raw GLB): %s" % path)
		_gltf_templates[path] = {}
		return {}
	var entry := {"scene": scene, "aabb": _gltf_scene_aabb(scene)}
	_gltf_templates[path] = entry
	return entry

## Poly Haven Clean Asphalt 1K (CC0) via Image.load_from_file — no
## .import needed. Cached per process.
static func _asphalt_texture() -> Texture2D:
	if _asphalt_tex != null:
		return _asphalt_tex
	# Export-safe: packs ship the imported .ctex, not the raw .jpg.
	if ResourceLoader.exists(POLYHAVEN_ASPHALT, "Texture2D"):
		_asphalt_tex = ResourceLoader.load(POLYHAVEN_ASPHALT, "Texture2D") as Texture2D
		if _asphalt_tex != null:
			return _asphalt_tex
	var img := Image.load_from_file(POLYHAVEN_ASPHALT)
	if img == null:
		push_error("[ArenaPvP] Poly Haven asphalt missing: %s" % POLYHAVEN_ASPHALT)
		return null
	_asphalt_tex = ImageTexture.create_from_image(img)
	return _asphalt_tex

## A solid GLTF prop: StaticBody + box collision `size` (centred at
## size.y / 2) + "solid" footprint, with one GLTF instance centred
## on the body (the model's AABB centre is offset so the visual
## sits on the collision box, not on the model's raw origin).
## `rot_y` is 0/90/180/270 only — the footprint rect swaps x/z for
## 90/270 so the layout tests see the rotated shape. Shadows off
## unless `shadow` is set (only the biggest structures cast).
## Deferred GLTF visuals (AAA perf): placements of the same model
## batch into one MultiMesh per template mesh at _flush_merged
## (sandbag wall x4, jersey barrier x2: 8 draws -> 3). Single
## placements keep their own instance + size-based range. Bodies,
## collision and footprints are created immediately either way.
var _gltf_batches: Dictionary = {} # "path|shadow" -> Array[Dictionary]

func _place_gltf_single(entry: Dictionary, body: Node3D, scale_f: float, size: Vector3, shadow: bool) -> void:
	var inst := (entry["scene"] as Node3D).duplicate() as Node3D
	var aabb: AABB = entry["aabb"]
	# Centre the visual on the body: undo the model's AABB
	# offset (x/z, scaled) and sit it on the ground (y). The
	# duplicate is a child of the rotated body, so the offset is
	# given in the body's local (unrotated) space.
	inst.position = Vector3(-aabb.get_center().x * scale_f, -aabb.position.y * scale_f, -aabb.get_center().z * scale_f)
	inst.scale = Vector3.ONE * scale_f
	for g in inst.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		GraphicsAAA.apply_visibility_range(gi, size, true)
	body.add_child(inst)

func _flush_gltf_batches(root: Node3D) -> void:
	for key in _gltf_batches:
		var placements: Array = _gltf_batches[key]
		var path := String(key).get_slice("|", 0)
		var entry := _gltf_template(path)
		if entry.is_empty():
			continue
		var scene := entry["scene"] as Node3D
		var template_mis: Array = scene.find_children("*", "MeshInstance3D", true, false)
		var batchable := placements.size() > 1
		for m in template_mis:
			if (m as MeshInstance3D).mesh == null or (m as MeshInstance3D).mesh.get_surface_count() != 1:
				batchable = false
		if not batchable:
			for pl in placements:
				_place_gltf_single(entry, pl["body"], pl["scale_f"], pl["size"], pl["shadow"])
			continue
		var aabb: AABB = entry["aabb"]
		for idx in template_mis.size():
			var tmi := template_mis[idx] as MeshInstance3D
			var chain := Transform3D.IDENTITY
			var n := tmi as Node3D
			while n != null and n != scene:
				chain = n.transform * chain
				n = n.get_parent() as Node3D
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = tmi.mesh
			mm.instance_count = placements.size()
			for i in placements.size():
				var pl: Dictionary = placements[i]
				var scale_f := float(pl["scale_f"])
				var body_xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(pl["rot_y"]))), pl["pos"])
				var inst_xf := Transform3D(Basis.from_scale(Vector3.ONE * scale_f),
					Vector3(-aabb.get_center().x * scale_f, -aabb.position.y * scale_f, -aabb.get_center().z * scale_f))
				mm.set_instance_transform(i, body_xf * inst_xf * chain)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "MergedGltf_%s_%d" % [path.get_file().get_basename(), idx]
			mmi.multimesh = mm
			var mat := tmi.get_surface_override_material(0)
			if mat == null:
				mat = tmi.mesh.surface_get_material(0)
			mmi.material_override = mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if placements[0]["shadow"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = GraphicsAAA.VIS_STRUCTURE_END
			mmi.visibility_range_end_margin = 12.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			root.add_child(mmi)
	_gltf_batches.clear()

func _add_gltf_prop(root: Node3D, node_name: String, path: String, pos: Vector3, rot_y: float, scale_f: float, size: Vector3, shadow: bool = false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.rotation.y = deg_to_rad(rot_y)
	root.add_child(body)
	var entry := _gltf_template(path)
	if not entry.is_empty():
		var key := path + "|" + str(shadow)
		if not _gltf_batches.has(key):
			_gltf_batches[key] = []
		(_gltf_batches[key] as Array).append({"body": body, "pos": pos,
			"rot_y": rot_y, "scale_f": scale_f, "size": size, "shadow": shadow})
	else:
		# The model failed to load: a real textured box keeps the
		# cover (collision + footprint) instead of a hole.
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		mesh.mesh = box
		mesh.material_override = _textured_material(size, "wood", Color(0.90, 0.75, 0.50), 1.2)
		mesh.position = Vector3(0.0, size.y / 2.0, 0.0)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		GraphicsAAA.apply_visibility_range(mesh, size, true)
		body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	shape.position = Vector3(0.0, size.y / 2.0, 0.0)
	body.add_child(shape)
	var fp_size := size
	if int(rot_y) % 180 != 0:
		fp_size = Vector3(size.z, size.y, size.x)
	_record_footprint(pos, fp_size, "solid")
	return body

## A visual-only GLTF instance: no collision, no footprint (for
## flat road pieces). `top_y` is the world height of the model's
## top surface once placed.
func _add_gltf_visual(root: Node3D, node_name: String, path: String, pos: Vector3, rot_y: float, scale_f: float, top_y: float) -> void:
	var entry := _gltf_template(path)
	if entry.is_empty():
		return
	var inst := (entry["scene"] as Node3D).duplicate() as Node3D
	var aabb: AABB = entry["aabb"]
	inst.position = Vector3(pos.x - aabb.get_center().x * scale_f, top_y - aabb.end.y * scale_f, pos.z - aabb.get_center().z * scale_f)
	inst.rotation.y = deg_to_rad(rot_y)
	inst.scale = Vector3.ONE * scale_f
	for g in inst.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		GraphicsAAA.apply_visibility_range(gi, aabb.size * scale_f)
	inst.name = node_name
	root.add_child(inst)

## KayKit buildings (SOLID for BUILD 12 — Patrick 2026-12-07):
## fight around them, no interiors, no doors, no interior navmesh.
## Each building is its OWN SEPARATE StaticBody + GLTF instance
## (never merged into one baked mesh) and its placement lives in
## BUILDINGS below (name, scene, position, rotation, height) so any
## one of them can be opened up later on its own. Scale 2.5 -> 5x5 m
## footprint; native heights 1.65-3.05 m -> 4.1-7.6 m tall. They
## replace the 2.2 m tall walls at the same slots and block the same
## sightlines (and more — they are taller and wider). No shadow
## casting: 8 buildings x ~2 shadow draws would cost 16 draws and
## the fort/perimeter shadows already carry the long-shadow read.
## EASIEST SHOPS TO OPEN FIRST (near future): DiagE (building_A)
## and DiagW (building_B) — the two single-storey (4.1 m) shops,
## each standing alone with clear ground on all four sides and no
## neighbour abutting them (the quadrant buildings are hemmed in by
## the perimeter and each other; the diagonal shops sit on open
## street corners).
const BUILDING_SCALE := 2.5
const BUILDINGS: Array = [
	{"name": "QuadNW", "scene": "building_H.gltf", "pos": Vector3(-19.0, 0.0, -19.0), "rot": 0.0, "h": 7.63},
	{"name": "QuadNE", "scene": "building_G.gltf", "pos": Vector3(19.0, 0.0, -19.0), "rot": 90.0, "h": 7.44},
	{"name": "QuadSW", "scene": "building_C.gltf", "pos": Vector3(-19.0, 0.0, 19.0), "rot": 180.0, "h": 7.44},
	{"name": "QuadSE", "scene": "building_D.gltf", "pos": Vector3(19.0, 0.0, 19.0), "rot": 270.0, "h": 7.43},
	{"name": "DiagN", "scene": "building_E.gltf", "pos": Vector3(6.0, 0.0, -20.0), "rot": 90.0, "h": 5.88},
	{"name": "DiagS", "scene": "building_F.gltf", "pos": Vector3(-6.0, 0.0, 20.0), "rot": 0.0, "h": 5.88},
	{"name": "DiagE", "scene": "building_A.gltf", "pos": Vector3(20.0, 0.0, 6.0), "rot": 180.0, "h": 4.13},
	{"name": "DiagW", "scene": "building_B.gltf", "pos": Vector3(-20.0, 0.0, -6.0), "rot": 90.0, "h": 4.13},
]

func _add_buildings(root: Node3D) -> void:
	for b in BUILDINGS:
		_add_gltf_prop(root, "Building_%s" % b["name"],
			KAYKIT_DIR + b["scene"], b["pos"], b["rot"], BUILDING_SCALE,
			Vector3(5.0, b["h"], 5.0), false)

## Mid-map checkpoint (Zombie Quarantine Streets, CC0): the fort
## plaza's south approach is the checkpoint — gate + guard booth on
## the south street, the searchlight tower as the watchtower
## landmark in the NE, and the two big barricades (shipping
## container / overturned bus) on the E/W ring road where the tall
## walls stood. None of these sits on the x=0 ramp lane or the
## x=-10.5 walk lane.
func _add_checkpoint(root: Node3D) -> void:
	# Gate across the south approach, east of the ramp mouth so the
	# x=0 ramp lane stays clear; guard booth west of it.
	_add_gltf_prop(root, "CheckpointGate", ZOMBIE_DIR + Z_GATE, Vector3(5.0, 0.0, 13.0), 0.0, 1.0, Vector3(4.8, 3.8, 1.1))
	_add_gltf_prop(root, "GuardBooth", ZOMBIE_DIR + Z_BOOTH, Vector3(-5.0, 0.0, 13.0), 0.0, 1.0, Vector3(2.3, 2.9, 2.3))
	# Watchtower: the searchlight tower (5.6 m) in the NE quadrant.
	_add_gltf_prop(root, "Watchtower", ZOMBIE_DIR + Z_TOWER, Vector3(24.0, 0.0, -24.0), 0.0, 1.0, Vector3(2.0, 5.6, 2.0))
	# Big barricades on the E/W ring road (the old RingW/RingE wall
	# slots), long axis N-S like the walls they replace.
	_add_gltf_prop(root, "ContainerW", ZOMBIE_DIR + Z_CONTAINER, Vector3(-20.0, 0.0, 0.0), 90.0, 1.0, Vector3(6.11, 2.5, 2.6))
	_add_gltf_prop(root, "BusE", ZOMBIE_DIR + Z_BUS, Vector3(20.0, 0.0, 0.0), 90.0, 1.0, Vector3(7.0, 2.65, 2.81))

## Stream D cover props (Zombie Quarantine Streets): sandbag walls
## and jersey barriers replace the procedural ones at the same spots
## (real geometry, same footprints), plus street wreckage. Every
## prop records a "solid" footprint, sits >= 1.5 m from any spawn,
## and stays out of the x=-10.5 walk lane and the x=0 ramp lane.
## All shadowless (draw budget).
func _add_props(root: Node3D) -> void:
	# Sandbag walls on the four ring approaches (long axis along the
	# ring: W/E rotated 90 deg).
	_add_gltf_prop(root, "SandbagW", ZOMBIE_DIR + Z_SANDBAG, Vector3(-24.0, 0.0, 4.0), 90.0, 1.0, Vector3(2.98, 0.75, 0.45))
	_add_gltf_prop(root, "SandbagE", ZOMBIE_DIR + Z_SANDBAG, Vector3(24.0, 0.0, -4.0), 90.0, 1.0, Vector3(2.98, 0.75, 0.45))
	_add_gltf_prop(root, "SandbagN", ZOMBIE_DIR + Z_SANDBAG, Vector3(8.0, 0.0, -24.0), 0.0, 1.0, Vector3(2.98, 0.75, 0.45))
	_add_gltf_prop(root, "SandbagS", ZOMBIE_DIR + Z_SANDBAG, Vector3(-8.0, 0.0, 24.0), 0.0, 1.0, Vector3(2.98, 0.75, 0.45))
	# Jersey barriers flanking the south ramp mouth (checkpoint read).
	_add_gltf_prop(root, "JerseyS_W", ZOMBIE_DIR + Z_JERSEY, Vector3(-3.2, 0.0, 17.5), 90.0, 1.0, Vector3(3.0, 1.05, 0.9))
	_add_gltf_prop(root, "JerseyS_E", ZOMBIE_DIR + Z_JERSEY, Vector3(3.2, 0.0, 17.5), 90.0, 1.0, Vector3(3.0, 1.05, 0.9))
	# Street wreckage: burned car shell on the SE interior. At x=10
	# (not 11) so the x=13 east interior rotation lane stays clear
	# end to end — the golden path from the south-east spawn to the
	# checkpoint must not graze a prop (level-design: the golden
	# path is the route most players take, and it must read clear).
	_add_gltf_prop(root, "BurnedCar", ZOMBIE_DIR + Z_CAR, Vector3(10.0, 0.0, 14.0), 90.0, 1.0, Vector3(2.05, 1.75, 4.0))

## Streets (Poly Haven Clean Asphalt 1K + KayKit road pieces):
## four asphalt strips form the street ring around the fort plaza
## (N-S at x = +/-14, E-W at z = +/-14), with KayKit 4-way
## crossings at the NW / SE intersections. Visual only — no
## collision, no footprint (they are flat ground markings; the grid
## test reads their tops at 0.02-0.04 m, inside its 0.05 m
## tolerance). Strips sit 1 cm apart in height where they cross so
## they never z-fight.
func _add_roads(root: Node3D) -> void:
	var tex := _asphalt_texture()
	if tex == null:
		return
	# BoxMesh top face: U along X, V along Z. N-S strips are long in
	# Z (V repeats 56/2.1), E-W strips long in X (U repeats 56/2.1).
	var mat_ns := StandardMaterial3D.new()
	mat_ns.albedo_texture = tex
	mat_ns.uv1_scale = Vector3(4.0 / 2.1, 56.0 / 2.1, 1.0)
	mat_ns.roughness = 0.95
	var mat_ew := StandardMaterial3D.new()
	mat_ew.albedo_texture = tex
	mat_ew.uv1_scale = Vector3(56.0 / 2.1, 4.0 / 2.1, 1.0)
	mat_ew.roughness = 0.95
	# N-S strips top at 0.03, E-W at 0.02 (1 cm apart at crossings).
	_add_road_strip(root, "StreetW", Vector3(-14.0, 0.02, 0.0), Vector3(4.0, 0.02, 56.0), mat_ns)
	_add_road_strip(root, "StreetE", Vector3(14.0, 0.02, 0.0), Vector3(4.0, 0.02, 56.0), mat_ns)
	_add_road_strip(root, "StreetN", Vector3(0.0, 0.01, -14.0), Vector3(56.0, 0.02, 4.0), mat_ew)
	_add_road_strip(root, "StreetS", Vector3(0.0, 0.01, 14.0), Vector3(56.0, 0.02, 4.0), mat_ew)
	# KayKit 4-way crossing at the SE intersection, top 0.04. (The
	# NW crossing was cut for the draw budget — the asphalt strips
	# already read as streets there.)
	_add_gltf_visual(root, "CrossingSE", KAYKIT_DIR + "road_straight_crossing.gltf", Vector3(14.0, 0.0, 14.0), 0.0, 2.0, 0.04)

## A visual-only asphalt strip (thin box, no collision, no
## footprint). `pos` is the box centre; the top sits at
## pos.y + size.y / 2.
func _add_road_strip(_root: Node3D, node_name: String, pos: Vector3, size: Vector3, mat: Material) -> void:
	# AAA perf: 4 road strips -> 2 MultiMesh groups (N-S / E-W share
	# size+material). Visual only, as before: no body, no footprint.
	var box := BoxMesh.new()
	box.size = size
	_add_merged_visual("StreetNS" if size.z > size.x else "StreetEW",
		box, mat, Transform3D(Basis(), pos))

func _add_clouds(_root: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	# Unshaded (Stream D): a lit cloud's underside faces down, so it
	# sampled the dark ground colours of the sky and rendered as a
	# black smudge in the sky (shot-2 tuning). Clouds are bright
	# puffs, not lit geometry.
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var spots: Array = [
		[Vector3(-20.0, 75.0, -30.0), Vector3(14.0, 2.0, 6.0)],
		[Vector3(15.0, 85.0, -25.0), Vector3(18.0, 2.5, 7.0)],
		[Vector3(28.0, 70.0, 10.0), Vector3(12.0, 1.8, 5.0)],
		[Vector3(-28.0, 80.0, 15.0), Vector3(16.0, 2.2, 6.0)],
		[Vector3(0.0, 90.0, 30.0), Vector3(20.0, 2.5, 8.0)],
		[Vector3(-8.0, 72.0, 32.0), Vector3(10.0, 1.6, 5.0)],
	]
	# AAA perf: 6 cloud draws -> 1 MultiMesh (unit box, per-instance
	# scale). Range infinite: clouds sit 70-90 m up, a structure
	# range would fade them from the far corner.
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	for i in range(spots.size()):
		var s: Vector3 = spots[i][1]
		_add_merged_visual("Cloud", unit, mat,
			Transform3D(Basis.from_scale(s), spots[i][0]), 0.0)

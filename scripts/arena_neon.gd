## ArenaNeon — the PvP arena for Try Hards, built from Patrick's neon
## map GLB (replaces ArenaPvP's procedural KayKit/Kenney/Zombie arena
## as the played map; the old arena file is kept as fallback/reference
## and is NOT deleted).
##
## SOURCE: res://assets/maps/fps_map_pvp_pve_game_neon.glb
## (Patrick upload 2026-12-09, 1,263,132 B, 50 meshes, 22,322 tris).
## LICENCE: "FPS MAP PVP, PVE GAME NEON" (https://skfb.ly/pAKqt) by
## neosearch, CC-BY 4.0 — confirmed by Patrick 2026-12-09, cleared
## for use with attribution; see CREDITS.md / SOURCES.md.
##
## INTEGRATION NOTE (mirrors ArenaPvP's interface so main.gd changes
## by two lines):
## - Build it: `var arena := ArenaNeon.build_arena(parent)` — creates
##   an `ArenaNeon` node under `parent`, builds the whole arena under
##   a child root called `ArenaNeon`, returns the node. One directional
##   sun is included (named `Sun`, so main.gd's `_set_sun_shadows`
##   finds it the same way it finds the old arena's sun). The
##   sky/environment still comes from main.gd's `_build_environment`.
## - Spawns: `ArenaNeon.get_spawn_points()` returns 8 Vector3 (y = 0,
##   ground level). `ArenaNeon.get_spawn_yaws()` returns the matching
##   safe facing yaw (radians, rotation.y) — every spawn faces the
##   arena centre. `ArenaNeon.random_spawn()` picks one (seeded, same
##   pattern as ArenaPvP.random_spawn).
## - Bounds: playable rectangle X +/-23 m, Z +/-11 m (the GLB's ground
##   slab is 46 x 22 m). Four invisible perimeter walls at the slab
##   edges contain players and bots — GameConfig.ARENA_HALF (36) is
##   deliberately NOT changed, so the player/bot clamps and their
##   tests keep working; the walls stop movement before the clamp
##   ever engages.
## - Layout (measured from the GLB with Blender, probe in
##   out/neon-map/): 14 big cover blocks (2.0 m tall, tops at y = 2.0)
##   + 10 small ~1 m neon cubes, all with box collision from their
##   measured AABBs. Two of the big blocks are floating caps (bases at
##   y = 2.12 / 2.40, tops at 4.12 / 4.40) — they keep collision at
##   their real positions (players walk under them; bullets hit them).
##   The ground slab's walkable top is at y = 0. The whole GLB is
##   lifted +2.2 m on import (its floor sits at Blender z = -2.2).
## - Materials: the GLB's own two materials — glossy neon blue
##   (metallic 0.367, roughness 0.057) and red emissive strips
##   (emissive red, strength 10.0). No image textures.
## - Navmesh: PRE-BAKED (resources/neon_navmesh.tres, agent height
##   1.8, radius 0.4, max slope 50 deg, static colliders only) and
##   loaded at build — zero startup bake. The old runtime
##   bake_navigation_mesh(true) parsed the region's own children
##   (none), so the shipped navmesh was empty (0 polygons) and bots
##   always direct-steered; a correct startup bake measured ~9-17 ms
##   on desktop, several times that on phone. Regenerate after any
##   BLOCKS/perimeter/floor change: tools/regen_neon_navmesh.gd.
##   Covers the ground (and block tops as islands); no ramps.
## - Performance: 22,322 tris for the whole map (vs the 250,000
##   on-screen budget) + ~25 collision boxes + 4 perimeter walls.
##   50 draw calls (25 glossy blocks/cubes + 25 emissive strips,
##   measured) x shadow cascades is the real cost, not tris: the
##   emissive strips (6,000 tris, insets on the blocks) do not cast
##   shadows — _add_map_visual turns their casting off, saving 25
##   shadow draws per cascade; glossy cover keeps casting (its
##   shadow is gameplay-readable). Two materials total, no
##   textures; the glossy blue is metallic 0.367 / roughness 0.057
##   (specular highlight cost on mobile, kept for the neon look —
##   Low disables sun shadows entirely via the graphics profile).
class_name ArenaNeon
extends Node3D
const GraphicsAAA := preload("res://scripts/graphics_aaa.gd")

const MAP_PATH := "res://assets/maps/fps_map_pvp_pve_game_neon.glb"
## Blender floor (z = -2.2) lifts to Godot y = 0.
const FLOOR_LIFT := 2.2
const BOUNDS_HALF_X := 23.0
const BOUNDS_HALF_Z := 11.0
const PLACEMENT_SEED := 4242

## 8 spawns: 4 corners + 4 mid-edges, y = 0 (ground level).
## Measured with a solver against the cover footprints: min pairwise
## distance 12.0 m, min clearance to any cover 3.29 m.
const SPAWNS: Array[Vector3] = [
	Vector3(-21.0, 0.0, -9.5), # NW corner
	Vector3(21.0, 0.0, -9.5), # NE corner
	Vector3(-21.0, 0.0, 9.5), # SW corner
	Vector3(21.0, 0.0, 9.5), # SE corner
	Vector3(-6.0, 0.0, 10.0), # south edge
	Vector3(4.5, 0.0, -10.0), # north edge
	Vector3(6.0, 0.0, 10.0), # south edge
	Vector3(-9.0, 0.0, -10.0), # north edge
]

## Every spawn looks at the arena centre.
const SPAWN_LOOKS: Array[Vector3] = [
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 0.0),
]

## Cover blocks, measured from the GLB (Blender coords: centre + size).
## Godot centre = (bx, bz + FLOOR_LIFT, -by); Godot size = (sx, sz, sy);
## Godot rotation.y = the block's Blender Z rotation (same angle — the
## glTF basis change maps Blender Z-rotation to Godot Y-rotation).
## The sizes below are the blocks' TRUE sizes from a PCA oriented
## bounding box — NOT the axis-aligned AABBs: 4 blocks are rotated
## ~43-46 deg, so their AABBs (up to 6.4 x 6.2 m) are far bigger than
## the blocks themselves (6.72 x 2.06 m). All 14 big blocks are the
## same 6.72 x 2.06 x 2.00 m bar; the 10 small cubes are all
## 0.92 x 0.92 x 0.92 m.
## "kind" is "solid" (ground-level, blocks walking + sight) or
## "overhead" (floating cap — players walk under it, bullets hit it).
const BLOCKS: Array = [
	{"name": "BlockE_NE", "c": Vector3(18.15, 2.46, -1.20), "s": Vector3(6.72, 2.06, 2.00), "kind": "solid"},
	{"name": "BlockE_SE", "c": Vector3(18.15, -2.69, -1.20), "s": Vector3(6.72, 2.06, 2.00), "kind": "solid"},
	{"name": "BlockC_E", "c": Vector3(5.93, -2.69, -1.20), "s": Vector3(6.72, 2.06, 2.00), "kind": "solid"},
	{"name": "BlockC_SE", "c": Vector3(5.93, -5.09, -1.20), "s": Vector3(6.72, 2.06, 2.00), "kind": "solid"},
	{"name": "BlockW_N", "c": Vector3(-7.86, 5.68, -1.20), "s": Vector3(6.72, 2.06, 2.00), "kind": "solid"},
	{"name": "BlockW_C", "c": Vector3(-7.86, 3.27, -1.20), "s": Vector3(6.72, 2.06, 2.00), "kind": "solid"},
	{"name": "BlockW_NW", "c": Vector3(-17.54, 2.46, -1.20), "s": Vector3(6.72, 2.06, 2.00), "kind": "solid"},
	{"name": "BlockW_SW", "c": Vector3(-17.54, -2.69, -1.20), "s": Vector3(6.72, 2.06, 2.00), "kind": "solid"},
	{"name": "BlockC_SquareE", "c": Vector3(5.93, 1.70, -1.20), "s": Vector3(6.72, 2.06, 2.00), "rot": -43.0, "kind": "solid"},
	{"name": "BlockC_SquareW", "c": Vector3(-6.75, -1.29, -1.20), "s": Vector3(6.72, 2.06, 2.00), "rot": -43.0, "kind": "solid"},
	{"name": "BlockC_N", "c": Vector3(-0.34, 5.68, -1.20), "s": Vector3(2.06, 6.72, 2.00), "kind": "solid"},
	{"name": "BlockC_S", "c": Vector3(-0.34, -6.08, -1.20), "s": Vector3(2.06, 6.72, 2.00), "kind": "solid"},
	{"name": "BlockC_CapSE", "c": Vector3(5.93, -5.09, 0.92), "s": Vector3(6.72, 2.06, 2.00), "rot": -46.2, "kind": "overhead"},
	{"name": "BlockW_Cap", "c": Vector3(-6.89, 3.85, 1.20), "s": Vector3(6.72, 2.06, 2.00), "rot": -40.5, "kind": "overhead"},
	{"name": "CubeW_N", "c": Vector3(-13.18, -1.37, -1.52), "s": Vector3(0.92, 0.92, 0.92), "kind": "solid"},
	{"name": "CubeW_S", "c": Vector3(-13.18, 1.75, -1.52), "s": Vector3(0.92, 0.92, 0.92), "kind": "solid"},
	{"name": "CubeE_N", "c": Vector3(14.21, -1.37, -1.52), "s": Vector3(0.92, 0.92, 0.92), "kind": "solid"},
	{"name": "CubeE_S", "c": Vector3(14.21, 1.75, -1.52), "s": Vector3(0.92, 0.92, 0.92), "kind": "solid"},
	{"name": "CubeC_W", "c": Vector3(-2.10, -0.32, -1.52), "s": Vector3(0.92, 0.92, 0.92), "kind": "solid"},
	{"name": "CubeC_E", "c": Vector3(0.85, 0.70, -1.52), "s": Vector3(0.92, 0.92, 0.92), "kind": "solid"},
	{"name": "CubeW_SE", "c": Vector3(-10.61, -6.09, -1.52), "s": Vector3(0.92, 0.92, 0.92), "kind": "solid"},
	{"name": "CubeW_S2", "c": Vector3(-7.66, -5.08, -1.52), "s": Vector3(0.92, 0.92, 0.92), "kind": "solid"},
	{"name": "CubeE_NE", "c": Vector3(8.16, 6.79, -1.52), "s": Vector3(0.92, 0.92, 0.92), "kind": "solid"},
	{"name": "CubeE_E", "c": Vector3(10.31, 4.53, -1.52), "s": Vector3(0.92, 0.92, 0.92), "kind": "solid"},
]

var _built := false
var _footprints: Array = [] # {rect: Rect2 (x,z), top_y: float, kind: String}

## The 8 spawn points (ground level, y = 0).
static func get_spawn_points() -> Array[Vector3]:
	return SPAWNS.duplicate()

## Safe facing yaw (rotation.y, radians) for each spawn, same order as
## get_spawn_points(). Every spawn faces the arena centre.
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

## Build the arena under `parent` and return the ArenaNeon node.
static func build_arena(parent: Node) -> ArenaNeon:
	var arena := ArenaNeon.new()
	arena.name = "ArenaNeon"
	parent.add_child(arena)
	arena.build()
	return arena

## Footprints of everything solid on the ground, for the layout tests:
## each entry is {rect: Rect2 (x, z), top_y: float, kind: String} where
## kind is "solid" (blocks walking + sight) or "overhead" (floating
## cap — walkable ground underneath, bullets hit it).
func get_footprints() -> Array:
	return _footprints.duplicate()

## Blender (x, y, z) -> Godot (x, z + lift, -y).
static func _blender_to_godot(c: Vector3) -> Vector3:
	return Vector3(c.x, c.z + FLOOR_LIFT, -c.y)

static func _blender_size_to_godot(s: Vector3) -> Vector3:
	return Vector3(s.x, s.z, s.y)

func build() -> void:
	if _built:
		return
	_built = true
	var root := Node3D.new()
	root.name = "ArenaNeon"
	add_child(root)

	_add_map_visual(root)
	_add_ground(root)
	_add_cover(root)
	_add_perimeter(root)
	_add_ladder(root)

	# One shadow-casting sun, ACES-tuned (GraphicsAAA); static-GI
	# substitutes (reflection probe, baked-AO contact shadows,
	# occluders) — no dynamic GI exists in Compatibility.
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation = Vector3(deg_to_rad(-42.0), deg_to_rad(-35.0), 0.0)
	sun.shadow_enabled = true
	GraphicsAAA.apply_sun(sun)
	root.add_child(sun)
	GraphicsAAA.add_static_gi(root, BLOCKS)

	_bake_navmesh(root)

## Pre-baked navmesh (see header). Loaded, never baked at startup:
## the map is static, so the bake belongs in the repo, not in the
## player's first frame. Shared resource — read-only at runtime.
const NAVMESH_PATH := "res://resources/neon_navmesh.tres"

func _bake_navmesh(root: Node3D) -> void:
	var region := NavigationRegion3D.new()
	region.name = "NavRegion"
	root.add_child(region)
	var nav := ResourceLoader.load(NAVMESH_PATH, "NavigationMesh") as NavigationMesh
	if nav == null or nav.get_polygon_count() == 0:
		# Missing/corrupt pre-bake must be loud, never a silent
		# empty navmesh again: fall back to a one-off synchronous
		# bake from the static colliders (the ~10-20 ms desktop
		# hitch this path exists to avoid, paid only when broken).
		push_error("[ArenaNeon] pre-baked navmesh missing/empty at %s — baking from colliders" % NAVMESH_PATH)
		nav = NavigationMesh.new()
		nav.cell_size = 0.3
		nav.cell_height = 0.25
		nav.agent_height = 1.8
		nav.agent_radius = 0.4
		nav.agent_max_climb = 0.4
		nav.agent_max_slope = 50.0
		nav.geometry_parsed_geometry_type = \
			NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
		var src := NavigationMeshSourceGeometryData3D.new()
		NavigationServer3D.parse_source_geometry_data(nav, src, root)
		NavigationServer3D.bake_from_source_geometry_data(nav, src)
	region.navigation_mesh = nav

## Load the map visual. TWO paths, because the file on disk differs
## between the source tree and an exported pack (this was the
## 2026-12-11 "neon map did not appear" bug on Patrick's phone):
## - EXPORTED (Android APK): the raw .glb is NOT in the pack. Godot
##   imports it to .godot/imported/*.scn and ships only that plus a
##   .glb.import remap stub, so GLTFDocument.append_from_file()
##   fails (err 7, "Can't open file") and the old code returned with
##   no visual — invisible floor/cover under a sky. The imported
##   PackedScene loads fine via ResourceLoader (verified against
##   the shipped APK's extracted assets: 50 meshes, 22,322 tris,
##   identity root — identical to the GLTFDocument result).
## - SOURCE TREE (headless/editor here): no .import file exists for
##   the .glb (headless import never writes one in this
##   environment), so ResourceLoader.exists() is false and the raw
##   file is parsed with GLTFDocument instead.
## PackedScene first, raw GLB fallback. If BOTH fail, push_error
## loudly and return null — collision/navmesh still build so the
## match runs, but there is deliberately NO placeholder map faking
## the visual; a missing map must be obvious in the log.
static func load_map_visual() -> Node3D:
	if ResourceLoader.exists(MAP_PATH, "PackedScene"):
		var packed := ResourceLoader.load(MAP_PATH, "PackedScene") as PackedScene
		if packed != null:
			var scene := packed.instantiate() as Node3D
			if scene != null:
				print("[ArenaNeon] MapVisual loaded via imported PackedScene: %s" % MAP_PATH)
				return scene
		push_error("[ArenaNeon] imported PackedScene load failed, trying raw GLB: %s" % MAP_PATH)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(MAP_PATH, state) == OK:
		var scene := doc.generate_scene(state) as Node3D
		if scene != null:
			print("[ArenaNeon] MapVisual loaded via raw GLB (GLTFDocument): %s" % MAP_PATH)
			return scene
	push_error("[ArenaNeon] MAP VISUAL FAILED TO LOAD (both PackedScene and raw GLB): %s" % MAP_PATH)
	return null

func _add_map_visual(root: Node3D) -> void:
	var scene := load_map_visual()
	if scene == null:
		return
	scene.name = "MapVisual"
	scene.position = Vector3(0.0, FLOOR_LIFT, 0.0)
	GraphicsAAA.apply_arena_materials(scene)
	# Emissive strips never cast (see header): inset glow
	# geometry paying every shadow cascade for an invisible shadow.
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for surf in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(surf) as StandardMaterial3D
			if mat != null and mat.emission_enabled:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				break
	root.add_child(scene)

func _record_footprint(pos: Vector3, size: Vector3, kind: String, rot_deg: float = 0.0) -> void:
	# rect is the axis-aligned bounding rect of the (possibly rotated)
	# box — conservative for tests that only read rects. The true
	# shape is the rotated box: centre (pos.x, pos.z), half-extents
	# (size.x / 2, size.z / 2), rotation rot_deg about Y.
	var r := deg_to_rad(rot_deg)
	var hx := size.x / 2.0
	var hz := size.z / 2.0
	var ex := absf(hx * cos(r)) + absf(hz * sin(r))
	var ez := absf(hx * sin(r)) + absf(hz * cos(r))
	_footprints.append({
		"rect": Rect2(pos.x - ex, pos.z - ez, ex * 2.0, ez * 2.0),
		"top_y": pos.y + size.y / 2.0,
		"kind": kind,
		"rot_deg": rot_deg,
		"half": Vector2(hx, hz),
	})

func _add_box(root: Node3D, node_name: String, pos: Vector3, size: Vector3, footprint_kind: String, rot_deg: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.rotation.y = deg_to_rad(rot_deg)
	root.add_child(body)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	if footprint_kind != "":
		_record_footprint(pos, size, footprint_kind, rot_deg)
	return body

## Ground slab: walkable top at y = 0, 0.82 m thick (Blender slab
## z -3.02..-2.20), 46.02 x 22.16 m.
func _add_ground(root: Node3D) -> void:
	_add_box(root, "Floor", Vector3(0.0, -0.41, 0.0), Vector3(46.02, 0.82, 22.16), "")

## Cover collision from the measured block table. The visual meshes
## already carry the neon look; these bodies are collision only.
func _add_cover(root: Node3D) -> void:
	for b in BLOCKS:
		var pos := _blender_to_godot(b["c"])
		var size := _blender_size_to_godot(b["s"])
		var rot: float = b.get("rot", 0.0)
		_add_box(root, b["name"], pos, size, b["kind"], rot)

## ENGINE-SPEC Step 1: one real ladder onto the centre-north cover
## block (BlockC_N: Godot centre (-0.34, 1.0, -5.68), size
## 2.06 x 2.0 x 6.72, top y=2.0, south face z=-2.32). The 2.0 m
## top is above the 1.4 m mantle limit, so the ladder is the way
## up. Volume + original box rails/rungs (no external asset);
## push toward the block to grab, climb with the stick, step off
## at the top. Bots do not use it yet (navmesh has no ladder link;
## Step 5). No ladder-loop clip exists in the repo, so the rig
## shows the standing pose while climbing (Step 2 gap, reported).
func _add_ladder(root: Node3D) -> void:
	var ladder := LadderVolume.create(
		Vector3(-0.34, 1.1, -1.95), Vector3(1.0, 2.2, 0.8),
		Vector3(0.0, 0.0, -1.0))
	ladder.name = "LadderCentreNorth"
	root.add_child(ladder)
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.08, 0.09, 0.12)
	rail_mat.metallic = 0.6
	rail_mat.roughness = 0.4
	var rung_mat := StandardMaterial3D.new()
	rung_mat.albedo_color = Color(0.1, 0.35, 0.45)
	rung_mat.emission_enabled = true
	rung_mat.emission = Color(0.0, 0.7, 0.9)
	rung_mat.emission_energy_multiplier = 1.2
	# Rails: two verticals against the block's south face.
	for dx in [-0.3, 0.3]:
		var rail := MeshInstance3D.new()
		var rail_mesh := BoxMesh.new()
		rail_mesh.size = Vector3(0.06, 2.2, 0.06)
		rail_mesh.material = rail_mat
		rail.mesh = rail_mesh
		rail.position = Vector3(-0.34 + dx, 1.1, -2.2)
		root.add_child(rail)
	# Rungs every 0.35 m.
	var rung_y := 0.25
	while rung_y < 2.1:
		var rung := MeshInstance3D.new()
		var rung_mesh := BoxMesh.new()
		rung_mesh.size = Vector3(0.66, 0.05, 0.05)
		rung_mesh.material = rung_mat
		rung.mesh = rung_mesh
		rung.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rung.position = Vector3(-0.34, rung_y, -2.2)
		root.add_child(rung)
		rung_y += 0.35

## Invisible perimeter walls at the slab edges (3 m tall, 0.5 m
## thick) — the map has no built perimeter wall, and without these a
## player could walk off the 46 x 22 m slab into the void. They sit
## exactly on the slab edge so the playable area is the whole slab.
func _add_perimeter(root: Node3D) -> void:
	var h := 3.0
	var t := 0.5
	_add_box(root, "WallN", Vector3(0.0, h / 2.0, -BOUNDS_HALF_Z - t / 2.0), Vector3(BOUNDS_HALF_X * 2.0 + t * 2.0, h, t), "")
	_add_box(root, "WallS", Vector3(0.0, h / 2.0, BOUNDS_HALF_Z + t / 2.0), Vector3(BOUNDS_HALF_X * 2.0 + t * 2.0, h, t), "")
	_add_box(root, "WallW", Vector3(-BOUNDS_HALF_X - t / 2.0, h / 2.0, 0.0), Vector3(t, h, BOUNDS_HALF_Z * 2.0), "")
	_add_box(root, "WallE", Vector3(BOUNDS_HALF_X + t / 2.0, h / 2.0, 0.0), Vector3(t, h, BOUNDS_HALF_Z * 2.0), "")

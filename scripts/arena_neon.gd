## ArenaNeon — the played PvP map: a sunlit container yard in the
## Shipment layout family (Patrick 2026-12-17: replace the neon slab,
## "more routes parts and containers so the map wouldn't be too tight
## for like 10 players, be creative with the layout", realistic yet
## very light). Class name/interface kept (main/minimap/bots/tests
## call ArenaNeon.*) so the map swap is contained in this file.
##
## Layout (56 x 36 m, bounds X +/-28, Z +/-18) — designed PvP
## pattern, readable from the top view / minimap (Patrick
## 2026-12-17: "designed with intent for PvP players", not random
## containers). 180-degree rotational symmetry: neither base has
## an advantage the other does not.
## - TWO SPAWN BASES: west (SPAWNS 0-4) and east (5-9), five
##   spawns each behind tall screen containers. Three exits per
##   base — north flank, centre, south flank — so a camper cannot
##   watch one door, and no spawn sees another spawn (tested).
## - THREE LANES west-east: north flank (z ~ -14), centre lane
##   (z = 0, through the open container tunnel), south flank
##   (z ~ +14). Divider container bands at z = +/-7 separate them.
## - THREE CONNECTORS north-south at x ~ -13, 0, +13: gaps in
##   both divider bands, so every lane can flank into the next.
##   Tall containers in the centre lane at x = +/-13 and staggered
##   low cover at every junction cap eye-height sightlines.
## - CENTRE CONTROL: the tunnel (fight inside, roof walkable,
##   stacked container on top, ladder up) is the prize — it sees
##   both centre mouths and both connectors. Divider stacks at
##   (-7,-7) / (7,7) are the flank high ground (mantle via crates).
## - COVER RHYTHM: tall block, low barrier, crate/barrels repeat
##   at ~7 m spacing in every lane — always one sprint from cover.
##
## BO6 small-map pass (2026-12-21, docs/bo6-map-audit-dec21.md):
## measured leaks were the z=+/-4.5 shoulder corridors and the
## z=+/-16.8 wall lanes (54 m unbroken eye sightlines) and centre/
## mid spawns visible from lane power points (28/140 spawn/power
## pairs). Fixes, all 180-degree rotational pairs: centre spawn
## screens (spawn rooms, 3.4 m centre door + 3.2 m side doors),
## tall shoulder blocks at the connectors and tunnel mouths, flank
## contest blocks rotated perpendicular to close the wall lane and
## cap the flank lane at centre, connector barriers raised to tall
## half-containers. Lane-axis sightlines now cap at ~25 m and
## spawn/power visibility is 2/140 (corner diagonals only).
##
## Look (AAA layer, GraphicsAAA): corrugated container geometry built
## once as a shared ArrayMesh (real ribs/door bars/corner posts, not
## flat boxes), weathered painted-steel PBR in six shipping tints,
## triplanar asphalt ground with painted yard markings, concrete
## perimeter, distant container stacks + gantry crane skyline outside
## the walls for depth, sun + sky IBL + ACES grade from GraphicsAAA.
## Signage/decals (2026-12-21, docs/map-visual-dec21.md): stencilled
## unit codes (hazard bands removed visual2), sector/keep-clear/bay signs,
## worn ground numbers, oil grime, crate battens, barrel ribs/labels,
## wall cap + fence rails — one original atlas, merged, +2 draws.
## No external map asset: geometry is original code, textures are the
## CC0 Poly Haven set already in the repo (see CREDITS.md). The old
## neon GLB stays on disk, unused by the played map.
##
## Performance: ~55 visual meshes sharing 1 container mesh + ~10
## materials, well under 60k tris for the whole map. Collision is
## one box per layout entry. Navmesh pre-baked
## (resources/neon_navmesh.tres — regenerate with
## tools/regen_neon_navmesh.gd after any LAYOUT change).
##
## Second map (BO6 wave 3, 2026-12-21): the builder is data-driven.
## build_arena(parent, def) takes a MapCatalog definition (layout,
## bounds, markings, signs, ladders, navmesh); an empty def is this
## yard, byte-for-byte the shipped behaviour, so every existing
## caller/test is untouched. "Dry Dock" (warehouse hall / crane
## apron / alley) is defined in scripts/map_catalog.gd; see
## docs/map2-dry-dock-dec21.md. New visual kinds on the same CC0
## materials: cladding (ribbed steel wall), wall, roof, pillar,
## beam, platform (diamond plate), awning, pipe, strip (emissive).
class_name ArenaNeon
extends Node3D
const GraphicsAAA := preload("res://scripts/graphics_aaa.gd")

const BOUNDS_HALF_X := 28.0
const BOUNDS_HALF_Z := 18.0
const PLACEMENT_SEED := 4242
const NAVMESH_PATH := "res://resources/neon_navmesh.tres"

## 10 spawns, y = 0: west base 0-4, east base 5-9. Order matters:
## main starts at SPAWNS[6] (east centre), bots take four west
## spawns. Every spawn sits behind a screen container (x = +/-22.5)
## or a divider band — no spawn-to-spawn sightline (tested).
const SPAWNS: Array[Vector3] = [
	Vector3(-25.5, 0.0, -14.0), # 0 west north flank
	Vector3(-25.5, 0.0, -6.0), # 1 west north-mid
	Vector3(-25.5, 0.0, 0.0), # 2 west centre
	Vector3(-25.5, 0.0, 6.0), # 3 west south-mid
	Vector3(-25.5, 0.0, 14.0), # 4 west south flank
	Vector3(25.5, 0.0, -14.0), # 5 east north flank
	Vector3(25.5, 0.0, 0.0), # 6 east centre (player start)
	Vector3(25.5, 0.0, 14.0), # 7 east south flank
	Vector3(25.5, 0.0, -6.0), # 8 east north-mid
	Vector3(25.5, 0.0, 6.0), # 9 east south-mid
]

## Layout in Godot coordinates. pos = centre, size = full extents,
## rot = rotation.y degrees, kind solid|overhead, visual =
## container|crate|barrier|barrel|tunnel_wall|tunnel_roof, tint =
## index into TINTS. Container standard: 6.1 long, 2.6 high, 2.44 wide.
const LAYOUT: Array = [
	# --- Spawn screens: tall containers shielding both bases.
	# Exits are the gaps at z ~ -16 (north flank), z = 0 (centre)
	# and z ~ +16 (south flank) on each side.
	{"name": "ScreenW_N", "pos": Vector3(-22.5, 1.3, -11.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 0},
	{"name": "ScreenW_S", "pos": Vector3(-22.5, 1.3, 11.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 1},
	{"name": "ScreenE_N", "pos": Vector3(22.5, 1.3, -11.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 1},
	{"name": "ScreenE_S", "pos": Vector3(22.5, 1.3, 11.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 0},
	# Centre spawn screens (BO6 pass): the old screens left a 15.9 m
	# open mouth — centre/mid spawns were visible from the shoulder
	# corridors. Half-containers leave a 3.4 m centre door and 3.2 m
	# side doors: a spawn room with three exits, no spawn in view.
	{"name": "ScreenW_CN", "pos": Vector3(-20.8, 1.3, -3.2), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 0},
	{"name": "ScreenW_CS", "pos": Vector3(-20.8, 1.3, 3.2), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 0},
	{"name": "ScreenE_CN", "pos": Vector3(20.8, 1.3, -3.2), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 1},
	{"name": "ScreenE_CS", "pos": Vector3(20.8, 1.3, 3.2), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 1},
	# --- Divider bands z = +/-7: separate the three lanes.
	# Gaps at x ~ -13, 0, +13 are the north-south connectors.
	{"name": "DivN_W", "pos": Vector3(-7.0, 1.3, -7.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 2},
	{"name": "DivN_WTop", "pos": Vector3(-7.0, 3.9, -7.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 0.0, "kind": "overhead", "visual": "container", "tint": 3},
	{"name": "DivN_E", "pos": Vector3(7.0, 1.3, -7.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 4},
	{"name": "DivS_W", "pos": Vector3(-7.0, 1.3, 7.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 4},
	{"name": "DivS_E", "pos": Vector3(7.0, 1.3, 7.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 2},
	{"name": "DivS_ETop", "pos": Vector3(7.0, 3.9, 7.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 0.0, "kind": "overhead", "visual": "container", "tint": 3},
	{"name": "DivN_WHalf", "pos": Vector3(-17.5, 1.3, -7.0), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "DivN_EHalf", "pos": Vector3(17.5, 1.3, -7.0), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "DivS_WHalf", "pos": Vector3(-17.5, 1.3, 7.0), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "DivS_EHalf", "pos": Vector3(17.5, 1.3, 7.0), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	# --- Centre lane tall blocks at the connector thirds: cap the
	# centre sightline, force the S-turn around their ends.
	{"name": "CentreBlockW", "pos": Vector3(-12.0, 1.3, 0.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 3},
	{"name": "CentreBlockE", "pos": Vector3(12.0, 1.3, 0.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 3},
	# --- Flank contest points: half containers mid-flank cap the
	# long flank sightline; fight around them for lane control.
	# BO6 pass: rotated perpendicular — closes the 1.8 m wall-hug lane
	# (54 m sightline) and caps the flank lane itself at centre, so
	# flank fights S-turn around the inner end (z = +/-11.85).
	{"name": "FlankN", "pos": Vector3(0.0, 1.3, -14.9), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 2},
	{"name": "FlankS", "pos": Vector3(0.0, 1.3, 14.9), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 2},
	# --- Centre control: open container tunnel + roof stack.
	{"name": "TunnelWallN", "pos": Vector3(0.0, 1.3, -1.35), "size": Vector3(7.5, 2.6, 0.25), "rot": 0.0, "kind": "solid", "visual": "tunnel_wall", "tint": 0},
	{"name": "TunnelWallS", "pos": Vector3(0.0, 1.3, 1.35), "size": Vector3(7.5, 2.6, 0.25), "rot": 0.0, "kind": "solid", "visual": "tunnel_wall", "tint": 0},
	{"name": "TunnelRoof", "pos": Vector3(0.0, 2.75, 0.0), "size": Vector3(7.5, 0.3, 2.95), "rot": 0.0, "kind": "overhead", "visual": "tunnel_roof", "tint": 0},
	{"name": "ContCentreTop", "pos": Vector3(0.0, 4.2, 0.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 0.0, "kind": "overhead", "visual": "container", "tint": 4},
	# --- Cover rhythm: low barriers / crates / barrels staggered
	# at lane junctions, rotational pairs, ~7 m spacing.
	{"name": "BarrierTunnelW", "pos": Vector3(-5.5, 0.5, 0.0), "size": Vector3(3.6, 1.0, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "BarrierTunnelE", "pos": Vector3(5.5, 0.5, 0.0), "size": Vector3(3.6, 1.0, 0.55), "rot": 90.0, "kind": "solid", "visual": "barrier", "tint": 4},
	# Staggered barriers inside the tunnel: S-turn through centre
	# control, and they kill the diagonal spawn-to-spawn ray that
	# otherwise threads the tunnel interior.
	{"name": "BarrierTunnelInW", "pos": Vector3(-1.8, 0.5, 0.65), "size": Vector3(0.55, 1.0, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "BarrierTunnelInE", "pos": Vector3(1.8, 0.5, -0.65), "size": Vector3(0.55, 1.0, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "BarrierConnNW", "pos": Vector3(-13.0, 1.3, -11.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "BarrierConnSE", "pos": Vector3(13.0, 1.3, 11.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "BarrierConnNE", "pos": Vector3(13.0, 1.3, -11.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "BarrierConnSW", "pos": Vector3(-13.0, 1.3, 11.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "CrateStackNW", "pos": Vector3(-7.0, 0.55, -9.8), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "CrateStackSE", "pos": Vector3(7.0, 0.55, 9.8), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "CrateCentreN", "pos": Vector3(4.6, 0.55, -11.5), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "CrateCentreS", "pos": Vector3(-4.6, 0.55, 11.5), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	# Shoulder blocks (BO6 pass): tall halves in the z=+/-4.5
	# corridors at both connectors + both tunnel mouths — the
	# corridors were 54 m of open eye-height sightline. Gaps left
	# are 1.6-2.5 m S-turns, never a closed route (BFS tested).
	{"name": "ShoulderConnWS", "pos": Vector3(-16.5, 1.3, 3.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 3},
	{"name": "ShoulderConnEN", "pos": Vector3(16.5, 1.3, -3.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 3},
	{"name": "ShoulderConnWN", "pos": Vector3(-16.5, 1.3, -3.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 3},
	{"name": "ShoulderConnES", "pos": Vector3(16.5, 1.3, 3.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 3},
	{"name": "ShoulderCentreS", "pos": Vector3(0.0, 1.3, 4.6), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 4},
	{"name": "ShoulderCentreN", "pos": Vector3(0.0, 1.3, -4.6), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 4},
	{"name": "BarrelsNW", "pos": Vector3(-19.5, 0.45, -15.5), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 0},
	{"name": "BarrelsSE", "pos": Vector3(19.5, 0.45, 15.5), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 0},
	{"name": "BarrelsNE", "pos": Vector3(19.5, 0.45, -15.5), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 1},
	{"name": "BarrelsSW", "pos": Vector3(-19.5, 0.45, 15.5), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 1},
]

## Weathered shipping tints (multiplied over painted-steel PBR).
## BO6 pass: lifted — the old tints multiplied over the dark rust
## albedo read near-black on shadow sides (enemies invisible against
## them). West base = rust red, east base = shipping blue: side
## identity you can call out ("blue screen", "rust door").
## visual2 (2026-12-21 night): desaturated + darkened toward the
## reference yard — faded rust, dull blue, grey-green, charcoal.
## The lifted BO6 tints read cartoon teal/orange in Patrick's render.
const TINTS: Array[Color] = [
	Color(0.88, 0.74, 0.68), # faded rust red (west identity)
	Color(0.56, 0.68, 0.82), # dull shipping blue (east identity)
	Color(0.56, 0.64, 0.56), # grey-green
	Color(0.66, 0.54, 0.43), # weathered brown-grey (was orange/tan)
	Color(0.70, 0.72, 0.74), # charcoal grey
	Color(0.50, 0.60, 0.60), # slate teal-grey (was saturated teal)
]

var _built := false
var _footprints: Array = []
## Paint-family soft-stain materials, created in _add_ground and
## reused by _ground_decals / barrier washes (same merged draw).
var _stain_mat: StandardMaterial3D
var _wash_mat: StandardMaterial3D
## Map definition (MapCatalog.def); {} = this yard (map 1 default).
var map_def: Dictionary = {}
var _layout: Array = LAYOUT
var _bounds := Vector2(BOUNDS_HALF_X, BOUNDS_HALF_Z)
var _perimeter_h := 3.2
var _navmesh_path := NAVMESH_PATH
## The map most recently built: static spawn queries
## (random_spawn / get_spawn_points, called from combat/movement/
## bots) answer for the map actually in the world.
static var active_def: Dictionary = {}
static var _container_mesh: ArrayMesh
static var _mats: Array = []

static func get_spawn_points() -> Array[Vector3]:
	var spawns: Array = active_def.get("spawns", SPAWNS)
	var out: Array[Vector3] = []
	for sp in spawns:
		out.append(sp)
	return out

static func get_spawn_yaws() -> Array[float]:
	var yaws: Array[float] = []
	for s in get_spawn_points():
		var d: Vector3 = -s
		d.y = 0.0
		d = d.normalized()
		yaws.append(atan2(-d.x, -d.z))
	return yaws

static func random_spawn() -> Vector3:
	var spawns := get_spawn_points()
	var rng := RandomNumberGenerator.new()
	rng.seed = PLACEMENT_SEED + Time.get_ticks_msec() % 997
	return spawns[rng.randi_range(0, spawns.size() - 1)]

static func build_arena(parent: Node, def: Dictionary = {}) -> ArenaNeon:
	var arena := ArenaNeon.new()
	arena.name = "ArenaNeon"
	arena.map_def = def
	parent.add_child(arena)
	arena.build()
	return arena

func get_footprints() -> Array:
	return _footprints.duplicate()

func build() -> void:
	if _built:
		return
	_built = true
	active_def = map_def
	_layout = map_def.get("layout", LAYOUT)
	_bounds = map_def.get("bounds", Vector2(BOUNDS_HALF_X, BOUNDS_HALF_Z))
	_perimeter_h = float(map_def.get("perimeter_h", 3.2))
	_navmesh_path = String(map_def.get("navmesh_path", NAVMESH_PATH))
	var root := Node3D.new()
	root.name = "ArenaNeon"
	add_child(root)
	_add_ground(root)
	_add_layout(root)
	_add_perimeter(root)
	_add_skyline(root)
	_add_backdrop(root)
	_add_ladders(root)
	_add_signage(root)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation = Vector3(deg_to_rad(-42.0), deg_to_rad(-35.0), 0.0)
	sun.shadow_enabled = false # baked sun (Patrick 2026-12-20)
	GraphicsAAA.apply_sun(sun)
	root.add_child(sun)
	# Sky bounce fill from opposite the sun: shadow sides read as
	# blue-grey bounce instead of black. No shadows = near-free.
	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(145.0), 0.0)
	fill.light_color = Color(0.62, 0.74, 0.95)
	fill.light_energy = 1.00 # coordinator merge pass: shadow sides crushed with darkened tints; still no shadow cost
	fill.shadow_enabled = false
	root.add_child(fill)
	GraphicsAAA.add_static_gi(root, _gi_blocks())
	_merge_static(root)
	_bake_navmesh(root)

## GraphicsAAA.add_static_gi expects the old Blender-encoded block
## table; convert LAYOUT (Godot) into that encoding.
func _gi_blocks() -> Array:
	var out: Array = []
	for b in _layout:
		if not bool(b.get("gi", true)):
			continue
		var pos: Vector3 = b["pos"]
		var size: Vector3 = b["size"]
		out.append({
			"c": Vector3(pos.x, -pos.z, pos.y - 2.2),
			"s": Vector3(size.x, size.z, size.y),
			"rot": float(b.get("rot", 0.0)),
			"kind": String(b["kind"]),
		})
	return out

func _bake_navmesh(root: Node3D) -> void:
	var region := NavigationRegion3D.new()
	region.name = "NavRegion"
	root.add_child(region)
	var nav := ResourceLoader.load(_navmesh_path, "NavigationMesh") as NavigationMesh
	if nav == null or nav.get_polygon_count() == 0:
		push_error("[ArenaNeon] pre-baked navmesh missing/empty at %s — baking from colliders" % _navmesh_path)
		nav = NavigationMesh.new()
		nav.cell_size = 0.3
		nav.cell_height = 0.25
		nav.agent_height = 1.8
		nav.agent_radius = 0.4
		nav.agent_max_climb = 0.4
		nav.agent_max_slope = 50.0
		nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
		var src := NavigationMeshSourceGeometryData3D.new()
		NavigationServer3D.parse_source_geometry_data(nav, src, root)
		NavigationServer3D.bake_from_source_geometry_data(nav, src)
	region.navigation_mesh = nav

# --- Materials -------------------------------------------------------
## Source tree: raw file first (desktop import cache may hold only
## ETC2/S3TC variants and load() errors before falling back).
## Exported pack: no raw file, imported ETC2/ASTC texture loads.
static func _tex(path: String) -> Texture2D:
	var raw := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(raw):
		var img := Image.load_from_file(raw)
		if img != null:
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return load(path) as Texture2D

## Real CC0 PBR set (Poly Haven, 512 px derivatives in
## assets/textures/polyhaven/): photographic albedo + normal +
## roughness, tinted per use. Replaces the flat painted-steel /
## generated surface maps that read cartoonish (Patrick 2026-12-17).
static func _pbr_mat(set_name: String, tint: Color, uv_scale: float, rough: float, metallic: float, normal_scale: float = 0.7) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	var base := "res://assets/textures/polyhaven/" + set_name
	var alb := _tex(base + "_diff_512.jpg")
	if alb != null:
		mat.albedo_texture = alb
	var nor := _tex(base + "_nor_gl_512.jpg")
	if nor != null:
		mat.normal_enabled = true
		mat.normal_texture = nor
		mat.normal_scale = normal_scale
	var rgh := _tex(base + "_rough_512.jpg")
	if rgh != null:
		mat.roughness_texture = rgh
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.roughness = rough
	mat.metallic = metallic
	mat.metallic_specular = 0.55
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * uv_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	GraphicsAAA.register_pbr_material(mat)
	return mat

static var _steel_cache: Dictionary = {}
static func _steel_mat(tint: Color, desat: bool = false) -> StandardMaterial3D:
	# Cached by tint: skyline crane / ladders / fence steel share one
	# material (and one merged draw) instead of one per call site.
	var cache_key := "%s|%s" % [tint, desat]
	if _steel_cache.has(cache_key):
		return _steel_cache[cache_key]
	# Rusty painted metal: rust streaks, grime, chipped paint. Cool
	# tints (blue/green/teal/grey) use a desaturated derivative of
	# the same CC0 diff (assets/textures/container_desat_512.jpg):
	# multiplying blue over rust-brown albedo only ever made grey,
	# so east-base "shipping blue" never read blue in frame.
	var mat := _pbr_mat("container", tint, 0.22, 0.68, 0.08)
	if desat:
		var alb := _tex("res://assets/textures/container_desat_512.jpg")
		if alb != null:
			mat.albedo_texture = alb
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED # corrugated shell reads both sides (tunnel interior)
	# B2 draw merge: steel mats differ ONLY by albedo tint, so the
	# static merge bakes tint into vertex colours and every steel
	# mesh shares one material (6 tints + crane + ladder = 8 draws
	# per shadow flag before, 1 after).
	mat.set_meta("tint_bake_group", "steel_desat" if desat else "steel")
	_steel_cache[cache_key] = mat
	return mat

static var _diamond: StandardMaterial3D
static func _diamond_mat() -> StandardMaterial3D:
	# Diamond tread plate (CC0 Poly Haven set already in repo):
	# dock platform top on Dry Dock.
	if _diamond == null:
		_diamond = _pbr_mat("diamond", Color(0.92, 0.94, 0.96), 0.5, 0.55, 0.35, 0.9)
	return _diamond

static var _strip: StandardMaterial3D
static func _strip_mat() -> StandardMaterial3D:
	# Interior light strips: unshaded cool white (never yellow),
	# no dynamic light cost.
	if _strip == null:
		_strip = StandardMaterial3D.new()
		_strip.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_strip.albedo_color = Color(0.88, 0.94, 1.0)
	return _strip

static func _tint_mat(i: int) -> StandardMaterial3D:
	if _mats.is_empty():
		for ti in TINTS.size():
			# 0 rust keeps the rust albedo; every other tint desat.
			_mats.append(_steel_mat(TINTS[ti], ti != 0))
		_mats.append(_pbr_mat("planks", Color(0.86, 0.75, 0.62), 0.55, 0.9, 0.0)) # crate: weathered wood
		# visual2: stained GREY concrete (was tan — centre barrier
		# read as a sand block). Shared by caps/pilasters/walls.
		_mats.append(_concrete_mat(Color(0.34, 0.40, 0.52))) # cool tint cancels warm concrete albedo -> grey # barrier: stained concrete
	return _mats[clampi(i, 0, _mats.size() - 1)]

static var _shadow: StandardMaterial3D
static func _shadow_mat() -> StandardMaterial3D:
	if _shadow == null:
		_shadow = StandardMaterial3D.new()
		_shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shadow.albedo_color = Color(0, 0, 0, 0.32)
	return _shadow

static func _concrete_mat(tint: Color) -> StandardMaterial3D:
	# One concrete family (barriers / walls / apron): same PBR set,
	# tints baked into vertex colours by the static merge (steel
	# pattern), so the family costs one draw per shadow flag even
	# with the Iron Rift GLB dressing loaded (wave-3 merge fix:
	# Dry Dock measured 18 draws vs the 16 budget in a full-import
	# tree; the map2 worker's tree had not imported the GLBs).
	# Shared uv/normal params keep the merged material deterministic.
	var mat := _pbr_mat("concrete", tint, 0.35, 0.92, 0.0, 0.5)
	mat.set_meta("tint_bake_group", "concrete")
	return mat

static var _ground: StandardMaterial3D
static func _ground_mat() -> StandardMaterial3D:
	if _ground == null:
		# visual3 asset pivot (Patrick: assets problem, not AAA
		# tuning): the old ground was Asphalt 03 desaturated to
		# 512 — measured albedo std 0.019, i.e. a flat sheet no
		# tint/vertex trick can save. Replaced with real CC0
		# Poly Haven sets (licence verified polyhaven.com/license,
		# CC0 1.0; see CREDITS.md):
		# - Base: Road Damaged by Dimitrios Savva (cracked,
		#   patchy, pothole-worn; large features survive the
		#   aniso-2 grazing-angle mip blur that erased Asphalt
		#   02's thin cracks in v3ground2/3) diff+normal at 1024
		#   (ground fills half the screen — signage-atlas class
		#   exception to the 512 world cap, ETC2+mips ~2.0 MB,
		#   Low tier mip-bias halves it), rough 512. Diff is a
		#   desaturated/contrast derivative (mean 0.23).
		# - Detail: Asphalt 07 by Charlotte Baglioni (fine
		#   granular aggregate) 512 normal on UV2 at ~1.1 m tile
		#   + base self-mix to break tile repetition.
		# Large-scale variation stays vertex colour on the grid.
		_ground = StandardMaterial3D.new()
		_ground.albedo_color = Color(0.92, 0.96, 1.05)
		_ground.albedo_texture = _tex(
			"res://assets/textures/polyhaven/road_damaged_diff_1k.jpg")
		_ground.normal_enabled = true
		_ground.normal_texture = _tex(
			"res://assets/textures/polyhaven/road_damaged_nor_gl_1k.jpg")
		_ground.normal_scale = 1.3
		_ground.roughness = 0.96
		_ground.roughness_texture = _tex(
			"res://assets/textures/polyhaven/road_damaged_rough_512.jpg")
		_ground.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		_ground.metallic = 0.0
		_ground.metallic_specular = 0.38
		_ground.uv1_triplanar = true
		_ground.uv1_world_triplanar = true
		_ground.uv1_scale = Vector3.ONE * 0.23 # ~4.3 m tile (native 2.2 m; large features survive mip/aniso-2)
		_ground.detail_enabled = true
		# detail_albedo MUST be set: MIX with none mixes toward
		# white. Self-mix at the ~1.1 m UV2 tile breaks base
		# repetition; detail normal adds aggregate relief.
		_ground.detail_albedo = _ground.albedo_texture
		# Mask = rough map scaled: detail mixes in with the
		# base's own wear variation.
		_ground.detail_mask = _tex(
			"res://assets/textures/polyhaven/road_damaged_detail_mask_512.jpg")
		_ground.detail_normal = _tex(
			"res://assets/textures/polyhaven/asphalt_07_nor_gl_512.jpg")
		# detail_blend_mode defaults to MIX (0)
		_ground.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		# Grid UVs are world/56, so 52 repeats = ~1.1 m detail tile.
		_ground.uv2_scale = Vector3(52.0, 52.0, 52.0)
		_ground.texture_filter = \
			BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		GraphicsAAA.register_pbr_material(_ground)
		_ground.set_meta("tint_bake_group", "ground")
	return _ground

## Deterministic value noise (build-time only) for large-scale
## ground albedo variation. Rotationally symmetrised by the
## caller so neither base reads richer than the other.
static func _vnoise(p: Vector2) -> float:
	var ip := Vector2(floor(p.x), floor(p.y))
	var fp := p - ip
	var u := fp * fp * (Vector2(3.0, 3.0) - 2.0 * fp)
	var h := func(q: Vector2) -> float:
		var s := sin(q.dot(Vector2(127.1, 311.7))) * 43758.5453
		return s - floor(s)
	return lerpf(lerpf(h.call(ip), h.call(ip + Vector2(1, 0)), u.x),
		lerpf(h.call(ip + Vector2(0, 1)), h.call(ip + Vector2(1, 1)), u.x), u.y)

static func _ground_variation(p: Vector2) -> Color:
	# Three octaves of broad tonal drift (damp patches, dusty
	# patches, repair history) — the reference yard floor is
	# never one value for more than a few metres.
	var n := 0.0
	for oct in [[16.0, 0.16], [8.0, 0.10], [4.0, 0.06]]:
		var q: Vector2 = p / float(oct[0])
		n += ((_vnoise(q) + _vnoise(-q)) * 0.5 - 0.5) * 2.0 * float(oct[1])
	# Traffic polish: lane centres slightly darker/cooler.
	for lane_z in [0.0, -10.0, 10.0]:
		n -= 0.05 * exp(-pow((p.y - lane_z) / 2.6, 2.0))
	var v := clampf(1.0 + n, 0.68, 1.22)
	# Hue drift with the same field: bright = warm dust,
	# dark = cool damp. Keeps variation from reading as
	# a grey checkerboard.
	var warm := clampf(n * 1.6, -0.07, 0.07)
	return Color(v * (1.0 + warm), v, v * (1.0 - warm * 1.2), 1.0)

## Subdivided ground plane carrying _ground_variation in vertex
## colours (multiplied over the asphalt PBR by the tint-bake
## merge). 2 m cells inside the arena (~1k tris), coarser on
## the apron. World-triplanar UVs make the uv channel moot.
static func _ground_grid_mesh(size: Vector2, cell: float) -> ArrayMesh:
	var nx := maxi(1, int(round(size.x / cell)))
	var nz := maxi(1, int(round(size.y / cell)))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for iz in nz + 1:
		for ix in nx + 1:
			var x := -size.x * 0.5 + size.x * float(ix) / float(nx)
			var z := -size.y * 0.5 + size.y * float(iz) / float(nz)
			verts.append(Vector3(x, 0.0, z))
			normals.append(Vector3.UP)
			tangents.append_array(PackedFloat32Array([1, 0, 0, 1]))
			colors.append(_ground_variation(Vector2(x, z)))
			uvs.append(Vector2(x, z) / 56.0) # world-proportional: uniform detail tile
	for iz in nz:
		for ix in nx:
			var a := iz * (nx + 1) + ix
			var b := a + 1
			var c := a + nx + 1
			var d := c + 1
			index.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## Soft-edged ground stain: irregular disc whose vertex alpha
## falls centre -> rim (1 / 0.55 / 0.18 / 0), replacing the
## alpha-scissor atlas oil speckle (hard black dots in redo4).
## Paint-family material supplies colour+peak alpha; the merge
## multiplies tint by these vertex colours, same one draw.
static var _stain_meshes: Dictionary = {}
static func _soft_stain_mesh(variant: int) -> ArrayMesh:
	if _stain_meshes.has(variant):
		return _stain_meshes[variant]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7101 + variant * 131
	var segs := 18
	var rings := [[0.42, 0.92], [0.72, 0.52], [1.0, 0.0]]
	var jitter: Array[float] = []
	for i in segs:
		jitter.append(rng.randf_range(0.78, 1.12))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	verts.append(Vector3.ZERO)
	normals.append(Vector3.UP)
	tangents.append_array(PackedFloat32Array([1, 0, 0, 1]))
	colors.append(Color(1, 1, 1, 1.0))
	uvs.append(Vector2(0.5, 0.5))
	for r in rings.size():
		for i in segs:
			var ang := TAU * float(i) / float(segs)
			# Jitter fades toward the centre so rings never cross.
			var rad: float = rings[r][0] * lerpf(1.0, jitter[i], 0.35 + 0.65 * rings[r][0])
			verts.append(Vector3(cos(ang) * rad, 0.0, sin(ang) * rad))
			normals.append(Vector3.UP)
			tangents.append_array(PackedFloat32Array([1, 0, 0, 1]))
			colors.append(Color(1, 1, 1, rings[r][1]))
			uvs.append(Vector2(0.5, 0.5))
	for i in segs:
		var j := (i + 1) % segs
		index.append_array(PackedInt32Array([0, 1 + i, 1 + j]))
		for r in rings.size() - 1:
			var a := 1 + r * segs + i
			var b := 1 + r * segs + j
			var c := a + segs
			var d := b + segs
			index.append_array(PackedInt32Array([a, c, d, a, d, b]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_stain_meshes[variant] = mesh
	return mesh

## Unit soft strip (length X, width Z, both -0.5..0.5) with
## vertex alpha fading across the width and at both ends:
## dirt washes and worn paint dashes without a hard rectangle
## edge anywhere. `end_fade` 0 = ends stay, 1 = fully worn ends.
static var _strip_meshes: Dictionary = {}
static func _soft_strip_mesh(end_fade: float) -> ArrayMesh:
	var key := int(end_fade * 100.0)
	if _strip_meshes.has(key):
		return _strip_meshes[key]
	var xs := [-0.5, -0.38, 0.0, 0.38, 0.5]
	var xa := [1.0 - end_fade, 1.0, 1.0, 1.0, 1.0 - end_fade]
	var zs := [-0.5, -0.28, 0.0, 0.28, 0.5]
	var za := [0.0, 0.72, 1.0, 0.72, 0.0]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for iz in zs.size():
		for ix in xs.size():
			verts.append(Vector3(xs[ix], 0.0, zs[iz]))
			normals.append(Vector3.UP)
			tangents.append_array(PackedFloat32Array([1, 0, 0, 1]))
			colors.append(Color(1, 1, 1, xa[ix] * za[iz]))
			uvs.append(Vector2(xs[ix] + 0.5, zs[iz] + 0.5))
	for iz in zs.size() - 1:
		for ix in xs.size() - 1:
			var a := iz * xs.size() + ix
			var b := a + 1
			var c := a + xs.size()
			var d := c + 1
			index.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_strip_meshes[key] = mesh
	return mesh

## Unit vertical grime wash (XY, facing +Z): vertex alpha full
## at the base, fading to zero at the top and both ends.
## Replaces stretched atlas-oil speckle on barrier faces and
## the perimeter plinth.
static var _wash_mesh: ArrayMesh
static func _soft_wash_mesh() -> ArrayMesh:
	if _wash_mesh != null:
		return _wash_mesh
	var xs := [-0.5, -0.42, 0.0, 0.42, 0.5]
	var xa := [0.0, 1.0, 1.0, 1.0, 0.0]
	var ys := [-0.5, -0.18, 0.18, 0.5]
	var ya := [1.0, 0.62, 0.24, 0.0]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for iy in ys.size():
		for ix in xs.size():
			verts.append(Vector3(xs[ix], ys[iy], 0.0))
			normals.append(Vector3.BACK)
			tangents.append_array(PackedFloat32Array([1, 0, 0, 1]))
			colors.append(Color(1, 1, 1, xa[ix] * ya[iy]))
			uvs.append(Vector2(xs[ix] + 0.5, ys[iy] + 0.5))
	for iy in ys.size() - 1:
		for ix in xs.size() - 1:
			var a := iy * xs.size() + ix
			var b := a + 1
			var c := a + xs.size()
			var d := c + 1
			index.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	_wash_mesh = ArrayMesh.new()
	_wash_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _wash_mesh

func _add_soft_wash(root: Node3D, pos: Vector3, rot_y: float,
		width: float, height: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "GrimeWash"
	mi.mesh = _soft_wash_mesh()
	mi.set_surface_override_material(0, _wash_mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation.y = deg_to_rad(rot_y)
	mi.scale = Vector3(width, height, 1.0)
	root.add_child(mi)

# --- Container geometry ---------------------------------------------
## One shared corrugated container mesh, unit size 6.1 x 2.6 x 2.44
## centred at origin: ribbed long sides, door end with locking bars,
## corrugated back end, corner posts, top rails. ~350 tris.
static func container_mesh() -> ArrayMesh:
	if _container_mesh != null:
		return _container_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var L := 3.05
	var H := 1.3
	var W := 1.22
	var ribs := 22
	for side in [-1.0, 1.0]:
		for i in ribs:
			var x0 := -L + 2.0 * L * float(i) / ribs
			var x1 := -L + 2.0 * L * float(i + 1) / ribs
			var xm := (x0 + x1) * 0.5
			var zo: float = side * W
			var zi: float = side * (W - 0.07)
			_quad(st, Vector3(x0, -H, zo), Vector3(xm, -H, zi), Vector3(xm, H, zi), Vector3(x0, H, zo), Vector3(0, 0, side))
			_quad(st, Vector3(xm, -H, zi), Vector3(x1, -H, zo), Vector3(x1, H, zo), Vector3(xm, H, zi), Vector3(0, 0, side))
	_quad(st, Vector3(-L, H, -W), Vector3(L, H, -W), Vector3(L, H + 0.03, 0), Vector3(-L, H + 0.03, 0), Vector3.UP)
	_quad(st, Vector3(-L, H + 0.03, 0), Vector3(L, H + 0.03, 0), Vector3(L, H, W), Vector3(-L, H, W), Vector3.UP)
	_quad(st, Vector3(-L, -H, W), Vector3(L, -H, W), Vector3(L, -H, -W), Vector3(-L, -H, -W), Vector3.DOWN)
	var eribs := 8
	for i in eribs:
		var z0 := -W + 2.0 * W * float(i) / eribs
		var z1 := -W + 2.0 * W * float(i + 1) / eribs
		var zm := (z0 + z1) * 0.5
		_quad(st, Vector3(-L, -H, z0), Vector3(-L + 0.07, -H, zm), Vector3(-L + 0.07, H, zm), Vector3(-L, H, z0), Vector3.LEFT)
		_quad(st, Vector3(-L + 0.07, -H, zm), Vector3(-L, -H, z1), Vector3(-L, H, z1), Vector3(-L + 0.07, H, zm), Vector3.LEFT)
	_quad(st, Vector3(L - 0.03, -H, -W), Vector3(L - 0.03, -H, W), Vector3(L - 0.03, H, W), Vector3(L - 0.03, H, -W), Vector3.RIGHT)
	for bz in [-0.85, -0.30, 0.30, 0.85]:
		_box(st, Vector3(L + 0.01, 0, bz), Vector3(0.07, 2.0 * H - 0.15, 0.07))
	_box(st, Vector3(L + 0.01, 0, 0.0), Vector3(0.05, 2.0 * H - 0.1, 0.05))
	for cx in [-L, L]:
		for cz in [-W, W]:
			_box(st, Vector3(cx, 0, cz), Vector3(0.16, 2.0 * H + 0.04, 0.16))
	for cz in [-W, W]:
		_box(st, Vector3(0, H - 0.02, cz), Vector3(2.0 * L, 0.14, 0.12))
		_box(st, Vector3(0, -H + 0.02, cz), Vector3(2.0 * L, 0.14, 0.12))
	st.generate_tangents()
	_container_mesh = st.commit()
	return _container_mesh

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.set_uv(Vector2(v.x + v.z, v.y))
		st.add_vertex(v)

static func _box(st: SurfaceTool, centre: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3(1, 0, 0), [Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)]],
		[Vector3(-1, 0, 0), [Vector3(-h.x, -h.y, h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(-h.x, h.y, h.z)]],
		[Vector3(0, 1, 0), [Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]],
		[Vector3(0, -1, 0), [Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z)]],
		[Vector3(0, 0, 1), [Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]],
		[Vector3(0, 0, -1), [Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z)]],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var vs: Array = f[1]
		_quad(st, centre + vs[0], centre + vs[1], centre + vs[2], centre + vs[3], n)

# --- Build pieces ----------------------------------------------------
func _record_footprint(pos: Vector3, size: Vector3, kind: String, rot_deg: float) -> void:
	var r := deg_to_rad(rot_deg)
	var hx := size.x / 2.0
	var hz := size.z / 2.0
	var ex := absf(hx * cos(r)) + absf(hz * sin(r))
	var ez := absf(hx * sin(r)) + absf(hz * cos(r))
	_footprints.append({
		"rect": Rect2(pos.x - ex, pos.z - ez, ex * 2.0, ez * 2.0),
		"top_y": pos.y + size.y / 2.0,
		"bottom_y": pos.y - size.y / 2.0,
		"kind": kind,
		"rot_deg": rot_deg,
		"half": Vector2(hx, hz),
	})

func _add_box_body(root: Node3D, node_name: String, pos: Vector3, size: Vector3, rot_deg: float, surface: String = "concrete") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.set_meta("surface", surface) # bullet impact material
	body.position = pos
	body.rotation.y = deg_to_rad(rot_deg)
	root.add_child(body)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	return body

func _mesh_instance(root: Node3D, node_name: String, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: float, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.set_surface_override_material(0, mat)
	mi.position = pos
	mi.rotation.y = deg_to_rad(rot_deg)
	mi.scale = scl
	mi.visibility_range_end = 120.0
	mi.visibility_range_end_margin = 10.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	root.add_child(mi)
	return mi

func _add_ground(root: Node3D) -> void:
	_add_box_body(root, "Floor", Vector3(0, -0.41, 0), Vector3(_bounds.x * 2.0, 0.82, _bounds.y * 2.0), 0.0)
	# visual3: subdivided grid with large-scale vertex-colour
	# albedo variation instead of one flat plane (flat brown-grey
	# sheet in redo4). Apron gets the same field at coarse cells
	# so the overview outside the walls is not a flat slab.
	var ground_mi := _mesh_instance(root, "Ground",
		_ground_grid_mesh(Vector2(_bounds.x * 2.0, _bounds.y * 2.0), 2.0),
		_ground_mat(), Vector3.ZERO, 0.0)
	ground_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Apron shares the asphalt ground material (same merged
	# draw): the yard surface continues past the walls instead
	# of ending at a flat concrete slab in overview.
	var apron_mi := _mesh_instance(root, "Apron",
		_ground_grid_mesh(Vector2(220, 160), 8.0),
		_ground_mat(), Vector3(0, -0.05, 0), 0.0)
	apron_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# visual2: worn OFF-WHITE painted lines only. Cyan connector
	# guides and the pink/blue base slabs are GONE (Patrick render).
	# Low roughness on the whole paint family = cheap sun/sky sheen
	# on the dark tar/puddle patches below, same tint-bake draw.
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.85, 0.83, 0.77, 0.52)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.roughness = 0.52
	paint.metallic_specular = 0.45
	paint.set_meta("tint_bake_group", "paint") # markings merge to 1 draw
	var paint_faint := paint.duplicate() as StandardMaterial3D
	paint_faint.albedo_color = Color(0.82, 0.80, 0.74, 0.32)
	var tar := paint.duplicate() as StandardMaterial3D
	tar.albedo_color = Color(0.07, 0.07, 0.08, 0.55) # tar repair / puddle-dark (vertex alpha softens rim)
	var dirt := paint.duplicate() as StandardMaterial3D
	dirt.albedo_color = Color(0.16, 0.14, 0.11, 0.46) # gravel/dirt wash
	# visual3 soft stains (replace atlas oil speckle everywhere):
	# near-black oil with a long falloff, and a weaker dirt wash
	# for under-box grounding. Peak alphas are higher than the
	# old flat values because vertex alpha now does the fading.
	_stain_mat = paint.duplicate() as StandardMaterial3D
	_stain_mat.albedo_color = Color(0.05, 0.045, 0.04, 0.62)
	_wash_mat = paint.duplicate() as StandardMaterial3D
	_wash_mat.albedo_color = Color(0.12, 0.10, 0.08, 0.40)
	# Legacy colour keys from map defs (Dry Dock): cyan/rust/blue
	# must never reach the screen again — remap/drop them here so
	# no map-catalog edit is needed for the visual rule.
	var paint_mats := {"white": paint, "cyan": paint_faint}
	var marking_specs: Array = []
	if map_def.has("markings"):
		for m in map_def["markings"]:
			var key := String(m[2])
			if key == "rust" or key == "blue":
				continue # base slabs removed entirely
			marking_specs.append([m[0], m[1], paint_mats.get(key, paint)])
	else:
		marking_specs = [
			[Vector3(0, 0.015, -10.0), Vector2(50, 0.16), paint],
			[Vector3(0, 0.015, 10.0), Vector2(50, 0.16), paint],
			[Vector3(-15.0, 0.015, 0), Vector2(0.16, 28), paint_faint],
			[Vector3(15.0, 0.015, 0), Vector2(0.16, 28), paint_faint],
			[Vector3(0, 0.012, -4.5), Vector2(16, 0.16), paint_faint],
			[Vector3(0, 0.012, 4.5), Vector2(16, 0.16), paint_faint],
			# Bay ticks in both bases (worn parking-bay rhythm,
			# reference) instead of coloured base slabs.
			[Vector3(-24.6, 0.013, -9.0), Vector2(5.6, 0.15), paint_faint],
			[Vector3(-24.6, 0.013, 9.0), Vector2(5.6, 0.15), paint_faint],
			[Vector3(24.6, 0.013, -9.0), Vector2(5.6, 0.15), paint_faint],
			[Vector3(24.6, 0.013, 9.0), Vector2(5.6, 0.15), paint_faint],
		]
	# Broken/worn lines: split every line into ~3 m dashes with
	# gaps and occasional missing dashes (seeded, deterministic).
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261221
	for spec in marking_specs:
		var centre: Vector3 = spec[0]
		var size: Vector2 = spec[1]
		var along_x := size.x >= size.y
		var length := maxf(size.x, size.y)
		var width := minf(size.x, size.y)
		var t := -length / 2.0
		while t < length / 2.0 - 0.4:
			var dash := minf(rng.randf_range(2.2, 3.8), length / 2.0 - t)
			if rng.randf() > 0.16: # missing dash = worn through
				# visual3: soft strip, alpha worn at both ends and
				# feathered across — no hard rectangle dash ends.
				var at := centre + (Vector3(t + dash / 2.0, 0, 0) if along_x else Vector3(0, 0, t + dash / 2.0))
				var mat: Material = spec[2] if rng.randf() > 0.35 else paint_faint
				var mi := _mesh_instance(root, "Marking", _soft_strip_mesh(0.85), mat, at,
					0.0 if along_x else 90.0, Vector3(dash, 1.0, width * 1.7))
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			t += dash + rng.randf_range(0.7, 1.6)
	# Large-scale breakup: tar-repair rectangles + puddle-sheen
	# patches (dark, low-roughness paint family) scattered in the
	# lanes, rotational pairs so neither base reads richer.
	var patches := [
		[Vector3(-9.0, 0.011, -3.4), Vector2(5.2, 2.6), 4.0],
		[Vector3(9.0, 0.011, 3.4), Vector2(5.2, 2.6), 4.0],
		[Vector3(-4.0, 0.011, 12.6), Vector2(6.0, 3.0), -3.0],
		[Vector3(4.0, 0.011, -12.6), Vector2(6.0, 3.0), -3.0],
		[Vector3(-17.0, 0.011, 4.2), Vector2(4.4, 2.4), 7.0],
		[Vector3(17.0, 0.011, -4.2), Vector2(4.4, 2.4), 7.0],
		[Vector3(0.0, 0.010, -13.8), Vector2(7.0, 2.8), 2.0],
		[Vector3(0.0, 0.010, 13.8), Vector2(7.0, 2.8), 2.0],
		[Vector3(-22.0, 0.011, -13.0), Vector2(4.6, 3.2), -6.0],
		[Vector3(22.0, 0.011, 13.0), Vector2(4.6, 3.2), -6.0],
		[Vector3(-11.5, 0.010, 0.0), Vector2(3.6, 4.6), 0.0],
		[Vector3(11.5, 0.010, 0.0), Vector2(3.6, 4.6), 0.0],
		[Vector3(-23.5, 0.010, -1.0), Vector2(4.2, 3.0), 5.0],
		[Vector3(23.5, 0.010, 1.0), Vector2(4.2, 3.0), 5.0],
	]
	for i in patches.size():
		var spec: Array = patches[i]
		# visual3: irregular soft-rim stain instead of a tar
		# rectangle (rectangular edge showed at glancing sun).
		var mi := _mesh_instance(root, "TarPatch", _soft_stain_mesh(i % 3), tar,
			spec[0], spec[2],
			Vector3(spec[1].x * 0.58, 1.0, spec[1].y * 0.62))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Gravel/dirt wash along all four wall bases (broken soft
	# strips, never a clean straight edge).
	for side in [-1.0, 1.0]:
		var t2 := -_bounds.x + 1.0
		while t2 < _bounds.x - 2.0:
			var seg := rng.randf_range(3.0, 6.0)
			var mi := _mesh_instance(root, "DirtEdge", _soft_strip_mesh(0.7), dirt,
				Vector3(t2 + seg / 2.0, 0.009, side * (_bounds.y - 0.75)),
				rng.randf_range(-2.0, 2.0),
				Vector3(seg, 1.0, rng.randf_range(1.4, 2.4)))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			t2 += seg + rng.randf_range(0.2, 1.2)
		var t3 := -_bounds.y + 1.0
		while t3 < _bounds.y - 2.0:
			var seg := rng.randf_range(3.0, 6.0)
			var mi := _mesh_instance(root, "DirtEdge", _soft_strip_mesh(0.7), dirt,
				Vector3(side * (_bounds.x - 0.75), 0.009, t3 + seg / 2.0),
				90.0 + rng.randf_range(-2.0, 2.0),
				Vector3(seg, 1.0, rng.randf_range(1.4, 2.4)))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			t3 += seg + rng.randf_range(0.2, 1.2)

func _add_layout(root: Node3D) -> void:
	for b in _layout:
		var pos: Vector3 = b["pos"]
		var size: Vector3 = b["size"]
		var rot := float(b.get("rot", 0.0))
		var surf := "concrete"
		match String(b["visual"]):
			"container", "tunnel_wall", "tunnel_roof", "barrel", \
					"cladding", "roof", "pillar", "beam", "platform", \
					"awning", "pipe", "strip":
				surf = "metal"
			"crate":
				surf = "wood"
			"barrier", "wall":
				surf = "concrete"
		_add_box_body(root, String(b["name"]), pos, size, rot, surf)
		_record_footprint(pos, size, String(b["kind"]), rot)
		_footprints[_footprints.size() - 1]["minimap"] = bool(b.get("minimap", true))
		var visual := String(b["visual"])
		var tint := int(b.get("tint", 0))
		match visual:
			"container":
				var scl := Vector3(size.x / 6.1, size.y / 2.6, size.z / 2.44)
				_mesh_instance(root, String(b["name"]) + "Mesh", container_mesh(), _tint_mat(tint), pos, rot, scl)
			"tunnel_wall", "tunnel_roof":
				var box := BoxMesh.new()
				box.size = size
				_mesh_instance(root, String(b["name"]) + "Mesh", box, _tint_mat(tint), pos, rot)
				if visual == "tunnel_wall":
					for i in range(-3, 4):
						var rib := BoxMesh.new()
						rib.size = Vector3(0.14, size.y, 0.34)
						_mesh_instance(root, "TunnelRib", rib, _tint_mat(tint), pos + Vector3(float(i) * 1.05, 0, 0), rot)
			"crate":
				var box := BoxMesh.new()
				box.size = size
				_mesh_instance(root, String(b["name"]) + "Mesh", box, _tint_mat(6), pos, rot)
				# BO6 pass: lid plank flush with the collision top.
				# The old stacked lid rendered to 1.71 m over a 1.1 m
				# collision box — shots passed through visible wood.
				var lid := BoxMesh.new()
				lid.size = Vector3(size.x * 0.82, 0.12, size.z * 0.82)
				_mesh_instance(root, String(b["name"]) + "Top", lid, _tint_mat(6), pos + Vector3(0, size.y * 0.5 - 0.06, 0), rot)
			"barrier":
				var box := BoxMesh.new()
				box.size = size
				_mesh_instance(root, String(b["name"]) + "Mesh", box, _tint_mat(7), pos, rot)
			"barrel":
				var cyl := CylinderMesh.new()
				cyl.top_radius = 0.30
				cyl.bottom_radius = 0.30
				cyl.height = 0.9
				cyl.radial_segments = 14
				for off in [Vector3(-0.32, 0, -0.2), Vector3(0.32, 0, -0.15), Vector3(0.0, 0, 0.35)]:
					_mesh_instance(root, String(b["name"]) + "Mesh", cyl, _tint_mat(tint), pos + off, rot)
			"cladding":
				_cladding_visual(root, b)
			"wall":
				var wbox := BoxMesh.new()
				wbox.size = size
				_mesh_instance(root, String(b["name"]) + "Mesh", wbox, _tint_mat(7), pos, rot)
				var cap := BoxMesh.new()
				cap.size = Vector3(size.x + 0.1, 0.14, size.z + 0.14)
				_mesh_instance(root, String(b["name"]) + "Cap", cap, _tint_mat(7),
					pos + Vector3(0, size.y / 2.0 - 0.02, 0), rot)
			"roof":
				_roof_visual(root, b)
			"pillar":
				_pillar_visual(root, b)
			"beam":
				_beam_visual(root, b)
			"platform":
				_platform_visual(root, b)
			"awning":
				_awning_visual(root, b)
			"pipe":
				_pipe_visual(root, b)
			"strip":
				var housing := BoxMesh.new()
				housing.size = Vector3(size.x, 0.08, size.z + 0.18)
				_mesh_instance(root, String(b["name"]) + "Housing", housing,
					_tint_mat(4), pos + Vector3(0, 0.07, 0), rot)
				var tube := BoxMesh.new()
				tube.size = Vector3(size.x - 0.2, 0.06, size.z)
				var tube_mi := _mesh_instance(root, String(b["name"]) + "Mesh",
					tube, _strip_mat(), pos - Vector3(0, 0.02, 0), rot)
				tube_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Ribbed steel wall (warehouse/shed cladding, base screens):
## corrugation ribs on both faces, cap rail, concrete plinth.
## Same painted-steel PBR + tints as containers — a wall you can
## call out by colour, never a flat slab.
func _cladding_visual(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var size: Vector3 = b["size"]
	var rot := float(b.get("rot", 0.0))
	var mat := _tint_mat(int(b.get("tint", 4)))
	var box := BoxMesh.new()
	box.size = size
	_mesh_instance(root, String(b["name"]) + "Mesh", box, mat, pos, rot)
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot))
	var ribs := maxi(2, int(size.x / 1.05))
	var rib := BoxMesh.new()
	rib.size = Vector3(0.16, size.y - 0.1, 0.1)
	for i in ribs:
		var lx := -size.x / 2.0 + size.x * (float(i) + 0.5) / float(ribs)
		for side in [1.0, -1.0]:
			var at: Vector3 = pos + basis_y * Vector3(lx, 0.0, side * (size.z / 2.0 + 0.02))
			_mesh_instance(root, String(b["name"]) + "Rib", rib, mat, at, rot)
	var cap := BoxMesh.new()
	cap.size = Vector3(size.x + 0.1, 0.16, size.z + 0.16)
	_mesh_instance(root, String(b["name"]) + "Cap", cap, mat,
		pos + Vector3(0, size.y / 2.0 - 0.03, 0), rot)
	if pos.y - size.y / 2.0 < 0.5:
		var plinth := BoxMesh.new()
		plinth.size = Vector3(size.x + 0.08, 0.36, size.z + 0.14)
		_mesh_instance(root, String(b["name"]) + "Plinth", plinth, _tint_mat(7),
			pos + Vector3(0, -size.y / 2.0 + 0.18, 0), rot)

## Warehouse roof slab: steel deck, standing seams, fascia edges.
func _roof_visual(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var size: Vector3 = b["size"]
	var rot := float(b.get("rot", 0.0))
	var mat := _tint_mat(int(b.get("tint", 4)))
	var box := BoxMesh.new()
	box.size = size
	_mesh_instance(root, String(b["name"]) + "Mesh", box, mat, pos, rot)
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot))
	var seams := maxi(2, int(size.z / 1.4))
	var seam := BoxMesh.new()
	seam.size = Vector3(size.x - 0.1, 0.09, 0.16)
	for i in seams:
		var lz := -size.z / 2.0 + size.z * (float(i) + 0.5) / float(seams)
		var at: Vector3 = pos + basis_y * Vector3(0.0, size.y / 2.0 + 0.03, lz)
		_mesh_instance(root, String(b["name"]) + "Seam", seam, mat, at, rot)
	for side in [1.0, -1.0]:
		var fascia := BoxMesh.new()
		fascia.size = Vector3(size.x + 0.06, 0.4, 0.1)
		var at: Vector3 = pos + basis_y * Vector3(0.0, -0.04, side * (size.z / 2.0 + 0.02))
		_mesh_instance(root, String(b["name"]) + "Fascia", fascia, mat, at, rot)

## Column (hall pillar / crane leg / awning post): steel shaft,
## concrete base plate, capital plate.
func _pillar_visual(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var size: Vector3 = b["size"]
	var rot := float(b.get("rot", 0.0))
	var mat := _tint_mat(int(b.get("tint", 4)))
	var box := BoxMesh.new()
	box.size = size
	_mesh_instance(root, String(b["name"]) + "Mesh", box, mat, pos, rot)
	if pos.y - size.y / 2.0 < 0.5:
		var base := BoxMesh.new()
		base.size = Vector3(size.x + 0.5, 0.18, size.z + 0.5)
		_mesh_instance(root, String(b["name"]) + "Base", base, _tint_mat(7),
			pos + Vector3(0, -size.y / 2.0 + 0.09, 0), rot)
	var capital := BoxMesh.new()
	capital.size = Vector3(size.x + 0.34, 0.22, size.z + 0.34)
	_mesh_instance(root, String(b["name"]) + "Capital", capital, mat,
		pos + Vector3(0, size.y / 2.0 - 0.11, 0), rot)

## Steel beam; long beams (crane bridge/rails) get a walkway plate
## + handrails so the gantry reads as built structure.
func _beam_visual(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var size: Vector3 = b["size"]
	var rot := float(b.get("rot", 0.0))
	var mat := _tint_mat(int(b.get("tint", 4)))
	var box := BoxMesh.new()
	box.size = size
	_mesh_instance(root, String(b["name"]) + "Mesh", box, mat, pos, rot)
	var length := maxf(size.x, size.z)
	if length < 6.0:
		return
	var along_z := size.z > size.x
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot))
	var walk := BoxMesh.new()
	walk.size = Vector3(1.5, 0.08, length) if along_z else Vector3(length, 0.08, 1.5)
	_mesh_instance(root, String(b["name"]) + "Walkway", walk, _diamond_mat(),
		pos + Vector3(0, size.y / 2.0 + 0.04, 0), rot)
	for side in [1.0, -1.0]:
		var rail := BoxMesh.new()
		rail.size = Vector3(0.06, 0.06, length) if along_z else Vector3(length, 0.06, 0.06)
		var off := Vector3(side * 0.72, size.y / 2.0 + 0.95, 0.0) if along_z \
			else Vector3(0.0, size.y / 2.0 + 0.95, side * 0.72)
		_mesh_instance(root, String(b["name"]) + "Rail", rail, mat,
			pos + basis_y * off, rot)
		var posts := maxi(2, int(length / 2.2))
		var post := BoxMesh.new()
		post.size = Vector3(0.06, 0.95, 0.06)
		for i in posts + 1:
			var t := -length / 2.0 + length * float(i) / float(posts)
			var poff := Vector3(side * 0.72, size.y / 2.0 + 0.48, t) if along_z \
				else Vector3(t, size.y / 2.0 + 0.48, side * 0.72)
			_mesh_instance(root, String(b["name"]) + "RailPost", post, mat,
				pos + basis_y * poff, rot)

## Diamond-plate dock platform with orange steel edge trim.
func _platform_visual(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var size: Vector3 = b["size"]
	var rot := float(b.get("rot", 0.0))
	var box := BoxMesh.new()
	box.size = size
	_mesh_instance(root, String(b["name"]) + "Mesh", box, _diamond_mat(), pos, rot)
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot))
	var trim_mat := _tint_mat(3)
	for side in [1.0, -1.0]:
		var trim := BoxMesh.new()
		trim.size = Vector3(size.x + 0.08, 0.12, 0.14)
		var at: Vector3 = pos + basis_y * Vector3(0.0, size.y / 2.0 - 0.04,
			side * (size.z / 2.0 + 0.02))
		_mesh_instance(root, String(b["name"]) + "Trim", trim, trim_mat, at, rot)
		var trim2 := BoxMesh.new()
		trim2.size = Vector3(0.14, 0.12, size.z + 0.08)
		var at2: Vector3 = pos + basis_y * Vector3(side * (size.x / 2.0 + 0.02),
			size.y / 2.0 - 0.04, 0.0)
		_mesh_instance(root, String(b["name"]) + "Trim", trim2, trim_mat, at2, rot)

## Shed awning: sloped-look slab (flat collision), front edge beam,
## diagonal struts back to the wall, top seams.
func _awning_visual(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var size: Vector3 = b["size"]
	var rot := float(b.get("rot", 0.0))
	var mat := _tint_mat(int(b.get("tint", 5)))
	var box := BoxMesh.new()
	box.size = size
	_mesh_instance(root, String(b["name"]) + "Mesh", box, mat, pos, rot)
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot))
	var edge := BoxMesh.new()
	edge.size = Vector3(size.x, 0.3, 0.12)
	_mesh_instance(root, String(b["name"]) + "Edge", edge, mat,
		pos + basis_y * Vector3(0.0, -0.12, size.z / 2.0), rot)
	var struts := maxi(2, int(size.x / 2.4))
	var strut := BoxMesh.new()
	strut.size = Vector3(0.08, 1.9, 0.08)
	for i in struts:
		var lx := -size.x / 2.0 + size.x * (float(i) + 0.5) / float(struts)
		var at: Vector3 = pos + basis_y * Vector3(lx, -0.62, -size.z / 2.0 + 0.55)
		var mi := _mesh_instance(root, String(b["name"]) + "Strut", strut, mat, at, rot)
		mi.rotation = Vector3(deg_to_rad(42.0), deg_to_rad(rot), 0.0)

## Overhead pipe run along local z: barrel, flange rings, valve
## wheel on a stem.
func _pipe_visual(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var size: Vector3 = b["size"]
	var rot := float(b.get("rot", 0.0))
	var mat := _tint_mat(int(b.get("tint", 5)))
	var radius := size.x / 2.0
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = size.z
	cyl.radial_segments = 16
	var mi := _mesh_instance(root, String(b["name"]) + "Mesh", cyl, mat, pos, rot)
	mi.rotation = Vector3(deg_to_rad(90.0), deg_to_rad(rot), 0.0)
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot))
	var flange := TorusMesh.new()
	flange.inner_radius = radius - 0.03
	flange.outer_radius = radius + 0.1
	flange.rings = 18
	flange.ring_segments = 6
	for lz in [-size.z / 4.0, 0.0, size.z / 4.0]:
		var at: Vector3 = pos + basis_y * Vector3(0.0, 0.0, lz)
		var f := _mesh_instance(root, String(b["name"]) + "Flange", flange, mat, at, rot)
		f.rotation = Vector3(deg_to_rad(90.0), deg_to_rad(rot), 0.0)
	var stem := CylinderMesh.new()
	stem.top_radius = 0.05
	stem.bottom_radius = 0.05
	stem.height = 0.5
	stem.radial_segments = 8
	var stem_at: Vector3 = pos + basis_y * Vector3(radius + 0.2, 0.1, size.z / 4.0)
	var stem_mi := _mesh_instance(root, String(b["name"]) + "ValveStem", stem,
		_tint_mat(3), stem_at, rot)
	stem_mi.rotation = Vector3(0.0, deg_to_rad(rot), deg_to_rad(90.0))
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.16
	wheel.outer_radius = 0.22
	wheel.rings = 16
	wheel.ring_segments = 6
	var wheel_at: Vector3 = pos + basis_y * Vector3(radius + 0.48, 0.1, size.z / 4.0)
	var wheel_mi := _mesh_instance(root, String(b["name"]) + "ValveWheel", wheel,
		_tint_mat(3), wheel_at, rot)
	wheel_mi.rotation = Vector3(0.0, deg_to_rad(rot) + deg_to_rad(90.0), 0.0)

## Visible perimeter: concrete wall + collision at the bounds.
func _add_perimeter(root: Node3D) -> void:
	var h := _perimeter_h
	var t := 0.6
	var specs := [
		["WallN", Vector3(0, h / 2, -_bounds.y - t / 2), Vector3(_bounds.x * 2 + t * 2, h, t)],
		["WallS", Vector3(0, h / 2, _bounds.y + t / 2), Vector3(_bounds.x * 2 + t * 2, h, t)],
		["WallW", Vector3(-_bounds.x - t / 2, h / 2, 0), Vector3(t, h, _bounds.y * 2)],
		["WallE", Vector3(_bounds.x + t / 2, h / 2, 0), Vector3(t, h, _bounds.y * 2)],
	]
	# B2: ONE shared perimeter material — _concrete_mat() per wall
	# made 4 identical materials = 4 merged draws for one look.
	# Visual redo C: the concrete albedo itself is warm tan
	# (141,133,112 avg), so a near-neutral tint still rendered tan.
	# This blue-weighted tint lands the albedo at neutral weathered
	# grey (~85,88,90) like the reference yard wall; the warm sun
	# re-warms it in frame without turning it sand-coloured.
	var wall_mat := _concrete_mat(Color(0.38, 0.46, 0.62)) # coordinator: rendered cream-tan at 0.52/0.60/0.78
	for spec in specs:
		_add_box_body(root, spec[0], spec[1], spec[2], 0.0)
		var box := BoxMesh.new()
		box.size = spec[2]
		_mesh_instance(root, spec[0] + "Mesh", box, wall_mat, spec[1], 0.0)

## Yard light poles + Iron Rift dressing. The outside-the-walls
## container rows that used to live here were scattered bays at
## +/-30..41 m with random gaps — from the overview they floated on
## a void apron, and from inside the horizon was empty fog. They are
## replaced by _add_backdrop (visual redo C): aligned stack rows
## tight behind the walls, warehouses, gantry cranes, light masts.
func _add_skyline(root: Node3D) -> void:
	# Iron Rift cranes/props skyline dressing (outside walls, no
	# collision). No procedural fallback if a GLB fails to load.
	IronRiftDressing.add_skyline(root)
	var crane_mat := _steel_mat(Color(0.60, 0.64, 0.70))
	# Yard light poles inside the walls (visual only).
	var poles: Array = map_def.get("light_poles",
		[Vector3(-24, 0, -16), Vector3(24, 0, -16), Vector3(-24, 0, 16), Vector3(24, 0, 16)])
	for p in poles:
		# BO6 pass: poles had no collision — players walked through
		# them at the flank spawns. Thin body, navmesh includes it.
		_add_box_body(root, "LightPoleBody", p + Vector3(0, 3.5, 0), Vector3(0.22, 7.0, 0.22), 0.0, "metal")
		var pole := CylinderMesh.new()
		pole.top_radius = 0.07
		pole.bottom_radius = 0.09
		pole.height = 7.0
		pole.radial_segments = 8
		_mesh_instance(root, "LightPole", pole, crane_mat, p + Vector3(0, 3.5, 0), 0.0)
		var head := BoxMesh.new()
		head.size = Vector3(0.9, 0.18, 0.4)
		_mesh_instance(root, "LightHead", head, crane_mat, p + Vector3(0, 7.05, 0), 0.0)
		# Twin lamp housings under the head bar so the pole reads as
		# a yard floodlight from below, not a bare T.
		for dx in [-0.28, 0.28]:
			var lamp := BoxMesh.new()
			lamp.size = Vector3(0.34, 0.12, 0.3)
			var lmi := _mesh_instance(root, "LightLamp", lamp,
				_tint_mat(4), p + Vector3(dx, 6.9, 0), 0.0)
			lmi.rotation = Vector3(deg_to_rad(24.0), 0.0, 0.0)

## Ladders from the map def: [volume pos, volume size, climb_dir,
## visual base pos, visual height, visual rot_y]. Default is map 1's
## tunnel-roof ladder (2.9 m top; mantle cap is 2.2 m, so the
## ladder is the intended way up, crates the mantle way).
func _add_ladders(root: Node3D) -> void:
	var ladders: Array = map_def.get("ladders", [[
		Vector3(2.6, 1.45, 1.95), Vector3(1.0, 2.9, 0.9),
		Vector3(0.0, 0.0, -1.0), Vector3(2.6, 0.0, 1.62), 2.9, 0.0]])
	var rail_mat := _steel_mat(Color(0.60, 0.64, 0.70))
	for spec in ladders:
		var ladder := LadderVolume.create(spec[0], spec[1], spec[2])
		ladder.name = "Ladder"
		root.add_child(ladder)
		var base: Vector3 = spec[3]
		var height := float(spec[4])
		var rot := float(spec[5])
		var basis_y := Basis(Vector3.UP, deg_to_rad(rot))
		for dx in [-0.3, 0.3]:
			var rail := BoxMesh.new()
			rail.size = Vector3(0.06, height, 0.06)
			_mesh_instance(root, "LadderRail", rail, rail_mat,
				base + basis_y * Vector3(dx, height / 2.0, 0.0), rot)
		var rung_y := 0.3
		while rung_y < height - 0.05:
			var rung := BoxMesh.new()
			rung.size = Vector3(0.66, 0.05, 0.05)
			var mi := _mesh_instance(root, "LadderRung", rung, rail_mat,
				base + basis_y * Vector3(0.0, rung_y, 0.0), rot)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rung_y += 0.35

# --- Signage / decals / prop detail (map visual pass 2026-12-21) -----
## Design reference: generated yard still (docs/map-visual-dec21.md) —
## stencilled unit codes + hazard base bands on containers, sector /
## keep-clear / bay signs on the perimeter, worn ground numbers and
## oil grime, crate/barrel stencils. All markings are original art in
## one atlas (tools/make_signage_atlas.py, Barlow Condensed OFL, no
## external asset, no yellow — hazard is off-white/charcoal). Every
## decal is a quad merged by _merge_static: the whole pass costs
## 3 extra draws (one alpha-scissor signage material + desaturated
## steel split by shadow flag) and ~7k tris on a 2019 phone. Visual
## only: no collision, no footprint, no navmesh change.
const SIGNAGE_ATLAS := "res://assets/textures/signage_atlas.png"
## Atlas regions in pixels; MUST match tools/make_signage_atlas.py.
const SIGNAGE_REGIONS := {
	"code_a": Rect2(0, 0, 512, 256),
	"code_b": Rect2(512, 0, 512, 256),
	"code_c": Rect2(0, 256, 512, 192),
	"hazard": Rect2(512, 256, 512, 96),
	"sector": Rect2(512, 352, 512, 96),
	"keepclear": Rect2(0, 448, 384, 192),
	"noentry": Rect2(384, 448, 320, 192),
	"harbor": Rect2(704, 448, 320, 192),
	"ground07": Rect2(0, 640, 256, 256),
	"ground12": Rect2(256, 640, 256, 256),
	"oil": Rect2(512, 640, 256, 256),
	"poster": Rect2(768, 640, 256, 256),
	"crate": Rect2(0, 896, 384, 128),
	"fuel": Rect2(384, 896, 320, 128),
	"chevron": Rect2(704, 896, 320, 128),
}
static var _signage_mats: Dictionary = {}
static var _decal_meshes: Dictionary = {}

static func _signage_mat(_blend: bool) -> StandardMaterial3D:
	# One material for signs AND grime: alpha-scissor with a low
	# threshold keeps oil edges blotchy-organic and saves a merged
	# draw vs a separate alpha-blend material (14 -> 13 map draws).
	if _signage_mats.has(false):
		return _signage_mats[false]
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex(SIGNAGE_ATLAS)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.20
	mat.roughness = 0.86
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_signage_mats[false] = mat
	return mat

## Unit quad (1x1, XY, facing +Z) UV-mapped to one atlas region.
static func _decal_mesh(region_name: String) -> ArrayMesh:
	if _decal_meshes.has(region_name):
		return _decal_meshes[region_name]
	var r: Rect2 = SIGNAGE_REGIONS[region_name]
	var u0 := r.position.x / 1024.0
	var v0 := r.position.y / 1024.0
	var u1 := (r.position.x + r.size.x) / 1024.0
	var v1 := (r.position.y + r.size.y) / 1024.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0), Vector3(0.5, 0.5, 0),
		Vector3(-0.5, -0.5, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([
		Vector3.BACK, Vector3.BACK, Vector3.BACK,
		Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array([
		1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1,
		1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([
		Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0),
		Vector2(u0, v1), Vector2(u1, v0), Vector2(u0, v0)])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_decal_meshes[region_name] = mesh
	return mesh

## One decal quad. `size` is (width, height) in metres; height 0
## derives it from the region aspect. `flat` lays it on the ground
## (rot_y then spins it in plan). Never casts a shadow.
func _add_decal(root: Node3D, region_name: String, pos: Vector3,
		rot_y: float, width: float, height: float = 0.0,
		blend: bool = false, flat: bool = false) -> void:
	var r: Rect2 = SIGNAGE_REGIONS[region_name]
	var h := height if height > 0.0 else width * r.size.y / r.size.x
	var mi := MeshInstance3D.new()
	mi.name = "Decal_" + region_name
	mi.mesh = _decal_mesh(region_name)
	mi.set_surface_override_material(0, _signage_mat(blend))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	if flat:
		mi.rotation = Vector3(deg_to_rad(-90.0), 0.0, deg_to_rad(rot_y))
	else:
		mi.rotation.y = deg_to_rad(rot_y)
	mi.scale = Vector3(width, h, 1.0)
	root.add_child(mi)

## Decals on both long sides of a layout box (container / barrier /
## crate): offset 3 cm proud of the corrugation so they never
## z-fight, facing outward on each side.
func _side_decals(root: Node3D, b: Dictionary, region_name: String,
		width: float, y: float, local_x: float = 0.0,
		height: float = 0.0) -> void:
	var pos: Vector3 = b["pos"]
	var size: Vector3 = b["size"]
	var rot := float(b.get("rot", 0.0))
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot))
	for side in [1.0, -1.0]:
		var local := Vector3(local_x * side, 0.0, side * (size.z / 2.0 + 0.03))
		var at: Vector3 = pos + basis_y * local
		at.y = y
		_add_decal(root, region_name, at, rot + (0.0 if side > 0.0 else 180.0),
			width, height)

func _add_signage(root: Node3D) -> void:
	var codes := ["code_a", "code_b", "code_c"]
	for b in _layout:
		var visual := String(b["visual"])
		var pos: Vector3 = b["pos"]
		var size: Vector3 = b["size"]
		match visual:
			"container":
				# visual2: smaller weathered unit code upper-left.
				# Hazard base bands REMOVED (giant cartoon bands in
				# Patrick's render); only tunnel mouths keep a thin
				# worn strip.
				var code: String = codes[abs(hash(String(b["name"]))) % 3]
				var w := minf(size.x * 0.40, 2.3)
				_side_decals(root, b, code, w, pos.y + 0.52, -size.x * 0.20)
			"tunnel_wall":
				var outer := signf(pos.z)
				_add_decal(root, "code_a",
					Vector3(-2.2, 1.95, pos.z + outer * 0.16),
					0.0 if outer > 0.0 else 180.0, 2.2)
				# Thin worn hazard strip at the tunnel MOUTHS only.
				for mx in [-3.15, 3.15]:
					_add_decal(root, "hazard",
						Vector3(mx, 0.16, pos.z + outer * 0.16),
						0.0 if outer > 0.0 else 180.0, 1.15, 0.13)
			"barrier":
				# No hazard band: soft grime wash at the base only
				# (visual3 vertex-alpha; atlas oil speckled blue).
				var brot := float(b.get("rot", 0.0))
				var bbasis := Basis(Vector3.UP, deg_to_rad(brot))
				for side in [1.0, -1.0]:
					var at: Vector3 = pos + bbasis * Vector3(0.0, 0.0,
						side * (size.z / 2.0 + 0.03))
					at.y = 0.26
					_add_soft_wash(root, at,
						brot + (0.0 if side > 0.0 else 180.0),
						size.x * 0.94, 0.52)
			"crate":
				_side_decals(root, b, "crate", 1.0, pos.y + 0.05)
				_crate_battens(root, b)
			"barrel":
				_barrel_detail(root, b)
			"cladding":
				# Smaller unit code, no hazard band (visual2).
				var code: String = codes[abs(hash(String(b["name"]))) % 3]
				if size.x >= 4.0:
					_side_decals(root, b, code, minf(size.x * 0.36, 2.3),
						pos.y + size.y * 0.26, -size.x * 0.22)
			"platform":
				pass # hazard edge band removed (visual2)
	_wall_signs(root)
	_ground_decals(root)
	_perimeter_detail(root)

## Perimeter wall signage on the inner faces (reference: SECTOR 7 /
## KEEP CLEAR painted on the yard wall). Rotational pairs so neither
## base reads richer than the other.
func _wall_signs(root: Node3D) -> void:
	if map_def.has("wall_signs"):
		for spec in map_def["wall_signs"]:
			_add_decal(root, String(spec[0]), spec[1], float(spec[2]), float(spec[3]))
		return
	var zn := -_bounds.y + 0.03
	var zs := _bounds.y - 0.03
	var xw := -_bounds.x + 0.03
	var xe := _bounds.x - 0.03
	# Visual redo C: signs shrunk to painted-wall scale (the 5.2 m
	# SECTOR banner read as a billboard, not yard paint) and seated
	# between pilaster bays at a consistent datum line.
	_add_decal(root, "sector", Vector3(-8.0, 2.25, zn), 0.0, 3.8)
	_add_decal(root, "keepclear", Vector3(10.0, 2.0, zn), 0.0, 1.9)
	_add_decal(root, "poster", Vector3(19.0, 1.85, zn), 0.0, 1.1)
	_add_decal(root, "harbor", Vector3(-19.0, 2.0, zn), 0.0, 1.7)
	_add_decal(root, "sector", Vector3(8.0, 2.25, zs), 180.0, 3.8)
	_add_decal(root, "noentry", Vector3(-10.0, 2.0, zs), 180.0, 1.7)
	_add_decal(root, "poster", Vector3(-19.0, 1.85, zs), 180.0, 1.1)
	_add_decal(root, "keepclear", Vector3(19.0, 2.0, zs), 180.0, 1.9)
	_add_decal(root, "harbor", Vector3(xw, 2.0, -6.0), 90.0, 1.7)
	_add_decal(root, "keepclear", Vector3(xw, 2.0, 9.0), 90.0, 1.9)
	_add_decal(root, "harbor", Vector3(xe, 2.0, 6.0), -90.0, 1.7)
	_add_decal(root, "noentry", Vector3(xe, 2.0, -9.0), -90.0, 1.7)

## Worn ground paint + grime: bay numbers at lane mouths, chevrons
## pointing into the connectors, oil stains where barrels/crates sit.
func _ground_decals(root: Node3D) -> void:
	if map_def.has("ground_decals"):
		for spec in map_def["ground_decals"]:
			if String(spec[0]) == "oil":
				# Dry Dock inherits the soft stain (no speckle).
				var d := float(spec[3]) * 1.25
				var mi := _mesh_instance(root, "OilStain",
					_soft_stain_mesh(1), _stain_mat, spec[1],
					float(spec[2]), Vector3(d * 0.5, 1.0, d * 0.36))
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				_add_decal(root, String(spec[0]), spec[1], float(spec[2]),
					float(spec[3]), 0.0, false, true)
		return
	_add_decal(root, "ground07", Vector3(-9.5, 0.03, 0.0), 90.0, 3.0, 0.0, false, true)
	_add_decal(root, "ground12", Vector3(9.5, 0.03, 0.0), -90.0, 3.0, 0.0, false, true)
	_add_decal(root, "ground12", Vector3(6.0, 0.03, -14.0), 90.0, 2.6, 0.0, false, true)
	_add_decal(root, "ground07", Vector3(-6.0, 0.03, 14.0), -90.0, 2.6, 0.0, false, true)
	_add_decal(root, "chevron", Vector3(-13.0, 0.03, -4.6), 180.0, 2.2, 0.0, false, true)
	_add_decal(root, "chevron", Vector3(13.0, 0.03, 4.6), 0.0, 2.2, 0.0, false, true)
	_add_decal(root, "chevron", Vector3(-13.0, 0.03, 4.6), 0.0, 2.2, 0.0, false, true)
	_add_decal(root, "chevron", Vector3(13.0, 0.03, -4.6), 180.0, 2.2, 0.0, false, true)
	# visual2: larger-scale dirt/oil breakup (4-7 m), rotational
	# pairs, so the asphalt never reads as one flat sheet.
	var oil_spots := [
		Vector3(-19.5, 0.025, -15.5), Vector3(19.5, 0.025, 15.5),
		Vector3(19.5, 0.025, -15.5), Vector3(-19.5, 0.025, 15.5),
		Vector3(-5.5, 0.025, 2.6), Vector3(5.5, 0.025, -2.6),
		Vector3(-7.0, 0.025, -10.4), Vector3(7.0, 0.025, 10.4),
		Vector3(0.0, 0.025, 0.0),
		Vector3(-16.5, 0.025, -1.5), Vector3(16.5, 0.025, 1.5),
		Vector3(-12.0, 0.024, -14.2), Vector3(12.0, 0.024, 14.2),
		Vector3(-12.0, 0.024, 14.2), Vector3(12.0, 0.024, -14.2),
		Vector3(-24.0, 0.024, 5.0), Vector3(24.0, 0.024, -5.0),
		Vector3(-2.5, 0.024, -6.2), Vector3(2.5, 0.024, 6.2),
	]
	for i in oil_spots.size():
		var spot: Vector3 = oil_spots[i]
		# visual3: soft oil stain (vertex-alpha falloff), larger
		# and elliptical — the atlas speckle read as gravel dots.
		var d := 2.7 + float(i % 4) * 0.45
		var mi := _mesh_instance(root, "OilStain", _soft_stain_mesh(i % 3),
			_stain_mat, spot,
			float(int(spot.x * 7.0 + spot.z * 13.0) % 180),
			Vector3(d * 0.5, 1.0, d * 0.36))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Dirt/contact wash under every ground-level container and
	# barrier: soft stain peeking past the footprint, grounding
	# the boxes on the asphalt (baked contact ring in
	# GraphicsAAA does the tight seam; this is the broad dirt).
	for b in _layout:
		var visual := String(b["visual"])
		if visual != "container" and visual != "barrier":
			continue
		var pos: Vector3 = b["pos"]
		var size: Vector3 = b["size"]
		if pos.y - size.y / 2.0 > 0.3:
			continue # stacked boxes get no ground wash
		var rot := float(b.get("rot", 0.0))
		var mi := _mesh_instance(root, "GroundWash",
			_soft_stain_mesh(abs(hash(String(b["name"]))) % 3), _wash_mat,
			Vector3(pos.x, 0.013, pos.z), rot,
			Vector3(size.x * 0.56, 1.0, (size.z + 1.1) * 0.5))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Crate edge battens: thin wood strips on the top rim + corners so
## crates read as built boxes, not textured cubes. Existing wood
## material, merged — no new draw.
func _crate_battens(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var size: Vector3 = b["size"]
	var rot := float(b.get("rot", 0.0))
	var top := pos.y + size.y / 2.0 - 0.05
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var post := BoxMesh.new()
			post.size = Vector3(0.13, size.y, 0.13)
			_mesh_instance(root, "CratePost", post, _tint_mat(6),
				pos + Vector3(sx * (size.x / 2.0 - 0.02), 0.0,
					sz * (size.z / 2.0 - 0.02)), rot)
	for sz in [-1.0, 1.0]:
		var rail := BoxMesh.new()
		rail.size = Vector3(size.x + 0.04, 0.11, 0.13)
		_mesh_instance(root, "CrateRail", rail, _tint_mat(6),
			Vector3(pos.x, top, pos.z + sz * (size.z / 2.0 - 0.02)), rot)
	for sx in [-1.0, 1.0]:
		var rail := BoxMesh.new()
		rail.size = Vector3(0.13, 0.11, size.z + 0.04)
		_mesh_instance(root, "CrateRail", rail, _tint_mat(6),
			Vector3(pos.x + sx * (size.x / 2.0 - 0.02), top, pos.z), rot)

## Barrel ribs (two rolled rings per drum) + a FUEL label facing the
## arena centre. Ribs share the barrel's steel tint material.
func _barrel_detail(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var tint := int(b.get("tint", 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.285
	ring.outer_radius = 0.325
	ring.rings = 18
	ring.ring_segments = 6
	for off in [Vector3(-0.32, 0, -0.2), Vector3(0.32, 0, -0.15),
			Vector3(0.0, 0, 0.35)]:
		for ry in [0.26, 0.64]:
			var mi := _mesh_instance(root, "BarrelRib", ring,
				_tint_mat(tint), pos + off + Vector3(0, ry - pos.y, 0), 0.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var drum: Vector3 = pos + Vector3(0.0, 0.0, 0.35)
	var to_centre := Vector3(-drum.x, 0.0, -drum.z).normalized()
	_add_decal(root, "fuel", drum + to_centre * 0.31 + Vector3(0, 0.05, 0),
		rad_to_deg(atan2(to_centre.x, to_centre.z)), 0.44)

## --- Backdrop + prop density (visual redo C, 2026-12-21) ----------
## The horizon must read as a working port, not fog void: aligned
## container stack rows tight behind every wall (row A real
## corrugated containers, rows B/C plain steel boxes — at that
## distance the PBR carries it and a box is 12 tris vs ~366), two
## original gantry cranes, warehouse blocks with roofs/roller doors,
## light masts, distant stacks/blocks, and a dark apron with lane
## dashes + expansion joints so the overview never shows void.
## Inside: crate/barrel/pallet/sandbag/block clusters hugging walls
## and container faces in dead pockets (180-degree rotational pairs,
## clear of lanes, connectors and spawns).
## Rules kept: NO collision anywhere here, layout/spawns/sightlines
## untouched, existing material families only and cast-shadow flags
## matched to groups that already exist (backdrop OFF like the old
## skyline, props ON like layout cover), so merged draws do not move.
## Backdrop runs on both maps (same bounds); inside props are
## container-yard only — Dry Dock's layout owns its interior.

## One backdrop/detail box. shadow_off=false only for solid inside
## props that must merge with the layout-cover groups.
func _bd_box(root: Node3D, node_name: String, pos: Vector3, size: Vector3,
		mat: Material, rot_deg: float = 0.0, shadow_off: bool = true) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var mi := _mesh_instance(root, node_name, box, mat, pos, rot_deg)
	if shadow_off:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _bd_cyl(root: Node3D, node_name: String, pos: Vector3, radius: float,
		height: float, mat: Material, shadow_off: bool = true,
		segments: int = 12) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = segments
	var mi := _mesh_instance(root, node_name, cyl, mat, pos, 0.0)
	if shadow_off:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Beam between two points (crane truss/braces/ties/cables): a box
## stretched along the segment. Original clean-room geometry.
func _bd_beam(root: Node3D, a: Vector3, b: Vector3, thick: float,
		mat: Material) -> void:
	var dir := b - a
	var len := dir.length()
	if len < 0.01:
		return
	var z_axis := dir / len
	var ref := Vector3.UP if absf(z_axis.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var x_axis := ref.cross(z_axis).normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	var box := BoxMesh.new()
	box.size = Vector3(thick, thick, len)
	var mid := (a + b) * 0.5
	var mi := _mesh_instance(root, "BackdropBeam", box, mat, mid, 0.0)
	mi.transform = Transform3D(Basis(x_axis, y_axis, z_axis), mid)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Baked contact shadow quad (no dynamic shadow map): grounds
## stacks, warehouses, cranes and prop clusters.
func _bd_shadow(root: Node3D, pos: Vector3, size: Vector2,
		rot_deg: float = 0.0) -> void:
	var quad := PlaneMesh.new()
	quad.size = size
	var mi := _mesh_instance(root, "ContactShadow", quad, _shadow_mat(),
		pos, rot_deg)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Deterministic muted tint pick for backdrop stacks: mostly grey/
## green/rust/blue, teal/orange rare — never the saturated scatter
## of the old skyline. Index is a pure function of position+level.
func _bd_tint(pos: Vector3, level: int) -> StandardMaterial3D:
	var pattern := [4, 4, 0, 4, 1, 4, 2, 4, 0, 4, 1, 4, 4, 2, 4, 0]
	var idx := absi(int(pos.x * 3.0 + pos.z * 7.0) + level * 5) % pattern.size()
	return _tint_mat(pattern[idx])

## One stack bay: contact shadow + `height` containers. real_mesh
## uses the corrugated container mesh (row A, seen over the wall);
## plain rows are steel boxes with a darker roof slab on top.
func _bd_stack(root: Node3D, pos: Vector3, rot_deg: float, height: int,
		real_mesh: bool) -> void:
	_bd_shadow(root, pos + Vector3(0, 0.015, 0), Vector2(7.0, 3.6), rot_deg)
	for level in height:
		var at := pos + Vector3(0, 1.3 + float(level) * 2.6, 0)
		if real_mesh:
			var mi := _mesh_instance(root, "BackdropStack", container_mesh(),
				_bd_tint(pos, level), at, rot_deg)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			_bd_box(root, "BackdropStack", at, Vector3(6.1, 2.6, 2.44),
				_bd_tint(pos, level), rot_deg)
	if not real_mesh:
		_bd_box(root, "BackdropStackRoof",
			pos + Vector3(0, float(height) * 2.6 + 0.05, 0),
			Vector3(6.2, 0.1, 2.54), _steel_mat(Color(0.42, 0.46, 0.52), true), rot_deg)

func _add_backdrop(root: Node3D) -> void:
	var bx := _bounds.x
	var bz := _bounds.y
	# Dark apron beyond the walls: covers the pale void slab so the
	# overview reads as port concrete. Sits above the old apron
	# (-0.05) and below the arena ground (0.0); concrete family,
	# shadow OFF — merges into the existing apron/cap draw.
	var apron := PlaneMesh.new()
	apron.size = Vector2(280, 210)
	var apron_mi := _mesh_instance(root, "BackdropApron", apron,
		_concrete_mat(Color(0.40, 0.44, 0.52)), Vector3(0, -0.02, 0), 0.0)
	apron_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Apron lane dashes (worn white-grey) + expansion joints in the
	# aisles between stack rows: the overview ground gets scale.
	var dash_mat := _concrete_mat(Color(0.72, 0.74, 0.76))
	var joint_mat := _concrete_mat(Color(0.22, 0.24, 0.28))
	var dx := -42.0
	while dx <= 42.0:
		for side in [-1.0, 1.0]:
			_bd_box(root, "ApronDash", Vector3(dx, 0.005, side * (bz + 8.2)),
				Vector3(3.0, 0.02, 0.2), dash_mat)
			_bd_box(root, "ApronJoint", Vector3(dx + 3.0, 0.0, side * (bz + 8.2)),
				Vector3(0.18, 0.02, 13.0), joint_mat)
		dx += 6.0
	var dz := -30.0
	while dz <= 30.0:
		for side in [-1.0, 1.0]:
			_bd_box(root, "ApronDash", Vector3(side * (bx + 12.2), 0.005, dz),
				Vector3(0.2, 0.02, 3.0), dash_mat)
			_bd_box(root, "ApronJoint", Vector3(side * (bx + 12.2), 0.0, dz + 3.0),
				Vector3(13.0, 0.02, 0.18), joint_mat)
		dz += 6.0
	# --- Container rows tight behind the walls. Row A face sits
	# ~0.9 m off the wall outer face: from inside, 2-3 high stacks
	# fill the skyline over the cap; from the overview the yard is
	# ringed by the terminal it belongs to. Bays are aligned on a
	# 6.3 m grid (6.1 container + 0.2 gap), no random scatter.
	var heights_a := [2, 2, 3, 2, 2, 3, 2, 2, 2]
	var heights_b := [3, 2, 3, 2, 3, 2, 3, 2]
	for side in [-1.0, 1.0]:
		for i in 9:
			var x := -25.2 + float(i) * 6.3
			_bd_stack(root, Vector3(x, 0, side * (bz + 2.7)), 0.0,
				heights_a[i] if side < 0.0 else heights_a[8 - i], true)
		for i in 8:
			var x := -22.05 + float(i) * 6.3
			_bd_stack(root, Vector3(x, 0, side * (bz + 5.9)), 0.0,
				heights_b[i] if side < 0.0 else heights_b[7 - i], false)
		# Row C segments leave the centre open for warehouse/crane.
		for x in [-25.2, -18.9, 18.9, 25.2]:
			_bd_stack(root, Vector3(x, 0, side * (bz + 10.6)), 0.0, 3, false)
		for i in 6:
			var z := -15.75 + float(i) * 6.3
			_bd_stack(root, Vector3(side * (bx + 2.7), 0, z), 90.0,
				heights_a[i + 1] if side < 0.0 else heights_a[7 - i], false)
		for i in 5:
			var z := -12.6 + float(i) * 6.3
			_bd_stack(root, Vector3(side * (bx + 5.9), 0, z), 90.0,
				heights_b[i + 1] if side < 0.0 else heights_b[6 - i], false)
		for z in [-12.6, 0.0, 12.6]:
			_bd_stack(root, Vector3(side * (bx + 9.4), 0, z), 90.0, 3, false)
	# Corner stacks close the ring where the rows meet.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_bd_stack(root, Vector3(sx * (bx + 3.6), 0, sz * (bz + 2.7)), 0.0, 3, false)
	# --- Warehouses + distant port blocks.
	_bd_warehouse(root, Vector3(12, 0, -bz - 22.0), 0.0, Vector3(44, 9, 13))
	_bd_warehouse(root, Vector3(-12, 0, bz + 23.0), 180.0, Vector3(40, 8, 12))
	_bd_warehouse(root, Vector3(bx + 19.0, 0, 6), -90.0, Vector3(34, 8.5, 12))
	_bd_warehouse(root, Vector3(-bx - 20.0, 0, -14), 90.0, Vector3(28, 7, 11))
	var far_mat := _concrete_mat(Color(0.32, 0.37, 0.47))
	for spec in [
			[Vector3(-34, 7, -62), Vector3(26, 14, 12)],
			[Vector3(2, 9, -64), Vector3(30, 18, 12)],
			[Vector3(38, 6, -60), Vector3(22, 12, 12)],
			[Vector3(-30, 6, 62), Vector3(24, 12, 12)],
			[Vector3(8, 8, 64), Vector3(28, 16, 12)],
			[Vector3(64, 7, -20), Vector3(12, 14, 28)],
			[Vector3(-64, 8, 16), Vector3(12, 16, 30)]]:
		_bd_box(root, "BackdropFarBlock", spec[0], spec[1], far_mat)
		_bd_box(root, "BackdropFarRoof",
			spec[0] + Vector3(0, spec[1].y / 2.0 + 0.15, 0),
			Vector3(spec[1].x + 0.4, 0.3, spec[1].z + 0.4),
			_steel_mat(Color(0.42, 0.46, 0.52), true))
	# --- Gantry cranes: NW crane booms over the north rows with a
	# container on the spreader; SE crane answers it. Silhouettes
	# against the sky from every lane, like the reference.
	_bd_crane(root, Vector3(-19, 0, -bz - 17.0), 1.0, 1.0, true)
	_bd_crane(root, Vector3(21, 0, bz + 18.0), -1.0, 0.88, false)
	# --- Light masts outside the corners.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_bd_mast(root, Vector3(sx * (bx + 7.0), 0, sz * (bz + 7.0)))
	if int(map_def.get("id", 0)) == 0:
		_add_props(root)

## Warehouse block: concrete walls, shallow pitched steel roof,
## roller doors + window strip on the yard face, parapet. Local +Z
## is the yard face; rot_deg turns it to face the arena.
func _bd_warehouse(root: Node3D, pos: Vector3, rot_deg: float,
		size: Vector3) -> void:
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot_deg))
	var wall_mat := _concrete_mat(Color(0.44, 0.50, 0.64))
	var roof_mat := _steel_mat(Color(0.34, 0.38, 0.44), true)
	var door_mat := _steel_mat(Color(0.30, 0.34, 0.40), true)
	_bd_shadow(root, pos + Vector3(0, 0.015, 0),
		Vector2(size.x + 3.0, size.z + 3.0), rot_deg)
	_bd_box(root, "Warehouse", pos + Vector3(0, size.y / 2.0, 0), size,
		wall_mat, rot_deg)
	# Plinth + parapet bands.
	_bd_box(root, "WarehousePlinth", pos + Vector3(0, 0.4, 0),
		Vector3(size.x + 0.2, 0.8, size.z + 0.2),
		_concrete_mat(Color(0.34, 0.37, 0.44)), rot_deg)
	_bd_box(root, "WarehouseParapet", pos + Vector3(0, size.y + 0.18, 0),
		Vector3(size.x + 0.3, 0.36, size.z + 0.3), wall_mat, rot_deg)
	# Pitched roof: two slabs meeting at a ridge.
	for s in [-1.0, 1.0]:
		var slab_at: Vector3 = pos + basis_y * Vector3(0, size.y + 0.85,
			s * size.z * 0.24)
		var slab := _bd_box(root, "WarehouseRoof", slab_at,
			Vector3(size.x + 0.6, 0.18, size.z * 0.56), roof_mat, rot_deg)
		slab.rotation = Vector3(deg_to_rad(-s * 10.0), deg_to_rad(rot_deg), 0.0)
	# Roller doors with lintels on the yard face.
	var doors := maxi(2, int(size.x / 9.0))
	for i in doors:
		var lx := -size.x / 2.0 + size.x * (float(i) + 0.5) / float(doors)
		var door_at: Vector3 = pos + basis_y * Vector3(lx, 2.5, size.z / 2.0 + 0.06)
		_bd_box(root, "WarehouseDoor", door_at, Vector3(4.6, 5.0, 0.12),
			door_mat, rot_deg)
		var lintel_at: Vector3 = pos + basis_y * Vector3(lx, 5.25, size.z / 2.0 + 0.1)
		_bd_box(root, "WarehouseLintel", lintel_at, Vector3(5.0, 0.5, 0.2),
			wall_mat, rot_deg)
	# Window strip under the parapet.
	var win_at: Vector3 = pos + basis_y * Vector3(0, size.y - 1.1, size.z / 2.0 + 0.05)
	_bd_box(root, "WarehouseWindows", win_at, Vector3(size.x * 0.9, 0.9, 0.1),
		door_mat, rot_deg)

## Original gantry crane from merged boxes/beams: four legs with
## X-braced sides, portal beams, truss boom toward the yard
## (toward = +1 booms toward +Z), A-frame tower with tie rods,
## machinery house, trolley, cables, spreader, optional suspended
## container. Steel family, shadow OFF — one existing merged draw.
func _bd_crane(root: Node3D, centre: Vector3, toward: float, s: float,
		loaded: bool) -> void:
	var steel := _steel_mat(Color(0.55, 0.60, 0.68), true)
	var accent := _tint_mat(0) # rust spreader/trolley
	_bd_shadow(root, centre + Vector3(0, 0.015, 0), Vector2(18, 12), 0.0)
	# Local point: lx lateral, ly up, lz toward the yard.
	var leg_x := 7.0
	var leg_z := 4.0
	var leg_h := 15.0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var foot := centre + Vector3(sx * leg_x * s, 0, toward * sz * leg_z * s)
			_bd_box(root, "CraneFoot", foot + Vector3(0, 0.2, 0),
				Vector3(1.7, 0.4, 1.7), _concrete_mat(Color(0.44, 0.47, 0.54)))
			_bd_box(root, "CraneLeg", foot + Vector3(0, leg_h * s / 2.0, 0),
				Vector3(0.55, leg_h * s, 0.55), steel)
		# X-brace on each side frame.
		var a := centre + Vector3(sx * leg_x * s, 0.6 * s, toward * -leg_z * s)
		var b := centre + Vector3(sx * leg_x * s, (leg_h - 0.6) * s, toward * leg_z * s)
		var c := centre + Vector3(sx * leg_x * s, 0.6 * s, toward * leg_z * s)
		var d := centre + Vector3(sx * leg_x * s, (leg_h - 0.6) * s, toward * -leg_z * s)
		_bd_beam(root, a, b, 0.22, steel)
		_bd_beam(root, c, d, 0.22, steel)
	# Back-face brace (yard face stays open portal).
	_bd_beam(root,
		centre + Vector3(-leg_x * s, 1.0 * s, toward * -leg_z * s),
		centre + Vector3(leg_x * s, (leg_h - 1.0) * s, toward * -leg_z * s), 0.22, steel)
	_bd_beam(root,
		centre + Vector3(leg_x * s, 1.0 * s, toward * -leg_z * s),
		centre + Vector3(-leg_x * s, (leg_h - 1.0) * s, toward * -leg_z * s), 0.22, steel)
	# Portal top beams.
	for sz in [-1.0, 1.0]:
		_bd_box(root, "CraneBeam",
			centre + Vector3(0, leg_h * s, toward * sz * leg_z * s),
			Vector3((leg_x * 2.0 + 0.8) * s, 0.7, 0.7), steel)
	for sx in [-1.0, 1.0]:
		_bd_box(root, "CraneBeam",
			centre + Vector3(sx * leg_x * s, leg_h * s, 0),
			Vector3(0.7, 0.7, (leg_z * 2.0 + 0.8) * s), steel)
	# Truss boom: twin lower chords + single top chord, verticals
	# and diagonals between them.
	var boom_y := (leg_h + 0.8) * s
	var top_y := (leg_h + 2.8) * s
	for sx in [-1.0, 1.0]:
		_bd_box(root, "CraneBoom",
			centre + Vector3(sx * 1.3 * s, boom_y, toward * 3.5 * s),
			Vector3(0.45, 0.45, 25.0 * s), steel)
	_bd_box(root, "CraneBoomTop",
		centre + Vector3(0, top_y, toward * 3.5 * s),
		Vector3(0.35, 0.35, 19.0 * s), steel)
	var tz := -5.5
	while tz <= 12.5:
		for sx in [-1.0, 1.0]:
			_bd_beam(root,
				centre + Vector3(sx * 1.3 * s, boom_y, toward * tz * s),
				centre + Vector3(0, top_y, toward * tz * s), 0.16, steel)
			_bd_beam(root,
				centre + Vector3(sx * 1.3 * s, boom_y, toward * tz * s),
				centre + Vector3(0, top_y, toward * (tz + 3.0) * s), 0.13, steel)
		tz += 3.0
	# A-frame tower + tie rods to boom tip + back stays.
	var apex := centre + Vector3(0, (leg_h + 6.0) * s, toward * -2.0 * s)
	for sx in [-1.0, 1.0]:
		_bd_beam(root,
			centre + Vector3(sx * 5.0 * s, leg_h * s, toward * -2.0 * s),
			apex, 0.34, steel)
		_bd_beam(root, apex,
			centre + Vector3(sx * 1.3 * s, boom_y + 0.4, toward * 15.5 * s),
			0.12, steel)
		_bd_beam(root, apex,
			centre + Vector3(sx * 6.0 * s, leg_h * s, toward * -8.0 * s),
			0.12, steel)
	# Machinery house behind the tower.
	_bd_box(root, "CraneHouse",
		centre + Vector3(0, (leg_h + 1.6) * s, toward * -6.0 * s),
		Vector3(5.0 * s, 2.6 * s, 5.5 * s), _tint_mat(4))
	_bd_box(root, "CraneHouseRoof",
		centre + Vector3(0, (leg_h + 3.05) * s, toward * -6.0 * s),
		Vector3(5.4 * s, 0.3, 5.9 * s), steel)
	# Trolley, cab, cables, spreader (+ suspended container).
	var trolley_z := toward * 10.0 * s
	_bd_box(root, "CraneTrolley",
		centre + Vector3(0, boom_y - 0.7, trolley_z),
		Vector3(3.2 * s, 0.8, 2.2 * s), accent)
	_bd_box(root, "CraneCab",
		centre + Vector3(1.9 * s, boom_y - 1.9, trolley_z),
		Vector3(1.4, 1.6, 1.4), _tint_mat(4))
	var spreader_y := 11.0 * s
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_bd_beam(root,
				centre + Vector3(sx * 2.6 * s, boom_y - 1.1, trolley_z + sz * 0.9 * s),
				centre + Vector3(sx * 2.6 * s, spreader_y + 0.25, trolley_z + sz * 0.9 * s),
				0.07, steel)
	_bd_box(root, "CraneSpreader",
		centre + Vector3(0, spreader_y, trolley_z),
		Vector3(6.2 * s, 0.45, 2.4 * s), accent)
	if loaded:
		var load := _mesh_instance(root, "CraneLoad", container_mesh(),
			_tint_mat(2),
			centre + Vector3(0, spreader_y - 1.55, trolley_z), 0.0)
		load.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Tall yard light mast outside the walls: tapered pole, head frame
## with four lamp housings. Steel family, shadow OFF.
func _bd_mast(root: Node3D, pos: Vector3) -> void:
	var steel := _steel_mat(Color(0.55, 0.60, 0.68), true)
	_bd_shadow(root, pos + Vector3(0, 0.015, 0), Vector2(2.4, 2.4), 0.0)
	_bd_box(root, "MastBase", pos + Vector3(0, 0.3, 0), Vector3(0.9, 0.6, 0.9),
		_concrete_mat(Color(0.44, 0.47, 0.54)))
	var pole := CylinderMesh.new()
	pole.top_radius = 0.09
	pole.bottom_radius = 0.16
	pole.height = 12.0
	pole.radial_segments = 8
	var pole_mi := _mesh_instance(root, "LightMast", pole, steel,
		pos + Vector3(0, 6.0, 0), 0.0)
	pole_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bd_box(root, "MastHead", pos + Vector3(0, 12.1, 0), Vector3(1.7, 0.14, 0.14), steel)
	_bd_box(root, "MastHead", pos + Vector3(0, 12.1, 0), Vector3(0.14, 0.14, 1.7), steel)
	for dx in [-0.65, 0.65]:
		for dz in [-0.65, 0.65]:
			_bd_box(root, "MastLamp", pos + Vector3(dx, 11.92, dz),
				Vector3(0.42, 0.16, 0.42), _tint_mat(4))

## --- Inside prop density -------------------------------------------
## Clusters hug walls/container faces in dead pockets; every spot is
## listed once and mirrored 180 degrees (rotational fairness, same
## as the layout). Visual only, no collision: depth is kept <=0.95 m
## against the face so lanes, connectors, doors and spawns stay
## clear. Cast-shadow ON to merge with layout cover groups; contact
## shadow quad under each cluster grounds it.
func _add_props(root: Node3D) -> void:
	# [kind, pos, rot_deg] — pos is the cluster centre on the ground.
	var spots := [
		["crates", Vector3(-18.5, 0, -17.35), 0.0], # north wall
		["barrels", Vector3(-9.5, 0, -17.45), 0.0], # north wall
		["sandbags", Vector3(3.5, 0, -17.4), 0.0], # north wall
		["pallet", Vector3(14.5, 0, -17.35), 0.0], # north wall
		["blocks", Vector3(21.0, 0, -17.5), 0.0], # north wall, east end
		["barrels", Vector3(-27.45, 0, -10.0), 90.0], # west wall, between spawns
		["crates", Vector3(-27.4, 0, 3.0), 90.0], # west wall
		["pallet", Vector3(-26.7, 0, -17.2), 0.0], # NW corner pocket
		["sandbags", Vector3(1.85, 0, -17.4), 90.0], # flank block / wall pocket
		["crates", Vector3(-9.3, 0, -8.65), 0.0], # divider north face
		["barrels", Vector3(-20.7, 0, -13.6), 90.0], # spawn screen inner face
		["pallet", Vector3(-3.4, 0, -2.0), 0.0], # tunnel north wall, west end
		["blocks", Vector3(-15.1, 0, -9.75), 0.0], # connector barrier corner
		["sandbags", Vector3(-17.9, 0, -4.9), 90.0], # shoulder block west face
		["pallet", Vector3(-3.5, 0, -17.35), 0.0], # north wall, centre-west
		["barrels", Vector3(8.5, 0, -17.45), 0.0], # north wall, centre-east
		["sandbags", Vector3(-27.4, 0, -3.0), 90.0], # west wall, between spawns
	]
	for spot in spots:
		_prop_cluster(root, String(spot[0]), spot[1], float(spot[2]))
		var p: Vector3 = spot[1]
		_prop_cluster(root, String(spot[0]), Vector3(-p.x, 0, -p.z),
			float(spot[2]) + 180.0)

func _prop_cluster(root: Node3D, kind: String, pos: Vector3,
		rot_deg: float) -> void:
	_bd_shadow(root, pos + Vector3(0, 0.02, 0), Vector2(2.3, 1.7), rot_deg)
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot_deg))
	match kind:
		"crates":
			_prop_crate(root, pos + basis_y * Vector3(-0.45, 0, 0), rot_deg, 0.95)
			_prop_crate(root, pos + basis_y * Vector3(0.5, 0, 0.08), rot_deg + 6.0, 0.8)
			_prop_crate(root, pos + basis_y * Vector3(-0.42, 0.95, 0), rot_deg - 9.0, 0.7)
		"barrels":
			var tints := [4, 2, 0]
			var offs := [Vector3(-0.36, 0, -0.1), Vector3(0.34, 0, -0.16),
				Vector3(0.02, 0, 0.34)]
			for i in 3:
				_prop_barrel(root, pos + basis_y * offs[i], tints[i])
		"sandbags":
			var bag_mat := _concrete_mat(Color(0.52, 0.58, 0.54))
			var rows := [4, 3, 3, 2]
			for r in rows.size():
				var n: int = rows[r]
				for i in n:
					var lx := (float(i) - float(n - 1) / 2.0) * 0.62
					var jitter := float((r * 7 + i * 3) % 5 - 2) * 2.5
					_bd_box(root, "Sandbag",
						pos + basis_y * Vector3(lx, 0.11 + float(r) * 0.2,
							float(r % 2) * 0.08 - 0.04),
						Vector3(0.66, 0.21, 0.44), bag_mat,
						rot_deg + jitter, false)
		"pallet":
			_prop_pallet(root, pos, rot_deg)
			# Tarp-covered stack on the pallet.
			var tarp_mat := _concrete_mat(Color(0.50, 0.58, 0.60))
			_bd_box(root, "TarpStack", pos + Vector3(0, 0.58, 0),
				Vector3(1.25, 0.72, 1.0), tarp_mat, rot_deg, false)
			var top := _bd_box(root, "TarpTop", pos + Vector3(0, 1.0, 0),
				Vector3(1.3, 0.14, 0.72), tarp_mat, rot_deg, false)
			top.rotation = Vector3(deg_to_rad(9.0), deg_to_rad(rot_deg), 0.0)
			_prop_barrel(root, pos + basis_y * Vector3(0.95, 0, 0.25), 1)
		"blocks":
			var block_mat := _concrete_mat(Color(0.52, 0.57, 0.70))
			_bd_box(root, "ConcreteBlock", pos + basis_y * Vector3(-0.42, 0.26, 0),
				Vector3(0.8, 0.52, 0.55), block_mat, rot_deg, false)
			_bd_box(root, "ConcreteBlock", pos + basis_y * Vector3(0.42, 0.26, 0.04),
				Vector3(0.8, 0.52, 0.55), block_mat, rot_deg + 4.0, false)
			_bd_box(root, "ConcreteBlock", pos + basis_y * Vector3(0.0, 0.78, 0),
				Vector3(0.8, 0.52, 0.55), block_mat, rot_deg - 5.0, false)

## Wood crate with corner posts + top rails (built-box read, same
## language as layout crates). Wood family, cast-shadow ON.
func _prop_crate(root: Node3D, pos: Vector3, rot_deg: float,
		size: float) -> void:
	var wood := _tint_mat(6)
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot_deg))
	_bd_box(root, "PropCrate", pos + Vector3(0, size / 2.0, 0),
		Vector3(size, size, size * 0.85), wood, rot_deg, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_bd_box(root, "PropCratePost",
				pos + basis_y * Vector3(sx * (size / 2.0 - 0.03), size / 2.0,
					sz * (size * 0.425 - 0.03)),
				Vector3(0.11, size, 0.11), wood, rot_deg, false)
	for sz in [-1.0, 1.0]:
		_bd_box(root, "PropCrateRail",
			pos + basis_y * Vector3(0, size - 0.05, sz * (size * 0.425 - 0.03)),
			Vector3(size + 0.03, 0.1, 0.11), wood, rot_deg, false)

## Steel drum with two rolled band rings (cylinder bands, not torus
## — a torus ring costs ~216 tris, a band ~48).
func _prop_barrel(root: Node3D, pos: Vector3, tint: int) -> void:
	var mat := _tint_mat(tint)
	_bd_cyl(root, "PropBarrel", pos + Vector3(0, 0.45, 0), 0.3, 0.9, mat, false, 10)
	for ry in [0.26, 0.64]:
		_bd_cyl(root, "PropBarrelBand", pos + Vector3(0, ry, 0), 0.318, 0.07,
			mat, false, 10)

## Wood pallet: five deck slats on three bearers.
func _prop_pallet(root: Node3D, pos: Vector3, rot_deg: float) -> void:
	var wood := _tint_mat(6)
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot_deg))
	for i in 5:
		var lz := -0.48 + float(i) * 0.24
		_bd_box(root, "PalletSlat", pos + basis_y * Vector3(0, 0.16, lz),
			Vector3(1.35, 0.045, 0.17), wood, rot_deg, false)
	for lx in [-0.55, 0.0, 0.55]:
		_bd_box(root, "PalletBearer", pos + basis_y * Vector3(lx, 0.07, 0),
			Vector3(0.14, 0.14, 1.1), wood, rot_deg, false)

## Perimeter finish (visual redo C): weathered grey concrete read —
## light cap + dark coping, panel pilasters and a horizontal seam on
## BOTH faces (overview sees the outer face), dark grime plinth at
## the base inside and out, corner pillars, and a denser fence
## (posts + 3 rails + vertical wires) above the cap. Reference: grey
## grime-based wall with chain-link above. Existing material
## families only, cast-shadow OFF like the old detail pass, so the
## merged draw count does not move. Visual only: wall collision and
## height are _add_perimeter's, unchanged.
func _perimeter_detail(root: Node3D) -> void:
	# Tints are blue-weighted to cancel the warm concrete albedo
	# (see _add_perimeter): cap reads light grey, plinth near-black
	# grime, seam a dark panel line.
	var cap_mat := _concrete_mat(Color(0.68, 0.76, 0.98))
	var grime_mat := _concrete_mat(Color(0.34, 0.37, 0.44))
	var steel := _steel_mat(Color(0.55, 0.60, 0.68), true)
	var h := _perimeter_h
	var bx := _bounds.x
	var bz := _bounds.y
	# Cap slab overhanging both faces + dark coping strip the fence
	# posts sit in.
	var caps := [
		[Vector3(0, h + 0.07, -bz - 0.3), Vector3(bx * 2 + 1.6, 0.14, 1.0)],
		[Vector3(0, h + 0.07, bz + 0.3), Vector3(bx * 2 + 1.6, 0.14, 1.0)],
		[Vector3(-bx - 0.3, h + 0.07, 0), Vector3(1.0, 0.14, bz * 2 + 0.6)],
		[Vector3(bx + 0.3, h + 0.07, 0), Vector3(1.0, 0.14, bz * 2 + 0.6)],
	]
	for spec in caps:
		_bd_box(root, "WallCap", spec[0], spec[1], cap_mat)
		var coping: Vector3 = spec[1]
		coping.y = 0.06
		coping.x = coping.x if coping.x > coping.z else 0.5
		coping.z = coping.z if coping.z > spec[1].x else 0.5
		_bd_box(root, "WallCoping", spec[0] + Vector3(0, 0.1, 0), coping, grime_mat)
	# Grime plinth + panel seam, inner and outer faces. The plinth
	# is 8 cm proud of the wall face: it grounds the wall in the
	# asphalt (no dynamic shadows to do it) and hides the wall/
	# ground seam. Inner protrusion is visual only, below knee
	# height against the wall line.
	for side in [-1.0, 1.0]:
		_bd_box(root, "WallPlinth", Vector3(0, 0.31, side * (bz - 0.04)),
			Vector3(bx * 2 + 0.6, 0.62, 0.08), grime_mat)
		_bd_box(root, "WallPlinth", Vector3(0, 0.31, side * (bz + 0.64)),
			Vector3(bx * 2 + 1.2, 0.62, 0.08), grime_mat)
		_bd_box(root, "WallPlinth", Vector3(side * (bx - 0.04), 0.31, 0),
			Vector3(0.08, 0.62, bz * 2), grime_mat)
		_bd_box(root, "WallPlinth", Vector3(side * (bx + 0.64), 0.31, 0),
			Vector3(0.08, 0.62, bz * 2 + 1.2), grime_mat)
		_bd_box(root, "WallSeam", Vector3(0, h * 0.58, side * (bz - 0.02)),
			Vector3(bx * 2 + 0.6, 0.07, 0.04), grime_mat)
		_bd_box(root, "WallSeam", Vector3(0, h * 0.58, side * (bz + 0.62)),
			Vector3(bx * 2 + 1.2, 0.07, 0.04), grime_mat)
		_bd_box(root, "WallSeam", Vector3(side * (bx - 0.02), h * 0.58, 0),
			Vector3(0.04, 0.07, bz * 2), grime_mat)
		_bd_box(root, "WallSeam", Vector3(side * (bx + 0.62), h * 0.58, 0),
			Vector3(0.04, 0.07, bz * 2 + 1.2), grime_mat)
	# Pilasters every 4 m on both faces: panel rhythm so the long
	# walls read as cast concrete panels, not one flat slab.
	var pil := Vector3(0.36, h, 0.1)
	var px := -bx + 2.0
	while px < bx - 1.0:
		for side in [-1.0, 1.0]:
			_bd_box(root, "WallPilaster", Vector3(px, h / 2.0, side * (bz - 0.05)), pil, cap_mat)
			_bd_box(root, "WallPilaster", Vector3(px, h / 2.0, side * (bz + 0.65)), pil, cap_mat)
		px += 4.0
	var pz := -bz + 2.0
	while pz < bz - 1.0:
		for side in [-1.0, 1.0]:
			_bd_box(root, "WallPilaster", Vector3(side * (bx - 0.05), h / 2.0, pz), pil, cap_mat, 90.0)
			_bd_box(root, "WallPilaster", Vector3(side * (bx + 0.65), h / 2.0, pz), pil, cap_mat, 90.0)
		pz += 4.0
	# Corner pillars: slightly taller than the wall, capped — the
	# yard corners read as built gate posts from inside and out.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var at := Vector3(sx * (bx + 0.3), 0.0, sz * (bz + 0.3))
			_bd_box(root, "WallCorner", at + Vector3(0, (h + 0.55) / 2.0, 0),
				Vector3(0.95, h + 0.55, 0.95), cap_mat, 0.0, false)
			_bd_box(root, "WallCornerCap", at + Vector3(0, h + 0.62, 0),
				Vector3(1.15, 0.16, 1.15), grime_mat)
	# Fence above the cap: posts every 2.8 m, three rails, vertical
	# wires every 1.4 m — at yard distance this reads as the
	# reference chain-link without a transparent texture or a new
	# material. ~190 thin boxes, ~2.3k tris, one merged steel draw.
	var post := Vector3(0.09, 1.3, 0.09)
	var wire := Vector3(0.025, 1.18, 0.025)
	var fx := -bx - 0.3
	while fx <= bx + 0.31:
		for side in [-1.0, 1.0]:
			_bd_box(root, "FencePost", Vector3(fx, h + 0.72, side * (bz + 0.3)), post, steel)
		fx += 2.8
	var fz := -bz - 0.3
	while fz <= bz + 0.31:
		for side in [-1.0, 1.0]:
			_bd_box(root, "FencePost", Vector3(side * (bx + 0.3), h + 0.72, fz), post, steel)
		fz += 2.8
	fx = -bx + 0.4
	while fx < bx:
		for side in [-1.0, 1.0]:
			_bd_box(root, "FenceWire", Vector3(fx, h + 0.68, side * (bz + 0.3)), wire, steel)
		fx += 1.4
	fz = -bz + 0.4
	while fz < bz:
		for side in [-1.0, 1.0]:
			_bd_box(root, "FenceWire", Vector3(side * (bx + 0.3), h + 0.68, fz), wire, steel)
		fz += 1.4
	for ry in [h + 0.38, h + 0.8, h + 1.22]:
		_bd_box(root, "FenceRail", Vector3(0, ry, -bz - 0.3), Vector3(bx * 2 + 0.6, 0.045, 0.045), steel)
		_bd_box(root, "FenceRail", Vector3(0, ry, bz + 0.3), Vector3(bx * 2 + 0.6, 0.045, 0.045), steel)
		_bd_box(root, "FenceRail", Vector3(-bx - 0.3, ry, 0), Vector3(0.045, 0.045, bz * 2 + 0.6), steel)
		_bd_box(root, "FenceRail", Vector3(bx + 0.3, ry, 0), Vector3(0.045, 0.045, bz * 2 + 0.6), steel)
	# Grime wash bleeding up from the plinth line (the plinth
	# covers the old base band; this sits just above it).
	# visual3: segmented soft washes — one 56 m stretched atlas
	# oil quad speckled; segments also break the uniform band.
	for seg_i in 8:
		var fx2 := -bx + (float(seg_i) + 0.5) * (bx * 2.0 / 8.0)
		_add_soft_wash(root, Vector3(fx2, 0.88, -bz + 0.02), 0.0,
			bx * 2.0 / 8.0 + 0.6, 0.62)
		_add_soft_wash(root, Vector3(-fx2, 0.88, bz - 0.02), 180.0,
			bx * 2.0 / 8.0 + 0.6, 0.62)
	for seg_i in 6:
		var fz2 := -bz + (float(seg_i) + 0.5) * (bz * 2.0 / 6.0)
		_add_soft_wash(root, Vector3(-bx + 0.02, 0.88, fz2), 90.0,
			bz * 2.0 / 6.0 + 0.6, 0.62)
		_add_soft_wash(root, Vector3(bx - 0.02, 0.88, -fz2), -90.0,
			bz * 2.0 / 6.0 + 0.6, 0.62)

## Static merge (Patrick 2026-12-19 FPS hunt): the arena was ~130
## draw calls of individual containers/ribs/barrels/skyline stacks
## before characters, viewmodel or HUD. Every static MeshInstance
## is baked into one ArrayMesh per (material, shadow-flag) — the
## whole map becomes ~15 draws. Map tris are ~40k total, so losing
## per-object frustum culling costs less vertex work than 100+
## draw-call submissions on a 2019 phone CPU. Collision bodies,
## footprints and navmesh are untouched (separate nodes).
func _merge_static(root: Node3D) -> void:
	var groups: Dictionary = {} # key -> {tool, mat, shadow}
	var victims: Array[MeshInstance3D] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.name == "BakedLighting":
			continue
		# World transform relative to arena root (identity chain in
		# practice, but walk parents so nested dressing GLBs work
		# even before the arena enters the tree).
		var xf := mi.transform
		var parent := mi.get_parent()
		while parent != null and parent != root:
			if parent is Node3D:
				xf = (parent as Node3D).transform * xf
			parent = parent.get_parent()
		for surf in mi.mesh.get_surface_count():
			var mat := mi.get_surface_override_material(surf)
			if mat == null:
				mat = mi.mesh.surface_get_material(surf)
			# B2 tint bake: materials tagged tint_bake_group differ
			# only by albedo tint — bake the tint into vertex colours
			# and merge the whole family into one draw per shadow flag.
			var bake_group := ""
			if mat != null and mat.has_meta("tint_bake_group"):
				bake_group = String(mat.get_meta("tint_bake_group"))
			var key := "%s|%d" % [("bake:" + bake_group) if bake_group != ""
				else (str(mat.get_instance_id()) if mat != null else "none"),
				int(mi.cast_shadow)]
			if not groups.has(key):
				if bake_group != "" and mat is StandardMaterial3D:
					var shared := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					shared.albedo_color = Color.WHITE
					shared.vertex_color_use_as_albedo = true
					# Tiering strips normal/rough maps off registered
					# PBR mats; the shared steel mat must tier too.
					GraphicsAAA.register_pbr_material(shared)
					groups[key] = {"arrays": _empty_arrays(), "mat": shared,
						"shadow": mi.cast_shadow}
				else:
					var tool := SurfaceTool.new()
					tool.begin(Mesh.PRIMITIVE_TRIANGLES)
					if mat != null:
						tool.set_material(mat)
					groups[key] = {"tool": tool, "shadow": mi.cast_shadow}
			if bake_group != "" and mat is StandardMaterial3D:
				_append_tinted(groups[key]["arrays"], mi.mesh, surf, xf,
					(mat as StandardMaterial3D).albedo_color)
			else:
				(groups[key]["tool"] as SurfaceTool).append_from(mi.mesh, surf, xf)
		victims.append(mi)
	for mi in victims:
		mi.get_parent().remove_child(mi)
		mi.free()
	var merged := 0
	for key in groups:
		var mesh: ArrayMesh
		if groups[key].has("arrays"):
			mesh = ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
				groups[key]["arrays"])
			mesh.surface_set_material(0, groups[key]["mat"])
		else:
			mesh = (groups[key]["tool"] as SurfaceTool).commit()
		if mesh == null:
			continue
		var out := MeshInstance3D.new()
		out.name = "MergedStatic_%d" % merged
		out.mesh = mesh
		out.cast_shadow = groups[key]["shadow"]
		root.add_child(out)
		merged += 1
	print("[ArenaNeon] static merge: %d meshes -> %d draws" % [victims.size(), merged])

static func _empty_arrays() -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array()
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray()
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array()
	return arrays

## Append one surface with `tint` baked into vertex colours (B2).
## Manual array merge preserving source verts/tris exactly
## (verified: merged vertex total identical, 63,520). Note the old
## SurfaceTool path reported 2,232 fewer tris than source — barrel/
## pole cylinder tris it dropped are restored by this path.
## Build-time only.
static func _append_tinted(dst: Array, mesh: Mesh, surf: int,
		xf: Transform3D, tint: Color) -> void:
	var src := mesh.surface_get_arrays(surf)
	var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var normals = src[Mesh.ARRAY_NORMAL]
	var tangents = src[Mesh.ARRAY_TANGENT]
	var colors = src[Mesh.ARRAY_COLOR]
	var uvs = src[Mesh.ARRAY_TEX_UV]
	var index = src[Mesh.ARRAY_INDEX]
	var d_verts: PackedVector3Array = dst[Mesh.ARRAY_VERTEX]
	var d_normals: PackedVector3Array = dst[Mesh.ARRAY_NORMAL]
	var d_tangents: PackedFloat32Array = dst[Mesh.ARRAY_TANGENT]
	var d_colors: PackedColorArray = dst[Mesh.ARRAY_COLOR]
	var d_uvs: PackedVector2Array = dst[Mesh.ARRAY_TEX_UV]
	var d_index: PackedInt32Array = dst[Mesh.ARRAY_INDEX]
	var base := d_verts.size()
	var normal_xf := xf.basis.inverse().transposed()
	for i in verts.size():
		d_verts.append(xf * verts[i])
		if normals != null:
			d_normals.append((normal_xf * (normals as PackedVector3Array)[i]).normalized())
		else:
			d_normals.append(Vector3.UP)
		if tangents != null:
			var tg := tangents as PackedFloat32Array
			var t3 := (xf.basis * Vector3(tg[i * 4], tg[i * 4 + 1], tg[i * 4 + 2])).normalized()
			d_tangents.append_array(PackedFloat32Array([t3.x, t3.y, t3.z, tg[i * 4 + 3]]))
		else:
			d_tangents.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 1.0]))
		d_colors.append(tint * (colors as PackedColorArray)[i] if colors != null else tint)
		d_uvs.append((uvs as PackedVector2Array)[i] if uvs != null else Vector2.ZERO)
	if index != null:
		for idx in index as PackedInt32Array:
			d_index.append(base + idx)
	else:
		for i in verts.size():
			d_index.append(base + i)
	dst[Mesh.ARRAY_VERTEX] = d_verts
	dst[Mesh.ARRAY_NORMAL] = d_normals
	dst[Mesh.ARRAY_TANGENT] = d_tangents
	dst[Mesh.ARRAY_COLOR] = d_colors
	dst[Mesh.ARRAY_TEX_UV] = d_uvs
	dst[Mesh.ARRAY_INDEX] = d_index

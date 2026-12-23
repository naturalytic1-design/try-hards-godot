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
##   (z = 0, open wet-concrete lane, layout-twin-dec23), south flank
##   (z ~ +14). Divider container bands at z = +/-7 separate them.
## - THREE CONNECTORS north-south at x ~ -13, 0, +13: gaps in
##   both divider bands, so every lane can flank into the next.
##   Tall containers in the centre lane at x = +/-13 and staggered
##   low cover at every junction cap eye-height sightlines.
## - CENTRE CONTROL (layout-exact-dec23): open wet apron matching
##   Patrick's reference frame — dark blue stack close left
##   (cropped), single rust box set back mid-left, grey centre
##   block, cream box + orange stack right behind a jersey row
##   (right only; no symmetric left row/corridor halves).
##   Divider stacks at (-7.5,-6.5) / (7.5,6.5), angled 18 deg
##   so their lane faces read from the apron, are the high
##   ground (ladders on lane faces).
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
	{"name": "DivN_W", "pos": Vector3(-7.5, 1.3, -6.5), "size": Vector3(6.1, 2.6, 2.44), "rot": 18.0, "kind": "solid", "visual": "container", "tint": 1},
	{"name": "DivN_WTop", "pos": Vector3(-7.5, 3.9, -6.5), "size": Vector3(6.1, 2.6, 2.44), "rot": 18.0, "kind": "overhead", "visual": "container", "tint": 1},
	{"name": "DivN_E", "pos": Vector3(10.8, 1.3, -12.0), "size": Vector3(6.1, 2.6, 2.44), "rot": -18.0, "kind": "solid", "visual": "container", "tint": 0},
	{"name": "DivS_W", "pos": Vector3(-10.8, 1.3, 12.0), "size": Vector3(6.1, 2.6, 2.44), "rot": -18.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "DivS_E", "pos": Vector3(7.5, 1.3, 6.5), "size": Vector3(6.1, 2.6, 2.44), "rot": 18.0, "kind": "solid", "visual": "container", "tint": 3},
	{"name": "DivS_ETop", "pos": Vector3(7.5, 3.9, 6.5), "size": Vector3(6.1, 2.6, 2.44), "rot": 18.0, "kind": "overhead", "visual": "container", "tint": 2},
	{"name": "DivN_WHalf", "pos": Vector3(-17.5, 1.3, -7.0), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "DivN_EHalf", "pos": Vector3(17.5, 1.3, -7.0), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "DivS_WHalf", "pos": Vector3(-17.5, 1.3, 7.0), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "DivS_EHalf", "pos": Vector3(17.5, 1.3, 7.0), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	# --- Centre lane tall blocks at the connector thirds: cap the
	# centre sightline, force the S-turn around their ends.
	{"name": "CentreBlockW", "pos": Vector3(-12.0, 1.3, 0.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "CentreBlockE", "pos": Vector3(12.0, 1.3, 0.0), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 5},
	# --- Flank contest points: half containers mid-flank cap the
	# long flank sightline; fight around them for lane control.
	# BO6 pass: rotated perpendicular — closes the 1.8 m wall-hug lane
	# (54 m sightline) and caps the flank lane itself at centre, so
	# flank fights S-turn around the inner end (z = +/-11.85).
	{"name": "FlankN", "pos": Vector3(0.0, 1.3, -14.9), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "FlankS", "pos": Vector3(0.0, 1.3, 14.9), "size": Vector3(6.1, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 5},
	# --- Centre control (layout-twin-dec23, Patrick: exact
	# reference layout): OPEN wet-concrete centre lane — the
	# container tunnel + roof stack that filled the centre_lane
	# frame are gone. Mid is held by the dark shoulder halves
	# (0, +/-4.6) and dark CentreBlockE/W capping the lane axis;
	# hill/dom point B stays at (0,0,0) on open ground, divider
	# stacks (ladders) are the high ground now.
	# --- Cover rhythm: low barriers / crates / barrels staggered
	# at lane junctions, rotational pairs, ~7 m spacing.
	# Jersey barriers (layout-exact-dec23, Patrick: layout not
	# exactly reference): row in front of the cream/orange stack
	# ONLY (reference right foreground). The rotational twin row
	# in front of the blue stack is deleted — it walled the left
	# foreground and made a symmetric corridor; the reference
	# apron in front of the blue stack is open. This is the one
	# deliberate rotational-symmetry exception (low cover only;
	# test_arena_neon names it). 1.1 m walk gap behind the row,
	# open ends — cover, not a wall.
	# layout-exact2-dec23: row pulled 0.9 m toward the apron and
	# raised to 1.12 m — flush against the cream stack at 1.0 m it
	# read as flat beige boxes, not the reference jersey row.
	{"name": "BarrierJerseyS1", "pos": Vector3(4.69, 0.56, 4.02), "size": Vector3(3.6, 1.12, 0.62), "rot": 18.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "BarrierJerseyS2", "pos": Vector3(8.31, 0.56, 2.84), "size": Vector3(3.6, 1.12, 0.62), "rot": 18.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "BarrierConnNW", "pos": Vector3(-13.0, 1.3, -11.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "BarrierConnSE", "pos": Vector3(13.0, 1.3, 11.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "BarrierConnNE", "pos": Vector3(16.0, 1.3, -11.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "BarrierConnSW", "pos": Vector3(-16.0, 1.3, 11.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "CrateStackNW", "pos": Vector3(-7.0, 0.55, -9.8), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "CrateStackSE", "pos": Vector3(7.0, 0.55, 9.8), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "CrateCentreN", "pos": Vector3(4.6, 0.55, -11.5), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "CrateCentreS", "pos": Vector3(-4.6, 0.55, 11.5), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	# Shoulder blocks (BO6 pass): tall halves in the z=+/-4.5
	# corridors at both connectors + both tunnel mouths — the
	# corridors were 54 m of open eye-height sightline. Gaps left
	# are 1.6-2.5 m S-turns, never a closed route (BFS tested).
	{"name": "ShoulderConnWS", "pos": Vector3(-16.5, 1.3, 3.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "ShoulderConnEN", "pos": Vector3(16.5, 1.3, -3.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "ShoulderConnWN", "pos": Vector3(-16.5, 1.3, -3.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 5},
	{"name": "ShoulderConnES", "pos": Vector3(16.5, 1.3, 3.5), "size": Vector3(3.05, 2.6, 2.44), "rot": 90.0, "kind": "solid", "visual": "container", "tint": 5},
	# layout-exact-dec23: ShoulderCentreS/N halves deleted. They
	# were the dark-blue centre-left / silver centre-right blocks
	# walling the apron into a corridor in centre_lane; the
	# reference centre is open wet concrete. The z=+/-4.5 shoulder
	# sightlines stay capped by ShoulderConn* at the connectors.
	# The x=0 connector is the open apron crossing now (reference):
	# flank blocks cap its mouths, CentreBlockE/W cap the lane
	# axis, spawns stay hidden (test_bo6_map_dec21).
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
	# containers-twin-dec22 (Patrick: containers not same as the
	# reference): muted reference-yard palette -- dark navy, burnt
	# orange with real blue in it, warm cream, rust red, slate,
	# warm grey-brown. The ref-dec22 set x1.55 lift read saturated flat
	# orange/blue cartoon; every hue here is desaturated toward
	# grey/brown and the blue channel is never near zero. Values
	# are target panel albedo / 0.93 (atlas panel mean 0.60 x the
	# 1.55 container lift); backdrop/steel uses multiply the 0.90
	# livery, landing within a few % of the same panel colour.
	# West rust / east navy identity kept. No teal in reference.
	# vibrancy-dec22 (Patrick: too dull vs CODM/WZM ref): richer
	# reference liveries — deep navy, vivid orange, warm cream,
	# rust, steel blue, teal. Saturation lives in the albedo now;
	# grade sat 1.08 only finishes it (no cartoon: values stay
	# weathered, blue channel never zero on warm hues).
	Color(0.36, 0.20, 0.15), # rust red (west identity; layout-exact2-dec23 less bright orange, more rust)
	Color(0.10, 0.20, 0.34), # deep navy rich (vibrancy-balance-dec23, ref blue stack)
	Color(0.68, 0.34, 0.14), # shipping orange vivid (vibrancy-balance-dec23, ref orange stack)
	Color(0.84, 0.77, 0.62), # warm cream (vibrancy-balance-dec23)
	Color(0.19, 0.26, 0.34), # steel blue matte (layout-exact2-dec23 muted backdrop blue)
	Color(0.19, 0.24, 0.26), # dark slate matte (layout-exact2-dec23 darker: grey end container recedes, warehouse reads behind)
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
static var _container_mesh_far: ArrayMesh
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
	_add_cc0_dressing(root)
	_add_ladders(root)
	_add_reverb_zones(root)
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
	# shade-dec22: pitch -55 mostly lit ROOFS (top NdotL 0.82,
	# east shade face 0.33) — the fill was blowing tops while
	# shade sides stayed navy. Pitch -30 puts the bounce on the
	# vertical shade faces (east 0.50 / north 0.71, top 0.50):
	# shade value up, roof fill DOWN, modelling kept.
	fill.rotation = Vector3(deg_to_rad(-30.0), deg_to_rad(145.0), 0.0)
	# texprops: fill was (0.62,0.74,0.95) — that saturated blue
	# is what Patrick saw on every shade side; tint desat alone
	# measured sat 0.81 on the east screens. Fill pulled toward
	# neutral sky grey and lifted so shade value rises instead
	# of shade saturation. Energy up compensates the desat.
	# shade-dec22: cool-neutral bounce (was blue-grey 0.78/0.82/
	# 0.88, now brighter/less blue) so shade reads bounced
	# daylight, not blue void; warmth comes from ambient.
	# shade-dec22 tuning, measured: warm fill @2.15 erased blue
	# identity (sat 0.42->0.02); cool-neutral @1.85 with dead
	# sky ambient gave shade val 0.32/sat 0.23. Ambient colour
	# blend is real now (graphics_aaa), so fill steps down to
	# 1.75 — directional bounce + flat warm ambient together.
	fill.light_color = Color(0.86, 0.91, 0.97) # vibrancy-balance-dec23 cool sky bounce vs warm sun
	fill.light_energy = 1.52 # vibrancy-balance-dec23 shade faces keep colour
	fill.shadow_enabled = false
	root.add_child(fill)
	if int(map_def.get("id", 0)) == 1:
		# visual3 Dry Dock lighting: 4.4 m walls + roofed hall put
		# far more of this map in shade than the open yard - east
		# screens/alley wall rendered near-black navy and the hall
		# ceiling a black void at yard fill levels. Stronger sky
		# fill + a weak upward ground-bounce (no shadows, two
		# shadowless directionals are near-free on the 2019 phone).
		fill.light_energy = 1.52 # vibrancy-balance-dec23: tracks base fill
		var bounce := DirectionalLight3D.new()
		bounce.name = "GroundBounce"
		bounce.rotation = Vector3(deg_to_rad(58.0), deg_to_rad(-35.0), 0.0)
		bounce.light_color = Color(0.72, 0.66, 0.56)
		bounce.light_energy = 0.42
		bounce.shadow_enabled = false
		root.add_child(bounce)
	GraphicsAAA.add_static_gi(root, _gi_blocks(),
		map_def.get("interior_probe", {}))
	_merge_static(root)
	_bake_navmesh(root)

## GraphicsAAA.add_static_gi expects the old Blender-encoded block
## table; convert LAYOUT (Godot) into that encoding.
func _gi_blocks() -> Array:
	var out: Array = []
	for b in _layout:
		if not bool(b.get("gi", true)):
			continue
		# visual3 Dry Dock: roof/awning/cladding/beam/pipe/strip
		# footprints stamped giant hard-edged chevrons across the
		# hall floor, alley and spawn aprons (their hulls are the
		# whole lane). Cover blocks keep their baked shadows.
		if int(map_def.get("id", 0)) == 1 and String(b["visual"]) in \
				["roof", "awning", "cladding", "beam", "pipe", "strip"]:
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
	# Packed ORM (aaa-orm-trim): AO/roughness/metallic-mask from
	# one texture; falls back to the lone roughness map. Registry
	# below captures the pack so Low/Medium drop it whole.
	GraphicsAAA.apply_orm(mat, set_name)
	mat.roughness = rough
	mat.metallic = metallic
	mat.metallic_specular = 0.28 # ground-sky-matte-dec23: painted/concrete matte (was 0.55 glossy barriers)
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
	var mat: StandardMaterial3D
	if desat:
		# cc0-4k-dec23: Poly Haven Corrugated Iron 02 (CC0 4K
		# master out of repo, tools/make_cc0_4k_derivatives.py)
		# luminance albedo tiered 1K/512 + normal 512/256,
		# triplanar at the set's true 2.7 m tile (uv 0.37).
		# Replaces the 512 Container Side livery skin on every
		# steel_desat surface (cladding, tunnel, crane, frames):
		# finer real sheet ribs + rust grime, same tint-bake
		# group, no new draw. Mean matched to the old skin so
		# every livery tint keeps its value.
		mat = _cc0_pbr_mat("cc0_corrugated02", tint, 0.37, 0.82, 0.25)
	else:
		# cc0-4k-dec23: the old rusty "steel" family (poles/
		# ladders, now steel_desat) is repurposed as the roof
		# family: Box Profile Metal Sheet luminance (native red
		# desaturated in the bake), 2.0 m tile, slate tint in
		# code. Warehouse/hall roofs only, one existing draw.
		mat = _cc0_pbr_mat("cc0_boxprofile", tint, 0.5, 0.78, 0.45)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED # corrugated shell reads both sides (tunnel interior)
	# B2 draw merge: steel mats differ ONLY by albedo tint, so the
	# static merge bakes tint into vertex colours and every steel
	# mesh shares one material (6 tints + crane + ladder = 8 draws
	# per shadow flag before, 1 after).
	mat.set_meta("tint_bake_group", "steel_desat" if desat else "cc0_roof")
	_steel_cache[cache_key] = mat
	return mat

## cc0-4k-dec23 tiered CC0 PBR material: diff/nor derivatives
## of a 4K Poly Haven master (tools/make_cc0_4k_derivatives.py),
## resolved per graphics level by TextureTiers, world-triplanar
## at the set's true tile size. Matte painted-metal response.
static func _cc0_pbr_mat(base: String, tint: Color, uv_scale: float,
		rough: float, normal_scale: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = _tex(TextureTiers.path(
		"res://assets/textures/" + base + "_diff"))
	mat.normal_enabled = true
	mat.normal_texture = _tex(TextureTiers.path(
		"res://assets/textures/" + base + "_nor"))
	mat.normal_scale = normal_scale
	mat.roughness = rough
	mat.metallic = 0.0
	mat.metallic_specular = 0.16
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * uv_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	GraphicsAAA.register_pbr_material(mat)
	return mat

## Warehouse cladding families (cc0-4k-dec23): Factory Wall
## ribbed cladding (3.0 m tile) for warehouse walls and Painted
## Metal Shutter (2.0 m tile, horizontal slats) for roller
## doors. Two new tint-bake draws, funded by retiring the old
## rusty steel family into steel_desat (poles/ladders).
static var _clad_cache: Dictionary = {}
static func _cc0_clad_mat(kind: String, tint: Color) -> StandardMaterial3D:
	var key := kind + "|" + str(tint)
	if _clad_cache.has(key):
		return _clad_cache[key]
	var mat: StandardMaterial3D
	if kind == "factory":
		mat = _cc0_pbr_mat("cc0_factory", tint, 0.333, 0.84, 0.5)
	else:
		mat = _cc0_pbr_mat("cc0_shutter", tint, 0.5, 0.72, 0.55)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.set_meta("tint_bake_group", "cc0_" + kind)
	_clad_cache[key] = mat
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
		_strip.albedo_color = Color(0.74, 0.80, 0.86) # visual3: full-white tubes blew out as bars
	return _strip

static func _tint_mat(i: int) -> StandardMaterial3D:
	if _mats.is_empty():
		for ti in TINTS.size():
			# 0 rust keeps the rust albedo; every other tint desat.
			_mats.append(_steel_mat(TINTS[ti], true)) # ref-dec22: every livery on Container Side skin
		var planks := _cc0_pbr_mat("cc0_planks", Color(1.0, 0.94, 0.86),
			0.55, 0.9, 0.6) # cc0-4k-dec23 weathered brown planks 1K/512, 1.8 m tile
		planks.set_meta("tint_bake_group", "cc0_planks")
		_mats.append(planks) # crate/pallet timber
		# visual2: stained GREY concrete (was tan — centre barrier
		# read as a sand block). Shared by caps/pilasters/walls.
		# shade-dec22: barrier read blue-grey in shade (val 0.26 /
		# hue 225); call-site blue bias cut + value up — remap now
		# lands ~(0.60,0.62,0.65) neutral concrete vs (0.56,0.59,0.64);
		# first pass at (0.40,0.44,0.50) read warm-bright val 0.42.
		_mats.append(_concrete_mat(Color(0.43, 0.43, 0.45))) # barrier: warm-neutral stained concrete (vibrancy-dec22, was blue-grey dull)
	return _mats[clampi(i, 0, _mats.size() - 1)]

static var _shadow: StandardMaterial3D
static func _shadow_mat() -> StandardMaterial3D:
	if _shadow == null:
		# depth-dec22: contact shadows join the paint tint-bake
		# family (vertex alpha does the falloff, tint carries the
		# peak) instead of owning an unshaded draw — one merged
		# draw back (14 -> 13) and no hard uniform-alpha rectangle
		# edge under every stack/prop (the old 0.32 plane).
		_shadow = StandardMaterial3D.new()
		_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shadow.albedo_color = Color(0.050, 0.060, 0.070, 0.56) # shadow-ref-dec23 cool-dark contact pool
		_shadow.roughness = 0.62 # glare-dec22 mirrors paint family exactly: whichever mat wins the tint-bake merge, response is the anti-glare one (was 0.32)
		_shadow.metallic_specular = 0.16 # glare-dec22 was 0.52 (mirror-gloss contact shadows)
		_shadow.set_meta("tint_bake_group", "paint")
	return _shadow

## Unit contact-shadow quad: inner rect (86%) at alpha 0.92,
## outer rim at 0, centre 1.0 — a rectangular footprint with a
## soft edge band, 12 tris. Callers size it so the INNER rect
## matches the footprint; the band is the penumbra.
static var _contact_mesh: ArrayMesh
static func _contact_quad_mesh() -> ArrayMesh:
	if _contact_mesh != null:
		return _contact_mesh
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	# 0-3 outer, 4-7 inner, 8 centre. Corner order matches the
	# ground grid winding (Godot clockwise front face).
	for ring in [[0.5, 0.0], [0.43, 0.92]]: # shadow-ref-dec23 narrower penumbra band, tighter contact
		var h: float = ring[0]
		for c in [Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)]:
			verts.append(Vector3(c.x, 0.0, c.y))
			normals.append(Vector3.UP)
			tangents.append_array(PackedFloat32Array([1, 0, 0, 1]))
			colors.append(Color(1, 1, 1, ring[1]))
			uvs.append(c + Vector2(0.5, 0.5))
	verts.append(Vector3.ZERO)
	normals.append(Vector3.UP)
	tangents.append_array(PackedFloat32Array([1, 0, 0, 1]))
	colors.append(Color(1, 1, 1, 1.0))
	uvs.append(Vector2(0.5, 0.5))
	for i in 4:
		var j := (i + 1) % 4
		index.append_array(PackedInt32Array([i, j, 4 + j, i, 4 + j, 4 + i]))
		index.append_array(PackedInt32Array([8, 4 + i, 4 + j]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	_contact_mesh = ArrayMesh.new()
	_contact_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _contact_mesh

static func _concrete_mat(tint: Color) -> StandardMaterial3D:
	# One concrete family (barriers / walls / apron): same PBR set,
	# tints baked into vertex colours by the static merge (steel
	# pattern), so the family costs one draw per shadow flag even
	# with the Iron Rift GLB dressing loaded (wave-3 merge fix:
	# Dry Dock measured 18 draws vs the 16 budget in a full-import
	# tree; the map2 worker's tree had not imported the GLBs).
	# Shared uv/normal params keep the merged material deterministic.
	# texprops: every concrete call-site tint is blue-biased to
	# cancel the OLD warm albedo; over the neutral weathered
	# albedo they rendered cobalt (centre barrier val 0.11,
	# sat 0.89). Remap centrally: desaturate 65% toward the
	# tint's own mean, lift x1.45 (new albedo mean 0.59 vs old
	# effective product), clamp — call sites keep their relative
	# values/hues (sandbag green, dark joints, bright caps).
	var avg := (tint.r + tint.g + tint.b) / 3.0
	var remapped := Color(
		minf(lerpf(tint.r, avg, 0.65) * 1.45, 0.92),
		minf(lerpf(tint.g, avg, 0.65) * 1.45, 0.92),
		minf(lerpf(tint.b, avg, 0.65) * 1.45, 0.92))
	var mat := _pbr_mat("concrete", remapped, 0.35, 0.92, 0.0, 0.45) # ground-sky-matte-dec23 smooth matte concrete
	# texprops: the Concrete Wall 008 diff/normal are flat sheets
	# (measured luminance std 0.008 / normal std 0.002) — barriers
	# and walls rendered as untextured slabs no tint could save.
	# Weathered derivative of the in-repo CC0 Road Damaged set
	# (tools/make_concrete_weathered.py): cracks/patches/stains
	# lifted to pale concrete, std 0.073, same mean so every
	# existing concrete tint keeps its value.
	# cc0-4k-dec23: Hangar Concrete Floor (CC0 4K master)
	# stain/crack derivative lifted to the old weathered mean,
	# hero tiers 2K/1K/512 (2K excluded from APK export).
	var alb := _tex(TextureTiers.path("res://assets/textures/cc0_hangar_diff"))
	if alb != null:
		mat.albedo_texture = alb
	var nor := _tex(TextureTiers.path("res://assets/textures/cc0_hangar_nor"))
	if nor != null:
		mat.normal_texture = nor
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
		_ground.albedo_color = Color(0.80, 0.76, 0.70) # vibrancy-balance-dec23 darker wet apron, pale wash was dull
		_ground.albedo_texture = _tex(
			TextureTiers.path("res://assets/textures/ground_wet_diff")) # texture-tiers-dec23: 2K/1K/512 by graphics level
		_ground.normal_enabled = true
		_ground.normal_texture = _tex(
			TextureTiers.path("res://assets/textures/polyhaven/road_damaged_nor_gl"))
		_ground.normal_scale = 0.34 # lighting-ref-dec23 smoother wet apron, less mottled relief
		_ground.roughness = 0.84 # vibrancy-balance-dec23 wet sheen lows read, hotspot capped by spec
		# Packed ORM (aaa-orm-trim): road_damaged AO/rough/metal
		# from one fetch; detail_mask below still reads the rough
		# derivative separately (different job, UV2 detail blend).
		GraphicsAAA.apply_orm(_ground, "road_damaged")
		# ref-dec22 wet film: roughness from the damp-patch
		# derivative (lows 0.2 mirror the sky, highs matte);
		# road ORM keeps AO only, metallic mask dropped.
		_ground.roughness_texture = _tex(
			"res://assets/textures/ground_wet_rough_512.jpg")
		_ground.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		_ground.metallic_texture = null
		_ground.metallic = 0.0
		_ground.metallic_specular = 0.12 # shadow-ref-dec23 wet sheen, no hotspot
		_ground.uv1_triplanar = true
		_ground.uv1_world_triplanar = true
		_ground.uv1_scale = Vector3.ONE * (1.0 / 3.5) # ground-twin-dec22 3.5 m slab tile; baked joint grid, geometry joints on every 2nd line
		_ground.detail_enabled = true
		# detail_albedo MUST be set: MIX with none mixes toward
		# white. Self-mix at the ~1.1 m UV2 tile breaks base
		# repetition; detail normal adds aggregate relief.
		_ground.detail_albedo = _tex(
			TextureTiers.path("res://assets/textures/cc0_asphalt_detail_diff")) # cc0-4k-dec23 Asphalt 02 multiply grain 512/256
		# Mask = rough map scaled: detail mixes in with the
		# base's own wear variation.
		_ground.detail_mask = _tex(
			"res://assets/textures/ground_wet_rough_512.jpg") # ground-twin-dec22 mask mean 0.47 (was flat 0.67: detail MIX bypassed vertex tint -> pale wash)
		_ground.detail_normal = _tex(
			TextureTiers.path("res://assets/textures/cc0_asphalt_detail_nor"))
		# ground-texture-dec22: MUL, not MIX. MIX replaced ~half
		# the base albedo with the dark detail map (mask mean
		# ~0.5), flattening slab/crack contrast into paint; the
		# detail diff now ships as neutral multiply grain
		# (tools/make_meshy_ground_textures.py) so it adds
		# aggregate over the base instead of covering it.
		_ground.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		_ground.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		# Grid UVs are world/56, so 52 repeats = ~1.1 m detail tile.
		_ground.uv2_scale = Vector3(26.0, 26.0, 26.0) # ground-sky-matte-dec23 coarser detail grain, less foreground noise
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
	# Octaves of broad tonal drift (damp patches, dusty patches,
	# repair history) — the reference yard floor is never one
	# value for more than a few metres. depth-dec22: amplitude
	# up across the board; the grade was crushing the old field
	# to one flat tan sheet at eye height (depth-before frames).
	var n := 0.0
	for oct in [[18.0, 0.16], [9.0, 0.11], [4.5, 0.07], [2.2, 0.04]]: # ground-sky-matte-dec23 subtle drift, smooth apron (was blotchy dark)
		var q: Vector2 = p / float(oct[0])
		n += ((_vnoise(q) + _vnoise(-q)) * 0.5 - 0.5) * 2.0 * float(oct[1])
	# Traffic polish: lane centres darker/cooler, connectors too
	# (the north-south routes read as worn paths, not fresh tar).
	for lane_z in [0.0, -10.0, 10.0]:
		n -= 0.045 * exp(-pow((p.y - lane_z) / 2.6, 2.0)) # faint traffic polish only
	for lane_x in [-13.0, 0.0, 13.0]:
		n -= 0.03 * exp(-pow((p.x - lane_x) / 2.2, 2.0))
	var v := clampf(1.03 + n * 0.85, 0.80, 1.14) # ground-sky-matte-dec23 lows lifted: no dark blotch field on light apron
	# Hue drift with the same field: bright = warm dust,
	# dark = cool damp. Keeps variation from reading as
	# a grey checkerboard.
	var warm := clampf(n * 1.6, -0.045, 0.045) # vibrancy-dec22 dusty warm highs back (ref apron is warm), under browning level
	# env-dec22: damp lows go cool blue-grey, not just dark warm.
	var cool := clampf(-n * 0.55, 0.0, 0.07) # vibrancy-dec22 damp lows less blue-grey wash
	return Color(v * (1.0 + warm - cool), v * (1.0 - cool * 0.3),
		v * (1.0 - warm * 1.2 + cool * 1.4), 1.0)

## Subdivided ground plane carrying _ground_variation in vertex
## colours (multiplied over the asphalt PBR by the tint-bake
## merge). 2 m cells inside the arena (~1k tris), coarser on
## the apron. World-triplanar UVs make the uv channel moot.
static func _ground_grid_mesh(size: Vector2, cell: float,
		tint: Color = Color.WHITE, edge_ao: bool = false,
		haze: bool = false) -> ArrayMesh:
	var nx := maxi(1, int(round(size.x / cell)))
	var nz := maxi(1, int(round(size.y / cell)))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var index := PackedInt32Array()
	for iz in nz + 1:
		for ix in nx + 1:
			var x := -size.x * 0.5 + size.x * float(ix) / float(nx)
			var z := -size.y * 0.5 + size.y * float(iz) / float(nz)
			verts.append(Vector3(x, 0.0, z))
			normals.append(Vector3.UP)
			tangents.append_array(PackedFloat32Array([1, 0, 0, 1]))
			var col := _ground_variation(Vector2(x, z)) * tint
			if edge_ao:
				# Wall-base AO baked into the floor edge (depth-
				# dec22): the yard darkens into the perimeter
				# instead of meeting it at one bright value.
				var edge_d := minf(size.x * 0.5 - absf(x),
					size.y * 0.5 - absf(z))
				var ef := 0.62 + 0.38 * smoothstep(0.0, 2.6, edge_d)
				col = Color(col.r * ef, col.g * ef, col.b * ef, 1.0)
			if haze:
				# Apron aerial perspective: far concrete melts
				# toward the fog colour so the horizon is a depth
				# gradient, not a pale slab edge (depth-dec22).
				var hd := Vector2(x, z).length()
				var hf := smoothstep(48.0, 115.0, hd) * 0.42
				col = col.lerp(Color(0.62, 0.62, 0.60), hf)
			colors.append(col)
			uvs.append(Vector2(x, z) / 56.0) # world-proportional: uniform detail tile
			# ground-texture-dec22 ROOT CAUSE: detail layer is
			# DETAIL_UV_2 but no UV2 was ever emitted (here or
			# in the tint-bake merge), so detail albedo/normal/
			# mask sampled one constant texel -- a flat colour
			# MIXed over the base. That is the painted look.
			uv2s.append(Vector2(x, z) / 56.0)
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
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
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
	# Tri diet: 18 -> 10 -> 8 segs (env-dec22 pays for extra
	# puddle spots and brings map1 back under 115k tris; rim
	# alpha is 0 and jitter breaks the outline).
	var segs := 8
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
	# No centre column: alpha is 1.0 at both inner stations, so
	# interpolation across the span is identical without it
	# (32 -> 24 tris/strip, tri diet 2026-12-22).
	var xs := [-0.5, -0.38, 0.38, 0.5]
	var xa := [1.0 - end_fade, 1.0, 1.0, 1.0 - end_fade]
	# 4 stations, not 5 (merge diet): plateau alpha, same edge
	# falloff slope, 24 -> 18 tris/strip across ~250 strips.
	var zs := [-0.5, -0.16, 0.16, 0.5]
	var za := [0.0, 0.85, 0.85, 0.0]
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
	# No centre column (alpha 1.0 at both inner stations, span
	# interpolation identical): 24 -> 18 tris/wash (tri diet).
	var xs := [-0.5, -0.42, 0.42, 0.5]
	var xa := [0.0, 1.0, 1.0, 0.0]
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
## centred at origin: ribbed long sides, twin door end with locking
## rods / handles / hinges / end frame / corner castings,
## corrugated back end, corner posts, side rails.
##
## visual3 (2026-12-21): the ends read as flat slabs in the redo3
## frames — the old locking bars shared the door panel's exact
## tint and the corrugation slopes carried flat side normals, so
## no light ever modelled the ribs. Detail is baked vertex colour
## (the static merge multiplies tint x vertex colour, so rods can
## read galvanised-bright and seams near-black inside the SAME
## merged steel draw — zero new draws, no new texture) plus true
## slope normals on every corrugation face. `detailed=false` is
## the backdrop-row variant: same shell/normals/colours, no door
## hardware (42 instances behind the walls never show an end).
static func container_mesh(detailed: bool = true) -> ArrayMesh:
	if detailed and _container_mesh != null:
		return _container_mesh
	if not detailed and _container_mesh_far != null:
		return _container_mesh_far
	# Vertex-colour palette (multiplied by the per-instance tint).
	var c_shell := Color(1.04, 1.04, 1.04)
	var c_valley := Color(0.82, 0.82, 0.84) # corrugation valley AO
	var c_roof := Color(0.88, 0.88, 0.88)
	var c_frame := Color(0.42, 0.42, 0.45) # posts / rails / end frame
	var c_door_a := Color(1.14, 1.14, 1.15)
	var c_door_b := Color(1.22, 1.22, 1.23) # twin doors never match
	var c_channel := Color(0.78, 0.78, 0.80) # pressed door channels
	var c_seam := Color(0.26, 0.26, 0.28) # centre door seam / gaps
	var c_rod := Color(2.10, 2.13, 2.20) # galvanised locking rods
	var c_hinge := Color(1.20, 1.20, 1.24)
	var c_casting := Color(0.46, 0.46, 0.49) # corner castings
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
			# True slope normals: one face catches the sun/fill,
			# the other falls off — that alternation IS the rib read.
			var dx := xm - x0
			var n_in := Vector3(0.012 * side, 0, dx * side).normalized()
			var n_out := Vector3(-0.012 * side, 0, dx * side).normalized()
			_quad(st, Vector3(x0, -H, zo), Vector3(xm, -H, zi), Vector3(xm, H, zi), Vector3(x0, H, zo), n_in, c_shell)
			_quad(st, Vector3(xm, -H, zi), Vector3(x1, -H, zo), Vector3(x1, H, zo), Vector3(xm, H, zi), n_out, c_valley)
	_quad(st, Vector3(-L, H, -W), Vector3(L, H, -W), Vector3(L, H + 0.03, 0), Vector3(-L, H + 0.03, 0), Vector3.UP, c_roof)
	_quad(st, Vector3(-L, H + 0.03, 0), Vector3(L, H + 0.03, 0), Vector3(L, H, W), Vector3(-L, H, W), Vector3.UP, c_roof)
	_quad(st, Vector3(-L, -H, W), Vector3(L, -H, W), Vector3(L, -H, -W), Vector3(-L, -H, -W), Vector3.DOWN, c_seam)
	# Corrugated back end (-X), same slope-normal treatment.
	var eribs := 8
	for i in eribs:
		var z0 := -W + 2.0 * W * float(i) / eribs
		var z1 := -W + 2.0 * W * float(i + 1) / eribs
		var zm := (z0 + z1) * 0.5
		var dz := zm - z0
		var n_a := Vector3(-dz, 0, -0.012).normalized()
		var n_b := Vector3(-dz, 0, 0.012).normalized()
		_quad(st, Vector3(-L, -H, z0), Vector3(-L + 0.07, -H, zm), Vector3(-L + 0.07, H, zm), Vector3(-L, H, z0), n_a, c_shell)
		_quad(st, Vector3(-L + 0.07, -H, zm), Vector3(-L, -H, z1), Vector3(-L, H, z1), Vector3(-L + 0.07, H, zm), n_b, c_valley)
	# Twin door panels (+X), slightly recessed inside the end frame.
	var dx_face := L - 0.05
	_quad(st, Vector3(dx_face, -H + 0.10, -W + 0.10), Vector3(dx_face, -H + 0.10, -0.015), Vector3(dx_face, H - 0.10, -0.015), Vector3(dx_face, H - 0.10, -W + 0.10), Vector3.RIGHT, c_door_a)
	_quad(st, Vector3(dx_face, -H + 0.10, 0.015), Vector3(dx_face, -H + 0.10, W - 0.10), Vector3(dx_face, H - 0.10, W - 0.10), Vector3(dx_face, H - 0.10, 0.015), Vector3.RIGHT, c_door_b)
	# Dark reveal behind/around the doors (frame shadow gap).
	_quad(st, Vector3(L - 0.09, -H, -W), Vector3(L - 0.09, -H, W), Vector3(L - 0.09, H, W), Vector3(L - 0.09, H, -W), Vector3.RIGHT, c_seam)
	# Corner posts + side rails (both variants: silhouette).
	for cx in [-L, L]:
		for cz in [-W, W]:
			_box(st, Vector3(cx, 0, cz), Vector3(0.16, 2.0 * H + 0.04, 0.16), c_frame)
	for cz in [-W, W]:
		_box(st, Vector3(0, H - 0.02, cz), Vector3(2.0 * L, 0.14, 0.12), c_frame)
		_box(st, Vector3(0, -H + 0.02, cz), Vector3(2.0 * L, 0.14, 0.12), c_frame)
	if detailed:
		# End frames: header + sill on both ends.
		for ex in [L, -L]:
			_box(st, Vector3(ex, H - 0.07, 0), Vector3(0.14, 0.18, 2.0 * W), c_frame)
			_box(st, Vector3(ex, -H + 0.07, 0), Vector3(0.14, 0.18, 2.0 * W), c_frame)
		# Pressed vertical channels on each door (front quads only).
		for cz in [-0.92, -0.58, -0.20, 0.20, 0.58, 0.92]:
			var chx := dx_face + 0.012
			_quad(st, Vector3(chx, -H + 0.16, cz - 0.055), Vector3(chx, -H + 0.16, cz + 0.055), Vector3(chx, H - 0.16, cz + 0.055), Vector3(chx, H - 0.16, cz - 0.055), Vector3.RIGHT, c_channel)
		# Centre seam strip.
		_quad(st, Vector3(dx_face + 0.015, -H + 0.10, -0.022), Vector3(dx_face + 0.015, -H + 0.10, 0.022), Vector3(dx_face + 0.015, H - 0.10, 0.022), Vector3(dx_face + 0.015, H - 0.10, -0.022), Vector3.RIGHT, c_seam)
		# Four locking rods + cam keepers + handles.
		for bz in [-0.85, -0.30, 0.30, 0.85]:
			_box(st, Vector3(L + 0.005, 0, bz), Vector3(0.06, 2.0 * H - 0.12, 0.06), c_rod)
			for ky in [-H + 0.20, H - 0.20]:
				_quad(st, Vector3(L + 0.04, ky - 0.07, bz - 0.06), Vector3(L + 0.04, ky - 0.07, bz + 0.06), Vector3(L + 0.04, ky + 0.07, bz + 0.06), Vector3(L + 0.04, ky + 0.07, bz - 0.06), Vector3.RIGHT, c_hinge)
			# Handle lever at waist height, pointing at the seam,
			# seated in a dark retainer pocket quad.
			var dir: float = -signf(float(bz))
			_quad(st, Vector3(dx_face + 0.02, -0.42, bz - 0.10), Vector3(dx_face + 0.02, -0.42, bz + 0.10), Vector3(dx_face + 0.02, -0.08, bz + 0.10), Vector3(dx_face + 0.02, -0.08, bz - 0.10), Vector3.RIGHT, c_seam)
			_box(st, Vector3(L + 0.03, -0.25, bz + dir * 0.13), Vector3(0.045, 0.045, 0.30), c_rod)
		# Hinges: three per door on the outer edges.
		for hz in [-W + 0.07, W - 0.07]:
			for hy in [-0.88, 0.0, 0.88]:
				_box(st, Vector3(L + 0.01, hy, hz), Vector3(0.09, 0.18, 0.12), c_hinge)
		# Corner castings (8) with dark twistlock holes on the
		# two end faces.
		for cx in [-L, L]:
			for cy in [-H + 0.02, H - 0.02]:
				for cz in [-W + 0.02, W - 0.02]:
					_box(st, Vector3(cx, cy, cz), Vector3(0.20, 0.18, 0.20), c_casting)
					var hx: float = float(cx) + signf(float(cx)) * 0.105
					var hn: Vector3 = Vector3.RIGHT if float(cx) > 0.0 else Vector3.LEFT
					_quad(st, Vector3(hx, cy - 0.045, cz - 0.045), Vector3(hx, cy - 0.045, cz + 0.045), Vector3(hx, cy + 0.045, cz + 0.045), Vector3(hx, cy + 0.045, cz - 0.045), hn, c_seam)
	st.generate_tangents()
	var mesh := st.commit()
	if detailed:
		_container_mesh = mesh
	else:
		_container_mesh_far = mesh
	return mesh

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color = Color.WHITE) -> void:
	for v in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(Vector2(v.x + v.z, v.y))
		st.add_vertex(v)

static func _box(st: SurfaceTool, centre: Vector3, size: Vector3, col: Color = Color.WHITE) -> void:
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
		_quad(st, centre + vs[0], centre + vs[1], centre + vs[2], centre + vs[3], n, col)

# --- Real container model (visual3 pivot, Patrick 2026-12-21) -------
## Patrick's Meshy container (2026-12-22, image-to-3D of the
## reference "tex" box; tools/build_meshy_container.py) decimated
## 172k -> 1,378 tris near / 344 far, single mesh, own UVs + PBR.
## White albedo tints per livery; feeds the static merge as one
## tint-bake group. Procedural container_mesh() stays fallback.
const CONTAINER_MODEL := "res://assets/props/container-meshy.glb"
const CONTAINER_MODEL_FAR := "res://assets/props/container-meshy-far.glb"
static var _container_parts: Dictionary = {}
static var _hardware_mat: StandardMaterial3D

## Meshy PBR (meshy-dec22): authored corrugation/lettering/rust
## in the model's own UVs, white panel mean ~0.82 so the muted
## TINTS lift x1.18 to land on the reference palette. One
## tint-bake group, shadow on/off draws only.
static var _container_mats: Dictionary = {}
static func _container_mat(tint_idx: int) -> StandardMaterial3D:
	if _container_mats.has(tint_idx):
		return _container_mats[tint_idx]
	var mat := StandardMaterial3D.new()
	var t: Color = TINTS[clampi(tint_idx, 0, TINTS.size() - 1)]
	var avg := (t.r + t.g + t.b) / 3.0
	# vibrancy-dec22: desat 30% -> 20% (the 30% grey-mix was
	# killing the livery colour Patrick called dull); richer
	# TINTS + lower lifts land the same panel VALUE with real
	# hue. Navy keeps extra lift (darkest ends), cream least
	# (blows first vs tex reference).
	var lift := 1.45 # lighting-ref-dec23 muted liveries
	if tint_idx == 1:
		lift = 1.38 # lighting-ref-dec23 navy not royal blue
	elif tint_idx == 3:
		lift = 1.26 # lighting-ref-dec23 cream not blown
	mat.albedo_color = Color(
		lerpf(t.r, avg, 0.20) * lift, lerpf(t.g, avg, 0.20) * lift,
		lerpf(t.b, avg, 0.20) * lift) # vibrancy-balance-dec23 20% grey-mix, hue survives
	mat.albedo_texture = _tex(
		TextureTiers.path("res://assets/textures/meshy_container_diff")) # texture-tiers-dec23 Meshy 2K master degraded per tier
	mat.normal_enabled = true
	mat.normal_texture = _tex(
		TextureTiers.path("res://assets/textures/meshy_container_nor"))
	mat.normal_scale = 0.18 # public-study-dec22: painted dielectric, cavity shading not curtain shine (4e07660)
	mat.roughness_texture = _tex(
		"res://assets/textures/meshy_container_rough_512.jpg")
	mat.roughness = 1.0 # meshy roughness map carries the response
	mat.metallic = 0.0 # ground-sky-matte-dec23 painted dielectric; rough map lifted to ~0.74 matte (tools/make_container_matte_rough.py)
	mat.metallic_specular = 0.19 # vibrancy-balance-dec23 painted-steel edge glint
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.set_meta("tint_bake_group", "container_meshy")
	GraphicsAAA.register_pbr_material(mat)
	_container_mats[tint_idx] = mat
	return mat

static func _hardware_material() -> StandardMaterial3D:
	if _hardware_mat == null:
		# Same atlas + group as the panel (see above); albedo
		# white so merge bakes the model's own vertex colours.
		_hardware_mat = _container_mat(0).duplicate() as StandardMaterial3D
		# twin-dec22: galvanised grey rods/handles, not white plastic.
		_hardware_mat.albedo_color = Color(0.45, 0.46, 0.47) # matte galvanised, not silver
		_hardware_mat.set_meta("tint_bake_group", "container_meshy")
	return _hardware_mat

## [{mesh, hardware}] for the LOD, or [] if the GLB is unavailable.
## Tri diet (2026-12-22): the far LOD strips downward-facing tris
## (panel floor corrugation + hardware undersides, 181 of 587).
## Backdrop row-A stacks sit on the ground or flush on the roof
## below, so no underside is ever visible from inside or the
## overview; corrugation, frame and roof all stay. The suspended
## crane load passes strip_floor=false (its underside IS seen).
static func container_model_parts(detailed: bool,
		strip_floor: bool = true, half: bool = false) -> Array:
	# lod-sharpen-dec23: half containers need BOTH LODs too — the
	# old single "half" key cached whichever detail level asked
	# first (near in practice) and far halves did not exist.
	var key := ("half" if detailed else "half_far") if half else ("near" if detailed else ("far" if strip_floor else "far_full"))
	if _container_parts.has(key):
		return _container_parts[key]
	var parts: Array = []
	var path := CONTAINER_MODEL if detailed else CONTAINER_MODEL_FAR
	var scene: PackedScene = load(path) if FileAccess.file_exists(path + ".import") else null
	if scene == null and FileAccess.file_exists(path):
		# Unimported source tree (fresh worktree): parse the GLB
		# directly. Exported packs take the imported-scene path.
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_buffer(FileAccess.get_file_as_bytes(path), "", state) == OK:
			scene = PackedScene.new()
			scene.pack(doc.generate_scene(state))
	if scene != null:
		var inst := scene.instantiate()
		for node in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.mesh == null:
				continue
			# Bake the GLB node transform (Blender Z-up conversion)
			# into the mesh: placement code owns position/rotation.
			var xf := mi.transform
			var parent := mi.get_parent()
			while parent != null:
				if parent is Node3D:
					xf = (parent as Node3D).transform * xf
				parent = parent.get_parent()
			var baked := ArrayMesh.new()
			for surf in mi.mesh.get_surface_count():
				var tool := SurfaceTool.new()
				tool.begin(Mesh.PRIMITIVE_TRIANGLES)
				tool.append_from(mi.mesh, surf, xf)
				var committed := tool.commit()
				if committed != null and committed.get_surface_count() > 0:
					baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
						committed.surface_get_arrays(0))
			var is_hw := String(mi.name).begins_with("hardware")
			if not detailed and is_hw:
				# Far hardware deleted (visual-atlas-dec22):
				# rods/castings are sub-pixel at backdrop/crane
				# distance; painted door detail in the atlas
				# carries the read. Frees ~240 tris per far box.
				continue
			if not detailed and (strip_floor or half):
				baked = _strip_down_faces(baked)
			if half:
				baked = _crop_half_container(baked, is_hw)
			baked = _bake_container_ao(baked, half, is_hw, true) # meshy own UVs
			parts.append({"mesh": baked, "hardware": is_hw})
		inst.free()
	_container_parts[key] = parts
	return parts

## depth-dec22 contact depth baked into the shared container
## parts (zero tris, zero draws): vertex colour darkens toward
## the base rail (0.52 at the floor line, full by y=-0.45), the
## roof rim and the end frames, so every container — layout,
## stacked (seam shadow between levels) and backdrop row A —
## sits INTO the ground/stack instead of on it. Multiplies the
## model's own COLOR_0; the merge then multiplies the tint.
## Proper half-length (10 ft) variant from the 6 m model: door
## segment (x >= 0, rods/castings at true width) + blank end cap
## (x <= -2.68) translated to the cut, recentred. Replaces the
## x0.5 squash that halved corrugation pitch and rod width on
## all 18 half containers. Cropped tris also save ~280 tris/box.
static func _crop_half_container(mesh: ArrayMesh, hardware: bool = false) -> ArrayMesh:
	var out := ArrayMesh.new()
	for surf in mesh.get_surface_count():
		var src := mesh.surface_get_arrays(surf)
		var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
		var index = src[Mesh.ARRAY_INDEX]
		var tri_count: int = (index.size() if index != null \
			else verts.size()) / 3
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		for attr in Mesh.ARRAY_MAX:
			if src[attr] != null and attr != Mesh.ARRAY_INDEX:
				arrays[attr] = src[attr].duplicate()
		# Two vertex sets: door segment as-is, end cap shifted
		# +3.05 x; both recentred -1.525 x at the end.
		var cap_base := verts.size()
		var d_verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			d_verts.append(verts[i] + Vector3(3.05, 0, 0))
		for attr in Mesh.ARRAY_MAX:
			if attr in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_INDEX] \
					or arrays[attr] == null:
				continue
			arrays[attr].append_array(src[attr].duplicate())
		var kept := PackedInt32Array()
		for t in tri_count:
			# All-verts test, not centroid: roof/floor/rail tris
			# span the full 6 m and centroid-keeping them left
			# spikes sticking out of every half box (atlas1).
			var ids: Array[int] = []
			var min_x := 99.0
			var max_x := -99.0
			for k in 3:
				var id: int = index[t * 3 + k] if index != null else t * 3 + k
				ids.append(id)
				min_x = minf(min_x, verts[id].x)
				max_x = maxf(max_x, verts[id].x)
			if min_x >= -0.01:
				kept.append_array(PackedInt32Array(ids))
			elif max_x <= -2.68:
				for id in ids:
					kept.append(cap_base + id)
		for i in d_verts.size():
			d_verts[i] = d_verts[i] + Vector3(-1.525, 0, 0)
		if not hardware:
			# Roof/floor quads replace the dropped spanning tris.
			var base_i := d_verts.size()
			for qy in [1.22, -1.22]:
				for qx in [-1.525, 1.525]:
					for qz in [-1.16, 1.16]:
						d_verts.append(Vector3(qx, qy, qz))
			var nrm_arr: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for i in 4:
				nrm_arr.append(Vector3.UP)
			for i in 4:
				nrm_arr.append(Vector3.DOWN)
			if arrays[Mesh.ARRAY_COLOR] != null:
				for i in 8:
					arrays[Mesh.ARRAY_COLOR].append(Color.WHITE)
			if arrays[Mesh.ARRAY_TEX_UV] != null:
				for i in 8:
					arrays[Mesh.ARRAY_TEX_UV].append(Vector2(0.45, 0.70)) # meshy white texel
			if arrays[Mesh.ARRAY_TANGENT] != null:
				for i in 8:
					arrays[Mesh.ARRAY_TANGENT].append_array(
						PackedFloat32Array([1, 0, 0, 1]))
			kept.append_array(PackedInt32Array([
				base_i, base_i + 2, base_i + 3,
				base_i, base_i + 3, base_i + 1,
				base_i + 4, base_i + 7, base_i + 6,
				base_i + 4, base_i + 5, base_i + 7]))
		arrays[Mesh.ARRAY_VERTEX] = d_verts
		arrays[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out

## Atlas UVs baked by dominant normal axis (regions in
## tools/make_container_atlas.py): sides carry the branding
## (u flipped on -z so text reads correctly from outside), door
## end (+x) the painted door detail, blank end/roof their
## regions, hardware parked on the flat pad. Tangents follow
## the u direction so the atlas normal shades ribs correctly.
static func _container_uv(v: Vector3, n: Vector3, half: bool,
		hardware: bool) -> Vector2:
	if hardware:
		return Vector2(0.875, 0.875) # pad centre
	var len_x := 3.05 if half else 6.1
	var u_side := clampf((v.x + len_x / 2.0) / len_x, 0.0, 1.0)
	var v_y := clampf(1.0 - (v.y + 1.3) / 2.6, 0.0, 1.0)
	var an := Vector3(absf(n.x), absf(n.y), absf(n.z))
	if an.z >= an.x and an.z >= an.y:
		var u := u_side if n.z > 0.0 else 1.0 - u_side
		if half:
			return Vector2(u * 0.5, 0.375 + v_y * 0.375)
		return Vector2(u, v_y * 0.375)
	if an.x >= an.y:
		var u_end := clampf((v.z + 1.22) / 2.44, 0.0, 1.0)
		if n.x > 0.0: # viewed from +x, viewer's right is -z
			u_end = 1.0 - u_end
		if v.x > 0.0: # door end
			return Vector2(0.5 + u_end * 0.5, 0.375 + v_y * 0.375)
		return Vector2(u_end * 0.5, 0.75 + v_y * 0.25)
	var v_roof := clampf((v.z + 1.22) / 2.44, 0.0, 1.0)
	return Vector2(0.5 + u_side * 0.25, 0.75 + v_roof * 0.25)

static func _bake_container_ao(mesh: ArrayMesh, half: bool = false,
		hardware: bool = false, keep_uv: bool = false) -> ArrayMesh:
	var out := ArrayMesh.new()
	for surf in mesh.get_surface_count():
		var src := mesh.surface_get_arrays(surf)
		var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
		var colors = src[Mesh.ARRAY_COLOR]
		var baked_colors := PackedColorArray()
		var baked_uvs := PackedVector2Array()
		var baked_tangents := PackedFloat32Array()
		var normals = src[Mesh.ARRAY_NORMAL]
		for i in verts.size():
			var v := verts[i]
			var f := 0.52 + 0.48 * smoothstep(-1.30, -0.45, v.y)
			f *= 1.0 - 0.10 * smoothstep(0.95, 1.30, v.y)
			f *= 1.0 - 0.08 * smoothstep(2.70, 3.05, absf(v.x))
			var c: Color = colors[i] if colors != null else Color.WHITE
			baked_colors.append(Color(c.r * f, c.g * f, c.b * f, c.a))
			var nrm: Vector3 = normals[i] if normals != null else Vector3.UP
			baked_uvs.append(_container_uv(v, nrm, half, hardware))
			var tan := Vector3(1, 0, 0)
			if absf(nrm.x) > absf(nrm.z) and absf(nrm.x) > absf(nrm.y):
				tan = Vector3(0, 0, 1 if nrm.x > 0.0 else -1)
			elif nrm.z < -absf(nrm.x) and nrm.z < -absf(nrm.y):
				tan = Vector3(-1, 0, 0)
			baked_tangents.append_array(
				PackedFloat32Array([tan.x, tan.y, tan.z, 1.0]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		for attr in Mesh.ARRAY_MAX:
			if src[attr] != null:
				arrays[attr] = src[attr]
		arrays[Mesh.ARRAY_COLOR] = baked_colors
		if not keep_uv or src[Mesh.ARRAY_TEX_UV] == null:
			arrays[Mesh.ARRAY_TEX_UV] = baked_uvs
			arrays[Mesh.ARRAY_TANGENT] = baked_tangents
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out

## Drop tris whose geometric normal points down (ny < -0.7) by
## filtering the index (verts/attrs untouched). Indexed output is
## load-bearing: the static merge's SurfaceTool path only draws
## indexed faces, so a de-indexed part would silently vanish.
## Build-time only, far LOD only (see container_model_parts).
static func _strip_down_faces(mesh: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for surf in mesh.get_surface_count():
		var src := mesh.surface_get_arrays(surf)
		var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
		var index = src[Mesh.ARRAY_INDEX]
		var tri_count: int = (index.size() if index != null \
			else verts.size()) / 3
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		for attr in Mesh.ARRAY_MAX:
			if attr != Mesh.ARRAY_INDEX and src[attr] != null:
				arrays[attr] = src[attr]
		var kept := PackedInt32Array()
		for t in tri_count:
			var ids: Array[int] = []
			for k in 3:
				ids.append(index[t * 3 + k] if index != null else t * 3 + k)
			var n := (verts[ids[1]] - verts[ids[0]]).cross(
				verts[ids[2]] - verts[ids[0]])
			if n.length() < 0.000000001 or n.normalized().y < -0.7:
				continue
			kept.append_array(PackedInt32Array(ids))
		arrays[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out

## Place one real-model container (panel tinted, hardware shared).
## Falls back to the procedural mesh if the model failed to load.
##
## Distance LOD pair (lod-sharpen-dec23): BOTH variants are placed
## at the same transform, tagged lod_role/lod_chunk/lod_centre;
## _merge_static folds each variant into its chunk draw and puts
## the begin/end crossfade ranges on those draws (see
## GraphicsAAA.apply_lod_pair_range). Layout containers
## (detailed=true callers) pair: far ones submit the cheap far
## mesh, close ones sharpen to the detailed mesh, CODM-style.
## Backdrop row A / crane load (detailed=false) stay far-only and
## untagged, merging into the global container draw as before —
## census showed their near upgrade cost ~44k tris for stack tops
## seen over the wall cap (docs/lod-sharpen-dec23.md). If one
## variant's GLB is missing the other still places alone.
func _add_container(root: Node3D, node_name: String, pos: Vector3,
		rot_deg: float, scl: Vector3, tint: int, detailed: bool,
		shadow: bool = true, strip_floor: bool = true,
		half: bool = false) -> void:
	var chunk := GraphicsAAA.lod_chunk_for(pos)
	var roles := ["near", "far"] if detailed else ["far"]
	for role in roles:
		var want_detailed: bool = role == "near"
		var parts := container_model_parts(want_detailed, strip_floor, half)
		if parts.is_empty():
			var mi := _mesh_instance(root, node_name, container_mesh(want_detailed),
				_tint_mat(tint), pos, rot_deg, scl)
			if detailed:
				_tag_lod(mi, role, chunk, shadow)
			elif not shadow:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		for part in parts:
			var mat: Material = _hardware_material() if part["hardware"] else _container_mat(tint)
			var mi := _mesh_instance(root, node_name, part["mesh"], mat, pos, rot_deg, scl)
			if detailed:
				_tag_lod(mi, role, chunk, shadow)
			elif not shadow:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Tag one LOD-pair victim for the chunked merge + set its own
## pair range (correct even if a mesh ever survives unmerged).
## Far variants never cast: if dynamic shadows return, the near
## chunk is the caster and the far chunk stays out of that pass.
func _tag_lod(mi: MeshInstance3D, role: String, chunk: Dictionary,
		shadow: bool) -> void:
	mi.set_meta("lod_role", role)
	mi.set_meta("lod_chunk", chunk["key"])
	mi.set_meta("lod_centre", chunk["centre"])
	GraphicsAAA.apply_lod_pair_range(mi, role)
	if not shadow or role == "far":
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
	# Size-based range (was flat 120 m = never). Solid=true: most
	# _mesh_instance callers are cover/containers; ground paint and
	# decals are dressing but share this builder, and the static
	# merge below folds every victim into map-spanning draws, so
	# these ranges only bite if a mesh ever survives unmerged.
	var aabb_size := mesh.get_aabb().size
	GraphicsAAA.apply_visibility_range(mi,
		Vector3(aabb_size.x * absf(scl.x), aabb_size.y * absf(scl.y),
			aabb_size.z * absf(scl.z)), true)
	root.add_child(mi)
	return mi

func _add_ground(root: Node3D) -> void:
	_add_box_body(root, "Floor", Vector3(0, -0.41, 0), Vector3(_bounds.x * 2.0, 0.82, _bounds.y * 2.0), 0.0)
	# visual3: subdivided grid with large-scale vertex-colour
	# albedo variation instead of one flat plane (flat brown-grey
	# sheet in redo4). Apron gets the same field at coarse cells
	# so the overview outside the walls is not a flat slab.
	var ground_mi := _mesh_instance(root, "Ground",
		_ground_grid_mesh(Vector2(_bounds.x * 2.0, _bounds.y * 2.0), 2.0,
			Color.WHITE, true), # 2 m cells + wall-base edge AO
		_ground_mat(), Vector3.ZERO, 0.0)
	ground_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Tri diet (2026-12-22): the old 220x160 apron grid at y=-0.05
	# (1,120 tris) sat entirely under the backdrop apron plane
	# (280x210 at y=-0.02, _add_backdrop, both maps) — never a
	# visible pixel. Removed; overview capture-verified identical.
	# visual2: worn OFF-WHITE painted lines only. Cyan connector
	# guides and the pink/blue base slabs are GONE (Patrick render).
	# Low roughness on the whole paint family = cheap sun/sky sheen
	# on the dark tar/puddle patches below, same tint-bake draw.
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.72, 0.73, 0.69, 0.40) # ground-twin-dec22 worn lines on dark slabs, not fresh white
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.roughness = 0.72 # lighting-ref-dec23 paint family matte wet
	paint.metallic_specular = 0.10 # lighting-ref-dec23 no white pool
	paint.set_meta("tint_bake_group", "paint") # markings merge to 1 draw
	var paint_faint := paint.duplicate() as StandardMaterial3D
	paint_faint.albedo_color = Color(0.70, 0.71, 0.67, 0.20) # ground-twin-dec22 worn-through
	var tar := paint.duplicate() as StandardMaterial3D
	tar.albedo_color = Color(0.16, 0.16, 0.165, 0.16) # ground-sky-matte-dec23 subtle damp patch on light apron (was blacking the floor)
	var dirt := paint.duplicate() as StandardMaterial3D
	dirt.albedo_color = Color(0.20, 0.19, 0.18, 0.22) # subtle damp dirt
	# visual3 soft stains (replace atlas oil speckle everywhere):
	# near-black oil with a long falloff, and a weaker dirt wash
	# for under-box grounding. Peak alphas are higher than the
	# old flat values because vertex alpha now does the fading.
	_stain_mat = paint.duplicate() as StandardMaterial3D
	_stain_mat.albedo_color = Color(0.14, 0.135, 0.13, 0.22) # ground-sky-matte-dec23 faint stain
	_wash_mat = paint.duplicate() as StandardMaterial3D
	_wash_mat.albedo_color = Color(0.22, 0.21, 0.20, 0.16) # faint wash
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
	# texprops-decals (Patrick 2026-12-22): small-scale grime
	# density — oil drips / dirt blooms in rotational pairs so
	# lanes break up at eye height, same paint merged draw.
	var grime_rng := RandomNumberGenerator.new()
	grime_rng.seed = 20261222
	for i in 12: # ground-sky-matte-dec23 fewer grime blooms on smooth apron
		var gx := grime_rng.randf_range(-_bounds.x + 2.0, _bounds.x - 2.0)
		var gz := grime_rng.randf_range(-_bounds.y + 2.0, _bounds.y - 2.0)
		var gs := grime_rng.randf_range(0.9, 2.8)
		var gmat: Material = _stain_mat if i % 3 == 0 else _wash_mat
		for sgn in [1.0, -1.0]:
			var gmi := _mesh_instance(root, "GrimeBloom", _soft_stain_mesh(i % 3), gmat,
				Vector3(gx * sgn, 0.008, gz * sgn), grime_rng.randf_range(0.0, 360.0),
				Vector3(gs, 1.0, gs * grime_rng.randf_range(0.55, 0.95)))
			gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# ground-dec22 puddle spots, folded into the paint draw by the
	# ground/shade/diet merge (2026-12-22): own draw broke the
	# 14-draw budget; dark slate tint bakes into vertex colour and
	# the ground roughness map carries the damp sheen.
	var puddle := StandardMaterial3D.new()
	puddle.albedo_color = Color(0.40, 0.47, 0.55, 0.30) # vibrancy-balance-dec23 sky-mirror wet patch
	puddle.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puddle.roughness = 0.48 # shadow-ref-dec23 diffuse wet reflection
	puddle.metallic = 0.0
	puddle.metallic_specular = 0.18 # shadow-ref-dec23 no torch glint
	puddle.set_meta("tint_bake_group", "paint")
	var puddle_spots := [
		[Vector3(-6.5, 0.014, -1.8), Vector2(2.6, 1.5), 12.0],
		[Vector3(-14.0, 0.014, 8.6), Vector2(3.2, 1.8), -8.0],
		[Vector3(3.5, 0.014, 12.2), Vector2(2.4, 1.4), 20.0],
		[Vector3(-20.5, 0.014, -6.0), Vector2(2.8, 1.6), 4.0],
		[Vector3(0.0, 0.014, -7.5), Vector2(2.2, 1.3), -14.0],
		[Vector3(-10.5, 0.014, -4.8), Vector2(3.0, 1.7), 6.0],
		[Vector3(-3.0, 0.014, 6.8), Vector2(2.5, 1.5), -18.0],
	]
	for i in puddle_spots.size():
		var ps: Array = puddle_spots[i]
		for sgn in [1.0, -1.0]:
			var pp: Vector3 = ps[0]
			var pmi := _mesh_instance(root, "Puddle", _soft_stain_mesh(i % 3),
				puddle, Vector3(pp.x * sgn, pp.y, pp.z * sgn), float(ps[2]),
				Vector3(ps[1].x * 0.62, 1.0, ps[1].y * 0.62)) # env-dec22 puddles read at eye height
			pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# ground-dec22: concrete expansion joints — dark soft seams on
	# a 7 m yard grid, broken/worn, same paint draw. Gives the
	# asphalt a slab structure instead of one endless sheet.
	var joint := paint.duplicate() as StandardMaterial3D
	joint.albedo_color = Color(0.20, 0.20, 0.205, 0.14) # faint seam on light slabs
	var jrng := RandomNumberGenerator.new()
	jrng.seed = 20261223
	for gx in range(-21, 22, 7):
		var jt := -_bounds.y + 1.0
		while jt < _bounds.y - 2.0:
			var jseg := jrng.randf_range(4.5, 7.5)
			if jrng.randf() > 0.05: # ground-twin-dec22 joints near-continuous
				var jmi := _mesh_instance(root, "Joint", _soft_strip_mesh(0.6),
					joint, Vector3(float(gx), 0.009, jt + jseg / 2.0), 90.0,
					Vector3(jseg, 1.0, 0.18)) # shadow-grade-dec22 seam width, not a stripe
				jmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			jt += jseg + jrng.randf_range(0.1, 0.6)
	for gz in range(-14, 15, 7):
		var jt2 := -_bounds.x + 1.0
		while jt2 < _bounds.x - 2.0:
			var jseg2 := jrng.randf_range(4.5, 7.5)
			if jrng.randf() > 0.05: # ground-twin-dec22 joints near-continuous
				var jmi2 := _mesh_instance(root, "Joint", _soft_strip_mesh(0.6),
					joint, Vector3(jt2 + jseg2 / 2.0, 0.009, float(gz)), 0.0,
					Vector3(jseg2, 1.0, 0.18)) # shadow-grade-dec22
				jmi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			jt2 += jseg2 + jrng.randf_range(0.1, 0.6)
	# ground-dec22: crack chains + tyre scuffs — short dark jagged
	# strip segments wandering across lanes, rotational pairs.
	for i in 10: # depth-dec22 diet: tyre tracks below replace 6 chains
		var cx := jrng.randf_range(-_bounds.x + 3.0, _bounds.x - 3.0)
		var cz := jrng.randf_range(-_bounds.y + 3.0, _bounds.y - 3.0)
		var ang := jrng.randf_range(0.0, 360.0)
		var wide := 0.30 if i % 4 == 0 else 0.09 # every 4th = tyre scuff
		for sgn in [1.0, -1.0]:
			var px: float = cx * sgn
			var pz: float = cz * sgn
			var pa: float = ang
			for k in 3:
				var seglen := jrng.randf_range(0.9, 1.7)
				var cmi := _mesh_instance(root, "Crack", _soft_strip_mesh(0.8),
					joint, Vector3(px, 0.010, pz), pa,
					Vector3(seglen, 1.0, wide))
				cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				px += cos(deg_to_rad(pa)) * seglen * 0.85
				pz -= sin(deg_to_rad(pa)) * seglen * 0.85
				pa += jrng.randf_range(-38.0, 38.0)
	# depth-dec22 tyre tracks: paired dark scuff lines running
	# the lanes (rotational pairs), the parallax cue a flat
	# stain never gives — twin lines converge with distance.
	var track_specs := [
		[Vector3(-16.0, 0.010, -1.2), 2.0], [Vector3(-4.0, 0.010, 11.8), -3.0],
		[Vector3(8.0, 0.010, -12.4), 4.0], [Vector3(-20.0, 0.010, 8.0), 88.0],
	]
	for spec in track_specs:
		for sgn in [1.0, -1.0]:
			var base: Vector3 = spec[0]
			var ang := float(spec[1]) + (0.0 if sgn > 0.0 else 180.0)
			var dir := Vector3(cos(deg_to_rad(ang)), 0, -sin(deg_to_rad(ang)))
			var side_v := Vector3(-dir.z, 0, dir.x)
			for track in [-0.42, 0.42]:
				var at: Vector3 = Vector3(base.x * sgn, base.y, base.z * sgn) \
					+ side_v * float(track) - dir * 4.5
				for k in 3:
					var tmi := _mesh_instance(root, "TyreTrack",
						_soft_strip_mesh(0.55), joint, at + dir * (float(k) * 3.1),
						ang, Vector3(3.4, 1.0, 0.30))
					tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# depth-dec22 concrete slab patches: 3.5 cm repair slabs with
	# real edges that catch the sun and parallax against the
	# asphalt (rotational pairs, concrete family cast-off draw).
	# Visual only, below step height, clear of spawn doors.
	var slab_specs := [
		[Vector2(-10.5, -6.2), Vector2(3.4, 2.2), 3.0],
		[Vector2(-18.0, 3.8), Vector2(2.6, 1.8), -5.0],
		[Vector2(-5.5, 14.6), Vector2(3.8, 2.0), 2.0],
		# layout-exact2-dec23: (0, +/-8.6) centre pair removed —
		# even retinted it read as a warm rectangle in the open
		# apron (black in baseline, tan in r1-r3).
		[Vector2(-23.0, -11.5), Vector2(3.0, 2.6), 6.0],
		[Vector2(-13.0, 6.8), Vector2(2.2, 3.2), -2.0],
	]
	# Dark tints: the concrete remap lift rendered the first
	# pass as pale paper sheets (depth-after wall_north).
	# layout-exact2-dec23: slab tints were near-black for the old
	# dark floor; on the light wet apron the (0, +/-8.6) pair read
	# as a black rectangle centre-right foreground + pale slab
	# left (centre_lane). Mid-grey wet repair concrete instead:
	# a patch slightly darker than the apron, never a black hole.
	var slab_mats := [_concrete_mat(Color(0.22, 0.23, 0.25)),
		_concrete_mat(Color(0.20, 0.21, 0.23))] # r3 darker: r2 still tan/pale in sun
	for i in slab_specs.size():
		var sp: Array = slab_specs[i]
		for sgn in [1.0, -1.0]:
			var c: Vector2 = sp[0]
			var sz: Vector2 = sp[1]
			_bd_box(root, "SlabPatch",
				Vector3(c.x * sgn, 0.017, c.y * sgn),
				Vector3(sz.x, 0.035, sz.y), slab_mats[i % 2],
				float(sp[2]) + (0.0 if sgn > 0.0 else 180.0))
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

# --- CC0 asset cover (visual3 Dry Dock pivot, Patrick 2026-12-21) --
## Real modelled props replace boxy procedural cover on Dry Dock:
## Zombie Quarantine Streets (3DAssets.dev, CC0 1.0, licence in
## assets/props/zombie-quarantine-streets/README.md + CREDITS.md).
## The pack is flat-colour with a shared 7-colour palette; palette
## roles are remapped onto the existing Poly Haven PBR tint-bake
## families, so modelled silhouettes get photographic materials
## and the merged draw count does not move. Load pattern copied
## from arena_pvp.gd (PackedScene first for exported packs, raw
## GLB fallback, static template cache). Design/licence record:
## docs/visual3-drydock-cc0-dec21.md.
const CC0_DIR := "res://assets/props/zombie-quarantine-streets/"
const CC0_CONTAINER := CC0_DIR + "zombie-quarantine-streets-shipping-container-barricade-f9f58463.glb"
const CC0_CRATE := CC0_DIR + "zombie-quarantine-streets-sealed-supply-crate-e2af1a24.glb"
const CC0_DRUMS := CC0_DIR + "zombie-quarantine-streets-fuel-drum-pair-8591f276.glb"
const CC0_JERSEY := CC0_DIR + "zombie-quarantine-streets-concrete-jersey-barrier-fe81cf2f.glb"
const CC0_GENERATOR := CC0_DIR + "zombie-quarantine-streets-diesel-generator-b63e7795.glb"
const CC0_REEL := CC0_DIR + "zombie-quarantine-streets-empty-cable-reel-aabe27c2.glb"
const CC0_SANDBAG := CC0_DIR + "zombie-quarantine-streets-sandbag-wall-6c08585c.glb"
const CC0_PLATES := CC0_DIR + "zombie-quarantine-streets-stacked-road-plates-ff335a1c.glb"
const CC0_BOOTH := CC0_DIR + "zombie-quarantine-streets-guard-booth-0f9d35d9.glb"
const CC0_TOWER := CC0_DIR + "zombie-quarantine-streets-searchlight-tower-a4ecd9f5.glb"
## Yard-dec22 sourced assets (tools/build_yard_assets.py; licence
## record in CREDITS.md/SOURCES.md): Poly Haven CC0 props
## (barrel_03, Barrel_01, cement_bag, old_tyre, trashbag),
## Lucian Pavel CC0 slat crate and James White CC-BY 2.0 pallet,
## all decimated to phone tris with UVs remapped into ONE atlas
## (assets/textures/yard_props_atlas_1k.jpg) bound by _yard_mat —
## the whole prop set merges to a single extra draw. Structures
## are 3DAssets.dev CC0 (gantry crane, floodlight mast, scaffold
## run, staging tower), flat colours remapped onto the existing
## PBR tint-bake families (+0 draws). Budget: the Iron Rift
## sandbag/jersey dressing outside the walls (5,412 tris, 2
## draws, barely seen) was retired to fund this pass; map 1
## stays under 115k tris / 12 meshes (test_prop_density.gd).
const YARD_DIR := "res://assets/props/yard-dec22/"
const YARD_CRATE := YARD_DIR + "slat-crate.glb"
const YARD_PALLET := YARD_DIR + "pallet.glb"
const YARD_BARREL_BLUE := YARD_DIR + "barrel-blue.glb"
const YARD_BARREL_RED := YARD_DIR + "barrel-red.glb"
const YARD_CEMENT := YARD_DIR + "cement-bag.glb"
const YARD_TYRE := YARD_DIR + "old-tyre.glb"
const YARD_TRASHBAG := YARD_DIR + "trashbag.glb"
const YARD_GANTRY := YARD_DIR + "gantry-crane.glb"
const YARD_FLOODLIGHT := YARD_DIR + "floodlight-mast.glb"
const YARD_SCAFFOLD := YARD_DIR + "scaffold-run.glb"
const YARD_STAGING := YARD_DIR + "staging-tower.glb"
# cc0-4k-dec23 props decimated from Poly Haven 4K masters into
# the same 4x4 atlas (tools/build_cc0_4k_props.py).
const YARD_GENERATOR := YARD_DIR + "generator.glb"
const YARD_JERRYCAN := YARD_DIR + "jerrycan.glb"
const YARD_MILITARY_CRATE := YARD_DIR + "military-crate.glb"
const YARD_BARRIER02 := YARD_DIR + "barrier02.glb"
const YARD_PROPANE := YARD_DIR + "propane.glb"
static var _yard_mat_cache: StandardMaterial3D

static func _yard_mat() -> StandardMaterial3D:
	if _yard_mat_cache == null:
		_yard_mat_cache = StandardMaterial3D.new()
		# 4x4 atlas tiered 2K/1K/512 (2K excluded from APK;
		# phones resolve 1K High/Medium, 512 Low).
		_yard_mat_cache.albedo_texture = _tex(TextureTiers.path(
			"res://assets/textures/yard_props_atlas"))
		_yard_mat_cache.roughness = 0.82
		_yard_mat_cache.metallic = 0.0
		_yard_mat_cache.metallic_specular = 0.35
		_yard_mat_cache.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_yard_mat_cache.set_meta("tint_bake_group", "yard_props")
	return _yard_mat_cache

## Place a yard GLB fitted to `size` (centred on pos, base at
## pos.y - size.y/2, same contract as _cc0_prop). Atlas props
## take the shared atlas material; structures remap each flat
## source colour onto an existing tint-bake family by role.
## Returns false if the GLB failed so callers keep a fallback.
func _yard_prop(root: Node3D, node_name: String, path: String,
		pos: Vector3, size: Vector3, rot_deg: float,
		structure: bool = false) -> bool:
	var entry := _cc0_template(path)
	if entry.is_empty():
		return false
	var aabb: AABB = entry["aabb"]
	var inst := (entry["scene"] as Node3D).duplicate() as Node3D
	inst.name = node_name
	var scl := Vector3(size.x / aabb.size.x, size.y / aabb.size.y,
		size.z / aabb.size.z)
	inst.scale = scl
	inst.rotation.y = deg_to_rad(rot_deg)
	var centre_off := Basis(Vector3.UP, deg_to_rad(rot_deg)) * Vector3(
		aabb.get_center().x * scl.x, 0.0, aabb.get_center().z * scl.z)
	inst.position = Vector3(pos.x - centre_off.x,
		pos.y - size.y / 2.0 - aabb.position.y * scl.y,
		pos.z - centre_off.z)
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
			if structure else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for surf in mi.mesh.get_surface_count():
			if structure:
				var mat := mi.mesh.surface_get_material(surf) as StandardMaterial3D
				var col := mat.albedo_color if mat != null else Color.GRAY
				mi.set_surface_override_material(surf,
					_yard_structure_mat(col))
			else:
				mi.set_surface_override_material(surf, _yard_mat())
	root.add_child(inst)
	return true

## Flat structure colour -> existing PBR family (retexture via
## the yard's own steel/concrete, never the toy flat colour).
func _yard_structure_mat(col: Color) -> Material:
	if col.r > 0.8 and col.g > 0.55 and col.b < 0.25:
		return _tint_mat(2) # safety yellow -> shipping orange
	if col.r > 0.4 and col.g < 0.35 and col.b < 0.25:
		return _tint_mat(0) # rust accent
	if col.r < 0.25 and col.g < 0.25 and col.b < 0.25:
		return _steel_mat(Color(0.22, 0.25, 0.30), true) # dark frame
	if col.r > 0.85 and col.g > 0.85 and col.b > 0.8:
		return _concrete_mat(Color(0.62, 0.62, 0.60)) # pale deck/cabin
	return _steel_mat(Color(0.45, 0.50, 0.56), true) # galvanised frame

## Backdrop structures (yard-dec22): real gantry crane over the
## north rows (replaces the procedural NW crane; SE keeps the
## procedural one for variety), floodlight masts on the NW/SE
## corners (procedural masts stay NE/SW), staging towers outside
## the NE/SW corners, scaffold runs against the west/east walls
## and a procedural watchtower pair on the N/S skyline like the
## reference. All outside the play space or hugging walls: no
## collision, footprint, navmesh or sightline change; 180-degree
## rotational pairs preserve symmetry.
func _add_yard_structures(root: Node3D) -> void:
	var bx := _bounds.x
	var bz := _bounds.y
	var map1 := int(map_def.get("id", 0)) == 0
	_bd_shadow(root, Vector3(-19, 0.015, -bz - 17.0), Vector2(25, 9))
	# Portal axis toward the yard (rot 90): beam recedes over the
	# north rows like the reference cranes; rot 0 read as a bridge.
	if not _yard_prop(root, "YardGantry", YARD_GANTRY,
			Vector3(-19, 7.2, -bz - 19.0), Vector3(23.1, 14.4, 6.1),
			90.0, true):
		_bd_crane(root, Vector3(-19, 0, -bz - 17.0), 1.0, 1.0, true)
	# layout-exact-dec23: map 1 floodlight NE at (20,-28), 15 m,
	# so its head/pole stand upper-left behind the blue stack in
	# centre_lane (reference), twin SW; Dry Dock keeps NW/SE
	# corners at 12.1 m.
	var flood_specs := [[20.0, -28.0, 135.0], [-20.0, 28.0, 315.0]] if map1 \
		else [[-1.0, -1.0, 45.0], [1.0, 1.0, 225.0]]
	for spec in flood_specs:
		var at := Vector3(spec[0], 7.5, spec[1]) if map1 else Vector3(
			spec[0] * (bx + 7.0), 6.05, spec[1] * (bz + 7.0))
		var flood_size := Vector3(3.0, 15.0, 1.5) if map1 \
			else Vector3(2.6, 12.1, 1.35)
		_bd_shadow(root, Vector3(at.x, 0.015, at.z), Vector2(3.2, 3.2))
		if not _yard_prop(root, "YardFloodlight", YARD_FLOODLIGHT,
				at, flood_size, spec[2], true):
			_bd_mast(root, Vector3(at.x, 0, at.z))
	# layout-twin-dec23: map 1 staging towers SE/NW, taller
	# (10.5 m scaffold tower right-centre background, reference);
	# Dry Dock keeps NE/SW at 7 m.
	var staging_specs := [[1.0, 1.0, 200.0], [-1.0, -1.0, 20.0]] if map1 \
		else [[1.0, -1.0, 20.0], [-1.0, 1.0, 200.0]]
	var staging_h := 11.0 if map1 else 7.0 # layout-exact-dec23: 13 m scaffold towered over the orange stack
	for spec in staging_specs:
		var soff := 1.0 if map1 else 6.0
		var at := Vector3(spec[0] * (bx + soff), staging_h / 2.0,
			spec[1] * 10.0 if map1 else spec[1] * (bz + soff))
		_bd_shadow(root, Vector3(at.x, 0.015, at.z), Vector2(3.4, 3.4))
		_yard_prop(root, "YardStaging", YARD_STAGING, at,
			Vector3(2.16, staging_h, 2.16), spec[2], true)
	if int(map_def.get("id", 0)) == 0:
		for spec in [[-1.0, -6.5, 90.0], [1.0, 6.5, 270.0]]:
			var at := Vector3(spec[0] * (bx - 0.5), 1.58, spec[1])
			_bd_shadow(root, Vector3(at.x, 0.02, at.z),
				Vector2(4.6, 1.6), spec[2])
			_yard_prop(root, "YardScaffold", YARD_SCAFFOLD, at,
				Vector3(4.0, 3.16, 0.95), spec[2], true)
	if map1:
		# layout-exact-dec23: watchtower prominent centre-left
		# background from centre_lane (reference) — just outside
		# the east wall at z=-11 in an opened backdrop bay (rows
		# A/B skip that bay in _add_backdrop), legs+cabin visible
		# instead of a cabin poking over stack rows on the axis.
		# Rotational twin outside the west wall.
		_bd_watchtower(root, Vector3(bx + 7.2, 0, -11.0), -90.0, 1.6) # layout-exact2-dec23 larger/more prominent
		_bd_watchtower(root, Vector3(-bx - 7.2, 0, 11.0), 90.0, 1.6)
	else:
		_bd_watchtower(root, Vector3(6.0, 0, -bz - 13.5), 0.0)
		_bd_watchtower(root, Vector3(-6.0, 0, bz + 13.5), 180.0)

## Procedural watchtower (hybrid verdict: the sourced guard
## towers were 7.6k tris/flat or off-era; this is ~360 tris in
## existing families): braced steel legs, glazed cabin band,
## pale cabin, roof slab, ladder rails. Backdrop only.
func _bd_watchtower(root: Node3D, pos: Vector3, rot_deg: float,
		h_scale: float = 1.0) -> void:
	var steel := _steel_mat(Color(0.34, 0.38, 0.44), true)
	var cabin := _concrete_mat(Color(0.60, 0.60, 0.57))
	var glass := _steel_mat(Color(0.16, 0.22, 0.28), true)
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot_deg))
	var lp := func(lx: float, ly: float, lz: float) -> Vector3:
		return pos + basis_y * Vector3(lx, ly * h_scale, lz)
	_bd_shadow(root, pos + Vector3(0, 0.015, 0), Vector2(5.2, 5.2), rot_deg)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_bd_beam(root, lp.call(sx * 1.7, 0.0, sz * 1.7),
				lp.call(sx * 1.25, 6.4, sz * 1.25), 0.22, steel)
		_bd_beam(root, lp.call(sx * 1.62, 0.4, -1.62),
			lp.call(sx * 1.3, 6.0, 1.3), 0.12, steel)
		_bd_beam(root, lp.call(sx * 1.62, 0.4, 1.62),
			lp.call(sx * 1.3, 6.0, -1.3), 0.12, steel)
	var wf := 0.85 + 0.15 * h_scale # layout-exact2-dec23 cabin width follows height
	_bd_box(root, "WatchtowerDeck", lp.call(0, 6.55, 0),
		Vector3(3.6 * wf, 0.3 * h_scale, 3.6 * wf), steel, rot_deg)
	_bd_box(root, "WatchtowerCabin", lp.call(0, 7.85, 0),
		Vector3(3.1 * wf, 2.3 * h_scale, 3.1 * wf), cabin, rot_deg)
	_bd_box(root, "WatchtowerGlass", lp.call(0, 8.55, 0),
		Vector3(3.18 * wf, 0.62 * h_scale, 3.18 * wf), glass, rot_deg)
	_bd_box(root, "WatchtowerRoof", lp.call(0, 9.2, 0),
		Vector3(3.9 * wf, 0.28 * h_scale, 3.9 * wf), steel, rot_deg)
	for lx in [-0.35, 0.35]: # ladder rails on the yard face
		_bd_beam(root, lp.call(lx, 0.0, 1.95), lp.call(lx, 6.55, 1.8),
			0.07, steel)
	for i in 9:
		var ly := (0.7 + float(i) * 0.65) * h_scale
		_bd_beam(root, lp.call(-0.35, ly, 1.95 - ly * 0.023),
			lp.call(0.35, ly, 1.95 - ly * 0.023), 0.05, steel)

static var _cc0_templates: Dictionary = {}

static func _cc0_template(path: String) -> Dictionary:
	if _cc0_templates.has(path):
		return _cc0_templates[path]
	var scene: Node3D = null
	if ResourceLoader.exists(path, "PackedScene"):
		var packed := ResourceLoader.load(path, "PackedScene") as PackedScene
		if packed != null:
			scene = packed.instantiate() as Node3D
	if scene == null:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(path, state) == OK:
			scene = doc.generate_scene(state) as Node3D
	if scene == null:
		push_error("[ArenaNeon] CC0 GLB failed to load: %s" % path)
		_cc0_templates[path] = {}
		return {}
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
		aabb = ga if first else aabb.merge(ga)
		first = false
	var entry := {"scene": scene, "aabb": aabb}
	_cc0_templates[path] = entry
	return entry

## Palette-role material for a CC0 surface: the pack's slate is the
## primary (caller-chosen identity material); every other palette
## colour maps to a fixed muted PBR family member.
func _cc0_role_mat(col: Color, primary: Material) -> Material:
	# Nearest palette colour (exact is_equal_approx never matched:
	# GLB linear->sRGB conversion shifts the 4th decimal, cc0b).
	var palette := [
		[Color(0.5838, 0.6343, 0.5371), primary], # green-grey body
		[Color(0.4366, 0.4956, 0.5169), _tint_mat(4)], # slate frame
		[Color(0.821, 0.7152, 0.41), _tint_mat(3)], # tan accent
		[Color(0.65, 0.5657, 0.4614), _tint_mat(6)], # brown planks
		[Color(0.7484, 0.7484, 0.7152), _tint_mat(7)], # light concrete
		[Color(0.865, 0.865, 0.8095), _tint_mat(4)], # cream
	]
	var best: Material = _tint_mat(5)
	var best_d := 1e9
	for entry in palette:
		var pc: Color = entry[0]
		var d := Vector3(col.r - pc.r, col.g - pc.g, col.b - pc.b).length()
		if d < best_d:
			best_d = d
			best = entry[1]
	return best

## Place a CC0 prop fitted to `size` (centred on pos, base at
## pos.y - size.y/2), materials remapped, merged by _merge_static
## like all layout cover. Returns false if the GLB failed so the
## caller keeps the procedural visual (never a hole in cover).
func _cc0_prop(root: Node3D, node_name: String, path: String,
		pos: Vector3, size: Vector3, rot_deg: float,
		primary: Material, shadow_off: bool = false) -> bool:
	var entry := _cc0_template(path)
	if entry.is_empty():
		return false
	var aabb: AABB = entry["aabb"]
	var inst := (entry["scene"] as Node3D).duplicate() as Node3D
	inst.name = node_name
	var scl := Vector3(size.x / aabb.size.x, size.y / aabb.size.y,
		size.z / aabb.size.z)
	inst.scale = scl
	inst.rotation.y = deg_to_rad(rot_deg)
	var centre_off := Basis(Vector3.UP, deg_to_rad(rot_deg)) * Vector3(
		aabb.get_center().x * scl.x, 0.0, aabb.get_center().z * scl.z)
	inst.position = Vector3(pos.x - centre_off.x,
		pos.y - size.y / 2.0 - aabb.position.y * scl.y,
		pos.z - centre_off.z)
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
			if shadow_off else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for surf in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(surf) as StandardMaterial3D
			if mat != null:
				mi.set_surface_override_material(surf,
					_cc0_role_mat(mat.albedo_color, primary))
	root.add_child(inst)
	return true

## Edge prop density (texprops-props, 2026-12-22): real CC0 models
## (Zombie Quarantine Streets, 3DAssets.dev, CC0 1.0 — CREDITS.md)
## hug walls/container faces in dead pockets on BOTH maps, filling
## the gaps between the procedural _add_props clusters (map 1) and
## the sparse Dry Dock dressing. Visual only: no collision,
## footprint, navmesh, spawn or sightline change; depth off the
## face stays <=0.95 m so lanes/connectors/doors stay clear (same
## rule as _add_props). Map 1 spots are 180-degree rotational
## pairs, Dry Dock spots x-mirror pairs (each map's symmetry).
## Materials are the existing tint-bake families with cast-shadow
## ON, so _merge_static folds every prop into draws that already
## exist (+0 draws; measured in test_prop_density.gd). Model tris:
## crate 48, plates 48, generator 96, reel 120, sandbag 144,
## drum pair 320 — whole pass ~3k tris per map. Pallets/tires have
## no CC0 model in the repo: original procedural geometry
## (_prop_pallet slats, _tire_stack torus), same merged families.
func _edge_prop(root: Node3D, path: String, pos: Vector3,
		size: Vector3, rot_deg: float, tint: int) -> void:
	_bd_shadow(root, Vector3(pos.x, 0.02, pos.z),
		Vector2(size.x + 1.0, size.z + 1.0), rot_deg)
	_cc0_prop(root, "EdgeProp", path, pos, size, rot_deg,
		_tint_mat(tint))

## Stack of three worn tires (no CC0 tire model in repo): one
## shared low-segment torus (12x6 = 144 tris/tire) in the dark
## concrete tint-bake family — rough near-black rubber read, no
## new merged draw. Slight per-tire yaw/offset so the stack does
## not read as one extruded ring.
func _tire_stack(root: Node3D, pos: Vector3) -> void:
	_bd_shadow(root, pos + Vector3(0, 0.02, 0), Vector2(1.4, 1.4))
	var tire := TorusMesh.new()
	tire.inner_radius = 0.16
	tire.outer_radius = 0.38
	tire.rings = 10 # depth-dec22 diet: 144 -> 100 tris/tire
	tire.ring_segments = 5
	var rubber := _concrete_mat(Color(0.15, 0.16, 0.18))
	for i in 3:
		var off := Vector3(0.02 * float(i % 2), 0.11 + float(i) * 0.21,
			-0.015 * float(i))
		_mesh_instance(root, "TireStack", tire, rubber, pos + off,
			float(i) * 23.0)

## Pallet (procedural slats) carrying a real CC0 supply crate.
func _pallet_crate(root: Node3D, pos: Vector3, rot_deg: float) -> void:
	_bd_shadow(root, pos + Vector3(0, 0.02, 0), Vector2(2.3, 1.9),
		rot_deg)
	# yard-dec22: real James White pallet (CC-BY, atlas) on map 1;
	# Dry Dock keeps procedural slats (no atlas draw there).
	if int(map_def.get("id", 0)) != 0 or not _yard_prop(root,
			"YardPallet", YARD_PALLET, pos + Vector3(0, 0.08, 0),
			Vector3(1.35, 0.16, 1.1), rot_deg):
		_prop_pallet(root, pos, rot_deg)
	_cc0_prop(root, "EdgeProp", CC0_CRATE,
		pos + Vector3(0, 0.18 + 0.4, 0), Vector3(0.95, 0.8, 0.8),
		rot_deg + 4.0, _tint_mat(6))

func _add_edge_props(root: Node3D) -> void:
	if int(map_def.get("id", 0)) == 0:
		# Map 1: [path, pos, size, rot, tint], each + 180-degree pair.
		var spots := [
			[CC0_DRUMS, Vector3(-14.2, 0.45, -17.45), Vector3(1.25, 0.9, 0.75), 0.0, 3],
			[CC0_PLATES, Vector3(18.3, 0.16, -17.55), Vector3(2.0, 0.32, 0.8), 0.0, 4],
			[CC0_SANDBAG, Vector3(25.9, 0.38, -17.55), Vector3(2.2, 0.75, 0.45), 0.0, 2],
			[CC0_REEL, Vector3(-27.35, 0.4, 10.5), Vector3(1.33, 0.8, 0.85), 90.0, 3],
		]
		for spec in spots:
			var p: Vector3 = spec[1]
			_edge_prop(root, spec[0], p, spec[2], spec[3], int(spec[4]))
			_edge_prop(root, spec[0], Vector3(-p.x, p.y, -p.z),
				spec[2], float(spec[3]) + 180.0, int(spec[4]))
		# cc0-4k-dec23: Poly Haven portable generator (698 tris
		# decimated from 26.4k) replaces the 96-tri CC0 generator
		# at the NW corner + rotational pair, native proportions.
		for s in [1.0, -1.0]:
			_bd_shadow(root, Vector3(s * -24.6, 0.02, s * -17.4),
				Vector2(2.2, 1.8))
			if not _yard_prop(root, "YardGenerator", YARD_GENERATOR,
					Vector3(s * -24.6, 0.48, s * -17.4),
					Vector3(1.35, 0.95, 0.93), 0.0 if s > 0.0 else 180.0):
				_edge_prop(root, CC0_GENERATOR,
					Vector3(s * -24.6, 0.68, s * -17.45),
					Vector3(1.6, 1.35, 0.85), 0.0 if s > 0.0 else 180.0, 2)
		# Crate stack, north wall gap between barrels and pallet.
		for s in [1.0, -1.0]:
			var base := Vector3(s * 11.6, 0.0, -s * 17.4)
			_edge_prop(root, CC0_CRATE, base + Vector3(-s * 0.45, 0.43, 0),
				Vector3(0.85, 0.85, 0.8), 0.0 if s > 0.0 else 180.0, 6)
			_edge_prop(root, CC0_CRATE, base + Vector3(s * 0.45, 0.4, 0.05),
				Vector3(0.8, 0.8, 0.75), 7.0 if s > 0.0 else 187.0, 6)
			_cc0_prop(root, "EdgeProp", CC0_CRATE,
				base + Vector3(-s * 0.42, 1.2, 0), Vector3(0.7, 0.7, 0.65),
				-9.0 if s > 0.0 else 171.0, _tint_mat(6))
			# Tire stack against the divider face, clear of the
			# connector barrier and centre crate.
			_tire_stack(root, Vector3(s * 9.3, 0.0, -s * 8.62))
			# Pallet + crate against the spawn-base side wall.
			_pallet_crate(root, Vector3(-s * 27.35, 0.0, -s * 14.6), 90.0)
		return
	# Dry Dock: x-mirror pairs. Hall back wall, hall wall apron
	# face (between side doors), alley south wall, shed wall.
	for s in [-1.0, 1.0]:
		_edge_prop(root, CC0_DRUMS, Vector3(s * 8.8, 0.45, -17.45),
			Vector3(1.25, 0.9, 0.75), 0.0, 3)
		_tire_stack(root, Vector3(s * 12.55, 0.0, -17.4))
		_edge_prop(root, CC0_CRATE, Vector3(s * 9.8, 0.45, -8.9),
			Vector3(0.9, 0.9, 0.8), 5.0 * s, 6)
		_cc0_prop(root, "EdgeProp", CC0_CRATE,
			Vector3(s * 9.8, 1.25, -8.9), Vector3(0.7, 0.7, 0.65),
			-8.0 * s, _tint_mat(6))
		_edge_prop(root, CC0_GENERATOR, Vector3(s * 19.4, 0.65, -7.95),
			Vector3(1.5, 1.3, 0.8), 0.0, 2)
		_edge_prop(root, CC0_PLATES, Vector3(s * 16.4, 0.16, 7.95),
			Vector3(2.0, 0.32, 0.9), 0.0, 4)
		_edge_prop(root, CC0_SANDBAG, Vector3(s * 12.3, 0.38, 17.55),
			Vector3(2.2, 0.75, 0.45), 180.0, 2)
		_tire_stack(root, Vector3(s * 4.3, 0.0, 17.45))
		_pallet_crate(root, Vector3(s * 24.0, 0.0, 17.35), 0.0)

## Dry Dock CC0 dressing: mirrored pairs in dead pockets (visual
## only, no collision/footprint/navmesh change), plus guard
## booths/searchlight towers outside the walls in the backdrop.
func _add_cc0_dressing(root: Node3D) -> void:
	_add_edge_props(root)
	if int(map_def.get("id", 0)) != 1:
		return
	var props := [
		[CC0_GENERATOR, Vector3(-19.0, 0.9, -16.6), Vector3(1.8, 1.8, 1.0), 0.0, 2],
		[CC0_GENERATOR, Vector3(19.0, 0.9, -16.6), Vector3(1.8, 1.8, 1.0), 180.0, 2],
		[CC0_REEL, Vector3(-19.0, 0.4, 16.7), Vector3(1.4, 0.8, 1.33), 20.0, 3],
		[CC0_REEL, Vector3(19.0, 0.4, 16.7), Vector3(1.4, 0.8, 1.33), 200.0, 3],
		[CC0_SANDBAG, Vector3(-6.8, 0.38, -7.6), Vector3(2.98, 0.75, 0.45), 0.0, 2],
		[CC0_SANDBAG, Vector3(6.8, 0.38, 7.6), Vector3(2.98, 0.75, 0.45), 180.0, 2],
		[CC0_PLATES, Vector3(-23.5, 0.16, 3.4), Vector3(2.18, 0.32, 1.5), 90.0, 4],
		[CC0_PLATES, Vector3(23.5, 0.16, -3.4), Vector3(2.18, 0.32, 1.5), 270.0, 4],
	]
	for spec in props:
		_cc0_prop(root, "CC0Dressing", spec[0], spec[1], spec[2],
			spec[3], _tint_mat(int(spec[4])))
	# Outside the walls: real booths/towers in the backdrop ring.
	for side in [-1.0, 1.0]:
		_cc0_prop(root, "CC0Booth", CC0_BOOTH,
			Vector3(side * 32.5, 1.45, -6.0), Vector3(2.3, 2.9, 2.3),
			-90.0 * side, _tint_mat(4), true)
		_cc0_prop(root, "CC0Tower", CC0_TOWER,
			Vector3(side * 32.5, 2.8, 10.0), Vector3(2.0, 5.6, 2.0),
			0.0, _tint_mat(4), true)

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
				# visual3: Dry Dock CC0 barricade; map1 real 6m model.
				if int(map_def.get("id", 0)) == 1 and _cc0_prop(root,
						String(b["name"]) + "CC0", CC0_CONTAINER, pos,
						size, rot, _tint_mat(tint)):
					pass
				else:
					var is_half := size.x < 4.5
					var scl := Vector3(size.x / (3.05 if is_half else 6.1), size.y / 2.6, size.z / 2.44)
					_add_container(root, String(b["name"]) + "Mesh", pos, rot, scl, tint, true, true, true, is_half)
			"tunnel_wall", "tunnel_roof":
				# visual3: muted tunnel rust — tint 0 over the rust
				# albedo read saturated orange-red (redo3 tunnel
				# mouth). Grey-brown tint over the same albedo keeps
				# the rust identity, drops the saturation. Same
				# tint-bake group, so no new merged draw.
				# visual-atlas-dec22: flat saturated red read as a toy
				# frame; desaturate/darken rust, slate roof, dark rails
				# + mouth posts break the single-value box. Same group.
				var tmat := _steel_mat(Color(0.44, 0.18, 0.11), true) # vibrancy-dec22 rust tunnel richer
				if visual == "tunnel_roof":
					tmat = _steel_mat(Color(0.15, 0.28, 0.44), true) # vibrancy-dec22 navy tunnel richer
				var box := BoxMesh.new()
				box.size = size
				_mesh_instance(root, String(b["name"]) + "Mesh", box, tmat, pos, rot)
				if visual == "tunnel_wall":
					var dark := _steel_mat(Color(0.16, 0.13, 0.12), true)
					for i in range(-3, 4):
						var rib := BoxMesh.new()
						rib.size = Vector3(0.14, size.y, 0.34)
						_mesh_instance(root, "TunnelRib", rib, tmat, pos + Vector3(float(i) * 1.05, 0, 0), rot)
					for ry in [-1.18, 1.18]:
						var rail := BoxMesh.new()
						rail.size = Vector3(size.x + 0.06, 0.16, 0.40)
						_mesh_instance(root, "TunnelRail", rail, dark, pos + Vector3(0, ry, 0), rot)
					for px in [-size.x / 2.0, size.x / 2.0]:
						var post := BoxMesh.new()
						post.size = Vector3(0.22, size.y, 0.44)
						_mesh_instance(root, "TunnelPost", post, dark, pos + Vector3(px, 0, 0), rot)
			"crate":
				# yard-dec22: map 1 gets the Lucian slat crate on
				# the shared atlas; Dry Dock keeps its CC0 crate.
				if int(map_def.get("id", 0)) == 0 and _yard_prop(root,
						String(b["name"]) + "Yard", YARD_CRATE, pos, size,
						rot):
					pass
				elif int(map_def.get("id", 0)) == 1 and _cc0_prop(root,
						String(b["name"]) + "CC0", CC0_CRATE, pos, size,
						rot, _tint_mat(6)):
					pass
				else:
					_crate_box_visual(root, b)
			"barrier":
				if int(map_def.get("id", 0)) == 1 and _cc0_prop(root,
						String(b["name"]) + "CC0", CC0_JERSEY, pos, size,
						rot, _tint_mat(7)):
					pass
				else:
					_barrier_visual(root, b)
			"barrel":
				# yard-dec22: CC0 ribbed drums on map 1 too (was
				# Dry Dock only; cheaper than cylinder+rib detail).
				if _cc0_prop(root,
						String(b["name"]) + "CC0", CC0_DRUMS, pos, size,
						rot, _tint_mat(0 if tint == 0 else 1)): # twin-dec22 drums
					pass
				else:
					_barrel_cyl_visual(root, b)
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
				housing.size = Vector3(size.x + 0.15, 0.1, size.z + 0.34)
				_mesh_instance(root, String(b["name"]) + "Housing", housing,
					_tint_mat(4), pos + Vector3(0, 0.07, 0), rot)
				var tube := BoxMesh.new()
				tube.size = Vector3(size.x - 0.1, 0.07, size.z + 0.22)
				var tube_mi := _mesh_instance(root, String(b["name"]) + "Mesh",
					tube, _strip_mat(), pos - Vector3(0, 0.02, 0), rot)
				tube_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Procedural drums (map 1 + CC0 fallback): three cylinders in
## brown-grey/slate, not saturated rust-orange/navy paint.
func _barrel_cyl_visual(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var rot := float(b.get("rot", 0.0))
	var tint := int(b.get("tint", 0))
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.30
	cyl.bottom_radius = 0.30
	cyl.height = 0.9
	cyl.radial_segments = 12 # depth-dec22 diet
	var drum_mat := _tint_mat(0 if tint == 0 else 1) # twin-dec22: rust/navy drums, cream blew white
	for off in [Vector3(-0.32, 0, -0.2), Vector3(0.32, 0, -0.15),
			Vector3(0.0, 0, 0.35)]:
		_mesh_instance(root, String(b["name"]) + "Mesh", cyl, drum_mat,
			pos + off, rot)

## Procedural crate (map 1 + CC0 fallback): box + flush lid.
func _crate_box_visual(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var size: Vector3 = b["size"]
	var rot := float(b.get("rot", 0.0))
	var box := BoxMesh.new()
	box.size = size
	_mesh_instance(root, String(b["name"]) + "Mesh", box, _tint_mat(6), pos, rot)
	var lid := BoxMesh.new()
	lid.size = Vector3(size.x * 0.82, 0.12, size.z * 0.82)
	_mesh_instance(root, String(b["name"]) + "Top", lid, _tint_mat(6),
		pos + Vector3(0, size.y * 0.5 - 0.06, 0), rot)

## Concrete barrier (map 1 + CC0 fallback): jersey-profile mesh
## instead of the old flat BoxMesh slab (Patrick 2026-12-22).
## Toe + sloped face + chamfered top catch separate light bands;
## formwork panel seams, per-panel value drift, base grime and a
## bleached top are baked vertex colour, so detail costs zero
## new draws (same merged concrete family). Lifting eyes +
## off-white marker plates (never yellow) finish the read.
## Collision/footprint unchanged: profile stays inside `size`.
func _barrier_visual(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var size: Vector3 = b["size"]
	var rot := float(b.get("rot", 0.0))
	var along_z := size.z > size.x
	var length := maxf(size.x, size.z)
	var depth := minf(size.x, size.z)
	var mesh_rot := rot + (90.0 if along_z else 0.0)
	# layout-exact2-dec23: darker stained concrete than the shared
	# barrier tint — against the cream stack the row washed out to
	# the same value. Same concrete tint-bake group, no new draw.
	_mesh_instance(root, String(b["name"]) + "Mesh",
		_barrier_mesh(length, size.y, depth),
		_concrete_mat(Color(0.32, 0.33, 0.35)), pos, mesh_rot) # r5 mid concrete: r4 shade face near-black
	_bd_shadow(root, Vector3(pos.x, 0.02, pos.z),
		Vector2(length + 0.8, depth + 1.0), mesh_rot)
	var basis_y := Basis(Vector3.UP, deg_to_rad(mesh_rot))
	# Marker plates on both long faces, seated on the upper face
	# (half-depth 0.40 x depth there), near each end.
	var plate := BoxMesh.new()
	plate.size = Vector3(0.20, 0.08, 0.025)
	var plate_mat := _concrete_mat(Color(0.58, 0.58, 0.56)) # layout-exact2-dec23 pale marker plates read on dark barrier
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var at: Vector3 = pos + basis_y * Vector3(
				sx * (length / 2.0 - 0.42), size.y * 0.26,
				sz * (depth * 0.40 + 0.004))
			_mesh_instance(root, String(b["name"]) + "Marker",
				plate, plate_mat, at, mesh_rot)
	# Cast-in lifting eyes: steel loops half-sunk in the top face.
	if length >= 1.8:
		var eye := TorusMesh.new()
		eye.inner_radius = 0.055
		eye.outer_radius = 0.088
		eye.rings = 10
		eye.ring_segments = 6
		for sx in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			mi.name = String(b["name"]) + "LiftEye"
			mi.mesh = eye
			mi.set_surface_override_material(0, _tint_mat(4))
			var at: Vector3 = pos + basis_y * Vector3(
				sx * length * 0.28, size.y / 2.0 - 0.015, 0.0)
			mi.transform = Transform3D(
				basis_y * Basis(Vector3.RIGHT, PI / 2.0), at)
			root.add_child(mi)

static var _barrier_meshes: Dictionary = {}
static func _barrier_mesh(length: float, height: float, depth: float) -> ArrayMesh:
	var key := "%s|%s|%s" % [length, height, depth]
	if _barrier_meshes.has(key):
		return _barrier_meshes[key]
	# Half-profile (y frac of height, half-depth frac of depth),
	# bottom -> top; shade = baked vertex value (grime -> bleach).
	var half := [
		[-0.50, 0.50, 0.58], [-0.18, 0.50, 0.80],
		[0.10, 0.40, 0.97], [0.42, 0.40, 1.02],
		[0.50, 0.33, 1.14],
	]
	# Full cross-section loop (y, z, shade): right side up, top
	# across, left side down, bottom back.
	var loop: Array = []
	for p in half:
		loop.append([p[0] * height, p[1] * depth, p[2]])
	for i in range(half.size() - 1, -1, -1):
		loop.append([half[i][0] * height, -half[i][1] * depth, half[i][2]])
	# X stations: formwork panels ~0.9 m, dark seam columns at
	# panel joints, slight per-panel value drift.
	var panels := maxi(1, int(round(length / 0.9)))
	var stations: Array = [] # [x, value]
	for i in panels:
		var x0 := -length / 2.0 + length * float(i) / panels
		var x1 := -length / 2.0 + length * float(i + 1) / panels
		var v := 0.96 + 0.07 * fmod(float(i) * 0.618, 1.0)
		if i == 0:
			stations.append([x0, v * 0.92]) # end edge wear-dark
		else:
			stations.append([x0, 0.52]) # seam shadow column
		stations.append([x0 + 0.035, v])
		stations.append([x1 - 0.035, v])
		if i == panels - 1:
			stations.append([x1, v * 0.92])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in stations.size() - 1:
		var xa: float = stations[s][0]
		var xb: float = stations[s + 1][0]
		var va: float = stations[s][1]
		var vb: float = stations[s + 1][1]
		for i in loop.size():
			var p: Array = loop[i]
			var q: Array = loop[(i + 1) % loop.size()]
			if p[0] <= -height / 2.0 + 0.001 and q[0] <= -height / 2.0 + 0.001:
				continue # bottom face sits on the ground
			var n := Vector3(0.0, -(q[1] - p[1]), q[0] - p[0]).normalized()
			_quad_grad(st,
				Vector3(xa, p[0], p[1]), Vector3(xb, p[0], p[1]),
				Vector3(xb, q[0], q[1]), Vector3(xa, q[0], q[1]), n,
				_shade(va * p[2]), _shade(vb * p[2]),
				_shade(vb * q[2]), _shade(va * q[2]))
	# End caps: profile strip, darker cast face + recessed-look
	# centre panel with two tie holes.
	for end in [1.0, -1.0]:
		var xe: float = end * length / 2.0
		var n := Vector3(end, 0.0, 0.0)
		for i in half.size() - 1:
			var p: Array = half[i]
			var q: Array = half[i + 1]
			var a := Vector3(xe, p[0] * height, -p[1] * depth)
			var bb := Vector3(xe, p[0] * height, p[1] * depth)
			var c := Vector3(xe, q[0] * height, q[1] * depth)
			var d := Vector3(xe, q[0] * height, -q[1] * depth)
			if end > 0.0:
				_quad(st, a, bb, c, d, n, _shade(0.86 * p[2]))
			else:
				_quad(st, bb, a, d, c, n, _shade(0.86 * p[2]))
		var px: float = xe + end * 0.006
		var pw := depth * 0.30
		var py0 := -height * 0.30
		var py1 := height * 0.34
		var pa := Vector3(px, py0, -pw)
		var pb := Vector3(px, py0, pw)
		var pc := Vector3(px, py1, pw)
		var pd := Vector3(px, py1, -pw)
		if end > 0.0:
			_quad(st, pa, pb, pc, pd, n, _shade(0.70))
		else:
			_quad(st, pb, pa, pd, pc, n, _shade(0.70))
		for hy in [-height * 0.12, height * 0.16]:
			var hx: float = xe + end * 0.012
			var ha := Vector3(hx, hy - 0.035, -0.035)
			var hb := Vector3(hx, hy - 0.035, 0.035)
			var hc := Vector3(hx, hy + 0.035, 0.035)
			var hd := Vector3(hx, hy + 0.035, -0.035)
			if end > 0.0:
				_quad(st, ha, hb, hc, hd, n, _shade(0.30))
			else:
				_quad(st, hb, ha, hd, hc, n, _shade(0.30))
	st.generate_tangents()
	var mesh := st.commit()
	_barrier_meshes[key] = mesh
	return mesh

## Warm-neutral vertex shade (multiplies the concrete tint).
## shade-dec22: was cool-biased (0.97/0.99/1.03), one more blue
## push on barrier shade sides; now neutral-warm bounce.
static func _shade(v: float) -> Color:
	return Color(v * 1.0, v * 0.995, v * 0.99)

## Quad with per-vertex colours (a, b bottom; c, d top).
static func _quad_grad(st: SurfaceTool, a: Vector3, b: Vector3,
		c: Vector3, d: Vector3, n: Vector3,
		ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	var verts := [a, b, c, a, c, d]
	var cols := [ca, cb, cc, ca, cc, cd]
	for i in verts.size():
		st.set_normal(n)
		st.set_color(cols[i])
		st.set_uv(Vector2(verts[i].x + verts[i].z, verts[i].y))
		st.add_vertex(verts[i])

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
	# Subdivided for the vertex bake (corner-only verts gradient
	# across the whole panel; ribs already carry verts).
	box.subdivide_width = maxi(1, int(ceil(size.x / 2.0)))
	box.subdivide_height = 2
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
	# visual3 warehouse detail: horizontal girt rails + kick plate
	# on both faces in charcoal steel. Shade-side cladding (east
	# screens, alley shed) read as one flat navy slab; the girts
	# catch the sky fill and give the wall a built rhythm.
	var girt_mat := _tint_mat(4)
	for gy in [-size.y * 0.18, size.y * 0.22]:
		for side in [1.0, -1.0]:
			var girt := BoxMesh.new()
			girt.size = Vector3(size.x - 0.05, 0.14, 0.07)
			var gat: Vector3 = pos + basis_y * Vector3(0.0, gy,
				side * (size.z / 2.0 + 0.06))
			_mesh_instance(root, String(b["name"]) + "Girt", girt,
				girt_mat, gat, rot)
	if size.y > 3.0:
		for side in [1.0, -1.0]:
			var kick := BoxMesh.new()
			kick.size = Vector3(size.x - 0.05, 0.5, 0.05)
			var kat: Vector3 = pos + basis_y * Vector3(0.0,
				-size.y / 2.0 + 0.55, side * (size.z / 2.0 + 0.045))
			_mesh_instance(root, String(b["name"]) + "Kick", kick,
				girt_mat, kat, rot)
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
	# visual3: weathered grey steel deck (layout tint 2 grey-green
	# rendered pale streaky mint on top and a black void below).
	var mat := _steel_mat(Color(0.42, 0.48, 0.56), false) # cc0-4k-dec23 box-profile roof
	var box := BoxMesh.new()
	box.size = size
	# Subdivided for the vertex bake: underside verts grade from
	# the lit edge to the dark interior instead of one flat tone.
	box.subdivide_width = maxi(1, int(ceil(size.x / 3.0)))
	box.subdivide_depth = maxi(1, int(ceil(size.z / 3.0)))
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
		_mesh_instance(root, String(b["name"]) + "Fascia", fascia,
			_tint_mat(4), at, rot)
	# visual3 hall ceiling: light-grey underside panel + purlin
	# beams + two extra light-strip rows. The bare slab underside
	# was a pure-black void over the whole hall lane; purlins and
	# strips give it structure at zero new draws (steel_desat /
	# strip families already merge).
	var under := BoxMesh.new()
	under.size = Vector3(size.x - 0.1, 0.05, size.z - 0.1)
	_mesh_instance(root, String(b["name"]) + "Ceiling", under,
		_steel_mat(Color(0.80, 0.83, 0.86), true),
		pos + Vector3(0, -size.y / 2.0 - 0.01, 0), rot)
	var purlins := maxi(2, int(size.x / 2.3))
	for i in purlins + 1:
		var lx := -size.x / 2.0 + size.x * float(i) / float(purlins)
		var purlin := BoxMesh.new()
		purlin.size = Vector3(0.16, 0.3, size.z - 0.15)
		_mesh_instance(root, String(b["name"]) + "Purlin", purlin,
			_concrete_mat(Color(0.34, 0.38, 0.46)),
			pos + basis_y * Vector3(lx, -size.y / 2.0 - 0.16, 0.0), rot)
	for lz in [-size.z * 0.28, size.z * 0.28]:
		# Segmented fixtures with gaps, not one continuous bar.
		var fixtures := maxi(2, int(size.x / 4.6))
		for fi in fixtures:
			var lx := -size.x / 2.0 + size.x * (float(fi) + 0.5) / float(fixtures)
			var housing := BoxMesh.new()
			housing.size = Vector3(3.1, 0.09, 0.58)
			_mesh_instance(root, String(b["name"]) + "StripHousing",
				housing, _tint_mat(4),
				pos + basis_y * Vector3(lx, -size.y / 2.0 - 0.3, lz), rot)
			var tube := BoxMesh.new()
			tube.size = Vector3(2.9, 0.06, 0.4)
			var tube_mi := _mesh_instance(root,
				String(b["name"]) + "StripTube", tube, _strip_mat(),
				pos + basis_y * Vector3(lx, -size.y / 2.0 - 0.36, lz), rot)
			tube_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Column (hall pillar / crane leg / awning post): steel shaft,
## concrete base plate, capital plate.
func _pillar_visual(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var size: Vector3 = b["size"]
	var rot := float(b.get("rot", 0.0))
	# visual3: cast-concrete columns (hall pillars, crane legs,
	# roller posts) - tint-4 steel streak albedo read as tan timber.
	var mat := _concrete_mat(Color(0.45, 0.49, 0.57))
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
	# visual3: long beams (gantry crane bridge/rails) galvanised
	# steel; layout tint 3 brown-grey read as rusty timber. Short
	# beams (roller lintels) keep their base-identity tint.
	var mat := _steel_mat(Color(0.56, 0.61, 0.68), true) \
		if maxf(size.x, size.z) >= 6.0 else _tint_mat(int(b.get("tint", 4)))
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
	# visual3: light underside so awnings are not black slabs
	# from the alley floor (same treatment as the hall ceiling).
	var under := BoxMesh.new()
	under.size = Vector3(size.x - 0.08, 0.04, size.z - 0.08)
	_mesh_instance(root, String(b["name"]) + "Underside", under,
		_steel_mat(Color(0.72, 0.75, 0.78), true),
		pos + Vector3(0, -size.y / 2.0 - 0.01, 0), rot)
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
	var wall_mat := _concrete_mat(Color(0.44, 0.47, 0.55)) # layout-exact2-dec23 less pale enclosing wall # visual3: shade face was navy void at 0.38/0.46/0.62 # coordinator: rendered cream-tan at 0.52/0.60/0.78
	for spec in specs:
		_add_box_body(root, spec[0], spec[1], spec[2], 0.0)
		var box := BoxMesh.new()
		box.size = spec[2]
		# Subdivided so the layout-aware vertex bake has verts to
		# darken along the wall (a 57 m box has corner verts only:
		# the Dry Dock hall's north wall interpolated white across
		# the whole interior). ~6 m cells, single height row
		# (bottom-to-top gradient); merges into the same concrete
		# draw. Finer cells broke the map1 115k tri budget test.
		box.subdivide_width = maxi(1, int(ceil(spec[2].x / 6.0)))
		box.subdivide_depth = maxi(1, int(ceil(spec[2].z / 6.0)))
		_mesh_instance(root, spec[0] + "Mesh", box, wall_mat, spec[1], 0.0)

## Yard light poles + Iron Rift dressing. The outside-the-walls
## container rows that used to live here were scattered bays at
## +/-30..41 m with random gaps — from the overview they floated on
## a void apron, and from inside the horizon was empty fog. They are
## replaced by _add_backdrop (visual redo C): aligned stack rows
## tight behind the walls, warehouses, gantry cranes, light masts.
func _add_skyline(root: Node3D) -> void:
	# yard-dec22: Iron Rift sandbag/jersey dressing retired —
	# 5,412 tris + 2 draws outside the walls for a barely-seen
	# corner; the budget funds the sourced yard structures/props
	# instead. Assets stay banked in assets/iron-rift/.
	var crane_mat := _steel_mat(Color(0.40, 0.45, 0.52), true) # cc0-4k-dec23 steel family retired to roofs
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

## Acoustic reverb zones (Patrick 2026-12-22): Area3D volumes
## over the map's interior spaces (def "reverb_zones":
## [centre, size]). Audio-only layer 20, no physics interaction;
## registered with AudioManager, which drives the shared
## interior reverb wet from the LISTENER's position. Default
## (map 1) is none — open yard since layout-twin-dec23 removed
## the tunnel; Dry Dock carries its hall zone in the def.
func _add_reverb_zones(root: Node3D) -> void:
	var zones: Array = map_def.get("reverb_zones", [])
	AudioManager.clear_reverb_zones()
	for spec in zones:
		var centre: Vector3 = spec[0]
		var size: Vector3 = spec[1]
		var area := Area3D.new()
		area.name = "ReverbZone"
		area.collision_layer = 1 << 19 # audio-only layer 20
		area.collision_mask = 0
		area.monitoring = false
		area.monitorable = true
		area.reverb_bus_enable = true
		area.reverb_bus_name = TryHardsAudioManager.BUS_REVERB
		area.reverb_bus_amount = 0.0 # listener wet owns the send
		area.position = centre
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		area.add_child(shape)
		root.add_child(area)
		AudioManager.register_reverb_zone(area, centre, size * 0.5)

## Ladders from the map def: [volume pos, volume size, climb_dir,
## visual base pos, visual height, visual rot_y]. Default (map 1,
## layout-twin-dec23): lane-face ladders up the two divider
## stacks (5.2 m top; mantle cap is 2.2 m) — blue stack south
## face / cream-orange stack north face, rotational pair.
func _add_ladders(root: Node3D) -> void:
	var ladders: Array = map_def.get("ladders", [
		[Vector3(9.62, 2.6, 3.98), Vector3(1.0, 5.2, 0.9),
			Vector3(0.309, 0.0, 0.951), Vector3(9.74, 0.0, 4.33), 5.2, 18.0],
		[Vector3(-9.62, 2.6, -3.98), Vector3(1.0, 5.2, 0.9),
			Vector3(-0.309, 0.0, -0.951), Vector3(-9.74, 0.0, -4.33), 5.2, 18.0]])
	var rail_mat := _steel_mat(Color(0.40, 0.45, 0.52), true)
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
				# visual-atlas-dec22: branding, unit codes and door
				# data plates are painted in the panel atlas now; the
				# old floating code/plate decals would double-print.
				pass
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
					at.y = 0.17 # texprops: jersey toe only — taller
					# wash floated in front of the sloped face
					_add_soft_wash(root, at,
						brot + (0.0 if side > 0.0 else 180.0),
						size.x * 0.94, 0.34)
			"crate":
				pass # yard-dec22 atlas slats / CC0 lid carry the read
			"barrel":
				pass # CC0 drums are ribbed already (both maps)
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
	# depth-dec22: the broad dirt wash under every container/
	# barrier is REMOVED. It stacked with the baked shadow hull
	# and contact ring into one fog blob (centre_lane frame)
	# while the actual contact line stayed bright. Grounding is
	# now one tight directional seam (GraphicsAAA) + container
	# base-rail vertex AO; the oil spots above keep the dirt.
	# (~1.6k tris back for the skyline layers.)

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
## Tri diet (2026-12-22): rolled band mesh, not torus rings —
## 56 tris vs the torus's 216 (24 ribs = 3,840 tris saved,
## capture-verified). CylinderMesh was measured at 144 tris for
## 12 segments (cap fans), hence the hand-built band below.
static var _barrel_band: ArrayMesh
static func _barrel_band_mesh() -> ArrayMesh:
	if _barrel_band != null:
		return _barrel_band
	# Side wall (14 segs, matching the drum cylinder) + top
	# annulus back to the drum wall; underside slit faces the
	# drum surface, never open air.
	var segs := 12 # depth-dec22 diet
	var r_out := 0.318
	var r_in := 0.298
	var hh := 0.035
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for i in segs + 1:
		var ang := TAU * float(i) / float(segs)
		var dir := Vector3(sin(ang), 0.0, cos(ang))
		var tan := Vector3(cos(ang), 0.0, -sin(ang))
		# 0: bottom outer, 1: top outer, 2: top inner
		verts.append(dir * r_out + Vector3(0, -hh, 0))
		verts.append(dir * r_out + Vector3(0, hh, 0))
		verts.append(dir * r_in + Vector3(0, hh, 0))
		normals.append(dir)
		normals.append(dir)
		normals.append(Vector3.UP)
		for k in 3:
			tangents.append_array(PackedFloat32Array(
				[tan.x, tan.y, tan.z, 1.0]))
			uvs.append(Vector2(float(i) / float(segs), float(k) * 0.5))
	for i in segs:
		var a := i * 3
		var b := a + 3
		index.append_array(PackedInt32Array(
			[a, b, b + 1, a, b + 1, a + 1,
			a + 1, b + 1, b + 2, a + 1, b + 2, a + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	_barrel_band = ArrayMesh.new()
	_barrel_band.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _barrel_band

func _barrel_detail(root: Node3D, b: Dictionary) -> void:
	var pos: Vector3 = b["pos"]
	var tint := int(b.get("tint", 0))
	tint = 3 if tint == 0 else 5 # visual3 drum palette (see layout)
	var ring := _barrel_band_mesh()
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
		mat: Material, rot_deg: float = 0.0, shadow_off: bool = true,
		ao: bool = false) -> MeshInstance3D:
	var mesh: Mesh
	if ao:
		mesh = _ao_box_mesh(size)
	else:
		var box := BoxMesh.new()
		box.size = size
		mesh = box
	var mi := _mesh_instance(root, node_name, mesh, mat, pos, rot_deg)
	if shadow_off:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Box with baked vertical AO (depth-dec22): side faces in two
## bands — dark base (0.50) rising to 0.86 at 20% height, then
## to 1.0 at the top with a 0.94 roof — so plain backdrop
## stacks/warehouses/far blocks ground and seam like the real
## containers instead of reading as flat slabs. 18 tris vs 12;
## the tint-bake merge multiplies tint x vertex colour.
static func _ao_box_mesh(size: Vector3) -> ArrayMesh:
	var h := size * 0.5
	var y0 := -h.y
	var y1 := -h.y + size.y * 0.20
	var y2 := h.y
	var c0 := Color(0.50, 0.50, 0.51)
	var c1 := Color(0.86, 0.86, 0.87)
	var c2 := Color(1.0, 1.0, 1.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Side faces: [normal, bottom-left, bottom-right] in XZ.
	var sides := [
		[Vector3(0, 0, 1), Vector2(-h.x, h.z), Vector2(h.x, h.z)],
		[Vector3(1, 0, 0), Vector2(h.x, -h.z), Vector2(h.x, h.z)],
		[Vector3(0, 0, -1), Vector2(h.x, -h.z), Vector2(-h.x, -h.z)],
		[Vector3(-1, 0, 0), Vector2(-h.x, -h.z), Vector2(-h.x, h.z)],
	]
	for side in sides:
		var n: Vector3 = side[0]
		var a: Vector2 = side[1]
		var b: Vector2 = side[2]
		_quad_grad(st, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y),
			Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), n, c0, c0, c1, c1)
		_quad_grad(st, Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y),
			Vector3(b.x, y2, b.y), Vector3(a.x, y2, a.y), n, c1, c1, c2, c2)
	_quad(st, Vector3(-h.x, y2, -h.z), Vector3(h.x, y2, -h.z),
		Vector3(h.x, y2, h.z), Vector3(-h.x, y2, h.z), Vector3.UP,
		Color(0.94, 0.94, 0.95))
	# No underside: every AO box sits on ground/roof/deck.
	st.generate_tangents()
	return st.commit()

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

## Flat ground quad at the old box top height (tri diet
## 2026-12-22): apron dashes/joints were 0.02 m boxes whose side
## faces no camera ever sees — 12 tris -> 2, same triplanar top.
func _bd_flat(root: Node3D, node_name: String, pos: Vector3,
		size: Vector2, mat: Material) -> void:
	var quad := PlaneMesh.new()
	quad.size = size
	var mi := _mesh_instance(root, node_name, quad, mat, pos, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Baked contact shadow (no dynamic shadow map): grounds stacks,
## warehouses, cranes and prop clusters. Soft-edged ring quad in
## the paint draw (depth-dec22); size is the outer extent, the
## dark inner rect is 78% of it.
func _bd_shadow(root: Node3D, pos: Vector3, size: Vector2,
		rot_deg: float = 0.0) -> void:
	var mi := _mesh_instance(root, "ContactShadow", _contact_quad_mesh(),
		_shadow_mat(), pos, rot_deg, Vector3(size.x, 1.0, size.y))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Deterministic muted tint pick for backdrop stacks: mostly grey/
## green/rust/blue, teal/orange rare — never the saturated scatter
## of the old skyline. Index is a pure function of position+level.
func _bd_tint_index(pos: Vector3, level: int) -> int:
	var pattern := [5, 4, 5, 1, 5, 4, 5, 5, 4, 5, 1, 5, 4, 5, 5, 1] # layout-exact2-dec23: slate/navy backdrop, steel-blue rare — blue stacks enclosed the skyline
	var idx := absi(int(pos.x * 3.0 + pos.z * 7.0) + level * 5) % pattern.size()
	return pattern[idx]

func _bd_tint(pos: Vector3, level: int) -> StandardMaterial3D:
	return _tint_mat(_bd_tint_index(pos, level))

## One stack bay: contact shadow + `height` containers. real_mesh
## uses the corrugated container mesh (row A, seen over the wall);
## plain rows are steel boxes with a darker roof slab on top.
func _bd_stack(root: Node3D, pos: Vector3, rot_deg: float, height: int,
		real_mesh: bool) -> void:
	_bd_shadow(root, pos + Vector3(0, 0.015, 0), Vector2(7.9, 3.5), rot_deg) # inner 6.2x2.7 = footprint
	for level in height:
		var at := pos + Vector3(0, 1.3 + float(level) * 2.6, 0)
		if real_mesh:
			_add_container(root, "BackdropStack", at, rot_deg, Vector3.ONE,
				_bd_tint_index(pos, level), false, false)
		else:
			_bd_box(root, "BackdropStack", at, Vector3(6.1, 2.6, 2.44),
				_bd_tint(pos, level), rot_deg, true, true) # AO box: seam+grounding
	if not real_mesh:
		_bd_box(root, "BackdropStackRoof",
			pos + Vector3(0, float(height) * 2.6 + 0.05, 0),
			Vector3(6.2, 0.1, 2.54), _steel_mat(Color(0.42, 0.46, 0.52), true), rot_deg)

func _add_backdrop(root: Node3D) -> void:
	var bx := _bounds.x
	var bz := _bounds.y
	# depth-dec22 apron: the old single concrete plane rendered
	# as a pale void slab to the horizon (overview frame) — the
	# warm concrete albedo + remap lift beat the dark tint. Now
	# the yard's own asphalt grid (same ground draw, cast OFF):
	# darker/cooler than the arena floor, large-scale variation,
	# radial haze melt at distance. Stacks sit ON a surface with
	# the same material language as inside the walls.
	var apron_mi := _mesh_instance(root, "BackdropApron",
		_ground_grid_mesh(Vector2(280, 210), 28.0,
			Color(0.56, 0.58, 0.65), false, true),
		_ground_mat(), Vector3(0, -0.02, 0), 0.0)
	apron_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Apron lane dashes (worn white-grey) + expansion joints in the
	# aisles between stack rows: the overview ground gets scale.
	var dash_mat := _concrete_mat(Color(0.72, 0.74, 0.76))
	var joint_mat := _concrete_mat(Color(0.22, 0.24, 0.28))
	var dx := -42.0
	while dx <= 42.0:
		for side in [-1.0, 1.0]:
			_bd_flat(root, "ApronDash", Vector3(dx, 0.015, side * (bz + 8.2)),
				Vector2(3.0, 0.2), dash_mat)
			_bd_flat(root, "ApronJoint", Vector3(dx + 3.0, 0.01, side * (bz + 8.2)),
				Vector2(0.18, 13.0), joint_mat)
		dx += 6.0
	var dz := -30.0
	while dz <= 30.0:
		for side in [-1.0, 1.0]:
			_bd_flat(root, "ApronDash", Vector3(side * (bx + 12.2), 0.015, dz),
				Vector2(0.2, 3.0), dash_mat)
			_bd_flat(root, "ApronJoint", Vector3(side * (bx + 12.2), 0.01, dz + 3.0),
				Vector2(13.0, 0.18), joint_mat)
		dz += 6.0
	# --- Container rows tight behind the walls. Row A face sits
	# ~0.9 m off the wall outer face: from inside, 2-3 high stacks
	# fill the skyline over the cap; from the overview the yard is
	# ringed by the terminal it belongs to. Bays are aligned on a
	# 6.3 m grid (6.1 container + 0.2 gap), no random scatter.
	var heights_a := [2, 2, 3, 2, 2, 3, 2, 2, 2]
	var heights_b := [3, 2, 3, 2, 3, 2, 3, 2]
	# layout-exact-dec23: map 1 backdrop rows sit 2.3 m further
	# out — tight rows filled the centre_lane skyline as a
	# container wall; the reference background stacks are distant
	# and low with sky over them. Dry Dock ring unchanged.
	var boff := 2.3 if int(map_def.get("id", 0)) == 0 else 0.0
	# layout-exact2-dec23 height caps (map 1 only): the south-east
	# backdrop (right skyline in centre_lane) capped at 2 high /
	# row B 1 high so the east warehouse reads behind the right
	# edge and the horizon opens; north + west rows (left backdrop
	# behind the blue stack) capped at 2 so the pale wall/stack
	# band stops enclosing the frame. Dry Dock ring unchanged.
	var map1 := int(map_def.get("id", 0)) == 0
	for side in [-1.0, 1.0]:
		for i in 9:
			var x := -25.2 + float(i) * 6.3
			var ha: int = heights_a[i] if side < 0.0 else heights_a[8 - i]
			if map1 and (side < 0.0 or x >= 12.6):
				ha = mini(ha, 2)
			_bd_stack(root, Vector3(x, 0, side * (bz + 2.7 + boff)), 0.0,
				ha, true)
		for i in 8:
			var x := -22.05 + float(i) * 6.3
			var hb: int = heights_b[i] if side < 0.0 else heights_b[7 - i]
			if map1 and side < 0.0:
				hb = mini(hb, 2)
			elif map1 and x >= 9.45:
				hb = 1 # south-east row B drops behind row A/warehouse
			_bd_stack(root, Vector3(x, 0, side * (bz + 5.9 + boff)), 0.0,
				hb, false)
		# Row C segments leave the centre open for warehouse/crane.
		for x in [-25.2, -18.9, 18.9, 25.2]:
			var hc := 3
			if map1 and (side < 0.0 or x >= 18.9):
				hc = 2
			_bd_stack(root, Vector3(x, 0, side * (bz + 10.6 + boff)), 0.0, hc, false)
		for i in 6:
			var z := -15.75 + float(i) * 6.3
			if map1 and ((side > 0.0 and z == -9.45) \
					or (side < 0.0 and z == 9.45)):
				continue # watchtower bay (layout-exact-dec23)
			var he: int = heights_a[i + 1] if side < 0.0 else heights_a[7 - i]
			if map1 and ((side > 0.0 and z >= 3.15) or (side < 0.0 and z <= -3.15)):
				he = mini(he, 2)
			_bd_stack(root, Vector3(side * (bx + 2.7 + boff), 0, z), 90.0,
				he, false)
		for i in 5:
			var z := -12.6 + float(i) * 6.3
			if map1 and ((side > 0.0 and z == -12.6) \
					or (side < 0.0 and z == 12.6)):
				continue # watchtower bay (layout-exact-dec23)
			var hf: int = heights_b[i + 1] if side < 0.0 else heights_b[6 - i]
			if map1 and side > 0.0 and z >= 0.0:
				hf = 1 # east row B south half: warehouse horizon
			elif map1 and side < 0.0 and z <= 0.0:
				hf = mini(hf, 2)
			_bd_stack(root, Vector3(side * (bx + 5.9 + boff), 0, z), 90.0,
				hf, false)
		for z in [-12.6, 0.0, 12.6]:
			# layout-exact-dec23: centre bays restored — grey/dark
			# backdrop stacks centre background (reference); the
			# watchtower bay is at z=-11 now, not on the axis.
			var hg := 3
			if map1 and ((side > 0.0 and z >= 0.0) or (side < 0.0 and z <= 0.0)):
				hg = 2
			_bd_stack(root, Vector3(side * (bx + 9.4 + boff), 0, z), 90.0, hg, false)
	# Corner stacks close the ring where the rows meet.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var hk := 3
			if map1 and sx * sz > 0.0:
				hk = 2 # SE + NW corners open (layout-exact2-dec23)
			_bd_stack(root, Vector3(sx * (bx + 3.6 + boff), 0, sz * (bz + 2.7 + boff)), 0.0, hk, false)
	# depth-dec22 intermediate ring (layer 2): staggered bays
	# between row C and the warehouses, offset half a bay from
	# the rows inside them so the skyline parallaxes instead of
	# reading as one aligned wall. Centre stays open on N/S for
	# the warehouse/crane read; E/W fills the pale apron gap
	# the overview showed between row C and the side sheds.
	for side in [-1.0, 1.0]:
		for spec in [[-22.0, 3], [-15.7, 2], [15.7, 2], [22.0, 3]]:
			var hi := int(spec[1])
			if map1 and ((side > 0.0 and float(spec[0]) >= 15.7) \
					or (side < 0.0 and float(spec[0]) <= -15.7)):
				hi = mini(hi, 2) # layout-exact2-dec23 horizon caps
			_bd_stack(root, Vector3(spec[0], 0, side * (bz + 14.4 + boff)), 0.0,
				hi, false)
		for spec in [[-9.5, 3], [9.5, 2]]:
			var hj := int(spec[1])
			if map1 and side < 0.0 and float(spec[0]) < 0.0:
				hj = 2
			_bd_stack(root, Vector3(side * (bx + 13.4 + boff), 0, spec[0]), 90.0,
				hj, false)
	# --- Warehouses + distant port blocks.
	_bd_warehouse(root, Vector3(12, 0, -bz - 22.0), 0.0, Vector3(44, 9, 13))
	_bd_warehouse(root, Vector3(-12, 0, bz + 23.0), 180.0, Vector3(40, 8, 12))
	# layout-exact-dec23: map 1 east warehouse closer/taller and
	# further south so it reads behind the right edge over the
	# cream/orange stack (reference top-right); rotational twin
	# west. Dry Dock keeps the old east/west sheds.
	if int(map_def.get("id", 0)) == 0:
		_bd_warehouse(root, Vector3(bx + 14.0, 0, 24.0),
			-90.0, Vector3(36, 11, 12))
		_bd_warehouse(root, Vector3(-bx - 14.0, 0, -24.0),
			90.0, Vector3(36, 11, 12))
	else:
		_bd_warehouse(root, Vector3(bx + 19.0, 0, 6.0),
			-90.0, Vector3(34, 8.5, 12))
		_bd_warehouse(root, Vector3(-bx - 20.0, 0, -14), 90.0, Vector3(28, 7, 11))
	var far_mat := _concrete_mat(Color(0.30, 0.36, 0.48)) # depth-dec22 cooler/darker: aerial step behind warehouses
	# downtown-skyline-dec23: map 1's three north far blocks are
	# replaced by the Quaternius Downtown MegaKit skyline
	# (_add_downtown_skyline); Dry Dock keeps the plain blocks.
	var far_specs := [
			[Vector3(-30, 6, 62), Vector3(24, 12, 12)],
			[Vector3(8, 8, 64), Vector3(28, 16, 12)],
			[Vector3(64, 7, -20), Vector3(12, 14, 28)],
			[Vector3(-64, 8, 16), Vector3(12, 16, 30)]]
	if not map1:
		far_specs = [
			[Vector3(-34, 7, -62), Vector3(26, 14, 12)],
			[Vector3(2, 9, -64), Vector3(30, 18, 12)],
			[Vector3(38, 6, -60), Vector3(22, 12, 12)]] + far_specs
	for spec in far_specs:
		_bd_shadow(root, Vector3(spec[0].x, 0.015, spec[0].z),
			Vector2(spec[1].x + 5.0, spec[1].z + 5.0))
		_bd_box(root, "BackdropFarBlock", spec[0], spec[1], far_mat,
			0.0, true, true)
		_bd_box(root, "BackdropFarRoof",
			spec[0] + Vector3(0, spec[1].y / 2.0 + 0.15, 0),
			Vector3(spec[1].x + 0.4, 0.3, spec[1].z + 0.4),
			_steel_mat(Color(0.42, 0.46, 0.52), true))
	if map1:
		_add_downtown_skyline(root)
	_add_far_layer(root)
	# --- Cranes: procedural crane + NW sourced gantry
	# (_add_yard_structures). layout-exact-dec23: map 1 procedural
	# crane was a huge foreground truss over the left skyline in
	# centre_lane (24,-36, s=0.88, boom toward the yard); moved
	# far NE and shrunk to a small distant silhouette left-centre
	# (reference cranes are tiny background shapes).
	if int(map_def.get("id", 0)) == 0:
		_bd_crane(root, Vector3(52, 0, -54.0), 1.0, 0.5, false)
	else:
		_bd_crane(root, Vector3(21, 0, bz + 18.0), -1.0, 0.88, false)
	# --- Corners: NW/SE sourced floodlight masts, NE/SW staging
	# towers (both in _add_yard_structures; procedural masts retired).
	_add_yard_structures(root)
	if int(map_def.get("id", 0)) == 0:
		_add_props(root)

## downtown-skyline-dec23: Quaternius Downtown City MegaKit
## (CC0, CREDITS.md) brick buildings as map 1's distant north
## skyline, replacing the three plain north far blocks. Three
## buildings pre-merged in Blender (tools/build_downtown_skyline.py)
## into ONE mesh / ONE material / ONE 1K baked atlas: Medium
## 20 m at (-32,-60), Large 23.8 m at (0,-62), Small 17.3 m at
## (34,-58), facades south toward the arena. Raw 18-45k tris
## each decimated (trim hardest) to 5,510 tris total, interior
## walls/floors + asphalt slab dropped, COLOR_0 red-gradient
## vertex colours stripped (albedo baked without the multiply).
## Visual only: no collision/footprint/navmesh; cast OFF (baked
## sun, fog 15-58 m hazes them into aerial perspective). The
## single shared material folds into exactly +1 merged draw
## (27 -> 28 stored surfaces, at the test_opt_draw_cpu cap).
const DOWNTOWN_SKYLINE := "res://assets/props/downtown-skyline-north.glb"
static var _skyline_mat_cache: StandardMaterial3D

static func _skyline_mat() -> StandardMaterial3D:
	if _skyline_mat_cache == null:
		_skyline_mat_cache = StandardMaterial3D.new()
		var atlas := load(
			"res://assets/textures/downtown_skyline_atlas_1k.jpg") as Texture2D
		_skyline_mat_cache.albedo_texture = atlas if atlas != null else _tex(
			"res://assets/textures/downtown_skyline_atlas_1k.jpg")
		_skyline_mat_cache.roughness = 1.0
		_skyline_mat_cache.albedo_color = Color(0.88, 0.90, 0.94)
		_skyline_mat_cache.metallic = 0.0
		_skyline_mat_cache.metallic_specular = 0.0 # decimated glass normals sparkle otherwise
		_skyline_mat_cache.cull_mode = BaseMaterial3D.CULL_BACK
		_skyline_mat_cache.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _skyline_mat_cache

func _add_downtown_skyline(root: Node3D) -> void:
	# Contact shadows under each footprint (paint draw, +0 draws).
	for spec in [[Vector3(-32, 0, -60), Vector2(17, 15)],
			[Vector3(0, 0, -62), Vector2(23, 19)],
			[Vector3(34, 0, -58), Vector2(18, 20)]]:
		_bd_shadow(root, spec[0] + Vector3(0, 0.015, 0), spec[1])
	var entry := _cc0_template(DOWNTOWN_SKYLINE)
	if entry.is_empty():
		# Never a hole in the skyline: plain north blocks fallback.
		var far_mat := _concrete_mat(Color(0.30, 0.36, 0.48))
		for spec in [[Vector3(-34, 7, -62), Vector3(26, 14, 12)],
				[Vector3(2, 9, -64), Vector3(30, 18, 12)],
				[Vector3(38, 6, -60), Vector3(22, 12, 12)]]:
			_bd_box(root, "BackdropFarBlock", spec[0], spec[1],
				far_mat, 0.0, true, true)
		return
	# Geometry is pre-placed in world coords in the GLB.
	var inst := (entry["scene"] as Node3D).duplicate() as Node3D
	inst.name = "DowntownSkylineNorth"
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surf in mi.mesh.get_surface_count():
			mi.set_surface_override_material(surf, _skyline_mat())
	root.add_child(inst)

## depth-dec22 far layer (layer 4, 52-85 m): the horizon was
## fog void between/above the warehouses. Segmented stack walls
## (long AO boxes, muted steel tints), a berthed ship north
## (hull + deck stacks + bridge) and three crane silhouettes.
## Fog (16-85 m) hazes them into aerial perspective; all
## existing families cast OFF, ~700 tris total.
func _add_far_layer(root: Node3D) -> void:
	var roof_mat := _steel_mat(Color(0.36, 0.40, 0.48), true)
	# Stack walls: [centre, size, rot] — gaps are deliberate so
	# the layer reads as separate terminal blocks, not a ring wall.
	var walls := [
		[Vector3(-38, 5.2, -54), Vector3(24, 10.4, 2.6), 0.0],
		[Vector3(-8, 3.9, -56), Vector3(18, 7.8, 2.6), 0.0],
		[Vector3(34, 6.5, -53), Vector3(26, 13.0, 2.6), 0.0],
		[Vector3(-30, 6.5, 55), Vector3(26, 13.0, 2.6), 0.0],
		[Vector3(6, 3.9, 57), Vector3(20, 7.8, 2.6), 0.0],
		[Vector3(38, 5.2, 54), Vector3(22, 10.4, 2.6), 0.0],
		[Vector3(60, 5.2, -34), Vector3(24, 10.4, 2.6), 90.0],
		[Vector3(62, 3.9, 4), Vector3(20, 7.8, 2.6), 90.0],
		[Vector3(59, 6.5, 38), Vector3(24, 13.0, 2.6), 90.0],
		[Vector3(-60, 6.5, -30), Vector3(24, 13.0, 2.6), 90.0],
		[Vector3(-62, 3.9, 8), Vector3(20, 7.8, 2.6), 90.0],
		[Vector3(-59, 5.2, 40), Vector3(22, 10.4, 2.6), 90.0],
	]
	for i in walls.size():
		var w: Array = walls[i]
		var pos: Vector3 = w[0]
		var size: Vector3 = w[1]
		_bd_shadow(root, Vector3(pos.x, 0.015, pos.z),
			Vector2(size.x + 5.0, size.z + 5.0), float(w[2]))
		_bd_box(root, "FarStackWall", pos, size,
			_tint_mat([4, 3, 4, 1, 4, 0][i % 6]), float(w[2]), true, true)
		_bd_box(root, "FarStackRoof",
			pos + Vector3(0, size.y / 2.0 + 0.06, 0),
			Vector3(size.x + 0.3, 0.12, size.z + 0.3), roof_mat, float(w[2]))
		# Container seam rhythm on the yard face: dark verticals
		# every ~6 m so the wall reads as stacked boxes at distance.
		var basis_y := Basis(Vector3.UP, deg_to_rad(float(w[2])))
		var seams := int(size.x / 9.5) # diet: seam rhythm still reads at 55 m
		for k in seams:
			var lx := -size.x / 2.0 + size.x * float(k + 1) / float(seams + 1)
			var at: Vector3 = pos + basis_y * Vector3(lx, 0, size.z / 2.0 + 0.04)
			# Face the arena: flip the offset if it points away.
			if at.length() > pos.length():
				at = pos - basis_y * Vector3(lx, 0, size.z / 2.0 + 0.04)
			_bd_box(root, "FarStackSeam", at,
				Vector3(0.22, size.y, 0.08), roof_mat, float(w[2]))
	# Berthed ship north, behind the warehouse: dark hull, deck
	# container rows, bridge tower + funnel. Silhouette only.
	var hull_mat := _steel_mat(Color(0.30, 0.34, 0.42), true)
	_bd_shadow(root, Vector3(16, 0.015, -80), Vector2(78, 16))
	_bd_box(root, "ShipHull", Vector3(16, 4.5, -80), Vector3(72, 9, 11),
		hull_mat, 0.0, true, true)
	_bd_box(root, "ShipBow", Vector3(54, 4.0, -80), Vector3(10, 8, 7),
		hull_mat, 24.0, true, true)
	for i in 7:
		_bd_box(root, "ShipDeckStack",
			Vector3(-12.0 + float(i) * 8.6, 11.6 + float(i % 2) * 1.3, -80),
			Vector3(8.2, 5.2 + float(i % 2) * 2.6, 9.0),
			_tint_mat([4, 0, 3, 4, 1, 4, 2][i]), 0.0, true, true)
	_bd_box(root, "ShipBridge", Vector3(-22, 17.0, -80), Vector3(7, 16, 9.5),
		_concrete_mat(Color(0.42, 0.46, 0.54)), 0.0, true, true)
	_bd_box(root, "ShipBridgeWindows", Vector3(-22, 23.6, -75.1),
		Vector3(6.4, 1.4, 0.2), hull_mat)
	_bd_box(root, "ShipFunnel", Vector3(-27.5, 21.5, -80), Vector3(3.4, 7, 4.5),
		_tint_mat(0), 0.0, true, true)
	# Far crane silhouettes: portal + boom + tie, dark steel.
	# layout-exact-dec23: scaled down and pushed out — the east
	# crane (72,-8) framed the watchtower as a huge centre
	# A-frame and the SE crane filled the right sky in
	# centre_lane; reference cranes are small left-centre shapes.
	var crane_mat := _steel_mat(Color(0.34, 0.38, 0.46), true)
	for spec in [[Vector3(-46, 0, -66), 1.0, 0.7],
			[Vector3(70, 0, 78), -1.0, 0.5],
			[Vector3(58, 0, -38), 1.0, 0.55]]:
		var c: Vector3 = spec[0]
		var toward: float = spec[1]
		var cs: float = spec[2]
		var rot := 90.0 if absf(c.x) > 65.0 else 0.0
		var by := Basis(Vector3.UP, deg_to_rad(rot))
		var lp := func(lx: float, ly: float, lz: float) -> Vector3:
			return c + by * Vector3(lx * cs, ly * cs, toward * lz * cs)
		for sx in [-1.0, 1.0]:
			_bd_beam(root, lp.call(sx * 8.0, 0, -3.5), lp.call(sx * 8.0, 21, -3.5), 0.7 * cs, crane_mat)
			_bd_beam(root, lp.call(sx * 8.0, 0, 3.5), lp.call(sx * 8.0, 21, 3.5), 0.7 * cs, crane_mat)
			_bd_beam(root, lp.call(sx * 8.0, 1, -3.5), lp.call(sx * 8.0, 20, 3.5), 0.35 * cs, crane_mat)
		_bd_beam(root, lp.call(-8.5, 21, 0), lp.call(8.5, 21, 0), 0.9 * cs, crane_mat)
		_bd_beam(root, lp.call(0, 22.2, -6), lp.call(0, 22.2, 11), 0.65 * cs, crane_mat)
		_bd_beam(root, lp.call(0, 28, -3), lp.call(0, 22.6, 10.5), 0.22 * cs, crane_mat)
		_bd_beam(root, lp.call(-6, 21, -3), lp.call(0, 28, -3), 0.45 * cs, crane_mat)
		_bd_beam(root, lp.call(6, 21, -3), lp.call(0, 28, -3), 0.45 * cs, crane_mat)

## Warehouse block: concrete walls, shallow pitched steel roof,
## roller doors + window strip on the yard face, parapet. Local +Z
## is the yard face; rot_deg turns it to face the arena.
func _bd_warehouse(root: Node3D, pos: Vector3, rot_deg: float,
		size: Vector3) -> void:
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot_deg))
	var wall_mat := _cc0_clad_mat("factory", Color(0.64, 0.65, 0.61)) # cc0-4k-dec23 factory-wall ribbed cladding
	var roof_mat := _steel_mat(Color(0.40, 0.46, 0.54), false) # cc0-4k-dec23 box-profile roof
	var door_mat := _cc0_clad_mat("shutter", Color(0.55, 0.57, 0.59)) # cc0-4k-dec23 painted roller shutter
	var win_mat := _steel_mat(Color(0.30, 0.34, 0.40), true)
	_bd_shadow(root, pos + Vector3(0, 0.015, 0),
		Vector2(size.x + 4.6, size.z + 4.6), rot_deg)
	_bd_box(root, "Warehouse", pos + Vector3(0, size.y / 2.0, 0), size,
		wall_mat, rot_deg, true, true)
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
		win_mat, rot_deg)
	# visual3 warehouse detail: pilaster rhythm + roller-door slats
	# + window mullions, so the backdrop blocks read as built sheds
	# from the roof/overview instead of flat slabs. Existing
	# concrete/steel families, shadow OFF - no new draws.
	var pil_mat := _concrete_mat(Color(0.58, 0.62, 0.70))
	var bays := maxi(3, int(size.x / 5.5))
	for i in bays + 1:
		var lx := -size.x / 2.0 + size.x * float(i) / float(bays)
		var pil_at: Vector3 = pos + basis_y * Vector3(lx, size.y / 2.0,
			size.z / 2.0 + 0.09)
		_bd_box(root, "WarehousePilaster", pil_at,
			Vector3(0.55, size.y, 0.18), pil_mat, rot_deg)
	for i in doors:
		var lx := -size.x / 2.0 + size.x * (float(i) + 0.5) / float(doors)
		for slat in 3: # depth-dec22 diet: 5 slats/door was invisible detail at 40 m
			var slat_at: Vector3 = pos + basis_y * Vector3(lx,
				0.9 + float(slat) * 1.55, size.z / 2.0 + 0.14)
			_bd_box(root, "WarehouseDoorSlat", slat_at,
				Vector3(4.6, 0.09, 0.05), pil_mat, rot_deg)
	var mullions := maxi(4, int(size.x / 4.5)) # depth-dec22 diet
	for i in mullions + 1:
		var lx := -size.x * 0.45 + size.x * 0.9 * float(i) / float(mullions)
		var mull_at: Vector3 = pos + basis_y * Vector3(lx, size.y - 1.1,
			size.z / 2.0 + 0.11)
		_bd_box(root, "WarehouseMullion", mull_at,
			Vector3(0.14, 0.9, 0.06), pil_mat, rot_deg)

## Original gantry crane from merged boxes/beams: four legs with
## X-braced sides, portal beams, truss boom toward the yard
## (toward = +1 booms toward +Z), A-frame tower with tie rods,
## machinery house, trolley, cables, spreader, optional suspended
## container. Steel family, shadow OFF — one existing merged draw.
func _bd_crane(root: Node3D, centre: Vector3, toward: float, s: float,
		loaded: bool) -> void:
	var steel := _steel_mat(Color(0.30, 0.35, 0.42), true) # visual-atlas-dec22 white truss -> blue-grey steel
	var accent := _tint_mat(0) # rust spreader/trolley
	_bd_shadow(root, centre + Vector3(0, 0.015, 0), Vector2(19, 12.5), 0.0)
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
		# Tri diet: far LOD (door detail is invisible 9 m up / 35 m
		# out) but floor kept — the underside is seen from the yard.
		_add_container(root, "CraneLoad",
			centre + Vector3(0, spreader_y - 1.55, trolley_z), 0.0,
			Vector3.ONE, 2, false, false, false)

## Tall yard light mast outside the walls: tapered pole, head frame
## with four lamp housings. Steel family, shadow OFF.
func _bd_mast(root: Node3D, pos: Vector3) -> void:
	var steel := _steel_mat(Color(0.30, 0.35, 0.42), true) # visual-atlas-dec22 white truss -> blue-grey steel
	_bd_shadow(root, pos + Vector3(0, 0.015, 0), Vector2(2.9, 2.9), 0.0)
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
		["phbarrels", Vector3(-9.5, 0, -17.45), 0.0], # north wall: PH blue/red drums
		["sandbags", Vector3(3.5, 0, -17.4), 0.0], # north wall
		["pallet", Vector3(14.5, 0, -17.35), 0.0], # north wall
		["blocks", Vector3(21.0, 0, -17.5), 0.0], # north wall, east end
		["barrels", Vector3(-27.45, 0, -10.0), 90.0], # west wall, between spawns
		["crates", Vector3(-27.4, 0, 3.0), 90.0], # west wall
		["pallet", Vector3(-26.7, 0, -17.2), 0.0], # NW corner pocket
		["sandbags", Vector3(1.85, 0, -17.4), 90.0], # flank block / wall pocket
		["crates", Vector3(-9.3, 0, -8.65), 0.0], # divider north face
		["barrels", Vector3(-20.7, 0, -13.6), 90.0], # spawn screen inner face
		["pallet", Vector3(-10.2, 0, -2.0), 0.0], # centre block east face (was tunnel wall)
		["cement", Vector3(-15.1, 0, -9.75), 0.0], # connector barrier corner: cement sacks
		["sandbags", Vector3(-17.9, 0, -4.9), 90.0], # shoulder block west face
		["pallet", Vector3(-3.5, 0, -17.35), 0.0], # north wall, centre-west
		["barrels", Vector3(8.5, 0, -17.45), 0.0], # north wall, centre-east
		["debris", Vector3(-27.4, 0, -3.0), 90.0], # west wall, between spawns: tyre + trashbag
		["military", Vector3(-12.6, 0, -17.35), 0.0], # north wall: cc0-4k-dec23 military crate
	]
	for spot in spots:
		_prop_cluster(root, String(spot[0]), spot[1], float(spot[2]))
		var p: Vector3 = spot[1]
		_prop_cluster(root, String(spot[0]), Vector3(-p.x, 0, -p.z),
			float(spot[2]) + 180.0)

func _prop_cluster(root: Node3D, kind: String, pos: Vector3,
		rot_deg: float) -> void:
	_bd_shadow(root, pos + Vector3(0, 0.02, 0), Vector2(2.7, 2.0), rot_deg)
	var basis_y := Basis(Vector3.UP, deg_to_rad(rot_deg))
	match kind:
		"phbarrels":
			# Poly Haven blue + red hazard drums (atlas, yard-dec22)
			# + cc0-4k-dec23 red jerrycan (350 tris from 20k).
			_yard_prop(root, "YardBarrel", YARD_BARREL_BLUE,
				pos + basis_y * Vector3(-0.36, 0.47, -0.05),
				Vector3(0.64, 0.93, 0.64), rot_deg + 20.0)
			_yard_prop(root, "YardBarrel", YARD_BARREL_RED,
				pos + basis_y * Vector3(0.34, 0.44, 0.12),
				Vector3(0.56, 0.88, 0.56), rot_deg - 35.0)
			_yard_prop(root, "YardJerrycan", YARD_JERRYCAN,
				pos + basis_y * Vector3(0.92, 0.27, 0.30),
				Vector3(0.42, 0.54, 0.21), rot_deg + 30.0)
		"military":
			# Wooden military crate (499 tris from 23k), native
			# long-low proportions, straps/handles in the atlas.
			_yard_prop(root, "YardMilitaryCrate", YARD_MILITARY_CRATE,
				pos + basis_y * Vector3(0.0, 0.28, 0.0),
				Vector3(1.49, 0.55, 0.62), rot_deg + 4.0)
		"cement":
			# Cement sacks: two flat, one across the top.
			for spec in [[-0.42, 0.15, 0.0, 4.0], [0.42, 0.15, 0.05, -6.0],
					[0.0, 0.44, 0.02, 88.0]]:
				_yard_prop(root, "YardCement", YARD_CEMENT,
					pos + basis_y * Vector3(spec[0], spec[1], spec[2]),
					Vector3(0.74, 0.29, 1.12), rot_deg + spec[3])
			# cc0-4k-dec23 propane tank (320 tris from 5.2k).
			_yard_prop(root, "YardPropane", YARD_PROPANE,
				pos + basis_y * Vector3(1.08, 0.33, -0.12),
				Vector3(0.41, 0.66, 0.42), rot_deg - 20.0)
		"debris":
			_yard_prop(root, "YardTyre", YARD_TYRE,
				pos + basis_y * Vector3(-0.42, 0.11, 0.0),
				Vector3(0.78, 0.22, 0.79), rot_deg + 15.0)
			_yard_prop(root, "YardTrashbag", YARD_TRASHBAG,
				pos + basis_y * Vector3(0.48, 0.34, 0.1),
				Vector3(0.62, 0.68, 0.56), rot_deg - 25.0)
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
			var rows := [4, 3, 2] # depth-dec22 diet: top row read as noise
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
			# cc0-4k-dec23: real concrete road barrier (550 tris
			# decimated from 23.8k) replaces the procedural blocks.
			if _yard_prop(root, "YardBarrier02", YARD_BARRIER02,
					pos + basis_y * Vector3(0.0, 0.78, 0.0),
					Vector3(2.18, 1.55, 0.62), rot_deg):
				return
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

## Fence wire as two crossed quads (4 tris): at 2.5 cm wide above
## the wall cap, one quad always presents the wire's silhouette.
static var _fence_wire: ArrayMesh
static func _fence_wire_mesh() -> ArrayMesh:
	if _fence_wire != null:
		return _fence_wire
	var hw := 0.0125
	var hh := 0.59
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(st, Vector3(-hw, -hh, 0), Vector3(hw, -hh, 0),
		Vector3(hw, hh, 0), Vector3(-hw, hh, 0), Vector3.BACK)
	_quad(st, Vector3(0, -hh, hw), Vector3(0, -hh, -hw),
		Vector3(0, hh, -hw), Vector3(0, hh, hw), Vector3.RIGHT)
	st.generate_tangents()
	_fence_wire = st.commit()
	return _fence_wire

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
	var cap_mat := _concrete_mat(Color(0.63, 0.69, 0.84))
	var grime_mat := _concrete_mat(Color(0.34, 0.37, 0.44))
	var steel := _steel_mat(Color(0.30, 0.35, 0.42), true) # visual-atlas-dec22 white truss -> blue-grey steel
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
	# Tri diet (2026-12-22): wires are cross-quads (4 tris, not a
	# 12-tri box) — 2.5 cm wire above a 3.2 m wall, silhouette
	# identical from every yard angle; posts/rails stay boxes.
	var post := Vector3(0.09, 1.3, 0.09)
	var wire_mesh := _fence_wire_mesh()
	var fx := -bx - 0.3
	while fx <= bx + 0.31:
		for side in [-1.0, 1.0]:
			_bd_box(root, "FencePost", Vector3(fx, h + 0.72, side * (bz + 0.3)), post, steel)
		fx += 3.5 # depth-dec22 diet: fence posts
	var fz := -bz - 0.3
	while fz <= bz + 0.31:
		for side in [-1.0, 1.0]:
			_bd_box(root, "FencePost", Vector3(side * (bx + 0.3), h + 0.72, fz), post, steel)
		fz += 3.5
	fx = -bx + 0.4
	while fx < bx:
		for side in [-1.0, 1.0]:
			var wmi := _mesh_instance(root, "FenceWire", wire_mesh, steel,
				Vector3(fx, h + 0.68, side * (bz + 0.3)), 0.0)
			wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx += 1.75 # depth-dec22 diet: fence wires
	fz = -bz + 0.4
	while fz < bz:
		for side in [-1.0, 1.0]:
			var wmi := _mesh_instance(root, "FenceWire", wire_mesh, steel,
				Vector3(side * (bx + 0.3), h + 0.68, fz), 0.0)
			wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fz += 1.75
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
	if int(map_def.get("id", 0)) == 1:
		# visual3 Dry Dock: 4.4 m walls need a second panel seam
		# or the alley/hall faces read as one flat slab (map1's
		# 3.2 m wall does not).
		for side in [-1.0, 1.0]:
			_bd_box(root, "WallSeamLow", Vector3(0, h * 0.30,
				side * (bz - 0.02)), Vector3(bx * 2 + 0.6, 0.06, 0.04),
				grime_mat)
			_bd_box(root, "WallSeamLow", Vector3(side * (bx - 0.02),
				h * 0.30, 0), Vector3(0.04, 0.06, bz * 2), grime_mat)

## Static merge (Patrick 2026-12-19 FPS hunt): the arena was ~130
## draw calls of individual containers/ribs/barrels/skyline stacks
## before characters, viewmodel or HUD. Every static MeshInstance
## is baked into one ArrayMesh per material family — the whole
## map becomes ~11 draws + BakedLighting. Losing per-object
## frustum culling costs less vertex work than 100+
## draw-call submissions on a 2019 phone CPU. Collision bodies,
## footprints and navmesh are untouched (separate nodes).
func _merge_static(root: Node3D) -> void:
	# Layout-aware baked vertex AO/GI (GraphicsAAA.baked_vertex_tint):
	# multiplied into tint-bake vertex colours below. Steel/concrete
	# take overhead+neighbour occlusion, ground overhead only (the
	# footprint mesh owns floor shadows), paint none (thin markings
	# would gradient). Non-tint groups (CC0 dressing, emissive,
	# hardware) keep their materials untouched.
	var bake_grid := GraphicsAAA.make_occluder_grid(_layout)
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
			# and merge the whole family into one draw.
			var bake_group := ""
			if mat != null and mat.has_meta("tint_bake_group"):
				bake_group = String(mat.get_meta("tint_bake_group"))
			# owed-draws-dec22: cast_shadow no longer splits a
			# family into ON/OFF draws. Census at b2b0b68: 16 draws
			# vs the 14 budget, and 4 of the 15 merged draws were
			# exactly that split (concrete, container_meshy,
			# steel_desat, steel each ON+OFF). No light in the game
			# casts shadows (baked sun; SHADOWS_ON all false in
			# feel_adaptive_quality), so the split bought nothing
			# and cost 4 submissions/frame. The merged draw keeps
			# ON if any member cast, so cover still casts if
			# dynamic shadows are ever re-enabled — that change
			# must then re-budget the shadow pass, which would
			# also take the formerly-OFF backdrop tris of those
			# families (~25.7k on map 1). SHADOWS_ONLY /
			# DOUBLE_SIDED keep their own bucket: merging them
			# into a visible draw would change what renders.
			var shadow_bucket := 0
			if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
					or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED:
				shadow_bucket = int(mi.cast_shadow)
			# lod-sharpen-dec23: LOD-pair victims (containers) merge
			# per chunk+role instead of into the map-spanning family
			# draw — that split is what makes per-distance LOD real
			# inside the merged system. ~12 chunks x 2 roles replace
			# the single container draw; every other family keeps
			# its one map-spanning draw. Verts bake relative to the
			# chunk centre and the output node sits at the centre,
			# so visibility-range distance + frustum culling measure
			# the chunk, not the map origin.
			var lod_role := String(mi.get_meta("lod_role", ""))
			var lod_chunk := String(mi.get_meta("lod_chunk", ""))
			var lod_centre: Vector3 = mi.get_meta("lod_centre", Vector3.ZERO)
			var key := "%s|%d" % [("bake:" + bake_group) if bake_group != ""
				else (str(mat.get_instance_id()) if mat != null else "none"),
				shadow_bucket]
			if lod_role != "":
				key += "|lod:%s:%s" % [lod_chunk, lod_role]
			if not groups.has(key):
				if bake_group != "" and mat is StandardMaterial3D:
					var shared := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					shared.albedo_color = Color.WHITE
					shared.vertex_color_use_as_albedo = true
					# Tiering strips normal/rough maps off registered
					# PBR mats; the shared steel mat must tier too.
					GraphicsAAA.register_pbr_material(shared)
					groups[key] = {"arrays": _empty_arrays(), "mat": shared,
						"shadow": mi.cast_shadow, "lod_role": lod_role,
						"lod_chunk": lod_chunk, "lod_centre": lod_centre}
				else:
					var tool := SurfaceTool.new()
					tool.begin(Mesh.PRIMITIVE_TRIANGLES)
					if mat != null:
						tool.set_material(mat)
					groups[key] = {"tool": tool, "shadow": mi.cast_shadow,
						"lod_role": lod_role, "lod_chunk": lod_chunk,
						"lod_centre": lod_centre}
			elif shadow_bucket == 0 \
					and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
					and groups[key]["shadow"] == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				# Mixed ON/OFF family: merged draw casts (see above).
				groups[key]["shadow"] = \
					GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if bake_group != "" and mat is StandardMaterial3D:
				_append_tinted(groups[key]["arrays"], mi.mesh, surf, xf,
					(mat as StandardMaterial3D).albedo_color,
					bake_grid if bake_group != "paint" else {},
					bake_group == "ground", lod_centre)
			else:
				var local_xf := xf
				local_xf.origin -= lod_centre
				(groups[key]["tool"] as SurfaceTool).append_from(mi.mesh, surf, local_xf)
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
		out.mesh = mesh
		out.cast_shadow = groups[key]["shadow"]
		var lod_role_out := String(groups[key].get("lod_role", ""))
		if lod_role_out != "":
			# LOD chunk draw: node at chunk centre (verts baked
			# relative to it), pair begin/end crossfade ranges.
			out.name = "MergedStatic_LOD_%s_%s" % [
				String(groups[key]["lod_chunk"]).replace(",", "_"), lod_role_out]
			out.position = groups[key]["lod_centre"]
			out.set_meta("lod_role", lod_role_out)
			out.set_meta("lod_chunk", groups[key]["lod_chunk"])
			GraphicsAAA.apply_lod_pair_range(out, lod_role_out)
		else:
			out.name = "MergedStatic_%d" % merged
			# No visibility range on map-spanning merged draws
			# (explicit 0 = infinite): the AABB spans the whole
			# map, so any end distance would either never cull
			# (closest-point) or fade near geometry with far
			# (origin distance). Per-mesh ranges live on the
			# unmerged maps/dressing; containers LOD by chunk.
			out.visibility_range_end = 0.0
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
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array() # ground-texture-dec22: detail UV2 must survive the merge
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array()
	return arrays

## Append one surface with `tint` baked into vertex colours (B2).
## Manual array merge preserving source verts/tris exactly
## (verified: merged vertex total identical, 63,520). Note the old
## SurfaceTool path reported 2,232 fewer tris than source — barrel/
## pole cylinder tris it dropped are restored by this path.
## Build-time only.
static func _append_tinted(dst: Array, mesh: Mesh, surf: int,
		xf: Transform3D, tint: Color, bake_grid: Dictionary = {},
		overhead_only: bool = false,
		origin_offset: Vector3 = Vector3.ZERO) -> void:
	var src := mesh.surface_get_arrays(surf)
	var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var normals = src[Mesh.ARRAY_NORMAL]
	var tangents = src[Mesh.ARRAY_TANGENT]
	var colors = src[Mesh.ARRAY_COLOR]
	var uvs = src[Mesh.ARRAY_TEX_UV]
	var uv2s = src[Mesh.ARRAY_TEX_UV2] # ground-texture-dec22
	var index = src[Mesh.ARRAY_INDEX]
	var d_verts: PackedVector3Array = dst[Mesh.ARRAY_VERTEX]
	var d_normals: PackedVector3Array = dst[Mesh.ARRAY_NORMAL]
	var d_tangents: PackedFloat32Array = dst[Mesh.ARRAY_TANGENT]
	var d_colors: PackedColorArray = dst[Mesh.ARRAY_COLOR]
	var d_uvs: PackedVector2Array = dst[Mesh.ARRAY_TEX_UV]
	var d_uv2s: PackedVector2Array = dst[Mesh.ARRAY_TEX_UV2]
	var d_index: PackedInt32Array = dst[Mesh.ARRAY_INDEX]
	var base := d_verts.size()
	var normal_xf := xf.basis.inverse().transposed()
	for i in verts.size():
		var wpos := xf * verts[i]
		d_verts.append(wpos - origin_offset) # LOD chunk-local; bake below stays world
		var wnormal := Vector3.UP
		if normals != null:
			wnormal = (normal_xf * (normals as PackedVector3Array)[i]).normalized()
		d_normals.append(wnormal)
		if tangents != null:
			var tg := tangents as PackedFloat32Array
			var t3 := (xf.basis * Vector3(tg[i * 4], tg[i * 4 + 1], tg[i * 4 + 2])).normalized()
			d_tangents.append_array(PackedFloat32Array([t3.x, t3.y, t3.z, tg[i * 4 + 3]]))
		else:
			d_tangents.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 1.0]))
		var baked := Color.WHITE
		if not bake_grid.is_empty():
			baked = GraphicsAAA.baked_vertex_tint(wpos, wnormal,
				bake_grid, overhead_only)
		d_colors.append(tint * baked
			* ((colors as PackedColorArray)[i] if colors != null else Color.WHITE))
		d_uvs.append((uvs as PackedVector2Array)[i] if uvs != null else Vector2.ZERO)
		# Meshes without UV2 fall back to UV (only ground reads it).
		d_uv2s.append((uv2s as PackedVector2Array)[i] if uv2s != null \
			else ((uvs as PackedVector2Array)[i] if uvs != null else Vector2.ZERO))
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
	dst[Mesh.ARRAY_TEX_UV2] = d_uv2s
	dst[Mesh.ARRAY_INDEX] = d_index

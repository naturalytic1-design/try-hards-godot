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
## Look (AAA layer, GraphicsAAA): corrugated container geometry built
## once as a shared ArrayMesh (real ribs/door bars/corner posts, not
## flat boxes), weathered painted-steel PBR in six shipping tints,
## triplanar asphalt ground with painted yard markings, concrete
## perimeter, distant container stacks + gantry crane skyline outside
## the walls for depth, sun + sky IBL + ACES grade from GraphicsAAA.
## No external map asset: geometry is original code, textures are the
## CC0 Poly Haven set already in the repo (see CREDITS.md). The old
## neon GLB stays on disk, unused by the played map.
##
## Performance: ~55 visual meshes sharing 1 container mesh + ~10
## materials, well under 60k tris for the whole map. Collision is
## one box per layout entry. Navmesh pre-baked
## (resources/neon_navmesh.tres — regenerate with
## tools/regen_neon_navmesh.gd after any LAYOUT change).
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
	{"name": "FlankN", "pos": Vector3(0.0, 1.3, -15.0), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 0},
	{"name": "FlankS", "pos": Vector3(0.0, 1.3, 15.0), "size": Vector3(3.05, 2.6, 2.44), "rot": 0.0, "kind": "solid", "visual": "container", "tint": 0},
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
	{"name": "BarrierConnNW", "pos": Vector3(-13.0, 0.5, -11.5), "size": Vector3(2.4, 1.0, 0.55), "rot": 0.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "BarrierConnSE", "pos": Vector3(13.0, 0.5, 11.5), "size": Vector3(2.4, 1.0, 0.55), "rot": 0.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "BarrierConnNE", "pos": Vector3(13.0, 0.5, -11.5), "size": Vector3(2.4, 1.0, 0.55), "rot": 0.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "BarrierConnSW", "pos": Vector3(-13.0, 0.5, 11.5), "size": Vector3(2.4, 1.0, 0.55), "rot": 0.0, "kind": "solid", "visual": "barrier", "tint": 4},
	{"name": "CrateStackNW", "pos": Vector3(-7.0, 0.55, -9.8), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "CrateStackSE", "pos": Vector3(7.0, 0.55, 9.8), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "CrateCentreN", "pos": Vector3(0.0, 0.55, -11.5), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "CrateCentreS", "pos": Vector3(0.0, 0.55, 11.5), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "CrateConnW", "pos": Vector3(-16.5, 0.55, 3.5), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "CrateConnE", "pos": Vector3(16.5, 0.55, -3.5), "size": Vector3(1.6, 1.1, 1.6), "rot": 0.0, "kind": "solid", "visual": "crate", "tint": 3},
	{"name": "BarrelsNW", "pos": Vector3(-19.5, 0.45, -15.5), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 0},
	{"name": "BarrelsSE", "pos": Vector3(19.5, 0.45, 15.5), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 0},
	{"name": "BarrelsNE", "pos": Vector3(19.5, 0.45, -15.5), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 1},
	{"name": "BarrelsSW", "pos": Vector3(-19.5, 0.45, 15.5), "size": Vector3(1.3, 0.9, 1.3), "rot": 0.0, "kind": "solid", "visual": "barrel", "tint": 1},
]

## Weathered shipping tints (multiplied over painted-steel PBR).
const TINTS: Array[Color] = [
	Color(1.45, 0.72, 0.55), # rust red
	Color(0.62, 0.88, 1.30), # shipping blue
	Color(0.70, 1.10, 0.78), # green
	Color(1.55, 1.02, 0.55), # orange
	Color(1.25, 1.28, 1.32), # grey
	Color(0.55, 1.15, 1.15), # teal
]

var _built := false
var _footprints: Array = []
static var _container_mesh: ArrayMesh
static var _mats: Array = []

static func get_spawn_points() -> Array[Vector3]:
	return SPAWNS.duplicate()

static func get_spawn_yaws() -> Array[float]:
	var yaws: Array[float] = []
	for s in SPAWNS:
		var d: Vector3 = -s
		d.y = 0.0
		d = d.normalized()
		yaws.append(atan2(-d.x, -d.z))
	return yaws

static func random_spawn() -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = PLACEMENT_SEED + Time.get_ticks_msec() % 997
	return SPAWNS[rng.randi_range(0, SPAWNS.size() - 1)]

static func build_arena(parent: Node) -> ArenaNeon:
	var arena := ArenaNeon.new()
	arena.name = "ArenaNeon"
	parent.add_child(arena)
	arena.build()
	return arena

func get_footprints() -> Array:
	return _footprints.duplicate()

func build() -> void:
	if _built:
		return
	_built = true
	var root := Node3D.new()
	root.name = "ArenaNeon"
	add_child(root)
	_add_ground(root)
	_add_layout(root)
	_add_perimeter(root)
	_add_skyline(root)
	_add_ladder(root)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation = Vector3(deg_to_rad(-42.0), deg_to_rad(-35.0), 0.0)
	sun.shadow_enabled = true
	GraphicsAAA.apply_sun(sun)
	root.add_child(sun)
	# Sky bounce fill from opposite the sun: shadow sides read as
	# blue-grey bounce instead of black. No shadows = near-free.
	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(145.0), 0.0)
	fill.light_color = Color(0.62, 0.74, 0.95)
	fill.light_energy = 0.42
	fill.shadow_enabled = false
	root.add_child(fill)
	GraphicsAAA.add_static_gi(root, _gi_blocks())
	_bake_navmesh(root)

## GraphicsAAA.add_static_gi expects the old Blender-encoded block
## table; convert LAYOUT (Godot) into that encoding.
func _gi_blocks() -> Array:
	var out: Array = []
	for b in LAYOUT:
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
	var nav := ResourceLoader.load(NAVMESH_PATH, "NavigationMesh") as NavigationMesh
	if nav == null or nav.get_polygon_count() == 0:
		push_error("[ArenaNeon] pre-baked navmesh missing/empty at %s — baking from colliders" % NAVMESH_PATH)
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

static func _steel_mat(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	var alb := _tex("res://assets/textures/aaa/painted_steel_albedo.jpg")
	if alb != null:
		mat.albedo_texture = alb
	var nor := _tex("res://assets/textures/aaa/surface_normal.jpg")
	if nor != null:
		mat.normal_enabled = true
		mat.normal_texture = nor
		mat.normal_scale = 0.15
	var orm_tex := _tex("res://assets/textures/aaa/surface_orm.jpg")
	if orm_tex != null:
		mat.ao_enabled = true
		mat.ao_texture = orm_tex
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.roughness_texture = orm_tex
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.roughness = 0.38
	mat.metallic = 0.30
	mat.metallic_specular = 0.72 # sun glint + sky reflection on paint
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.30
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED # corrugated shell reads both sides (tunnel interior)
	return mat

static func _tint_mat(i: int) -> StandardMaterial3D:
	if _mats.is_empty():
		for t in TINTS:
			_mats.append(_steel_mat(t))
		_mats.append(_steel_mat(Color(1.15, 0.95, 0.70))) # crate
		_mats.append(_steel_mat(Color(1.30, 1.30, 1.26))) # barrier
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
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	var alb := _tex("res://assets/textures/aaa/concrete_albedo.jpg")
	if alb != null:
		mat.albedo_texture = alb
	var nor := _tex("res://assets/textures/aaa/surface_normal.jpg")
	if nor != null:
		mat.normal_enabled = true
		mat.normal_texture = nor
		mat.normal_scale = 0.4
	mat.roughness = 0.88
	mat.metallic = 0.0
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.25
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

static var _ground: StandardMaterial3D
static func _ground_mat() -> StandardMaterial3D:
	if _ground == null:
		_ground = StandardMaterial3D.new()
		_ground.albedo_color = Color(1.12, 1.08, 1.0)
		var alb := _tex("res://assets/textures/polyhaven/clean_asphalt_diff_1k.jpg")
		if alb != null:
			_ground.albedo_texture = alb
		var nor := _tex("res://assets/textures/aaa/surface_normal.jpg")
		if nor != null:
			_ground.normal_enabled = true
			_ground.normal_texture = nor
			_ground.normal_scale = 0.5
		_ground.roughness = 0.86
		_ground.metallic = 0.0
		_ground.metallic_specular = 0.38 # faint sun sheen on asphalt
		_ground.uv1_triplanar = true
		_ground.uv1_world_triplanar = true
		_ground.uv1_scale = Vector3.ONE * 0.22
		_ground.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _ground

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
	_add_box_body(root, "Floor", Vector3(0, -0.41, 0), Vector3(BOUNDS_HALF_X * 2.0, 0.82, BOUNDS_HALF_Z * 2.0), 0.0)
	var ground := PlaneMesh.new()
	ground.size = Vector2(BOUNDS_HALF_X * 2.0, BOUNDS_HALF_Z * 2.0)
	_mesh_instance(root, "Ground", ground, _ground_mat(), Vector3.ZERO, 0.0)
	var apron := PlaneMesh.new()
	apron.size = Vector2(220, 160)
	var apron_mi := _mesh_instance(root, "Apron", apron, _concrete_mat(Color(0.48, 0.48, 0.46)), Vector3(0, -0.05, 0), 0.0)
	apron_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.85, 0.82, 0.72, 0.55)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.roughness = 0.9
	var yellow := paint.duplicate() as StandardMaterial3D
	yellow.albedo_color = Color(0.85, 0.65, 0.15, 0.55)
	for spec in [
		[Vector3(0, 0.015, -10.0), Vector2(50, 0.18), paint],
		[Vector3(0, 0.015, 10.0), Vector2(50, 0.18), paint],
		[Vector3(-15.0, 0.015, 0), Vector2(0.18, 28), yellow],
		[Vector3(15.0, 0.015, 0), Vector2(0.18, 28), yellow],
		[Vector3(0, 0.015, -4.5), Vector2(16, 0.18), yellow],
		[Vector3(0, 0.015, 4.5), Vector2(16, 0.18), yellow],
	]:
		var line := PlaneMesh.new()
		line.size = spec[1]
		var mi := _mesh_instance(root, "Marking", line, spec[2], spec[0], 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _add_layout(root: Node3D) -> void:
	for b in LAYOUT:
		var pos: Vector3 = b["pos"]
		var size: Vector3 = b["size"]
		var rot := float(b.get("rot", 0.0))
		var surf := "concrete"
		match String(b["visual"]):
			"container", "tunnel_wall", "tunnel_roof", "barrel":
				surf = "metal"
			"crate":
				surf = "wood"
			"barrier":
				surf = "concrete"
		_add_box_body(root, String(b["name"]), pos, size, rot, surf)
		_record_footprint(pos, size, String(b["kind"]), rot)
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
				var lid := BoxMesh.new()
				lid.size = Vector3(size.x * 0.7, size.y * 0.55, size.z * 0.7)
				_mesh_instance(root, String(b["name"]) + "Top", lid, _tint_mat(6), pos + Vector3(0.15, size.y * 0.78, -0.1), rot + 20.0)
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

## Visible perimeter: concrete wall + collision at the bounds.
func _add_perimeter(root: Node3D) -> void:
	var h := 3.2
	var t := 0.6
	var specs := [
		["WallN", Vector3(0, h / 2, -BOUNDS_HALF_Z - t / 2), Vector3(BOUNDS_HALF_X * 2 + t * 2, h, t)],
		["WallS", Vector3(0, h / 2, BOUNDS_HALF_Z + t / 2), Vector3(BOUNDS_HALF_X * 2 + t * 2, h, t)],
		["WallW", Vector3(-BOUNDS_HALF_X - t / 2, h / 2, 0), Vector3(t, h, BOUNDS_HALF_Z * 2)],
		["WallE", Vector3(BOUNDS_HALF_X + t / 2, h / 2, 0), Vector3(t, h, BOUNDS_HALF_Z * 2)],
	]
	for spec in specs:
		_add_box_body(root, spec[0], spec[1], spec[2], 0.0)
		var box := BoxMesh.new()
		box.size = spec[2]
		_mesh_instance(root, spec[0] + "Mesh", box, _concrete_mat(Color(0.82, 0.82, 0.80)), spec[1], 0.0)

## Outside-the-walls depth: aligned container rows, gantry crane,
## light poles. No collision, no shadow casting (fake contact quads).
func _add_skyline(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	# Aligned port rows outside each wall (not scattered): stacks in
	# bays along the yard, like a real container terminal.
	var rows: Array = []
	for x in range(-36, 37, 9):
		rows.append([Vector3(x, 1.3, -30.0), 0.0])
		rows.append([Vector3(x + 4, 1.3, 31.0), 0.0])
	for z in range(-24, 25, 9):
		rows.append([Vector3(-40.0, 1.3, z), 90.0])
		rows.append([Vector3(41.0, 1.3, z + 4), 90.0])
	for row in rows:
		if rng.randf() < 0.18:
			continue # gaps in the rows read as terminal aisles
		var pos: Vector3 = row[0]
		var rot: float = row[1]
		var shadow_quad := PlaneMesh.new()
		shadow_quad.size = Vector2(8.5, 5.0)
		var sq := _mesh_instance(root, "SkylineShadow", shadow_quad, _shadow_mat(), pos + Vector3(0, -1.27, 0), rot)
		sq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var stack := rng.randi_range(1, 3)
		for s in stack:
			var mi := _mesh_instance(root, "SkylineStack", container_mesh(),
				_tint_mat(rng.randi_range(0, 5)),
				pos + Vector3(0, float(s) * 2.6, 0), rot)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Gantry crane, north-west skyline.
	var crane_mat := _steel_mat(Color(0.70, 0.78, 0.88))
	for leg_x in [-52.0, -34.0]:
		var leg := BoxMesh.new()
		leg.size = Vector3(1.2, 26.0, 1.2)
		var mi := _mesh_instance(root, "CraneLeg", leg, crane_mat, Vector3(leg_x, 13.0, -44.0), 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam := BoxMesh.new()
	beam.size = Vector3(34.0, 2.0, 1.6)
	var beam_mi := _mesh_instance(root, "CraneBeam", beam, crane_mat, Vector3(-43.0, 26.5, -44.0), 0.0)
	beam_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cab := BoxMesh.new()
	cab.size = Vector3(3.0, 3.0, 3.0)
	var cab_mi := _mesh_instance(root, "CraneCab", cab, crane_mat, Vector3(-40.0, 23.5, -44.0), 0.0)
	cab_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Yard light poles inside the walls (visual only).
	for p in [Vector3(-24, 0, -16), Vector3(24, 0, -16), Vector3(-24, 0, 16), Vector3(24, 0, 16)]:
		var pole := CylinderMesh.new()
		pole.top_radius = 0.07
		pole.bottom_radius = 0.09
		pole.height = 7.0
		pole.radial_segments = 8
		_mesh_instance(root, "LightPole", pole, crane_mat, p + Vector3(0, 3.5, 0), 0.0)
		var head := BoxMesh.new()
		head.size = Vector3(0.9, 0.18, 0.4)
		_mesh_instance(root, "LightHead", head, crane_mat, p + Vector3(0, 7.05, 0), 0.0)

## Ladder onto the centre tunnel roof (2.9 m top; mantle cap is
## 2.2 m, so the ladder is the intended way up, crates the mantle
## way). South face of the tunnel, east of centre.
func _add_ladder(root: Node3D) -> void:
	var ladder := LadderVolume.create(
		Vector3(2.6, 1.45, 1.95), Vector3(1.0, 2.9, 0.9),
		Vector3(0.0, 0.0, -1.0))
	ladder.name = "LadderCentreRoof"
	root.add_child(ladder)
	var rail_mat := _steel_mat(Color(0.60, 0.64, 0.70))
	for dx in [-0.3, 0.3]:
		var rail := BoxMesh.new()
		rail.size = Vector3(0.06, 2.9, 0.06)
		_mesh_instance(root, "LadderRail", rail, rail_mat, Vector3(2.6 + dx, 1.45, 1.62), 0.0)
	var rung_y := 0.3
	while rung_y < 2.85:
		var rung := BoxMesh.new()
		rung.size = Vector3(0.66, 0.05, 0.05)
		var mi := _mesh_instance(root, "LadderRung", rung, rail_mat, Vector3(2.6, rung_y, 1.62), 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rung_y += 0.35

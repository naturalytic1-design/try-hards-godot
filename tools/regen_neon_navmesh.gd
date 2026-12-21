extends SceneTree
## Regenerate resources/neon_navmesh.tres — the PRE-BAKED ArenaNeon
## navmesh the game loads at startup (no runtime bake hitch).
##
## Run after ANY change to a map layout / perimeter / floor:
##   godot --headless --path . --script res://tools/regen_neon_navmesh.gd -- <map_id>
## map_id is MapCatalog.MapId (0 Container Yard default, 1 Dry Dock);
## output path comes from the map def.
##
## Why pre-baked: the old runtime bake_navigation_mesh(true) parsed
## the NavigationRegion3D's own children (none — the geometry is its
## siblings), so the shipped navmesh was EMPTY (0 polygons, measured
## 2026-12-15) and bots always fell back to direct steering. Baking
## correctly at startup costs ~3 ms parse + ~12-17 ms bake on this
## desktop (static colliders only), several times that on a 2019
## phone — a startup hitch for a map that never changes. Bake here,
## ship the .tres, load it in ArenaNeon._bake_navmesh.
##
## Source geometry = static colliders only (floor, cover boxes,
## perimeter walls): the collision the bots actually walk against,
## not the 22k-tri visual mesh.

var _out_path := "res://resources/neon_navmesh.tres"

var _phase := 0
var _region: NavigationRegion3D
var _wait := 0

func _process(_delta: float) -> bool:
	if _phase == 0:
		_phase = 1
		var map_id := 0
		var args := OS.get_cmdline_user_args()
		if args.size() > 0:
			map_id = clampi(int(args[0]), 0, MapCatalog.map_count() - 1)
		var def := MapCatalog.def(map_id)
		_out_path = String(def["navmesh_path"])
		var root_node := Node3D.new()
		root.add_child(root_node)
		var arena := ArenaNeon.build_arena(root_node, def)
		_region = arena.find_child("NavRegion", true, false) as NavigationRegion3D
		return false
	_wait += 1
	if _wait < 5:
		return false
	var nav := NavigationMesh.new()
	nav.cell_size = 0.3
	nav.cell_height = 0.25
	nav.agent_height = 1.8
	nav.agent_radius = 0.4
	nav.agent_max_climb = 0.4
	nav.agent_max_slope = 50.0
	nav.geometry_parsed_geometry_type = \
		NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	var src := NavigationMeshSourceGeometryData3D.new()
	var t0 := Time.get_ticks_usec()
	# Parse from the arena root (the region's parent): floor, cover
	# and perimeter bodies are the region's siblings.
	NavigationServer3D.parse_source_geometry_data(nav, src, _region.get_parent())
	var parse_ms := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	NavigationServer3D.bake_from_source_geometry_data(nav, src)
	var bake_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("[regen_neon_navmesh] parse=%.2f ms bake=%.2f ms polys=%d verts=%d" % [
		parse_ms, bake_ms, nav.get_polygon_count(), nav.get_vertices().size()])
	if nav.get_polygon_count() == 0:
		push_error("[regen_neon_navmesh] baked 0 polygons — NOT saving")
		return true
	var err := ResourceSaver.save(nav, _out_path)
	print("[regen_neon_navmesh] save %s -> %s" % [_out_path, error_string(err)])
	return true

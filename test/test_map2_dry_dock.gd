## Map 2 "Dry Dock" tests (BO6 wave 3, 2026-12-21): the second
## playable map holds the same bars as map 1 — spawn validity,
## sightline caps, cover bands, connectivity, navmesh paths,
## mode spawn logic (FFA/TDM/Hardpoint/Domination), minimap
## bounds, merged draw budget, no yellow. Design:
## docs/map2-dry-dock-dec21.md.
extends GutTest

const EYE := 1.7

var _def: Dictionary
var _arena: ArenaNeon
var _space: PhysicsDirectSpaceState3D

func before_each() -> void:
	_def = MapCatalog.def(MapCatalog.MapId.DRY_DOCK)
	_arena = ArenaNeon.new()
	_arena.map_def = _def
	add_child_autofree(_arena)
	_arena.build()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_space = get_tree().root.world_3d.direct_space_state

func after_each() -> void:
	_arena = null
	_space = null
	ArenaNeon.active_def = {}

func _blocked(a: Vector3, b: Vector3) -> bool:
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(
		a + Vector3.UP * EYE, b + Vector3.UP * EYE))
	return not hit.is_empty()

func _point_rot_rect_distance(p: Vector2, fp: Dictionary) -> float:
	var rect: Rect2 = fp["rect"]
	var half: Vector2 = fp["half"]
	var r := deg_to_rad(float(fp["rot_deg"]))
	var dx: float = p.x - rect.get_center().x
	var dz: float = p.y - rect.get_center().y
	var lx: float = dx * cos(r) - dz * sin(r)
	var lz: float = dx * sin(r) + dz * cos(r)
	var ex: float = maxf(absf(lx) - half.x, 0.0)
	var ez: float = maxf(absf(lz) - half.y, 0.0)
	return Vector2(ex, ez).length()

func test_catalog_complete_for_both_maps() -> void:
	assert_eq(MapCatalog.map_count(), 2, "two maps in the lobby selector")
	for map_id in range(MapCatalog.map_count()):
		var def := MapCatalog.def(map_id)
		for key in ["name", "layout", "bounds", "spawns", "ffa_spawns",
				"player_spawn", "team1_spawns", "team2_spawns",
				"bot_ffa_spawns", "patrol", "hills", "dom_points",
				"plate_spots", "equipment_spots", "navmesh_path"]:
			assert_true(def.has(key), "map %d def has %s" % [map_id, key])
		assert_eq((def["spawns"] as Array).size(), 10, "map %d 10 base spawns" % map_id)
		assert_eq((def["team1_spawns"] as Array).size(), 5, "map %d team1 5 spawns" % map_id)
		assert_eq((def["team2_spawns"] as Array).size(), 5, "map %d team2 5 spawns" % map_id)
		assert_eq((def["bot_ffa_spawns"] as Array).size(), 20, "map %d 20 bot slots" % map_id)
		assert_eq((def["hills"] as Array).size(), 5, "map %d 5 hills" % map_id)
		assert_eq((def["dom_points"] as Array).size(), 3, "map %d dom A/B/C" % map_id)
		assert_true(ResourceLoader.exists(String(def["navmesh_path"])),
			"map %d pre-baked navmesh shipped" % map_id)
	# Map 1 def references the shipped consts, never copies.
	var yard := MapCatalog.def(MapCatalog.MapId.CONTAINER_YARD)
	assert_eq(yard["hills"], MatchController.HP_HILLS, "yard hills = shipped const")
	assert_eq(yard["dom_points"], MatchController.DOM_POINTS, "yard dom = shipped const")
	assert_eq(yard["layout"], ArenaNeon.LAYOUT, "yard layout = shipped const")

func test_spawns_valid_and_clear() -> void:
	var bounds: Vector2 = _def["bounds"]
	for s in _def["ffa_spawns"]:
		assert_true(absf(s.x) < bounds.x and absf(s.z) < bounds.y,
			"spawn %s in bounds" % s)
		var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(
			s + Vector3.UP * 2.0, s + Vector3.DOWN * 1.0))
		assert_false(hit.is_empty(), "spawn %s has ground" % s)
		if not hit.is_empty():
			assert_almost_eq((hit["position"] as Vector3).y, 0.0, 0.05,
				"spawn %s on ground" % s)
		for fp in _arena.get_footprints():
			if fp["kind"] != "solid" or float(fp["bottom_y"]) > 1.0:
				continue
			assert_gt(_point_rot_rect_distance(Vector2(s.x, s.z), fp), 0.8,
				"spawn %s clear of cover" % s)
	# Team spawns sit in their own base half.
	for s in _def["team1_spawns"]:
		assert_gt(s.x, 20.0, "team1 spawn %s in east base" % s)
	for s in _def["team2_spawns"]:
		assert_lt(s.x, -20.0, "team2 spawn %s in west base" % s)
	# Active-map static queries answer for Dry Dock once built.
	assert_eq(ArenaNeon.get_spawn_points().size(), 10, "active spawns = dock")
	assert_true(ArenaNeon.random_spawn() in _def["spawns"], "random spawn on dock")

func test_lane_axis_sightlines_capped() -> void:
	# Every lane axis blocked before centre from either base
	# (cap ~25 m): hall, shoulders, centre, wall corridors, alley.
	for z in [-16.8, -13.0, -11.0, -7.5, -4.5, 0.0, 4.5, 7.5, 9.6, 11.0, 13.0, 16.8]:
		assert_true(_blocked(Vector3(-26, 0, z), Vector3(0, 0, z)),
			"west lane z=%.1f blocked before centre" % z)
		assert_true(_blocked(Vector3(26, 0, z), Vector3(0, 0, z)),
			"east lane z=%.1f blocked before centre" % z)
	for x in [-13.0, 0.0, 13.0]:
		assert_true(_blocked(Vector3(x, 0, -16), Vector3(x, 0, 0)),
			"connector x=%.0f hall half blocked" % x)
		assert_true(_blocked(Vector3(x, 0, 16), Vector3(x, 0, 0)),
			"connector x=%.0f alley half blocked" % x)

func test_spawns_hidden_from_power_points() -> void:
	var powers := [
		Vector3(0, 0, 0), Vector3(-10.5, 0, -13), Vector3(10.5, 0, -13),
		Vector3(-10.5, 0, 13.5), Vector3(10.5, 0, 13.5),
		Vector3(-13, 0, -4.5), Vector3(13, 0, 4.5),
		Vector3(-13, 0, 4.5), Vector3(13, 0, -4.5),
		Vector3(2.8, 0, -6.6), Vector3(2.8, 0, 6.6),
		Vector3(-2.8, 0, -6.6), Vector3(-2.8, 0, 6.6),
		Vector3(-19, 0, 0), Vector3(19, 0, 0),
	]
	var open_pairs := 0
	for s in _def["spawns"]:
		for p in powers:
			if not _blocked(p, s):
				open_pairs += 1
				print("[MAP2] open spawn/power sightline: power %s -> spawn %s" % [p, s])
	assert_lte(open_pairs, 2,
		"only %d spawn/power sightlines open" % open_pairs)
	# No spawn sees another spawn across the map.
	for a in _def["spawns"]:
		for b in _def["spawns"]:
			if a.x * b.x < 0.0:
				assert_true(_blocked(a, b), "spawn %s cannot see %s" % [a, b])

func test_cover_heights_in_readable_bands() -> void:
	for b in _def["layout"]:
		if String(b["kind"]) != "solid":
			continue
		var top: float = (b["pos"] as Vector3).y + (b["size"] as Vector3).y * 0.5
		var bottom: float = (b["pos"] as Vector3).y - (b["size"] as Vector3).y * 0.5
		if bottom > 1.0:
			continue # roof parapets/firewalls: elevated, not ground cover
		if String(b["visual"]) == "platform":
			assert_lte(top, 0.4, "platform is a step, not cover")
			continue
		assert_true((top >= 0.85 and top <= 1.3) or top >= 2.4,
			"%s top %.2f m in a readable band" % [b["name"], top])

func test_connectivity_spawns_doors_objectives() -> void:
	var cell := 0.5
	var bounds: Vector2 = _def["bounds"]
	var nx := int(bounds.x * 2.0 / cell)
	var nz := int(bounds.y * 2.0 / cell)
	var blocked := {}
	for fp in _arena.get_footprints():
		if fp["kind"] != "solid":
			continue
		# Ground blockers only: platform step and elevated parapets
		# do not block walking.
		if float(fp["bottom_y"]) > 1.0 or float(fp["top_y"]) <= 0.6:
			continue
		var rect: Rect2 = fp["rect"]
		for gx in range(nx):
			for gz in range(nz):
				var p := Vector2(-bounds.x + (gx + 0.5) * cell,
					-bounds.y + (gz + 0.5) * cell)
				if rect.grow(0.45).has_point(p) \
						and _point_rot_rect_distance(p, fp) < 0.45:
					blocked[Vector2i(gx, gz)] = true
	var to_cell := func(s: Vector3) -> Vector2i:
		return Vector2i(int((s.x + bounds.x) / cell), int((s.z + bounds.y) / cell))
	var start: Vector2i = to_cell.call(_def["spawns"][0])
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= nx or n.y >= nz:
				continue
			if seen.has(n) or blocked.has(n):
				continue
			seen[n] = true
			queue.append(n)
	for s in _def["ffa_spawns"]:
		assert_true(seen.has(to_cell.call(s)), "spawn %s reachable" % s)
	for h in _def["hills"]:
		assert_true(seen.has(to_cell.call(h)), "hill %s reachable" % h)
	for d in _def["dom_points"]:
		assert_true(seen.has(to_cell.call(d)), "dom point %s reachable" % d)
	for pt in [Vector3(-20.8, 0, -13), Vector3(20.8, 0, -13),
			Vector3(-20.8, 0, 2.4), Vector3(20.8, 0, 2.4),
			Vector3(-13, 0, -6.5), Vector3(13, 0, -6.5),
			Vector3(-13, 0, 6.5), Vector3(13, 0, 6.5),
			Vector3(-2.8, 0, -6.6), Vector3(2.8, 0, 6.6),
			Vector3(-11.8, 0, -9.8), Vector3(11.8, 0, 9.8),
			Vector3(-22.5, 0, 17.2), Vector3(22.5, 0, 17.2)]:
		assert_true(seen.has(to_cell.call(pt)), "door/route %s reachable" % pt)
	var open_ratio := float(seen.size()) / float(nx * nz)
	assert_between(open_ratio, 0.40, 0.90,
		"dock %.0f%% open" % (open_ratio * 100.0))

func test_objectives_clear_and_fair() -> void:
	for pt in _def["hills"] + _def["dom_points"]:
		for fp in _arena.get_footprints():
			if fp["kind"] != "solid" or float(fp["bottom_y"]) > 1.0:
				continue
			if float(fp["top_y"]) <= 0.6:
				continue # platform under centre hill/dom B is intended
			assert_gt(_point_rot_rect_distance(Vector2(pt.x, pt.z), fp), 0.6,
				"objective %s clear of %s" % [pt, fp["rect"]])
	# Dom A/C mirror-fair: equal distance from their home spawns,
	# B equidistant from both bases.
	var dom: Array = _def["dom_points"]
	assert_almost_eq(dom[0].distance_to(Vector3(25.5, 0, 0)),
		dom[2].distance_to(Vector3(-25.5, 0, 0)), 0.01, "dom A/C mirror fair")
	assert_almost_eq(dom[1].distance_to(Vector3(25.5, 0, 0)),
		dom[1].distance_to(Vector3(-25.5, 0, 0)), 0.01, "dom B centred")
	# Pickups in bounds and clear (map-1 audit lesson).
	for spot in _def["plate_spots"]:
		assert_true(absf(spot.x) < 28.0 and absf(spot.z) < 18.0,
			"plate %s in bounds" % spot)
	for kind in _def["equipment_spots"]:
		var spot: Vector3 = _def["equipment_spots"][kind]
		assert_true(absf(spot.x) < 28.0 and absf(spot.z) < 18.0,
			"equipment %s in bounds" % spot)

func test_navmesh_paths_spawn_to_objectives() -> void:
	var region := _arena.find_child("NavRegion", true, false) as NavigationRegion3D
	assert_not_null(region, "nav region built")
	assert_not_null(region.navigation_mesh, "pre-baked navmesh loaded")
	assert_gt(region.navigation_mesh.get_polygon_count(), 100,
		"navmesh has real polys (%d)" % region.navigation_mesh.get_polygon_count())
	for i in 10:
		await get_tree().physics_frame
	var map := region.get_navigation_map()
	NavigationServer3D.map_force_update(map)
	var from := NavigationServer3D.map_get_closest_point(map, Vector3(-25.5, 0.0, 0.0))
	print("[MAP2] nav closest to west spawn: %s" % from)
	for target in _def["hills"] + _def["dom_points"]:
		var closest := NavigationServer3D.map_get_closest_point(map, target)
		var path := NavigationServer3D.map_get_path(map, from, target, true)
		print("[MAP2] nav -> %s closest %s (%.2f m) path pts %d end %s" % [
			target, closest, closest.distance_to(target), path.size(),
			path[path.size() - 1] if path.size() > 0 else Vector3.ZERO])
		assert_gt(path.size(), 1, "nav path west spawn -> %s" % target)
		if path.size() > 1:
			# Centre hill/dom B sit on the platform amid cover:
			# nav ends at the platform edge (~2.9 m), bots steer
			# the last metres. Every other objective: on the point.
			var tol := 3.2 if target == Vector3.ZERO else 1.2
			assert_lt(path[path.size() - 1].distance_to(target), tol,
				"nav path ends at %s" % target)

func test_mode_spawn_logic_on_dock() -> void:
	var mc := MatchController.new()
	add_child_autofree(mc)
	mc.set_map(MapCatalog.MapId.DRY_DOCK, _def["hills"], _def["dom_points"],
		_def["spawns"], _def["ffa_spawns"])
	assert_eq(mc.map_id, MapCatalog.MapId.DRY_DOCK, "map id stored")
	assert_eq(mc.hill_position(), Vector3.ZERO, "hill 1 = platform")
	assert_eq(mc.get_objective_state()["points"][0]["position"],
		Vector3(19.0, 0.0, 2.8), "dom A on dock")
	# Team modes: respawn only in own base.
	for mode in [MatchController.GameMode.TDM, MatchController.GameMode.HARDPOINT,
			MatchController.GameMode.DOMINATION]:
		mc.set_game_mode(mode)
		for i in 12:
			assert_gt(mc.pick_spawn_point([], 1).x, 20.0, "team1 spawn east")
			assert_lt(mc.pick_spawn_point([], 2).x, -20.0, "team2 spawn west")
	# FFA: wider set incl. lane spawns, farthest-from-enemy pick.
	mc.set_game_mode(MatchController.GameMode.FFA)
	var pick := mc.pick_spawn_point([Vector3(25.5, 0, 0)], 0)
	assert_lt(pick.x, 0.0, "FFA pick away from enemy at east spawn")
	# Snapshot carries the map for LAN clients.
	mc.set_game_mode(MatchController.GameMode.TDM)
	var snap := mc.get_snapshot()
	assert_eq(int(snap["map_id"]), MapCatalog.MapId.DRY_DOCK, "snapshot map_id")
	var client := MatchController.new()
	add_child_autofree(client)
	client.apply_snapshot(snap)
	assert_eq(client.map_id, MapCatalog.MapId.DRY_DOCK, "client adopts host map")

func test_minimap_bounds_and_layout_follow_map() -> void:
	var mm := Minimap.new()
	add_child_autofree(mm)
	mm.size = Vector2(340, 219)
	mm.set_map(_def)
	assert_eq(mm.world_to_map(Vector3(-28, 0, -18)), Vector2.ZERO, "NW corner")
	assert_eq(mm.world_to_map(Vector3(28, 0, 18)), Vector2(340, 219), "SE corner")
	assert_eq(mm.world_to_map(Vector3.ZERO), Vector2(170, 109.5), "centre")
	mm.set_map(MapCatalog.def(MapCatalog.MapId.CONTAINER_YARD))
	assert_eq(mm.world_to_map(Vector3.ZERO), Vector2(170, 109.5), "yard centre")

func test_merged_draw_budget_and_no_yellow() -> void:
	var meshes: Array[Node] = _arena.find_children("*", "MeshInstance3D", true, false)
	var tris := 0
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			tris += int(mi.mesh.get_faces().size() / 3.0)
	print("[MAP2] merged meshes=%d tris=%d" % [meshes.size(), tris])
	assert_lte(meshes.size(), 16, "dock %d merged draws" % meshes.size())
	assert_lt(tris, 80000, "dock %d tris" % tris)
	# No yellow in any dock paint/marking definition.
	for m in _def["markings"]:
		assert_ne(String(m[2]), "yellow", "marking colour not yellow")
	assert_gt(Minimap.PING_COLOR.b, Minimap.PING_COLOR.r, "ping stays cyan")

func test_lobby_map_select_signal_and_clamp() -> void:
	# Menu not added to tree: select_map must still clamp, store
	# and emit (main rebuilds the arena on this signal). Card /
	# summary refresh is null-guarded pre-build.
	var menu := MenuController.new()
	var seen: Array[int] = []
	menu.map_selected.connect(func(id: int) -> void: seen.append(id))
	menu.select_map(MapCatalog.MapId.DRY_DOCK)
	assert_eq(menu.selected_map, MapCatalog.MapId.DRY_DOCK, "dock selected")
	menu.select_map(99)
	assert_eq(menu.selected_map, MapCatalog.map_count() - 1, "clamped high")
	menu.select_map(-3)
	assert_eq(menu.selected_map, 0, "clamped low")
	assert_eq(seen.size(), 3, "signal emitted per select")
	assert_eq(MapCatalog.display_name(MapCatalog.MapId.DRY_DOCK), "DRY DOCK")
	menu.free()

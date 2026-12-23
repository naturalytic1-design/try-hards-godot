## PvP map tests (Patrick 2026-12-17): 56 x 36 m container yard
## designed with intent — west/east spawn bases behind screens,
## three lanes, three connectors, centre tunnel control,
## rotational symmetry, no spawn-to-spawn sightline.
extends GutTest

const EYE_HEIGHT := 1.7

var _arena: ArenaNeon
var _space: PhysicsDirectSpaceState3D

func before_each() -> void:
	_arena = ArenaNeon.new()
	add_child_autofree(_arena)
	_arena.build()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_space = get_tree().root.world_3d.direct_space_state

func after_each() -> void:
	_arena = null
	_space = null

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))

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

func test_ten_spawns_for_ten_players() -> void:
	var spawns := ArenaNeon.get_spawn_points()
	assert_eq(spawns.size(), 10, "10 spawns for 10 players")
	for i in range(spawns.size()):
		for j in range(i + 1, spawns.size()):
			var d: float = Vector2(spawns[i].x - spawns[j].x, spawns[i].z - spawns[j].z).length()
			assert_gt(d, 5.5, "spawns %d/%d %.1f m apart (min 5.5, base rows)" % [i, j, d])

func test_spawns_inside_bounds_on_ground_clear_of_cover() -> void:
	for s in ArenaNeon.get_spawn_points():
		assert_true(absf(s.x) <= ArenaNeon.BOUNDS_HALF_X, "spawn %s in bounds x" % s)
		assert_true(absf(s.z) <= ArenaNeon.BOUNDS_HALF_Z, "spawn %s in bounds z" % s)
		var hit := _ray(s + Vector3.UP * 2.0, s + Vector3.DOWN * 1.0)
		assert_false(hit.is_empty(), "spawn %s has ground" % s)
		if not hit.is_empty():
			assert_almost_eq((hit["position"] as Vector3).y, 0.0, 0.05, "spawn %s on ground" % s)
		for fp in _arena.get_footprints():
			if fp["kind"] != "solid":
				continue
			assert_gt(_point_rot_rect_distance(Vector2(s.x, s.z), fp), 1.2,
				"spawn %s clear of cover" % s)

func test_spawn_facings_point_into_arena() -> void:
	var spawns := ArenaNeon.get_spawn_points()
	var yaws := ArenaNeon.get_spawn_yaws()
	assert_eq(yaws.size(), 10, "one yaw per spawn")
	for i in range(spawns.size()):
		var forward := Vector3(-sin(yaws[i]), 0.0, -cos(yaws[i]))
		var to_center: Vector3 = -spawns[i]
		to_center.y = 0.0
		assert_gt(forward.dot(to_center.normalized()), 0.9, "spawn %d faces centre" % i)

## Route connectivity: BFS on a 0.5 m grid avoiding solid footprints
## (0.45 m body clearance). Every spawn must reach every other spawn,
## and the centre tunnel interior must be reachable — the three
## lanes + connectors are real routes, not decoration.
func test_all_spawns_connected_and_tunnel_open() -> void:
	var cell := 0.5
	var nx := int(ArenaNeon.BOUNDS_HALF_X * 2.0 / cell)
	var nz := int(ArenaNeon.BOUNDS_HALF_Z * 2.0 / cell)
	var blocked := {}
	for fp in _arena.get_footprints():
		if fp["kind"] != "solid":
			continue
		var rect: Rect2 = fp["rect"]
		for gx in range(nx):
			for gz in range(nz):
				var p := Vector2(-ArenaNeon.BOUNDS_HALF_X + (gx + 0.5) * cell,
					-ArenaNeon.BOUNDS_HALF_Z + (gz + 0.5) * cell)
				if rect.grow(0.45).has_point(p) \
						and _point_rot_rect_distance(p, fp) < 0.45:
					blocked[Vector2i(gx, gz)] = true
	var to_cell := func(s: Vector3) -> Vector2i:
		return Vector2i(int((s.x + ArenaNeon.BOUNDS_HALF_X) / cell),
			int((s.z + ArenaNeon.BOUNDS_HALF_Z) / cell))
	var start: Vector2i = to_cell.call(ArenaNeon.get_spawn_points()[0])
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
	for s in ArenaNeon.get_spawn_points():
		assert_true(seen.has(to_cell.call(s)), "spawn %s reachable" % s)
	assert_true(seen.has(to_cell.call(Vector3.ZERO)), "tunnel centre reachable")
	assert_true(seen.has(to_cell.call(Vector3(3, 0, -12))), "north lane reachable")
	assert_true(seen.has(to_cell.call(Vector3(-3, 0, 12))), "south lane reachable")
	for pt in [Vector3(-13, 0, -13.5), Vector3(-13, 0, 13.5), Vector3(13, 0, -13.5),
			Vector3(13, 0, 13.5), Vector3(-13, 0, 6), Vector3(13, 0, -6),
			Vector3(-20, 0, 0), Vector3(20, 0, 0)]:
		assert_true(seen.has(to_cell.call(pt)), "connector/lane point %s reachable" % pt)
	var open_ratio := float(seen.size()) / float(nx * nz)
	assert_between(open_ratio, 0.45, 0.90,
		"yard %.0f%% open — routes exist, cover still breaks sightlines" % (open_ratio * 100.0))

func test_cover_blocks_eye_height_sightlines() -> void:
	# Divider bands break the lane-to-lane eye rays.
	var hit := _ray(Vector3(-25.0, EYE_HEIGHT, -7.0), Vector3(25.0, EYE_HEIGHT, -7.0))
	assert_false(hit.is_empty(), "divider band breaks the z=-7 sightline")
	var hit2 := _ray(Vector3(0.0, EYE_HEIGHT, -16.0), Vector3(0.0, EYE_HEIGHT, 16.0))
	assert_false(hit2.is_empty(), "flank block/tunnel break the centre connector sightline")
	var hit3 := _ray(Vector3(-13.0, EYE_HEIGHT, -16.0), Vector3(-13.0, EYE_HEIGHT, 16.0))
	assert_false(hit3.is_empty(), "centre block breaks the west connector sightline")
	var hit4 := _ray(Vector3(-25.0, EYE_HEIGHT, -16.0), Vector3(25.0, EYE_HEIGHT, -16.0))
	assert_false(hit4.is_empty(), "flank contest block caps the north flank sightline")

## Spawn safety: no eye-height ray from any spawn reaches an ENEMY
## spawn (west 0-4 vs east 5-9) — screens, divider bands and the
## tunnel see to that. Same-base spawns seeing teammates is fine.
func test_no_spawn_sees_another_spawn() -> void:
	var spawns := ArenaNeon.get_spawn_points()
	for i in range(spawns.size()):
		for j in range(spawns.size()):
			if (i < 5) == (j < 5):
				continue # same base: teammates, not a safety leak
			var from: Vector3 = spawns[i] + Vector3.UP * EYE_HEIGHT
			var to: Vector3 = spawns[j] + Vector3.UP * EYE_HEIGHT
			var hit := _ray(from, to)
			assert_false(hit.is_empty(),
				"spawn %d cannot see spawn %d (blocked)" % [i, j])
			if not hit.is_empty():
				assert_lt((hit["position"] as Vector3).distance_to(from),
					from.distance_to(to) - 0.5,
					"spawn %d->%d blocked before the target" % [i, j])

## Fairness: every solid layout entry has a 180-degree rotational
## twin, so neither base/lane has a cover advantage. One named
## exception (layout-exact-dec23, Patrick's reference frame):
## the jersey row in front of the cream/orange stack has no twin
## in front of the blue stack — that twin walled the left
## foreground into a symmetric corridor; the reference apron
## there is open. Low cover only, everything else twins.
func test_layout_rotationally_symmetric() -> void:
	for b in ArenaNeon.LAYOUT:
		if String(b["name"]).begins_with("BarrierJersey"):
			continue
		var pos: Vector3 = b["pos"]
		var twin := Vector3(-pos.x, pos.y, -pos.z)
		var found := false
		for o in ArenaNeon.LAYOUT:
			if (o["pos"] as Vector3).distance_to(twin) < 0.01 \
					and String(o["kind"]) == String(b["kind"]):
				found = true
				break
		assert_true(found, "%s has a rotational twin at %s" % [b["name"], twin])

func test_perimeter_walls_contain_the_yard() -> void:
	var hit_e := _ray(Vector3(0.0, EYE_HEIGHT, -12.0), Vector3(40.0, EYE_HEIGHT, -12.0))
	assert_false(hit_e.is_empty(), "east wall exists")
	if not hit_e.is_empty():
		assert_lte((hit_e["position"] as Vector3).x, ArenaNeon.BOUNDS_HALF_X + 0.01,
			"east wall at bounds")
	var hit_n := _ray(Vector3(7.0, EYE_HEIGHT, 0.0), Vector3(7.0, EYE_HEIGHT, -30.0))
	assert_false(hit_n.is_empty(), "north wall exists")
	if not hit_n.is_empty():
		assert_gte((hit_n["position"] as Vector3).z, -ArenaNeon.BOUNDS_HALF_Z - 0.01,
			"north wall at bounds")

func test_map_is_light_and_has_sun_navmesh() -> void:
	assert_not_null(_arena.find_child("Sun", true, false), "sun")
	var region := _arena.find_child("NavRegion", true, false) as NavigationRegion3D
	assert_not_null(region, "nav region")
	assert_gt(region.navigation_mesh.get_polygon_count(), 150, "pre-baked navmesh real")
	var meshes: Array[Node] = _arena.find_children("*", "MeshInstance3D", true, false)
	var tris := 0
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			tris += int(mi.mesh.get_faces().size() / 3.0)
	print("[SHIPMENT] meshes=%d tris=%d" % [meshes.size(), tris])
	assert_lt(tris, 80000, "map %d tris — unbelievable light" % tris)
	assert_lt(meshes.size(), 220, "map %d meshes incl skyline" % meshes.size())

func test_container_mesh_is_corrugated_not_flat_box() -> void:
	var mesh := ArenaNeon.container_mesh()
	var tris := int(mesh.get_faces().size() / 3.0)
	assert_between(tris, 200, 900, "container %d tris (ribs/doors/posts)" % tris)

## Map visual pass (2026-12-21): signage atlas is real, original and
## yellow-free; decals merge into the existing draw budget.
func test_signage_atlas_present_and_no_yellow() -> void:
	assert_true(ResourceLoader.exists(ArenaNeon.SIGNAGE_ATLAS),
		"signage atlas ships")
	assert_gte(ArenaNeon.SIGNAGE_REGIONS.size(), 12,
		"atlas regions for codes/signs/ground/props")
	for region_name in ArenaNeon.SIGNAGE_REGIONS:
		var r: Rect2 = ArenaNeon.SIGNAGE_REGIONS[region_name]
		assert_true(r.position.x >= 0.0 and r.position.y >= 0.0
			and r.end.x <= 1024.0 and r.end.y <= 1024.0,
			"region %s inside atlas" % region_name)
	var img := Image.load_from_file(
		ProjectSettings.globalize_path(ArenaNeon.SIGNAGE_ATLAS))
	assert_not_null(img, "atlas loads as image")
	if img != null:
		var yellow := 0
		for y in range(0, img.get_height(), 4):
			for x in range(0, img.get_width(), 4):
				var c := img.get_pixel(x, y)
				if c.a > 0.5 and c.r > 0.72 and c.g > 0.58 and c.b < 0.32:
					yellow += 1
		assert_eq(yellow, 0, "no yellow anywhere in signage (house rule)")

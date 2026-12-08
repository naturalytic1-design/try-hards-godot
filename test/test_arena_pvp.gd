## ArenaPvP layout tests — spawns, sightlines, walkability.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
extends GutTest

const EYE_HEIGHT := 1.7 # standing eye height — sightlines are checked here
const LONG_SIGHTLINE := 25.0 # any open line longer than this fails

var _arena: ArenaPvP
var _space: PhysicsDirectSpaceState3D

func before_each() -> void:
	_arena = ArenaPvP.new()
	add_child_autofree(_arena)
	_arena.build()
	# Let the physics server register the new static bodies before any
	# raycast or move_and_slide query.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_space = get_tree().root.world_3d.direct_space_state

func after_each() -> void:
	_arena = null
	_space = null

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	return _space.intersect_ray(query)

func _point_rect_distance(p: Vector2, rect: Rect2) -> float:
	# 2D distance from a point to a rect (0 when inside).
	var cx: float = clampf(p.x, rect.position.x, rect.position.x + rect.size.x)
	var cy: float = clampf(p.y, rect.position.y, rect.position.y + rect.size.y)
	return Vector2(p.x - cx, p.y - cy).length()

func _make_movement() -> PlayerMovement:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	add_child_autofree(m)
	return m

func _step_movement(m: PlayerMovement, frames: int) -> void:
	for i in range(frames):
		m._physics_process(1.0 / 60.0)

# --- Spawns ---
func test_eight_spawns_exist() -> void:
	var spawns := ArenaPvP.get_spawn_points()
	assert_eq(spawns.size(), 8, "the PvP arena has exactly 8 spawns")

func test_spawns_are_spread_out() -> void:
	var spawns := ArenaPvP.get_spawn_points()
	for i in range(spawns.size()):
		for j in range(i + 1, spawns.size()):
			var d: float = Vector2(spawns[i].x - spawns[j].x, spawns[i].z - spawns[j].z).length()
			assert_gt(d, 10.0, "spawns %d and %d are %.1f m apart (min 10)" % [i, j, d])

func test_spawns_inside_bounds_and_on_ground() -> void:
	for s in ArenaPvP.get_spawn_points():
		assert_true(absf(s.x) <= ArenaPvP.BOUNDS_HALF, "spawn %s inside bounds (x)" % s)
		assert_true(absf(s.z) <= ArenaPvP.BOUNDS_HALF, "spawn %s inside bounds (z)" % s)
		var hit := _ray(s + Vector3.UP * 2.0, s + Vector3.DOWN * 1.0)
		assert_false(hit.is_empty(), "spawn %s has ground under it" % s)
		if not hit.is_empty():
			assert_almost_eq((hit["position"] as Vector3).y, 0.0, 0.05, "spawn %s sits on the ground (y=0)" % s)

func test_no_spawn_inside_cover() -> void:
	var footprints := _arena.get_footprints()
	for s in ArenaPvP.get_spawn_points():
		for fp in footprints:
			var d: float = _point_rect_distance(Vector2(s.x, s.z), fp["rect"])
			assert_gt(d, 1.5, "spawn %s is %.1f m from cover %s (min 1.5)" % [s, d, fp["rect"]])

func test_spawn_facings_point_into_arena() -> void:
	var spawns := ArenaPvP.get_spawn_points()
	var yaws := ArenaPvP.get_spawn_yaws()
	assert_eq(yaws.size(), 8, "one yaw per spawn")
	for i in range(spawns.size()):
		var forward := Vector3(-sin(yaws[i]), 0.0, -cos(yaws[i]))
		var to_center: Vector3 = (Vector3.ZERO - spawns[i])
		to_center.y = 0.0
		to_center = to_center.normalized()
		assert_gt(forward.dot(to_center), 0.3, "spawn %d faces into the arena" % i)
		# And never straight at another spawn (no spawn in the forward
		# cone within 30 m — nobody spawns into someone else's sights).
		for j in range(spawns.size()):
			if i == j:
				continue
			var to_other: Vector3 = spawns[j] - spawns[i]
			var dist: float = Vector2(to_other.x, to_other.z).length()
			if dist > 30.0:
				continue
			to_other.y = 0.0
			to_other = to_other.normalized()
			assert_lt(forward.dot(to_other), 0.94, "spawn %d does not stare straight at spawn %d" % [i, j])

# --- Sightlines: no long open line between any two spawns ---
func test_no_long_open_sightline_between_spawns() -> void:
	var spawns := ArenaPvP.get_spawn_points()
	for i in range(spawns.size()):
		for j in range(i + 1, spawns.size()):
			var a: Vector3 = spawns[i] + Vector3.UP * EYE_HEIGHT
			var b: Vector3 = spawns[j] + Vector3.UP * EYE_HEIGHT
			var dist: float = a.distance_to(b)
			if dist <= LONG_SIGHTLINE:
				continue
			var hit := _ray(a, b)
			assert_false(hit.is_empty(), "spawn %d -> %d (%.0f m) must be blocked, but the ray is open" % [i, j, dist])

func test_perimeter_lanes_are_broken() -> void:
	# Eye-height rays down each wall-hugging lane, end to end.
	var lanes: Array = [
		[Vector3(-27.0, EYE_HEIGHT, -27.0), Vector3(27.0, EYE_HEIGHT, -27.0)], # north
		[Vector3(-27.0, EYE_HEIGHT, 27.0), Vector3(27.0, EYE_HEIGHT, 27.0)], # south
		[Vector3(-27.0, EYE_HEIGHT, -27.0), Vector3(-27.0, EYE_HEIGHT, 27.0)], # west
		[Vector3(27.0, EYE_HEIGHT, -27.0), Vector3(27.0, EYE_HEIGHT, 27.0)], # east
	]
	for lane in lanes:
		var hit := _ray(lane[0], lane[1])
		assert_false(hit.is_empty(), "perimeter lane %s -> %s must be broken by cover" % [lane[0], lane[1]])

# --- Walkability: the ground is solid everywhere it should be ---
func _rect_contains_inclusive(rect: Rect2, p: Vector2) -> bool:
	# Rect2.has_point excludes the far edges, but a ray exactly on the
	# platform edge still hits the platform top — so the test uses an
	# inclusive check.
	return p.x >= rect.position.x and p.x <= rect.end.x and p.y >= rect.position.y and p.y <= rect.end.y

func test_ground_grid_has_no_holes() -> void:
	# Every 4 m sample asserts its EXACT expected height: 0.0 on open
	# ground, 1.2 over a bunker, 2.4 over the platform, 2.9 over a
	# parapet segment, 3.6 over a fort block. Samples inside solid cover
	# or on a ramp slope are skipped (the ramp is proven by the climb
	# test, not by a vertical ray). The most specific (smallest-area)
	# footprint wins where footprints overlap (parapet/block sit on the
	# platform) — so no sample is ever "expected 0.0" while standing on
	# the fort, and no range is widened to hide a hole.
	var footprints := _arena.get_footprints()
	var checked := 0
	for gx in range(-28, 29, 4):
		for gz in range(-28, 29, 4):
			var p := Vector2(gx, gz)
			var best: Dictionary = {}
			var best_area := INF
			for fp in footprints:
				if _rect_contains_inclusive(fp["rect"], p):
					var area: float = (fp["rect"] as Rect2).get_area()
					if area < best_area:
						best_area = area
						best = fp
			if best.is_empty():
				# Open ground: must read exactly 0.0.
				var hit0 := _ray(Vector3(gx, 6.0, gz), Vector3(gx, -1.0, gz))
				assert_false(hit0.is_empty(), "grid (%d,%d) has no floor under it" % [gx, gz])
				if not hit0.is_empty():
					assert_almost_eq((hit0["position"] as Vector3).y, 0.0, 0.05,
						"grid (%d,%d) floor height is %.2f, expected 0.00" % [gx, gz, (hit0["position"] as Vector3).y])
					checked += 1
				continue
			match best["kind"]:
				"solid", "ramp":
					continue # inside cover / on a ramp slope: not a floor sample
				"platform", "parapet", "block", "bunker":
					var expected: float = best["top_y"]
					var hit := _ray(Vector3(gx, 6.0, gz), Vector3(gx, -1.0, gz))
					assert_false(hit.is_empty(), "grid (%d,%d) over %s has nothing under it" % [gx, gz, best["kind"]])
					if not hit.is_empty():
						assert_almost_eq((hit["position"] as Vector3).y, expected, 0.05,
							"grid (%d,%d) over %s reads %.2f, expected %.2f" % [gx, gz, best["kind"], (hit["position"] as Vector3).y, expected])
						checked += 1
				_:
					assert_true(false, "unknown footprint kind %s" % best["kind"])
	assert_gt(checked, 150, "grid test actually sampled the floor")

# --- Walking: a real player body crosses the map and climbs the ramp ---
# D-04: the west interior lane x = -10.5 is clear end to end by
# design (BarrierN/BarrelN were moved off it onto the fort's shadow).
# The test first proves the lane is clear from the footprint table, so
# a future prop move fails here with a clear message instead of a
# mysterious walk stall — then a real player body walks it.
func _lane_is_clear(x: float) -> bool:
	# A straight N-S lane at world-x is clear iff no footprint's x band
	# (expanded by the capsule radius + margin) contains x — the lane
	# runs the whole map, so any footprint in its x band blocks it.
	# Ramp footprints are skipped: they are walkable slopes, not walls.
	var clearance := 0.45 # capsule radius 0.4 + 0.05 margin
	for fp in _arena.get_footprints():
		if fp["kind"] == "ramp":
			continue
		var rect: Rect2 = fp["rect"]
		if x >= rect.position.x - clearance and x <= rect.end.x + clearance:
			return false
	return true

func test_player_walks_end_to_end() -> void:
	assert_true(_lane_is_clear(-10.5), "west interior lane x=-10.5 is clear end to end per the footprint table")
	var m := _make_movement()
	m.global_position = Vector3(-10.5, 0.0, 28.0)
	m.rotation = Vector3(0.0, 0.0, 0.0) # facing north (-Z)
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 600) # 10 s at up to 5.5 m/s
	assert_lt(m.global_position.z, -20.0, "player walked the full map north, z=%.1f" % m.global_position.z)
	assert_almost_eq(m.global_position.x, -10.5, 3.0, "player stayed in its lane, x=%.1f" % m.global_position.x)
	assert_almost_eq(m.global_position.y, 0.0, 0.1, "player stayed on the ground, y=%.2f" % m.global_position.y)

func test_player_climbs_ramp_onto_platform() -> void:
	var m := _make_movement()
	m.global_position = Vector3(0.0, 0.0, 24.0)
	m.rotation = Vector3(0.0, 0.0, 0.0) # facing north, up the south ramp
	m.move_input = Vector2(0.0, 1.0)
	var max_y := 0.0
	for i in range(600):
		m._physics_process(1.0 / 60.0)
		max_y = maxf(max_y, m.global_position.y)
	assert_gt(max_y, 2.0, "player climbed the ramp to the platform top (max y=%.2f)" % max_y)
	assert_lt(m.global_position.z, -15.0, "player crossed the platform and came down the north ramp, z=%.1f" % m.global_position.z)

# --- Structure + performance guardrails ---
func test_arena_has_sun_and_navmesh() -> void:
	assert_not_null(_arena.find_child("Sun", true, false), "arena has a sun")
	assert_not_null(_arena.find_child("NavRegion", true, false), "arena has a nav region")

func test_arena_node_count_stays_mobile_sane() -> void:
	var meshes: Array[Node] = _arena.find_children("*", "MeshInstance3D", true, false)
	assert_lt(meshes.size(), 120, "arena has %d meshes (budget 120 draw calls)" % meshes.size())

## ArenaNeon layout tests — spawns, cover, walkability, map visual.
## The neon map is a 46 x 22 m open slab (not the old 72 x 72 m town):
## - Cover is 2 m tall, so eye-height sightlines across the arena are
##   OPEN by design — the old "no long open sightline" rule is not
##   ported. What IS tested: a ray at eye height across a block is
##   blocked (cover does break sightlines where it stands).
## - Opposite spawns are 22-25 m apart and all face the centre, so
##   they DO face each other — the old "no spawn in the forward cone"
##   rule cannot hold in a 22 m-wide arena (it only worked before
##   because the 72 m arena put opposite spawns >30 m apart and exempt).
##   The facing test therefore checks into-the-arena only; spawn
##   protection (3 s respawn shield) is what covers the line-up.
## - Cover blocks are ORIENTED boxes: 4 of the 14 big blocks are
##   rotated ~43-46 deg, so clearance tests use the true rotated
##   rectangles from the footprint table, not their AABBs.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
extends GutTest

const EYE_HEIGHT := 1.7 # standing eye height — sightlines are checked here
const SLAB_HALF_X := 23.01
const SLAB_HALF_Z := 11.08

var _arena: ArenaNeon
var _space: PhysicsDirectSpaceState3D

func before_each() -> void:
	_arena = ArenaNeon.new()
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

# 2D distance from a point to a ROTATED rect: the footprint dict
# carries "rect" (the AABB, centre = rect.get_center()), "half"
# (true half-extents) and "rot_deg" (rotation about Y). The point is
# transformed into the box's local frame and measured against the
# true half-extents — an AABB distance would be wrong for the four
# blocks rotated ~43-46 deg.
func _point_rot_rect_distance(p: Vector2, fp: Dictionary) -> float:
	var rect: Rect2 = fp["rect"]
	var half: Vector2 = fp["half"]
	var r := deg_to_rad(float(fp["rot_deg"]))
	var dx: float = p.x - rect.get_center().x
	var dz: float = p.y - rect.get_center().y
	# Inverse of Godot's Y-rotation: local x = dx*cos - dz*sin,
	# local z = dx*sin + dz*cos.
	var lx: float = dx * cos(r) - dz * sin(r)
	var lz: float = dx * sin(r) + dz * cos(r)
	var ex: float = maxf(absf(lx) - half.x, 0.0)
	var ez: float = maxf(absf(lz) - half.y, 0.0)
	return Vector2(ex, ez).length()

func _point_inside_rot_rect(p: Vector2, fp: Dictionary) -> bool:
	return _point_rot_rect_distance(p, fp) <= 0.0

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

# --- Spawns ---
func test_eight_spawns_exist() -> void:
	var spawns := ArenaNeon.get_spawn_points()
	assert_eq(spawns.size(), 8, "the neon arena has exactly 8 spawns")

func test_spawns_are_spread_out() -> void:
	var spawns := ArenaNeon.get_spawn_points()
	for i in range(spawns.size()):
		for j in range(i + 1, spawns.size()):
			var d: float = Vector2(spawns[i].x - spawns[j].x, spawns[i].z - spawns[j].z).length()
			assert_gt(d, 10.0, "spawns %d and %d are %.1f m apart (min 10)" % [i, j, d])

func test_spawns_inside_bounds_and_on_ground() -> void:
	for s in ArenaNeon.get_spawn_points():
		assert_true(absf(s.x) <= SLAB_HALF_X, "spawn %s inside bounds (x)" % s)
		assert_true(absf(s.z) <= SLAB_HALF_Z, "spawn %s inside bounds (z)" % s)
		var hit := _ray(s + Vector3.UP * 2.0, s + Vector3.DOWN * 1.0)
		assert_false(hit.is_empty(), "spawn %s has ground under it" % s)
		if not hit.is_empty():
			assert_almost_eq((hit["position"] as Vector3).y, 0.0, 0.05, "spawn %s sits on the ground (y=0)" % s)

func test_no_spawn_inside_cover() -> void:
	var footprints := _arena.get_footprints()
	for s in ArenaNeon.get_spawn_points():
		for fp in footprints:
			var d: float = _point_rot_rect_distance(Vector2(s.x, s.z), fp)
			assert_gt(d, 1.5, "spawn %s is %.1f m from cover (min 1.5)" % [s, d])

func test_spawn_facings_point_into_arena() -> void:
	var spawns := ArenaNeon.get_spawn_points()
	var yaws := ArenaNeon.get_spawn_yaws()
	assert_eq(yaws.size(), 8, "one yaw per spawn")
	for i in range(spawns.size()):
		var forward := Vector3(-sin(yaws[i]), 0.0, -cos(yaws[i]))
		var to_center: Vector3 = (Vector3.ZERO - spawns[i])
		to_center.y = 0.0
		to_center = to_center.normalized()
		assert_gt(forward.dot(to_center), 0.3, "spawn %d faces into the arena" % i)

# --- Map visual: the GLB actually loaded, at the measured cost ---
func test_map_visual_loads_with_measured_triangles() -> void:
	var visual: Node = _arena.find_child("MapVisual", true, false)
	assert_not_null(visual, "the neon GLB visual is in the arena")
	# Count the GLB subtree only: Step 1 added ladder rails/rungs
	# as arena meshes (8 boxes, 96 tris) outside MapVisual.
	var meshes: Array[Node] = visual.find_children("*", "MeshInstance3D", true, false)
	assert_eq(meshes.size(), 50, "the GLB has 50 meshes, got %d" % meshes.size())
	var tris := 0
	for node in meshes:
		var mi := node as MeshInstance3D
		var mesh: Mesh = mi.mesh
		if mesh != null:
			tris += int(mesh.get_faces().size() / 3.0)
	assert_eq(tris, 22322, "the GLB has 22,322 tris, got %d" % tris)
	assert_lt(tris, 250000, "map tris %d inside the 250k on-screen budget" % tris)

# --- Regression: 2026-12-11 exported-APK map load ---
# The shipped APK contains NO raw .glb (only the imported .scn +
# .glb.import remap), so GLTFDocument.append_from_file() alone fails
# on device while passing every source-tree test. load_map_visual()
# must take the ResourceLoader/PackedScene path when the import
# remap exists and the raw-GLB path when it does not — either way it
# returns the full 50-mesh visual, never null in a healthy tree.
func test_load_map_visual_export_safe_path() -> void:
	var scene := ArenaNeon.load_map_visual()
	assert_not_null(scene, "load_map_visual returns a scene (PackedScene in export, raw GLB in source tree)")
	if scene != null:
		var meshes: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
		assert_eq(meshes.size(), 50, "loaded map visual has 50 meshes, got %d" % meshes.size())
		scene.free()
	# Whichever environment this runs in, at least one load path's
	# precondition must hold — if neither does, the map is missing.
	assert_true(
		ResourceLoader.exists(ArenaNeon.MAP_PATH, "PackedScene")
			or FileAccess.file_exists(ArenaNeon.MAP_PATH),
		"map reachable via imported PackedScene (export) or raw file (source tree)")

# --- Cover: collision matches the measured blocks, rotated or not ---
func test_block_tops_read_correctly() -> void:
	# Ray straight down at each cover block's centre: it reads the
	# highest top over that point — a ground block reads its 2.0 m
	# top, unless a floating cap hangs over it (the two caps sit
	# directly over ground blocks, so the ray there reads the cap top
	# 4.12 / 4.40 m instead). A ray that misses a block reads the floor.
	var footprints := _arena.get_footprints()
	var solid := 0
	var overhead := 0
	for fp in footprints:
		var c: Vector2 = (fp["rect"] as Rect2).get_center()
		# Highest top among all footprints containing this centre.
		var top_y := -1.0
		for other in footprints:
			if _point_inside_rot_rect(c, other):
				top_y = maxf(top_y, float(other["top_y"]))
		var hit := _ray(Vector3(c.x, 6.0, c.y), Vector3(c.x, -1.0, c.y))
		assert_false(hit.is_empty(), "cover at %s has something under the ray" % c)
		if not hit.is_empty():
			assert_almost_eq((hit["position"] as Vector3).y, top_y, 0.05,
				"cover at %s reads %.2f, expected top %.2f" % [c, (hit["position"] as Vector3).y, top_y])
		if fp["kind"] == "solid":
			solid += 1
		elif fp["kind"] == "overhead":
			overhead += 1
	assert_eq(solid, 22, "22 ground-level cover blocks, got %d" % solid)
	assert_eq(overhead, 2, "2 floating caps, got %d" % overhead)

func test_cover_blocks_eye_height_sightlines() -> void:
	# A ray at eye height straight across a ground block is blocked.
	# (The arena is open by design — long diagonal sightlines stay
	# open — but cover must break a line where it stands.)
	var hit := _ray(Vector3(-21.0, EYE_HEIGHT, -2.46), Vector3(21.0, EYE_HEIGHT, -2.46))
	assert_false(hit.is_empty(), "eye-height ray across the east/west blocks must be blocked")
	var hit2 := _ray(Vector3(-21.0, EYE_HEIGHT, 2.69), Vector3(21.0, EYE_HEIGHT, 2.69))
	assert_false(hit2.is_empty(), "eye-height ray across the north row must be blocked")

func test_perimeter_walls_contain_the_arena() -> void:
	# Eye-height rays toward each slab edge hit the invisible
	# perimeter wall at the slab edge — nobody walks off. The rays
	# run down lanes the footprint table proves clear, because cover
	# blocks stand between the centre and the walls: z = -10.5 for
	# the east/west walls, x = 12 for the north/south walls.
	var hit_e := _ray(Vector3(0.0, EYE_HEIGHT, -10.5), Vector3(30.0, EYE_HEIGHT, -10.5))
	assert_false(hit_e.is_empty(), "east wall exists")
	if not hit_e.is_empty():
		assert_almost_eq((hit_e["position"] as Vector3).x, SLAB_HALF_X, 0.1, "east wall inner face at x=23.01")
	var hit_w := _ray(Vector3(0.0, EYE_HEIGHT, -10.5), Vector3(-30.0, EYE_HEIGHT, -10.5))
	assert_false(hit_w.is_empty(), "west wall exists")
	if not hit_w.is_empty():
		assert_almost_eq((hit_w["position"] as Vector3).x, -SLAB_HALF_X, 0.1, "west wall inner face at x=-23.01")
	var hit_n := _ray(Vector3(12.0, EYE_HEIGHT, 0.0), Vector3(12.0, EYE_HEIGHT, -30.0))
	assert_false(hit_n.is_empty(), "north wall exists")
	if not hit_n.is_empty():
		assert_almost_eq((hit_n["position"] as Vector3).z, -SLAB_HALF_Z, 0.1, "north wall inner face at z=-11.08")
	var hit_s := _ray(Vector3(12.0, EYE_HEIGHT, 0.0), Vector3(12.0, EYE_HEIGHT, 30.0))
	assert_false(hit_s.is_empty(), "south wall exists")
	if not hit_s.is_empty():
		assert_almost_eq((hit_s["position"] as Vector3).z, SLAB_HALF_Z, 0.1, "south wall inner face at z=11.08")

# --- Walkability: the ground is solid everywhere it should be ---
func test_ground_grid_has_no_holes() -> void:
	# Every 2 m sample over the slab reads exactly 0.0 on open ground
	# or a cap top where a floating cap hangs over it. Samples inside
	# solid cover are skipped (they stand on a block, not the floor).
	var footprints := _arena.get_footprints()
	var checked := 0
	for gx in range(-22, 23, 2):
		for gz in range(-10, 11, 2):
			var p := Vector2(gx, gz)
			var inside_solid := false
			var overhead_top := -1.0
			for fp in footprints:
				if not _point_inside_rot_rect(p, fp):
					continue
				if fp["kind"] == "solid":
					inside_solid = true
					break
				if fp["kind"] == "overhead":
					overhead_top = float(fp["top_y"])
			if inside_solid:
				continue
			var hit := _ray(Vector3(gx, 6.0, gz), Vector3(gx, -1.0, gz))
			assert_false(hit.is_empty(), "grid (%d,%d) has no floor under it" % [gx, gz])
			if not hit.is_empty():
				var expected := 0.0 if overhead_top < 0.0 else overhead_top
				assert_almost_eq((hit["position"] as Vector3).y, expected, 0.05,
					"grid (%d,%d) reads %.2f, expected %.2f" % [gx, gz, (hit["position"] as Vector3).y, expected])
				checked += 1
	assert_gt(checked, 100, "grid test actually sampled the floor")

# --- Walking: a real player body crosses the map ---
func test_player_walks_end_to_end() -> void:
	# The N-S lane at x = 12 is clear end to end by the footprint
	# table (nearest cover edge 1.23 m away) — prove it from the
	# table first, then walk it with a real body.
	var clearance := 0.45 # capsule radius 0.4 + 0.05 margin
	for fp in _arena.get_footprints():
		var rect: Rect2 = fp["rect"]
		assert_false(12.0 >= rect.position.x - clearance and 12.0 <= rect.end.x + clearance,
			"lane x=12 is clear of cover %s" % rect)
	var m := _make_movement()
	m.global_position = Vector3(12.0, 0.0, 10.0)
	m.rotation = Vector3(0.0, 0.0, 0.0) # facing north (-Z)
	m.move_input = Vector2(0.0, 1.0)
	for i in range(600): # 10 s at up to 5.5 m/s
		m._physics_process(1.0 / 60.0)
	assert_lt(m.global_position.z, -8.0, "player walked the full map north, z=%.1f" % m.global_position.z)
	assert_almost_eq(m.global_position.x, 12.0, 3.0, "player stayed in its lane, x=%.1f" % m.global_position.x)
	assert_almost_eq(m.global_position.y, 0.0, 0.1, "player stayed on the ground, y=%.2f" % m.global_position.y)

# --- Structure + performance guardrails ---
func test_arena_has_sun_and_navmesh() -> void:
	assert_not_null(_arena.find_child("Sun", true, false), "arena has a sun")
	assert_not_null(_arena.find_child("NavRegion", true, false), "arena has a nav region")

func test_arena_node_count_stays_mobile_sane() -> void:
	var meshes: Array[Node] = _arena.find_children("*", "MeshInstance3D", true, false)
	assert_lt(meshes.size(), 120, "arena has %d meshes (budget 120 draw calls)" % meshes.size())

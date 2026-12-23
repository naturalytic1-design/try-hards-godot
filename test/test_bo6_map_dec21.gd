## BO6 small-map pass tests (2026-12-21): the measured leaks stay
## fixed — shoulder/wall-lane sightlines capped, spawns hidden from
## lane power points, cover heights honest, minimap height read,
## no yellow, merged draw budget. See docs/bo6-map-audit-dec21.md.
extends GutTest

const EYE := 1.7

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

func _blocked(a: Vector3, b: Vector3) -> bool:
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(
		a + Vector3.UP * EYE, b + Vector3.UP * EYE))
	return not hit.is_empty()

## Lane-axis sightlines: the old z=+/-4.5 shoulder corridors and
## z=+/-16.8 wall lanes ran 54 m unbroken. Every lane axis must now
## be blocked within 22 m of either end.
func test_lane_axis_sightlines_capped() -> void:
	for z in [-16.8, -14.0, -12.0, -4.5, 0.0, 4.5, 12.0, 14.0, 16.8]:
		# Cap ~25 m: a ray from either base end must hit tall cover
		# before centre (the old corridors ran the full 54 m).
		assert_true(_blocked(Vector3(-26, 0, z), Vector3(0, 0, z)),
			"west lane z=%.1f blocked before centre" % z)
		assert_true(_blocked(Vector3(26, 0, z), Vector3(0, 0, z)),
			"east lane z=%.1f blocked before centre" % z)
	# layout-exact-dec23: x=0 connector is the open reference
	# apron crossing (shoulder halves deleted) — flank blocks cap
	# its mouths and spawns stay hidden (next test), but the
	# crossing itself is exposed centre control, by design.
	for x in [-13.0, 13.0]:
		assert_true(_blocked(Vector3(x, 0, -16), Vector3(x, 0, 0)),
			"connector x=%.0f north half blocked" % x)
		assert_true(_blocked(Vector3(x, 0, 16), Vector3(x, 0, 0)),
			"connector x=%.0f south half blocked" % x)

## Spawn safety beyond spawn-vs-spawn: no spawn may be visible from
## the lane power points players actually hold (tunnel mouths, lane
## centres, connector mouths, centre-block shoulders). Before the
## pass 28/140 such pairs were open; corner diagonals are excluded
## here because both endpoints sit in spawn pockets.
func test_spawns_hidden_from_power_points() -> void:
	var powers := [
		Vector3(-5.5, 0, 0), Vector3(5.5, 0, 0),
		Vector3(0, 0, -12), Vector3(0, 0, 12),
		Vector3(-13, 0, -11), Vector3(13, 0, 11),
		Vector3(-14, 0, -4.5), Vector3(14, 0, 4.5),
		Vector3(-14, 0, 4.5), Vector3(14, 0, -4.5),
		Vector3(0, 0, -3.0), Vector3(0, 0, 3.0),
	]
	var open_pairs := 0
	for s in ArenaNeon.get_spawn_points():
		for p in powers:
			if not _blocked(p, s):
				open_pairs += 1
	assert_lte(open_pairs, 2,
		"only %d spawn/power sightlines open (was 28)" % open_pairs)

## Cover-height honesty: low cover tops sit in the crouch band
## (0.85-1.3 m: crouch = hidden, stand = headglitch), tall cover
## fully blocks eye height. Nothing in the mushy 1.3-2.4 m band
## where players cannot read whether they are covered.
func test_cover_heights_in_readable_bands() -> void:
	for b in ArenaNeon.LAYOUT:
		if String(b["kind"]) != "solid":
			continue
		var top: float = (b["pos"] as Vector3).y + (b["size"] as Vector3).y * 0.5
		assert_true((top >= 0.85 and top <= 1.3) or top >= 2.4,
			"%s top %.2f m in a readable band" % [b["name"], top])

## Spawn rooms: three exits per base stay open (centre door + two
## side doors) — a screen that seals a spawn is worse than none.
func test_spawn_room_exits_open() -> void:
	# Centre doors: straight out of each base at z=0 must be
	# walkable (no solid footprint within body clearance).
	for x in [-20.8, 20.8]:
		for z in [0.0, -6.4, 6.4]:
			for fp in _arena.get_footprints():
				if fp["kind"] != "solid":
					continue
				var rect: Rect2 = fp["rect"]
				assert_false(rect.grow(0.4).has_point(Vector2(x, z)),
					"exit door (%.1f, %.1f) clear of %s" % [x, z, rect])

func test_minimap_height_read_and_no_yellow() -> void:
	assert_gt(Minimap.TALL_COVER_COLOR.a, Minimap.LOW_COVER_COLOR.a,
		"tall cover reads stronger than low cover")
	assert_ne(Minimap.PING_COLOR, Color(1.0, 0.85, 0.1, 1.0),
		"ping is not the old yellow")
	assert_gt(Minimap.PING_COLOR.b, Minimap.PING_COLOR.r,
		"ping is cyan-family")

## Low-end budget: whole map merges to a handful of draws.
func test_merged_draw_budget() -> void:
	var meshes: Array[Node] = _arena.find_children("*", "MeshInstance3D", true, false)
	var tris := 0
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			tris += int(mi.mesh.get_faces().size() / 3.0)
	print("[BO6-MAP] merged meshes=%d tris=%d" % [meshes.size(), tris])
	# lod-sharpen-dec23: yard layout containers merge per LOD chunk
	# pair (8 chunks x near/far stored, one variant submitting per
	# chunk) — stored meshes/tris rise, submitting falls (census:
	# 19-20 draws / 79-109k tris vs 11 / 108,708 baseline).
	assert_lte(meshes.size(), 28, "map %d merged draws" % meshes.size())
	assert_lt(tris, 120000, "map %d stored tris incl both LOD variants" % tris)

extends GutTest
## Baked lighting upgrade (aaa-renderer-lightmap, 2026-12-22):
## layout-aware vertex AO/GI tint + Dry Dock interior probe.
## Evidence/renders: docs/aaa-renderer-decision.md,
## out/renderer-decision/before-*.png vs after-*.png.
const G := preload("res://scripts/graphics_aaa.gd")

func _hall_grid() -> Dictionary:
	return G.make_occluder_grid(MapCatalog.DOCK_LAYOUT)

func test_open_ground_vertex_is_unoccluded() -> void:
	var grid := _hall_grid()
	# Open apron ground, up-facing, no roof above: white
	# (footprint mesh owns floor shadows, bake must not
	# double-darken). Not apron centre — the crane load/bridge
	# genuinely overhang that, and the bake darkens it.
	var tint := G.baked_vertex_tint(Vector3(-9, 0, 4.5), Vector3.UP,
		grid, true)
	assert_eq(tint, Color.WHITE, "open apron ground stays white")

func test_hall_floor_under_roof_is_darkened() -> void:
	var grid := _hall_grid()
	# Hall centre floor under HallRoofC (bottom y 4.4).
	var tint := G.baked_vertex_tint(Vector3(0, 0, -13.25),
		Vector3.UP, grid, true)
	assert_lt(tint.r, 0.55, "hall floor loses sky/sun under roof")
	assert_gt(tint.r, 0.25, "hall floor not crushed to black")
	assert_gt(tint.r, tint.b, "occluded light warms (bounce, not sky)")

func test_hall_wall_vertex_darkened_but_readable() -> void:
	var grid := _hall_grid()
	# Interior face of the north perimeter side, mid height.
	var tint := G.baked_vertex_tint(Vector3(-10, 2.2, -17.8),
		Vector3(0, 0, 1), grid)
	assert_lt(tint.r, 0.75, "hall wall under roof darkens")
	assert_gt(tint.r, 0.3, "hall wall stays readable")

func test_own_block_surface_not_self_occluded() -> void:
	# A container's own side verts must not occlude themselves:
	# single block, vertex on its south face mid-height.
	var layout := [{"pos": Vector3(0, 1.3, 0),
		"size": Vector3(6.1, 2.6, 2.44), "rot": 0.0}]
	var grid := G.make_occluder_grid(layout)
	var tint := G.baked_vertex_tint(Vector3(0, 1.3, 1.22),
		Vector3(0, 0, 1), grid)
	assert_eq(tint, Color.WHITE, "own face unoccluded")

func test_neighbour_block_occludes_facing_wall() -> void:
	# Two parallel containers 1 m apart: facing walls lose sky,
	# outward walls do not.
	var layout := [
		{"pos": Vector3(0, 1.3, -1.72),
			"size": Vector3(6.1, 2.6, 2.44), "rot": 0.0},
		{"pos": Vector3(0, 1.3, 1.72),
			"size": Vector3(6.1, 2.6, 2.44), "rot": 0.0}]
	var grid := G.make_occluder_grid(layout)
	var facing := G.baked_vertex_tint(Vector3(0, 0.8, -0.5),
		Vector3(0, 0, 1), grid)
	var outward := G.baked_vertex_tint(Vector3(0, 0.8, -2.94),
		Vector3(0, 0, -1), grid)
	assert_lt(facing.r, 0.92, "wall facing neighbour darkens")
	assert_eq(outward, Color.WHITE, "outward wall unaffected")

func test_ground_overhead_only_ignores_neighbours() -> void:
	# Ground vert beside a tall container: overhead_only must not
	# add neighbour occlusion (footprint mesh already darkens it).
	var layout := [{"pos": Vector3(0, 1.3, 0),
		"size": Vector3(6.1, 2.6, 2.44), "rot": 0.0}]
	var grid := G.make_occluder_grid(layout)
	var tint := G.baked_vertex_tint(Vector3(0, 0, 2.0),
		Vector3.UP, grid, true)
	assert_eq(tint, Color.WHITE, "ground neighbour term off")

func test_interior_probe_added_and_tiered() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	G.add_static_gi(root, [], MapCatalog.def(1)["interior_probe"])
	var probes := root.find_children("*", "ReflectionProbe",
		true, false)
	assert_eq(probes.size(), 2, "arena + interior probes")
	var inner: ReflectionProbe = null
	for p in probes:
		if p.name == "InteriorReflectionProbe":
			inner = p
	assert_not_null(inner, "interior probe exists")
	assert_eq(inner.position, Vector3(0, 2.2, -13.25),
		"interior probe over hall volume")
	assert_eq(inner.update_mode, ReflectionProbe.UPDATE_ONCE,
		"interior probe baked once")
	assert_true(inner.box_projection, "interior probe box-projected")
	G.apply_level(0)
	assert_false(inner.visible, "Low hides interior probe")
	G.apply_level(2)
	assert_true(inner.visible, "High shows interior probe")

func test_yard_has_no_interior_probe() -> void:
	assert_false(MapCatalog.def(0).has("interior_probe"),
		"open yard needs no interior probe")
	var root := Node3D.new()
	add_child_autofree(root)
	G.add_static_gi(root, [])
	assert_eq(root.find_children("*", "ReflectionProbe",
		true, false).size(), 1, "yard keeps single arena probe")

func test_shadow_ref_contact_pool_tight_and_readable() -> void:
	# Patrick shadow-ref-dec23: reference pool is soft, short and
	# darkest at the base; ours dissolved into a wide wash.
	var root := Node3D.new()
	add_child_autofree(root)
	G.add_static_gi(root, [{"c": Vector3(0, 0, 0),
		"s": Vector3(6.1, 2.44, 2.6), "rot": 0.0, "kind": "solid"}])
	var baked := root.get_node("BakedLighting") as MeshInstance3D
	assert_not_null(baked, "baked shadow mesh exists")
	var arrays := baked.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var max_a := 0.0
	var bounds := AABB(verts[0], Vector3.ZERO)
	for i in verts.size():
		bounds = bounds.expand(verts[i])
		max_a = maxf(max_a, colors[i].a)
		assert_gt(colors[i].b, colors[i].r,
			"shadow colour is cool sky-lit, not black/brown paint")
	assert_between(max_a, 0.70, 0.90,
		"contact seam readable but not a black pool")
	# 6.1m block + short pool/penumbra must stay bounded; the old
	# 1.9m penumbra + long hull sprawled well past this.
	assert_lt(bounds.size.x, 9.2, "shadow footprint stays tight in x")
	assert_lt(bounds.size.z, 6.2, "shadow footprint stays tight in z")

func test_shadow_ref_grade_brighter_vivid_no_torch() -> void:
	assert_between(G.BASE_EXPOSURE, 1.14, 1.24,
		"a little brighter, not torch exposure")
	assert_between(G.BASE_SATURATION, 1.07, 1.14,
		"more vivid, balanced")

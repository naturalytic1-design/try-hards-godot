## Visual depth pass (Patrick 2026-12-22): AO contact depth,
## layered skyline backdrop, ground depth — inside the existing
## tri/draw budget (map1 <115k tris, <=14 draws; baseline at
## d9388ae measured 114,546 tris / 14 surfaces).
extends GutTest

func test_contact_quad_soft_edge_and_paint_draw() -> void:
	var mesh := ArenaNeon._contact_quad_mesh()
	var colors: PackedColorArray = \
		mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var alphas := {}
	for c in colors:
		alphas["%.2f" % c.a] = true
	assert_true(alphas.has("0.00"), "contact rim fully transparent")
	assert_true(alphas.has("0.88"), "contact inner rect dark")
	assert_true(alphas.has("1.00"), "contact centre darkest")
	assert_eq(mesh.get_faces().size() / 3, 12, "contact quad is 12 tris")
	var mat := ArenaNeon._shadow_mat()
	assert_eq(String(mat.get_meta("tint_bake_group")), "paint",
		"contact shadows fold into the paint draw, no own draw")

func test_container_vertex_ao_grounds_base() -> void:
	var parts := ArenaNeon.container_model_parts(false)
	assert_false(parts.is_empty(), "far container parts load")
	var darkest_low := 1.0
	var brightest_mid := 0.0
	for part in parts:
		var arrays: Array = part["mesh"].surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		assert_false(colors.is_empty(), "AO vertex colours baked")
		for i in verts.size():
			var lum := (colors[i].r + colors[i].g + colors[i].b) / 3.0
			if verts[i].y < -1.1:
				darkest_low = minf(darkest_low, lum)
			elif verts[i].y > -0.2 and verts[i].y < 0.4:
				brightest_mid = maxf(brightest_mid, lum)
	assert_lt(darkest_low, brightest_mid * 0.75,
		"container base rail is AO-dark vs mid wall")

func test_ground_variation_has_depth_range() -> void:
	var lo := 9.0
	var hi := 0.0
	for x in range(-26, 27, 2):
		for z in range(-16, 17, 2):
			var c := ArenaNeon._ground_variation(Vector2(x, z))
			lo = minf(lo, c.g)
			hi = maxf(hi, c.g)
	assert_gt(hi - lo, 0.18,
		"ground-sky-matte-dec23 smooth apron range %.2f..%.2f, subtle not flat" % [lo, hi])

func test_depth_pass_within_budget() -> void:
	var arena := ArenaNeon.new()
	add_child_autofree(arena)
	arena.build()
	var meshes: Array[Node] = arena.find_children(
		"*", "MeshInstance3D", true, false)
	var tris := 0
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			tris += int(mi.mesh.get_faces().size() / 3.0)
	print("[DEPTH] meshes=%d tris=%d" % [meshes.size(), tris])
	assert_lte(meshes.size(), 28, "map1 draws %d (lod-sharpen-dec23 LOD chunk pairs: 27 stored, 19-20 submitting)" % meshes.size())
	assert_lt(tris, 120000, "map1 stored tris %d incl both LOD variants" % tris)
	# Baked contact seam: darkest alpha is at the seam, gradient
	# still reaches zero (no hard slab edge).
	var baked := arena.find_child("BakedLighting", true, false) \
		as MeshInstance3D
	assert_not_null(baked, "baked lighting exists")
	var colors: PackedColorArray = \
		baked.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var a_max := 0.0
	var a_min := 1.0
	for c in colors:
		a_max = maxf(a_max, c.a)
		a_min = minf(a_min, c.a)
	assert_gt(a_max, 0.55, "contact seam is the darkest ground alpha")
	assert_almost_eq(a_min, 0.0, 0.001, "penumbra still fades to zero")

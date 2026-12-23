## Meshy container model (Patrick supplied 2026-12-22): every
## yard container is the decimated Meshy model (single mesh, own
## PBR, tinted per livery), inside the mobile draw/tri budget.
extends GutTest

func _parts_tris(detailed: bool) -> Dictionary:
	var tris := 0
	var kinds := {}
	for part in ArenaNeon.container_model_parts(detailed):
		var mesh: ArrayMesh = part["mesh"]
		kinds["hardware" if part["hardware"] else "panel"] = true
		for surf in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surf)
			var idx = arrays[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return {"tris": tris, "kinds": kinds}

func test_real_model_loads_panel_and_hardware() -> void:
	var near := _parts_tris(true)
	var far := _parts_tris(false)
	print("[V3-CONT] near ", near, " far ", far)
	assert_true(near["kinds"].has("panel"), "near panel mesh present")
	assert_false(near["kinds"].has("hardware"), "meshy single mesh, hardware in geometry")
	assert_gt(near["tris"], 400, "near model is real geometry")
	assert_lt(near["tris"], 1600, "near container %d tris" % near["tris"])
	assert_lt(far["tris"], near["tris"], "far LOD cheaper")
	assert_lt(far["tris"], 700, "far container %d tris" % far["tris"])
	# visual-atlas-dec22: far hardware deleted (painted door
	# detail in the atlas carries backdrop/crane distance).
	assert_false(far["kinds"].has("hardware"),
		"far LOD is panel-only, no hardware tris")
	var half := _parts_tris_half()
	print("[V3-CONT] half ", half)
	assert_false(half["kinds"].has("hardware"),
		"half variant single mesh cropped, not squashed")
	assert_lt(half["tris"], near["tris"],
		"half variant %d tris cheaper than full" % half["tris"])
	assert_gt(half["tris"], 700,
		"half variant is cropped geometry, not a squash")

func _parts_tris_half() -> Dictionary:
	var tris := 0
	var kinds := {}
	for part in ArenaNeon.container_model_parts(true, true, true):
		var mesh: ArrayMesh = part["mesh"]
		kinds["hardware" if part["hardware"] else "panel"] = true
		for surf in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surf)
			var idx = arrays[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return {"tris": tris, "kinds": kinds}

func test_model_bounds_match_arena_standard() -> void:
	for part in ArenaNeon.container_model_parts(true):
		var aabb: AABB = part["mesh"].get_aabb()
		assert_lte(aabb.size.x, 6.25, "length within collision footprint")
		assert_lte(aabb.size.y, 2.75, "height within collision footprint")
		assert_lte(aabb.size.z, 2.60, "depth within collision footprint")
		assert_almost_eq(aabb.get_center().length(), 0.0, 0.2,
			"origin centred like the procedural mesh")

func test_tints_lifted_and_no_yellow() -> void:
	# vibrancy-dec22: RICH reference-yard palette (Patrick: too
	# dull vs CODM/WZM) -- deep navy blue-dominant, vivid orange
	# keeps real blue in it (never near-zero channel = cartoon),
	# cream warm off-white, weathered teal allowed, no green.
	var blue: Color = ArenaNeon.TINTS[1]
	assert_gt(blue.b, blue.r + 0.12, "deep navy blue-dominant")
	assert_gt(blue.b, 0.30, "deep navy not near-black")
	assert_lt(blue.b, 0.42, "deep navy not cobalt shipping blue")
	var orange: Color = ArenaNeon.TINTS[2]
	assert_gt(orange.r, orange.g + 0.18, "vivid orange livery present")
	assert_gt(orange.b, 0.14, "vivid orange keeps blue (not cartoon)")
	var cream: Color = ArenaNeon.TINTS[3]
	assert_gt(cream.r, 0.65, "cream livery is off-white, not grey")
	assert_gt(cream.b, 0.55, "cream not yellow-tan")
	for t in ArenaNeon.TINTS:
		assert_false(t.g > t.r + 0.08 and t.g > t.b + 0.08,
			"no green-dominant livery (teal ok) %s" % t)
	assert_true(ResourceLoader.exists(
		"res://assets/textures/container_livery_512.jpg"),
		"Container Side livery albedo shipped")
	assert_true(ResourceLoader.exists(
		"res://assets/textures/container_atlas_1k.jpg"),
		"UV panel atlas with side branding shipped")
	assert_true(ResourceLoader.exists(
		"res://assets/textures/ground_wet_diff_1k.jpg"),
		"wet ground albedo shipped")
	for t in ArenaNeon.TINTS:
		assert_false(t.r > 0.75 and t.g > 0.65 and t.b < 0.35,
			"no yellow tint %s" % t)

func test_map_draw_and_tri_budget_holds() -> void:
	var arena := ArenaNeon.new()
	add_child_autofree(arena)
	arena.build()
	var meshes: Array[Node] = arena.find_children("*", "MeshInstance3D", true, false)
	var tris := 0
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			tris += int(mi.mesh.get_faces().size() / 3.0)
	print("[V3-CONT] merged meshes=%d tris=%d" % [meshes.size(), tris])
	assert_lte(meshes.size(), 28, "map %d merged draws (lod-sharpen-dec23 LOD chunk pairs: 27 stored, 19-20 submitting)" % meshes.size())
	# Real-model pivot (Patrick 2026-12-21): 76 model containers
	# at ~1.1k/~0.45k tris merged into 13-14 draws. 108k static
	# tris is well inside a 2019-phone vertex budget; draws and
	# fill rate are the binding constraint, both unchanged.
	assert_lt(tris, 120000, "map %d stored tris incl both LOD variants" % tris)

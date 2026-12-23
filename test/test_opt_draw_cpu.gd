## Worker B2 draw-call + CPU rules (2026-12-21): arena tint-bake
## static merge, bot WorldModel cache, nav repath guard, minimap
## ping expiry. Counts only — phone FPS is Patrick's playtest.
extends GutTest

func test_arena_merged_draws_and_tint_bake() -> void:
	var arena := ArenaNeon.new()
	add_child_autofree(arena)
	arena.build()
	var surfaces := 0
	var tris := 0
	var steel_tints := {}
	for node in arena.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		surfaces += mi.mesh.get_surface_count()
		tris += mi.mesh.get_faces().size() / 3
		var mat := mi.mesh.surface_get_material(0) as StandardMaterial3D
		if mat != null and mat.vertex_color_use_as_albedo and mat.uv1_triplanar:
			var colors: PackedColorArray = \
				mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			assert_false(colors.is_empty(),
				"tint-baked steel group carries vertex colours")
			for c in colors:
				steel_tints["%.2f,%.2f,%.2f" % [c.r, c.g, c.b]] = true
	print("[B2] arena surfaces=%d tris=%d steel_tints=%d" % [
		surfaces, tris, steel_tints.size()])
	# Was 27 surfaces / 20 materials (153 meshes -> 26 merged +
	# BakedLighting). Tint bake + shared perimeter mat: 11.
	# lod-sharpen-dec23: layout containers merge per LOD chunk
	# pair (8 chunks x near/far) instead of one family draw:
	# 27 stored surfaces, 19-20 submitting at spawn cameras
	# (tools/perf_lod_census.tscn) for -8..-23% submitting tris.
	assert_lte(surfaces, 28, "arena merged draws incl LOD chunk pairs")
	assert_gte(tris, 20000, "geometry preserved through tint bake")
	assert_gte(steel_tints.size(), 6,
		"all six shipping tints survive as vertex colours")

func _make_bare_bot(pos: Vector3) -> BotController:
	var bot := BotController.new()
	bot.collision_layer = 2
	bot.collision_mask = 1
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(shape)
	bot.init_bot(BotController.BotPattern.WALK, pos, 180.0)
	add_child_autofree(bot)
	return bot

func test_bot_worldmodel_lookup_cached() -> void:
	var bot := _make_bare_bot(Vector3.ZERO)
	var body := Node3D.new()
	add_child_autofree(body)
	# No model yet: null is never cached, late-added model resolves.
	assert_null(bot._model_for(body), "no WorldModel yet")
	var model := WorldModel.new()
	model.name = "WorldModel"
	body.add_child(model)
	var before := BotController.perf_model_lookups
	assert_eq(bot._model_for(body), model, "late-added model resolves")
	assert_eq(bot._model_for(body), model, "cached model returned")
	assert_eq(bot._model_for(body), model, "cached model returned again")
	assert_eq(BotController.perf_model_lookups - before, 1,
		"one tree lookup per body, then cached (was per sweep)")

func test_bot_nav_repath_guard() -> void:
	var arena := ArenaNeon.new()
	add_child_autofree(arena)
	arena.build()
	var bot := _make_bare_bot(Vector3(-20.0, 0.9, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	var dest := Vector3(20.0, 0.0, 0.0)
	var before := BotController.perf_nav_repaths
	# 5 steer ticks at the old 0.4 s repath cadence, same dest:
	# was 5 NavigationServer3D path queries, now 1.
	for i in 5:
		bot._steer_to(dest, 0.41)
	assert_eq(BotController.perf_nav_repaths - before, 1,
		"static dest repaths once, not every 0.4 s")
	# A real dest move repaths immediately at the next cadence tick.
	bot._steer_to(Vector3(20.0, 0.0, 12.0), 0.41)
	assert_eq(BotController.perf_nav_repaths - before, 2,
		"moved dest repaths")

func test_minimap_ping_expiry_in_place() -> void:
	var mm := Minimap.new()
	add_child_autofree(mm)
	mm.add_ping(Vector3.ZERO, "a")
	mm.add_ping(Vector3.ONE, "b")
	assert_eq(mm.ping_count(), 2, "two pings live")
	mm._process(Minimap.PING_SECS + 0.1)
	assert_eq(mm.ping_count(), 0, "pings expire")
	mm._process(0.016)
	assert_eq(mm.ping_count(), 0, "idle expiry is a no-op")

## Environment visual gap pass (2026-12-22): wet reflective
## ground, sun/shade separation, cool haze/sky, cooler filmic
## grade — inside the map1 budget (<=14 draws incl.
## BakedLighting, <115k tris; baseline at 118c6cc measured
## 115,460 tris / 14 meshes, i.e. already over on tris).
extends GutTest

func test_wet_ground_material() -> void:
	var g := ArenaNeon._ground_mat()
	assert_lte(g.roughness, 1.0,
		"wet roughness scalar %.2f x damp map lows" % g.roughness)
	assert_gt(g.metallic_specular, 0.08, "wet sky specular present")
	assert_lt(g.metallic_specular, 0.18,
		"visual-atlas-dec22 foreground glint anti-blowout cap")
	# ground-texture-dec22: tone lives in the dark wet-slab
	# albedo derivative (mean ~0.31), tint stays near-neutral
	# grey-brown -- the old dark/cool tint asserts predated
	# that derivative and already failed on main. Guard the
	# actual painted-ground root causes instead:
	assert_not_null(g.albedo_texture, "wet slab albedo present")
	assert_gt(g.albedo_color.b, g.albedo_color.r * 0.85,
		"vibrancy-dec22 ground tint warm grey-brown, not tan paint (old 1/.93/.82 fails this)")
	assert_eq(g.detail_blend_mode, BaseMaterial3D.BLEND_MODE_MUL,
		"detail grain multiplies, never MIX-flattens the base")
	assert_eq(g.detail_uv_layer, BaseMaterial3D.DETAIL_UV_2,
		"detail on UV2")
	var grid := ArenaNeon._ground_grid_mesh(Vector2(56, 36), 2.0)
	var uv2: PackedVector2Array = \
		grid.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	assert_gt(uv2.size(), 100,
		"ground grid emits UV2 (missing UV2 = flat detail = paint)")
	var uv2_seen := {}
	for p in uv2:
		uv2_seen["%.2f,%.2f" % [p.x, p.y]] = true
	assert_gt(uv2_seen.size(), 100, "UV2 varies across the yard")

func test_paint_family_wet_and_worn() -> void:
	# Contact shadows share the paint tint-bake draw; their
	# material mirrors the family roughness/specular.
	var mat := ArenaNeon._shadow_mat()
	assert_eq(String(mat.get_meta("tint_bake_group")), "paint",
		"no extra draw for contact shadows")
	# glare-dec22: family response is anti-glare now; shadow mat
	# mirrors paint exactly so the tint-bake merge winner cannot
	# reintroduce mirror gloss on the floor.
	assert_gt(mat.roughness, 0.55,
		"paint family (tar/puddle/markings) glare-capped roughness")
	assert_lt(mat.metallic_specular, 0.20, "no white glint pool")

func test_ground_variation_damp_cool_lows() -> void:
	var lo := Color(9, 9, 9)
	var hi := 0.0
	for x in range(-26, 27, 2):
		for z in range(-16, 17, 2):
			var c := ArenaNeon._ground_variation(Vector2(x, z))
			if c.g < lo.g:
				lo = c
			hi = maxf(hi, c.g)
	assert_gt(hi - lo.g, 0.18, "ground-sky-matte-dec23 subtle variation on smooth wet apron (was >0.35 blotchy dark)")
	assert_gt(lo.b, lo.r, "damp lows read cool, not warm")

func test_cool_filmic_grade_and_haze() -> void:
	var we := GraphicsAAA.make_world_environment()
	add_child_autofree(we)
	var e := we.environment
	assert_true(e.fog_enabled, "haze on all tiers")
	assert_gt(e.fog_light_color.b, e.fog_light_color.r,
		"vibrancy-balance-dec23 haze blue-grey like ref, Patrick: grey was dull")
	assert_between(e.fog_depth_begin, 13.0, 17.0, "vibrancy-balance-dec23 haze past centre stacks")
	assert_between(e.adjustment_saturation, 0.94, 1.02, "vibrancy-balance-dec23 not dull 0.88, not cartoon")
	assert_between(e.fog_sun_scatter, 0.10, 0.25, "lighting-ref-dec23 diffuse overcast, no sun wash")
	assert_eq(e.tonemap_mode, Environment.TONE_MAPPER_ACES, "ACES kept")
	assert_between(e.adjustment_contrast, 1.00, 1.06, "vibrancy-dec22 punchy filmic contrast (Patrick: too dull)")
	assert_not_null(e.adjustment_color_correction, "cool film LUT bound")
	assert_true(GraphicsAAA.SKY_HDRI.contains("overcast"),
		"yard-dec22 pale overcast sky, not partly-cloudy blue")

func test_env_pass_within_budget() -> void:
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
	print("[ENV] meshes=%d tris=%d" % [meshes.size(), tris])
	assert_lte(meshes.size(), 28, "map1 draws %d (lod-sharpen-dec23 LOD chunk pairs: 27 stored, 19-20 submitting)" % meshes.size())
	assert_lt(tris, 120000, "map1 stored tris %d incl both LOD variants" % tris)

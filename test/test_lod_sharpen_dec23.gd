## lod-sharpen-dec23: chunked container distance LOD inside the
## merged static map + texture sharpening (anisotropy Medium+,
## mipmap bias close-sharp) + public-study matte container values.
## Headless census numbers, NOT device FPS.
extends GutTest

const G := preload("res://scripts/graphics_aaa.gd")


func test_lod_pair_ranges_crossfade() -> void:
	var near := MeshInstance3D.new()
	add_child_autofree(near)
	G.apply_lod_pair_range(near, "near")
	assert_eq(near.visibility_range_begin, 0.0)
	assert_eq(near.visibility_range_end, G.LOD_NEAR_END)
	assert_eq(near.visibility_range_end_margin, G.LOD_FADE_MARGIN)
	assert_eq(near.visibility_range_fade_mode,
		GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF, "near fades, no pop")
	var far := MeshInstance3D.new()
	add_child_autofree(far)
	G.apply_lod_pair_range(far, "far")
	assert_eq(far.visibility_range_begin, G.LOD_NEAR_END - G.LOD_FADE_MARGIN)
	assert_eq(far.visibility_range_begin_margin, G.LOD_FADE_MARGIN)
	assert_eq(far.visibility_range_end, 0.0, "far variant never culls")
	assert_eq(far.visibility_range_fade_mode,
		GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF, "far fades in, no pop")
	# Exactly one variant submits outside the 4 m crossfade band;
	# both submit inside it.
	var box := AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	assert_true(G.lod_role_submits("near", box, Vector3(10, 0, 0)))
	assert_false(G.lod_role_submits("far", box, Vector3(10, 0, 0)))
	assert_true(G.lod_role_submits("near", box, Vector3(18, 0, 0)),
		"crossfade band (AABB distance 16): near still fading")
	assert_true(G.lod_role_submits("far", box, Vector3(18, 0, 0)),
		"crossfade band: far already fading in")
	assert_false(G.lod_role_submits("near", box, Vector3(45, 0, 0)))
	assert_true(G.lod_role_submits("far", box, Vector3(45, 0, 0)))


func test_lod_chunk_grid() -> void:
	var a := G.lod_chunk_for(Vector3(1.0, 5.0, 1.0))
	var b := G.lod_chunk_for(Vector3(15.9, 0.0, 15.9))
	assert_eq(a["key"], b["key"], "same 16 m cell, height ignored")
	assert_eq(a["centre"], Vector3(8, 0, 8))
	var c := G.lod_chunk_for(Vector3(-1.0, 0.0, -20.0))
	assert_ne(c["key"], a["key"])
	assert_eq(c["centre"], Vector3(-8, 0, -24))


func test_arena_container_lod_pairs_merged_by_chunk() -> void:
	var arena := ArenaNeon.build_arena(self, MapCatalog.def(0))
	autofree(arena)
	# Pre-existing headless-only error in _add_reverb_zones
	# (reverb_bus_enable on Area3D, noted in test_aaa_perf_lod_pool);
	# build continues past it into the merge. Acknowledge, not ours.
	assert_engine_error("reverb_bus_enable")
	var near_by_chunk := {}
	var far_by_chunk := {}
	var draws := 0
	var stored_tris := 0
	var rows: Array = []
	for node in arena.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var tris := mi.mesh.get_faces().size() / 3
		draws += mi.mesh.get_surface_count()
		stored_tris += tris
		var role := String(mi.get_meta("lod_role", ""))
		rows.append([mi, tris, role])
		if role == "":
			continue
		var chunk := String(mi.get_meta("lod_chunk", ""))
		assert_true(mi.name.begins_with("MergedStatic_LOD_"),
			"LOD chunk draw keeps merged naming: %s" % mi.name)
		assert_eq(mi.position, G.lod_chunk_for(mi.position)["centre"],
			"chunk node sits at its centre (range distance is the chunk's)")
		assert_eq(mi.visibility_range_fade_mode,
			GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF)
		if role == "near":
			near_by_chunk[chunk] = tris
			assert_eq(mi.visibility_range_end, G.LOD_NEAR_END)
			assert_eq(mi.visibility_range_end_margin, G.LOD_FADE_MARGIN)
		else:
			far_by_chunk[chunk] = tris
			assert_eq(mi.visibility_range_begin,
				G.LOD_NEAR_END - G.LOD_FADE_MARGIN)
			assert_eq(mi.visibility_range_begin_margin, G.LOD_FADE_MARGIN)
			assert_eq(mi.visibility_range_end, 0.0)
			assert_eq(mi.cast_shadow,
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"far chunk out of any future shadow pass")
	assert_gt(near_by_chunk.size(), 4, "containers split over chunks")
	assert_eq(near_by_chunk.size(), far_by_chunk.size(),
		"every near chunk has its far pair")
	var near_total := 0
	var far_total := 0
	for chunk in near_by_chunk:
		assert_true(far_by_chunk.has(chunk), "pair for chunk %s" % chunk)
		assert_lt(int(far_by_chunk[chunk]), int(near_by_chunk[chunk]),
			"chunk %s far cheaper than near" % chunk)
		near_total += int(near_by_chunk[chunk])
		far_total += int(far_by_chunk[chunk])
	print("[LOD] yard draws=%d stored=%d chunks=%d near=%d far=%d" % [
		draws, stored_tris, near_by_chunk.size(), near_total, far_total])
	assert_lt(float(far_total), float(near_total) * 0.55,
		"far container tris < 55% of near (real diet, not a relabel)")
	# Submitting at a spawn camera must beat the old always-detailed
	# container draw: far chunks submit far tris, near chunks near.
	for spot in [Vector3(25.5, 1.7, 0), Vector3(-25.5, 1.7, 6)]:
		var sub_tris := 0
		var sub_draws := 0
		for row in rows:
			var mi: MeshInstance3D = row[0]
			if row[2] != "" and not G.lod_role_submits(row[2],
					AABB(mi.position + mi.get_aabb().position,
						mi.get_aabb().size), spot):
				continue
			sub_tris += int(row[1])
			sub_draws += mi.mesh.get_surface_count()
		print("[LOD] cam %s submitting draws=%d tris=%d" % [spot, sub_draws, sub_tris])
		assert_lt(sub_tris, stored_tris, "LOD culls stored variant tris")
		assert_lte(sub_draws, 40, "submitting draws stay low")


func test_half_container_far_variant_exists() -> void:
	var near := ArenaNeon.container_model_parts(true, true, true)
	var far := ArenaNeon.container_model_parts(false, true, true)
	assert_false(near.is_empty(), "half near parts")
	assert_false(far.is_empty(), "half far parts (did not exist pre-LOD)")
	var near_tris := 0
	var far_tris := 0
	for part in near:
		near_tris += (part["mesh"] as Mesh).get_faces().size() / 3
	for part in far:
		far_tris += (part["mesh"] as Mesh).get_faces().size() / 3
	print("[LOD] half near=%d far=%d" % [near_tris, far_tris])
	assert_lt(far_tris, near_tris, "half far cheaper than half near")


func test_texture_sharpen_tiers() -> void:
	# Close sharp / far natural mip: no global coarse bias on
	# Medium, slight negative (sharper) on High, half mip on Low.
	assert_eq(FeelAdaptiveQuality.TEXTURE_MIPMAP_BIAS, [0.5, 0.0, -0.25])
	# Anisotropy Medium+ (project cap 4x = level 2), Low linear.
	assert_eq(int(ProjectSettings.get_setting(
		"rendering/textures/default_filters/anisotropic_filtering_level")), 2,
		"project anisotropy cap 4x")
	assert_eq(float(ProjectSettings.get_setting(
		"rendering/mesh_lod/lod_change/threshold_pixels")), 3.0,
		"mesh_lod threshold actually parses (inline-# comment bug fixed)")
	var mat := StandardMaterial3D.new()
	G.register_pbr_material(mat)
	G.apply_level(0)
	assert_eq(mat.texture_filter,
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "Low linear")
	G.apply_level(1)
	assert_eq(mat.texture_filter,
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,
		"Medium anisotropic (grazing-angle sharpness)")
	G.apply_level(2)
	assert_eq(mat.texture_filter,
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,
		"High anisotropic")
	G.apply_level(1) # restore Medium default


func test_map_texture_imports_have_mipmaps() -> void:
	# Audit pin: every map/container/ground texture import
	# generates mipmaps (far softness is mip selection, and close
	# sharpness needs the full chain + anisotropy, not a reimport).
	var dirs := ["res://assets/textures/", "res://assets/textures/polyhaven/"]
	var checked := 0
	for dir_path in dirs:
		var dir := DirAccess.open(dir_path)
		assert_not_null(dir, dir_path)
		for file in dir.get_files():
			if not file.ends_with(".import"):
				continue
			if file == "warm_film_lut.png.import":
				continue # colour LUT: no mips by design
			var text := FileAccess.get_file_as_string(dir_path + file)
			assert_true(text.contains("mipmaps/generate=true"),
				"%s generates mipmaps" % file)
			checked += 1
	assert_gt(checked, 30, "audit actually covered the texture set")


func test_public_study_matte_container_values() -> void:
	# 4e07660 (public-study-dec22) applied: painted-steel matte.
	var mat := ArenaNeon._container_mat(0)
	assert_almost_eq(mat.normal_scale, 0.18, 0.001)
	assert_almost_eq(mat.metallic_specular, 0.14, 0.001) # lighting-ref-dec23 matte
	var steel := ArenaNeon._steel_mat(Color(0.3, 0.35, 0.4), true)
	assert_almost_eq(steel.metallic_specular, 0.14, 0.001,
		"ground-sky-matte-dec23 backdrop steel matte public-study value")
	assert_almost_eq(steel.normal_scale, 0.15, 0.001,
		"backdrop ribs matte, not curtain")
	assert_eq(mat.metallic, 0.0, "painted dielectric, not metal")

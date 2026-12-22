extends GutTest
## ORM trim sheets + LUT + detail decals (aaa-orm-trim, 2026-12-22).
## Run: godot --headless -d -s addons/gut/gut_cmdln.gd \
##   -gtest=res://test/test_orm_lut_decals.gd -gexit

const G := preload("res://scripts/graphics_aaa.gd")
const SETS := ["asphalt", "container", "concrete", "diamond",
	"planks", "road_damaged"]

func test_orm_packs_exist_for_every_trim_set() -> void:
	for s in SETS:
		var path := "res://assets/textures/polyhaven/%s_orm_512.png" % s
		assert_true(ResourceLoader.exists(path), "ORM pack exists: " + s)
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		assert_not_null(img, "ORM pack decodes: " + s)
		if img != null:
			assert_eq(img.get_width(), 512, s + " ORM width")
			assert_eq(img.get_height(), 512, s + " ORM height")

func test_apply_orm_wires_channels() -> void:
	var mat := StandardMaterial3D.new()
	assert_true(G.apply_orm(mat, "container"), "container ORM applied")
	assert_not_null(mat.ao_texture, "ao_texture wired")
	assert_not_null(mat.roughness_texture, "roughness_texture wired")
	assert_not_null(mat.metallic_texture, "metallic_texture wired")
	assert_true(mat.ao_texture == mat.roughness_texture
		and mat.roughness_texture == mat.metallic_texture,
		"one packed texture serves AO+roughness+metallic")
	assert_eq(mat.ao_texture_channel, BaseMaterial3D.TEXTURE_CHANNEL_RED,
		"AO on R")
	assert_eq(mat.roughness_texture_channel,
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN, "roughness on G")
	assert_eq(mat.metallic_texture_channel,
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE, "metallic mask on B")
	assert_gt(mat.ao_light_affect, 0.0, "AO bites on lit detail too")

func test_apply_orm_fallback_for_unpacked_set() -> void:
	var mat := StandardMaterial3D.new()
	assert_false(G.apply_orm(mat, "no_such_set"),
		"unpacked set reports no ORM")
	assert_null(mat.ao_texture, "no AO texture invented")

func test_cover_material_carries_orm() -> void:
	var cover := G.cover_material()
	assert_not_null(cover.ao_texture, "cover AO from ORM")
	assert_not_null(cover.metallic_texture, "cover metallic mask from ORM")

func test_tier_registry_drops_and_restores_orm() -> void:
	var mat := StandardMaterial3D.new()
	G.apply_orm(mat, "diamond")
	mat.normal_enabled = true
	mat.normal_texture = mat.ao_texture # stand-in, registry only
	G.register_pbr_material(mat)
	G.apply_level(0)
	assert_null(mat.ao_texture, "Low drops ORM (AO)")
	assert_null(mat.roughness_texture, "Low drops ORM (roughness)")
	assert_null(mat.metallic_texture, "Low drops ORM (metallic)")
	assert_false(mat.normal_enabled, "Low drops normal")
	G.apply_level(1)
	assert_null(mat.ao_texture, "Medium still drops ORM")
	assert_true(mat.normal_enabled, "Medium restores normal")
	G.apply_level(2)
	assert_not_null(mat.ao_texture, "High restores ORM (AO)")
	assert_not_null(mat.roughness_texture, "High restores ORM (roughness)")
	assert_not_null(mat.metallic_texture, "High restores ORM (metallic)")
	assert_true(mat.ao_texture == mat.metallic_texture,
		"restored pack is the same single texture")

func test_detail_decals_one_merged_mesh() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	# Blender-encoded block table, same shape arena_neon passes:
	# c=(x, -z, y-2.2), s=(sx, sz, sy).
	var blocks := [
		{"c": Vector3(-7, 7, -0.9), "s": Vector3(6.1, 2.44, 2.6),
			"rot": 0.0, "kind": "solid"},
		{"c": Vector3(7, -7, -0.9), "s": Vector3(6.1, 2.44, 2.6),
			"rot": 90.0, "kind": "solid"},
		{"c": Vector3(0, 0, -1.65), "s": Vector3(1.6, 1.6, 1.1),
			"rot": 0.0, "kind": "solid"},
		{"c": Vector3(0, 0, 0.4), "s": Vector3(6.1, 2.44, 2.6),
			"rot": 0.0, "kind": "overhead"},
	]
	G.add_static_gi(root, blocks)
	var decals := root.get_node_or_null("DetailDecals") as MeshInstance3D
	assert_not_null(decals, "DetailDecals merged mesh exists")
	assert_not_null(root.get_node_or_null("BakedLighting"),
		"baked shadow mesh still built")
	if decals != null:
		assert_eq(decals.mesh.get_surface_count(), 1,
			"detail decals are ONE surface / one draw")
		var arrays := decals.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		assert_gt(verts.size(), 0, "decal quads present")
		assert_eq(verts.size() % 6, 0, "whole quads only (6 verts each)")
		assert_eq(G.detail_decal_quads(), verts.size() / 6,
			"reported quad count matches mesh")
		# Grime+stains+pocks on 3 solid blocks, overhead skipped:
		# at least stains(2x3) + grime(4+4+4) quads.
		assert_gte(G.detail_decal_quads(), 18,
			"stains and grime placed per solid block")
		var mat := decals.mesh.surface_get_material(0) as StandardMaterial3D
		assert_not_null(mat.albedo_texture, "decal atlas bound")
		assert_eq(mat.render_priority, 2, "decals draw over baked AO")

func test_environment_grade_and_lut() -> void:
	var we := G.make_world_environment()
	add_child_autofree(we)
	var e := we.environment
	assert_true(e.adjustment_enabled, "adjustment grade on")
	assert_between(e.adjustment_contrast, 0.95, 1.02, "shadow-grade-dec22 soft filmic contrast kept")
	# LUT wiring is asserted in the form the Compatibility probe
	# proved (tools/aaa_lut_decal_probe): if the warm-film LUT
	# asset exists it must be bound; the probe result is recorded
	# in docs/orm-trim-lut-decals-dec22.md.
	if ResourceLoader.exists(G.LUT_PATH):
		assert_not_null(e.adjustment_color_correction,
			"warm-film LUT bound to adjustment_color_correction")

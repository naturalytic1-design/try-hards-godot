## AAA perf slice (aaa-perf-lod-pool, 2026-12-22): size-based
## visibility ranges, MultiMesh batching of repeated ArenaPvP
## props, effects pooling contract, render-scale tiers.
## Counts are headless census numbers, NOT device FPS.
extends GutTest

const G := preload("res://scripts/graphics_aaa.gd")


func test_visibility_range_tiers_by_size() -> void:
	# Small dressing 40 m, small solid cover 50 m (guidance top:
	# cover must not vanish while collision still blocks), medium
	# 70 m, structure 110 m; every tier fades, never pops.
	assert_eq(G.visibility_range_for_size(Vector3(1, 1, 1)), Vector2(40, 6))
	assert_eq(G.visibility_range_for_size(Vector3(1.4, 1.5, 1.4), true),
		Vector2(50, 6), "crate-sized solid cover")
	assert_eq(G.visibility_range_for_size(Vector3(2.98, 0.75, 0.45), true),
		Vector2(70, 8), "sandbag wall is medium")
	assert_eq(G.visibility_range_for_size(Vector3(5, 7.6, 5), true),
		Vector2(110, 12), "building is structure")
	assert_eq(G.visibility_range_for_size(Vector3(64, 4, 2), true),
		Vector2(110, 12), "perimeter wall is structure")


func test_apply_arena_materials_uses_size_ranges() -> void:
	var scene := Node3D.new()
	add_child_autofree(scene)
	var sizes := [Vector3(1, 1, 1), Vector3(3, 2, 1), Vector3(20, 4, 2)]
	var expected := [50.0, 70.0, 110.0] # solid=true in apply path
	for i in sizes.size():
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = sizes[i]
		mi.mesh = box
		scene.add_child(mi)
	G.apply_arena_materials(scene)
	var meshes := scene.find_children("*", "MeshInstance3D", true, false)
	assert_eq(meshes.size(), 3)
	for i in meshes.size():
		var mi := meshes[i] as MeshInstance3D
		assert_eq(mi.visibility_range_end, expected[i],
			"mesh %d size-based end" % i)
		assert_gt(mi.visibility_range_end_margin, 0.0, "fade margin set")
		assert_eq(mi.visibility_range_fade_mode,
			GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF, "fades, no pop")


func test_arena_pvp_batched_census_and_ranges() -> void:
	var arena := ArenaPvP.new()
	add_child_autofree(arena)
	arena.build()
	var mi_count := 0
	var surfaces := 0
	var tris := 0
	var mm_count := 0
	var mm_instances := 0
	var sandbag_instances := 0
	var jersey_instances := 0
	for node in arena.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		assert_true(gi.visibility_range_end == 0.0
			or gi.visibility_range_end >= 70.0,
			"%s range %.0f: no small-prop range on a batched/cover mesh"
			% [gi.name, gi.visibility_range_end])
		if gi.visibility_range_end > 0.0:
			assert_eq(gi.visibility_range_fade_mode,
				GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF,
				"%s fades" % gi.name)
			assert_gt(gi.visibility_range_end_margin, 0.0)
		if gi is MultiMeshInstance3D:
			var mmi := gi as MultiMeshInstance3D
			mm_count += 1
			mm_instances += mmi.multimesh.instance_count
			tris += mmi.multimesh.mesh.get_faces().size() / 3 \
				* mmi.multimesh.instance_count
			if String(mmi.name).contains("sandbag"):
				sandbag_instances += mmi.multimesh.instance_count
			if String(mmi.name).contains("jersey"):
				jersey_instances += mmi.multimesh.instance_count
		elif gi is MeshInstance3D:
			mi_count += 1
			surfaces += (gi as MeshInstance3D).mesh.get_surface_count()
			tris += (gi as MeshInstance3D).mesh.get_faces().size() / 3
	print("[AAA-PERF] ArenaPvP MI=%d MMI=%d instances=%d proxy=%d tris=%d"
		% [mi_count, mm_count, mm_instances, surfaces + mm_count, tris])
	# Before (c0d0dd4 census): 77 MI + 10 MMI = proxy 87, tris 17,521.
	assert_lte(surfaces + mm_count, 64, "draw proxy 87 -> <=64")
	assert_eq(tris, 17521, "geometry identical through batching")
	assert_eq(sandbag_instances, 4, "4 sandbag walls in one MultiMesh")
	assert_eq(jersey_instances, 4,
		"2 jersey barriers x 2 template meshes, batched (4 draws -> 2)")
	assert_gt(arena.get_footprints().size(), 40,
		"collision footprints untouched by visual batching")


# ArenaNeon merged-draw count is covered by test_opt_draw_cpu.gd;
# building ArenaNeon headless here hits a pre-existing script error
# in _add_reverb_zones (reverb_bus_enable on Area3D) that aborts
# build() before the merge, so it is not re-asserted in this file.

func test_effects_hot_paths_pooled_no_alloc() -> void:
	var src := FileAccess.get_file_as_string(
		"res://scripts/effects_manager.gd")
	assert_false(src.contains("instantiate()"),
		"effects manager never instantiates per shot")
	assert_false(src.contains("queue_free"),
		"effects manager never frees per shot")
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	var sizes: Dictionary = fx.pool_sizes()
	for key in ["flash", "spark", "hit_flash", "casing", "blood", "decal"]:
		assert_gt(int(sizes[key]), 0, "%s pool pre-built" % key)
	var descendants := fx.find_children("*", "", true, false).size()
	for round_i in 20:
		fx.muzzle_flash(Vector3.ZERO, Vector3.FORWARD)
		fx.hit_spark(Vector3(1, 1, -2), Vector3.UP)
		fx.hit_spark(Vector3(1, 1, -2), Vector3.UP, true)
		fx.eject_casing(Vector3.ZERO, Vector3.RIGHT, Vector3.UP)
		fx.blood_decal(Vector3(0, 1, -3), Vector3.BACK)
		fx.impact_decal(Vector3(0, 1, -4), Vector3.BACK)
		fx._process(1.0 / 60.0)
	assert_eq(fx.find_children("*", "", true, false).size(), descendants,
		"20 rounds of muzzle/spark/casing/blood allocate no nodes")


func test_render_scale_tiers_vs_guidance() -> void:
	# Guidance 0.65-0.75: Medium 0.70 sits inside it. Low 0.50 is
	# deliberately below — it is the 2019-phone floor (12-15 FPS
	# read at native-ish load); 0.65 would cost +69% pixels
	# (0.65^2/0.50^2) with no device evidence it holds. High is
	# native for phones that can. Adaptive steps between tiers.
	assert_eq(FeelAdaptiveQuality.RENDER_SCALES, [0.50, 0.70, 0.85])
	assert_between(FeelAdaptiveQuality.RENDER_SCALES[1], 0.65, 0.75,
		"Medium inside 0.65-0.75 guidance")

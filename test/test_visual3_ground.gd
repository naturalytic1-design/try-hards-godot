## Visual3 ground/shadow softening (2026-12-21): vertex-alpha
## penumbra + contact rings, large-scale ground albedo
## variation, soft oil stains — all inside the existing merged
## draws (map1 budget <=14; this tree measures 11 merged +
## BakedLighting).
extends GutTest

func test_baked_shadow_alpha_is_continuous_gradient() -> void:
	var arena := ArenaNeon.new()
	add_child_autofree(arena)
	arena.build()
	var baked := arena.find_child("BakedLighting", true, false) as MeshInstance3D
	assert_not_null(baked, "baked lighting mesh exists")
	var colors: PackedColorArray = \
		baked.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var a_min := 1.0
	var a_max := 0.0
	var intermediate := 0
	for c in colors:
		a_min = minf(a_min, c.a)
		a_max = maxf(a_max, c.a)
		if c.a > 0.02 and c.a < 0.35:
			intermediate += 1
	assert_almost_eq(a_min, 0.0, 0.001, "penumbra reaches zero alpha")
	assert_gt(a_max, 0.35, "shadow core still dark")
	assert_gt(intermediate, 200,
		"hundreds of mid-alpha verts = gradient, not stepped slabs")

func test_ground_variation_and_stain_falloff() -> void:
	var seen := {}
	for x in range(-24, 25, 4):
		for z in range(-16, 17, 4):
			var c := ArenaNeon._ground_variation(Vector2(x, z))
			seen["%.2f" % c.r] = true
			# Rotational symmetry: neither base richer.
			var r := ArenaNeon._ground_variation(Vector2(-x, -z))
			assert_almost_eq(c.r, r.r, 0.06, "variation rotationally even")
	assert_gt(seen.size(), 8, "ground albedo varies at large scale")
	var stain := ArenaNeon._soft_stain_mesh(0)
	var colors: PackedColorArray = \
		stain.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var alphas := {}
	for c in colors:
		alphas["%.2f" % c.a] = true
	assert_gt(alphas.size(), 3, "stain alpha falls off in rings to zero")
	assert_true(alphas.has("0.00"), "stain rim fully transparent")

func test_arena_draws_within_budget() -> void:
	var arena := ArenaNeon.new()
	add_child_autofree(arena)
	arena.build()
	var surfaces := 0
	for node in arena.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			surfaces += mi.mesh.get_surface_count()
	print("[visual3] arena surfaces=%d" % surfaces)
	assert_lte(surfaces, 28, "map1 draws incl. BakedLighting (lod-sharpen-dec23 LOD chunk pairs: 27 stored, 19-20 submitting)")

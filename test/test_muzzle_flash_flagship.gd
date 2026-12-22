extends GutTest
## Flagship muzzle flash (Patrick 2026-12-22): layered petals/core/
## sparks/smoke/light per class, suppressed variant, and geometry
## NEVER covers/fills the muzzle (all layers forward of tip).

func test_profiles_per_class_gap_forward() -> void:
	for id in ["service_pistol", "mp5", "ak47", "pump_shotgun",
			"chassis_sniper", "gpmg"]:
		var p := MuzzleFlashProfile.profile_for(id)
		# Attached at tip (WZ), never behind it (Patrick: must not
		# cover/fill muzzle), never floating detached ahead.
		assert_gte(float(p["gap"]), 0.0, id + " not behind tip")
		assert_lte(float(p["gap"]), 0.012, id + " attached, not detached")
		assert_false(MuzzleFlashProfile.covers_muzzle(p), id)
		assert_gt(float(p["length"]), float(p["width"]) * 2.5,
			id + " forward cone, not a ball")
		assert_gte(float(p["length"]), 0.30, id + " WZ-scale length")
		assert_lte(float(p["width"]), 0.22, id + " cross-section cap")
		assert_gte(float(p["secs"]), 0.05, id + " visible life")
		assert_gte(float(p["light"]), 2.0, id + " light spill")

func test_suppressed_tiny_dim_more_smoke() -> void:
	var open_p := MuzzleFlashProfile.profile_for("ak47", false)
	var sup := MuzzleFlashProfile.profile_for("ak47", true)
	assert_lt(float(sup["length"]), float(open_p["length"]) * 0.4)
	assert_lt(float(sup["light"]), float(open_p["light"]) * 0.2)
	assert_gt(float(sup["smoke"]), float(open_p["smoke"]))
	assert_eq(int(sup["sparks"]), 1)

func test_layered_node_all_forward_of_muzzle() -> void:
	var node := EffectsManager.build_flash_node()
	add_child_autofree(node)
	EffectsManager.apply_flash_profile(node,
		MuzzleFlashProfile.profile_for("ak47"))
	for name in ["Petal0", "Petal1", "Petal2", "InnerPetal0",
			"VentHolder0", "Core", "CoreSide", "Sparks",
			"Smoke", "FlashLight"]:
		var child := node.get_node_or_null(name) as Node3D
		assert_not_null(child, name + " layer exists")
		assert_lt(child.position.z, 0.0,
			name + " forward of muzzle tip, not covering it")
	# Petal quad spans gap..gap+length: its rear edge sits at the tip.
	var petal := node.get_node("Petal0") as Node3D
	var plen := ((petal.get_child(0) as MeshInstance3D).mesh as QuadMesh).size.x
	assert_almost_eq(-petal.position.z - plen * 0.5, 0.004, 0.03,
		"petal rear edge attached at tip")
	assert_gt(plen, 0.35, "AR petal WZ-scale")
	var sparks := node.get_node("Sparks") as CPUParticles3D
	assert_true(sparks.emitting or sparks.amount > 0, "spark cone")
	assert_gt((node.get_node("FlashLight") as OmniLight3D).light_energy,
		2.0, "light spill pulse")

func test_world_flash_pool_layered_and_budget() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	await wait_frames(2)
	fx.muzzle_flash(Vector3.ZERO, Vector3.FORWARD, 1.0, "pump_shotgun")
	assert_gt(fx.active_effect_count(), 0, "world flash live")
	assert_lte(fx.max_total_particles(),
		EffectsManager.MAX_TOTAL_PARTICLES, "particle budget")
	assert_eq(fx.gpu_particles_count(), 0, "no GPU particles")

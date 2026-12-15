## FPV polish regressions (2026-12-15): dive distinct from
## slide/prone, sprint distinct from tac, per-weapon ADS
## distance, ADS decays (no snap) on swap, animated swap does
## not stack the draw clip on the swing.
extends GutTest

const STEP := 1.0 / 60.0


func _pivot() -> ViewmodelController:
	var pivot := ViewmodelController.new()
	add_child_autofree(pivot)
	pivot.hip_position = CodVmVariant.MOD_HIP_POS
	pivot.hip_rotation_deg = CodVmVariant.MOD_HIP_ROT
	return pivot


func test_dive_stance_distinct_from_slide_and_prone() -> void:
	var pivot := _pivot()
	pivot.set_stance(ViewmodelController.StanceState.DIVE)
	var dive: Array = pivot._stance_target()
	pivot.set_stance(ViewmodelController.StanceState.SLIDE)
	var slide: Array = pivot._stance_target()
	pivot.set_stance(ViewmodelController.StanceState.PRONE)
	var prone: Array = pivot._stance_target()
	assert_true((dive[0] as Vector3).distance_to(slide[0]) > 0.03,
		"dive position differs from slide")
	assert_true(absf((dive[1] as Vector3).z - (slide[1] as Vector3).z) > 20.0,
		"dive cant opposite slide (dive %.0f vs slide %.0f)"
		% [(dive[1] as Vector3).z, (slide[1] as Vector3).z])
	assert_true((dive[0] as Vector3).y < (prone[0] as Vector3).y - 0.03,
		"dive gun lower than prone hip")
	assert_true((dive[0] as Vector3).y <= pivot.hip_position.y,
		"dive never raises gun into protected centre")


func test_sprint_carry_distinct_from_tac() -> void:
	var pivot := _pivot()
	pivot.set_stance(ViewmodelController.StanceState.SPRINT)
	var sprint: Array = pivot._stance_target()
	pivot.set_stance(ViewmodelController.StanceState.TAC_SPRINT)
	var tac: Array = pivot._stance_target()
	assert_true((sprint[1] as Vector3).x < (tac[1] as Vector3).x - 15.0,
		"sprint muzzle down, tac muzzle up")
	assert_true((sprint[0] as Vector3).y <= pivot.hip_position.y,
		"sprint stays at/below hip height")


func test_ads_decays_not_snaps_on_swap_and_melee() -> void:
	var pivot := _pivot()
	pivot.ads_weight = 1.0
	pivot.start_swap(0.58)
	assert_almost_eq(pivot.ads_weight, 1.0, 0.001,
		"swap start does not snap ADS to hip")
	for i in 30:
		pivot.update_viewmodel(STEP, Vector2.ZERO, Vector2.ZERO, true, true)
	assert_lt(pivot.ads_weight, 0.2, "ADS decays during swap swing")
	pivot.ads_weight = 1.0
	pivot.start_melee(0.6)
	assert_almost_eq(pivot.ads_weight, 1.0, 0.001,
		"melee start does not snap ADS to hip")


func test_per_weapon_ads_distance() -> void:
	assert_lt(CodVmVariant.MOD_ADS_POS.z, 0.0,
		"CAR-15 ADS pulled back so the optic does not dominate")
	assert_lt(CodVmVariant.MOD_ADS_POS_PISTOL.z, 0.04,
		"pistol ADS pulled back from the old shared z=0.04")
	assert_true(CodVmVariant.MOD_ADS_POS.z
		< CodVmVariant.MOD_ADS_POS_PISTOL.z,
		"CAR-15 optic sits further than pistol sights")
	assert_almost_eq(CodVmVariant.MOD_ADS_POS.x, 0.0, 0.001,
		"CAR sight axis x on centre")
	assert_almost_eq(CodVmVariant.MOD_ADS_POS_PISTOL.x, 0.0, 0.001,
		"pistol sight axis x on centre")


func test_animated_swap_no_draw_clip_stack() -> void:
	var cam := Camera3D.new()
	add_child_autofree(cam)
	cam.current = true
	var variant := CodVmVariant.new()
	cam.add_child(variant)
	variant.setup(null, null, null, cam)
	variant.set_process(false)
	variant._pivot.set_process(false)
	variant._mod_rig.auto_advance = false
	variant._mod_rig.set_process(false)
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.AK))
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.MP5), true)
	assert_eq(variant.anim_state_name(), "SWAP", "swap owns anim state")
	for i in 90:
		variant._pivot.update_viewmodel(STEP, Vector2.ZERO,
			Vector2.ZERO, false, true)
		if variant._mod_rig.visible:
			variant._mod_rig.advance(STEP)
		variant.advance_anim(STEP)
		variant.apply_swap_left_release()
	assert_false(variant.is_swapping(), "swap swing finished")
	assert_eq(variant.anim_state_name(), "IDLE",
		"swap settles to idle, no stuck draw state")
	assert_ne(variant._mod_rig.current_clip(), "draw",
		"draw clip not stacked on the swap swing")
	assert_almost_eq(variant._pivot.ads_position.z,
		CodVmVariant.MOD_ADS_POS.z, 0.001, "CAR ADS distance equipped")

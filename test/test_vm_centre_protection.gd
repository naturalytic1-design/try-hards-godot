## Protected-centre / interruption / shader-FOV tests (Patrick
## guide): no non-ADS viewmodel animation sweeps the crosshair
## protected centre, hip sits lower-right with the muzzle +65 px
## right of centre at 1280x720, inspect/melee/reload/swap/draw
## interrupt each other with no stuck states, and the viewmodel
## shader FOV uniform is only rewritten when it changes while
## vm_screen_frac() projects with the CURRENT FOV.
## Pixel bounds for every animation are measured on rendered
## frames by tools/vm_centre_probe.gd; these tests pin the
## numeric contracts behind them.
extends GutTest

const STEP := 1.0 / 60.0


func _make_variant() -> Array:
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
	return [cam, variant]


func _step(variant: CodVmVariant, frames: int, aim := false) -> void:
	for i in frames:
		variant._pivot.update_viewmodel(STEP, Vector2.ZERO,
			Vector2.ZERO, aim, true)
		if variant._mod_rig.visible:
			variant._mod_rig.advance(STEP)
		variant.advance_anim(STEP)
		variant.apply_swap_left_release()


func test_protected_centre_and_hip_target_constants() -> void:
	var r := ViewmodelController.PROTECTED_CENTRE
	assert_almost_eq(r.position.x + r.size.x * 0.5, 0.5, 0.001,
		"protected centre centred on crosshair x")
	assert_true(r.has_point(Vector2(0.5, 0.5)),
		"crosshair inside protected centre")
	assert_almost_eq(ViewmodelController.HIP_ALIGNMENT_TARGET_PX,
		65.0, 0.001, "hip alignment target 65 px")


func test_stance_poses_relative_and_lower_right() -> void:
	var pivot := ViewmodelController.new()
	add_child_autofree(pivot)
	pivot.hip_position = CodVmVariant.MOD_HIP_POS
	pivot.hip_rotation_deg = CodVmVariant.MOD_HIP_ROT
	for stance in [ViewmodelController.StanceState.SPRINT,
			ViewmodelController.StanceState.TAC_SPRINT,
			ViewmodelController.StanceState.SLIDE,
			ViewmodelController.StanceState.CROUCH,
			ViewmodelController.StanceState.PRONE]:
		pivot.set_stance(stance)
		var t := pivot._stance_target()
		var pos: Vector3 = t[0]
		assert_true(pos.y <= pivot.hip_position.y + 0.011,
			"stance %d never raises gun above hip (y %.3f vs %.3f)"
			% [stance, pos.y, pivot.hip_position.y])
		assert_true(pos.x >= pivot.hip_position.x - 0.041,
			"stance %d stays right (x %.3f)" % [stance, pos.x])


func test_melee_swings_lower_right_and_returns_exactly() -> void:
	var pivot := ViewmodelController.new()
	add_child_autofree(pivot)
	pivot.hip_position = CodVmVariant.MOD_HIP_POS
	pivot.hip_rotation_deg = CodVmVariant.MOD_HIP_ROT
	pivot.update_viewmodel(STEP, Vector2.ZERO, Vector2.ZERO, false, true)
	var hip_pos := pivot.position
	pivot.start_melee(0.6)
	assert_true(pivot.is_melee(), "melee active")
	for i in 18: # mid-swing
		pivot.update_viewmodel(STEP, Vector2.ZERO, Vector2.ZERO, false, true)
	assert_true(pivot.position.x > hip_pos.x + 0.03,
		"melee dips RIGHT, not across centre (x %.3f)" % pivot.position.x)
	assert_true(pivot.position.y < hip_pos.y - 0.02,
		"melee dips DOWN (y %.3f)" % pivot.position.y)
	assert_true(pivot.rotation_degrees.y < pivot.hip_rotation_deg.y - 10.0,
		"muzzle swings right (yaw %.1f)" % pivot.rotation_degrees.y)
	for i in 30:
		pivot.update_viewmodel(STEP, Vector2.ZERO, Vector2.ZERO, false, true)
	assert_false(pivot.is_melee(), "melee ends, no stuck state")
	assert_almost_eq(pivot.position.x, hip_pos.x, 0.01,
		"melee returns to hip x")
	assert_almost_eq(pivot.position.y, hip_pos.y, 0.01,
		"melee returns to hip y")


func test_melee_and_guard_cancel_leave_no_offset() -> void:
	var pivot := ViewmodelController.new()
	add_child_autofree(pivot)
	pivot.hip_position = CodVmVariant.MOD_HIP_POS
	pivot.hip_rotation_deg = CodVmVariant.MOD_HIP_ROT
	pivot.update_viewmodel(STEP, Vector2.ZERO, Vector2.ZERO, false, true)
	var hip_pos := pivot.position
	pivot.start_melee(0.6)
	for i in 10:
		pivot.update_viewmodel(STEP, Vector2.ZERO, Vector2.ZERO, false, true)
	pivot.cancel_melee()
	pivot.update_viewmodel(STEP, Vector2.ZERO, Vector2.ZERO, false, true)
	assert_almost_eq(pivot.position.x, hip_pos.x, 0.01,
		"cancelled melee leaves no offset")
	pivot.start_centre_guard(Vector3(0.08, -0.06, 0), Vector3(0, -8, 5), 2.0)
	for i in 30:
		pivot.update_viewmodel(STEP, Vector2.ZERO, Vector2.ZERO, false, true)
	assert_true(pivot.position.x > hip_pos.x + 0.05,
		"guard shifts right during authored clip")
	pivot.cancel_centre_guard()
	pivot.update_viewmodel(STEP, Vector2.ZERO, Vector2.ZERO, false, true)
	assert_almost_eq(pivot.position.x, hip_pos.x, 0.01,
		"cancelled guard leaves no offset")
	# Swap cancels both.
	pivot.start_melee(0.6)
	pivot.start_swap(0.58)
	assert_false(pivot.is_melee(), "swap cancels melee")
	assert_false(pivot.is_centre_guard(), "swap cancels guard")


func test_interruption_matrix_no_stuck_states() -> void:
	var made := _make_variant()
	var variant: CodVmVariant = made[1]
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.MP5))
	_step(variant, 60) # draw expires
	assert_eq(variant.anim_state_name(), "IDLE", "draw settles to idle")
	# inspect -> reload interrupts
	variant.play_inspect()
	_step(variant, 30)
	assert_eq(variant.anim_state_name(), "INSPECT")
	variant.play_reload(2.3)
	assert_eq(variant.anim_state_name(), "RELOAD",
		"reload interrupts inspect")
	assert_eq(variant._mod_rig.current_clip(), "reload")
	# reload -> melee MASKS it (combat §3), reload keeps schedule
	_step(variant, 30)
	variant.play_melee(0.6)
	assert_eq(variant.anim_state_name(), "RELOAD",
		"melee masks reload, does not interrupt it")
	assert_true(variant._pivot.is_melee())
	assert_true(variant.is_melee_anim())
	_step(variant, 40) # melee over, reload still running
	assert_false(variant._pivot.is_melee(), "melee overlay ends")
	assert_eq(variant.anim_state_name(), "RELOAD",
		"state returns to reload, not idle")
	# inspect interrupts reload+melee cleanly
	variant.play_melee(0.6)
	_step(variant, 10)
	variant.play_inspect()
	assert_eq(variant.anim_state_name(), "INSPECT",
		"inspect interrupts melee")
	assert_false(variant._pivot.is_melee(), "melee offset cleared")
	# inspect -> swap interrupts, midpoint equips, draw settles
	_step(variant, 10)
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.AK), true)
	assert_eq(variant.anim_state_name(), "SWAP",
		"swap interrupts inspect")
	_step(variant, 90)
	assert_true(variant._using_ak, "swap midpoint equipped AK")
	assert_eq(variant.anim_state_name(), "IDLE",
		"swap+draw settle to idle, nothing stuck")
	assert_false(variant._pivot.is_swapping())
	assert_false(variant._pivot.is_centre_guard())
	# AK inspect arms the centre guard; reload interrupts it.
	variant.play_inspect()
	assert_eq(variant.anim_state_name(), "INSPECT")
	assert_true(variant._pivot.is_centre_guard(),
		"AK authored inspect guarded right/down")
	_step(variant, 30)
	variant.play_reload(2.3)
	assert_eq(variant.anim_state_name(), "RELOAD",
		"AK reload interrupts inspect")
	assert_true(variant._pivot.is_centre_guard(),
		"AK reload guarded")
	# cancel_reload settles clean.
	variant.cancel_reload()
	assert_eq(variant.anim_state_name(), "IDLE")
	assert_false(variant._pivot.is_centre_guard(),
		"guard cleared on cancel")
	# Every one-shot expires on its own timer.
	variant.play_inspect()
	_step(variant, 60 * 6)
	assert_eq(variant.anim_state_name(), "IDLE",
		"inspect expires to idle")
	variant.play_melee(0.6)
	_step(variant, 60)
	assert_eq(variant.anim_state_name(), "IDLE",
		"melee expires to idle")
	assert_false(variant._pivot.is_melee())


func test_shader_fov_written_only_when_changed() -> void:
	var cam := Camera3D.new()
	add_child_autofree(cam)
	var vm := TryHardsViewmodel.new()
	cam.add_child(vm)
	vm._camera = cam
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/viewmodel_fov.gdshader")
	vm._vm_shader_mats = [mat]
	vm._ads_blend = 0.0
	vm._update_fov(STEP)
	assert_almost_eq(float(mat.get_shader_parameter("fov")),
		TryHardsViewmodel.VM_FOV, 0.001, "hip FOV written once")
	# Sentinel: a second update at the same blend must NOT rewrite.
	mat.set_shader_parameter("fov", 12.5)
	vm._update_fov(STEP)
	assert_almost_eq(float(mat.get_shader_parameter("fov")), 12.5, 0.001,
		"unchanged FOV not rewritten")
	vm._ads_blend = 1.0
	vm._update_fov(STEP)
	assert_almost_eq(float(mat.get_shader_parameter("fov")),
		TryHardsViewmodel.VM_FOV_ADS, 0.001,
		"changed FOV (ADS) written")


func test_vm_screen_frac_uses_current_fov() -> void:
	var cam := Camera3D.new()
	add_child_autofree(cam)
	cam.current = true
	await wait_frames(2)
	var vm := TryHardsViewmodel.new()
	cam.add_child(vm)
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var pt := Vector3(0.1, -0.05, -0.5)
	for blend in [0.0, 0.5, 1.0]:
		vm._ads_blend = blend
		var fov := vm.current_vm_fov()
		var tan_half := tan(deg_to_rad(fov * 0.5))
		var aspect := size.x / size.y
		var want := Vector2(
			0.5 + (pt.x / -pt.z) / (tan_half * aspect) * 0.5,
			0.5 - (pt.y / -pt.z) / tan_half * 0.5)
		var got := vm.vm_screen_frac(cam, pt)
		assert_almost_eq(got.x, want.x, 0.0001,
			"blend %.1f projects with current FOV %.1f (x)" % [blend, fov])
		assert_almost_eq(got.y, want.y, 0.0001,
			"blend %.1f projects with current FOV %.1f (y)" % [blend, fov])
	assert_almost_eq(vm.current_vm_fov(),
		TryHardsViewmodel.VM_FOV_ADS, 0.001, "full ADS FOV")


func test_controller_vm_fov_current_and_gated() -> void:
	var made := _make_variant()
	var variant: CodVmVariant = made[1]
	var pivot := variant._pivot
	pivot.ads_weight = 0.0
	assert_almost_eq(pivot.current_vm_fov(), pivot.hip_viewmodel_fov,
		0.001, "hip VM FOV")
	pivot.ads_weight = 1.0
	assert_almost_eq(pivot.current_vm_fov(), pivot.ads_viewmodel_fov,
		0.001, "ADS VM FOV")


func test_hip_alignment_car15_muzzle_65px() -> void:
	var gun_root := Node3D.new()
	add_child_autofree(gun_root)
	gun_root.position = CodVmVariant.MOD_HIP_POS
	gun_root.rotation_degrees = CodVmVariant.MOD_HIP_ROT
	var rig := TryHardsFpvBsRig.new()
	rig.position = CodVmVariant.MOD_RIG_OFFSET
	gun_root.add_child(rig)
	rig.auto_advance = false
	rig.set_process(false)
	rig.force_clip("idle")
	for i in 10:
		rig.advance(STEP)
	await get_tree().physics_frame
	await get_tree().physics_frame
	rig.advance(0.0)
	var tan_half := tan(deg_to_rad(56.0 * 0.5))
	var fracs := {}
	for hp in ["HP_tip", "HP_barrel_base", "HP_sight_front"]:
		var w: Vector3 = rig.hardpoints[hp].global_position
		fracs[hp] = Vector2(
			0.5 + (w.x / -w.z) / (tan_half * 16.0 / 9.0) * 0.5,
			0.5 - (w.y / -w.z) / tan_half * 0.5)
	var tip_px: Vector2 = fracs["HP_tip"] * Vector2(1280, 720)
	var off := tip_px - Vector2(640, 360)
	assert_almost_eq(off.x, ViewmodelController.HIP_ALIGNMENT_TARGET_PX,
		14.0, "CAR-15 hip muzzle +65 px right of centre (got %.1f)" % off.x)
	assert_true(off.y > 20.0,
		"hip muzzle below centre (got %.1f px)" % off.y)
	var a: Vector2 = fracs["HP_barrel_base"] * Vector2(1280, 720)
	var bore_dist: float = absf((tip_px - a).cross(Vector2(640, 360) - a)) \
		/ (tip_px - a).length()
	assert_lt(bore_dist, 10.0,
		"hip bore line through crosshair (%.1f px)" % bore_dist)
	# Sight stays out of the protected centre at hip.
	assert_false(ViewmodelController.PROTECTED_CENTRE.has_point(
		fracs["HP_sight_front"]), "hip front sight outside protected centre")
	assert_false(ViewmodelController.PROTECTED_CENTRE.has_point(
		fracs["HP_tip"]), "hip muzzle outside protected centre")

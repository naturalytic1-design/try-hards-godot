## Anim-stack tune tests (Patrick 2026-12-17): layered stack —
## base locomotion + upper-body OneShots + additive springs/breathing
## + hand/foot IK + viewmodel sway. Reload clip untouched (policy
## only: feet plant, left hand releases — existing suites cover it).
extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

var _floor: StaticBody3D

func before_each() -> void:
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	_floor.add_child(shape)
	add_child_autofree(_floor)

func _make_anim() -> CharacterAnimation:
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	anim.anim_tree.process_callback = AnimationTree.ANIMATION_PROCESS_PHYSICS
	return anim

func _drive(anim: CharacterAnimation, frames: int, speed := 0.0,
		state := CharacterAnimation.RemoteState.IDLE, ads := false) -> void:
	for i in frames:
		anim.drive_remote(speed, state, ads)
		await get_tree().physics_frame

func test_recoil_spring_recovers_with_undershoot() -> void:
	var anim := _make_anim()
	await _drive(anim, 10)
	anim.play_fire()
	assert_almost_eq(anim.additive_driver.recoil(), 1.0, 0.01, "kick spikes full")
	var min_recoil := 1.0
	for i in 30: # 0.5 s at 60 Hz
		anim.additive_driver.tick(1.0 / 60.0)
		min_recoil = minf(min_recoil, anim.additive_driver.recoil())
	print("[STACK] recoil spring min %.3f final %.3f" % [min_recoil, anim.additive_driver.recoil()])
	assert_lt(min_recoil, -0.01, "spring undershoots into recovery dip (not linear stop)")
	assert_almost_eq(anim.additive_driver.recoil(), 0.0, 0.01, "settles to zero")

func test_breathing_idle_full_sprint_suppressed() -> void:
	var anim := _make_anim()
	await _drive(anim, 90) # 1.5 s idle: weight eases in
	var idle_w: float = anim.additive_driver.breathing_weight()
	await _drive(anim, 90, 7.0, CharacterAnimation.RemoteState.MOVE)
	var sprint_w: float = anim.additive_driver.breathing_weight()
	print("[STACK] breath weight idle %.2f sprint %.2f" % [idle_w, sprint_w])
	assert_gt(idle_w, 0.8, "idle breathing on")
	assert_lt(sprint_w, 0.3, "sprint suppresses breathing")

func test_foot_ik_plants_on_slope() -> void:
	# Side slope rising +X at 20 deg, surface y=0.355 at x=0.
	var ramp := StaticBody3D.new()
	var rshape := CollisionShape3D.new()
	var rbox := BoxShape3D.new()
	rbox.size = Vector3(3.0, 0.1, 3.0)
	rshape.shape = rbox
	ramp.add_child(rshape)
	ramp.position = Vector3(0, 0.305, 0)
	ramp.rotation_degrees.z = 20.0
	add_child_autofree(ramp)
	var anim := _make_anim()
	anim.position = Vector3(0, 0.355, 0)
	await _drive(anim, 60)
	assert_not_null(anim.foot_ik_driver, "foot IK built")
	assert_gt(anim.foot_ik_driver.weight(), 0.9, "idle foot IK weight full")
	anim.pump_modifiers()
	var corr: Vector2 = anim.foot_ik_driver.last_correction()
	var foot_l_y: float = (anim.skeleton.global_transform
		* anim.skeleton.get_bone_global_pose(anim.skeleton.find_bone("foot_l")).origin).y
	var foot_r_y: float = (anim.skeleton.global_transform
		* anim.skeleton.get_bone_global_pose(anim.skeleton.find_bone("foot_r")).origin).y
	print("[STACK] slope correction l %.3f r %.3f foot_y l %.3f r %.3f" % [
		corr.x, corr.y, foot_l_y, foot_r_y])
	assert_true(absf(corr.x) > 0.01 or absf(corr.y) > 0.01,
		"foot IK corrected at least one ankle on the slope")
	# Uphill/downhill ankles must differ (planted on slope, not level).
	assert_gt(absf(foot_l_y - foot_r_y), 0.02, "ankles follow slope height difference")

func test_foot_ik_off_in_slide() -> void:
	var anim := _make_anim()
	await _drive(anim, 30, 5.5, CharacterAnimation.RemoteState.MOVE)
	await _drive(anim, 45, 5.0, CharacterAnimation.RemoteState.SLIDE)
	print("[STACK] slide foot IK weight %.3f" % anim.foot_ik_driver.weight())
	assert_lt(anim.foot_ik_driver.weight(), 0.1, "slide owns legs: foot IK off")

func test_viewmodel_breathing_and_ads_spring() -> void:
	var vm := ViewmodelController.new()
	add_child_autofree(vm)
	vm.hip_position = Vector3(0.13, -0.21, -0.24)
	var ys: Array[float] = []
	for i in 120: # 2 s idle at 60 Hz
		vm.update_viewmodel(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, false, true)
		ys.append(vm.position.y)
	var lo: float = ys.min()
	var hi: float = ys.max()
	print("[STACK] viewmodel breath y range %.5f m" % (hi - lo))
	assert_gt(hi - lo, 0.0005, "gun breathes at idle")
	assert_lt(hi - lo, 0.01, "breathing stays subtle (bore line safe)")
	for i in 60:
		vm.update_viewmodel(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, true, true)
	assert_gt(vm.ads_weight, 0.95, "ADS spring arrives")
	for i in 60:
		vm.update_viewmodel(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, false, true)
	assert_lt(vm.ads_weight, 0.05, "ADS spring releases")

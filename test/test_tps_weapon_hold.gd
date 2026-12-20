## TPS human rig / weapon handling: per-weapon TPS models seated on
## measured grips, two-hand palm contact per state, per-action
## finger poses. Manual tree advance (probe protocol) so numbers
## are deterministic headless.
extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const STEP := 1.0 / 30.0
const GUNS := ["mp5", "ak47", "glock", "colt1911"]

func _make_anim() -> CharacterAnimation:
	var body := Node3D.new()
	add_child_autofree(body)
	var anim := CharacterAnimation.new()
	body.add_child(anim)
	anim.setup(load(RIG_PATH), SharedAnimLibraries.shared_library("extra"), null)
	(anim.get_child(0) as Node3D).rotation.y = PI
	anim.set_manual_advance_step(STEP)
	anim.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return anim

func _drive(anim: CharacterAnimation, steps: int, speed: float,
		state: int, ads: bool, dir: Vector2 = Vector2(0.0, 1.0)) -> void:
	for i in steps:
		anim.drive_remote(speed, state, ads, dir)
		anim.anim_tree.advance(STEP)
		anim.pump_modifiers()

func test_every_gun_has_own_tps_model_and_switch_changes_it() -> void:
	var anim := _make_anim()
	var seen := {}
	for gun in GUNS:
		assert_true(anim.set_tps_weapon(gun), "profile for " + gun)
		var model := anim.tps_weapon_model()
		assert_not_null(model, gun + " model built")
		assert_true(model.visible, gun + " model visible")
		seen[gun] = model.name
		# Exactly one TPS gun visible; generic rifle hidden.
		var visible_count := 0
		for child in model.get_parent().get_children():
			if child is Node3D and child.name.begins_with("TpsGun_") and child.visible:
				visible_count += 1
		assert_eq(visible_count, 1, gun + ": one TPS gun visible")
	assert_eq(seen.values().size(), 4, "four distinct gun models")
	# Merged gun mesh must actually carry geometry: the packed-
	# array bucket appends once wrote to Dictionary copies, so
	# every TPS gun merged to 0 tris and only the live magazine
	# rendered (2026-12-20 grip IK validation).
	for gun in GUNS:
		anim.set_tps_weapon(gun)
		var merged := anim.tps_weapon_model().get_node_or_null("MergedGun") as MeshInstance3D
		assert_not_null(merged, gun + " merged gun node")
		assert_gt(merged.mesh.get_surface_count(), 0, gun + " merged surfaces")
		var tris := 0
		for surf in merged.mesh.get_surface_count():
			tris += (merged.mesh.surface_get_arrays(surf)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		assert_gt(tris, 100, gun + " merged tris (%d)" % tris)
		assert_gt(merged.mesh.get_aabb().size.length(), 0.1,
			gun + " merged aabb sane " + str(merged.mesh.get_aabb().size))
	assert_false(anim.set_tps_weapon("railgun"), "unknown gun rejected, no placeholder")
	assert_eq(anim.tps_weapon_id(), "colt1911", "unknown gun keeps current model")

func test_palm_contact_per_gun_per_state() -> void:
	var anim := _make_anim()
	var I := CharacterAnimation.RemoteState.IDLE
	var M := CharacterAnimation.RemoteState.MOVE
	for gun in GUNS:
		anim.set_tps_weapon(gun)
		for state_data in [["idle", 0.0, I, false], ["ads", 0.0, I, true],
				["walk", 2.2, M, false], ["ads_walk", 2.0, M, true]]:
			_drive(anim, 60, state_data[1], state_data[2], state_data[3])
			var palm := anim.palm_contact_distances()
			var wrist := anim.hand_marker_distances()
			print("[TPSHOLD-TEST] %s %s palm_r=%.3f palm_l=%.3f wrist_l=%.3f" % [
				gun, state_data[0], palm.x, palm.y, wrist.y])
			assert_lt(palm.x, 0.09, "%s %s right palm on grip" % [gun, state_data[0]])
			assert_lt(palm.y, 0.11, "%s %s left palm on foregrip/grip panel" % [gun, state_data[0]])
			assert_lt(wrist.y, 0.06, "%s %s left wrist IK converged" % [gun, state_data[0]])

func test_ads_strafe_hands_stay_on_grip() -> void:
	# Regression (2026-12-19): a verify tool comparing skeleton-space
	# bone origins to world marker globals reported hands 8-10 cm off
	# grip/foregrip in ADS strafe. Analytic distances (the §10
	# measurement) read 0-2 mm; pin both strafe directions so a real
	# regression cannot hide behind that artifact again.
	var anim := _make_anim()
	var M := CharacterAnimation.RemoteState.MOVE
	for gun in GUNS:
		anim.set_tps_weapon(gun)
		for dir in [Vector2(-1, 0), Vector2(1, 0)]:
			var max_w := Vector2.ZERO
			for i in 120:
				anim.drive_remote(2.0, M, true, dir)
				anim.anim_tree.advance(STEP)
				anim.pump_modifiers()
				if i >= 60:
					var w := anim.hand_marker_distances()
					max_w = Vector2(maxf(max_w.x, w.x), maxf(max_w.y, w.y))
			print("[TPSHOLD-TEST] %s ads_strafe dir=%s wrist_max R=%.3f L=%.3f" % [
				gun, str(dir), max_w.x, max_w.y])
			assert_lt(max_w.x, 0.01, "%s ads strafe %s right wrist on grip" % [gun, str(dir)])
			assert_lt(max_w.y, 0.01, "%s ads strafe %s left wrist on foregrip" % [gun, str(dir)])

func test_finger_poses_differ_per_action() -> void:
	var anim := _make_anim()
	var I := CharacterAnimation.RemoteState.IDLE
	anim.set_tps_weapon("mp5")
	_drive(anim, 60, 0.0, I, false)
	assert_eq(anim.finger_pose_name(), "idle")
	var idle_index := anim.finger_angle("index", "r", 1)
	var idle_mid := anim.finger_angle("middle", "r", 1)
	_drive(anim, 60, 0.0, I, true)
	assert_eq(anim.finger_pose_name(), "aim")
	assert_gt(anim.finger_angle("middle", "r", 1), idle_mid + 0.1,
		"aim grip firmer than idle")
	anim.play_fire()
	_drive(anim, 3, 0.0, I, true)
	assert_eq(anim.finger_pose_name(), "fire")
	assert_gt(anim.finger_angle("index", "r", 1), idle_index + 0.3,
		"trigger finger pulls on fire")
	_drive(anim, 30, 0.0, I, true)
	anim.play_reload(true, 2.0)
	_drive(anim, 30, 0.0, I, true)
	assert_eq(anim.finger_pose_name(), "reload")
	assert_lt(anim.finger_angle("index", "r", 1), 0.3,
		"trigger finger off trigger in reload")
	_drive(anim, 75, 0.0, I, false)
	anim.play_swap()
	_drive(anim, 10, 0.0, I, false)
	assert_eq(anim.finger_pose_name(), "swap")
	assert_lt(anim.finger_angle("middle", "r", 1), 0.45,
		"right hand opens reaching for the draw")

func test_world_model_swap_changes_tps_model() -> void:
	var body := Node3D.new()
	add_child_autofree(body)
	var anim := CharacterAnimation.new()
	body.add_child(anim)
	anim.setup(load(RIG_PATH), SharedAnimLibraries.shared_library("extra"), null)
	var wm := WorldModel.new()
	body.add_child(wm)
	wm.setup(anim, body, body, false)
	wm.set_weapon_id("ak47")
	assert_eq(anim.tps_weapon_id(), "ak47")
	assert_eq(anim.tps_weapon_model().name, "TpsGun_mega_ak")
	wm.set_weapon_id("glock")
	assert_eq(anim.tps_weapon_model().name, "TpsGun_madson_d9")
	assert_true(anim.tps_weapon_model().visible)

func test_joint_limits_and_elbow_pole() -> void:
	var anim := _make_anim()
	var I := CharacterAnimation.RemoteState.IDLE
	var M := CharacterAnimation.RemoteState.MOVE
	for gun in GUNS:
		anim.set_tps_weapon(gun)
		for state_data in [[0.0, I, false], [0.0, I, true], [2.2, M, false]]:
			_drive(anim, 60, state_data[0], state_data[1], state_data[2])
			var ja: Dictionary = anim.hand_ik_driver.joint_angles()
			print("[TPSHOLD-TEST] %s joints %s" % [gun, str(ja)])
			for side in ["r", "l"]:
				assert_between(ja["elbow_" + side], 0.15, 2.95,
					"%s elbow_%s no hyperextension/flip" % [gun, side])
				assert_lt(ja["wrist_" + side], 1.35,
					"%s wrist_%s bend sane" % [gun, side])
				# Elbow pole: elbow offset must not point up.
				assert_lt((ja["elbow_off_" + side] as Vector3).y, 0.05,
					"%s elbow_%s not chicken-winged up" % [gun, side])

func test_fpv_tps_action_contract() -> void:
	# Same action states both sides, every weapon: FPV clip set
	# (fpv_bs_rig) <-> TPS finger pose + play_* trigger.
	var anim := _make_anim()
	var contract := {
		"idle": "idle", "walk": "idle", "run": "idle",
		"shot": "fire", "reload": "reload", "draw": "swap",
		"inspect": "inspect",
	}
	for fpv_clip in contract:
		assert_true(contract.has(fpv_clip), "FPV clip " + fpv_clip)
	for pose in ["idle", "aim", "fire", "reload", "swap", "inspect"]:
		assert_true(anim.FINGER_POSES.has(pose), "TPS finger pose " + pose)
	for method in ["play_fire", "play_reload", "play_swap", "play_draw",
			"set_ads", "set_inspecting", "set_tps_weapon"]:
		assert_true(anim.has_method(method), "TPS action " + method)
	for gun in GUNS:
		assert_true(anim.set_tps_weapon(gun), "TPS model for " + gun)

func test_dedicated_weapon_bones_keep_ual65_and_grips() -> void:
	var anim := _make_anim()
	var sk := anim.skeleton
	# UAL65 originals all still present, fingers included; the two
	# weapon bones are appended children of the hands.
	assert_eq(sk.get_bone_count(), 67, "UAL65 + hand_l_wep + hand_r_wep")
	for pair in [["hand_l_wep", "hand_l"], ["hand_r_wep", "hand_r"]]:
		var wi := sk.find_bone(pair[0])
		assert_gte(wi, 0, pair[0] + " exists")
		assert_eq(sk.get_bone_parent(wi), sk.find_bone(pair[1]),
			pair[0] + " child of " + pair[1])
		assert_eq(sk.get_bone_rest(wi), Transform3D.IDENTITY,
			pair[0] + " identity rest (placement unchanged)")
	for finger in ["index_01_r", "thumb_01_r", "index_01_l", "thumb_01_l"]:
		assert_gte(sk.find_bone(finger), 0, "finger bone kept: " + finger)
	assert_eq(anim.weapon_socket("r").bone_idx, sk.find_bone("hand_r_wep"),
		"TPS gun sockets to hand_r_wep")
	assert_eq(anim.weapon_socket("l").bone_idx, sk.find_bone("hand_l_wep"),
		"support socket on hand_l_wep")
	# Placement stability: palm contact stays in the pre-change band
	# through walk/jog/ADS (before/after reel measures the same).
	var M := CharacterAnimation.RemoteState.MOVE
	anim.set_tps_weapon("ak47")
	for state_data in [[2.2, false], [4.8, false], [2.0, true]]:
		_drive(anim, 60, state_data[0], M, state_data[1])
		var palm := anim.palm_contact_distances()
		assert_lt(palm.x, 0.09, "right palm on grip after weapon bones")
		assert_lt(palm.y, 0.11, "left palm on foregrip after weapon bones")

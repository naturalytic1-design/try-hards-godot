## FPV rebuild tests — BS-architecture viewmodel rig (2026-12-11).
## Patrick's verdict on the SMG-direct FPV ("hands twisted gun not
## properly holding") drove this: DJMaesen arms (hands children of
## forearms) + CAR-15 part rigs + hardpoints + blend-ratio left-hand
## IK, arm chain solved with the hand. These tests pin the measured
## targets: hand distances per state, blend 1 -> 0 -> 1 across the
## reload with the mag seating at clip fraction 0.80, hip muzzle
## band + barrel line, ADS sight centre.
extends GutTest

const STEP := 1.0 / 60.0


func _make_rig() -> Array:
	var gun_root := Node3D.new()
	add_child_autofree(gun_root)
	gun_root.position = CodVmVariant.MOD_HIP_POS
	gun_root.rotation_degrees = CodVmVariant.MOD_HIP_ROT
	var rig := TryHardsFpvBsRig.new()
	rig.position = CodVmVariant.MOD_RIG_OFFSET
	gun_root.add_child(rig)
	rig.auto_advance = false
	rig.set_process(false)
	return [gun_root, rig]


func _step(rig: TryHardsFpvBsRig, frames: int) -> void:
	for i in frames:
		rig.advance(STEP)


## SkeletonIK/BoneAttachment global transforms settle on physics
## frames; manual advance alone leaves them a frame behind.
func _settle(rig: TryHardsFpvBsRig) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	rig.advance(0.0)


func _vm_frac(world_pos: Vector3, fov := 56.0) -> Vector2:
	# Current viewmodel FOVs: hip 56, ADS 45 (controller).
	var tan_half := tan(deg_to_rad(fov * 0.5))
	var aspect := 1280.0 / 720.0
	return Vector2(
		0.5 + (world_pos.x / -world_pos.z) / (tan_half * aspect) * 0.5,
		0.5 - (world_pos.y / -world_pos.z) / tan_half * 0.5)


func test_rig_builds_with_part_rigs_and_hardpoints() -> void:
	var made := _make_rig()
	var rig: TryHardsFpvBsRig = made[1]
	assert_true(rig.active, "BS rig builds (arms + CAR-15 part rigs load)")
	for hp in ["HP_gun", "HP_Hand_Left_IK", "HP_tip", "HP_mag",
			"HP_sight", "HP_sight_front", "HP_eject", "HP_barrel_base"]:
		assert_true(rig.hardpoints.has(hp), "hardpoint %s exists" % hp)
	assert_not_null(rig.part_mag, "mag part rig exists")
	assert_not_null(rig.part_charge, "charge part rig exists")
	for clip in ["idle", "walk", "run", "shot", "reload",
			"reload_full", "draw", "inspect"]:
		assert_gt(rig.clip_length(clip), 0.0, "clip %s authored" % clip)
	# Grip diagnostic hierarchy: weapon on right hand bone via
	# BoneAttachment3D + WeaponGripOffset; SkeletonIK3D both arms
	# with exact DJMaesen bone names.
	assert_eq(rig.weapon_attachment.bone_name, "hand_r_wep",
		"weapon attached to dedicated right weapon bone")
	assert_eq(rig.left_weapon_socket.bone_name, "hand_l_wep",
		"support socket on dedicated left weapon bone")
	for pair in [["hand_l_wep", "L_wrist_04"], ["hand_r_wep", "R_wrist_027"]]:
		var wi := rig.skeleton.find_bone(pair[0])
		assert_gte(wi, 0, pair[0] + " exists")
		assert_eq(rig.skeleton.get_bone_parent(wi),
			rig.skeleton.find_bone(pair[1]), pair[0] + " child of wrist")
		assert_eq(rig.skeleton.get_bone_rest(wi), Transform3D.IDENTITY,
			pair[0] + " identity rest (grip unchanged)")
	assert_eq(rig.weapon_grip_offset.get_parent(), rig.weapon_attachment,
		"WeaponGripOffset under BoneAttachment3D")
	assert_eq(rig.gun_parts.get_parent(), rig.weapon_grip_offset,
		"GunParts under WeaponGripOffset")
	assert_eq(rig.left_arm_ik.root_bone, "L_arm_02", "left IK root")
	assert_eq(rig.left_arm_ik.tip_bone, "L_wrist_04", "left IK tip")
	assert_eq(rig.right_arm_ik.root_bone, "R_arm_025", "right IK root")
	assert_eq(rig.right_arm_ik.tip_bone, "R_wrist_027", "right IK tip")
	assert_eq(rig.left_hand_grip_marker.get_parent(), rig.gun_parts,
		"LeftHandGripMarker on the gun (handguard)")


func test_hands_on_grips_idle_walk_run() -> void:
	var made := _make_rig()
	var rig: TryHardsFpvBsRig = made[1]
	for clip in ["idle", "walk", "run"]:
		rig.force_clip(clip)
		_step(rig, 30)
		var d := rig.hand_distances()
		assert_lt(d.x, 0.01, "%s: right wrist on grip target (%.4f m)" % [clip, d.x])
		assert_lt(d.y, 0.01, "%s: left wrist on foregrip target (%.4f m)" % [clip, d.y])
		assert_almost_eq(rig.left_blend(), 1.0, 0.01,
			"%s: left IK blend ratio 1.0 on foregrip" % clip)


func test_tactical_reload_hand_contacts_and_follows_magazine() -> void:
	var made := _make_rig()
	var rig: TryHardsFpvBsRig = made[1]
	# Phase 3: support blend 0 alone is NOT success. The magazine
	# interaction weight must be active, palm must be on the moving
	# magazine target, and rendered mesh must contact the magazine.
	rig.force_clip("reload", 1.0 / 2.3)
	_step(rig, int(2.3 * 0.24 * 60.0)) # contact before mag moves
	var w := rig.interaction_weights()
	assert_gt(w["left_magazine"], 0.95,
		"tactical: magazine interaction weight active at contact")
	assert_lt(w["left_support"], 0.05,
		"tactical: support weight released at magazine contact")
	assert_lt(rig.mag_offset.length(), 0.002,
		"tactical: magazine has not moved before hand contact")
	assert_lt(rig.palm_error_to("L", "left_magazine"), 0.005,
		"tactical: left palm on magazine target at contact")
	var palm_at_contact := rig.palm_rig_pos("L")
	var target_at_contact: Vector3 = rig.interaction_targets()["left_magazine"]
	_step(rig, int(2.3 * 0.30 * 60.0)) # fraction 0.54, mag out
	w = rig.interaction_weights()
	assert_gt(w["left_magazine"], 0.95,
		"tactical: magazine weight stays active while mag is out")
	assert_gt(w["right_grip"], 0.95,
		"tactical: right hand keeps pistol grip")
	assert_gt(rig.mag_offset.length(), 0.12,
		"tactical: magazine actually removed")
	assert_lt(rig.palm_error_to("L", "left_magazine"), 0.005,
		"tactical: left palm follows moving magazine")
	var hand_move := rig.palm_rig_pos("L") - palm_at_contact
	var target_move: Vector3 = rig.interaction_targets()["left_magazine"] - target_at_contact
	assert_lt(hand_move.distance_to(target_move), 0.012,
		"tactical: hand displacement matches magazine displacement")
	await _settle(rig)
	var mesh := rig.mesh_contact_metrics()
	assert_true(mesh["L_palm->magazine"]["available"],
		"tactical: magazine mesh metrics available")
	assert_lt(mesh["L_palm->magazine"]["min_m"], 0.004,
		"tactical: rendered left palm mesh contacts magazine")
	assert_gt(mesh["L_palm->magazine"]["patch_5mm"], 9,
		"tactical: rendered palm contact patch on magazine")
	assert_gt(mesh["L_palm->handguard"]["min_m"], 0.015,
		"tactical: left hand actually left handguard")
	_step(rig, int(2.3 * 0.50 * 60.0) + 30) # past end: idle/support
	w = rig.interaction_weights()
	assert_gt(w["left_support"], 0.95,
		"tactical: left hand returns to support")
	assert_almost_eq(rig.mag_offset.length(), 0.0, 0.002,
		"tactical: magazine seated at end")


func test_hip_pose_measurements() -> void:
	var made := _make_rig()
	var rig: TryHardsFpvBsRig = made[1]
	rig.force_clip("idle")
	_step(rig, 10)
	await _settle(rig)
	var tip: Vector3 = rig.hardpoints["HP_tip"].global_position
	var frac := _vm_frac(tip)
	# Hip idle (Patrick 2026-12-13 01:26): lowered pivot
	# (0.10,-0.18,-0.16) rot (3,4,-2.5), barrel forward toward
	# crosshair, gun lower-right, stock past bottom-right.
	assert_between(frac.x, 0.52, 0.62, "hip muzzle x right of centre (%.3f)" % frac.x)
	assert_between(frac.y, 0.52, 0.62, "hip muzzle y below centre (%.3f)" % frac.y)
	var a := _vm_frac(rig.hardpoints["HP_barrel_base"].global_position) * Vector2(1280, 720)
	var b := frac * Vector2(1280, 720)
	var dist: float = absf((b - a).cross(Vector2(640, 360) - a)) / (b - a).length()
	assert_lt(dist, 5.0, "hip barrel line through crosshair (%.1f px)" % dist)


func test_ads_sight_centre() -> void:
	var made := _make_rig()
	var gun_root: Node3D = made[0]
	var rig: TryHardsFpvBsRig = made[1]
	gun_root.position = CodVmVariant.MOD_ADS_POS
	gun_root.rotation = Vector3.ZERO
	rig.force_clip("idle")
	_step(rig, 10)
	await _settle(rig)
	var frac := _vm_frac(rig.hardpoints["HP_sight"].global_position, 45.0)
	assert_almost_eq(frac.x, 0.5, 0.01, "ADS sight centred x (%.3f)" % frac.x)
	assert_almost_eq(frac.y, 0.5, 0.01, "ADS sight centred y (%.3f)" % frac.y)
	var tip_frac := _vm_frac(rig.hardpoints["HP_tip"].global_position, 45.0)
	assert_gt(tip_frac.y, 0.5, "ADS gun low: muzzle below centre (%.3f)" % tip_frac.y)


## 2026-12-12 targeted repair: palm contact (not wrist distance),
## index at trigger, measured hardpoints, empty-reload rack.
func test_palm_contact_and_index_at_trigger() -> void:
	var made := _make_rig()
	var rig: TryHardsFpvBsRig = made[1]
	for clip in ["idle", "walk", "run"]:
		rig.force_clip(clip)
		_step(rig, 30)
		await _settle(rig)
		var palm := rig.palm_contact_errors()
		assert_lt(palm.x, 0.005, "%s: right palm on grip contact (%.4f m)" % [clip, palm.x])
		assert_lt(palm.y, 0.005, "%s: left palm on handguard contact (%.4f m)" % [clip, palm.y])
		var gun_xf := Transform3D(Basis.from_euler(rig.clip_rot), rig.clip_pos)
		var d := rig.fingertip_distance("R", "point", gun_xf * TryHardsFpvBsRig.HP_TRIGGER)
		assert_lt(d, 0.05, "%s: right index bone near trigger; mesh contact gated in validator (%.3f m)" % [clip, d])


func test_hardpoints_measured_from_car15() -> void:
	# Measured CAR-15 geometry (tools/fpv_car15_measure.gd): muzzle
	# z=-0.505 bore y=0.098, optic axis y=0.175, mag centre z=-0.084.
	assert_almost_eq(TryHardsFpvBsRig.HP_TIP.z, -0.505, 0.005, "HP_tip at measured muzzle")
	assert_almost_eq(TryHardsFpvBsRig.HP_TIP.y, 0.098, 0.005, "HP_tip on bore axis")
	assert_almost_eq(TryHardsFpvBsRig.HP_SIGHT.y, 0.175, 0.005, "HP_sight on optic axis")
	assert_almost_eq(TryHardsFpvBsRig.HP_MAG.z, -0.084, 0.005, "HP_mag at magazine centre")
	assert_lt(TryHardsFpvBsRig.MAG_REMOVE_DIR.y, -0.9, "mag removal direction is down")
	assert_lt(TryHardsFpvBsRig.MAG_REMOVE_DIR.z, 0.0, "mag removal direction is forward")


func test_empty_reload_left_mag_right_hand_racks_charging_handle() -> void:
	var made := _make_rig()
	var rig: TryHardsFpvBsRig = made[1]
	# Patrick Phase 3 refinement: LEFT hand does magazine, RIGHT hand
	# operates charging handle. Blend existence alone is not success.
	rig.force_clip("reload_full", 1.0 / 2.8)
	_step(rig, int(2.8 * 0.48 * 60.0)) # magazine out
	var w := rig.interaction_weights()
	assert_gt(w["left_magazine"], 0.95,
		"empty: left magazine weight active with mag out")
	assert_gt(rig.mag_offset.length(), 0.12,
		"empty: magazine actually removed")
	assert_lt(rig.palm_error_to("L", "left_magazine"), 0.005,
		"empty: left palm follows magazine")
	_step(rig, int(2.8 * 0.39 * 60.0)) # fraction 0.87, charge contact
	w = rig.interaction_weights()
	assert_gt(w["left_support"], 0.95,
		"empty: left hand back supporting handguard before rack")
	assert_gt(w["right_charge"], 0.95,
		"empty: RIGHT charge weight active at contact")
	assert_lt(w["right_grip"], 0.05,
		"empty: right grip released for rack")
	assert_lt(rig.charge_offset.length(), 0.002,
		"empty: charging handle has not moved before hand contact")
	assert_lt(rig.palm_error_to("R", "right_charge"), 0.005,
		"empty: right palm on charging-handle target")
	var palm_at_contact := rig.palm_rig_pos("R")
	var target_at_contact: Vector3 = rig.interaction_targets()["right_charge"]
	_step(rig, int(2.8 * 0.055 * 60.0)) # fraction ~0.925, pulled
	w = rig.interaction_weights()
	assert_gt(w["right_charge"], 0.95,
		"empty: right charge weight stays active while pulled")
	assert_gt(rig.charge_offset.z, 0.045,
		"empty: charging handle actually pulled rearward")
	assert_lt(rig.palm_error_to("R", "right_charge"), 0.005,
		"empty: right palm follows charging handle")
	var hand_move := rig.palm_rig_pos("R") - palm_at_contact
	var target_move: Vector3 = rig.interaction_targets()["right_charge"] - target_at_contact
	assert_lt(hand_move.distance_to(target_move), 0.012,
		"empty: hand displacement matches charging-handle displacement")
	await _settle(rig)
	var mesh := rig.mesh_contact_metrics()
	assert_lt(mesh["R_palm->charge"]["min_m"], 0.004,
		"empty: rendered right palm mesh contacts charging handle")
	assert_gt(mesh["R_palm->charge"]["patch_5mm"], 9,
		"empty: rendered palm contact patch on charging handle")
	_step(rig, 60) # past end: grip/support restored
	w = rig.interaction_weights()
	assert_gt(w["right_grip"], 0.95,
		"empty: right hand returns to pistol grip")
	assert_gt(w["left_support"], 0.95,
		"empty: left hand returns to support")
	assert_almost_eq(rig.mag_offset.length(), 0.0, 0.002,
		"empty: magazine seated")
	assert_almost_eq(rig.charge_offset.length(), 0.0, 0.002,
		"empty: charging handle returned")

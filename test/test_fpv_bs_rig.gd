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
	gun_root.position = TryHardsViewmodel.HIP_POS
	gun_root.rotation = TryHardsViewmodel.HIP_ROT_EULER
	var rig := TryHardsFpvBsRig.new()
	gun_root.add_child(rig)
	return [gun_root, rig]


func _step(rig: TryHardsFpvBsRig, frames: int) -> void:
	for i in frames:
		rig.advance(STEP)


func _vm_frac(world_pos: Vector3) -> Vector2:
	var tan_half := tan(deg_to_rad(TryHardsViewmodel.VM_FOV * 0.5))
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


func test_reload_blend_drops_and_mag_seats() -> void:
	var made := _make_rig()
	var rig: TryHardsFpvBsRig = made[1]
	# Normalized 1.0 s clip rescaled to a 2.3 s GunData reload.
	rig.force_clip("reload", 1.0 / 2.3)
	_step(rig, 69) # 1.15 s = clip fraction 0.50, mag out
	assert_almost_eq(rig.left_blend(), 0.0, 0.01,
		"mid-reload left IK blend ratio is 0 (hand on mag)")
	assert_lt(rig.mag_offset.y, -0.08,
		"mid-reload mag part is out of the well (offset y %.3f)" % rig.mag_offset.y)
	var d := rig.hand_distances()
	assert_lt(d.x, 0.01, "mid-reload right hand still rides the grip")
	_step(rig, 75) # past 2.3 s: clip done, back to idle
	assert_almost_eq(rig.left_blend(), 1.0, 0.01,
		"after reload blend ratio returns to 1.0")
	assert_almost_eq(rig.mag_offset.length(), 0.0, 0.01,
		"after reload mag is seated (offset zero)")
	var d2 := rig.hand_distances()
	assert_lt(d2.y, 0.01, "after reload left hand back on foregrip")


func test_hip_pose_measurements() -> void:
	var made := _make_rig()
	var rig: TryHardsFpvBsRig = made[1]
	rig.force_clip("idle")
	_step(rig, 10)
	var tip: Vector3 = rig.hardpoints["HP_tip"].global_position
	var frac := _vm_frac(tip)
	assert_between(frac.x, 0.45, 0.50, "hip muzzle x in band (%.3f)" % frac.x)
	assert_between(frac.y, 0.40, 0.45, "hip muzzle y in band (%.3f)" % frac.y)
	var a := _vm_frac(rig.hardpoints["HP_barrel_base"].global_position) * Vector2(1280, 720)
	var b := frac * Vector2(1280, 720)
	var dist: float = absf((b - a).cross(Vector2(640, 360) - a)) / (b - a).length()
	assert_lt(dist, 5.0, "hip barrel line through crosshair (%.1f px)" % dist)


func test_ads_sight_centre() -> void:
	var made := _make_rig()
	var gun_root: Node3D = made[0]
	var rig: TryHardsFpvBsRig = made[1]
	gun_root.position = TryHardsViewmodel.ADS_POS
	gun_root.rotation = TryHardsViewmodel.ADS_ROT_EULER
	rig.force_clip("idle")
	_step(rig, 10)
	var frac := _vm_frac(rig.hardpoints["HP_sight"].global_position)
	assert_almost_eq(frac.x, 0.5, 0.01, "ADS sight centred x (%.3f)" % frac.x)
	assert_almost_eq(frac.y, 0.5, 0.01, "ADS sight centred y (%.3f)" % frac.y)
	var tip_frac := _vm_frac(rig.hardpoints["HP_tip"].global_position)
	assert_gt(tip_frac.y, 0.5, "ADS gun low: muzzle below centre (%.3f)" % tip_frac.y)


## 2026-12-12 targeted repair: palm contact (not wrist distance),
## index at trigger, measured hardpoints, empty-reload rack.
func test_palm_contact_and_index_at_trigger() -> void:
	var made := _make_rig()
	var rig: TryHardsFpvBsRig = made[1]
	for clip in ["idle", "walk", "run"]:
		rig.force_clip(clip)
		_step(rig, 30)
		var palm := rig.palm_contact_errors()
		assert_lt(palm.x, 0.005, "%s: right palm on grip contact (%.4f m)" % [clip, palm.x])
		assert_lt(palm.y, 0.005, "%s: left palm on handguard contact (%.4f m)" % [clip, palm.y])
		var gun_xf := Transform3D(Basis.from_euler(rig.clip_rot), rig.clip_pos)
		var d := rig.fingertip_distance("R", "point", gun_xf * TryHardsFpvBsRig.HP_TRIGGER)
		assert_lt(d, 0.03, "%s: right index tip at trigger (%.3f m)" % [clip, d])


func test_hardpoints_measured_from_car15() -> void:
	# Measured CAR-15 geometry (tools/fpv_car15_measure.gd): muzzle
	# z=-0.505 bore y=0.098, optic axis y=0.175, mag centre z=-0.084.
	assert_almost_eq(TryHardsFpvBsRig.HP_TIP.z, -0.505, 0.005, "HP_tip at measured muzzle")
	assert_almost_eq(TryHardsFpvBsRig.HP_TIP.y, 0.098, 0.005, "HP_tip on bore axis")
	assert_almost_eq(TryHardsFpvBsRig.HP_SIGHT.y, 0.175, 0.005, "HP_sight on optic axis")
	assert_almost_eq(TryHardsFpvBsRig.HP_MAG.z, -0.084, 0.005, "HP_mag at magazine centre")
	assert_lt(TryHardsFpvBsRig.MAG_REMOVE_DIR.y, -0.9, "mag removal direction is down")
	assert_lt(TryHardsFpvBsRig.MAG_REMOVE_DIR.z, 0.0, "mag removal direction is forward")


func test_empty_reload_hand_racks_charging_handle() -> void:
	var made := _make_rig()
	var rig: TryHardsFpvBsRig = made[1]
	rig.force_clip("reload_full", 1.0 / 2.8)
	_step(rig, int(2.8 * 0.92 * 60.0)) # rack moment
	assert_almost_eq(rig.left_blend(), 0.0, 0.05,
		"empty reload: left hand free of foregrip at rack")
	assert_gt(rig.left_charge_blend, 0.9,
		"empty reload: left hand on charging handle at rack (%.2f)" % rig.left_charge_blend)
	_step(rig, 60) # past end: back to idle/foregrip
	assert_almost_eq(rig.left_blend(), 1.0, 0.05,
		"empty reload: left hand returns to foregrip")
	assert_almost_eq(rig.mag_offset.length(), 0.0, 0.01,
		"empty reload: magazine seated")

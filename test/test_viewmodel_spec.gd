## Supplied viewmodel spec, corrected + wired (Patrick 2026-12-19).
extends GutTest

const VmSpec := preload("res://scripts/viewmodel_spec.gd")

func test_profiles_and_guns() -> void:
	for key in ["modular_rifle", "modular_pistol", "ak74u"]:
		assert_true(VmSpec.SUPPLIED_PIVOT_PROFILES.has(key), key)
		assert_true(VmSpec.ACTIVE_PIVOT_PROFILES.has(key), key)
	for vid in ["car15", "mp5a5", "madson_d9", "colt_1911"]:
		var g: Dictionary = VmSpec.GUNS[vid]
		assert_almost_eq(g["HP_sight"].y, VmSpec.SIGHT_LINE_Y, 0.0001, vid + " sight y")
		for hp in ["HP_gun", "HP_Hand_Left_IK", "HP_tip", "HP_mag",
				"HP_sight", "HP_sight_front", "HP_eject", "HP_trigger", "HP_charge"]:
			assert_true(g.has(hp), vid + " " + hp)
	assert_eq(VmSpec.profile_key_for("mega_ak"), "modular_rifle") # low5k retrofit 2026-12-21
	assert_eq(VmSpec.recoil_scale_for("mp5a5"), 0.8)

## Leaned-gun regression (Patrick 2026-12-19): sustained fast
## flick (105px/frame look) + full strafe must clamp dynamic
## roll to SWAY_ROT_CLAMP_DEG on top of the -4deg hip cant
## (was ~-33deg total unclamped); ADS roll returns to zero.
func test_sway_roll_clamped_and_ads_zero_roll() -> void:
	var c := ViewmodelController.new()
	add_child_autofree(c)
	c.hip_rotation_deg = Vector3(3.5, 5.0, -4.0)
	c.ads_rotation_deg = Vector3.ZERO
	for i in 180:
		c.update_viewmodel(1.0 / 60.0, Vector2(105.0, 40.0),
			Vector2(1.0, 0.0), false, true)
	assert_true(c.rotation_degrees.z >= -10.5,
		"hip roll clamped, got %f" % c.rotation_degrees.z)
	assert_true(absf(c.rotation_degrees.y - 5.0) <= 7.5,
		"hip yaw sway clamped, got %f" % c.rotation_degrees.y)
	for i in 240:
		c.update_viewmodel(1.0 / 60.0, Vector2.ZERO,
			Vector2.ZERO, true, true)
	assert_almost_eq(c.rotation_degrees.z, 0.0, 0.05, "ADS zero roll")

func test_bone_name_resolution() -> void:
	var skel := Skeleton3D.new()
	skel.add_bone("mixamorig7_RightHand_023")
	skel.add_bone("L_arm_02")
	skel.add_bone("hand_r_wep")
	assert_eq(VmSpec.resolve_bone_name(skel, "mixamorig7:RightHand_023"),
		"mixamorig7_RightHand_023")
	assert_eq(VmSpec.resolve_bone_name(skel, "L_arm_02"), "L_arm_02")
	assert_eq(VmSpec.resolve_bone_name(skel, "hand_r_wep"), "hand_r_wep")
	skel.free()

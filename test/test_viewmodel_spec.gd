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
	assert_eq(VmSpec.profile_key_for("mega_ak"), "ak74u")
	assert_eq(VmSpec.recoil_scale_for("mp5a5"), 0.8)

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

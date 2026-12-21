## Mega AR/pistol low5k retrofit (Patrick 2026-12-21): Mega AR,
## mega-ak, short carbine (AR class bases) + service pistol
## (pistol class base) wired GunData -> loadout -> FPV profile.
## Black under-5k bake-first, procedural-first (shared class pose,
## per-gun overrides unique only), OneShot only
## reload/inspect/swap/melee, cancel table inherited, grip IK
## contacts measured per gun.
extends GutTest

const KINDS := {
	WeaponDefs.WeaponKind.MEGA_AR: "mega_ar",
	WeaponDefs.WeaponKind.AK: "mega_ak",
	WeaponDefs.WeaponKind.SHORT_CARBINE: "short_carbine",
	WeaponDefs.WeaponKind.SERVICE_PISTOL: "service_pistol",
}

func test_gundata_loadout_wiring() -> void:
	for kind in KINDS:
		var gun := GunData.load_for_kind(kind)
		assert_not_null(gun, "GunData kind %d" % kind)
		assert_eq(gun.viewmodel_id, KINDS[kind])
		assert_eq(gun.validate(), [], "%s validates" % KINDS[kind])
		assert_true(Loadout.is_gun_kind(kind), "loadout kind %d" % kind)
		var loadout := Loadout.default_loadout()
		assert_true(loadout.set_primary(kind))
		assert_true(loadout.set_secondary(kind))
		var eff := loadout.effective_gun_data(kind)
		assert_not_null(eff)
		assert_eq(eff.viewmodel_id, KINDS[kind])
		# Save round-trip keeps the new kinds.
		var back := Loadout.from_dict(loadout.to_dict())
		assert_eq(back.primary_kind, kind)
	# Class bases: three AR, one pistol.
	assert_eq(GunData.load_for_kind(WeaponDefs.WeaponKind.MEGA_AR).category,
		GunData.Category.AR)
	assert_eq(GunData.load_for_kind(WeaponDefs.WeaponKind.SHORT_CARBINE).category,
		GunData.Category.AR)
	assert_eq(GunData.load_for_kind(WeaponDefs.WeaponKind.SERVICE_PISTOL).category,
		GunData.Category.PISTOL)

func test_low5k_black_profiles() -> void:
	for vid in KINDS.values():
		var prof := TryHardsFpvBsRig.weapon_profile(vid)
		assert_false(prof.is_empty(), "profile %s" % vid)
		assert_true(String(prof["path"]).ends_with("-low5k.glb"),
			"%s low5k asset" % vid)
		assert_true(FileAccess.file_exists(prof["path"]),
			"%s asset exists" % vid)
		# Merged mesh: no mag/charge nodes, OneShot hand travel only.
		assert_eq(prof["mag_node"], "")
		assert_eq(prof["charge_node"], "")
		# Sight line on the shared rig axis, muzzle forward.
		assert_almost_eq((prof["hp_sight"] as Vector3).y, 0.175, 0.001)
		assert_true((prof["hp_tip"] as Vector3).z < -0.1, "%s muzzle -Z" % vid)
		# Grip IK contacts are per-gun unique, never one shared pose.
		assert_true((prof["contact_right_grip"] as Vector3).x > 0.0)
		assert_true((prof["contact_left_support"] as Vector3).x < 0.0)
		# Pose data file per gun.
		assert_true(TryHardsFpvBsRig.POSE_DATA_PATHS.has(vid))
		assert_true(FileAccess.file_exists(
			TryHardsFpvBsRig.POSE_DATA_PATHS[vid]))
	# Contacts differ between class siblings (unique overrides).
	var ar := TryHardsFpvBsRig.weapon_profile("mega_ar")
	var ak := TryHardsFpvBsRig.weapon_profile("mega_ak")
	var carb := TryHardsFpvBsRig.weapon_profile("short_carbine")
	assert_ne(ar["contact_right_grip"], ak["contact_right_grip"])
	assert_ne(ar["contact_left_support"], carb["contact_left_support"])
	# Shared defaults promoted: rifles hand_scale 1, pistol shrunk.
	assert_eq(ar["hand_scale"], 1.0)
	assert_eq(TryHardsFpvBsRig.weapon_profile("service_pistol")["hand_scale"], 0.85)
	# Viewmodel spec agrees with rig profiles (pivot profile class).
	assert_eq(TryHardsViewmodelSpec.profile_key_for("mega_ak"), "modular_rifle")
	assert_eq(TryHardsViewmodelSpec.profile_key_for("mega_ar"), "modular_rifle")
	assert_eq(TryHardsViewmodelSpec.profile_key_for("short_carbine"), "modular_rifle")
	assert_eq(TryHardsViewmodelSpec.profile_key_for("service_pistol"), "modular_pistol")
	for vid in KINDS.values():
		var spec: Dictionary = TryHardsViewmodelSpec.GUNS[vid]
		var prof := TryHardsFpvBsRig.weapon_profile(vid)
		assert_eq(spec["HP_tip"], prof["hp_tip"], "%s tip spec=rig" % vid)
		assert_eq(spec["r_contact"], prof["contact_right_grip"])

func test_tps_hold_profiles() -> void:
	for gun_id in ["mega_ar", "ak47", "short_carbine", "service_pistol"]:
		var prof := TpsWeaponHold.profile_for(gun_id)
		assert_false(prof.is_empty(), "tps %s" % gun_id)
		assert_true(String(prof["path"]).ends_with("-low5k.glb"))
	assert_true(TpsWeaponHold.is_pistol("service_pistol"))
	assert_false(TpsWeaponHold.is_pistol("mega_ar"))

func test_cancel_table_inherited() -> void:
	# No per-class cancel logic: the one table answers for the new
	# guns exactly as for AK/MP5/pistol (locked §3/§4 cells).
	assert_true(ActionCancel.resolve("swap", ["reload"])["cancels"].has("reload"))
	assert_false(ActionCancel.resolve("fire", ["reload"])["allowed"])
	assert_false(ActionCancel.resolve("inspect", ["ads"])["allowed"])
	assert_true(ActionCancel.resolve("slide", ["reload"])["allowed"])
	assert_false(ActionCancel.resolve("slide", ["reload"])["cancels"].has("reload"))
	assert_true(ActionCancel.resolve("tac_sprint", ["reload"])["cancels"].has("reload"))

func test_rig_builds_and_swaps_all_four() -> void:
	var rig := TryHardsFpvBsRig.new()
	add_child_autofree(rig)
	assert_true(rig.active, "rig built")
	for vid in KINDS.values():
		assert_true(rig.set_weapon_viewmodel(vid), "swap %s" % vid)
		assert_eq(rig.weapon_viewmodel_id, vid)
		assert_true(rig.pose_data_loaded, "%s pose data" % vid)
		var visible_meshes := 0
		for mi in rig.find_children("*", "MeshInstance3D", true, false):
			var n: Node = mi
			var vis := true
			while n != null and n != rig:
				if n is Node3D and not (n as Node3D).visible:
					vis = false
					break
				n = n.get_parent()
			if vis:
				visible_meshes += 1
		assert_true(visible_meshes > 0, "%s visible mesh" % vid)

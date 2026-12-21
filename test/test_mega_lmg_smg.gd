## Mega LMG/SMG wiring (Patrick 2026-12-21: implement Mega wiring,
## under-5k bake-first, guns black, procedural-first FPV). Pins:
## appended WeaponKind ints, GunData per gun (GPMG belt 100rd,
## three SMGs own stats), loadout primary/secondary + save
## round-trip, rig profiles (sight line y=0.175, own contacts),
## pose JSON per gun, low-5k GLB tri budget, rig swap to each gun
## with reload/inspect/draw clips, belt clip charge movement with
## mag seated, ActionCancel inheritance (no per-class cancel code).
extends GutTest

const KINDS := [
	WeaponDefs.WeaponKind.GPMG, WeaponDefs.WeaponKind.BULLPUP_SMG,
	WeaponDefs.WeaponKind.CLASSIC_SMG, WeaponDefs.WeaponKind.FOLDING_SMG]
const VIDS := ["gpmg", "bullpup_smg", "classic_smg", "folding_smg"]


func test_kinds_appended_after_colt1911() -> void:
	# Saved kind ints never shift: COLT1911=5, Mega merge order
	# shotguns 6-8, snipers 9-11, LMG/SMG 12-15, AR/pistol 16-18.
	assert_eq(WeaponDefs.WeaponKind.COLT1911, 5)
	assert_eq(WeaponDefs.WeaponKind.GPMG, 12)
	assert_eq(WeaponDefs.WeaponKind.BULLPUP_SMG, 13)
	assert_eq(WeaponDefs.WeaponKind.CLASSIC_SMG, 14)
	assert_eq(WeaponDefs.WeaponKind.FOLDING_SMG, 15)


func test_gun_data_loads_and_validates() -> void:
	for i in KINDS.size():
		var gun := GunData.load_for_kind(KINDS[i])
		assert_not_null(gun, VIDS[i] + " GunData loads")
		assert_eq(gun.viewmodel_id, VIDS[i])
		assert_eq(gun.validate(), [] as Array[String],
			VIDS[i] + " validates: %s" % str(gun.validate()))
		assert_gt(gun.base_damage, 0.0)
		assert_true(gun.headshot_mult >= 1.5 and gun.headshot_mult <= 2.0,
			VIDS[i] + " head mult in balance band")
	var gpmg := GunData.load_for_kind(WeaponDefs.WeaponKind.GPMG)
	assert_eq(gpmg.category, GunData.Category.LMG)
	assert_eq(gpmg.reload_style, "belt")
	assert_eq(gpmg.mag_size, 100)
	assert_gt(gpmg.reload_tactical_secs, 4.0, "belt reload is slow")
	for kind in KINDS.slice(1):
		var smg := GunData.load_for_kind(kind)
		assert_eq(smg.category, GunData.Category.SMG)
		assert_eq(smg.reload_style, "mag")


func test_loadout_holds_new_guns_and_round_trips() -> void:
	var l := Loadout.default_loadout()
	assert_true(l.set_primary(WeaponDefs.WeaponKind.GPMG))
	assert_true(l.set_secondary(WeaponDefs.WeaponKind.FOLDING_SMG))
	assert_true(l.set_primary(WeaponDefs.WeaponKind.BULLPUP_SMG))
	assert_true(l.set_secondary(WeaponDefs.WeaponKind.CLASSIC_SMG))
	var back := Loadout.from_dict(l.to_dict())
	assert_eq(back.primary_kind, WeaponDefs.WeaponKind.BULLPUP_SMG)
	assert_eq(back.secondary_kind, WeaponDefs.WeaponKind.CLASSIC_SMG)
	assert_not_null(l.effective_gun_data(WeaponDefs.WeaponKind.GPMG))
	assert_true(LoadoutUI.GUN_KINDS.has(WeaponDefs.WeaponKind.GPMG))
	assert_eq(LoadoutUI.GUN_KINDS.size(), 17)


func test_profiles_sight_line_and_own_contacts() -> void:
	var seen_contacts := {}
	for vid in VIDS:
		var prof := TryHardsFpvBsRig.weapon_profile(vid)
		assert_false(prof.is_empty(), vid + " profile exists")
		assert_almost_eq((prof["hp_sight"] as Vector3).y, 0.175, 0.001,
			vid + " sight line rig y=0.175")
		assert_lt((prof["hp_tip"] as Vector3).z, -0.3,
			vid + " muzzle forward -Z")
		assert_true(FileAccess.file_exists(prof["path"]),
			vid + " GLB imported: " + prof["path"])
		var contact := str(prof["contact_right_grip"]) \
			+ str(prof["contact_left_support"])
		assert_false(seen_contacts.has(contact),
			vid + " grip contacts are its own, not shared")
		seen_contacts[contact] = true
		assert_true(TryHardsFpvBsRig.POSE_DATA_PATHS.has(vid),
			vid + " own pose JSON registered")
		assert_true(FileAccess.file_exists(
			TryHardsFpvBsRig.POSE_DATA_PATHS[vid]))
	assert_eq(String(TryHardsFpvBsRig.weapon_profile("gpmg")
		.get("reload_style", "")), "belt")
	# Bullpup identity: mag behind the grip.
	assert_gt((TryHardsFpvBsRig.weapon_profile("bullpup_smg")
		["hp_mag"] as Vector3).z, 0.1, "bullpup mag rear of grip")


func test_glb_tri_budget_under_5k() -> void:
	for vid in VIDS:
		var prof := TryHardsFpvBsRig.weapon_profile(vid)
		var scene: Node = TryHardsViewmodel.load_glb_scene(prof["path"])
		assert_not_null(scene, vid + " GLB loads")
		var tris := 0
		for mi in scene.find_children("*", "MeshInstance3D", true, false):
			var mesh := (mi as MeshInstance3D).mesh
			if mesh == null:
				continue
			for surf in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(surf)
				var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				tris += (idx.size() if not idx.is_empty()
					else verts.size()) / 3
		assert_gt(tris, 3000, vid + " real geometry, not a stub")
		assert_lt(tris, 5000, vid + " under-5k FPV budget: %d" % tris)
		scene.free()


func test_rig_swaps_each_gun_with_oneshot_clips() -> void:
	var gun_root := Node3D.new()
	add_child_autofree(gun_root)
	gun_root.position = CodVmVariant.MOD_HIP_POS
	gun_root.rotation_degrees = CodVmVariant.MOD_HIP_ROT
	var rig := TryHardsFpvBsRig.new()
	rig.position = CodVmVariant.MOD_RIG_OFFSET
	gun_root.add_child(rig)
	rig.auto_advance = false
	rig.set_process(false)
	assert_true(rig.active, "rig builds with Mega guns")
	for vid in VIDS:
		assert_true(rig.set_weapon_viewmodel(vid), "swap to " + vid)
		assert_eq(rig.weapon_viewmodel_id, vid)
		assert_true(rig.pose_data_loaded, vid + " pose data loaded")
		for clip in ["idle", "reload", "reload_full", "draw", "inspect"]:
			assert_gt(rig.clip_length(clip), 0.0,
				vid + " OneShot clip " + clip)
		# Reload OneShot runs and seats parts at the end.
		rig.force_clip("reload_full", 4.0)
		for i in 40:
			rig.advance(1.0 / 60.0)
		assert_almost_eq(rig.mag_offset.length(), 0.0, 0.001,
			vid + " mag seated after reload")
		assert_almost_eq(rig.charge_offset.length(), 0.0, 0.001,
			vid + " charge seated after reload")


func test_belt_clip_moves_charge_not_mag() -> void:
	var gun_root := Node3D.new()
	add_child_autofree(gun_root)
	var rig := TryHardsFpvBsRig.new()
	gun_root.add_child(rig)
	rig.auto_advance = false
	rig.set_process(false)
	assert_true(rig.set_weapon_viewmodel("gpmg"))
	rig.force_clip("reload_full", 1.0)
	var max_charge := 0.0
	var max_mag := 0.0
	for i in 70:
		rig.advance(1.0 / 60.0)
		max_charge = maxf(max_charge, rig.charge_offset.length())
		max_mag = maxf(max_mag, rig.mag_offset.length())
	assert_gt(max_charge, 0.03, "belt reload racks the charge handle")
	assert_almost_eq(max_mag, 0.0, 0.001,
		"belt reload has no magazine movement")


func test_cancel_table_inherited_no_class_rules() -> void:
	# New classes inherit ActionCancel whole: swap/tac cancel the
	# belt reload, melee masks it, inspect loses to everything.
	assert_eq(ActionCancel.resolve("swap", ["reload", "inspect"])["cancels"],
		["reload", "inspect"])
	assert_eq(ActionCancel.resolve("tac_sprint", ["reload"])["cancels"],
		["reload"])
	assert_eq(ActionCancel.resolve("melee", ["reload"])["cancels"], [])
	assert_false(ActionCancel.resolve("inspect", ["reload"])["allowed"])
	assert_false(ActionCancel.resolve("fire", ["reload"])["allowed"])

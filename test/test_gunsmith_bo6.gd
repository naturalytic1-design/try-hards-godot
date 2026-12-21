## BO6 gunsmith wave-3 tests (2026-12-21): laser slot, optic zoom,
## suppressor stealth (reveal + flash), compensator, sway, stat-bar
## scores, visual mesh budget, persistence of the new slot.
extends GutTest

const AK := WeaponDefs.WeaponKind.AK

func after_each() -> void:
	LoadoutStore.erase()

func _loadout_with(slot: String, att_id: String) -> Loadout:
	var l := Loadout.new()
	assert_true(l.set_attachment(AK, slot, att_id),
		"set %s=%s" % [slot, att_id])
	return l

func test_laser_slot_cuts_hip_spread() -> void:
	var stock := GunData.load_for_kind(AK)
	var gun := _loadout_with("laser", "laser_sight").effective_gun_data(AK)
	assert_almost_eq(gun.hip_spread_deg, stock.hip_spread_deg * 0.70,
		0.001, "laser sight: hip spread x0.70")
	assert_gt(gun.ads_time_secs, stock.ads_time_secs,
		"laser paid for in ADS time")

func test_optic_zoom_levels() -> void:
	var stock := GunData.load_for_kind(AK)
	var red := _loadout_with("optic", "red_dot").effective_gun_data(AK)
	var holo := _loadout_with("optic", "holographic").effective_gun_data(AK)
	var mag := _loadout_with("optic", "magnifier_2x").effective_gun_data(AK)
	var scope := _loadout_with("optic", "scope_4x").effective_gun_data(AK)
	assert_lt(red.ads_fov, stock.ads_fov, "red dot zooms in")
	assert_lt(holo.ads_fov, red.ads_fov, "holo zooms more than red dot")
	assert_almost_eq(mag.ads_fov, stock.ads_fov * 0.50, 0.01,
		"2x magnifier halves ADS FOV")
	assert_lt(scope.ads_fov, mag.ads_fov, "4x scope zooms most")
	assert_gt(scope.ads_time_secs, mag.ads_time_secs,
		"scope paid for in ADS time")
	assert_gt(scope.sway_amount, stock.sway_amount,
		"scope paid for in sway")

func test_suppressor_stealth() -> void:
	var gun := _loadout_with("muzzle", "suppressor").effective_gun_data(AK)
	assert_false(gun.reveal_on_fire,
		"suppressor: firing does not reveal on minimap")
	assert_almost_eq(gun.muzzle_flash_mult, 0.25, 0.001,
		"suppressor: flash cut to a quarter")
	var res := _loadout_with("muzzle", "suppressor").effective_resource(AK)
	assert_false(res.reveal_on_fire, "resource carries reveal flag")
	assert_eq(String(res.attachment_ids.get("muzzle", "")), "suppressor",
		"resource carries equipped ids for meshes")
	var stock := GunData.load_for_kind(AK)
	assert_true(stock.reveal_on_fire, "stock gun reveals")
	assert_almost_eq(stock.muzzle_flash_mult, 1.0, 0.001, "stock flash")

func test_compensator_and_flash_hider() -> void:
	var stock := GunData.load_for_kind(AK)
	var comp := _loadout_with("muzzle", "compensator").effective_gun_data(AK)
	assert_lt(comp.viewmodel_kick_rot.x, stock.viewmodel_kick_rot.x * 0.85,
		"compensator cuts vertical recoil hard")
	assert_gt(comp.viewmodel_kick_rot.y, stock.viewmodel_kick_rot.y,
		"compensator paid in horizontal drift")
	# Recoil pattern scales with the kick (curve path included).
	assert_lt(absf(comp.recoil_offset_for_shot(3).x),
		absf(stock.recoil_offset_for_shot(3).x),
		"spray pattern shrinks with compensator")
	var fh := _loadout_with("muzzle", "flash_hider").effective_gun_data(AK)
	assert_almost_eq(fh.muzzle_flash_mult, 0.40, 0.001, "flash hider")
	assert_true(fh.reveal_on_fire, "flash hider still reveals")

func test_stock_grip_sway_and_ads() -> void:
	var stock := GunData.load_for_kind(AK)
	var l := Loadout.new()
	l.set_attachment(AK, "stock", "heavy_stock")
	l.set_attachment(AK, "grip", "vertical_grip")
	var gun := l.effective_gun_data(AK)
	assert_almost_eq(gun.sway_amount,
		stock.sway_amount * 0.78 * 0.90, 0.001,
		"sway stacks multiplicatively")
	var res := l.effective_resource(AK)
	assert_almost_eq(res.sway_mult, 0.78 * 0.90, 0.001,
		"sway ratio vs stock for the viewmodel")
	var light := _loadout_with("stock", "lightweight_stock") \
		.effective_gun_data(AK)
	assert_lt(light.ads_time_secs, stock.ads_time_secs,
		"lightweight stock: faster ADS")
	assert_gt(light.move_speed_mult, stock.move_speed_mult,
		"lightweight stock: faster move")

func test_magazine_tradeoffs() -> void:
	var stock := GunData.load_for_kind(AK)
	var ext := _loadout_with("ammo", "extended_mag").effective_gun_data(AK)
	assert_eq(ext.mag_size, stock.mag_size + 10, "extended mag +10")
	assert_gt(ext.reload_tactical_secs, stock.reload_tactical_secs,
		"extended mag paid in reload")
	var fast := _loadout_with("ammo", "fast_mag").effective_gun_data(AK)
	assert_lt(fast.reload_tactical_secs, stock.reload_tactical_secs * 0.9,
		"fast mag reloads quicker")

func test_full_build_caps_hold() -> void:
	var l := Loadout.new()
	l.set_attachment(AK, "optic", "scope_4x")
	l.set_attachment(AK, "muzzle", "suppressor")
	l.set_attachment(AK, "barrel", "heavy_barrel")
	l.set_attachment(AK, "grip", "vertical_grip")
	l.set_attachment(AK, "laser", "laser_sight")
	l.set_attachment(AK, "ammo", "extended_mag")
	l.set_attachment(AK, "stock", "heavy_stock")
	var gun := l.effective_gun_data(AK)
	assert_gte(gun.ads_fov, 10.0, "ADS FOV floor holds")
	assert_false(gun.reveal_on_fire, "full build still suppressed")
	assert_eq(gun.equipped_attachments.size(), 7,
		"all 7 slots recorded for meshes")

func test_persistence_round_trip_new_slot() -> void:
	var l := Loadout.new()
	l.set_attachment(AK, "laser", "tac_laser")
	l.set_attachment(AK, "optic", "scope_4x")
	l.set_attachment(AK, "muzzle", "compensator")
	assert_true(LoadoutStore.save(l), "save writes")
	var back := LoadoutStore.load()
	assert_eq(back.attachment_for(AK, "laser"), "tac_laser",
		"laser survives save/load")
	assert_eq(back.attachment_for(AK, "optic"), "scope_4x", "scope saved")
	assert_eq(back.attachment_for(AK, "muzzle"), "compensator",
		"compensator saved")

func test_old_save_without_laser_loads() -> void:
	var d := {"primary": AK, "secondary": WeaponDefs.WeaponKind.GLOCK,
		"attachments": {str(AK): {"optic": "red_dot"}}, "perks": []}
	var l := Loadout.from_dict(d)
	assert_eq(l.attachment_for(AK, "laser"), "none",
		"pre-laser save defaults laser NONE")
	assert_eq(l.attachment_for(AK, "optic"), "red_dot", "old slot intact")

func test_attachment_meshes_budget_and_black() -> void:
	var total := 0
	for slot in AttachmentDefs.SLOTS:
		for att in AttachmentDefs.for_slot(slot):
			var att_id := String(att["id"])
			if att_id == "none":
				continue
			var mesh := AttachmentMeshes.build(att_id)
			if att_id in ["high_velocity", "hollow_point"]:
				assert_null(mesh, "internal ammo has no fake mesh")
				continue
			assert_not_null(mesh, "mesh builds: %s" % att_id)
			var tris := AttachmentMeshes.tri_count(mesh)
			assert_gt(tris, 0, "mesh has tris: %s" % att_id)
			assert_lt(tris, 600, "mesh low-poly: %s (%d)" % [att_id, tris])
			total = maxi(total, tris)
			mesh.free()
	# Worst-case full build (heaviest per slot) well under FPV 5k.
	var build_ids := ["scope_4x", "suppressor", "heavy_barrel",
		"vertical_grip", "tac_laser", "extended_mag", "heavy_stock"]
	var sum := 0
	for att_id in build_ids:
		var m := AttachmentMeshes.build(att_id)
		sum += AttachmentMeshes.tri_count(m)
		m.free()
	assert_lt(sum, 1500, "full attachment set %d tris" % sum)

func test_stat_scores_move_with_build() -> void:
	var stock_t := WeaponTuning.from_gun_data(
		GunData.load_for_kind(AK), AK)
	var l := Loadout.new()
	l.set_attachment(AK, "muzzle", "compensator")
	l.set_attachment(AK, "laser", "laser_sight")
	var eff_t := l.effective_tuning(AK)
	var stock := LoadoutUI.stat_scores(stock_t)
	var eff := LoadoutUI.stat_scores(eff_t)
	assert_gt(float(eff["CONTROL"]), float(stock["CONTROL"]),
		"compensator raises CONTROL bar")
	for k in eff:
		assert_between(float(eff[k]), 0.0, 1.0, "score in range: %s" % k)

func test_gunsmith_ui_slot_cards_and_bars() -> void:
	var ui := LoadoutUI.new()
	add_child_autofree(ui)
	ui.setup(Loadout.new())
	ui.show_loadout()
	for slot in AttachmentDefs.SLOTS:
		assert_not_null(ui.find_child("Slot_%s" % slot, true, false),
			"slot card exists: %s" % slot)
	assert_not_null(ui.find_child("StatBar_CONTROL", true, false),
		"stat bars exist")
	var laser_btn: Button = ui.find_child("Slot_laser", true, false)
	laser_btn.pressed.emit()
	assert_eq(ui.current_loadout().attachment_for(AK, "laser"),
		"laser_sight", "laser card cycles to laser sight")
	var stats: Label = ui.find_child("StatsLabel", true, false)
	assert_true(stats.text.contains("ZOOM"), "stats show zoom")

## GunWire tests — the wiring, not the data model (that is
## test_gunsmith.gd): every attachment's % effects land on the tuned
## weapon through Loadout.effective_tuning(), perks apply for real,
## the equipped loadout's stats are what combat would read (via
## WeaponResource / WeaponTuning), the loadout persists through the
## menu, and the home screen reaches the loadout screen.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
extends GutTest

const AK := WeaponDefs.WeaponKind.AK
const MP5 := WeaponDefs.WeaponKind.MP5
const GLOCK := WeaponDefs.WeaponKind.GLOCK

func after_each() -> void:
	LoadoutStore.erase() # never leak a test save into the real game

## One tuning field per stat key, so the attachment loop below can
## check every mod against the field combat would read.
func _tuning_stat(t: WeaponTuning, stat: String) -> float:
	match stat:
		"damage":
			return t.damage_close
		"range":
			return t.range_close_m
		"fire_rate":
			return t.fire_rate
		"mag_size":
			return float(t.mag_size)
		"reload_time":
			return t.reload_secs
		"ads_time":
			return t.ads_time_secs
		"sprint_to_fire":
			return t.sprint_to_fire_secs
		"spread_hip":
			return t.hip_spread_deg
		"spread_ads":
			return t.ads_spread_deg
		"recoil_vertical":
			return t.recoil_vertical
		"recoil_horizontal":
			return t.recoil_horizontal
		"bullet_velocity":
			return t.bullet_velocity_mps
		"move_speed":
			return t.move_speed_mult
	return -1.0

# --- (1) every attachment's % effects apply through the loadout ---

func test_every_attachment_applies_its_documented_percent() -> void:
	var stock := WeaponTuning.from_weapon_defs(AK)
	for slot in AttachmentDefs.SLOTS:
		for att in AttachmentDefs.for_slot(slot):
			var att_id := String(att["id"])
			if att_id == "none":
				continue
			var l := Loadout.new()
			assert_true(l.set_attachment(AK, slot, att_id), "fits: %s in %s" % [att_id, slot])
			var tuned := l.effective_tuning(AK)
			for stat in (att["mods"] as Dictionary):
				var mod: float = float(att["mods"][stat])
				if String(stat).ends_with("_add"):
					var key := String(stat).trim_suffix("_add")
					var expected: float = _tuning_stat(stock, key) + mod
					assert_almost_eq(_tuning_stat(tuned, key), expected, 0.001,
						"%s: %s +%s" % [att_id, key, mod])
				else:
					var expected_mult: float = _tuning_stat(stock, String(stat)) * mod
					assert_almost_eq(_tuning_stat(tuned, String(stat)), expected_mult, 0.0001,
						"%s: %s x%s" % [att_id, stat, mod])

func test_full_five_slot_loadout_stacks_multiplicatively() -> void:
	var l := Loadout.new()
	l.set_attachment(AK, "barrel", "long_barrel") # recoil_v 0.90, recoil_h 0.85, range 1.10, ads 1.10, spread_ads 1.08
	l.set_attachment(AK, "optic", "holographic") # spread_ads 0.90, ads 1.06
	l.set_attachment(AK, "stock", "heavy_stock") # recoil_v 0.90, recoil_h 0.90, move 0.96
	l.set_attachment(AK, "grip", "vertical_grip") # recoil_v 0.88, ads 1.05
	l.set_attachment(AK, "ammo", "high_velocity") # velocity 1.12, range 1.06, recoil_v 1.06
	var t := l.effective_tuning(AK)
	# Vertical recoil: 0.90 x 0.88 x 1.06 x 0.90 = 0.755568.
	assert_almost_eq(t.recoil_vertical, 0.05 * 0.755568, 0.00001, "five slots multiply on vertical recoil")
	# Horizontal recoil: 0.85 x 0.90 = 0.765.
	assert_almost_eq(t.recoil_horizontal, 0.02 * 0.765, 0.00001, "barrel + stock multiply on horizontal recoil")
	# ADS time: 1.10 x 1.06 x 1.05 = 1.2243.
	assert_almost_eq(t.ads_time_secs, 0.28 * 1.2243, 0.0001, "barrel + optic + grip multiply on ADS time")
	# Range: 1.10 x 1.06 = 1.166 on both band boundaries.
	assert_almost_eq(t.range_close_m, 15.0 * 1.166, 0.001, "barrel + ammo multiply on close range")
	assert_almost_eq(t.range_far_m, 35.0 * 1.166, 0.001, "barrel + ammo multiply on far range")
	# ADS spread: 1.08 x 0.90 = 0.972.
	assert_almost_eq(t.ads_spread_deg, 0.075 * 0.972, 0.0001, "barrel + optic multiply on ADS spread")
	# Velocity and move speed ride along untouched by the other slots.
	assert_almost_eq(t.bullet_velocity_mps, 650.0 * 1.12, 0.01, "high velocity ammo: +12% velocity")
	assert_almost_eq(t.move_speed_mult, 0.96, 0.0001, "heavy stock: -4% move speed")
	# Untouched stats stay stock.
	assert_almost_eq(t.damage_close, 34.0, 0.001, "no damage mod fitted: damage stays stock")
	assert_eq(t.mag_size, 30, "no mag mod fitted: mag stays stock")

func test_hollow_point_scales_all_three_damage_bands() -> void:
	var l := Loadout.new()
	l.set_attachment(AK, "ammo", "hollow_point") # damage 1.08, range 0.90
	var t := l.effective_tuning(AK)
	var stock := WeaponTuning.from_weapon_defs(AK)
	assert_almost_eq(t.damage_close, stock.damage_close * 1.08, 0.001, "close damage +8%")
	assert_almost_eq(t.damage_mid, stock.damage_mid * 1.08, 0.001, "mid damage +8%")
	assert_almost_eq(t.damage_far, stock.damage_far * 1.08, 0.001, "far damage +8%")
	assert_almost_eq(t.range_close_m, 15.0 * 0.90, 0.001, "range -10%")
	assert_almost_eq(t.damage_for(0.0, "head"), stock.damage_close * 1.08 * 4.0, 0.001, "headshot scales the boosted damage")

func test_attachments_apply_per_weapon_not_globally() -> void:
	var l := Loadout.new()
	l.set_attachment(AK, "barrel", "long_barrel")
	l.set_attachment(MP5, "barrel", "short_barrel")
	var ak := l.effective_tuning(AK)
	var mp5 := l.effective_tuning(MP5)
	assert_almost_eq(ak.range_close_m, 16.5, 0.001, "AK keeps its long barrel")
	assert_almost_eq(mp5.range_close_m, 15.0 * 0.88, 0.001, "MP5 keeps its short barrel")
	assert_almost_eq(mp5.ads_time_secs, 0.24 * 0.88, 0.001, "MP5 ADS time is its own")

# --- (2) perks apply for real ---

func test_each_stat_perk_changes_the_effective_tuning() -> void:
	var stock := WeaponTuning.from_weapon_defs(AK)
	var cases := {
		"lightweight": {"move_speed": 1.06, "ads_time": 0.97},
		"sleight_of_hand": {"reload_time": 0.85},
		"quickdraw": {"ads_time": 0.90, "sprint_to_fire": 0.90},
		"steady_aim": {"spread_hip": 0.85, "recoil_horizontal": 0.95},
	}
	for perk_id in cases:
		var l := Loadout.new()
		l.toggle_perk(perk_id)
		var t := l.effective_tuning(AK)
		for stat in cases[perk_id]:
			var expected: float = _tuning_stat(stock, stat) * float(cases[perk_id][stat])
			assert_almost_eq(_tuning_stat(t, stat), expected, 0.0001,
				"%s: %s x%s" % [perk_id, stat, cases[perk_id][stat]])

func test_lightweight_move_speed_survives_the_attachment_chain() -> void:
	# Regression: with_perks() runs after with_attachments() on the
	# same tuning. A hardcoded move_speed in to_stats() used to reset
	# the attachment pass to 1.0 here (heavy barrel 0.97 lost).
	var l := Loadout.new()
	l.set_attachment(AK, "barrel", "heavy_barrel") # move_speed 0.97
	l.toggle_perk("lightweight") # move_speed 1.06
	var t := l.effective_tuning(AK)
	assert_almost_eq(t.move_speed_mult, 0.97 * 1.06, 0.0001, "barrel then perk multiply on move speed")
	assert_almost_eq(l.move_speed_mult_for(AK), 0.97 * 1.06, 0.0001, "move_speed_mult_for reads the same value")

func test_flag_perks_are_exposed_with_nothing_silent() -> void:
	var l := Loadout.new()
	l.toggle_perk("toughness")
	l.toggle_perk("scavenger")
	var flags := l.perk_flags()
	assert_almost_eq(float(flags["flinch_mult"]), 0.60, 0.001, "toughness: 40% less flinch")
	assert_true(bool(flags["ammo_on_kill"]), "scavenger: ammo on kill")
	# And the stat perks do not leak into the flags.
	var l2 := Loadout.new()
	l2.toggle_perk("quickdraw")
	assert_true(l2.perk_flags().is_empty(), "a stat-only perk carries no flags")

func test_two_perks_combine_and_the_cap_holds() -> void:
	var l := Loadout.new()
	l.toggle_perk("sleight_of_hand")
	l.toggle_perk("steady_aim")
	var t := l.effective_tuning(AK)
	assert_almost_eq(t.reload_secs, 2.3 * 0.85, 0.001, "sleight of hand reloads faster")
	assert_almost_eq(t.hip_spread_deg, 0.25 * 0.85, 0.001, "steady aim tightens hipfire")
	assert_eq(l.perks.size(), 2, "two perks held")

# --- (3) the equipped loadout's stats are what combat would read ---

func test_effective_resource_carries_the_tuned_stats() -> void:
	var l := Loadout.new()
	l.set_primary(AK)
	l.set_attachment(AK, "barrel", "long_barrel")
	l.set_attachment(AK, "ammo", "extended_mag")
	l.toggle_perk("quickdraw")
	var t := l.effective_primary_tuning()
	var res := l.effective_primary_resource()
	assert_not_null(res, "a tuned resource exists for the primary")
	assert_eq(res.weapon_name, "AK", "resource names the weapon")
	assert_almost_eq(res.damage, t.damage_close, 0.001, "resource damage is the tuned damage")
	assert_almost_eq(res.fire_rate, t.fire_rate, 0.0001, "resource fire rate is the tuned rate")
	assert_eq(res.total_ammo_in_mag, t.mag_size, "resource mag is the tuned mag")
	assert_eq(res.total_ammo_in_mag, 40, "extended mag: 30 + 10 in the resource")
	assert_almost_eq(res.reload_secs, t.reload_secs, 0.001, "resource reload is the tuned reload")
	assert_almost_eq(res.reload_secs, 2.3 * 1.08, 0.001, "extended mag slows the resource reload")
	assert_almost_eq(res.draw_secs, t.draw_secs, 0.001, "resource draw is the tuned draw")
	assert_almost_eq(res.recoil.x, t.recoil_vertical, 0.0001, "resource recoil pitch is the tuned vertical")
	assert_almost_eq(res.recoil.y, t.recoil_horizontal, 0.0001, "resource recoil yaw is the tuned horizontal")
	assert_almost_eq(res.spread_degrees, t.hip_spread_deg, 0.001, "resource spread is the tuned hip spread")
	assert_true(res.can_auto_shoot, "AK resource stays automatic")

func test_effective_resource_never_mutates_the_stock_tres() -> void:
	var l := Loadout.new()
	l.set_attachment(AK, "ammo", "hollow_point")
	var tuned := l.effective_resource(AK)
	assert_almost_eq(tuned.damage, 34.0 * 1.08, 0.001, "tuned copy carries the boost")
	var stock_again: WeaponResource = load("res://resources/weapons/ak47.tres")
	assert_almost_eq(stock_again.damage, 34.0, 0.001, "the shared .tres still has stock damage")
	assert_eq(stock_again.total_ammo_in_mag, 30, "the shared .tres still has the stock mag")

func test_effective_resource_exists_for_every_gun() -> void:
	var l := Loadout.new()
	for kind in [AK, MP5, GLOCK]:
		var res := l.effective_resource(kind)
		assert_not_null(res, "tuned resource loads for kind %d" % kind)
		var t := l.effective_tuning(kind)
		assert_almost_eq(res.damage, t.damage_close, 0.001, "kind %d damage matches its tuning" % kind)
		assert_eq(res.total_ammo_in_mag, t.mag_size, "kind %d mag matches its tuning" % kind)

# --- (4) persistence through the store, full loadout ---

func test_full_loadout_save_load_round_trip() -> void:
	var l := Loadout.new()
	l.set_primary(MP5)
	l.set_secondary(AK)
	l.set_attachment(MP5, "barrel", "long_barrel")
	l.set_attachment(MP5, "optic", "red_dot")
	l.set_attachment(MP5, "ammo", "extended_mag")
	l.set_attachment(AK, "grip", "vertical_grip")
	l.toggle_perk("sleight_of_hand")
	l.toggle_perk("steady_aim")
	assert_true(LoadoutStore.save(l), "full loadout saves")
	var back := LoadoutStore.load()
	assert_eq(back.primary_kind, MP5, "primary survives")
	assert_eq(back.secondary_kind, AK, "secondary survives")
	assert_eq(back.attachment_for(MP5, "barrel"), "long_barrel", "primary barrel survives")
	assert_eq(back.attachment_for(MP5, "optic"), "red_dot", "primary optic survives")
	assert_eq(back.attachment_for(MP5, "ammo"), "extended_mag", "primary ammo survives")
	assert_eq(back.attachment_for(AK, "grip"), "vertical_grip", "secondary grip survives")
	assert_eq(back.perks, ["sleight_of_hand", "steady_aim"], "both perks survive")
	# And the reloaded loadout tunes identically to the saved one.
	assert_almost_eq(back.effective_tuning(MP5).ads_time_secs, l.effective_tuning(MP5).ads_time_secs, 0.0001,
		"reloaded loadout tunes the same ADS time")

# --- (5) menu entry: home screen -> loadout screen -> persistence ---

func _make_menu() -> MenuController:
	var menu := MenuController.new()
	menu.setup(null, null)
	add_child_autofree(menu)
	return menu

func test_menu_loads_the_saved_loadout_on_startup() -> void:
	var saved := Loadout.new()
	saved.set_primary(MP5)
	saved.toggle_perk("quickdraw")
	assert_true(LoadoutStore.save(saved), "seed save writes")
	var menu := _make_menu()
	assert_eq(menu.loadout.primary_kind, MP5, "menu starts with the saved primary")
	assert_eq(menu.loadout.perks, ["quickdraw"], "menu starts with the saved perks")
	assert_eq(menu.current_loadout(), menu.loadout, "current_loadout hands back the menu loadout")

func test_menu_loadout_button_opens_the_screen() -> void:
	var menu := _make_menu()
	var btn: Button = menu.find_child("LoadoutButton", true, false) as Button
	assert_not_null(btn, "home screen has a LOADOUT button")
	assert_eq(btn.text, "LOADOUT", "the button is labelled LOADOUT")
	btn.pressed.emit()
	assert_not_null(menu.get_node_or_null("LoadoutUI"), "pressing LOADOUT builds the screen")
	var ui := menu.get_node("LoadoutUI") as LoadoutUI
	assert_true(ui.visible, "the loadout screen shows")
	assert_false(menu.get_node("MenuLayer").visible, "the home screen hides behind it")

func test_menu_loadout_change_saves_immediately() -> void:
	LoadoutStore.erase()
	var menu := _make_menu()
	var btn: Button = menu.find_child("LoadoutButton", true, false) as Button
	btn.pressed.emit()
	var ui := menu.get_node("LoadoutUI") as LoadoutUI
	var mp5_btn: Button = ui.find_child("Primary_MP5", true, false) as Button
	mp5_btn.pressed.emit()
	assert_eq(LoadoutStore.load().primary_kind, MP5, "picking MP5 in the screen saves it at once")
	assert_eq(menu.current_loadout().primary_kind, MP5, "the menu loadout follows the pick")

func test_menu_loadout_close_returns_home_and_saves() -> void:
	LoadoutStore.erase()
	var menu := _make_menu()
	var btn: Button = menu.find_child("LoadoutButton", true, false) as Button
	btn.pressed.emit()
	var ui := menu.get_node("LoadoutUI") as LoadoutUI
	var perk_btn: Button = ui.find_child("Perk_quickdraw", true, false) as Button
	perk_btn.pressed.emit()
	var close_btn: Button = ui.find_child("CloseButton", true, false) as Button
	close_btn.pressed.emit()
	assert_false(ui.visible, "CLOSE hides the loadout screen")
	assert_true(menu.get_node("MenuLayer").visible, "the home screen comes back")
	assert_eq(LoadoutStore.load().perks, ["quickdraw"], "closing saves the picked perk")

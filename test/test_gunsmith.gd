## Gunsmith stream tests — weapon tuning Resources, attachments,
## perks, loadouts, save/load, and the loadout screen.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
extends GutTest

const KINDS: Array[int] = [
	WeaponDefs.WeaponKind.AK, WeaponDefs.WeaponKind.MP5, WeaponDefs.WeaponKind.GLOCK,
]
const TUNING_PATHS := {
	WeaponDefs.WeaponKind.AK: "res://resources/guns/ak47.tres",
	WeaponDefs.WeaponKind.MP5: "res://resources/guns/mp5.tres",
	WeaponDefs.WeaponKind.GLOCK: "res://resources/guns/glock.tres",
}

func after_each() -> void:
	LoadoutStore.erase() # never leak a test save into the real game

# --- (d) stock tuning matches WeaponDefs exactly ---

func test_stock_tuning_matches_weapon_defs() -> void:
	for kind in KINDS:
		var def: Dictionary = WeaponDefs.for_kind(kind)
		var t := WeaponTuning.from_weapon_defs(kind)
		assert_eq(t.weapon_name, String(def["name"]), "name matches defs")
		assert_almost_eq(t.damage_close, float(def["damage"]), 0.001, "close damage matches defs")
		assert_almost_eq(t.fire_rate, float(def["interval_secs"]), 0.0001, "fire rate matches defs")
		assert_eq(t.automatic, bool(def["automatic"]), "automatic matches defs")
		assert_eq(t.mag_size, int(def["mag"]), "mag matches defs")
		assert_almost_eq(t.reload_secs, float(def["reload_secs"]), 0.001, "reload matches defs")
		assert_almost_eq(t.draw_secs, float(def["draw_secs"]), 0.001, "draw matches defs")
		assert_almost_eq(t.hip_spread_deg, float(def["spread_stand"]), 0.001, "hip spread matches defs")
		assert_almost_eq(t.head_mult, float(def["head_mult"]), 0.001, "head mult matches defs")

func test_damage_bands_come_from_defs_falloff() -> void:
	for kind in KINDS:
		var def: Dictionary = WeaponDefs.for_kind(kind)
		var t := WeaponTuning.from_weapon_defs(kind)
		assert_almost_eq(t.damage_mid, WeaponDefs.damage_at(def, 25.0), 0.001, "mid band is defs falloff at 25 m")
		assert_almost_eq(t.damage_far, WeaponDefs.damage_at(def, 45.0), 0.001, "far band is defs falloff at 45 m")
		assert_almost_eq(t.damage_at(0.0), float(def["damage"]), 0.001, "point blank is base damage")
		assert_almost_eq(t.damage_at(25.0), t.damage_mid, 0.001, "25 m reads the mid band")
		assert_almost_eq(t.damage_at(45.0), t.damage_far, 0.001, "45 m reads the far band")
		assert_almost_eq(t.damage_for(0.0, "head"), float(def["damage"]) * float(def["head_mult"]), 0.001, "headshot scales by head mult")
		assert_almost_eq(t.damage_for(0.0, "limb"), float(def["damage"]) * t.limb_mult, 0.001, "limb scales by limb mult")

func test_tuning_tres_files_match_the_loader() -> void:
	# Step 3: the .tres is GunData; the tuning view derives from it.
	for kind in KINDS:
		var gun: GunData = load(TUNING_PATHS[kind])
		assert_not_null(gun, "gun .tres loads: %s" % TUNING_PATHS[kind])
		var from_file := WeaponTuning.from_gun_data(gun, kind)
		var from_loader := WeaponTuning.from_weapon_defs(kind)
		assert_almost_eq(from_file.damage_close, from_loader.damage_close, 0.001, "tres close damage matches loader")
		assert_almost_eq(from_file.damage_mid, from_loader.damage_mid, 0.001, "tres mid damage matches loader")
		assert_almost_eq(from_file.damage_far, from_loader.damage_far, 0.001, "tres far damage matches loader")
		assert_almost_eq(from_file.fire_rate, from_loader.fire_rate, 0.0001, "tres fire rate matches loader")
		assert_almost_eq(from_file.ads_time_secs, from_loader.ads_time_secs, 0.001, "tres ADS time matches loader")
		assert_almost_eq(from_file.recoil_vertical, from_loader.recoil_vertical, 0.001, "tres recoil matches loader")
		assert_almost_eq(from_file.bullet_velocity_mps, from_loader.bullet_velocity_mps, 0.01, "tres velocity matches loader")

func test_stock_ads_spread_is_hip_times_point_three() -> void:
	for kind in KINDS:
		var t := WeaponTuning.from_weapon_defs(kind)
		assert_almost_eq(t.ads_spread_deg, t.hip_spread_deg * 0.3, 0.001, "ADS spread is hip x 0.3 (player_combat rule)")

# --- (b) attachments: one changes one stat by the documented % ---

func test_long_barrel_changes_stats_by_documented_percent() -> void:
	var t := WeaponTuning.from_weapon_defs(WeaponDefs.WeaponKind.AK)
	var barrel := AttachmentDefs.by_id(AttachmentDefs.SLOT_BARREL, "long_barrel")
	var tuned := t.with_attachments([barrel])
	assert_almost_eq(tuned.range_close_m, 15.0 * 1.10, 0.001, "long barrel: +10% range")
	assert_almost_eq(tuned.range_far_m, 35.0 * 1.10, 0.001, "long barrel: +10% far range")
	assert_almost_eq(tuned.ads_time_secs, 0.28 * 1.10, 0.001, "long barrel: +10% ADS time")
	assert_almost_eq(tuned.recoil_vertical, 0.05 * 0.90, 0.0001, "long barrel: -10% vertical recoil")
	assert_almost_eq(tuned.recoil_horizontal, 0.02 * 0.85, 0.0001, "long barrel: -15% horizontal recoil")
	assert_almost_eq(tuned.damage_close, 34.0, 0.001, "long barrel: damage untouched")

func test_extended_mag_adds_ten_rounds_and_slows_reload() -> void:
	var t := WeaponTuning.from_weapon_defs(WeaponDefs.WeaponKind.MP5)
	var tuned := t.with_attachments([AttachmentDefs.by_id(AttachmentDefs.SLOT_AMMO, "extended_mag")])
	assert_eq(tuned.mag_size, 40, "extended mag: 30 + 10 rounds")
	assert_almost_eq(tuned.reload_secs, 2.0 * 1.08, 0.001, "extended mag: +8% reload time")

func test_attachment_stacking_is_multiplicative_not_additive() -> void:
	var t := WeaponTuning.from_weapon_defs(WeaponDefs.WeaponKind.AK)
	var long_barrel := AttachmentDefs.by_id(AttachmentDefs.SLOT_BARREL, "long_barrel") # 0.90 vertical
	var vert_grip := AttachmentDefs.by_id(AttachmentDefs.SLOT_GRIP, "vertical_grip") # 0.88 vertical
	var tuned := t.with_attachments([long_barrel, vert_grip])
	# 0.90 x 0.88 = 0.792, NOT 1 - 0.10 - 0.12 = 0.78.
	assert_almost_eq(tuned.recoil_vertical, 0.05 * 0.792, 0.0001, "two recoil attachments multiply")
	assert_almost_eq(AttachmentDefs.total_multiplier([long_barrel, vert_grip], "recoil_vertical"), 0.792, 0.0001, "total multiplier is the product")

func test_attachment_caps_stop_degenerate_stacks() -> void:
	var t := WeaponTuning.from_weapon_defs(WeaponDefs.WeaponKind.AK)
	var long_barrel := AttachmentDefs.by_id(AttachmentDefs.SLOT_BARREL, "long_barrel")
	var stack: Array = []
	for i in 6:
		stack.append(long_barrel) # 0.9^6 = 0.531, below the 0.50 cap? No: 0.531 > 0.50
	var tuned := t.with_attachments(stack)
	assert_almost_eq(tuned.recoil_vertical, 0.05 * 0.531441, 0.0001, "six stacked 0.90s multiply to 0.531")
	var bigger: Array = []
	for i in 10:
		bigger.append(long_barrel) # 0.9^10 = 0.349 -> clamped to the 0.50 cap
	var capped := t.with_attachments(bigger)
	assert_almost_eq(capped.recoil_vertical, 0.05 * 0.50, 0.0001, "recoil never drops below the 0.50 cap")
	assert_true(capped.recoil_vertical > 0.0, "capped recoil stays positive")

func test_with_attachments_does_not_mutate_the_base() -> void:
	var t := WeaponTuning.from_weapon_defs(WeaponDefs.WeaponKind.AK)
	var tuned := t.with_attachments([AttachmentDefs.by_id(AttachmentDefs.SLOT_BARREL, "long_barrel")])
	assert_almost_eq(t.range_close_m, 15.0, 0.001, "base tuning keeps its range")
	assert_almost_eq(tuned.range_close_m, 16.5, 0.001, "only the copy changes")

func test_attachment_data_is_valid() -> void:
	for slot in AttachmentDefs.SLOTS:
		var seen: Array[String] = []
		for att in AttachmentDefs.for_slot(slot):
			var att_id := String(att["id"])
			assert_false(seen.has(att_id), "no duplicate attachment id in %s" % slot)
			seen.append(att_id)
			assert_true(String(att["name"]).length() > 0, "attachment has a name")
			assert_true(String(att["desc"]).length() > 0, "attachment has a description")
			for stat in (att["mods"] as Dictionary):
				assert_true(float(att["mods"][stat]) > 0.0, "modifier is a positive multiplier")
	assert_eq(AttachmentDefs.by_id("barrel", "nope")["id"], "none", "unknown attachment id falls back to NONE")
	assert_false(AttachmentDefs.is_valid("barrel", "nope"), "unknown id is not valid")
	assert_false(AttachmentDefs.is_valid("nope_slot", "long_barrel"), "unknown slot is not valid")

# --- (c) perks ---

func test_perks_have_clear_effects() -> void:
	var ids := PerkDefs.all_ids()
	assert_true(ids.size() >= 4, "at least four perks")
	var seen: Array[String] = []
	for pid in ids:
		assert_false(seen.has(pid), "no duplicate perk id")
		seen.append(pid)
		var perk := PerkDefs.by_id(pid)
		assert_true(String(perk["desc"]).length() > 0, "perk %s has a description" % pid)
		assert_true(not (perk["mods"] as Dictionary).is_empty() or not (perk["flags"] as Dictionary).is_empty(), "perk %s does something" % pid)
	assert_true(PerkDefs.by_id("nope").is_empty(), "unknown perk id returns empty")

func test_quickdraw_and_toughness_effects() -> void:
	var t := WeaponTuning.from_weapon_defs(WeaponDefs.WeaponKind.AK)
	var tuned := t.with_perks(["quickdraw"])
	assert_almost_eq(tuned.ads_time_secs, 0.28 * 0.90, 0.001, "quickdraw: -10% ADS time")
	assert_almost_eq(tuned.sprint_to_fire_secs, 0.18 * 0.90, 0.001, "quickdraw: -10% sprint-to-fire")
	var flags := PerkDefs.flags_for(["toughness"])
	assert_almost_eq(float(flags["flinch_mult"]), 0.60, 0.001, "toughness: 40% less flinch")
	var scav := PerkDefs.flags_for(["scavenger"])
	assert_true(bool(scav["ammo_on_kill"]), "scavenger: ammo on kill flag")

func test_perks_compose_with_attachments() -> void:
	var l := Loadout.new()
	l.set_attachment(WeaponDefs.WeaponKind.AK, AttachmentDefs.SLOT_BARREL, "long_barrel")
	l.toggle_perk("quickdraw")
	var t := l.effective_tuning(WeaponDefs.WeaponKind.AK)
	# Long barrel x1.10 ADS, quickdraw x0.90 ADS -> 0.28 * 0.99.
	assert_almost_eq(t.ads_time_secs, 0.28 * 1.10 * 0.90, 0.001, "attachment then perk multiply")
	assert_almost_eq(t.range_close_m, 16.5, 0.001, "barrel range survives the perk pass")

# --- loadout data model ---

func test_loadout_defaults_and_validation() -> void:
	var l := Loadout.default_loadout()
	assert_eq(l.primary_kind, WeaponDefs.WeaponKind.AK, "default primary is AK")
	assert_eq(l.secondary_kind, WeaponDefs.WeaponKind.GLOCK, "default secondary is Glock")
	assert_true(l.perks.is_empty(), "default loadout has no perks")
	assert_false(l.set_primary(WeaponDefs.WeaponKind.KNIFE), "knife cannot be a primary")
	assert_eq(l.primary_kind, WeaponDefs.WeaponKind.AK, "rejected primary leaves the old one")
	assert_false(l.set_attachment(WeaponDefs.WeaponKind.AK, "barrel", "nope"), "unknown attachment rejected")
	assert_eq(l.attachment_for(WeaponDefs.WeaponKind.AK, "barrel"), "none", "rejected attachment leaves NONE")
	assert_false(l.toggle_perk("nope"), "unknown perk rejected")

func test_loadout_perk_cap_replaces_oldest() -> void:
	var l := Loadout.new()
	assert_true(l.toggle_perk("lightweight"), "first perk on")
	assert_true(l.toggle_perk("quickdraw"), "second perk on")
	assert_eq(l.perks, ["lightweight", "quickdraw"], "two perks held")
	assert_true(l.toggle_perk("sleight_of_hand"), "third perk on")
	assert_eq(l.perks, ["quickdraw", "sleight_of_hand"], "oldest perk replaced at the cap")
	assert_true(l.toggle_perk("quickdraw"), "toggling a held perk removes it")
	assert_eq(l.perks, ["sleight_of_hand"], "only the other perk remains")

func test_loadout_dict_round_trip_and_bad_data() -> void:
	var l := Loadout.new()
	l.set_primary(WeaponDefs.WeaponKind.MP5)
	l.set_secondary(WeaponDefs.WeaponKind.AK)
	l.set_attachment(WeaponDefs.WeaponKind.MP5, "optic", "red_dot")
	l.set_attachment(WeaponDefs.WeaponKind.MP5, "ammo", "extended_mag")
	l.toggle_perk("sleight_of_hand")
	var back := Loadout.from_dict(l.to_dict())
	assert_eq(back.primary_kind, WeaponDefs.WeaponKind.MP5, "primary survives the round trip")
	assert_eq(back.secondary_kind, WeaponDefs.WeaponKind.AK, "secondary survives the round trip")
	assert_eq(back.attachment_for(WeaponDefs.WeaponKind.MP5, "optic"), "red_dot", "optic survives the round trip")
	assert_eq(back.attachment_for(WeaponDefs.WeaponKind.MP5, "ammo"), "extended_mag", "ammo survives the round trip")
	assert_eq(back.perks, ["sleight_of_hand"], "perks survive the round trip")
	# Bad data in, defaults out — never a crash.
	var bad := Loadout.from_dict({
		"primary": 99, "secondary": "xx",
		"attachments": {"1": {"barrel": "nope", "optic": "red_dot"}, "99": {"barrel": "long_barrel"}},
		"perks": ["nope", "quickdraw", "quickdraw"],
	})
	assert_eq(bad.primary_kind, WeaponDefs.WeaponKind.AK, "bad primary falls back to AK")
	assert_eq(bad.attachment_for(WeaponDefs.WeaponKind.MP5, "barrel"), "none", "bad attachment id dropped")
	assert_eq(bad.attachment_for(WeaponDefs.WeaponKind.MP5, "optic"), "red_dot", "good attachment kept")
	assert_eq(bad.perks, ["quickdraw"], "bad perk dropped, duplicate not toggled off")

# --- (e) save / load ---

func test_loadout_save_load_round_trip() -> void:
	var l := Loadout.new()
	l.set_primary(WeaponDefs.WeaponKind.MP5)
	l.set_attachment(WeaponDefs.WeaponKind.MP5, "barrel", "long_barrel")
	l.toggle_perk("quickdraw")
	assert_true(LoadoutStore.save(l), "save writes cleanly")
	var back := LoadoutStore.load()
	assert_eq(back.primary_kind, WeaponDefs.WeaponKind.MP5, "primary survives save/load")
	assert_eq(back.attachment_for(WeaponDefs.WeaponKind.MP5, "barrel"), "long_barrel", "attachment survives save/load")
	assert_eq(back.perks, ["quickdraw"], "perk survives save/load")

func test_loadout_missing_save_falls_back_to_defaults() -> void:
	LoadoutStore.erase()
	var back := LoadoutStore.load()
	assert_eq(back.primary_kind, WeaponDefs.WeaponKind.AK, "no save file -> default primary")
	assert_eq(back.secondary_kind, WeaponDefs.WeaponKind.GLOCK, "no save file -> default secondary")
	assert_true(back.perks.is_empty(), "no save file -> no perks")

func test_loadout_corrupt_save_falls_back_to_defaults() -> void:
	var f := FileAccess.open(LoadoutStore.PATH, FileAccess.WRITE)
	f.store_string("this is not a config file {{{ garbage")
	f.close()
	var back := LoadoutStore.load()
	assert_eq(back.primary_kind, WeaponDefs.WeaponKind.AK, "corrupt save -> default primary")
	assert_true(back.perks.is_empty(), "corrupt save -> no perks")

func test_loadout_bad_json_fields_fall_back_to_defaults() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("loadout", "primary", 99)
	cfg.set_value("loadout", "secondary", WeaponDefs.WeaponKind.MP5)
	cfg.set_value("loadout", "attachments", "{bad json")
	cfg.set_value("loadout", "perks", "[\"nope\"]")
	cfg.save(LoadoutStore.PATH)
	var back := LoadoutStore.load()
	assert_eq(back.primary_kind, WeaponDefs.WeaponKind.AK, "bad primary value falls back")
	assert_eq(back.secondary_kind, WeaponDefs.WeaponKind.MP5, "good secondary value kept")
	assert_eq(back.attachment_for(WeaponDefs.WeaponKind.MP5, "barrel"), "none", "bad attachments JSON dropped")
	assert_true(back.perks.is_empty(), "bad perk id dropped")

# --- (a) loadout screen ---

func _make_ui() -> LoadoutUI:
	var ui := LoadoutUI.new()
	add_child_autofree(ui)
	ui.setup(Loadout.new())
	return ui

func test_loadout_ui_show_hide_and_close_signal() -> void:
	var ui := _make_ui()
	assert_false(ui.visible, "starts hidden")
	var fired := {"closed": false}
	ui.closed.connect(func() -> void: fired["closed"] = true)
	ui.show_loadout()
	assert_true(ui.visible, "show_loadout shows it")
	ui.hide_loadout()
	assert_false(ui.visible, "hide_loadout hides it")
	assert_true(fired["closed"], "hiding after showing emits closed")
	fired["closed"] = false
	ui.hide_loadout()
	assert_false(fired["closed"], "hiding an already-hidden screen does not re-emit closed")

func test_loadout_ui_primary_pick_emits_signal() -> void:
	var ui := _make_ui()
	var seen: Array = []
	ui.loadout_changed.connect(func(l: Loadout) -> void: seen.append(l.primary_kind))
	ui.show_loadout()
	var btn: Button = ui.find_child("Primary_MP5", true, false) as Button
	assert_not_null(btn, "primary MP5 button exists")
	btn.pressed.emit()
	assert_eq(ui.current_loadout().primary_kind, WeaponDefs.WeaponKind.MP5, "pressing MP5 picks MP5")
	assert_eq(seen, [WeaponDefs.WeaponKind.MP5], "selection change emits the signal")

func test_loadout_ui_slot_cycles_attachments() -> void:
	var ui := _make_ui()
	ui.show_loadout()
	var btn: Button = ui.find_child("Slot_barrel", true, false) as Button
	assert_not_null(btn, "barrel slot button exists")
	assert_true(btn.text.contains("NONE"), "barrel starts empty")
	btn.pressed.emit() # NONE -> LONG BARREL
	assert_eq(ui.current_loadout().attachment_for(WeaponDefs.WeaponKind.AK, "barrel"), "long_barrel", "first press picks the long barrel")
	assert_true(btn.text.contains("LONG BARREL"), "button names the fitted attachment")
	btn.pressed.emit() # LONG BARREL -> SHORT BARREL
	assert_eq(ui.current_loadout().attachment_for(WeaponDefs.WeaponKind.AK, "barrel"), "short_barrel", "second press cycles on")
	btn.pressed.emit() # SHORT BARREL -> HEAVY BARREL
	btn.pressed.emit() # HEAVY BARREL -> NONE
	assert_eq(ui.current_loadout().attachment_for(WeaponDefs.WeaponKind.AK, "barrel"), "none", "cycling past the last returns to NONE")

func test_loadout_ui_perk_toggle_and_stats_readout() -> void:
	var ui := _make_ui()
	ui.show_loadout()
	var stats: Label = ui.find_child("StatsLabel", true, false) as Label
	assert_not_null(stats, "stats readout exists")
	assert_true(stats.text.contains("AK"), "stats name the primary")
	assert_true(stats.text.contains("DMG 34"), "stats show the stock AK damage")
	var perk_btn: Button = ui.find_child("Perk_quickdraw", true, false) as Button
	assert_not_null(perk_btn, "quickdraw button exists")
	perk_btn.pressed.emit()
	assert_true(ui.current_loadout().perks.has("quickdraw"), "pressing the perk picks it")
	assert_true(stats.text.contains("ADS 0.25s"), "stats update: quickdraw drops ADS time to 0.25s")
	var close_btn: Button = ui.find_child("CloseButton", true, false) as Button
	close_btn.pressed.emit()
	assert_false(ui.visible, "CLOSE hides the screen")

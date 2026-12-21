## BO6 wave 3 lobby/loadout/results visual pass (2026-12-21):
## edge-anchored lobby columns, loadout class slots + silhouette
## weapon cards, landscape results scoreboard with K/D + medal
## chips. Guards the regressions the before-renders showed: 16:9
## layout floating in 20:9 margins, duplicated text-only gun grids
## with overlapped headers, portrait 5-row results panel.
extends GutTest

func _menu() -> MenuController:
	var m := MenuController.new()
	add_child_autofree(m)
	await wait_frames(3)
	return m

func test_lobby_columns_edge_anchored() -> void:
	var m := await _menu()
	var vp_size := m.get_viewport().get_visible_rect().size
	var loadout_btn := m.find_child("LoadoutButton", true, false) as Button
	var deploy := m.find_child("PlayButton", true, false) as Button
	var top_bar := m.find_child("TopBar", true, false) as Control
	assert_lt(loadout_btn.global_position.x, vp_size.x * 0.06,
		"loadout card pins to the left edge")
	assert_gt(deploy.global_position.x + deploy.size.x, vp_size.x * 0.94,
		"deploy pins to the right edge")
	assert_gt(top_bar.size.x, vp_size.x * 0.98, "top bar spans the screen")
	assert_not_null(m.find_child("LoadoutSilhouette", true, false),
		"loadout card shows the primary silhouette")

func test_loadout_class_slots_and_silhouette_cards() -> void:
	var ui := LoadoutUI.new()
	add_child_autofree(ui)
	ui.setup(Loadout.default_loadout())
	ui.show_loadout()
	await wait_frames(2)
	# Every gun card carries a silhouette; grid assigns to PRIMARY.
	for kind in LoadoutUI.GUN_KINDS:
		assert_not_null(ui.find_child("Silhouette_%s" % LoadoutUI.WEAPON_NAMES[kind], true, false),
			"card silhouette for %s" % LoadoutUI.WEAPON_NAMES[kind])
	assert_not_null(ui.find_child("Primary_MP5", true, false), "primary grid up first")
	assert_not_null(ui.find_child("PrimarySlotCard", true, false), "primary class slot")
	assert_not_null(ui.find_child("SecondarySlotCard", true, false), "secondary class slot")
	# Switching to the secondary slot re-aims the same grid.
	ui.select_slot("secondary")
	await wait_frames(2)
	var glock_btn := ui.find_child("Secondary_GLOCK", true, false) as Button
	assert_not_null(glock_btn, "secondary grid after slot switch")
	var mp5_btn := ui.find_child("Secondary_MP5", true, false) as Button
	mp5_btn.pressed.emit()
	await wait_frames(2)
	assert_eq(ui.current_loadout().secondary_kind, WeaponDefs.WeaponKind.MP5,
		"grid pick lands in the secondary slot")
	assert_eq(ui.current_loadout().primary_kind, WeaponDefs.WeaponKind.AK,
		"primary untouched by secondary pick")

func test_gun_silhouette_profiles_cover_all_guns() -> void:
	for kind in LoadoutUI.GUN_KINDS:
		assert_true(GunSilhouette.PROFILES.has(kind),
			"silhouette profile for kind %d" % kind)
	var sil := GunSilhouette.new(WeaponDefs.WeaponKind.CHASSIS_SNIPER)
	add_child_autofree(sil)
	sil.size = Vector2(300, 90)
	sil.queue_redraw()
	await wait_frames(2)
	assert_eq(sil.kind, WeaponDefs.WeaponKind.CHASSIS_SNIPER)

func test_results_scoreboard_kd_and_medal_chips() -> void:
	var end := MatchEndUI.new()
	add_child_autofree(end)
	var rows: Array = []
	for i in 8:
		rows.append({"name": "YOU" if i == 0 else "BOT-%d" % i,
			"kills": 18 - i * 2, "deaths": 7 + i})
	end.show_match_end("YOU", rows, true, "DEATHS 7  •  ACCURACY 42%",
		"+640 XP  •  LV 4 OPERATOR  •  XP 320/900\nKILLS +360  •  WIN +150\nMEDALS: VICTOR  •  MVP  •  RAMPAGE")
	await wait_frames(2)
	var title := end.find_child("ResultsTitle", true, false) as Label
	assert_eq(title.text, "VICTORY", "local win reads VICTORY")
	assert_true(end.table_text().contains("BOT-7"),
		"all 8 rows shown, not the old 5: %s" % end.table_text())
	assert_true(end.table_text().contains("2.57"), "K/D column computed (18/7)")
	assert_not_null(end.find_child("MedalChip_VICTOR", true, false), "victor medal chip")
	assert_not_null(end.find_child("MedalChip_RAMPAGE", true, false), "rampage medal chip")
	assert_not_null(end.find_child("XpEarned", true, false), "XP hero number")
	assert_not_null(end.find_child("NewBestChip", true, false), "new best chip")
	assert_true(end.stats_text().contains("ACCURACY"), "local stats line kept")

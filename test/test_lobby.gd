## Lobby (Patrick 2026-12-17): BloodStrike/CODM-style home — mode
## cards selectable (training / LAN WiFi), host/join only in LAN,
## loadout card shows real guns, settings + deploy present.
extends GutTest

func _menu() -> MenuController:
	var m := MenuController.new()
	add_child_autofree(m)
	await wait_frames(3)
	return m

func test_lobby_cards_and_entries() -> void:
	var m := await _menu()
	for n in ["ModeCardTraining", "ModeCardLan", "PlayButton",
			"LoadoutButton", "SettingsButton", "HostButton", "JoinButton",
			"LobbyStage", "PlayerCard", "PlayerAvatar", "LobbyBackdrop"]:
		assert_not_null(m.find_child(n, true, false), "lobby has %s" % n)
	var loadout_btn := m.find_child("LoadoutButton", true, false) as Button
	assert_true(loadout_btn.text.contains("LOADOUT"), "loadout card labelled")
	assert_true(loadout_btn.text.length() > 8, "loadout card shows guns: %s" % loadout_btn.text)

func test_mode_select_toggles_lan_and_deploy() -> void:
	var m := await _menu()
	var host := m.find_child("HostButton", true, false) as Button
	var deploy := m.find_child("PlayButton", true, false) as Button
	assert_eq(m.selected_mode, MenuController.LobbyMode.TRAINING, "training default")
	assert_false(host.visible, "host hidden in training")
	assert_eq(deploy.text, "DEPLOY")
	m.select_mode(MenuController.LobbyMode.LAN)
	assert_true(host.visible, "host shown in LAN")
	assert_eq(deploy.text, "HOST MATCH")
	m.select_mode(MenuController.LobbyMode.TRAINING)
	assert_false(host.visible, "host hidden again")
	assert_eq(deploy.text, "DEPLOY")

func test_lobby_character_stage_no_map_name_top_left_icons() -> void:
	var m := await _menu()
	# No map picture in the lobby (Patrick redo).
	assert_null(m.find_child("LobbyBg", true, false), "no map BG picture")
	var stage := m.find_child("LobbyStage", true, false)
	assert_not_null(stage, "character stage present")
	assert_true(bool(stage.call("character_visible")), "real 3D character on stage")
	# Name at top-left: left of centre, above centre.
	var name_lbl := m.find_child("PlayerCard", true, false) as Label
	var vp_size := m.get_viewport().get_visible_rect().size
	assert_true(name_lbl.global_position.x < vp_size.x * 0.5, "name left")
	assert_true(name_lbl.global_position.y < vp_size.y * 0.5, "name top")
	assert_true(name_lbl.text != "", "name shown")
	# Icons, not just writing: gear/target/wifi/loadout/play.
	for n in ["SettingsButton", "ModeCardTraining", "ModeCardLan",
			"LoadoutButton", "PlayButton"]:
		var b := m.find_child(n, true, false) as Button
		assert_not_null(b.icon, "%s has icon" % n)
	var settings := m.find_child("SettingsButton", true, false) as Button
	assert_eq(settings.text, "", "settings is gear icon only")

func test_lobby_cod_plates_and_no_yellow() -> void:
	var m := await _menu()
	for n in ["TopBar", "XpBar", "MatchPlate", "MatchSummary",
			"OperatorPlate", "MissionPlate", "MissionList",
			"LoadoutPrimary", "LoadoutSecondary", "DeploySub"]:
		assert_not_null(m.find_child(n, true, false), "lobby has %s" % n)
	# Palette lock: stats line is cyan, never amber/yellow.
	var stats := m.find_child("PlayerStats", true, false) as Label
	var c := stats.get_theme_color("font_color")
	assert_true(c.b > c.g and c.g > c.r, "stats cyan not yellow: %s" % c)
	# MATCH summary + deploy sub follow the selected queue.
	var summary := m.find_child("MatchSummary", true, false) as Label
	assert_true(summary.text.contains("TRAINING"), "summary training: %s" % summary.text)
	m.select_mode(MenuController.LobbyMode.LAN)
	assert_true(summary.text.contains("LAN"), "summary lan: %s" % summary.text)
	var sub := m.find_child("DeploySub", true, false) as Label
	assert_true(sub.text.contains("LAN"), "deploy sub lan: %s" % sub.text)
	# Daily missions plate lists real dealt missions with progress.
	var missions := m.find_child("MissionList", true, false) as Label
	assert_eq(missions.text.split("\n").size(), 3, "three daily missions")

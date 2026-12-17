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
			"LoadoutButton", "SettingsButton", "HostButton", "JoinButton"]:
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

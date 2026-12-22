## Lobby twin (Patrick 2026-12-22): reference element checklist —
## profile/legend, nav, chips, gear/mail/menu, mode cards, friends,
## missions, bottom tiles, DEPLOY, squad/chat strip, icons — and
## the real-data mappings (Shipment=Container Yard+Domination,
## Private=LAN, chips=XP/medals/wins, no fake battle pass/BR).
extends GutTest

func _menu() -> MenuController:
	var m := MenuController.new()
	add_child_autofree(m)
	await wait_frames(3)
	return m

func test_twin_elements_present() -> void:
	var m := await _menu()
	for n in ["PlayerCard", "PlayerAvatar", "PlayerStats", "XpBar",
			"ProfilePlusButton", "ProfileEditButton",
			"NavLOBBY", "NavSTORE", "NavBATTLEPASS", "NavEVENTS", "NavRANKED",
			"ChipPlus0", "ChipPlus1", "ChipPlus2",
			"SettingsButton", "MailButton", "MenuButton",
			"ModeHeader", "ModeCardTraining", "MapCard1", "ModeCardFfa",
			"ModeCardLan", "HostButton", "JoinButton",
			"MatchPlate", "FriendsSquadButton", "FriendsViewAll",
			"FriendChat0", "MissionPlate", "MissionList",
			"LoadoutButton", "GunsmithButton", "OperatorButton",
			"OperatorPlate", "ProgressButton",
			"PlayButton", "DeployLabel", "DeploySub", "DeployChevrons",
			"MatchSummary", "MatchModeIcon",
			"MicButton", "ChatButton", "SpeakerButton", "VersionLabel",
			"BotCountMinus", "BotCountPlus", "BotCountValue"]:
		assert_not_null(m.find_child(n, true, false), "twin has %s" % n)

func test_shipment_card_queues_domination_container_yard() -> void:
	var m := await _menu()
	var card := m.find_child("ModeCardTraining", true, false) as Button
	card.pressed.emit()
	await wait_frames(2)
	assert_eq(m.selected_mode, MenuController.LobbyMode.TRAINING)
	assert_eq(m.selected_map, MapCatalog.MapId.CONTAINER_YARD)
	assert_eq(m.selected_game_mode, MatchController.GameMode.DOMINATION)
	var sub := m.find_child("DeploySub", true, false) as Label
	assert_true(sub.text.contains("SHIPMENT"), "deploy sub: %s" % sub.text)
	assert_true(sub.text.contains("DOMINATION"), "deploy sub: %s" % sub.text)
	var deploy := m.find_child("PlayButton", true, false) as Button
	assert_eq(deploy.text, "DEPLOY")

func test_private_card_is_lan_with_host_join() -> void:
	var m := await _menu()
	var priv := m.find_child("ModeCardLan", true, false) as Button
	priv.pressed.emit()
	await wait_frames(2)
	assert_eq(m.selected_mode, MenuController.LobbyMode.LAN)
	assert_true((m.find_child("HostButton", true, false) as Button).visible)
	assert_true((m.find_child("JoinButton", true, false) as Button).visible)
	assert_eq((m.find_child("PlayButton", true, false) as Button).text, "HOST MATCH")

func test_dry_dock_and_ffa_cards() -> void:
	var m := await _menu()
	(m.find_child("MapCard1", true, false) as Button).pressed.emit()
	await wait_frames(2)
	assert_eq(m.selected_map, MapCatalog.MapId.DRY_DOCK)
	assert_eq(m.selected_game_mode, MatchController.GameMode.TDM)
	(m.find_child("ModeCardFfa", true, false) as Button).pressed.emit()
	await wait_frames(2)
	assert_eq(m.selected_game_mode, MatchController.GameMode.FFA)
	assert_eq(m.selected_mode, MenuController.LobbyMode.TRAINING)

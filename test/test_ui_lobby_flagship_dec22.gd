## Flagship lobby/loadout/gunsmith UI (2026-12-22): one unique SVG
## icon per game mode / map / perk / attachment slot / equipment
## kind, LAN lobby operator-slot cards, no repeated placeholder
## icons. Guards the before-render defects: game-mode chips reused
## target x3 + ads x2, perks/attachments had no icons at all, the
## LAN lobby was centred plain text.
extends GutTest

func _menu() -> MenuController:
	var m := MenuController.new()
	add_child_autofree(m)
	await wait_frames(3)
	return m

func test_game_mode_icons_all_unique() -> void:
	var m := await _menu()
	var paths: Array[String] = []
	for n in ["GameModeFfa", "GameModeTdm", "GameModeKillConfirmed",
			"GameModeHardpoint", "GameModeDomination", "GameModeGunGame"]:
		var b := m.find_child(n, true, false) as Button
		assert_not_null(b, "%s exists" % n)
		assert_not_null(b.icon, "%s has an icon" % n)
		paths.append(b.icon.resource_path)
	for i in paths.size():
		assert_eq(paths.count(paths[i]), 1,
			"mode icon %s used once" % paths[i])
	# MATCH plate watermark follows the selected mode's icon.
	m.select_game_mode(MatchController.GameMode.HARDPOINT)
	await wait_frames(2)
	var match_icon := m.find_child("MatchModeIcon", true, false) as TextureRect
	assert_not_null(match_icon, "match mode icon present")
	assert_true(match_icon.texture.resource_path.ends_with("mode-hardpoint.svg"),
		"match icon follows selection: %s" % match_icon.texture.resource_path)

func test_map_cards_unique_icons_and_real_subs() -> void:
	var m := await _menu()
	var icon0 := m.find_child("MapIcon0", true, false) as TextureRect
	var icon1 := m.find_child("MapIcon1", true, false) as TextureRect
	assert_not_null(icon0, "container yard icon")
	assert_not_null(icon1, "dry dock icon")
	assert_ne(icon0.texture.resource_path, icon1.texture.resource_path,
		"map icons differ")
	for i in 3:
		assert_not_null(m.find_child("MissionIcon%d" % i, true, false),
			"mission %d status icon" % i)
	assert_not_null(m.find_child("DeployChevrons", true, false),
		"deploy chevrons present")

func test_loadout_perk_and_slot_icons_unique() -> void:
	var ui := LoadoutUI.new()
	add_child_autofree(ui)
	ui.setup(Loadout.default_loadout())
	ui.show_loadout()
	await wait_frames(2)
	var perk_paths: Array[String] = []
	for pid in PerkDefs.all_ids():
		var icon := ui.find_child("PerkIcon_%s" % pid, true, false) as TextureRect
		assert_not_null(icon, "perk icon %s" % pid)
		assert_not_null(icon.texture, "perk icon texture %s" % pid)
		perk_paths.append(icon.texture.resource_path)
	for i in perk_paths.size():
		assert_eq(perk_paths.count(perk_paths[i]), 1,
			"perk icon %s used once" % perk_paths[i])
	var slot_paths: Array[String] = []
	for slot in AttachmentDefs.SLOTS:
		var icon := ui.find_child("SlotIcon_%s" % slot, true, false) as TextureRect
		assert_not_null(icon, "slot icon %s" % slot)
		assert_not_null(icon.texture, "slot icon texture %s" % slot)
		slot_paths.append(icon.texture.resource_path)
	for i in slot_paths.size():
		assert_eq(slot_paths.count(slot_paths[i]), 1,
			"slot icon %s used once" % slot_paths[i])
	assert_not_null(ui.find_child("DeployChevrons", true, false),
		"gunsmith deploy chevrons")

func test_lan_lobby_operator_slots() -> void:
	var lobby := LobbyUI.new()
	add_child_autofree(lobby)
	lobby.show_lobby([
		{"name": "YOU", "is_host": true},
		{"name": "OPERATOR-2", "is_host": false},
	], true, "HOST MATCH")
	await wait_frames(2)
	for i in LobbyUI.MAX_SLOTS:
		assert_not_null(lobby.find_child("LobbySlot%d" % i, true, false),
			"slot card %d" % i)
	var host_name := lobby.find_child("LobbyPlayer0", true, false) as Label
	assert_eq(host_name.text, "YOU", "host card names the host")
	var count := lobby.find_child("LobbyCount", true, false) as Label
	assert_true(count.text.contains("2 / 8"), "count reads 2/8: %s" % count.text)
	var texts: Array[String] = []
	for b in lobby.find_children("*", "Button", true, false):
		texts.append((b as Button).text)
	assert_true(texts.has("START MATCH"), "host sees START MATCH")
	assert_true(texts.has("LEAVE"), "host sees LEAVE")

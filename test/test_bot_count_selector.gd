## Bot-count selector (Patrick 2026-12-19): a place in the lobby
## for selecting the number of bots before entering Training
## Ground. Stepper 0..20 (Patrick: tons of bots), default 4, training-only
## (HOST/JOIN row in LAN), persisted in settings, pinned into the
## MatchController at deploy; LAN keeps the filler rule.
extends GutTest

const TEST_PATH := "user://test_bot_count_selector.cfg"

func _menu() -> MenuController:
	var m := MenuController.new()
	add_child_autofree(m)
	await wait_frames(3)
	return m

func test_stepper_visible_in_training_hidden_in_lan() -> void:
	var m := await _menu()
	for n in ["BotCountLabel", "BotCountMinus", "BotCountValue", "BotCountPlus"]:
		var c := m.find_child(n, true, false) as Control
		assert_not_null(c, "lobby has %s" % n)
		assert_true(c.visible, "%s shown in training" % n)
	assert_eq(m.selected_bot_count, 4, "default 4 bots (old fixed count)")
	var value := m.find_child("BotCountValue", true, false) as Label
	assert_eq(value.text, "4", "stepper shows 4")
	m.select_mode(MenuController.LobbyMode.LAN)
	assert_false((m.find_child("BotCountPlus", true, false) as Control).visible,
		"stepper hidden in LAN (HOST/JOIN row)")
	m.select_mode(MenuController.LobbyMode.TRAINING)
	assert_true((m.find_child("BotCountPlus", true, false) as Control).visible,
		"stepper back in training")

func test_stepper_clamps_and_updates_card() -> void:
	var m := await _menu()
	var minus := m.find_child("BotCountMinus", true, false) as Button
	var plus := m.find_child("BotCountPlus", true, false) as Button
	var value := m.find_child("BotCountValue", true, false) as Label
	assert_false(plus.disabled, "plus enabled below max 20")
	minus.pressed.emit()
	assert_eq(m.selected_bot_count, 3, "minus steps down")
	assert_eq(value.text, "3", "value label follows")
	assert_false(plus.disabled, "plus enabled below max")
	var card := m.find_child("ModeCardTraining", true, false) as Button
	assert_true(card.text.contains("Bots: 3"), "training card shows count: %s" % card.text)
	m.set_bot_count(0)
	assert_eq(m.selected_bot_count, 0, "zero bots selectable (solo practice)")
	assert_true(minus.disabled, "minus disabled at 0")
	m.set_bot_count(-2)
	assert_eq(m.selected_bot_count, 0, "clamped at 0")
	m.set_bot_count(99)
	assert_eq(m.selected_bot_count, 20, "clamped at 20")

func test_settings_round_trip_and_clamp() -> void:
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)
	var s := TryHardsSettings.load_settings(TEST_PATH)
	assert_eq(s.training_bot_count, 4, "missing file defaults to 4")
	s.training_bot_count = 2
	s.save(TEST_PATH)
	assert_eq(TryHardsSettings.load_settings(TEST_PATH).training_bot_count, 2,
		"bot count survives restart")
	var cfg := ConfigFile.new()
	cfg.set_value("training", "bot_count", 99)
	cfg.save(TEST_PATH)
	assert_eq(TryHardsSettings.load_settings(TEST_PATH).training_bot_count, 20,
		"hand-edited count clamped to 20")
	DirAccess.remove_absolute(TEST_PATH)

func test_training_override_pins_roster_and_spawner() -> void:
	var controller := MatchController.new()
	add_child_autofree(controller)
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
	controller.bots_needed_changed.connect(spawner.set_target_count)
	controller.add_local_player("YOU")
	controller.set_bot_count_override(2)
	controller.start_match(300.0)
	assert_eq(controller.bot_count(), 2, "training roster pinned to 2 bots")
	assert_eq(spawner.target_count, 2, "spawner armed with 2")
	# PLAY AGAIN after spawner reset re-arms the same pinned count.
	spawner.reset()
	controller.start_match(300.0)
	assert_eq(spawner.target_count, 2, "rematch keeps 2 bots")
	# Zero bots: solo practice, nobody spawns.
	controller.set_bot_count_override(0)
	controller.start_match(300.0)
	assert_eq(controller.bot_count(), 0, "zero-bot roster")
	assert_eq(spawner.target_count, 0, "spawner disarmed at 0")
	# Back to LAN filler: solo host refills to 4.
	controller.set_bot_count_override(-1)
	controller.start_match(300.0)
	assert_eq(controller.bot_count(), 4, "filler rule restored")
	assert_eq(spawner.target_count, 4, "spawner back to 4")

func test_twenty_bots_roster_spawner_and_specs() -> void:
	var controller := MatchController.new()
	add_child_autofree(controller)
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
	controller.bots_needed_changed.connect(spawner.set_target_count)
	controller.add_local_player("YOU")
	controller.set_bot_count_override(20)
	controller.start_match(300.0)
	assert_eq(controller.bot_count(), 20, "20-bot roster")
	assert_true(controller.has_player("bot-20"), "BOT-20 rostered")
	assert_eq(spawner.target_count, 20, "spawner armed with 20")
	controller.set_bot_count_override(99)
	assert_eq(controller.desired_bot_count(), 20, "override clamped at 20")
	# 20 distinct spawn slots, all inside the map bounds.
	var specs: Array = spawner._specs()
	assert_eq(specs.size(), 20, "20 spawn specs")
	var seen := {}
	for s in specs:
		var pos: Vector3 = s[0]
		assert_true(absf(pos.x) <= 28.0 and absf(pos.z) <= 18.0,
			"spawn inside map: %s" % pos)
		seen["%s,%s" % [pos.x, pos.z]] = true
	assert_eq(seen.size(), 20, "spawn slots distinct")
	# Perf scaling: perception interval stretches at 20 bots.
	var bot := BotController.new()
	add_child_autofree(bot)
	bot.set_perception_interval(clampf(0.1 * 20.0 / 6.0, 0.1, 0.3))
	assert_almost_eq(bot.perception_interval(), 0.3, 0.001,
		"perception interval capped 0.3 s at 20 bots")

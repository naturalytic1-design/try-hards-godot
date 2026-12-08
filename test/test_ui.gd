## UI stream tests — home screen, host/join, lobby, settings, kill feed,
## HUD score and the match-end screen.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
extends GutTest

func _make_menu() -> MenuController:
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
	var touch := TouchUI.new()
	add_child_autofree(touch)
	var menu := MenuController.new()
	menu.setup(spawner, touch)
	add_child_autofree(menu)
	return menu

func _make_combat() -> PlayerCombat:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	add_child_autofree(m)
	var c := PlayerCombat.new()
	c.movement = m
	add_child_autofree(c)
	return c

# --- Home: HOST opens the lobby as host; START runs the solo match ---
func test_host_opens_lobby_and_start_runs_solo_match() -> void:
	var menu := _make_menu()
	menu._on_host_pressed()
	assert_true(menu._lobby_ui.visible, "HOST opens the lobby")
	assert_eq(menu._lobby_ui.player_count(), 1, "the solo lobby has just the local player")
	assert_eq(menu._lobby_ui.player_names(), ["YOU"], "the local player is YOU")
	menu._on_lobby_start_pressed()
	assert_false(menu._lobby_ui.visible, "START hides the lobby")
	assert_eq(menu.state, MenuController.GameState.PLAYING, "START MATCH starts the match")

func test_lobby_leave_returns_to_home() -> void:
	var menu := _make_menu()
	menu._on_host_pressed()
	assert_true(menu._lobby_ui.visible, "the lobby is up")
	menu._on_lobby_leave_pressed()
	assert_false(menu._lobby_ui.visible, "LEAVE hides the lobby")
	assert_true(menu._menu_layer.visible, "LEAVE returns to the home screen")
	assert_eq(menu.state, MenuController.GameState.MENU, "still in MENU after leaving the lobby")

func test_lobby_hides_start_for_guests() -> void:
	var lobby := LobbyUI.new()
	add_child_autofree(lobby)
	lobby.show_lobby([{"name": "HOST1", "is_host": true}, {"name": "YOU", "is_host": false}], false)
	var buttons: Array[Node] = lobby.find_children("*", "Button", true, false)
	var texts: Array[String] = []
	for b in buttons:
		texts.append((b as Button).text)
	assert_false(texts.has("START MATCH"), "a guest sees no START MATCH")
	assert_true(texts.has("LEAVE"), "a guest still sees LEAVE")

# --- Join: searching, then a host list; empty list shows NO MATCHES FOUND ---
func test_join_shows_searching_then_hosts() -> void:
	var menu := _make_menu()
	menu._on_join_pressed()
	assert_true(menu._join_ui.visible, "JOIN opens the join screen")
	assert_true(menu._join_ui.is_searching(), "the join screen starts SEARCHING")
	menu._join_ui.set_hosts([{"id": "a", "name": "PATRICK'S MATCH", "player_count": 3, "max_players": 8}])
	assert_false(menu._join_ui.is_searching(), "hosts arrived, no longer searching")
	assert_eq(menu._join_ui.host_count(), 1, "one host listed")
	var buttons: Array[Node] = menu._join_ui.find_children("*", "Button", true, false)
	var texts: Array[String] = []
	for b in buttons:
		texts.append((b as Button).text)
	assert_true(texts.has("PATRICK'S MATCH  •  3/8"), "the row shows host name + player count")

func test_join_empty_list_shows_no_matches_found() -> void:
	var join := JoinUI.new()
	add_child_autofree(join)
	join.show_join()
	join.set_hosts([])
	var labels: Array[Node] = join.find_children("*", "Label", true, false)
	var texts: Array[String] = []
	for l in labels:
		texts.append((l as Label).text)
	assert_true(texts.has("NO MATCHES FOUND"), "an empty host list says NO MATCHES FOUND")
	var buttons: Array[Node] = join.find_children("*", "Button", true, false)
	var btn_texts: Array[String] = []
	for b in buttons:
		btn_texts.append((b as Button).text)
	assert_true(btn_texts.has("REFRESH"), "an empty list offers REFRESH")
	assert_true(btn_texts.has("BACK"), "an empty list offers BACK")

func test_join_back_returns_to_home() -> void:
	var menu := _make_menu()
	menu._on_join_pressed()
	menu._on_join_back_pressed()
	assert_false(menu._join_ui.visible, "BACK hides the join screen")
	assert_true(menu._menu_layer.visible, "BACK returns to the home screen")

# --- Settings: volume persists across save/load ---
func test_settings_volume_round_trip() -> void:
	var s := TryHardsSettings.new()
	s.volume = 0.25
	s.save()
	var loaded := TryHardsSettings.load_settings()
	assert_eq(loaded.volume, 0.25, "volume survives save/load")
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master")), linear_to_db(0.25), 0.01, "loading applies the volume to the Master bus")
	TryHardsSettings.new().save() # restore defaults so the test does not leak

func test_settings_panel_has_volume_slider() -> void:
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	panel.setup(TryHardsSettings.new(), Callable())
	panel.visible = true
	var sliders: Array[Node] = panel.find_children("*", "HSlider", true, false)
	assert_eq(sliders.size(), 3, "sensitivity, FOV and volume sliders")
	var labels: Array[Node] = panel.find_children("*", "Label", true, false)
	var texts: Array[String] = []
	for l in labels:
		texts.append((l as Label).text)
	assert_true(texts.has("VOLUME  100%"), "the volume row is labelled")

# --- Kill feed: adds entries, caps at 5, fades and removes them ---
func test_kill_feed_adds_and_fades_entries() -> void:
	var feed := KillFeed.new()
	add_child_autofree(feed)
	feed.setup(1.0)
	feed.add_kill("YOU", "BOT")
	feed.add_kill("BOT", "YOU", true)
	assert_eq(feed.entry_count(), 2, "two kills on the feed")
	assert_eq(feed.entry_texts()[0], "BOT  >  YOU  •  HEADSHOT", "newest kill is on top, headshot marked")
	assert_eq(feed.entry_texts()[1], "YOU  >  BOT", "older kill below it")
	feed.advance_time(4.5) # past the 4 s hold, mid-fade: still there
	assert_eq(feed.entry_count(), 2, "entries survive the 4 s hold")
	feed.advance_time(1.0) # past the 1 s fade: gone
	assert_eq(feed.entry_count(), 0, "entries fade out and are removed")

func test_kill_feed_caps_at_five_entries() -> void:
	var feed := KillFeed.new()
	add_child_autofree(feed)
	feed.setup(1.0)
	for i in 7:
		feed.add_kill("YOU", "BOT%d" % i)
	assert_eq(feed.entry_count(), 5, "the feed keeps at most 5 entries")
	assert_eq(feed.entry_texts()[0], "YOU  >  BOT6", "the newest kill is kept")
	assert_false(feed.entry_texts().has("YOU  >  BOT0"), "the oldest kill drops off")

# --- HUD: score shows kills AND deaths; the feed logs kills and deaths ---
func test_hud_score_shows_kills_and_deaths() -> void:
	var m := PlayerMovement.new()
	add_child_autofree(m)
	var c := _make_combat()
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.wire_player(m, c, null)
	c.kills = 2
	c.deaths = 1
	c.score_changed.emit(2)
	assert_eq(ui._score_label.text, "KILLS 2  •  DEATHS 1", "the score shows kills and deaths")
	c.died.emit()
	assert_eq(ui._score_label.text, "KILLS 2  •  DEATHS 1", "a death refreshes the score too")
	# The feed is owned by the MatchController now (kill_feed signal) —
	# a bare died signal refreshes the score but feeds nothing.
	assert_eq(ui.kill_feed.entry_count(), 0, "a death alone does not feed — the MatchController owns the feed")
	ui.kill_feed_add("BOT-1", "YOU")
	assert_eq(ui.kill_feed.entry_count(), 1, "the controller-fed death lands on the kill feed")
	assert_eq(ui.kill_feed.entry_texts()[0], "BOT-1  >  YOU", "the death reads BOT-1 killed YOU")

func test_hud_kill_goes_on_feed_but_dummy_hit_does_not() -> void:
	var m := PlayerMovement.new()
	add_child_autofree(m)
	var c := _make_combat()
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.wire_player(m, c, null)
	c.hit_confirmed.emit(0.0, false, false) # a dummy hit: hitmarker, no kill
	assert_eq(ui.kill_feed.entry_count(), 0, "a non-kill hit never reaches the feed")
	# A real kill shows the hitmarker only — the feed comes from the
	# MatchController (kill_feed signal), which names the real victim.
	c.hit_confirmed.emit(34.0, false, true) # a real kill
	assert_eq(ui.kill_feed.entry_count(), 0, "a confirmed kill does not feed directly — the MatchController owns the feed")
	ui.kill_feed_add("YOU", "BOT-1")
	assert_eq(ui.kill_feed.entry_count(), 1, "a controller-fed kill reaches the feed")
	assert_eq(ui.kill_feed.entry_texts()[0], "YOU  >  BOT-1", "the kill reads YOU killed BOT-1")

# --- Match end: winner name + per-player kills/deaths, sorted ---
func test_match_end_shows_winner_and_table() -> void:
	var end := MatchEndUI.new()
	add_child_autofree(end)
	end.show_match_end("ACE", [
		{"name": "YOU", "kills": 2, "deaths": 3},
		{"name": "ACE", "kills": 5, "deaths": 1},
	], false)
	assert_true(end.visible, "the match-end screen shows")
	assert_eq(end.winner_name(), "ACE", "the winner is named")
	assert_true(end.table_text().contains("ACE"), "the table names the winner")
	assert_true(end.table_text().contains("YOU"), "the table names the local player")
	# ACE (5 kills) sorts above YOU (2 kills) even though YOU were listed first.
	assert_true(end.table_text().find("ACE") < end.table_text().find("YOU"), "the table sorts by kills, best first")

func test_match_end_play_again_and_home_signals() -> void:
	var end := MatchEndUI.new()
	add_child_autofree(end)
	var fired := {"again": false, "home": false}
	end.play_again_requested.connect(func() -> void: fired["again"] = true)
	end.home_requested.connect(func() -> void: fired["home"] = true)
	end.show_match_end("YOU", [{"name": "YOU", "kills": 1, "deaths": 0}], true)
	var buttons: Array[Node] = end.find_children("*", "Button", true, false)
	for b in buttons:
		if (b as Button).text == "PLAY AGAIN":
			(b as Button).pressed.emit()
		if (b as Button).text == "HOME":
			(b as Button).pressed.emit()
	assert_true(fired["again"], "PLAY AGAIN fires")
	assert_true(fired["home"], "HOME fires")

func test_match_end_no_kills_names_nobody() -> void:
	var menu := _make_menu()
	menu.progress = TryHardsProgress.new()
	menu.state = MenuController.GameState.PLAYING
	menu._end_match()
	assert_eq(menu.match_end_ui.winner_name(), "NOBODY", "a scoreless match has no winner")
	TryHardsProgress.new().save()

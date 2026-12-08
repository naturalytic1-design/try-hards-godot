extends SceneTree
## Probe: screenshot every UI-stream screen (home, join searching, join
## list, lobby, settings, HUD + kill feed, match end) under Xvfb.
## Run: xvfb-run -a --server-args="-screen 0 1920x1080x24" \
##   $GODOT --path . --resolution 1920x1080 -s tools/probe_ui_screens.gd
## Writes out/ui-home.png, out/ui-join-searching.png, out/ui-join-list.png,
## out/ui-lobby.png, out/ui-settings.png, out/ui-hud.png, out/ui-matchend.png.
## No network, no Net stream — the join list uses fake hosts, the lobby
## uses the no-Net solo fallback, the match end uses a fake table.
var _menu: MenuController
var _touch: TouchUI
var _panel: SettingsPanel
var _end: MatchEndUI
var _combat: PlayerCombat
var _frame := 0
var _step := 0

func _init() -> void:
	# A -s script gets a 100x100 root window by default — the
	# --resolution flag does not resize it. Set it explicitly so the
	# screens lay out at the reference size. --probe-size WxH (e.g.
	# 1280x720) checks the phone-height layout.
	var size := Vector2(1920, 1080)
	var args := OS.get_cmdline_user_args()
	if "--probe-size" in args:
		var i := args.find("--probe-size")
		if i + 1 < args.size():
			var parts: PackedStringArray = String(args[i + 1]).split("x")
			if parts.size() == 2:
				size = Vector2(float(parts[0]), float(parts[1]))
	root.size = size
	var spawner := BotSpawner.new()
	root.add_child(spawner)
	_touch = TouchUI.new()
	_touch.visible = false
	root.add_child(_touch)
	_menu = MenuController.new()
	_menu.setup(spawner, _touch)
	root.add_child(_menu)
	_menu.progress = TryHardsProgress.new()
	_panel = SettingsPanel.new()
	root.add_child(_panel)
	_panel.setup(TryHardsSettings.new(), Callable())
	_menu.settings_panel = _panel
	# A minimal combat so the HUD score / kill feed have something to show.
	var mv := PlayerMovement.new()
	root.add_child(mv)
	_combat = PlayerCombat.new()
	_combat.movement = mv
	root.add_child(_combat)
	_touch.wire_player(mv, _combat, null)
	_combat.kills = 2
	_combat.deaths = 1
	_end = MatchEndUI.new()
	root.add_child(_end)
	print("[probe-ui] ready, viewport %s" % str(root.get_visible_rect().size))

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	var path := "res://out/%s.png" % name
	var err: Error = img.save_png(path)
	print("[probe-ui] %s -> %s (%s)" % [name, path, "OK" if err == OK else str(err)])

func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 5:
		return false
	match _step:
		0:
			_step = 1
			_shot("ui-home")
		1:
			if _frame < 12:
				return false
			_step = 2
			_menu._on_join_pressed()
		2:
			if _frame < 18:
				return false
			_step = 3
			_shot("ui-join-searching")
		3:
			if _frame < 24:
				return false
			_step = 4
			_menu._join_ui.set_hosts([
				{"id": "a", "name": "PATRICK'S MATCH", "player_count": 3, "max_players": 8},
				{"id": "b", "name": "ACE'S LOBBY", "player_count": 1, "max_players": 8},
			])
		4:
			if _frame < 30:
				return false
			_step = 5
			_shot("ui-join-list")
		5:
			if _frame < 36:
				return false
			_step = 6
			_menu._on_join_back_pressed()
			_menu._on_host_pressed()
		6:
			if _frame < 42:
				return false
			_step = 7
			_shot("ui-lobby")
		7:
			if _frame < 48:
				return false
			_step = 8
			_menu._on_lobby_leave_pressed()
			_panel.visible = true
		8:
			if _frame < 54:
				return false
			_step = 9
			_shot("ui-settings")
		9:
			if _frame < 60:
				return false
			_step = 10
			_panel.visible = false
			# The real PLAY path (menu hides, HUD shows); the probe
			# spawner has no bot scene, so spawn_next() just returns
			# false and no bots spawn. PLAY resets the combat score,
			# so set it after the press.
			_menu.on_play_pressed()
			_combat.kills = 2
			_combat.deaths = 1
			_touch.kill_feed_add("YOU", "BOT", true)
			_touch.kill_feed_add("BOT", "YOU")
			_touch.set_timer(287.0)
			_touch._on_score_changed(2)
		10:
			if _frame < 66:
				return false
			_step = 11
			_shot("ui-hud")
		11:
			if _frame < 72:
				return false
			_step = 12
			_touch.visible = false
			_end.show_match_end("YOU", [
				{"name": "YOU", "kills": 7, "deaths": 2},
				{"name": "ACE", "kills": 5, "deaths": 3},
				{"name": "GHOST", "kills": 1, "deaths": 6},
			], true, "DEATHS 2  •  ACCURACY 68%")
		12:
			if _frame < 78:
				return false
			_step = 13
			_shot("ui-matchend")
		13:
			if _frame < 84:
				return false
			print("[probe-ui] done")
			quit()
	return false

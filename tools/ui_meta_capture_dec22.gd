## Render proof for the flagship meta-UI pass (2026-12-22):
## settings (main/sens/gfx/ctrl), scoreboard, match end, join
## (searching/list/empty) at 1920x1080 over a dusk-yard backdrop
## gradient so glass translucency reads like it will in game.
## Run: xvfb-run ~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 \
##   --path . --resolution 1920x1080 res://tools/ui_meta_capture_dec22.tscn
## PNGs land in res://out-ui-meta/.
extends Node

func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://out-ui-meta")
	img.save_png("res://out-ui-meta/%s.png" % name)
	print("SHOT ", name, " ", img.get_size())

func _backdrop() -> void:
	# Dusk container-yard stand-in: sky band, container silhouettes,
	# dark ground — only so translucent panels composite honestly.
	var sky := ColorRect.new()
	sky.color = Color(0.16, 0.22, 0.30)
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sky)
	var glow := ColorRect.new()
	glow.color = Color(0.45, 0.30, 0.22, 0.8)
	glow.position = Vector2(0, 430)
	glow.size = Vector2(1920, 220)
	add_child(glow)
	var cols := [Color(0.10, 0.16, 0.22), Color(0.20, 0.13, 0.10),
		Color(0.08, 0.13, 0.18), Color(0.16, 0.11, 0.09)]
	for i in 7:
		var box := ColorRect.new()
		box.color = cols[i % cols.size()]
		box.position = Vector2(-60 + i * 300, 470 + (i % 3) * 40)
		box.size = Vector2(280, 240)
		add_child(box)
	var ground := ColorRect.new()
	ground.color = Color(0.05, 0.05, 0.06)
	ground.position = Vector2(0, 710)
	ground.size = Vector2(1920, 370)
	add_child(ground)

func _run() -> void:
	_backdrop()
	var s := TryHardsSettings.new()
	s.look_sensitivity = 1.35
	s.hip_fov = 84.0
	s.volume = 0.8
	var panel := SettingsPanel.new()
	add_child(panel)
	panel.setup(s, Callable())
	panel.visible = true
	for pair in [[0, "01-settings-main"], [1, "02-settings-sens"],
			[3, "03-settings-gfx"], [4, "04-settings-ctrl"],
			[7, "05-settings-audio"]]:
		panel._set_page(int(pair[0]))
		await _shot(String(pair[1]))
	panel.visible = false

	var board := Scoreboard.new()
	add_child(board)
	board.setup(1.0)
	board.set_rows([
		{"id": "b1", "name": "VIPER", "is_bot": true, "kills": 14, "deaths": 6},
		{"id": "local", "name": "YOU", "is_bot": false, "kills": 12, "deaths": 7},
		{"id": "b2", "name": "HAVOC", "is_bot": true, "kills": 11, "deaths": 9},
		{"id": "b3", "name": "ROOK", "is_bot": true, "kills": 8, "deaths": 10},
		{"id": "b4", "name": "SABLE", "is_bot": true, "kills": 6, "deaths": 12},
		{"id": "b5", "name": "GHOST", "is_bot": true, "kills": 3, "deaths": 13},
	], "local")
	board.set_header("FREE FOR ALL", "2:41", 20, 3)
	board.set_open(true)
	board.advance_time(1.0)
	await _shot("06-scoreboard")
	board.visible = false

	var end := MatchEndUI.new()
	add_child(end)
	end.show_match_end("YOU", [
		{"name": "YOU", "kills": 18, "deaths": 7},
		{"name": "VIPER", "kills": 14, "deaths": 9},
		{"name": "HAVOC", "kills": 11, "deaths": 10},
		{"name": "ROOK", "kills": 9, "deaths": 12},
		{"name": "SABLE", "kills": 6, "deaths": 13},
	], true, "DEATHS 7  •  ACCURACY 42%",
		"+640 XP  •  LV 4 OPERATOR  •  XP 320/900\nMEDALS: VICTOR  •  RAMPAGE  •  HEADHUNTER")
	await _shot("07-match-end")
	end.hide_match_end()

	var join := JoinUI.new()
	add_child(join)
	join.show_join()
	await _shot("08-join-searching")
	join.set_hosts([
		{"id": "a", "name": "PATRICK'S MATCH", "player_count": 3, "max_players": 8},
		{"id": "b", "name": "FRIDAY LAN", "player_count": 7, "max_players": 10},
		{"id": "c", "name": "TRYHARDS ONLY", "player_count": 2, "max_players": 6},
	])
	await _shot("09-join-list")
	join.set_hosts([])
	await _shot("10-join-empty")
	get_tree().quit()

func _ready() -> void:
	_run()

## Fill round 3, lens 3 — case C5: PLAY -> PAUSE -> QUIT -> PLAY cycles cleanly.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test -gexit
## The pause/resume/quit spam test (round 2) never quits to menu or
## re-PLAYs; the pass-3 bug (demo re-PLAY stranding the results screen
## over the HUD) shows this seam is fragile. This test drives the real
## MenuController + BotSpawner + TouchUI + PlayerCombat through three
## full cycles and asserts nothing stale survives from one match to
## the next: kills reset, timer refilled, spawner reset (so bots come
## back on re-PLAY), tree unpaused, HUD hidden in the menu.
extends GutTest

func _make_cycle() -> Dictionary:
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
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
	var touch := TouchUI.new()
	add_child_autofree(touch)
	touch.wire_player(m, c, null)
	var menu := MenuController.new()
	menu.setup(spawner, touch)
	add_child_autofree(menu)
	menu.progress = TryHardsProgress.new()
	# Rebuild 3: the menu opens straight onto MENU — no warm-up to drive.
	return {"menu": menu, "spawner": spawner, "touch": touch, "combat": c}

func test_play_pause_quit_play_cycles_cleanly() -> void:
	var g := _make_cycle()
	var menu: MenuController = g["menu"]
	var spawner: BotSpawner = g["spawner"]
	var touch: TouchUI = g["touch"]
	var c: PlayerCombat = g["combat"]
	assert_eq(menu.state, MenuController.GameState.MENU, "the home screen is up")
	for cycle in range(3):
		menu.on_play_pressed()
		assert_eq(menu.state, MenuController.GameState.PLAYING, "cycle %d: PLAY reaches the arena" % cycle)
		assert_eq(c.kills, 0, "cycle %d: a new match starts at 0 kills" % cycle)
		assert_eq(menu.match_time_left, menu.match_length_secs, "cycle %d: timer refilled for the new match" % cycle)
		assert_true(touch.visible, "cycle %d: HUD visible while playing" % cycle)
		# Mid-match state, the way a real match leaves it: kills on
		# the board and bots spawned. The spawner count is arranged
		# directly (spawning real bots needs the PackedScene); the
		# assertion is that quit_to_menu resets it.
		c.kills = 2
		spawner.spawned_count = 3
		menu.pause_game()
		assert_eq(menu.state, MenuController.GameState.PAUSED, "cycle %d: pause freezes the match" % cycle)
		assert_true(get_tree().paused, "cycle %d: pause freezes the tree" % cycle)
		menu.quit_to_menu()
		assert_eq(menu.state, MenuController.GameState.MENU, "cycle %d: quit returns to the menu" % cycle)
		assert_false(get_tree().paused, "cycle %d: quit unfreezes the tree" % cycle)
		assert_eq(spawner.spawned_count, 0, "cycle %d: spawner reset so bots respawn on re-PLAY" % cycle)
		assert_false(touch.visible, "cycle %d: HUD hidden back in the menu" % cycle)
		assert_eq(menu.progress.matches_played, 0, "cycle %d: abandoned matches are not counted" % cycle)
	# Safety: never leave the tree paused for the next test.
	get_tree().paused = false

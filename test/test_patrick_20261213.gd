## Patrick bugs 2026-12-13: loadout DEPLOY into training, settings
## sliders dead on touch, FOV slider unwired, HUD reset/resize.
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

func test_loadout_deploy_starts_training_match() -> void:
	var menu := _make_menu()
	var started := [false]
	menu.play_started.connect(func() -> void: started[0] = true)
	menu._on_loadout_pressed()
	assert_true(menu._loadout_ui.visible, "loadout screen opens")
	menu._loadout_ui._on_deploy_pressed()
	assert_true(started[0], "DEPLOY emits play_started (bots/training path)")
	assert_eq(menu.state, MenuController.GameState.PLAYING, "state flips to PLAYING")
	assert_false(menu._loadout_ui.visible, "loadout screen hides")
	assert_false(menu._menu_layer.visible, "home menu does not strand over the match")

func test_slider_responds_to_touch_drag() -> void:
	var settings := TryHardsSettings.new()
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	panel.setup(settings, func() -> void: pass)
	panel.visible = true
	var slider: HSlider = panel._sens_slider
	slider.size = Vector2(800, 48)
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.pressed = true
	t.position = Vector2(400, 24)
	slider.gui_input.emit(t)
	var d := InputEventScreenDrag.new()
	d.index = 0
	d.position = Vector2(720, 24)
	d.relative = Vector2(320, 0)
	slider.gui_input.emit(d)
	assert_almost_eq(settings.look_sensitivity, 1.8, 0.01, "touch drag moves sensitivity slider")
	var fov: HSlider = panel._fov_slider
	fov.size = Vector2(800, 48)
	var t2 := InputEventScreenTouch.new()
	t2.index = 1
	t2.pressed = true
	t2.position = Vector2(0, 24)
	fov.gui_input.emit(t2)
	assert_almost_eq(settings.hip_fov, 70.0, 0.01, "touch tap moves FOV slider")

func test_settings_persist_on_change() -> void:
	var settings := TryHardsSettings.new()
	settings.look_sensitivity = 1.7
	settings.hip_fov = 80.0
	settings.save("user://test_settings_patrick.cfg")
	var loaded := TryHardsSettings.load_settings("user://test_settings_patrick.cfg")
	assert_almost_eq(loaded.look_sensitivity, 1.7, 0.001)
	assert_almost_eq(loaded.hip_fov, 80.0, 0.001)

func test_bot_spawn_stagger() -> void:
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
	spawner.set_target_count(4)
	# No bot_scene: spawn_next fails safe, but cooldown must gate calls.
	spawner._process(0.016)
	assert_gt(spawner._spawn_cooldown, 0.0, "spawn cooldown engages after a spawn attempt")

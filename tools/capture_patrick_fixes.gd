extends Node
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("res://out/patrick-fixes")
	var sv := SubViewport.new()
	sv.size = Vector2i(1920, 1080)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sv)
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.05, 0.07)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	sv.add_child(bg)
	var spawner := BotSpawner.new()
	sv.add_child(spawner)
	var touch := TouchUI.new()
	sv.add_child(touch)
	var menu := MenuController.new()
	menu.setup(spawner, touch)
	sv.add_child(menu)
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	sv.get_texture().get_image().save_png("res://out/patrick-fixes/01-menu.png")
	menu._on_loadout_pressed()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	sv.get_texture().get_image().save_png("res://out/patrick-fixes/02-loadout-deploy.png")
	menu._loadout_ui.hide_loadout()
	var settings := TryHardsSettings.new()
	var panel := SettingsPanel.new()
	sv.add_child(panel)
	panel.setup(settings, func() -> void: pass)
	panel.visible = true
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	sv.get_texture().get_image().save_png("res://out/patrick-fixes/03-settings.png")
	print("captures done")
	get_tree().quit()

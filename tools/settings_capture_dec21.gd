## Render proof for the 2026-12-21 settings audit: every settings
## page + the HUD editor (opacity toolbar/readout/highlight).
## Run: xvfb-run godot --resolution 1920x1080 res://tools/settings_capture_dec21.tscn
## PNGs land in res://out-settings/ (move to bo6-swarm-dec21/settings/).
extends Node

func _ready() -> void:
	_run()

func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://out-settings")
	img.save_png("res://out-settings/%s.png" % name)
	print("SHOT ", name, " ", img.get_size())

func _run() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.13, 0.16)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var s := TryHardsSettings.new()
	s.vertical_sensitivity = 1.25
	s.invert_look_y = true
	s.gyro_mode = TryHardsSettings.GYRO_ADS_ONLY
	s.gyro_invert_x = true
	s.brightness = 1.15
	s.crosshair_color_idx = 1
	s.crosshair_opacity = 0.7
	s.crosshair_thickness = 1.5
	var panel := SettingsPanel.new()
	add_child(panel)
	panel.setup(s, Callable())
	panel.visible = true
	var pages := ["01-main", "02-sens", "03-gyro", "04-gfx", "05-ctrl",
		"06-profiles", "07-hud", "08-audio"]
	for i in pages.size():
		panel._set_page(i)
		await _shot(pages[i])
	panel.visible = false
	# HUD editor over a plain backdrop: real TouchUI, edit mode on,
	# FIRE selected at 60% opacity so readout + outline show.
	var touch := TouchUI.new()
	add_child(touch)
	await get_tree().process_frame
	touch.apply_feel_settings(s)
	touch.set_hud_edit_mode(true)
	touch._edit_selected_name = "FIRE"
	touch.set_hud_button_opacity("FIRE", 0.6)
	touch._refresh_edit_readout()
	await _shot("09-hud-editor")
	get_tree().quit()

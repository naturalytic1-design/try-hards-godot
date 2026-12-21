## Render proof for BO6 wave 3 camos + settings (2026-12-21):
## camo grid on the real Mega AK model, loadout camo row with
## locked/unlocked finishes, SENS/HUD/PROFILES settings pages, and
## minimap north-up vs rotate-with-player.
## Run: xvfb-run godot --resolution 1600x900 res://tools/camo_capture_dec21.tscn
## PNGs land in res://out-camo/ (judge renders, keep < 300 KB each).
extends Node3D

const OUT := "res://out-camo"

func _ready() -> void:
	_run()

func _shot(shot_name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(OUT)
	img.save_png("%s/%s.png" % [OUT, shot_name])
	print("SHOT ", shot_name, " ", img.get_size())

func _run() -> void:
	await _camo_grid()
	await _loadout_shot()
	await _settings_shots()
	await _minimap_shot()
	get_tree().quit()

func _camo_grid() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.05, 0.07, 0.09)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.60, 0.68)
	e.ambient_light_energy = 1.15
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -32, 0)
	sun.light_energy = 1.6
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-12, 140, 0)
	fill.light_energy = 0.5
	add_child(fill)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.35, 3.7)
	cam.fov = 42
	add_child(cam)
	cam.look_at(Vector3(0, 0.1, 0))
	# 7 finishes: 4 top row, 3 bottom row, real Mega AK model.
	for i in WeaponCamo.CAMOS.size():
		var camo: Dictionary = WeaponCamo.CAMOS[i]
		var gun := TryHardsViewmodel.load_glb_scene(
			"res://assets/weapons/mega-ak-low5k.glb")
		if gun == null:
			push_error("mega ak load failed")
			continue
		var col := i % 4
		var row := i / 4
		var holder := Node3D.new()
		holder.position = Vector3(-1.65 + col * 1.1, 0.62 - row * 0.85, 0)
		add_child(holder)
		holder.add_child(gun)
		# Side profile; normalise by local mesh AABB (global
		# transforms are stale until the first frame).
		var aabb := _aabb_of(gun)
		var longest := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
		var k := 0.95 / maxf(longest, 0.001)
		gun.rotation_degrees = Vector3(0, 90, 0)
		gun.scale = Vector3.ONE * k
		var centre := aabb.get_center() * k
		gun.position = Vector3(-centre.z, -centre.y, centre.x)
		WeaponCamo.apply_to_root(gun, String(camo["id"]))
		var label := Label3D.new()
		label.text = "%s  LV %d" % [String(camo["name"]),
			int(camo["unlock_level"])]
		label.font_size = 48
		label.pixel_size = 0.0011
		label.modulate = Color(0.92, 0.93, 0.90)
		label.outline_size = 8
		label.position = holder.position + Vector3(0, 0.34, 0.1)
		add_child(label)
	await _shot("01-camo-grid")
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame

func _aabb_of(root: Node) -> AABB:
	var out := AABB()
	var first := true
	for mi in WeaponCamo.meshes_under(root):
		var m := mi as MeshInstance3D
		var box: AABB = m.transform * m.get_aabb()
		if first:
			out = box
			first = false
		else:
			out = out.merge(box)
	return out

func _loadout_shot() -> void:
	var loadout := Loadout.default_loadout()
	loadout.set_camo(WeaponDefs.WeaponKind.AK, "crimson")
	var progress := TryHardsProgress.new()
	progress.weapon_xp[str(WeaponDefs.WeaponKind.AK)] = \
		TryHardsProgress.weapon_xp_for_level(12)
	var ui := LoadoutUI.new()
	add_child(ui)
	ui.setup(loadout, progress)
	ui.show_loadout()
	await _shot("02-loadout-camo")
	ui.queue_free()
	await get_tree().process_frame

func _settings_shots() -> void:
	var s := TryHardsSettings.new()
	s.weapon_fov = 76.0
	s.minimap_rotate = true
	s.apply_layout_preset(FeelHudLayout.PRESET_CLAW)
	var panel := SettingsPanel.new()
	add_child(panel)
	panel.setup(s, Callable())
	panel.visible = true
	panel._set_page(SettingsPanel.PAGE_SENS)
	await _shot("03-settings-sens")
	panel._set_page(SettingsPanel.PAGE_HUD)
	await _shot("04-settings-hud")
	panel._set_page(SettingsPanel.PAGE_PROFILE)
	await _shot("05-settings-profiles")
	panel.queue_free()
	await get_tree().process_frame

func _minimap_shot() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.09)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	for i in 2:
		var mm := Minimap.new()
		mm.position = Vector2(90 + i * 760, 180)
		mm.size = Vector2(680, 440)
		layer.add_child(mm)
		var self_node := Node3D.new()
		self_node.position = Vector3(-6, 0, 4)
		add_child(self_node)
		var mate := Node3D.new()
		mate.position = Vector3(10, 0, -8)
		add_child(mate)
		var foe := Node3D.new()
		foe.position = Vector3(-16, 0, -2)
		add_child(foe)
		mm.set_actor("self", self_node, Minimap.Kind.SELF)
		mm.set_actor("mate", mate, Minimap.Kind.TEAMMATE)
		mm.set_actor("foe", foe, Minimap.Kind.ENEMY)
		mm.set_self_yaw(PI / 2.0) # facing west
		mm.reveal("foe", 99.0)
		mm.rotate_with_player = i == 1
		var label := Label.new()
		label.text = "NORTH-UP" if i == 0 else "ROTATE (FACING WEST = UP)"
		label.add_theme_font_size_override("font_size", 36)
		label.position = Vector2(90 + i * 760, 110)
		layer.add_child(label)
	await _shot("06-minimap-rotate")
	layer.queue_free()

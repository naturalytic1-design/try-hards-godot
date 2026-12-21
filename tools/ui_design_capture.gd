extends Node3D
## Render proof (Worker 5/6 UI, 2026-12-21): pickup menu + kill
## banner + killfeed + damage numbers at phone size 1600x720
## (20:9 landscape). Usage:
##   godot --path . tools/ui_design_capture.tscn -- --out=/abs/path.png
func _ready() -> void:
	var out_path := "res://out/ui-design.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.trim_prefix("--out=")
	get_window().size = Vector2i(1600, 720)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.16, 0.19, 0.23)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.8, 0.9)
	e.ambient_light_energy = 0.9
	e.fog_enabled = true
	e.fog_light_color = Color(0.16, 0.19, 0.23)
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	ground.mesh = plane
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.30, 0.32, 0.34)
	ground.material_override = gmat
	add_child(ground)
	# Containers for depth behind the panel.
	for i in 5:
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.4, 2.4, 6.0)
		box.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = [Color(0.45, 0.22, 0.10), Color(0.16, 0.30, 0.38),
			Color(0.35, 0.36, 0.38), Color(0.20, 0.34, 0.30),
			Color(0.50, 0.35, 0.16)][i]
		box.material_override = m
		box.position = Vector3(-6.0 + i * 3.2, 1.2, -7.0 - (i % 2) * 2.5)
		add_child(box)
	# Loot: 4 in claim range + 1 shotgun listed but out of range.
	var combat := preload("res://scripts/player_combat.gd").new()
	add_child(combat)
	combat.global_position = Vector3(0, 0, 1.8)
	var gpmg := preload("res://scripts/weapon_pickup.gd").new()
	gpmg.setup(WeaponDefs.WeaponKind.GPMG, 55, 120)
	add_child(gpmg)
	gpmg.global_position = Vector3(0.3, 0, 0.6)
	var mp5 := preload("res://scripts/weapon_pickup.gd").new()
	mp5.setup(WeaponDefs.WeaponKind.MP5, 24, 90)
	add_child(mp5)
	mp5.global_position = Vector3(-0.8, 0, 0.4)
	var plate := preload("res://scripts/armour_plate_pickup.gd").new()
	plate.one_shot = true
	add_child(plate)
	plate.global_position = Vector3(0.9, 0, 0.2)
	var equip := preload("res://scripts/equipment_pickup.gd").new()
	equip.one_shot = true
	add_child(equip)
	equip.global_position = Vector3(-0.4, 0, -0.3)
	var shotty := preload("res://scripts/weapon_pickup.gd").new()
	shotty.setup(WeaponDefs.WeaponKind.PUMP_SHOTGUN, 4, 18)
	add_child(shotty)
	shotty.global_position = Vector3(1.8, 0, -0.9)
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.position = Vector3(0, 1.7, 4.4)
	add_child(cam)
	cam.look_at(Vector3(0, 0.4, -2.0), Vector3.UP)
	cam.current = true
	# HUD layer: crosshair tick, killfeed, pickup list, banner, numbers.
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var scale := 1.0 # ref space: stretch canvas_items/expand, 2400x1080 on 20:9
	var feed := preload("res://scripts/kill_feed.gd").new()
	feed.position = Vector2(42, 126)
	feed.size = Vector2(560, 260) * scale
	feed.setup(scale)
	layer.add_child(feed)
	feed.add_kill("YOU", "BOT-3", true)
	feed.add_kill("BOT-1", "BOT-5", false)
	feed.add_kill("BOT-2", "YOU", false)
	var list := preload("res://scripts/pickup_list.gd").new()
	list.ui_scale = scale
	list.position = Vector2(2400.0 - PickupList.PANEL_W * scale - 28.0 * scale, 540.0 - 500.0 * scale)
	layer.add_child(list)
	var fx = preload("res://scripts/effects_manager.gd").new()
	add_child(fx)
	var dmg = preload("res://scripts/feel_damage_numbers.gd").new()
	add_child(dmg)
	for i in 30:
		await get_tree().process_frame
	list.refresh(combat)
	fx.kill_confirm("BOT-3")
	dmg.show_accumulated(Vector2(1200, 450), 87.0, false, true, "bot3")
	for i in 14: # ~0.23 s: banner settled, number still up
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_path)
	print("UI DESIGN CAPTURE ", img.get_size(), " entries=", list.entry_count(),
		" -> ", out_path)
	get_tree().quit()

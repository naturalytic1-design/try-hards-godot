extends Node3D
## Render proof: WZ pickup list + gun highlight + tight scatter.
func _ready() -> void:
	get_window().size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/pickup-list"))
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.10, 0.12, 0.15)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.75, 0.85)
	e.ambient_light_energy = 0.9
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	ground.mesh = plane
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.23, 0.24, 0.26)
	ground.material_override = gmat
	add_child(ground)
	# Death spot at origin; loot scattered tight around it.
	var gun := WeaponPickup.new()
	gun.setup(WeaponDefs.WeaponKind.GPMG, 55, 120)
	add_child(gun)
	LootToss.scatter(gun, Vector3(0, 0.5, 0), 0.0, 0.9)
	var plate := ArmourPlatePickup.new()
	plate.one_shot = true
	add_child(plate)
	LootToss.scatter(plate, Vector3(0, 0.5, 0), 2.1, 1.1)
	var equip := EquipmentPickup.new()
	equip.one_shot = true
	add_child(equip)
	LootToss.scatter(equip, Vector3(0, 0.5, 0), 4.2, 1.2)
	var gun2 := WeaponPickup.new()
	gun2.setup(WeaponDefs.WeaponKind.PUMP_SHOTGUN, 4, 18)
	add_child(gun2)
	gun2.global_position = Vector3(-1.6, 0, -1.2)
	# Player combat at death spot for list collection.
	var combat := PlayerCombat.new()
	add_child(combat)
	combat.global_position = Vector3(0, 0, 1.8)
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.position = Vector3(0, 2.0, 4.6)
	add_child(cam)
	cam.look_at(Vector3(0, 0.3, -0.5), Vector3.UP)
	cam.current = true
	# HUD list panel, same placement family as touch_ui.
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var list := PickupList.new()
	list.ui_scale = 900.0 / 1080.0
	list.position = Vector2(1600.0 / 2.0 + 330.0 * list.ui_scale,
		900.0 / 2.0 - 310.0 * list.ui_scale)
	layer.add_child(list)
	for i in 40:
		await get_tree().process_frame
	list.refresh(combat)
	for i in 10:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://out/pickup-list/pickup-list.png")
	print("PICKUP LIST CAPTURE ", img.get_size(),
		" entries=", list.entry_count())
	get_tree().quit()

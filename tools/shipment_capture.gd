extends Node3D
## Shipment-yard map capture: overview / lane / centre / minimap.
func _ready() -> void:
	get_window().size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out/shipment-map"))
	add_child(GraphicsAAA.make_world_environment())
	ArenaNeon.build_arena(self)
	GraphicsAAA.apply_level(2)
	var cam := Camera3D.new()
	cam.fov = 78.0
	cam.near = 0.05
	cam.far = 260.0
	add_child(cam)
	cam.current = true
	var shots := [
		["overview", Vector3(-38, 30, 34), Vector3(2, 0, -2)],
		["lane", Vector3(-24, 1.7, -10), Vector3(10, 1.2, -9)],
		["centre", Vector3(-14.5, 2.6, 2.5), Vector3(4, 1.4, -0.5)],
		["spawn", Vector3(7, 1.7, 16), Vector3(0, 1.2, 0)],
		# Patrick 2026-12-17: whole-map up/top view + character
		# eye view looking up at sky + scenario.
		["top", Vector3(0, 44, 0.01), Vector3(0, 0, 0)],
		["sky", Vector3(-20, 1.7, 12), Vector3(6, 14, -10)],
	]
	for shot in shots:
		cam.position = shot[1]
		cam.look_at(shot[2], Vector3.UP)
		for i in 8:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://out/shipment-map/%s.png" % shot[0])
		print("SHIPMENT CAPTURE ", shot[0], " ", img.get_size())
	# Minimap proof on a canvas.
	var layer := CanvasLayer.new()
	add_child(layer)
	var mm := Minimap.new()
	mm.position = Vector2(40, 40)
	mm.size = Vector2(720, 462)
	layer.add_child(mm)
	var dummy := Node3D.new()
	dummy.position = Vector3(7, 0, 16)
	add_child(dummy)
	mm.set_actor("self", dummy, Minimap.Kind.SELF)
	mm.set_self_yaw(0.412)
	var enemy := Node3D.new()
	enemy.position = Vector3(-7, 0, -16)
	add_child(enemy)
	mm.set_actor("e1", enemy, Minimap.Kind.ENEMY)
	mm.reveal("e1", 30.0)
	mm.add_ping(Vector3(0, 0, 0), "centre")
	for i in 10:
		await get_tree().process_frame
	var img2 := get_viewport().get_texture().get_image()
	img2.save_png("res://out/shipment-map/minimap.png")
	print("SHIPMENT CAPTURE minimap")
	get_tree().quit()

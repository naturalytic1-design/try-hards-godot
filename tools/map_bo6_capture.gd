extends Node3D
## BO6 small-map audit capture (Worker 4/6, 2026-12-21): the shots a
## map designer judges — overview, top-down lane read, spawn eye view,
## flank lane, centre tunnel mouth, shoulder corridor, minimap.
## Usage: godot --path . tools/map_bo6_capture.tscn -- <outdir>
func _ready() -> void:
	get_window().size = Vector2i(1600, 900)
	var args := OS.get_cmdline_user_args()
	var outdir := "res://out/map-bo6"
	if args.size() > 0:
		outdir = args[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(outdir) if outdir.begins_with("res://") else outdir)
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
		["top", Vector3(0, 52, 0.01), Vector3(0, 0, 0)],
		["spawn-east-eye", Vector3(25.5, 1.7, 0), Vector3(0, 1.3, 0)],
		["spawn-west-eye", Vector3(-25.5, 1.7, -6), Vector3(0, 1.3, -2)],
		["flank-north-lane", Vector3(-19.5, 1.7, -13), Vector3(12, 1.2, -12.5)],
		["centre-tunnel-mouth", Vector3(-14.5, 2.0, 6.5), Vector3(4, 1.3, -0.5)],
		["shoulder-corridor", Vector3(-24, 1.7, 4.5), Vector3(20, 1.4, 4.5)],
		["wall-lane", Vector3(-24, 1.7, -16.8), Vector3(20, 1.4, -16.8)],
	]
	for shot in shots:
		cam.position = shot[1]
		cam.look_at(shot[2], Vector3.UP)
		for i in 8:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := outdir + "/" + String(shot[0]) + ".png"
		img.save_png(path)
		print("MAP CAPTURE ", shot[0], " ", img.get_size(), " -> ", path)
	# Minimap proof: self at east spawn facing west, revealed enemy
	# north-west, ping at centre tunnel.
	var layer := CanvasLayer.new()
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.11)
	bg.size = Vector2(1600, 900)
	layer.add_child(bg)
	var mm := Minimap.new()
	mm.position = Vector2(180, 110)
	mm.size = Vector2(1240, 797)
	layer.add_child(mm)
	var dummy := Node3D.new()
	dummy.position = Vector3(25.5, 0, 0)
	add_child(dummy)
	mm.set_actor("self", dummy, Minimap.Kind.SELF)
	mm.set_self_yaw(1.571)
	var enemy := Node3D.new()
	enemy.position = Vector3(-13, 0, -11)
	add_child(enemy)
	mm.set_actor("e1", enemy, Minimap.Kind.ENEMY)
	mm.reveal("e1", 30.0)
	mm.add_ping(Vector3(0, 0, 0), "centre")
	for i in 10:
		await get_tree().process_frame
	var img2 := get_viewport().get_texture().get_image()
	img2.save_png(outdir + "/minimap.png")
	print("MAP CAPTURE minimap")
	get_tree().quit()

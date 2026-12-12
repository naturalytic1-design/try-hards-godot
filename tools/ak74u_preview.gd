extends SceneTree
var cam: Camera3D
var ap: AnimationPlayer
func shot(name: String) -> void:
	for i in 6: await process_frame
	get_root().get_texture().get_image().save_png("res://out/ak74u-" + name + ".png")
	print("saved ", name)
func _init() -> void:
	var root := Node3D.new(); get_root().add_child(root)
	var we := WorldEnvironment.new(); var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.35,0.45,0.55)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(1,1,1); env.ambient_light_energy = 0.85
	we.environment = env; root.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40,-30,0); root.add_child(sun)
	cam = Camera3D.new(); cam.fov = 80; cam.near = 0.05; root.add_child(cam); cam.current = true
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	doc.append_from_file("res://assets/viewmodel/ak74u-viewmodel.glb", st)
	var rig = doc.generate_scene(st); root.add_child(rig)
	ap = rig.find_child("AnimationPlayer", true, false)
	# HIP: rig offset as in game (gun_root HIP_POS + AK74U_HIP)
	rig.position = Vector3(0.015, -1.56, -0.26)
	ap.play("IDLE"); ap.seek(1.0, true); ap.speed_scale = 0.0
	await shot("hip")
	# ADS
	rig.position = Vector3(-0.062, -1.577, -0.30); cam.fov = 42
	await shot("ads")
	cam.fov = 80; rig.position = Vector3(0.015, -1.56, -0.26)
	for spec in [["draw","DRAW",0.4],["fire","SHOOT",0.15],["reload","RELOAD1",1.1],["reload2","RELOAD2",1.8],["inspect","INSPEC",2.0]]:
		ap.speed_scale = 1.0; ap.play(spec[1]); ap.seek(float(spec[2]), true); ap.speed_scale = 0.0
		await shot(spec[0])
	quit()

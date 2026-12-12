extends SceneTree
func _init() -> void:
	var root := Node3D.new(); get_root().add_child(root)
	var we := WorldEnvironment.new(); var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.35,0.45,0.55)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(1,1,1); env.ambient_light_energy = 0.85
	we.environment = env; root.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40,-30,0); root.add_child(sun)
	var cam := Camera3D.new(); cam.fov = 80; cam.near = 0.05; root.add_child(cam); cam.current = true
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	doc.append_from_file("res://assets/viewmodel/ak74u-viewmodel.glb", st)
	var rig = doc.generate_scene(st); root.add_child(rig)
	rig.position = Vector3(0.015, -1.56, -0.26)
	var ap: AnimationPlayer = rig.find_child("AnimationPlayer", true, false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out/ak74u-frames"))
	var seq = [["DRAW",0.8],["IDLE",1.2],["SHOOT",0.47],["SHOOT",0.47],["RELOAD1",2.23],["IDLE",1.0],["INSPEC",2.5]]
	var frame := 0
	for spec in seq:
		ap.play(spec[0])
		var dur: float = spec[1]
		var steps := int(dur * 15.0)
		for i in steps:
			ap.seek(dur * float(i) / float(maxi(steps,1)), true)
			await process_frame
			get_root().get_texture().get_image().save_png("res://out/ak74u-frames/f%04d.png" % frame)
			frame += 1
	# ADS zoom beat
	ap.play("IDLE"); ap.seek(1.0, true)
	for i in 15:
		var t := float(i) / 14.0
		rig.position = Vector3(0.015, -1.56, -0.26).lerp(Vector3(-0.062, -1.577, -0.30), t)
		cam.fov = lerpf(80.0, 42.0, t)
		await process_frame
		get_root().get_texture().get_image().save_png("res://out/ak74u-frames/f%04d.png" % frame)
		frame += 1
	print("frames ", frame)
	quit()

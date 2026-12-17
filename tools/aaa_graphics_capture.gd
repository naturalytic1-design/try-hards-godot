extends Node3D
## AAA graphics before/after capture. Args: -- before|after
func _ready() -> void:
	var mode := "after"
	for a in OS.get_cmdline_user_args():
		if a in ["before", "after"]:
			mode = a
	get_window().size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out/aaa-graphics"))
	if mode == "before":
		var we := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_SKY
		var sky := Sky.new()
		var m := ProceduralSkyMaterial.new()
		m.sky_top_color = Color(0.35, 0.55, 0.75)
		m.sky_horizon_color = Color(0.85, 0.75, 0.6)
		m.ground_bottom_color = Color(0.2, 0.18, 0.15)
		m.ground_horizon_color = Color(0.7, 0.65, 0.55)
		m.sun_angle_max = 30.0
		sky.sky_material = m
		e.sky = sky
		e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		e.ambient_light_energy = 0.7
		we.environment = e
		add_child(we)
		ArenaNeon.build_arena(self)
	else:
		var gfx: GDScript = load("res://scripts/graphics_aaa.gd")
		add_child(gfx.make_world_environment())
		ArenaNeon.build_arena(self)
		gfx.apply_level(2)
	var cam := Camera3D.new()
	cam.fov = 82.0
	cam.near = 0.05
	cam.far = 220.0
	cam.position = Vector3(-19.0, 2.4, 8.5)
	add_child(cam)
	cam.look_at(Vector3(8.0, 1.0, -3.0), Vector3.UP)
	cam.current = true
	for i in 18:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://out/aaa-graphics/%s.png" % mode)
	print("AAA CAPTURE ", mode, " ", img.get_size())
	get_tree().quit()

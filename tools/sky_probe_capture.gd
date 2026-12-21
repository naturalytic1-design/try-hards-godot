extends Node3D
## Sky probe capture (visual3-sky): sky-only fixed views so sky
## grade iterations compare 1:1 without building a whole arena.
## Args: -- <tag> (default "probe"). Renders
## res://out/sky/<tag>-<view>.jpg at 1280x720. Run under xvfb
## (not --headless: dummy renderer).
const VIEWS := [
	# Spawn-east eye line: looking west, sun glow upper-left.
	["west", Vector3(0.0, 1.7, 0.0), Vector3(-10.0, 2.6, 0.0)],
	# Straight at the baked-shadow sun direction.
	["sunward", Vector3(0.0, 1.7, 0.0), Vector3(-4.26, 8.4, 6.09)],
	# Away from the sun: cloud/horizon read with no glow help.
	["east", Vector3(0.0, 1.7, 0.0), Vector3(10.0, 2.6, 0.0)],
	# Overview pitch: horizon band + below-horizon ground haze.
	["overview", Vector3(0.0, 17.0, 24.0), Vector3(4.0, 0.0, -2.0)],
]

func _ready() -> void:
	var tag := "probe"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		tag = args[0]
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/sky"))
	var gfx: GDScript = load("res://scripts/graphics_aaa.gd")
	add_child(gfx.make_world_environment())
	gfx.apply_level(2)
	# Ground slab + container silhouettes: horizon reference only.
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(240.0, 240.0)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.34, 0.32)
	gm.roughness = 0.95
	ground.material_override = gm
	add_child(ground)
	for spec in [[Vector3(-14.0, 1.3, -6.0), 0.0], [Vector3(-20.0, 1.3, 8.0), 24.0],
			[Vector3(16.0, 1.3, -10.0), -12.0], [Vector3(-30.0, 3.9, 0.0), 0.0]]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(6.1, 2.6, 2.44)
		mi.mesh = box
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.16, 0.24, 0.38)
		bm.roughness = 0.7
		mi.material_override = bm
		mi.position = spec[0]
		mi.rotation_degrees.y = spec[1]
		add_child(mi)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42.0), deg_to_rad(-35.0), 0.0)
	gfx.apply_sun(sun)
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 82.0
	cam.near = 0.05
	cam.far = 400.0
	add_child(cam)
	cam.current = true
	for view in VIEWS:
		cam.position = view[1]
		cam.look_at(view[2], Vector3.UP)
		for i in 8:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := "res://out/sky/%s-%s.jpg" % [tag, view[0]]
		img.save_jpg(path, 0.85)
		print("SKYPROBE ", path, " ", img.get_size())
	get_tree().quit()

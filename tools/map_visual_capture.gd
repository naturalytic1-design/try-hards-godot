extends Node3D
## Map visual pass capture: fixed eye-height views of ArenaNeon so
## before/after frames compare 1:1. Args: -- <tag> (default "shot").
## Renders res://out/map-visual/<tag>-<view>.png at 1600x900.
const VIEWS := [
	["spawn_east", Vector3(25.5, 1.7, 0.0), Vector3(0.0, 1.4, 0.0)],
	["centre_lane", Vector3(-9.0, 1.7, 0.0), Vector3(6.0, 1.3, 0.0)],
	["flank_north", Vector3(-20.0, 1.7, -14.0), Vector3(10.0, 1.2, -13.0)],
	["connector", Vector3(-13.0, 1.7, 16.5), Vector3(-12.5, 1.2, -8.0)],
	["wall_north", Vector3(-4.0, 1.7, -9.0), Vector3(2.0, 1.8, -18.0)],
	["spawn_west", Vector3(-25.5, 1.7, 6.0), Vector3(0.0, 1.4, -2.0)],
	["tunnel_mouth", Vector3(-7.5, 1.7, 3.5), Vector3(4.0, 1.5, 0.0)],
	["overview", Vector3(-30.0, 17.0, 24.0), Vector3(4.0, 0.0, -2.0)],
]

func _ready() -> void:
	var tag := "shot"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		tag = args[0]
	get_window().size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/map-visual"))
	var gfx: GDScript = load("res://scripts/graphics_aaa.gd")
	add_child(gfx.make_world_environment())
	ArenaNeon.build_arena(self)
	gfx.apply_level(2)
	var cam := Camera3D.new()
	cam.fov = 82.0
	cam.near = 0.05
	cam.far = 260.0
	add_child(cam)
	cam.current = true
	for view in VIEWS:
		cam.position = view[1]
		cam.look_at(view[2], Vector3.UP)
		for i in 8:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := "res://out/map-visual/%s-%s.jpg" % [tag, view[0]]
		for attempt in 40:
			if img.save_jpg(path, 0.85) == OK:
				break
			await get_tree().create_timer(3.0).timeout
		print("MAPVIS ", path, " ", img.get_size())
	get_tree().quit()

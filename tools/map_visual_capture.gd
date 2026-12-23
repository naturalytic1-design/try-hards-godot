extends Node3D
## Map visual pass capture: fixed eye-height views of ArenaNeon so
## before/after frames compare 1:1. Args: -- <tag> (default "shot").
## Renders res://out/map-visual/<tag>-<view>.jpg at 1600x900,
## except views carrying [fov, size] overrides (centre_lane).
## layout-exact-dec23: centre_lane is the reference-composition
## frame — camera in the open apron west of centre, offset south,
## yawed 10 deg north, pitched 14 deg down at the wet concrete,
## 20:9 phone aspect + 70 deg vertical FOV like Patrick's
## reference screenshot (the old centred corridor frame at
## FOV 82 read as a symmetric lane, not the reference apron).
const VIEWS := [
	["spawn_east", Vector3(25.5, 1.7, 0.0), Vector3(0.0, 1.4, 0.0)],
	["centre_lane", Vector3(-9.8, 1.7, 2.2), Vector3(9.31, -3.14, -1.17), 70.0, Vector2i(1920, 864)],
	["flank_north", Vector3(-20.0, 1.7, -14.0), Vector3(10.0, 1.2, -13.0)],
	["connector", Vector3(-13.0, 1.7, 16.5), Vector3(-12.5, 1.2, -8.0)],
	["wall_north", Vector3(-4.0, 1.7, -9.0), Vector3(2.0, 1.8, -18.0)],
	["spawn_west", Vector3(-25.5, 1.7, 6.0), Vector3(0.0, 1.4, -2.0)],
	["tunnel_mouth", Vector3(-7.5, 1.7, 3.5), Vector3(4.0, 1.5, 0.0)],
	["overview", Vector3(-30.0, 17.0, 24.0), Vector3(4.0, 0.0, -2.0)],
	# visual3: eye-level container ends (door hardware / back ribs).
	["door_end", Vector3(12.0, 1.7, -7.6), Vector3(12.0, 1.25, -3.05)],
	["door_close", Vector3(10.6, 1.7, -5.0), Vector3(12.0, 1.15, -3.05)],
	["back_end", Vector3(-12.0, 1.7, 7.6), Vector3(-12.0, 1.25, 3.05)],
	["door_rust", Vector3(0.6, 1.7, 7.0), Vector3(-3.95, 1.25, 7.0)],
	# ground-texture-dec22: low grazing ground close-up.
	["ground_close", Vector3(-9.0, 0.55, 3.0), Vector3(-2.5, 0.0, 0.0)],
]

func _ready() -> void:
	var tag := "shot"
	var only: Array = []
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		tag = args[0]
	if args.size() > 1:
		only = args[1].split(",")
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
		if not only.is_empty() and not only.has(view[0]):
			continue
		cam.fov = float(view[3]) if view.size() > 3 else 82.0
		get_window().size = view[4] if view.size() > 4 \
			else Vector2i(1600, 900)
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

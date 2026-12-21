extends Node3D
## Map 2 (Dry Dock) capture: fixed eye-height views so iteration
## frames compare 1:1, plus map-1 regression views after the
## data-driven builder refactor. Args: -- <map_id> <tag>
## (default 1 final). Renders res://out/map2/<tag>-<view>.jpg
## at 1600x900. Run under xvfb (not --headless: dummy renderer).
const VIEWS := {
	0: [
		["spawn_east", Vector3(25.5, 1.7, 0.0), Vector3(0.0, 1.4, 0.0)],
		["centre_lane", Vector3(-9.0, 1.7, 0.0), Vector3(6.0, 1.3, 0.0)],
		["flank_north", Vector3(-20.0, 1.7, -14.0), Vector3(10.0, 1.2, -13.0)],
		["overview", Vector3(-30.0, 17.0, 24.0), Vector3(4.0, 0.0, -2.0)],
	],
	1: [
		["spawn_east", Vector3(25.5, 1.7, 0.0), Vector3(0.0, 1.4, 0.0)],
		["hall_interior", Vector3(-14.0, 1.7, -13.0), Vector3(8.0, 1.3, -13.0)],
		["hall_door", Vector3(23.5, 1.7, -13.0), Vector3(8.0, 1.4, -13.0)],
		["apron_crane", Vector3(-13.5, 1.7, 6.8), Vector3(5.0, 2.2, -2.0)],
		["alley", Vector3(-19.0, 1.7, 15.8), Vector3(6.0, 1.2, 12.5)],
		["roof", Vector3(14.0, 6.4, -13.0), Vector3(-10.0, 0.8, 5.0)],
		["overview", Vector3(-32.0, 20.0, 26.0), Vector3(2.0, 0.0, -2.0)],
	],
}

func _ready() -> void:
	var map_id := 1
	var tag := "final"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		map_id = clampi(int(args[0]), 0, MapCatalog.map_count() - 1)
	if args.size() > 1:
		tag = args[1]
	get_window().size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/map2"))
	var gfx: GDScript = load("res://scripts/graphics_aaa.gd")
	add_child(gfx.make_world_environment())
	ArenaNeon.build_arena(self, MapCatalog.def(map_id))
	gfx.apply_level(2)
	var cam := Camera3D.new()
	cam.fov = 82.0
	cam.near = 0.05
	cam.far = 260.0
	add_child(cam)
	cam.current = true
	for view in VIEWS[map_id]:
		cam.position = view[1]
		cam.look_at(view[2], Vector3.UP)
		for i in 8:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := "res://out/map2/%s-%s.jpg" % [tag, view[0]]
		for attempt in 40:
			if img.save_jpg(path, 0.82) == OK:
				break
			await get_tree().create_timer(3.0).timeout
		print("MAP2CAP ", path, " ", img.get_size())
	get_tree().quit()

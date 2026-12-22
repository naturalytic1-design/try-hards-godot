extends Node3D
## Edge prop density capture (texprops-props): eye-height views
## aimed at the new wall-hugging CC0 clusters on both maps.
## Args: -- <map_id> <tag>. Renders res://out/props/<tag>-<view>.jpg
## at 1600x900. Run under xvfb (not --headless: dummy renderer).
const VIEWS := {
	0: [
		["north_wall", Vector3(6.5, 1.7, -12.8), Vector3(11.6, 0.9, -17.4)],
		["generator_corner", Vector3(-18.0, 1.7, -11.5), Vector3(-25.5, 0.8, -17.4)],
		["tires_divider", Vector3(11.0, 1.7, -13.5), Vector3(9.3, 0.5, -8.6)],
		["overview", Vector3(-30.0, 17.0, 24.0), Vector3(4.0, 0.0, -2.0)],
	],
	1: [
		["hall_back", Vector3(5.0, 1.7, -12.0), Vector3(10.5, 0.8, -17.4)],
		["alley_wall", Vector3(5.0, 1.7, 12.8), Vector3(12.3, 0.7, 17.5)],
		["apron_corner", Vector3(18.5, 1.7, -2.0), Vector3(19.4, 0.8, -8.0)],
		["overview", Vector3(-32.0, 20.0, 26.0), Vector3(2.0, 0.0, -2.0)],
	],
}

func _ready() -> void:
	var map_id := 0
	var tag := "props"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		map_id = clampi(int(args[0]), 0, 1)
	if args.size() > 1:
		tag = args[1]
	get_window().size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/props"))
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
		var path := "res://out/props/%s-%s.jpg" % [tag, view[0]]
		for attempt in 40:
			if img.save_jpg(path, 0.85) == OK:
				break
			await get_tree().create_timer(3.0).timeout
		print("PROPSCAP ", path, " ", img.get_size())
	get_tree().quit()

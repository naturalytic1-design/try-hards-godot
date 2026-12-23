extends Node3D
## lod-sharpen-dec23 capture: same east container (door end at
## x=12, z=-3) from far (spawn west, ~38 m — far LOD chunk +
## natural mip softness) and near (door close, ~3 m — detailed
## LOD chunk + anisotropic sharpness), plus a grazing ground
## frame. Medium tier (the 2019-phone target: anisotropic on,
## mipmap bias 0 since lod-sharpen-dec23). Renders
## res://out/lod-sharpen/<view>.jpg at 1280x720.
## Run (needs a display/llvmpipe, not --headless):
##   godot --path . res://tools/lod_sharpen_capture.tscn
const VIEWS := [
	["far_container", Vector3(-16.0, 7.0, 11.0), Vector3(12.0, 1.3, -3.0)],
	["near_container", Vector3(10.6, 1.7, -5.0), Vector3(12.0, 1.15, -3.05)],
	["ground_grazing", Vector3(-9.0, 0.55, 3.0), Vector3(6.0, 0.0, -1.0)],
]


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/lod-sharpen"))
	var gfx: GDScript = load("res://scripts/graphics_aaa.gd")
	add_child(gfx.make_world_environment())
	ArenaNeon.build_arena(self, MapCatalog.def(0))
	gfx.apply_level(1) # Medium
	var cam := Camera3D.new()
	cam.fov = 82.0
	cam.near = 0.05
	cam.far = 260.0
	add_child(cam)
	cam.current = true
	for view in VIEWS:
		cam.position = view[1]
		cam.look_at(view[2], Vector3.UP)
		for i in 10:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := "res://out/lod-sharpen/%s.jpg" % view[0]
		img.save_jpg(path, 0.88)
		print("LODCAP ", path, " ", img.get_size())
	get_tree().quit()

extends Node3D
## ORM/LUT/decals before/after capture (aaa-orm-trim). Same two
## cameras both modes: the aaa_graphics_capture wide framing plus
## a close wall-base framing where ORM cavity AO, grime streaks,
## ground stains and pock clusters actually read. "before" is the
## c0d0dd4 code (scripts stashed), "after" is this branch; the
## scene build is identical either way. llvmpipe software GL.
## Args: -- before|after
func _ready() -> void:
	var mode := "after"
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a in ["before", "after"]:
			mode = a
		if a in ["wide", "close"]:
			only = a
	get_window().size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/aaa-orm"))
	var gfx: GDScript = load("res://scripts/graphics_aaa.gd")
	add_child(gfx.make_world_environment())
	ArenaNeon.build_arena(self)
	gfx.apply_level(2)
	var shots := {
		"wide": [Vector3(-19.0, 2.4, 8.5), Vector3(8.0, 1.0, -3.0)],
		"close": [Vector3(-8.5, 1.6, -0.5), Vector3(-6.5, 0.6, -6.0)],
	}
	for tag in shots:
		if only != "" and tag != only:
			continue
		var cam := Camera3D.new()
		cam.fov = 82.0
		cam.near = 0.05
		cam.far = 220.0
		cam.position = shots[tag][0]
		add_child(cam)
		cam.look_at(shots[tag][1], Vector3.UP)
		cam.current = true
		for i in 8:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://out/aaa-orm/%s-%s.png" % [mode, tag])
		print("ORM CAPTURE ", mode, " ", tag, " ", img.get_size())
		cam.queue_free()
	get_tree().quit()

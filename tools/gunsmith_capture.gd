## Gunsmith wave-3 proof captures: (1) gunsmith screen with a full
## build (stat bars + delta), (2) modular rig gun wearing the
## attachments. Run:
## xvfb-run -a godot --path . --resolution 1600x900 res://tools/gunsmith_capture.tscn
extends Node3D

const OUT := "res://out/gunsmith-bo6/"

func _ready() -> void:
	get_window().size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_build_set()
	await _capture_ui()
	await _capture_gun()
	get_tree().quit()

func _build_set() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.11, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.80, 0.83, 0.90)
	env.ambient_light_energy = 1.0
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 1.6
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, 140, 0)
	fill.light_energy = 0.7
	add_child(fill)

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("[gunsmith-capture] ", name, " ", img.get_size())

func _full_build() -> Loadout:
	var l := Loadout.new()
	var ak := WeaponDefs.WeaponKind.AK
	l.set_attachment(ak, "optic", "holographic")
	l.set_attachment(ak, "muzzle", "suppressor")
	l.set_attachment(ak, "barrel", "long_barrel")
	l.set_attachment(ak, "grip", "vertical_grip")
	l.set_attachment(ak, "laser", "tac_laser")
	l.set_attachment(ak, "ammo", "extended_mag")
	l.set_attachment(ak, "stock", "tactical_stock")
	l.toggle_perk("quickdraw")
	return l

func _capture_ui() -> void:
	var ui := LoadoutUI.new()
	add_child(ui)
	ui.setup(_full_build())
	ui.show_loadout()
	for i in 8:
		await get_tree().process_frame
	await _shot("gunsmith_screen")
	ui.queue_free()
	await get_tree().process_frame

func _capture_gun() -> void:
	var rig := TryHardsFpvBsRig.new()
	add_child(rig)
	for i in 5:
		await get_tree().process_frame
	rig.set_weapon_viewmodel("mega_ak")
	rig.apply_gunsmith_attachments({
		"optic": "holographic", "muzzle": "suppressor",
		"barrel": "long_barrel", "grip": "vertical_grip",
		"laser": "tac_laser", "ammo": "extended_mag",
		"stock": "tactical_stock"})
	# Attachment meshes are layer 2 (FPV); this camera sees all.
	var cam := Camera3D.new()
	cam.position = Vector3(0.85, 0.28, -0.55)
	cam.fov = 42.0
	add_child(cam)
	cam.look_at(Vector3(0, 0.02, -0.18), Vector3.UP)
	cam.current = true
	for i in 10:
		await get_tree().process_frame
	await _shot("gun_attachments_side")
	cam.position = Vector3(-0.55, 0.42, 0.45)
	cam.look_at(Vector3(0, 0.03, -0.20), Vector3.UP)
	for i in 6:
		await get_tree().process_frame
	await _shot("gun_attachments_rear")

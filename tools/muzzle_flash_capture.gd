extends Node3D
## Muzzle flash capture (Patrick 2026-12-22): side rows AR/shotgun/
## suppressed + shooter-eye view proving muzzle stays uncovered.
func _ready() -> void:
	get_window().size = Vector2i(1400, 800)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/muzzle-flash"))
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.08, 0.09, 0.11)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.5, 0.55, 0.65)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.glow_enabled = true
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 0.7
	add_child(sun)
	var rows := [["ak47", false, 0.78], ["pump_shotgun", false, 0.26],
		["chassis_sniper", false, -0.26], ["ak47", true, -0.78]]
	for row in rows:
		_make_gun(Vector3(-0.55, float(row[2]), 0), String(row[0]), bool(row[1]))
	var cam := Camera3D.new()
	cam.fov = 45.0
	cam.position = Vector3(0.15, 0.0, 2.1)
	add_child(cam)
	cam.look_at(Vector3(0.1, 0, 0), Vector3.UP)
	cam.current = true
	for i in 4:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(
		"res://out/muzzle-flash/side.png")
	# Shooter eye: camera behind/above muzzle, flash forward.
	cam.position = Vector3(-1.05, 1.02, 0.30)
	cam.look_at(Vector3(0.45, 0.72, 0), Vector3.UP)
	for i in 6:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(
		"res://out/muzzle-flash/shooter.png")
	print("MUZZLE CAPTURE done")
	get_tree().quit()

func _make_gun(at: Vector3, gun_id: String, suppressed: bool) -> void:
	var gun := Node3D.new()
	gun.position = at
	gun.rotation.y = -PI / 2.0 # barrel toward +X in side view
	add_child(gun)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.05, 0.06)
	mat.metallic = 0.85
	mat.roughness = 0.4
	var barrel := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.016; cyl.bottom_radius = 0.016; cyl.height = 0.55
	barrel.mesh = cyl
	barrel.material_override = mat
	barrel.rotation.x = PI / 2.0
	barrel.position.z = -0.1
	gun.add_child(barrel)
	var device := MeshInstance3D.new()
	var dc := CylinderMesh.new()
	dc.top_radius = 0.028; dc.bottom_radius = 0.028
	dc.height = 0.16 if suppressed else 0.07
	device.mesh = dc
	device.material_override = mat
	device.rotation.x = PI / 2.0
	device.position.z = -0.4
	gun.add_child(device)
	var sight := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.008, 0.05, 0.008)
	sight.mesh = bm
	sight.material_override = mat
	sight.position = Vector3(0, 0.045, -0.36)
	gun.add_child(sight)
	var flash := EffectsManager.build_flash_node()
	flash.position = Vector3(0, 0, -0.44 if suppressed else -0.435)
	gun.add_child(flash)
	EffectsManager.apply_flash_profile(flash,
		MuzzleFlashProfile.profile_for(gun_id, suppressed))

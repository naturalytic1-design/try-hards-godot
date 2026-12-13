extends Node3D
## Hip FOV slider proof (Patrick 2026-12-13): neon map, CAR-15 hip,
## world camera at 65/90/120 via controller hip_world_fov (slider path).
## Viewmodel SubViewport camera stays 56 in all three.
func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out/fov-slider"))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.15, 0.3, 0.55)
	mat.ground_bottom_color = Color(0.05, 0.05, 0.1)
	sky.sky_material = mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	add_child(sun)
	ArenaNeon.build_arena(self)
	var cam := Camera3D.new()
	cam.near = 0.05
	var spawn: Vector3 = ArenaNeon.get_spawn_points()[0]
	cam.position = spawn + Vector3(0, 1.6, 0)
	cam.rotation.y = ArenaNeon.get_spawn_yaws()[0]
	add_child(cam)
	cam.current = true
	var variant := CodVmVariant.new()
	cam.add_child(variant)
	variant.setup(null, null, null, cam)
	variant.set_process(false)
	var pivot: ViewmodelController = variant._pivot
	pivot.set_process(false)
	var gd := GunData.new()
	gd.viewmodel_id = "car15"
	variant.set_weapon(gd)
	if variant._mod_rig:
		variant._mod_rig.auto_advance = false
		variant._mod_rig.set_process(false)
		variant._mod_rig.force_clip("idle")
	var hud := CanvasLayer.new()
	hud.layer = 10
	add_child(hud)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 48)
	label.position = Vector2(30, 20)
	hud.add_child(label)
	for fov in [65.0, 90.0, 120.0]:
		variant.hip_fov_override = fov
		pivot.ads_weight = 0.0
		for i in 10:
			pivot.update_viewmodel(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, false, true)
			await get_tree().process_frame
		label.text = "HIP FOV %d" % int(fov)
		for i in 4:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://out/fov-slider/fov-%d.png" % int(fov))
		print("FOVCAP ", fov, " main_cam=", cam.fov, " vm_cam=", pivot._vm_camera.fov)
	print("CAPTURE DONE fov")
	get_tree().quit()

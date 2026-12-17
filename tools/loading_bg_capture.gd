extends Node3D
## Loading-screen BG capture (Patrick 2026-12-17): clean bright
## neon arena + AK tac-sprint, no HUD/labels. out/loading/bg-raw.png
var pivot: ViewmodelController
var variant: CodVmVariant
var cam: Camera3D

func _ready() -> void:
	get_window().size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/loading"))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.2, 0.45, 0.85)
	mat.sky_horizon_color = Color(0.65, 0.8, 0.95)
	mat.ground_bottom_color = Color(0.08, 0.1, 0.25)
	sky.sky_material = mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.25
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.12
	env.adjustment_saturation = 1.15
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.light_energy = 1.6
	add_child(sun)
	ArenaNeon.build_arena(self)
	var spawns := ArenaNeon.get_spawn_points()
	var yaws := ArenaNeon.get_spawn_yaws()
	cam = Camera3D.new()
	cam.fov = 88
	cam.near = 0.05
	cam.position = spawns[0] + Vector3(0, 1.62, 0)
	cam.rotation.y = yaws[0] + deg_to_rad(6.0)
	cam.rotation.x = deg_to_rad(-3.0)
	add_child(cam)
	cam.current = true
	variant = CodVmVariant.new()
	cam.add_child(variant)
	variant.setup(null, null, null, cam)
	variant.set_process(false)
	pivot = variant._pivot
	pivot.set_process(false)
	var gd := GunData.new()
	gd.viewmodel_id = "mega_ak"
	variant.set_weapon(gd)
	pivot.set_stance(ViewmodelController.StanceState.TAC_SPRINT)
	pivot.ads_weight = 0.0
	if variant._mod_rig:
		variant._mod_rig.auto_advance = false
		variant._mod_rig.set_process(false)
		variant._mod_rig.force_clip("idle")
	for i in 14:
		pivot.update_viewmodel(1.0 / 15.0, Vector2.ZERO,
			Vector2(0, -1), false, true)
		if variant._mod_rig and variant._mod_rig.visible:
			variant._mod_rig.advance(1.0 / 15.0)
		await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://out/loading/bg-raw.png")
	print("BG CAPTURE DONE ", img.get_size())
	get_tree().quit()

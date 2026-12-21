extends Node3D
## Mega sniper FPV capture: real CodVmVariant + modular rig, each
## sniper equipped via GunData, hip / scope-ADS / bolt-cycle /
## reload stills judged against base-poses/BASE_POSE_SNIPER.jpg.
var pivot: ViewmodelController
var variant: CodVmVariant
var cam: Camera3D
const FPS := 10.0
const OUT := "res://out/mega-sniper/"

func snap(still_name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + still_name + ".png")
	print("still ", still_name)

func run(secs: float, aim: bool, still_at := -1.0, still_name := "") -> void:
	var steps := int(secs * FPS)
	for i in steps:
		var t := float(i) / FPS
		pivot.update_viewmodel(1.0 / FPS, Vector2.ZERO, Vector2.ZERO, aim, true)
		variant.advance_anim(1.0 / FPS)
		if variant._mod_rig and variant._mod_rig.visible:
			variant._mod_rig.advance(1.0 / FPS)
		if still_at >= 0.0 and t >= still_at and still_name != "":
			await snap(still_name)
			still_name = ""
		await get_tree().process_frame

func measure(tag: String) -> void:
	var rig := variant._mod_rig
	print("MEASURE ", tag, " palm_errors=", rig.palm_contact_errors(),
		" clip=", rig.current_clip(),
		" ads_fov=", pivot.ads_world_fov)

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var root := Node3D.new()
	add_child(root)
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
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	root.add_child(sun)
	for spec in [[Vector3(-4, 1, -10), Color(0.1, 0.8, 0.9)],
			[Vector3(4, 1.5, -12), Color(0.9, 0.2, 0.6)],
			[Vector3(0, 0.5, -8), Color(0.2, 0.2, 0.25)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3, 3, 1)
		mi.mesh = bm
		mi.position = spec[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = spec[1]
		mi.material_override = m
		root.add_child(mi)
	cam = Camera3D.new()
	cam.fov = 90
	cam.near = 0.05
	root.add_child(cam)
	cam.current = true
	variant = CodVmVariant.new()
	cam.add_child(variant)
	variant.setup(null, null, null, cam)
	variant.set_process(false)
	pivot = variant._pivot
	pivot.set_process(false)
	for i in 8:
		await get_tree().process_frame
	var guns := [
		[WeaponDefs.WeaponKind.CHASSIS_SNIPER, "chassis"],
		[WeaponDefs.WeaponKind.WOOD_SNIPER, "wood"],
		[WeaponDefs.WeaponKind.BATTLE_MARKSMAN, "marksman"],
	]
	for entry in guns:
		var gun := GunData.load_for_kind(entry[0])
		variant.set_weapon(gun, false)
		await run(0.8, false)
		await run(0.4, false, 0.2, entry[1] + "-hip")
		measure(entry[1] + " hip")
		variant.set_ads(true)
		await run(1.2, true, 1.0, entry[1] + "-ads")
		measure(entry[1] + " ads")
		variant._on_fired()
		await run(1.3, false, 0.55, entry[1] + "-bolt")
		measure(entry[1] + " bolt")
		variant.play_reload_full(gun.reload_empty_secs)
		await run(gun.reload_empty_secs * 0.55, false,
			gun.reload_empty_secs * 0.45, entry[1] + "-reload")
		await run(gun.reload_empty_secs * 0.6, false)
		measure(entry[1] + " reload-done")
	print("CAPTURE DONE")
	get_tree().quit()

extends Node3D
## Iron Rift FPV-look before/after capture (Patrick 2026-12-19):
## drives the real CodVmVariant on a bright range backdrop.
## Usage: godot --path . tools/fpv_look_capture.tscn -- --tag=before
var pivot: ViewmodelController
var variant: CodVmVariant
var cross: Label
var cam: Camera3D
var out_dir := "res://out/fpv-look/before/"
var frame := 0
const FPS := 30.0

func snap(still_name := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir + "frames/f%04d.png" % frame)
	if still_name != "":
		img.save_png(out_dir + still_name + ".png")
		print("still ", still_name)
	frame += 1

func run(secs: float, aim: bool, still_at := -1.0, still_name := "",
		fire_every := 0.0) -> void:
	var steps := int(secs * FPS)
	var next_fire := 0.0
	for i in steps:
		var t := float(i) / FPS
		if fire_every > 0.0 and t >= next_fire:
			next_fire = t + fire_every
			variant._on_fired()
		pivot.update_viewmodel(1.0 / FPS, Vector2.ZERO, Vector2.ZERO, aim, true)
		if variant._mod_rig and variant._mod_rig.visible:
			variant._mod_rig.advance(1.0 / FPS)
		if variant._player:
			variant._player.advance(1.0 / FPS)
		cross.visible = not aim
		var sn := still_name if (still_at >= 0.0 and t >= still_at) else ""
		if sn != "":
			still_name = ""
		await snap(sn)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			out_dir = "res://out/fpv-look/" + a.trim_prefix("--tag=") + "/"
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(out_dir + "frames"))
	var root := Node3D.new()
	add_child(root)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.25, 0.45, 0.75)
	mat.sky_horizon_color = Color(0.75, 0.82, 0.9)
	mat.ground_bottom_color = Color(0.3, 0.32, 0.35)
	mat.ground_horizon_color = Color(0.7, 0.75, 0.8)
	sky.sky_material = mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.2
	root.add_child(sun)
	# bright range: ground + coloured blocks (Iron Rift clip backdrop)
	var ground := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(80, 80)
	ground.mesh = gm
	ground.position = Vector3(0, -1.6, -20)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.55, 0.58, 0.62)
	ground.material_override = gmat
	root.add_child(ground)
	for spec in [[Vector3(-4, 0.5, -12), Vector3(4, 4.5, 1), Color(0.55, 0.25, 0.2)],
			[Vector3(4.5, 0, -14), Vector3(5, 3, 1), Color(0.15, 0.35, 0.5)],
			[Vector3(-1.5, -1.1, -9), Vector3(1, 1, 1), Color(0.75, 0.55, 0.3)],
			[Vector3(2.5, -1.1, -10), Vector3(1, 1, 1), Color(0.75, 0.55, 0.3)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec[1]
		mi.mesh = bm
		mi.position = spec[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = spec[2]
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
	variant._mod_rig.auto_advance = false
	variant._mod_rig.set_process(false)
	if variant._player:
		variant._player.speed_scale = 0.0
	var hud := CanvasLayer.new()
	hud.layer = 10
	root.add_child(hud)
	cross = Label.new()
	cross.name = "Crosshair"
	cross.text = "+"
	cross.add_theme_font_size_override("font_size", 36)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.position = Vector2(-12, -24)
	hud.add_child(cross)
	for i in 10:
		await get_tree().process_frame
	# MP5A5 (modular rig, camo arms target)
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.MP5))
	await run(0.9, false)
	variant._mod_rig.force_clip("idle")
	await run(0.7, false, 0.5, "mp5-hip")
	await run(0.8, false, 0.25, "mp5-hip-fire", 0.1)
	await run(0.6, false)
	variant._mod_rig.force_clip("idle")
	await run(1.1, true, 0.95, "mp5-ads")
	await run(0.8, true, 0.25, "mp5-ads-fire", 0.1)
	await run(0.6, false)
	# AK74U (authored rig, untouched grips)
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.AK))
	await run(0.9, false)
	variant._play("IDLE")
	await run(0.7, false, 0.5, "ak-hip")
	await run(0.8, false, 0.25, "ak-hip-fire", 0.12)
	await run(0.6, false)
	variant._play("IDLE")
	await run(1.1, true, 0.95, "ak-ads")
	await run(0.8, true, 0.25, "ak-ads-fire", 0.12)
	print("frames ", frame)
	print("CAPTURE DONE")
	get_tree().quit()

extends Node3D
## Leaned-gun roll proof (Patrick 2026-12-19): real CodVmVariant,
## MP5 idle -> sustained turn+strafe sway -> fast flick -> settle
## -> ADS (zero roll) -> inspect. Prints pivot rotation per still.
## Usage: godot --path . tools/fpv_roll_capture.tscn
var pivot: ViewmodelController
var variant: CodVmVariant
var cross: Label
var cam: Camera3D
var out_dir := "res://out/fpv-roll/"
var frame := 0
const FPS := 30.0

func snap(still_name := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir + "frames/f%04d.png" % frame)
	if still_name != "":
		img.save_png(out_dir + still_name + ".png")
		print("still ", still_name, " pivot_rot_deg=", pivot.rotation_degrees)
	frame += 1

func run(secs: float, aim: bool, look := Vector2.ZERO,
		move := Vector2.ZERO, still_at := -1.0, still_name := "") -> void:
	var steps := int(secs * FPS)
	for i in steps:
		var t := float(i) / FPS
		# look_delta px-equiv per frame as in game at 60fps
		# (21px = 90deg/s turn); spring target is a position.
		pivot.update_viewmodel(1.0 / FPS, look, move, aim, true)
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
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.MP5))
	await run(0.9, false)
	variant._mod_rig.force_clip("idle")
	await run(0.8, false, Vector2.ZERO, Vector2.ZERO, 0.5, "1-idle")
	# Sustained 90deg/s turn + full strafe: old target roll
	# -(3 + 21*0.256) = -8.4 on hip -4 = -12.4deg leaned.
	await run(1.2, false, Vector2(21, 0), Vector2(1, 0), 0.9, "2-turn-strafe")
	# Fast flick 450deg/s: old target -(3 + 105*0.256) = -29.9,
	# total ~-34deg. Clamped dynamic roll cap is 6deg.
	await run(0.8, false, Vector2(105, 0), Vector2(1, 0), 0.5, "3-fast-flick")
	await run(1.0, false, Vector2.ZERO, Vector2.ZERO, 0.7, "4-settled")
	variant._mod_rig.force_clip("idle")
	await run(1.2, true, Vector2.ZERO, Vector2.ZERO, 0.95, "5-ads")
	await run(0.6, false)
	variant.play_inspect()
	await run(2.2, false, Vector2.ZERO, Vector2.ZERO, 1.1, "6-inspect")
	print("frames ", frame)
	print("CAPTURE DONE")
	get_tree().quit()

extends Node3D
## Directional slide lean proof (Patrick 2026-12-19, gaps 1-2):
## real CodVmVariant MP5, slide stance with lean fed per segment
## (forward / right / left / back), camera roll from the real
## PlayerMovement.slide_camera_roll_deg(), then airborne end
## (stance released, roll eases level — state proof is the
## test_slide airborne test; this shows the read).
## Usage: godot --path . tools/slide_lean_capture.tscn
var pivot: ViewmodelController
var variant: CodVmVariant
var cross: Label
var tag: Label
var cam: Camera3D
var out_dir := "res://out/slide-lean/"
var frame := 0
var lean := Vector2.ZERO
var cam_roll := 0.0
const FPS := 30.0

func snap(still_name := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir + "frames/f%04d.png" % frame)
	if still_name != "":
		img.save_png(out_dir + still_name + ".png")
		print("still ", still_name, " lean=", lean,
			" cam_roll_deg=", snappedf(cam_roll, 0.1),
			" pivot_rot_deg=", pivot.rotation_degrees)
	frame += 1

func run(secs: float, target_lean: Vector2, sliding: bool,
		still_at := -1.0, still_name := "") -> void:
	var steps := int(secs * FPS)
	for i in steps:
		var t := float(i) / FPS
		lean = lean.lerp(target_lean, 1.0 - exp(-8.0 / FPS))
		pivot.set_stance(ViewmodelController.StanceState.SLIDE
			if sliding else ViewmodelController.StanceState.IDLE_WALK)
		pivot.set_slide_lean(lean if sliding else Vector2.ZERO)
		var roll_target := PlayerMovement.slide_camera_roll_deg(lean) \
			if sliding else 0.0
		cam_roll = move_toward(cam_roll, roll_target,
			GameConfig.CAMERA_ROLL_RATE / FPS)
		cam.rotation_degrees.z = cam_roll
		pivot.update_viewmodel(1.0 / FPS, Vector2.ZERO, Vector2.ZERO,
			false, true)
		if variant._mod_rig and variant._mod_rig.visible:
			variant._mod_rig.advance(1.0 / FPS)
		if variant._player:
			variant._player.advance(1.0 / FPS)
		var sn := still_name if (still_at >= 0.0 and t >= still_at) else ""
		if sn != "":
			still_name = ""
		await snap(sn)

func _ready() -> void:
	get_window().size = Vector2i(960, 540)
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
	cross.text = "+"
	cross.add_theme_font_size_override("font_size", 28)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.position = Vector2(-9, -18)
	hud.add_child(cross)
	tag = Label.new()
	tag.add_theme_font_size_override("font_size", 30)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	tag.position = Vector2(24, 18)
	hud.add_child(tag)
	for i in 10:
		await get_tree().process_frame
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.MP5))
	variant._mod_rig.force_clip("idle")
	tag.text = "SLIDE FORWARD"
	await run(1.4, Vector2(0, 1), true, 1.0, "1-forward")
	tag.text = "SLIDE RIGHT"
	await run(1.4, Vector2(1, 0), true, 1.0, "2-right")
	tag.text = "SLIDE LEFT"
	await run(1.4, Vector2(-1, 0), true, 1.0, "3-left")
	tag.text = "SLIDE BACK"
	await run(1.4, Vector2(0, -1), true, 1.0, "4-back")
	tag.text = "OFF LEDGE -> AIR (slide ended)"
	await run(1.4, Vector2.ZERO, false, 1.0, "5-airborne")
	print("frames ", frame)
	print("CAPTURE DONE")
	get_tree().quit()

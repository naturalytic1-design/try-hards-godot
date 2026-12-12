extends Node3D
## CoD VM variant capture: drives real CodVmVariant + controller.
var frame := 0
var pivot: ViewmodelController
var variant: CodVmVariant
var ap: AnimationPlayer
var cross: Label

func snap(name := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://out/codvm/frames/f%04d.png" % frame)
	if name != "":
		img.save_png("res://out/codvm/codvm-" + name + ".png")
		print("still ", name)
	frame += 1

func run(secs: float, clip: String, look: Vector2, move: Vector2, aim: bool, still_at := -1.0, still_name := "") -> void:
	var steps := int(secs * 15.0)
	ap.play(clip)
	for i in steps:
		var t := float(i) / 15.0
		ap.seek(fmod(t, ap.get_animation(clip).length), true)
		ap.speed_scale = 0.0
		pivot.update_viewmodel(1.0 / 15.0, look, move, aim, true)
		cross.visible = not aim
		var sn := still_name if (still_at >= 0.0 and t >= still_at) else ""
		if sn != "": still_name = ""
		await snap(sn)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out/codvm/frames"))
	var root := Node3D.new(); add_child(root)
	var we := WorldEnvironment.new(); var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new(); var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.15, 0.3, 0.55); mat.ground_bottom_color = Color(0.05, 0.05, 0.1)
	sky.sky_material = mat; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	we.environment = env; root.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, -30, 0); root.add_child(sun)
	# neon-ish backdrop boxes
	for spec in [[Vector3(-4,1,-10), Color(0.1,0.8,0.9)], [Vector3(4,1.5,-12), Color(0.9,0.2,0.6)], [Vector3(0,0.5,-8), Color(0.2,0.2,0.25)]]:
		var mi := MeshInstance3D.new(); var bm := BoxMesh.new()
		bm.size = Vector3(3, 3, 1); mi.mesh = bm; mi.position = spec[0]
		var m := StandardMaterial3D.new(); m.albedo_color = spec[1]; mi.material_override = m
		root.add_child(mi)
	var cam := Camera3D.new(); cam.fov = 90; cam.near = 0.05; root.add_child(cam); cam.current = true
	variant = CodVmVariant.new(); cam.add_child(variant)
	variant.setup(null, null, null, cam)
	variant.set_process(false)
	pivot = variant._pivot
	pivot.set_process(false)
	ap = variant._player
	var hud := CanvasLayer.new(); hud.layer = 10; root.add_child(hud)
	cross = Label.new(); cross.name = "Crosshair"; cross.text = "+"
	cross.add_theme_font_size_override("font_size", 36)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.position = Vector2(-12, -24)
	hud.add_child(cross)
	for i in 8: await get_tree().process_frame
	await run(1.0, "DRAW", Vector2.ZERO, Vector2.ZERO, false)
	await run(1.0, "IDLE", Vector2.ZERO, Vector2.ZERO, false, 0.5, "hip")
	await run(1.0, "IDLE", Vector2(14, 0), Vector2.ZERO, false, 0.3, "sway")
	await run(1.0, "IDLE", Vector2(-14, 0), Vector2(1, -1), false, 0.5, "strafe-bob")
	await run(1.2, "IDLE", Vector2.ZERO, Vector2.ZERO, true, 1.0, "ads")
	pivot.add_recoil_impulse(Vector3(0.002, 0.003, 0.025), Vector3(2.2, 0.5, 0.8))
	await run(0.6, "SHOOT", Vector2.ZERO, Vector2.ZERO, true, 0.1, "ads-fire")
	await run(0.8, "IDLE", Vector2.ZERO, Vector2.ZERO, false)
	await run(2.23, "RELOAD1", Vector2.ZERO, Vector2.ZERO, false, 1.1, "reload")
	pivot.set_stance(ViewmodelController.StanceState.SPRINT)
	await run(1.0, "IDLE", Vector2.ZERO, Vector2(0,-1), false, 0.7, "sprint")
	pivot.set_stance(ViewmodelController.StanceState.TAC_SPRINT)
	await run(1.0, "IDLE", Vector2.ZERO, Vector2(0,-1), false, 0.7, "tac-sprint")
	pivot.set_stance(ViewmodelController.StanceState.SLIDE)
	await run(1.0, "IDLE", Vector2.ZERO, Vector2(0,-1), false, 0.7, "slide")
	pivot.set_stance(ViewmodelController.StanceState.CROUCH)
	await run(0.8, "IDLE", Vector2.ZERO, Vector2.ZERO, false, 0.6, "crouch")
	pivot.set_stance(ViewmodelController.StanceState.IDLE_WALK)
	await run(0.8, "IDLE", Vector2.ZERO, Vector2.ZERO, false)
	print("frames ", frame, " ads_weight ", pivot.ads_weight)
	get_tree().quit()

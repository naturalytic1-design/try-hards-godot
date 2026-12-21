extends Node3D
## FPV render proof for Mega LMG/SMG wiring (Patrick 2026-12-21):
## hip / ADS / reload-mid stills per gun through the real CoD
## modular rig (DJMaesen arms, grip IK, per-gun pose data), judged
## before commit. xvfb-run -a godot --path . --resolution 1280x720
## res://tools/mega_lmg_smg_capture.tscn
const OUT := "res://out/mega-lmg-smg/"
const GUNS := ["gpmg", "bullpup_smg", "classic_smg", "folding_smg"]
var rig: TryHardsFpvBsRig
var gun_root: Node3D
var tag: Label


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(OUT))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.9
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.light_energy = 1.2
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 56
	cam.near = 0.01
	cam.current = true
	add_child(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	tag = Label.new()
	tag.position = Vector2(20, 14)
	tag.add_theme_font_size_override("font_size", 34)
	tag.add_theme_color_override("font_color", Color.WHITE)
	layer.add_child(tag)
	gun_root = Node3D.new()
	add_child(gun_root)
	rig = TryHardsFpvBsRig.new()
	rig.position = CodVmVariant.MOD_RIG_OFFSET
	gun_root.add_child(rig)
	rig.auto_advance = false
	rig.set_process(false)
	_run()


func _shot(file: String, label: String) -> void:
	tag.text = label
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OUT + file + ".png")
	print("SHOT ", file)


func _settle(frames: int) -> void:
	for i in frames:
		rig.advance(1.0 / 60.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	rig.advance(0.0)


func _run() -> void:
	for vid in GUNS:
		rig.set_weapon_viewmodel(vid)
		gun_root.position = CodVmVariant.MOD_HIP_POS
		gun_root.rotation_degrees = CodVmVariant.MOD_HIP_ROT
		rig.force_clip("idle")
		await _settle(30)
		await _shot(vid + "-hip", vid + " hip")
		gun_root.position = CodVmVariant.MOD_ADS_POS
		gun_root.rotation_degrees = Vector3.ZERO
		await _settle(10)
		await _shot(vid + "-ads", vid + " ADS")
		gun_root.position = CodVmVariant.MOD_HIP_POS
		gun_root.rotation_degrees = CodVmVariant.MOD_HIP_ROT
		rig.force_clip("reload_full", 1.0)
		await _settle(27) # ~0.45 of the normalized reload
		await _shot(vid + "-reload", vid + " reload mid")
		rig.force_clip("inspect", 1.0)
		await _settle(80)
		await _shot(vid + "-inspect", vid + " inspect")
	print("MEGA-LMG-SMG CAPTURE DONE")
	get_tree().quit()

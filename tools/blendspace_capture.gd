extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## BlendSpace proof capture (Worker 8/10, 2026-12-20): one
## CharacterAnimation driven through the wired blend positions —
## walk diagonal, sprint diagonal, sprint strafe, crouch diagonal,
## sideways slide, lean left/right (Add2). Frames land in
## out/blendspace/frames/; label names the blend position + sample.
## Usage:
##   xvfb-run godot --path . --resolution 960x540 \
##     res://tools/blendspace_capture.tscn
var anim: CharacterAnimation
var tag: Label
var frame := 0
var out_dir := "res://out/blendspace/"

func _ready() -> void:
	get_window().size = Vector2i(960, 540)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(out_dir + "frames"))
	_build_set()
	anim = CharacterAnimation.new()
	add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	var layer := CanvasLayer.new()
	add_child(layer)
	tag = Label.new()
	tag.position = Vector2(24, 16)
	tag.add_theme_font_size_override("font_size", 30)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)
	_run()

func _build_set() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.19, 0.24)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.ambient_light_energy = 0.9
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	for i in range(-8, 9):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.32, 0.35, 0.4) if i % 2 == 0 \
			else Color(0.24, 0.27, 0.32)
		var stripe := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.5, 0.02, 8.0)
		box.material = mat
		stripe.mesh = box
		stripe.position = Vector3(i * 0.5, -0.01, 0)
		add_child(stripe)
	var cam := Camera3D.new()
	cam.fov = 42
	cam.position = Vector3(0, 1.25, -3.4)
	add_child(cam)
	cam.look_at(Vector3(0, 0.95, 0))
	cam.current = true

func _snap() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(
		out_dir + "frames/f%04d.png" % frame)
	frame += 1

func _segment(label: String, speed: float, state: int,
		dir: Vector2, lean: float, seconds: float) -> void:
	tag.text = label
	var steps := int(seconds * 24.0)
	for s in range(steps):
		anim.drive_remote(speed, state, false, dir, 0.0, lean)
		await get_tree().physics_frame
		if s % 6 == 5:
			await _snap()
	print("blendspace capture: ", label, " blend=",
		anim.current_blend_vector(), " sprint_pos=",
		anim.current_sprint_pos(), " crouch_pos=",
		anim.current_crouch_pos(), " slide_dir=",
		anim.current_slide_dir(), " lean=", anim.current_lean_pos())

func _run() -> void:
	var move := CharacterAnimation.RemoteState.MOVE
	await _segment("WALK DIAG FWD-RIGHT (WZ_Walk_Diagonal_Fwd_Right)",
		1.4, move, Vector2(0.707, 0.707), 0.0, 2.0)
	await _segment("SPRINT DIAG FWD-LEFT (WZ_Sprint_Diagonal_Fwd_Left)",
		5.5, move, Vector2(-0.707, 0.707), 0.0, 2.0)
	await _segment("SPRINT STRAFE RIGHT (WZ_Sprint_Right)",
		5.5, move, Vector2(1, 0), 0.0, 2.0)
	await _segment("CROUCH DIAG FWD-LEFT (WZ_Crouch_Diagonal_Forward_Left)",
		2.0, CharacterAnimation.RemoteState.CROUCH,
		Vector2(-0.707, 0.707), 0.0, 2.0)
	await _segment("SLIDE LEFT (WZ_Slide_Left)",
		6.6, CharacterAnimation.RemoteState.SLIDE,
		Vector2(-1, 0), 0.0, 1.6)
	await _segment("IDLE (slide exit)", 0.0,
		CharacterAnimation.RemoteState.IDLE, Vector2(0, 1), 0.0, 1.2)
	await _segment("LEAN LEFT (Add2 lean_left)", 0.0,
		CharacterAnimation.RemoteState.IDLE, Vector2(0, 1), -1.0, 1.6)
	await _segment("LEAN RIGHT (Add2 lean_right)", 0.0,
		CharacterAnimation.RemoteState.IDLE, Vector2(0, 1), 1.0, 1.6)
	print("blendspace capture: done, ", frame, " frames")
	get_tree().quit()

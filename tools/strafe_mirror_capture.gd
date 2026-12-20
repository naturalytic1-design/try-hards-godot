extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Strafe mirror proof (Patrick 2026-12-19): L/R strafe pair side
## by side, then fast pair. Both characters step in place over
## floor stripes; mirrored gaits should read as mirror images with
## identical cadence/step. Usage:
##   godot --path . --resolution 960x540 res://tools/strafe_mirror_capture.tscn
const FPS := 24
var players: Array = []
var tag: Label
var frame := 0
var out_dir := "res://out/strafe-mirror/"

func _ready() -> void:
	get_window().size = Vector2i(960, 540)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir + "frames"))
	_build_set()
	var lib: AnimationLibrary = SharedAnimLibraries.shared_library("shooter")
	for x in [-1.1, 1.1]:
		var rig: Node = load("res://assets/characters/character-ual-standard.glb").instantiate()
		(rig as Node3D).position = Vector3(x, 0, 0)
		(rig as Node3D).rotation.y = PI # face camera (+Z rig -> -Z)
		add_child(rig)
		var player: AnimationPlayer = rig.get_node("AnimationPlayer")
		player.add_animation_library("shooter", lib)
		players.append(player)
	var layer := CanvasLayer.new()
	add_child(layer)
	tag = Label.new()
	tag.position = Vector2(24, 16)
	tag.add_theme_font_size_override("font_size", 32)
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
		mat.albedo_color = Color(0.32, 0.35, 0.4) if i % 2 == 0 else Color(0.24, 0.27, 0.32)
		var stripe := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.5, 0.02, 8.0)
		box.material = mat
		stripe.mesh = box
		stripe.position = Vector3(i * 0.5, -0.01, 0)
		add_child(stripe)
	var cam := Camera3D.new()
	cam.fov = 42
	cam.position = Vector3(0, 1.35, -4.6)
	add_child(cam)
	cam.look_at(Vector3(0, 0.95, 0))
	cam.current = true

func _snap() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out_dir + "frames/f%04d.png" % frame)
	frame += 1

func _segment(label: String, clips: Array, seconds: float) -> void:
	tag.text = label
	for i in range(2):
		players[i].play(clips[i])
		players[i].seek(0.0, true)
	var steps: int = int(seconds * FPS)
	for s in range(steps):
		for p in players:
			p.advance(1.0 / FPS)
		await _snap()

func _run() -> void:
	await _segment("STRAFE LEFT  |  STRAFE RIGHT (mirrored)",
		["shooter/bs_strafe_left", "shooter/bs_strafe_right"], 3.0)
	await _segment("FAST LEFT (mirrored)  |  FAST RIGHT",
		["shooter/bs_strafe_run_left", "shooter/bs_strafe_run_right"], 2.8)
	print("[CAPTURE] frames=", frame)
	get_tree().quit()

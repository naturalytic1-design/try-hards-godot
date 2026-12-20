extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Strafe leg-speed proof (Patrick 2026-12-19 "the legs are too
## fast"): BEFORE step-match rate vs AFTER BlendEngine.STRAFE_RATE_MAX
## cap, side by side at real game strafe speeds. Characters step in
## place; floor stripes scroll at ground speed (treadmill), so the
## cadence difference and the after-side foot slide both read honestly.
##   godot --path . --resolution 960x540 res://tools/strafe_speed_capture.tscn
const FPS := 24
var players: Array = []
var stripes: Array = []
var tag: Label
var frame := 0
var out_dir := "res://out/strafe-speed/"

func _ready() -> void:
	get_window().size = Vector2i(960, 540)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir + "frames"))
	_build_set()
	var lib: AnimationLibrary = SharedAnimLibraries.shared_library("shooter")
	for x in [-1.1, 1.1]:
		var rig: Node = load("res://assets/characters/character-ual-standard.glb").instantiate()
		(rig as Node3D).position = Vector3(x, 0, 0)
		(rig as Node3D).rotation.y = PI
		add_child(rig)
		var player: AnimationPlayer = rig.get_node("AnimationPlayer")
		player.add_animation_library("shooter", lib)
		players.append(player)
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
	for i in range(-10, 11):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.32, 0.35, 0.4) if i % 2 == 0 else Color(0.24, 0.27, 0.32)
		var stripe := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.5, 0.02, 8.0)
		box.material = mat
		stripe.mesh = box
		stripe.position = Vector3(i * 0.5, -0.01, 0)
		add_child(stripe)
		stripes.append(stripe)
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

func _segment(label: String, ground_speed: float, before_rate: float, seconds: float) -> void:
	tag.text = label
	for p in players:
		p.play("shooter/bs_strafe_run_right")
		p.seek(0.0, true)
	var rates := [before_rate, BlendEngine.STRAFE_RATE_MAX] # before = previous 1.25 cap
	var steps: int = int(seconds * FPS)
	for s in range(steps):
		for i in range(2):
			players[i].advance(rates[i] / FPS)
		for stripe in stripes:
			stripe.position.x += ground_speed / FPS
			if stripe.position.x > 5.25:
				stripe.position.x -= 10.5
		await _snap()

func _run() -> void:
	# Patrick "reduce it to 1x": previous 1.25 cap vs new 1.0 cap.
	# Walk strafe 4.8*0.95=4.56 m/s ground speed.
	await _segment("WALK STRAFE  BEFORE 1.25x  |  AFTER 1.0x", 4.56, 1.25, 3.0)
	# Sprint strafe 5.5*0.95=5.23 m/s ground speed.
	await _segment("SPRINT STRAFE  BEFORE 1.25x  |  AFTER 1.0x", 5.23, 1.25, 3.0)
	print("[CAPTURE] frames=", frame)
	get_tree().quit()

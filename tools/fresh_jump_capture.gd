extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Fresh jump TPS proof (Patrick 2026-12-20): in-place + running
## jump through the real CharacterAnimation tree, side + front.
## godot --path . --resolution 960x540 res://tools/fresh_jump_capture.tscn
const FPS := 20
const STEP := 1.0 / FPS
var anim: CharacterAnimation
var body: Node3D
var cam: Camera3D
var tag: Label
var frame := 0
var out_dir := "res://out/fresh-jump/"

func _ready() -> void:
	get_window().size = Vector2i(960, 540)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir + "frames"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir + "stills"))
	_build_set()
	body = Node3D.new(); add_child(body)
	anim = CharacterAnimation.new(); body.add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	var rig: Node = anim.get_child(0)
	if rig is Node3D: (rig as Node3D).rotation.y = PI
	anim.set_manual_advance_step(STEP)
	anim.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var layer := CanvasLayer.new(); add_child(layer)
	tag = Label.new(); tag.position = Vector2(24, 18)
	tag.add_theme_font_size_override("font_size", 34)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)
	_run()

func _build_set() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new(); var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.15, 0.3, 0.55); mat.sky_horizon_color = Color(0.6, 0.7, 0.8)
	mat.ground_bottom_color = Color(0.1, 0.1, 0.12); mat.ground_horizon_color = Color(0.6, 0.7, 0.8)
	sky.sky_material = mat; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0); sun.shadow_enabled = true; add_child(sun)
	var gmat := StandardMaterial3D.new(); gmat.albedo_color = Color(0.3, 0.33, 0.38)
	var plane := PlaneMesh.new(); plane.size = Vector2(60, 60); plane.material = gmat
	var ground := MeshInstance3D.new(); ground.mesh = plane; add_child(ground)
	var sb := StaticBody3D.new(); add_child(sb)
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new(); sb.add_child(cs)
	cam = Camera3D.new(); cam.fov = 50; cam.current = true; add_child(cam)

func _snap(still := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir + "frames/f%04d.png" % frame)
	if still != "": img.save_png(out_dir + "stills/" + still + ".png")
	frame += 1

func _step(state: int, speed: float) -> void:
	anim.drive_remote(speed, state)
	anim.anim_tree.advance(STEP)

func _jump_seq(label: String, speed: float, cam_pos: Vector3, travel: float) -> void:
	tag.text = label
	cam.position = cam_pos
	cam.look_at(Vector3(0, 1.05, body.position.z * 0.4), Vector3.UP)
	body.position = Vector3.ZERO
	# settle idle/move
	for i in range(6):
		_step(CharacterAnimation.RemoteState.MOVE if speed > 0.1 else CharacterAnimation.RemoteState.IDLE, speed)
		await _snap()
	# airborne: body rises/falls on a parabola, travels if running
	var total := 22
	for i in range(total):
		var t := float(i) / float(total - 1)
		body.position = Vector3(0, sin(t * PI) * 0.35, -travel * t)
		if i == 0:
			_step(CharacterAnimation.RemoteState.JUMP, speed)
		else:
			_step(CharacterAnimation.RemoteState.JUMP, speed)
		var still := ""
		if i in [2, 6, 11, 16, 20]:
			still = "%s_%d" % [label.replace(" ", "_").to_lower(), i]
		await _snap(still)
	# land + recover
	body.position = Vector3(0, 0, -travel)
	anim.play_land(false)
	for i in range(10):
		_step(CharacterAnimation.RemoteState.MOVE if speed > 0.1 else CharacterAnimation.RemoteState.IDLE, speed)
		await _snap()

func _run() -> void:
	await _jump_seq("JUMP IN PLACE side", 0.0, Vector3(3.9, 1.5, 0), 0.0)
	await _jump_seq("JUMP IN PLACE front", 0.0, Vector3(0, 1.5, -3.9), 0.0)
	await _jump_seq("RUNNING JUMP side", 5.5, Vector3(3.4, 1.45, -1.2), 2.4)
	await _jump_seq("RUNNING JUMP front", 5.5, Vector3(0, 1.45, -5.2), 2.4)
	print("[fresh_jump_capture] frames=", frame, " last=", anim._last_fresh_jump)
	get_tree().quit()

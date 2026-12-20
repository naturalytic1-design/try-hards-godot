extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Fresh locomotion TPS proof (Patrick 2026-12-20): sprint /
## tac-sprint / crouch-walk + sprint->slide->exit and
## crouch->slide through the real CharacterAnimation tree.
## godot --path . --resolution 960x540 res://tools/fresh_loco_capture.tscn
const FPS := 20
const STEP := 1.0 / FPS
var anim: CharacterAnimation
var body: Node3D
var cam: Camera3D
var tag: Label
var frame := 0
var pelvis_i := -1
var pelvis_log: Array = []
var out_dir := "res://out/fresh-loco/"

func _ready() -> void:
	get_window().size = Vector2i(960, 540)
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
	pelvis_i = anim.skeleton.find_bone("pelvis")
	var layer := CanvasLayer.new(); add_child(layer)
	tag = Label.new(); tag.position = Vector2(24, 18)
	tag.add_theme_font_size_override("font_size", 34)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)
	print("[fresh_loco] fresh sprint=", anim._has_fresh_sprint,
		" tac=", anim._has_fresh_tac, " crouch=", anim._has_fresh_crouch)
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
	cam = Camera3D.new(); cam.fov = 50; cam.current = true; add_child(cam)

func _snap(still := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if still != "":
		get_viewport().get_texture().get_image().save_png(out_dir + "stills/" + still + ".png")
	frame += 1

func _step(state: int, speed: float) -> void:
	anim.drive_remote(speed, state)
	anim.anim_tree.advance(STEP)
	if pelvis_i >= 0:
		pelvis_log.append(anim.skeleton.get_bone_global_pose(pelvis_i).origin.y)

func _seq(label: String, cam_pos: Vector3, phases: Array) -> void:
	# phases: [[state, speed, frames, still_frames...], ...]
	tag.text = label
	cam.position = cam_pos
	cam.look_at(Vector3(0, 0.85, -0.4), Vector3.UP)
	body.position = Vector3.ZERO
	pelvis_log.clear()
	var idx := 0
	for ph in phases:
		for i in range(int(ph[2])):
			_step(int(ph[0]), float(ph[1]))
			var still := ""
			if ph.size() > 3 and i in ph[3]:
				still = "%s_%d" % [label.replace(" ", "_").replace(">", "").to_lower(), idx]
			await _snap(still)
			idx += 1
	var max_jump := 0.0
	for i in range(1, pelvis_log.size()):
		max_jump = maxf(max_jump, absf(pelvis_log[i] - pelvis_log[i - 1]))
	var hand_i := anim.skeleton.find_bone("hand_l")
	var hand_y := anim.skeleton.get_bone_global_pose(hand_i).origin.y if hand_i >= 0 else -1.0
	print("[fresh_loco] ", label, " pelvis min=%.3f max=%.3f max_frame_delta=%.3f lean_w=%.2f sustain=%.2f skid_w=%.2f hand_l_y=%.3f exit=%s" % [
		pelvis_log.min(), pelvis_log.max(), max_jump, anim._slide_lean_w,
		anim._sustain_blend, anim._slide_skid_w, hand_y, anim._last_slide_exit])

func _run() -> void:
	var M := CharacterAnimation.RemoteState.MOVE
	var C := CharacterAnimation.RemoteState.CROUCH
	var S := CharacterAnimation.RemoteState.SLIDE
	await _seq("SPRINT side", Vector3(4.0, 1.4, -0.4),
		[[M, 5.5, 24, [8, 12, 16, 20]]])
	await _seq("SPRINT front", Vector3(0, 1.4, -4.4),
		[[M, 5.5, 24, [10, 16]]])
	await _seq("TAC SPRINT side", Vector3(4.0, 1.4, -0.4),
		[[M, 7.0, 24, [10, 14, 18]]])
	await _seq("CROUCH side", Vector3(3.6, 1.2, -0.4),
		[[C, 2.5, 32, [10, 16, 22, 28]]])
	await _seq("CROUCH front", Vector3(0, 1.2, -4.0),
		[[C, 2.5, 32, [14, 22]]])
	await _seq("SPRINT SLIDE EXIT side", Vector3(4.2, 1.4, -0.6),
		[[M, 5.5, 14, [10]], [S, 6.0, 30, [1, 3, 6, 10, 16, 24]], [M, 5.5, 16, [2, 6, 12]]])
	await _seq("CROUCH SLIDE side", Vector3(3.8, 1.2, -0.6),
		[[C, 2.5, 18, [12]], [S, 4.0, 26, [1, 3, 6, 10, 18]], [C, 2.5, 14, [4, 10]]])
	print("[fresh_loco] done frames=", frame)
	get_tree().quit()

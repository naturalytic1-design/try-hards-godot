extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## WZ full-body expansion QA showcase (Patrick 2026-12-16): every
## generated clip from wz_fullbody_library_ual.res played in-game on
## the real rig + rifle prop, grip-fixed arms (wzfix pattern), body
## travelling in the clip's named direction. The six sprint/pivot
## clips from the authored pack are included for completeness.
## Run: xvfb-run -a --server-args="-screen 0 854x480x24" godot --path . \
##   --resolution 854x480 res://tools/wz_fullbody_showcase.tscn
## Frames: out/wz-fullbody/frames/f####.png, stills out/wz-fullbody/stills/
const FPS := 15
const STEP := 1.0 / FPS
const OUT := "res://out/wz-fullbody/"
const TQ := 2.4

var anim: CharacterAnimation
var body: Node3D
var cam: Camera3D
var ground: MeshInstance3D
var tag: Label
var frame := 0
var cam_yaw := TQ

# [clip, travel dir (x strafe, y forward), speed m/s, secs]
const CLIPS := [
	["WZ_Walk_Forward", Vector2(0, 1), 1.6], ["WZ_Walk_Left", Vector2(-1, 0), 1.2],
	["WZ_Walk_Right", Vector2(1, 0), 1.2],
	["WZ_Walk_Diagonal_Fwd_Left", Vector2(-0.7, 0.7), 1.6],
	["WZ_Walk_Diagonal_Fwd_Right", Vector2(0.7, 0.7), 1.6],
	["WZ_Walk_Diagonal_Back_Left", Vector2(-0.7, -0.7), 1.2],
	["WZ_Walk_Diagonal_Back_Right", Vector2(0.7, -0.7), 1.2],
	["WZ_Run_Forward", Vector2(0, 1), 3.2], ["WZ_Run_Left", Vector2(-1, 0), 2.6],
	["WZ_Run_Right", Vector2(1, 0), 2.6],
	["WZ_Run_Diagonal_Fwd_Left", Vector2(-0.7, 0.7), 3.2],
	["WZ_Run_Diagonal_Fwd_Right", Vector2(0.7, 0.7), 3.2],
	["WZ_Run_Diagonal_Back_Left", Vector2(-0.7, -0.7), 2.4],
	["WZ_Run_Diagonal_Back_Right", Vector2(0.7, -0.7), 2.4],
	["WZ_Sprint_Forward", Vector2(0, 1), 4.6], ["WZ_Sprint_Left", Vector2(-1, 0), 3.6],
	["WZ_Sprint_Right", Vector2(1, 0), 3.6], ["WZ_Sprint_Backward", Vector2(0, -1), 3.0],
	["WZ_Sprint_Diagonal_Fwd_Left", Vector2(-0.7, 0.7), 4.4],
	["WZ_Sprint_Diagonal_Fwd_Right", Vector2(0.7, 0.7), 4.4],
	["WZ_Sprint_Diagonal_Back_Left", Vector2(-0.7, -0.7), 3.2],
	["WZ_Sprint_Diagonal_Back_Right", Vector2(0.7, -0.7), 3.2],
	["WZ_Jump_Start", Vector2(0, 1), 2.0], ["WZ_Jump_Air_Loop", Vector2(0, 1), 2.0],
	["WZ_Jump_Land", Vector2(0, 1), 1.0],
	["WZ_Slide_Start", Vector2(0, 1), 4.0], ["WZ_Slide_Loop", Vector2(0, 1), 4.5],
	["WZ_Slide_Exit", Vector2(0, 1), 2.0], ["WZ_Slide_Cancel", Vector2(0, 1), 3.0],
	["WZ_Slide_Left", Vector2(-1, 0), 4.0], ["WZ_Slide_Right", Vector2(1, 0), 4.0],
	["WZ_Slide_Backward", Vector2(0, -1), 4.0],
	["WZ_Slide_Forward_Left", Vector2(-0.7, 0.7), 4.2],
	["WZ_Slide_Forward_Right", Vector2(0.7, 0.7), 4.2],
	["WZ_Slide_Backward_Left", Vector2(-0.7, -0.7), 4.0],
	["WZ_Slide_Backward_Right", Vector2(0.7, -0.7), 4.0],
	["WZ_Run_Pivot_180_Left", Vector2(0, 1), 2.0],
	["WZ_Run_Pivot_180_Right", Vector2(0, 1), 2.0],
]

func _ready() -> void:
	get_window().size = Vector2i(854, 480)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "frames"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "stills"))
	_build_set()
	_build_character()
	_build_labels()
	_run()

func _build_set() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.15, 0.3, 0.55)
	mat.sky_horizon_color = Color(0.6, 0.7, 0.8)
	mat.ground_bottom_color = Color(0.1, 0.1, 0.12)
	mat.ground_horizon_color = Color(0.6, 0.7, 0.8)
	sky.sky_material = mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		for x in 128:
			img.set_pixel(x, y, Color(0.32, 0.34, 0.38) if ((x / 64) + (y / 64)) % 2 == 0
				else Color(0.22, 0.24, 0.28))
	var tex := ImageTexture.create_from_image(img)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_texture = tex
	gmat.uv1_scale = Vector3(100, 100, 1)
	gmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	plane.material = gmat
	ground = MeshInstance3D.new()
	ground.mesh = plane
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 50
	cam.current = true
	add_child(cam)

func _build_character() -> void:
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	anim = CharacterAnimation.new()
	anim.name = "CharacterAnimation"
	body.add_child(anim)
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	anim.setup(rig_scene, extra, null)
	var rig: Node = anim.get_child(0)
	if rig is Node3D:
		(rig as Node3D).rotation.y = PI
	# Attach the fullbody bank + grip-fixed copies for QA playback.
	var lib: AnimationLibrary = load("res://assets/characters/wz_fullbody_library_ual.res")
	anim.anim_player.add_animation_library("wzfull", lib)
	var grip: Animation = anim.anim_player.get_animation("extra/Pistol_Aim_Neutral")
	var arm_bones: Array = ["clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
		"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"] \
		+ CharacterAnimation.UAL_JUMP_FINGER_BONES_L \
		+ CharacterAnimation.UAL_SLIDE_FINGER_BONES
	var grip_quats := {}
	for bone in arm_bones:
		var track := CharacterAnimation._rotation_track_static(grip, String(bone))
		if track >= 0 and grip.track_get_key_count(track) > 0:
			grip_quats[String(bone)] = grip.track_get_key_value(track, 0)
	var fix := AnimationLibrary.new()
	for row in CLIPS:
		var clip_name: String = row[0]
		if not lib.has_animation(clip_name):
			print("MISSING ", clip_name)
			continue
		var copy: Animation = (lib.get_animation(clip_name) as Animation).duplicate()
		CharacterAnimation.overwrite_arm_tracks(copy, grip_quats)
		CharacterAnimation.apply_muzzle_fix(copy, anim.skeleton, true)
		fix.add_animation(clip_name, copy)
	anim.anim_player.add_animation_library("wzfullfix", fix)
	anim.anim_tree.active = false
	anim.anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	print("wzfull clips=", lib.get_animation_list().size(), " qa=", fix.get_animation_list().size())

func _build_labels() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	tag = Label.new()
	tag.position = Vector2(24, 18)
	tag.add_theme_font_size_override("font_size", 34)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)

func _update_camera() -> void:
	var off := Vector3(sin(cam_yaw), 0, cos(cam_yaw)) * 3.3
	cam.global_position = body.global_position + off + Vector3(0, 1.45, 0)
	cam.look_at(body.global_position + Vector3(0, 0.85, 0), Vector3.UP)
	ground.global_position = Vector3(snappedf(body.global_position.x, 2.0), 0,
		snappedf(body.global_position.z, 2.0))

func _snap(still_name := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "frames/f%04d.png" % frame)
	if still_name != "":
		img.save_png(OUT + "stills/" + still_name + ".png")
	frame += 1

func _run() -> void:
	var only := OS.get_cmdline_user_args()
	for row in CLIPS:
		var clip_name: String = row[0]
		if not only.is_empty() and not clip_name.to_lower().contains(only[0].to_lower()):
			continue
		if not anim.anim_player.has_animation("wzfullfix/" + clip_name):
			continue
		tag.text = clip_name
		print("SEG ", clip_name)
		body.position = Vector3.ZERO
		anim.anim_player.play("wzfullfix/" + clip_name)
		var clip_len: float = anim.anim_player.get_animation("wzfullfix/" + clip_name).length
		var secs := clampf(clip_len, 0.8, 1.5)
		var steps := int(secs * FPS)
		var dir: Vector2 = row[1]
		var speed: float = row[2]
		for i in steps:
			anim.anim_player.advance(STEP)
			anim.pump_modifiers()
			body.position += Vector3(dir.x, 0, -dir.y).normalized() * speed * STEP \
				if dir.length() > 0.01 else Vector3.ZERO
			if clip_name.contains("Jump"):
				var jt := float(i) / float(maxi(steps, 1))
				body.position.y = 0.9 * 4.0 * jt * (1.0 - jt)
			else:
				body.position.y = 0.0
			_update_camera()
			var still := ""
			if i == int(steps * 0.35):
				still = clip_name.to_lower() + "_a"
			elif i == int(steps * 0.7):
				still = clip_name.to_lower() + "_b"
			await _snap(still)
	print("SHOWCASE DONE frames=", frame)
	get_tree().quit()

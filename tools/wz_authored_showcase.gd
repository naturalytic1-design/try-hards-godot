extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## WZ authored pack showcase (Patrick 2026-12-16): the six authored
## clips in-game via drive_remote (remote/bot path) — sprint enter,
## sprint stop + left/right, run pivot left/right (direction change
## at sprint + yaw flick), plus slide/reload interruption checks.
## Run: xvfb-run -a --server-args="-screen 0 960x540x24" godot --path . \
##   --resolution 960x540 res://tools/wz_authored_showcase.tscn
## Frames: out/wz-authored/frames/f####.png, stills out/wz-authored/stills/
const FPS := 20
const STEP := 1.0 / FPS
const OUT := "res://out/wz-authored/"
# Camera yaw: character faces -Z. 0 = back, PI = front,
# PI/2 = side (+X), 2.4 = front 3/4, 0.8 = back 3/4.
const BACK := 0.0
const FRONT := PI
const SIDE := PI / 2.0
const TQ := 2.4

var anim: CharacterAnimation
var body: Node3D
var cam: Camera3D
var ground: MeshInstance3D
var tag: Label
var frame := 0
var cam_yaw := TQ
var cam_dist := 3.0
var cam_height := 1.5
var look_h := 0.85

# [label, cam_yaw, cam_dist, cam_height, look_h, phases]
# phase: [secs, state_name, speed, dir Vector2, body_y_mode]
func _segs() -> Array:
	var only := OS.get_cmdline_user_args()
	if not only.is_empty():
		var filtered: Array = []
		for seg in _all_segs():
			if String(seg[0]).to_lower().contains(only[0].to_lower()):
				filtered.append(seg)
		return filtered
	return _all_segs()

func _all_segs() -> Array:
	# phase: [secs, state, speed, dir, y_mode, turn_rate?]
	return [
		["1 WZ SPRINT ENTER 0.60s", SIDE, 3.4, 1.4, 0.9,
			[[0.8, "IDLE", 0.0, Vector2(0, 1), ""], [1.8, "MOVE", 5.5, Vector2(0, 1), ""]]],
		["2 WZ SPRINT STOP 0.52s", TQ, 3.2, 1.4, 0.9,
			[[1.4, "MOVE", 5.5, Vector2(0, 1), ""], [1.6, "IDLE", 0.0, Vector2(0, 1), ""]]],
		["3 WZ SPRINT STOP LEFT", FRONT, 3.2, 1.4, 0.9,
			[[1.4, "MOVE", 5.5, Vector2(-0.45, 0.89), ""], [1.6, "IDLE", 0.0, Vector2(-0.45, 0.89), ""]]],
		["4 WZ SPRINT STOP RIGHT", FRONT, 3.2, 1.4, 0.9,
			[[1.4, "MOVE", 5.5, Vector2(0.45, 0.89), ""], [1.6, "IDLE", 0.0, Vector2(0.45, 0.89), ""]]],
		["5 WZ RUN PIVOT LEFT 0.44s", TQ, 3.4, 1.5, 0.9,
			[[1.4, "MOVE", 5.5, Vector2(0, 1), ""], [1.6, "MOVE", 5.5, Vector2(-1, 0), ""]]],
		["6 WZ RUN PIVOT RIGHT 0.44s", TQ, 3.4, 1.5, 0.9,
			[[1.4, "MOVE", 5.5, Vector2(0, 1), ""], [1.6, "MOVE", 5.5, Vector2(1, 0), ""]]],
		["7 RUN PIVOT YAW FLICK", SIDE, 3.4, 1.5, 0.9,
			[[1.2, "MOVE", 5.5, Vector2(0, 1), ""], [0.3, "MOVE", 5.5, Vector2(0, 1), "", 3.8],
			 [1.2, "MOVE", 5.5, Vector2(0, 1), ""]]],
		["8 ENTER INTERRUPTED BY SLIDE", SIDE, 3.4, 1.3, 0.8,
			[[0.7, "IDLE", 0.0, Vector2(0, 1), ""], [0.25, "MOVE", 5.5, Vector2(0, 1), ""],
			 [1.0, "SLIDE", 6.6, Vector2(0, 1), ""], [1.2, "MOVE", 4.8, Vector2(0, 1), ""]]],
		["9 STOP THEN SPRINT AGAIN", TQ, 3.4, 1.4, 0.9,
			[[1.2, "MOVE", 5.5, Vector2(0, 1), ""], [0.8, "IDLE", 0.0, Vector2(0, 1), ""],
			 [1.6, "MOVE", 5.5, Vector2(0, 1), ""]]],
		["10 DIAGONAL SPRINT RIGHT", TQ, 3.4, 1.4, 0.9,
			[[2.2, "MOVE", 5.5, Vector2(0.7, 0.7), ""]]],
		["11 DIAGONAL RUN BACK LEFT", TQ, 3.4, 1.4, 0.9,
			[[2.2, "MOVE", 4.8, Vector2(-0.7, -0.7), ""]]],
		["12 SLIDE CANCEL AT SPEED", SIDE, 3.4, 1.3, 0.8,
			[[1.0, "MOVE", 5.5, Vector2(0, 1), ""], [0.9, "SLIDE", 6.6, Vector2(0, 1), ""],
			 [1.6, "MOVE", 5.5, Vector2(0, 1), ""]]],
	]

func _ready() -> void:
	get_window().size = Vector2i(960, 540)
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
		(rig as Node3D).rotation.y = PI # UAL faces +Z, body faces -Z
	anim.set_manual_advance_step(STEP)
	anim.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	print("wz_pack=", anim.has_wz_pack(), " wz_authored=", anim.has_wz_authored())

func _build_labels() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	tag = Label.new()
	tag.position = Vector2(24, 18)
	tag.add_theme_font_size_override("font_size", 36)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)

func _update_camera() -> void:
	var off := Vector3(sin(cam_yaw), 0, cos(cam_yaw)) * cam_dist
	cam.global_position = body.global_position + off + Vector3(0, cam_height, 0)
	cam.look_at(body.global_position + Vector3(0, look_h, 0), Vector3.UP)
	ground.global_position = Vector3(snappedf(body.global_position.x, 2.0), 0,
		snappedf(body.global_position.z, 2.0))

func _snap(still_name := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "frames/f%04d.png" % frame)
	if still_name != "":
		img.save_png(OUT + "stills/" + still_name + ".png")
		print("still ", still_name)
	frame += 1

func _state(name: String) -> int:
	match name:
		"IDLE": return CharacterAnimation.RemoteState.IDLE
		"MOVE", "ADS": return CharacterAnimation.RemoteState.MOVE
		"CROUCH": return CharacterAnimation.RemoteState.CROUCH
		"PRONE": return CharacterAnimation.RemoteState.PRONE
		"JUMP": return CharacterAnimation.RemoteState.JUMP
		"SLIDE": return CharacterAnimation.RemoteState.SLIDE
		"DIVE": return CharacterAnimation.RemoteState.DIVE
	return CharacterAnimation.RemoteState.IDLE

func _run() -> void:
	for i in 10:
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		anim.anim_tree.advance(STEP)
		anim.pump_modifiers()
	_update_camera()
	await _snap()
	frame = 0
	for seg in _segs():
		var label: String = seg[0]
		tag.text = label
		print("SEG ", label)
		var yaw_target: float = seg[1]
		cam_dist = seg[2]
		cam_height = seg[3]
		look_h = seg[4]
		var phases: Array = seg[5]
		var total := 0.0
		for ph in phases:
			total += float(ph[0])
		var still_marks := {int(total * FPS * 0.45): "_a",
			int(total * FPS * 0.62): "_b", int(total * FPS * 0.8): "_c"}
		var step_i := 0
		for ph in phases:
			var secs: float = ph[0]
			var state_name: String = ph[1]
			var speed: float = ph[2]
			var dir: Vector2 = ph[3]
			var y_mode: String = ph[4]
			var steps := int(secs * FPS)
			for i in steps:
				var d := wrapf(yaw_target - cam_yaw, -PI, PI)
				cam_yaw += d * clampf(STEP * 3.0, 0.0, 1.0)
				anim.drive_remote(speed, _state(state_name),
					state_name == "ADS", dir, 0.0, 0.0, 0,
					float(ph[5]) if ph.size() > 5 else 0.0)
				anim.anim_tree.advance(STEP)
				anim.pump_modifiers()
				var vel := Vector3(dir.x, 0, -dir.y).normalized() * speed \
					if dir.length() > 0.01 else Vector3.ZERO
				body.position += vel * STEP
				if y_mode == "jump":
					var jt := float(i) / float(maxi(steps, 1))
					body.position.y = 1.1 * 4.0 * jt * (1.0 - jt)
				elif y_mode == "dive":
					var jt2 := float(i) / float(maxi(steps, 1))
					body.position.y = 0.55 * 4.0 * jt2 * (1.0 - jt2)
				else:
					body.position.y = 0.0
				_update_camera()
				var still := ""
				if still_marks.has(step_i):
					still = label.to_lower().replace(" ", "_").replace("/", "_") \
						.replace("(", "").replace(")", "").replace("+", "plus") \
						+ String(still_marks[step_i])
				await _snap(still)
				step_i += 1
	print("SHOWCASE DONE frames=", frame)
	get_tree().quit()

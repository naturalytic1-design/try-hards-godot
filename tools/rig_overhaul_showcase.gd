extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Rig-overhaul showcase (Patrick 2026-12-15): real CharacterAnimation
## driven via drive_remote (remote/bot path), manual tree advance
## 1/20 s per captured frame. Sequences: crouch 8-way, prone crawl
## 4-dir + entry/exit, sprint enter/stop (+variants), jump/land,
## slide/dive regression, sprint vs tac. Camera front/side/back/3-4.
## Run: xvfb-run -a --server-args="-screen 0 960x540x24" godot --path . \
##   --resolution 960x540 res://tools/rig_overhaul_showcase.tscn
## Frames: out/rig-overhaul/frames/f####.png, stills out/rig-overhaul/stills/
const FPS := 20
const STEP := 1.0 / FPS
const OUT := "res://out/rig-overhaul/"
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
	var crouch: Array = []
	for spec in [["CROUCH FWD", Vector2(0, 1), SIDE], ["CROUCH FWD-LEFT", Vector2(-0.7, 0.7), TQ],
			["CROUCH LEFT", Vector2(-1, 0), FRONT], ["CROUCH BACK-LEFT", Vector2(-0.7, -0.7), BACK],
			["CROUCH BACK", Vector2(0, -1), SIDE], ["CROUCH BACK-RIGHT", Vector2(0.7, -0.7), 0.8],
			["CROUCH RIGHT", Vector2(1, 0), FRONT], ["CROUCH FWD-RIGHT", Vector2(0.7, 0.7), TQ]]:
		crouch.append([spec[0], spec[2], 2.6, 1.1, 0.55,
			[[1.6, "CROUCH", 2.5, spec[1], ""]]])
	var prone: Array = []
	for spec in [["PRONE CRAWL FWD", Vector2(0, 1), SIDE], ["PRONE CRAWL LEFT", Vector2(-1, 0), FRONT],
			["PRONE CRAWL BACK", Vector2(0, -1), TQ], ["PRONE CRAWL RIGHT", Vector2(1, 0), BACK]]:
		prone.append([spec[0], spec[2], 2.8, 1.0, 0.3,
			[[2.0, "PRONE", 2.0, spec[1], ""]]])
	return [
		["IDLE", TQ, 3.0, 1.5, 0.9, [[1.2, "IDLE", 0.0, Vector2(0, 1), ""]]],
		["WALK", SIDE, 3.2, 1.4, 0.9, [[1.6, "MOVE", 4.8, Vector2(0, 1), ""]]],
		["SPRINT ENTER + SPRINT", SIDE, 3.4, 1.4, 0.9,
			[[1.0, "MOVE", 4.8, Vector2(0, 1), ""], [1.8, "MOVE", 5.5, Vector2(0, 1), ""]]],
		["SPRINT STOP", TQ, 3.2, 1.4, 0.9,
			[[1.2, "MOVE", 5.5, Vector2(0, 1), ""], [1.6, "IDLE", 0.0, Vector2(0, 1), ""]]],
		["SPRINT STOP LEFT", FRONT, 3.2, 1.4, 0.9,
			[[1.2, "MOVE", 5.5, Vector2(-1, 0), ""], [1.6, "IDLE", 0.0, Vector2(-1, 0), ""]]],
		["SPRINT STOP RIGHT", FRONT, 3.2, 1.4, 0.9,
			[[1.2, "MOVE", 5.5, Vector2(1, 0), ""], [1.6, "IDLE", 0.0, Vector2(1, 0), ""]]],
		["TAC SPRINT", SIDE, 3.4, 1.4, 0.9, [[1.8, "MOVE", 7.0, Vector2(0, 1), ""]]],
		["SPRINT (compare tac)", SIDE, 3.4, 1.4, 0.9, [[1.8, "MOVE", 5.5, Vector2(0, 1), ""]]],
		["CROUCH ENTER/EXIT", TQ, 2.8, 1.2, 0.7,
			[[1.0, "IDLE", 0.0, Vector2(0, 1), ""], [1.2, "CROUCH", 0.0, Vector2(0, 1), ""],
			 [1.2, "IDLE", 0.0, Vector2(0, 1), ""]]],
	] + crouch + [
		["PRONE ENTRY", SIDE, 3.0, 1.2, 0.5,
			[[0.8, "IDLE", 0.0, Vector2(0, 1), ""], [1.6, "PRONE", 0.0, Vector2(0, 1), ""]]],
	] + prone + [
		["PRONE EXIT", TQ, 3.0, 1.2, 0.6,
			[[1.0, "PRONE", 0.0, Vector2(0, 1), ""], [1.6, "IDLE", 0.0, Vector2(0, 1), ""]]],
		["JUMP + LAND", SIDE, 3.4, 1.5, 0.9,
			[[0.8, "MOVE", 4.8, Vector2(0, 1), ""], [0.85, "JUMP", 4.8, Vector2(0, 1), "jump"],
			 [1.4, "IDLE", 0.0, Vector2(0, 1), ""]]],
		["SLIDE (regression)", SIDE, 3.4, 1.3, 0.7,
			[[0.8, "MOVE", 5.5, Vector2(0, 1), ""], [1.4, "SLIDE", 5.0, Vector2(0, 1), ""],
			 [1.2, "MOVE", 4.8, Vector2(0, 1), ""]]],
		["DIVE -> PRONE (regression)", TQ, 3.2, 1.3, 0.6,
			[[0.8, "MOVE", 5.5, Vector2(0, 1), ""], [1.0, "DIVE", 5.0, Vector2(0, 1), "dive"],
			 [1.6, "PRONE", 0.0, Vector2(0, 1), ""], [1.4, "IDLE", 0.0, Vector2(0, 1), ""]]],
		["ADS DIAGONAL (blend)", TQ, 3.0, 1.5, 0.95,
			[[1.8, "ADS", 2.0, Vector2(0.7, 0.7), ""]]],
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
	print("rig_overhaul=", anim.has_rig_overhaul())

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
		var still_at := int(total * FPS * 0.62)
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
					state_name == "ADS", dir)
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
				if step_i == still_at:
					still = label.to_lower().replace(" ", "_").replace("/", "_") \
						.replace("(", "").replace(")", "").replace("+", "plus")
				await _snap(still)
				step_i += 1
	print("SHOWCASE DONE frames=", frame)
	get_tree().quit()

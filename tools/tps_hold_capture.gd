extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## TPS weapon-hold visual test: every gun x state x view stills +
## a movement/action video frame sequence, with palm-contact
## measurements printed per state. Character faces -Z (rig yaw PI).
## Views: front (cam -Z), side (cam +X, gun side), back (+Z),
## three-quarter front-right. Close framing on the upper body so
## hands/gun contact is judgeable.
## Run: xvfb-run -a godot --path . --resolution 960x720 \
##   res://tools/tps_hold_capture.tscn
const STEP := 1.0 / 30.0
const OUT := "res://out/tps-hold/"
const GUNS := ["mp5", "ak47", "glock", "colt1911"]
const VIEWS := {"front": 0.0, "side": PI / 2.0, "back": PI, "tq": 0.7}

var anim: CharacterAnimation
var body: Node3D
var cam: Camera3D
var tag: Label
var video_frame := 0

func _ready() -> void:
	get_window().size = Vector2i(960, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "video"))
	_build_set()
	body = Node3D.new()
	add_child(body)
	anim = CharacterAnimation.new()
	body.add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	(anim.get_child(0) as Node3D).rotation.y = PI
	anim.set_manual_advance_step(STEP)
	anim.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_run()

func _build_set() -> void:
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
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 140, 0)
	fill.light_energy = 0.5
	add_child(fill)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.25, 0.26, 0.29)
	plane.material = gm
	ground.mesh = plane
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 42
	cam.current = true
	add_child(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	tag = Label.new()
	tag.position = Vector2(20, 14)
	tag.add_theme_font_size_override("font_size", 34)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)

func _set_cam(yaw: float, dist := 1.9, height := 1.45, look_y := 1.15) -> void:
	# yaw 0 = in front of character (character faces -Z)
	var off := Vector3(sin(yaw), 0, -cos(yaw)) * dist
	cam.global_position = off + Vector3(0, height, 0)
	cam.look_at(Vector3(0, look_y, 0), Vector3.UP)

func _drive(steps: int, speed: float, state: int, ads: bool,
		dir := Vector2(0, 1), fire_every := 0) -> void:
	for i in steps:
		anim.drive_remote(speed, state, ads, dir)
		if fire_every > 0 and i % fire_every == 0:
			anim.play_fire()
		anim.anim_tree.advance(STEP)
		anim.pump_modifiers()

func _snap(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	var palm := anim.palm_contact_distances()
	var wrist := anim.hand_marker_distances()
	print("[TPSHOLD] %s palm_r=%.3f palm_l=%.3f wrist_l=%.3f pose=%s ik=%s" % [
		name, palm.x, palm.y, wrist.y, anim.finger_pose_name(),
		str(anim.ik_weights().snapped(Vector2.ONE * 0.01))])

func _state_stills(gun: String, state: String) -> void:
	tag.text = "%s %s" % [gun, state]
	for view in VIEWS:
		_set_cam(VIEWS[view])
		await _snap("%s-%s-%s" % [gun, state, view])

func _run() -> void:
	var I := CharacterAnimation.RemoteState.IDLE
	var M := CharacterAnimation.RemoteState.MOVE
	for gun in GUNS:
		anim.set_tps_weapon(gun)
		_drive(60, 0.0, I, false)
		await _state_stills(gun, "idle")
		_drive(60, 0.0, I, true)
		await _state_stills(gun, "ads")
		_drive(45, 2.2, M, false)
		await _state_stills(gun, "walk")
		# reload mid (left hand on mag, clip-driven)
		_drive(30, 0.0, I, true)
		anim.play_reload(gun == "mp5" or gun == "ak47", 2.0)
		_drive(28, 0.0, I, true)
		await _state_stills(gun, "reload")
		_drive(75, 0.0, I, false) # let reload finish/release
		# swap mid-draw (hand reaching back, prop hidden window)
		anim.play_swap()
		_drive(8, 0.0, I, false)
		await _state_stills(gun, "swap")
		_drive(40, 0.0, I, false)
	# Video: CAR-15 then D9 — idle, walk, ads+fire, reload, swap.
	for gun in ["mp5", "glock"]:
		anim.set_tps_weapon(gun)
		tag.text = gun + " video"
		var seq := [
			[30, 0.0, I, false, 0], [60, 2.6, M, false, 0],
			[45, 0.0, I, true, 4], [30, 2.0, M, true, 0],
		]
		for s in seq:
			for i in s[0]:
				anim.drive_remote(s[1], s[2], s[3])
				if s[4] > 0 and i % s[4] == 0:
					anim.play_fire()
				anim.anim_tree.advance(STEP)
				anim.pump_modifiers()
				_set_cam(0.7 + 0.35 * sin(float(video_frame) * 0.02), 2.2, 1.5, 1.1)
				await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png(
					OUT + "video/v%04d.png" % video_frame)
				video_frame += 1
		anim.play_reload(gun == "mp5", 2.0)
		for i in 60:
			anim.drive_remote(0.0, I, true)
			anim.anim_tree.advance(STEP)
			anim.pump_modifiers()
			_set_cam(1.2, 2.0, 1.45, 1.15)
			await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(
				OUT + "video/v%04d.png" % video_frame)
			video_frame += 1
		anim.play_swap()
		for i in 30:
			anim.drive_remote(0.0, I, false)
			anim.anim_tree.advance(STEP)
			anim.pump_modifiers()
			_set_cam(2.4, 2.2, 1.5, 1.1)
			await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(
				OUT + "video/v%04d.png" % video_frame)
			video_frame += 1
	print("[TPSHOLD] DONE video_frames=", video_frame)
	get_tree().quit()

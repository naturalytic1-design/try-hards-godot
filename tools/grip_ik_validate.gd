extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## One-gun grip-socket + hand-IK validation (Patrick 2026-12-20):
## MP5 through ready / sprint (fresh gait) / tac / reload poses,
## palm-contact distances to grip+foregrip sockets printed, stills
## rendered. No baked pose is deleted by this check.
## xvfb-run -a godot --path . --resolution 960x720 res://tools/grip_ik_validate.tscn
const STEP := 1.0 / 30.0
const OUT := "res://out/grip-ik/"
var anim: CharacterAnimation
var cam: Camera3D
var tag: Label

func _ready() -> void:
	get_window().size = Vector2i(960, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.9
	we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0); sun.light_energy = 1.2
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new(); plane.size = Vector2(30, 30)
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.25, 0.26, 0.29)
	plane.material = gm; ground.mesh = plane; add_child(ground)
	cam = Camera3D.new(); cam.fov = 42; cam.current = true; add_child(cam)
	var layer := CanvasLayer.new(); add_child(layer)
	tag = Label.new(); tag.position = Vector2(20, 14)
	tag.add_theme_font_size_override("font_size", 34)
	tag.add_theme_color_override("font_color", Color.WHITE)
	layer.add_child(tag)
	anim = CharacterAnimation.new(); add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	(anim.get_child(0) as Node3D).rotation.y = PI
	anim.set_manual_advance_step(STEP)
	anim.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim.set_tps_weapon("mp5")
	_run()

func _drive(steps: int, speed: float, state: int, ads := false) -> void:
	for i in steps:
		anim.drive_remote(speed, state, ads)
		anim.anim_tree.advance(STEP)
		anim.pump_modifiers()

func _snap(name: String) -> void:
	for view in {"front": 0.0, "side": PI / 2.0, "tq": 0.7}:
		var yaw: float = {"front": 0.0, "side": PI / 2.0, "tq": 0.7}[view]
		cam.global_position = Vector3(sin(yaw), 0, -cos(yaw)) * 1.9 + Vector3(0, 1.45, 0)
		cam.look_at(Vector3(0, 1.15, 0), Vector3.UP)
		tag.text = "mp5 " + name + " " + view
		await get_tree().process_frame
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(OUT + name + "-" + view + ".png")
	var palm := anim.palm_contact_distances()
	var wrist := anim.hand_marker_distances()
	print("[GRIPIK] %s palm_r=%.3f palm_l=%.3f wrist_r=%.3f wrist_l=%.3f ik=%s" % [
		name, palm.x, palm.y, wrist.x, wrist.y,
		str(anim.ik_weights().snapped(Vector2.ONE * 0.01))])

func _run() -> void:
	var I := CharacterAnimation.RemoteState.IDLE
	var M := CharacterAnimation.RemoteState.MOVE
	_drive(60, 0.0, I)
	await _snap("ready")
	_drive(60, 5.5, M)
	await _snap("sprint")
	_drive(60, 7.0, M)
	await _snap("tac")
	_drive(30, 0.0, I, true)
	anim.play_reload(true, 2.0)
	_drive(28, 0.0, I, true)
	await _snap("reload")
	_drive(75, 0.0, I)
	await _snap("ready-after-reload")
	print("[GRIPIK] done")
	get_tree().quit()

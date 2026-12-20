extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Before/after weapon-placement stability reel (Patrick 2026-12-17):
## walk -> jog -> aim/ADS walk -> weapon swap, same deterministic
## drive_remote sequence on both sides of the hand_*_wep change.
## Prints palm-contact + muzzle angular-step metrics per segment.
## Run: xvfb-run -a godot --path . --resolution 960x540 \
##   res://tools/weapon_bone_capture.tscn -- --label=before
const STEP := 1.0 / 20.0
var label := "before"
var anim: CharacterAnimation
var cam: Camera3D
var tag: Label
var frame := 0
var _prev_muzzle_dir := Vector3.ZERO
var _seg := ""
var _stats := {}

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--label="):
			label = arg.trim_prefix("--label=")
	get_window().size = Vector2i(960, 540)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(
		"res://out/weapon-bones/" + label))
	_build_set()
	var body := Node3D.new()
	add_child(body)
	anim = CharacterAnimation.new()
	body.add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	(anim.get_child(0) as Node3D).rotation.y = PI # character faces -Z
	anim.set_manual_advance_step(STEP)
	anim.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim.set_tps_weapon("ak47")
	_run()

func _build_set() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.13, 0.16, 0.21)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.82, 0.9)
	env.ambient_light_energy = 0.95
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.24, 0.26, 0.3)
	plane.material = gm
	ground.mesh = plane
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 42
	cam.current = true
	# Front-right three-quarter: gun, both hands and muzzle readable.
	cam.global_position = Vector3(1.55, 1.55, -2.15)
	add_child(cam)
	cam.look_at(Vector3(0, 1.05, 0), Vector3.UP)
	var layer := CanvasLayer.new()
	add_child(layer)
	tag = Label.new()
	tag.position = Vector2(22, 14)
	tag.add_theme_font_size_override("font_size", 36)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)

func _begin(seg: String) -> void:
	_seg = seg
	_prev_muzzle_dir = Vector3.ZERO
	_stats[seg] = {"n": 0, "palm_r": 0.0, "palm_l": 0.0,
		"palm_r_max": 0.0, "palm_l_max": 0.0, "ang": 0.0, "ang_max": 0.0}
	tag.text = "%s  %s" % [label.to_upper(), seg]

func _sample() -> void:
	var palm := anim.palm_contact_distances()
	var muzzle := anim.muzzle_marker()
	var dir := Vector3.ZERO
	if muzzle != null:
		dir = (-muzzle.global_transform.basis.z).normalized()
	var s: Dictionary = _stats[_seg]
	s["n"] = int(s["n"]) + 1
	s["palm_r"] = float(s["palm_r"]) + palm.x
	s["palm_l"] = float(s["palm_l"]) + palm.y
	s["palm_r_max"] = maxf(float(s["palm_r_max"]), palm.x)
	s["palm_l_max"] = maxf(float(s["palm_l_max"]), palm.y)
	if _prev_muzzle_dir != Vector3.ZERO and dir != Vector3.ZERO:
		var ang := rad_to_deg(_prev_muzzle_dir.angle_to(dir))
		s["ang"] = float(s["ang"]) + ang
		s["ang_max"] = maxf(float(s["ang_max"]), ang)
	_prev_muzzle_dir = dir

func _step(speed: float, state: int, ads: bool) -> void:
	anim.drive_remote(speed, state, ads)
	anim.anim_tree.advance(STEP)
	anim.pump_modifiers()
	_sample()
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(
		"res://out/weapon-bones/%s/f%04d.png" % [label, frame])
	frame += 1

func _run() -> void:
	var I := CharacterAnimation.RemoteState.IDLE
	var M := CharacterAnimation.RemoteState.MOVE
	# Warm-up / settle (not captured, not measured).
	for i in 40:
		anim.drive_remote(0.0, I, false)
		anim.anim_tree.advance(STEP)
		anim.pump_modifiers()
	_begin("WALK")
	for i in 40:
		await _step(2.2, M, false)
	_begin("JOG")
	for i in 40:
		await _step(4.8, M, false)
	_begin("AIM ADS")
	for i in 25:
		await _step(0.0, I, true)
	for i in 35:
		await _step(2.0, M, true)
	_begin("SWAP")
	for i in 15:
		await _step(0.0, I, false)
	anim.play_swap()
	for i in 8:
		await _step(0.0, I, false)
	anim.set_tps_weapon("glock")
	for i in 32:
		await _step(0.0, I, false)
	anim.play_swap()
	for i in 8:
		await _step(0.0, I, false)
	anim.set_tps_weapon("ak47")
	for i in 32:
		await _step(2.2, M, false)
	for seg in _stats:
		var s: Dictionary = _stats[seg]
		var n := maxi(int(s["n"]), 1)
		print("[WEPBONE] %s %s frames=%d palm_r_mean=%.4f palm_r_max=%.4f palm_l_mean=%.4f palm_l_max=%.4f muzzle_step_mean_deg=%.3f muzzle_step_max_deg=%.3f" % [
			label, seg, n, float(s["palm_r"]) / n, float(s["palm_r_max"]),
			float(s["palm_l"]) / n, float(s["palm_l_max"]),
			float(s["ang"]) / n, float(s["ang_max"])])
	var bones := []
	if anim.skeleton != null:
		for bn in ["hand_l", "hand_r", "hand_l_wep", "hand_r_wep"]:
			bones.append("%s=%d" % [bn, anim.skeleton.find_bone(bn)])
	print("[WEPBONE] %s bones %s prop=%s frames=%d" % [
		label, " ".join(bones), str(anim.get("_prof_prop_bone")), frame])
	get_tree().quit()

extends Node3D
## Operator kit visual gate: WorldModel (merged bot body = what
## enemies see) in idle/ADS/run/crouch x front/side/back/three-quarter,
## all three outfits, head/torso close-ups. Character faces -Z.
## Run: xvfb-run -a godot --path . --resolution 900x1100 \
##   res://tools/operator_capture.tscn
const STEP := 1.0 / 30.0
const OUT := "res://out/operator/"

var anim: CharacterAnimation
var wm: WorldModel
var cam: Camera3D
var tag: Label

func _ready() -> void:
	get_window().size = Vector2i(900, 1100)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_build_set()
	var body := Node3D.new()
	add_child(body)
	anim = CharacterAnimation.new()
	body.add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		null, null) # generated library absent in worktree; setup falls back
	(anim.get_child(0) as Node3D).rotation.y = PI
	anim.set_manual_advance_step(STEP)
	anim.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	wm = WorldModel.new()
	body.add_child(wm)
	wm.setup(anim, body, body, false)
	wm.set_weapon_id("ak47")
	print("[OPERATOR] slots=%s gear_tris=%d helmet=%d vest=%d pack=%d body_visible=%s body_tris=%d" % [
		wm.geometry_slots(), wm.gear_tri_count(), wm.slot_tri_count("hair_helmet"),
		wm.slot_tri_count("vest"), wm.slot_tri_count("backpack"),
		wm.body_visible(), wm.body_tri_count()])
	_run()

func _build_set() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.13, 0.15, 0.19)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.84)
	env.ambient_light_energy = 0.85
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -38, 0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18, 145, 0)
	fill.light_energy = 0.45
	add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-30, 180, 0)
	rim.light_energy = 0.7
	rim.light_color = Color(0.75, 0.85, 1.0)
	add_child(rim)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.23, 0.24, 0.27)
	gm.roughness = 0.95
	plane.material = gm
	ground.mesh = plane
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 40
	cam.current = true
	add_child(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	tag = Label.new()
	tag.position = Vector2(22, 16)
	tag.add_theme_font_size_override("font_size", 36)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)

func _set_cam(yaw: float, dist := 3.1, height := 1.35, look_y := 0.95) -> void:
	var off := Vector3(sin(yaw), 0, -cos(yaw)) * dist
	cam.global_position = off + Vector3(0, height, 0)
	cam.look_at(Vector3(0, look_y, 0), Vector3.UP)

func _drive(steps: int, speed: float, state: int, ads: bool) -> void:
	for i in steps:
		anim.drive_remote(speed, state, ads, Vector2(0, 1))
		anim.anim_tree.advance(STEP)
		anim.pump_modifiers()

func _snap(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("[OPERATOR] ", name)

func _views(label: String) -> void:
	for view in {"front": 0.0, "tq": 0.65, "side": PI / 2.0, "back": PI}.keys():
		tag.text = label + " " + view
		_set_cam({"front": 0.0, "tq": 0.65, "side": PI / 2.0, "back": PI}[view])
		await _snap(label + "-" + view)

func _run() -> void:
	var I := CharacterAnimation.RemoteState.IDLE
	var M := CharacterAnimation.RemoteState.MOVE
	var C := CharacterAnimation.RemoteState.CROUCH
	_drive(60, 0.0, I, false)
	await _views("idle")
	_drive(60, 0.0, I, true)
	await _views("ads")
	_drive(50, 5.5, M, false)
	await _views("run")
	_drive(60, 0.0, C, true)
	await _views("crouch")
	# Close-ups: head/helmet + torso/vest, front + three-quarter.
	_drive(60, 0.0, I, false)
	for view in {"front": 0.0, "tq": 0.65, "back": PI}.keys():
		tag.text = "head " + view
		_set_cam({"front": 0.0, "tq": 0.65, "back": PI}[view], 1.15, 1.72, 1.62)
		await _snap("head-" + view)
	for view in {"front": 0.0, "tq": 0.65}.keys():
		tag.text = "vest " + view
		_set_cam({"front": 0.0, "tq": 0.65}[view], 1.5, 1.45, 1.25)
		await _snap("vest-" + view)
	# Outfit tints.
	for outfit in ["desert", "night"]:
		wm.apply_outfit_by_id(outfit)
		_drive(30, 0.0, I, false)
		tag.text = outfit + " tq"
		_set_cam(0.65)
		await _snap(outfit + "-tq")
		tag.text = outfit + " back"
		_set_cam(PI)
		await _snap(outfit + "-back")
	print("[OPERATOR] DONE")
	get_tree().quit()

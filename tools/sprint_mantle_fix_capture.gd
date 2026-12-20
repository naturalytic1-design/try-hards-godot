extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Sprint-tap + jump-mantle proof (Patrick 2026-12-17).
## Real PlayerMovement + CharacterAnimation, side camera.
## Sequence: tap SPRINT alone (auto-run) -> forward into container
## face (must NOT mantle) -> jump+forward (mantle climb) -> top.
var _m: PlayerMovement
var _body: Node3D
var _tag: Label
var _frame := 0
const OUT := "res://out/sprint-mantle-fix/"

func _ready() -> void:
	get_window().size = Vector2i(960, 540)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "frames"))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.15, 0.35, 0.65)
	mat.sky_horizon_color = Color(0.75, 0.82, 0.9)
	mat.ground_bottom_color = Color(0.15, 0.14, 0.12)
	mat.ground_horizon_color = Color(0.75, 0.82, 0.9)
	sky.sky_material = mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80), Color(0.32, 0.34, 0.36))
	# Container: top y=2.0, south face z=-2.0.
	_box(Vector3(0, 1.0, -3.2), Vector3(6, 2, 2.4), Color(0.75, 0.35, 0.12))
	_m = PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0, 0.9, 0)
	_m.add_child(shape)
	var rig := Node3D.new()
	rig.name = "ViewRig"
	rig.position = Vector3(0, GameConfig.STAND_VIEW_HEIGHT, 0)
	_m.add_child(rig)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	_m.view_rig = rig
	add_child(_m)
	_m.global_position = Vector3(0, 0, 4.5)
	_body = Node3D.new()
	add_child(_body)
	var anim := CharacterAnimation.new()
	_body.add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	_m.character_anim = anim
	var cam := Camera3D.new()
	cam.fov = 50
	add_child(cam)
	cam.global_position = Vector3(7.5, 3.2, 1.5)
	cam.look_at(Vector3(0, 1.0, -1.5))
	cam.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	_tag = Label.new()
	_tag.position = Vector2(24, 18)
	_tag.add_theme_font_size_override("font_size", 32)
	_tag.add_theme_color_override("font_color", Color.WHITE)
	_tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	_tag.add_theme_constant_override("shadow_offset_x", 2)
	_tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(_tag)
	_run()

func _box(pos: Vector3, size: Vector3, color: Color) -> void:
	var sb := StaticBody3D.new()
	sb.position = pos
	add_child(sb)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	bm.material = m
	mi.mesh = bm
	sb.add_child(mi)

func _snap() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "frames/f%04d.png" % _frame)
	_frame += 1

func _tick(move: Vector2, buttons: int, pressed: int, label: String) -> void:
	_tag.text = label
	_m.enqueue_input(InputFrame.new(_frame, move, Vector2.ZERO, buttons, pressed))
	await get_tree().physics_frame
	_body.global_position = _m.global_position
	_body.rotation.y = PI # face -Z (camera-forward)
	if _frame % 2 == 0:
		await _snap()
	else:
		_frame += 1

func _run() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	# 1) Tap SPRINT alone: neutral stick, auto-run forward.
	for i in range(75):
		await _tick(Vector2.ZERO, InputFrame.Btn.SPRINT_BTN, 0,
			"1 TAP SPRINT ALONE - RUNNING %.1f m/s" % _m.speed)
	# 2) Forward alone into the face: must NOT mantle.
	for i in range(75):
		await _tick(Vector2(0, 1), 0, 0, "2 FORWARD ALONE - NO MANTLE")
	print("[proof] after forward-alone pos=", _m.global_position, " state=", _m.state)
	# 3) Jump + forward: mantle climb.
	await _tick(Vector2(0, 1), InputFrame.Btn.JUMP, InputFrame.Btn.JUMP,
		"3 JUMP+FORWARD - MANTLE")
	for i in range(28):
		await _tick(Vector2(0, 1), 0, 0, "3 JUMP+FORWARD - MANTLE CLIMB")
	print("[proof] after mantle pos=", _m.global_position, " state=", _m.state)
	# 4) Run on top.
	for i in range(18):
		await _tick(Vector2.ZERO, InputFrame.Btn.SPRINT_BTN, 0, "4 ON TOP - RUNNING")
	print("[proof] final pos=", _m.global_position, " state=", _m.state, " speed=", _m.speed)
	get_tree().quit()

extends Node3D
## FPV mantle proof (Patrick 2026-12-17): real PlayerMovement +
## CodVmVariant (CoD SubViewport, CAR-15 modular rig).
## 1) LOW VAULT over a 1.0 m crate: left hand plants, weapon
##    stays in the right hand canted right, body rolls over.
## 2) HIGH CLIMB onto a 2.0 m container: left hand plants high,
##    weapon lowered hard, pull-up, recover on top.
var _m: PlayerMovement
var _variant: CodVmVariant
var _tag: Label
var _frame := 0
var _max_plant := 0.0
var _saw_low := false
var _saw_high := false
const OUT := "res://out/fpv-mantle/"

func _ready() -> void:
	Engine.time_scale = 0.4 # slow-mo capture: mantle moments sampled densely
	get_window().size = Vector2i(640, 360)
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
	sun.shadow_enabled = false
	add_child(sun)
	_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80), Color(0.32, 0.34, 0.36))
	# Low crate: top y=1.0, south face z=-2.0.
	_box(Vector3(0, 0.5, -3.0), Vector3(6, 1.0, 2.0), Color(0.55, 0.42, 0.25))
	# Container behind it: top y=2.0, south face z=-7.0.
	_box(Vector3(0, 1.0, -8.2), Vector3(6, 2.0, 2.4), Color(0.75, 0.35, 0.12))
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
	camera.fov = 90
	camera.near = 0.05
	rig.add_child(camera)
	_m.view_rig = rig
	add_child(_m)
	_m.global_position = Vector3(0, 0, 1.2)
	camera.current = true
	_variant = CodVmVariant.new()
	camera.add_child(_variant)
	_variant.setup(null, _m, null, camera)
	var gd := GunData.new()
	gd.viewmodel_id = "car15"
	_variant.set_weapon(gd)
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_tag = Label.new()
	_tag.position = Vector2(24, 18)
	_tag.add_theme_font_size_override("font_size", 30)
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
	if _m.state == PlayerMovement.State.MANTLE:
		if _m.mantle_high(): _saw_high = true
		else: _saw_low = true
		_max_plant = maxf(_max_plant, _variant._pivot.mantle_left_plant())
	await get_tree().process_frame
	if _frame % 2 == 0 or _m.state == PlayerMovement.State.MANTLE:
		await _snap()
	else:
		_frame += 1

func _run() -> void:
	# Walk to just before the crate face (z=-2), then jump+forward.
	while _m.global_position.z > -1.35:
		await _tick(Vector2(0, 1), 0, 0, "RUN AT CRATE")
	await _tick(Vector2(0, 1), InputFrame.Btn.JUMP, InputFrame.Btn.JUMP,
		"LOW VAULT - LEFT HAND PLANTS")
	for i in range(45):
		await _tick(Vector2(0, 1), 0, 0, "LOW VAULT - WEAPON RIGHT HAND")
	for i in range(25):
		await _tick(Vector2.ZERO, 0, 0, "VAULT DONE - RE-GRIP")
	print("[proof] after vault pos=", _m.global_position, " saw_low=", _saw_low,
		" max_plant=", _max_plant)
	# Run to the container face (z=-7), then jump+forward.
	var guard := 0
	while _m.global_position.z > -6.35 and guard < 300:
		await _tick(Vector2(0, 1), 0, 0, "RUN AT CONTAINER")
		guard += 1
	print("[proof] before climb pos=", _m.global_position)
	await _tick(Vector2(0, 1), InputFrame.Btn.JUMP, InputFrame.Btn.JUMP,
		"HIGH CLIMB - BOTH HANDS PULL")
	for i in range(75):
		await _tick(Vector2(0, 1) if _m.state == PlayerMovement.State.MANTLE else Vector2.ZERO,
			0, 0, "HIGH CLIMB - WEAPON LOWERED")
	print("[proof] after climb pos=", _m.global_position, " saw_high=", _saw_high,
		" max_plant=", _max_plant)
	for i in range(15):
		await _tick(Vector2.ZERO, 0, 0, "ON TOP - RECOVERED")
	get_tree().quit()

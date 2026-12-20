extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Movement-feel continuous showcase: real PlayerMovement + real UAL
## rig on a flat range with a 2.0 m container. One unbroken take:
## sprint -> tac -> pivot reverse -> sprint -> slide+steer ->
## jump -> sideways dive -> prone -> stand -> auto-mantle container
## -> jump off + land. Frames every 2nd physics tick (30 fps) to
## out/movement-feel/frames + a per-tick CSV log.
## Run: xvfb-run -a godot --path . --resolution 854x480 \
##   res://tools/movement_feel_capture.tscn
const OUT := "res://out/movement-feel/"
var _player: PlayerMovement
var _cam: Camera3D
var _label: Label
var _tick := 0
var _frame := 0
var _log: Array[String] = ["tick,state,speed,pos_x,pos_y,pos_z,pivot,fov_kick"]

func _box(pos: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	add_child(body)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	bm.material = mat
	mesh.mesh = bm
	body.add_child(mesh)

func _ready() -> void:
	get_window().size = Vector2i(854, 480)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "frames"))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.35, 0.55, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.9, 1.0)
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	_box(Vector3(0, -0.5, 0), Vector3(90, 1, 90), Color(0.32, 0.34, 0.38))
	# Distance stripes every 5 m along -Z so speed reads on camera.
	for i in range(1, 9):
		_box(Vector3(0, 0.01, -5.0 * i), Vector3(6, 0.02, 0.18), Color(0.9, 0.85, 0.3))
	# 2.0 m container at z=-34 (auto-mantle target at the end).
	_box(Vector3(0, 1.0, -34), Vector3(4, 2.0, 3), Color(0.75, 0.35, 0.2))
	_player = PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0, 0.9, 0)
	_player.add_child(shape)
	var rig := Node3D.new()
	rig.name = "ViewRig"
	rig.position = Vector3(0, GameConfig.STAND_VIEW_HEIGHT, 0)
	_player.add_child(rig)
	var pcam := Camera3D.new()
	pcam.name = "Camera3D"
	rig.add_child(pcam)
	_player.view_rig = rig
	add_child(_player)
	var anim := CharacterAnimation.new()
	anim.name = "CharacterAnimation"
	_player.add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	(anim.get_child(0) as Node3D).rotation.y = PI
	_player.character_anim = anim
	_player.global_position = Vector3(0, 0.05, 6)
	_cam = Camera3D.new()
	_cam.fov = 55.0
	add_child(_cam)
	_cam.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(12, 10)
	_label.add_theme_font_size_override("font_size", 26)
	_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	_label.add_theme_constant_override("shadow_offset_x", 2)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(_label)

func _input_for(t: int) -> InputFrame:
	var B := InputFrame.Btn
	var move := Vector2(0, 1)
	var buttons := 0
	var pressed := 0
	if t < 90:
		pass # sprint forward (full stick)
	elif t < 170:
		buttons = B.SPRINT # tac
	elif t < 235:
		move = Vector2(0, -1) # pivot reverse, sprint button
		buttons = B.SPRINT_BTN
	elif t < 330:
		buttons = B.SPRINT_BTN # sprint forward again
		if t == 320:
			buttons |= B.CROUCH
			pressed = B.CROUCH # crouch tap -> slide
	elif t < 365:
		# Slide, steering right then forward.
		move = Vector2(0.8, 0.6).normalized() if t < 350 else Vector2(0, 1)
	elif t < 400:
		buttons = B.JUMP
		pressed = B.JUMP if t == 365 else 0 # slide-cancel jump
	elif t < 470:
		move = Vector2(1, 0) # sideways dive stick
		if t == 405:
			buttons = B.CROUCH
			pressed = B.CROUCH # air crouch tap -> dive right
	elif t < 540:
		move = Vector2.ZERO # prone hold (dive landing)
	elif t < 640:
		move = Vector2(-0.75, 0.66).normalized() # sprint back to centre line
		buttons = B.SPRINT_BTN
	elif t < 760:
		buttons = B.SPRINT_BTN # sprint to container, auto-mantle
	elif t < 800:
		move = Vector2(0, 1) # walk on container top
	elif t < 900:
		buttons = B.JUMP if t == 800 else 0
		pressed = B.JUMP if t == 800 else 0 # jump off, land
	else:
		move = Vector2.ZERO
	return InputFrame.new(t, move, Vector2.ZERO, buttons, pressed)

func _physics_process(_delta: float) -> void:
	_tick += 1
	_player.enqueue_input(_input_for(_tick))
	_log.append("%d,%s,%.2f,%.2f,%.2f,%.2f,%.2f,%.1f" % [_tick,
		_player.state_name(), _player.speed, _player.global_position.x,
		_player.global_position.y, _player.global_position.z,
		_player.pivot_amount, _player.fov_kick])
	_label.text = "%s  %.1f m/s" % [_player.state_name(), _player.speed]
	# Chase camera: side-front three-quarter, smoothed.
	var target: Vector3 = _player.global_position + Vector3(4.6, 2.4, 4.6)
	_cam.global_position = _cam.global_position.lerp(target, 0.08) \
		if _tick > 1 else target
	_cam.look_at(_player.global_position + Vector3(0, 1.0, 0))
	if _tick % 2 == 0 and _tick > 10:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(OUT + "frames/f%04d.png" % _frame)
		_frame += 1
	if _tick >= 870:
		var f := FileAccess.open(OUT + "log.csv", FileAccess.WRITE)
		f.store_string("\n".join(_log))
		f.close()
		print("[movement-feel] frames=", _frame, " final=", _player.global_position,
			" state=", _player.state_name())
		get_tree().quit()

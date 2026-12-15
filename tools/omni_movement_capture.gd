extends Node3D
## Omnimovement capture: scripted InputFrame sequence through the
## real PlayerMovement (sprint -> slide -> jump-cancel -> air dive
## -> prone -> back tac sprint), first-person, HUD state readout.
## Run: xvfb-run godot --path . res://tools/omni_movement_capture.tscn
## Frames land in res://out/omni/frames/.
var _tick := 0
var _shot := 0
var _player: PlayerMovement
var _label: Label

func _box(pos: Vector3, size: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mi.material_override = mat
	add_child(mi)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/omni/frames"))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.1, 0.18)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.85)
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	add_child(sun)
	# Floor (visual + physics) and a corridor of coloured pillars so
	# speed/direction/roll read clearly in first person.
	_box(Vector3(0, -0.05, -20), Vector3(30, 0.1, 90), Color(0.16, 0.18, 0.22))
	var floor_body := StaticBody3D.new()
	var fshape := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(60, 1, 120)
	fshape.shape = fbox
	fshape.position = Vector3(0, -0.5, -20)
	floor_body.add_child(fshape)
	add_child(floor_body)
	for i in range(14):
		var z := -4.0 - float(i) * 4.0
		var c := Color.from_hsv(fmod(float(i) * 0.13, 1.0), 0.75, 0.9)
		_box(Vector3(-3, 1.5, z), Vector3(0.6, 3, 0.6), c)
		_box(Vector3(3, 1.5, z), Vector3(0.6, 3, 0.6), c)
		if i % 3 == 0:
			_box(Vector3(0, 3.4, z), Vector3(6.6, 0.4, 0.4), c)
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
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = GameConfig.DEFAULT_FOV
	rig.add_child(camera)
	_player.view_rig = rig
	add_child(_player)
	camera.current = true
	var hud := CanvasLayer.new()
	add_child(hud)
	_label = Label.new()
	_label.position = Vector2(24, 18)
	_label.add_theme_font_size_override("font_size", 30)
	_label.add_theme_color_override("font_color", Color.WHITE)
	hud.add_child(_label)

func _frame_for(t: int) -> InputFrame:
	var B := InputFrame.Btn
	if t < 90:
		return InputFrame.new(t, Vector2(0, 1)) # sprint forward
	if t == 90:
		return InputFrame.new(t, Vector2(0, 1), Vector2.ZERO, B.CROUCH, B.CROUCH) # slide
	if t < 125:
		return InputFrame.new(t, Vector2(0, 1)) # sliding
	if t == 125:
		return InputFrame.new(t, Vector2(0, 1), Vector2.ZERO, B.JUMP, B.JUMP) # jump-cancel
	if t < 145:
		return InputFrame.new(t, Vector2(0, 1)) # airborne
	if t == 145:
		return InputFrame.new(t, Vector2(0, 1), Vector2.ZERO, B.CROUCH, B.CROUCH) # air dive
	if t < 230:
		return InputFrame.new(t, Vector2.ZERO) # dive land prone, settle
	# Back tac sprint (omni): sprint button + stick down.
	return InputFrame.new(t, Vector2(0, -1), Vector2.ZERO, B.SPRINT)

func _physics_process(_delta: float) -> void:
	_player.enqueue_input(_frame_for(_tick))
	_label.text = "t=%.2fs  %s  speed=%.2f m/s  cam_off=%s roll=%.1f fov_kick=%.1f" % [
		float(_tick) / 60.0, _player.state_name(), _player.speed,
		str(_player.camera_offset), _player.camera_roll_deg, _player.fov_kick]
	if _tick % 4 == 0:
		_snap()
	_tick += 1
	if _tick >= 330:
		print("[OMNI-CAPTURE] done shots=", _shot)
		get_tree().quit()

func _snap() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://out/omni/frames/f%04d.png" % _shot)
	_shot += 1

extends Node3D
## Sprint-toggle HUD + auto-mantle onto neon container capture.
## Run: xvfb-run godot --path . res://tools/sprint_mantle_capture.tscn
var _player: PlayerMovement
var _touch: TouchUI
var _tick := 0
var _shots := {8: "01-hud-sprint-on", 22: "02-mantle-climb",
	55: "03-on-container-top", 80: "04-running-on-top"}

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/sprint-mantle"))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.35, 0.55, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.85, 0.95)
	we.environment = env
	add_child(we)
	ArenaNeon.build_arena(self)
	_player = PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	_player.add_child(shape)
	var rig := Node3D.new()
	rig.name = "ViewRig"
	rig.position = Vector3(0.0, GameConfig.STAND_VIEW_HEIGHT, 0.0)
	_player.add_child(rig)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	_player.view_rig = rig
	var body_mesh := MeshInstance3D.new()
	var cap_mesh := CapsuleMesh.new()
	cap_mesh.radius = 0.4
	cap_mesh.height = 1.8
	body_mesh.mesh = cap_mesh
	body_mesh.position = Vector3(0.0, 0.9, 0.0)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.95, 0.75, 0.2)
	body_mesh.material_override = bmat
	_player.add_child(body_mesh)
	add_child(_player)
	_player.global_position = Vector3(18.15, 0.0, 0.5)
	# Side camera so the climb reads; player camera stays for HUD.
	var side := Camera3D.new()
	add_child(side)
	side.global_position = Vector3(25.0, 6.5, 7.0)
	side.look_at(Vector3(18.15, 1.0, -1.6))
	side.current = true
	_touch = TouchUI.new()
	add_child(_touch)
	# Tap SPRINT on at tick 40 (toggle), stick forward throughout.
	_touch._sprint_toggled = true
	var btn: Button = _touch._hud_buttons.get("SPRINT")
	if btn != null:
		btn.set_pressed_no_signal(true)

func _physics_process(_delta: float) -> void:
	_tick += 1
	_player.enqueue_input(InputFrame.new(_tick, Vector2(0.0, 1.0),
		Vector2.ZERO, InputFrame.Btn.SPRINT_BTN, 0))
	if _shots.has(_tick):
		var shot_name: String = _shots[_tick]
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://out/sprint-mantle/%s.png" % shot_name)
		print("[capture] ", shot_name, " pos=", _player.global_position,
			" state=", _player.state)
	if _tick >= 100:
		print("[capture] final pos=", _player.global_position, " state=", _player.state)
		get_tree().quit()

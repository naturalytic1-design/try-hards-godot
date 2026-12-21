extends Node3D
## BO6 feel proof (2026-12-21): real PlayerMovement + PlayerCombat
## driven by InputFrames — sprint, FIRE press breaks sprint,
## sprint-out timer gates fire, then headshot/double/triple kill
## banners from the real EffectsManager. Key frames saved as PNG.
##   xvfb-run godot --path . --resolution 960x540 res://tools/bo6_feel_capture.tscn
const DT := 1.0 / 60.0
var m: PlayerMovement
var c: PlayerCombat
var fx: EffectsManager
var tag: Label
var readout: Label
var timer_bar: ColorRect
var frame := 0
var out_dir := "res://out/bo6-feel/"

func _ready() -> void:
	get_window().size = Vector2i(960, 540)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(out_dir))
	_build_set()
	_build_sim()
	_build_hud()
	_run()

func _build_set() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.20, 0.26)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.82, 0.95)
	env.ambient_light_energy = 0.85
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	cam.fov = 72.0
	add_child(cam)
	cam.current = true
	# Container-yard backdrop: stacked boxes, muted steel/teal/rust.
	var specs := [
		[Vector3(0, -0.05, -5), Vector3(18, 0.1, 12), Color(0.23, 0.24, 0.26)],
		[Vector3(-3.4, 1.3, -8), Vector3(6, 2.6, 2.4), Color(0.20, 0.38, 0.42)],
		[Vector3(3.2, 1.3, -8.4), Vector3(6, 2.6, 2.4), Color(0.45, 0.26, 0.18)],
		[Vector3(0.2, 3.9, -8.6), Vector3(6, 2.6, 2.4), Color(0.32, 0.34, 0.38)],
		[Vector3(0, 0.95, -6), Vector3(0.64, 1.9, 0.4), Color(0.16, 0.20, 0.17)],
	]
	for spec in specs:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = spec[1]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = spec[2]
		box.material = mat
		mi.mesh = box
		mi.position = spec[0]
		add_child(mi)
	# Physics floor for the sim.
	var floor_body := StaticBody3D.new()
	var fshape := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(200, 1, 200)
	fshape.shape = fbox
	fshape.position = Vector3(0, -0.5, 0)
	floor_body.add_child(fshape)
	add_child(floor_body)

func _build_sim() -> void:
	m = PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0, 0.9, 0)
	m.add_child(shape)
	var rig := Node3D.new()
	rig.name = "ViewRig"
	rig.position = Vector3(0, GameConfig.STAND_VIEW_HEIGHT, 0)
	m.add_child(rig)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	m.view_rig = rig
	add_child(m)
	c = PlayerCombat.new()
	c.movement = m
	c.fps_camera = camera
	add_child(c)
	fx = EffectsManager.new()
	add_child(fx)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	tag = Label.new()
	tag.position = Vector2(36, 24)
	tag.add_theme_font_size_override("font_size", 40)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_outline_color", Color.BLACK)
	tag.add_theme_constant_override("outline_size", 6)
	layer.add_child(tag)
	readout = Label.new()
	readout.position = Vector2(36, 78)
	readout.add_theme_font_size_override("font_size", 30)
	readout.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0))
	readout.add_theme_color_override("font_outline_color", Color.BLACK)
	readout.add_theme_constant_override("outline_size", 5)
	layer.add_child(readout)
	# Sprint-out timer bar, bottom centre.
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.45)
	bg.position = Vector2(760, 984)
	bg.size = Vector2(400, 14)
	layer.add_child(bg)
	timer_bar = ColorRect.new()
	timer_bar.color = Color(0.0, 0.9, 1.0)
	timer_bar.position = Vector2(760, 984)
	timer_bar.size = Vector2(0, 14)
	layer.add_child(timer_bar)
	# Crosshair dot.
	var dot := ColorRect.new()
	dot.color = Color.WHITE
	dot.position = Vector2(957, 537)
	dot.size = Vector2(6, 6)
	layer.add_child(dot)

func _step(move: Vector2, buttons: int = 0, pressed: int = 0) -> void:
	m.enqueue_input(InputFrame.new(frame, move, Vector2.ZERO,
		buttons, pressed))
	m._physics_process(DT)
	c._update_sprint_lowered()
	c._process(DT)
	frame += 1
	var state_name: String = PlayerMovement.State.keys()[m.state]
	readout.text = "state %s  speed %.2f  sprint_broken %s  sprint-out %.3fs  can_fire %s" % [
		state_name, m.speed, str(m.sprint_broken),
		maxf(c._sprint_out_timer, 0.0), str(c.can_fire())]
	var base: float = c.current_gun().sprint_out_time_secs
	timer_bar.size.x = 400.0 * clampf(
		1.0 - maxf(c._sprint_out_timer, 0.0) / maxf(base, 0.01), 0.0, 1.0)

func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(out_dir + name))
	print("saved ", name)

func _run() -> void:
	await get_tree().physics_frame
	# 1. Sprint (tap-toggle ON, half stick).
	tag.text = "1  SPRINT (toggle ON)"
	for i in 90:
		_step(Vector2(0, 0.4), InputFrame.Btn.SPRINT_BTN)
	await _save("01-sprint.png")
	# 2. FIRE press breaks sprint; gun raises over sprint-out.
	tag.text = "2  FIRE PRESS -> SPRINT BREAKS, GUN RAISING"
	_step(Vector2(0, 0.4),
		InputFrame.Btn.SPRINT_BTN | InputFrame.Btn.FIRE,
		InputFrame.Btn.FIRE)
	for i in 4:
		_step(Vector2(0, 0.4),
			InputFrame.Btn.SPRINT_BTN | InputFrame.Btn.FIRE)
	await _save("02-sprint-break-raising.png")
	# 3. Sprint-out done: fire-ready while toggle still ON.
	tag.text = "3  SPRINT-OUT DONE -> FIRE READY"
	for i in 30:
		_step(Vector2(0, 0.4),
			InputFrame.Btn.SPRINT_BTN | InputFrame.Btn.FIRE)
	await _save("03-fire-ready.png")
	# 4-6. Kill banners: headshot, double, triple.
	tag.text = "4  HEADSHOT KILL"
	fx.kill_confirm("Vex", true)
	for i in 12:
		_step(Vector2.ZERO, 0)
		fx._process(DT)
	await _save("04-headshot-kill.png")
	tag.text = "5  DOUBLE KILL"
	fx.kill_confirm("Rook", false)
	for i in 12:
		_step(Vector2.ZERO, 0)
		fx._process(DT)
	await _save("05-double-kill.png")
	tag.text = "6  TRIPLE KILL (headshot)"
	fx.kill_confirm("Havoc", true)
	for i in 12:
		_step(Vector2.ZERO, 0)
		fx._process(DT)
	await _save("06-triple-kill.png")
	print("BO6_FEEL_CAPTURE_DONE streak=", fx.kill_streak())
	get_tree().quit()

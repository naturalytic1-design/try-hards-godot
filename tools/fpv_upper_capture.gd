extends Node3D
## FPV upper-layer contact/render proof (Worker 7/10): real
## TryHardsViewmodel on a range backdrop, five judged stills —
## idle low-ready, ADS hold, melee contact, slide-entry queued
## (no swing), slide-melee contact. Metrics per still: layer
## weights, hand fracs, grip-socket distance to Grip marker.
## Usage: xvfb-run godot --path . tools/fpv_upper_capture.tscn
## Out: out/fpv-upper/*.png
var cam: Camera3D
var vm: TryHardsViewmodel
var movement: PlayerMovement
const OUT := "res://out/fpv-upper/"
const STEP := 1.0 / 60.0

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.62, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.8)
	env.ambient_light_energy = 0.9
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.2
	add_child(sun)
	var ground := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(80, 80)
	ground.mesh = gm
	ground.position = Vector3(0, -1.6, -20)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.55, 0.58, 0.62)
	ground.material_override = gmat
	add_child(ground)
	for spec in [[Vector3(-4, 0.5, -12), Color(0.55, 0.25, 0.2)],
			[Vector3(4.5, 0, -14), Color(0.15, 0.35, 0.5)],
			[Vector3(0, -0.6, -9), Color(0.75, 0.55, 0.3)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3, 3, 1)
		mi.mesh = bm
		mi.position = spec[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = spec[1]
		mi.material_override = m
		add_child(mi)
	var floor_body := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	fs.shape = box
	fs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(fs)
	add_child(floor_body)
	movement = PlayerMovement.new()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0, 0.9, 0)
	movement.add_child(shape)
	movement.global_position = Vector3(0, 0.1, 0)
	add_child(movement)
	cam = Camera3D.new()
	cam.fov = 80.0
	cam.position = Vector3(0, 1.62, 0)
	add_child(cam)
	cam.current = true
	vm = TryHardsViewmodel.new()
	cam.add_child(vm)
	vm.setup(null, movement, FeelPreset.new(), cam)
	movement.viewmodel = vm
	# Manual stepping only: automatic _process would double-step
	# time and finish melee/low-ready before the still.
	vm.set_process(false)
	movement.set_physics_process(false)
	movement.set_process(false)
	await _run()

func _drive(secs: float) -> void:
	for i in range(int(secs / STEP)):
		vm._process(STEP)
		await get_tree().process_frame

func _snap(still_name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + still_name + ".png")
	var sock := vm.grip_socket()
	var sock_dist := -1.0
	if sock != null and vm.markers.has("Grip"):
		sock_dist = sock.global_position.distance_to((vm.markers["Grip"] as Marker3D).global_position)
	print("STILL ", still_name, " weights=", vm.upper_layer_weights(),
		" low_ready_w=%.3f" % vm._low_ready_w, " ads_blend=%.3f" % vm._ads_blend,
		" melee=", vm.is_melee_anim(), " queued=", vm.is_melee_queued(),
		" sway=", vm._sway_rot, " bob=", vm._bob_offset,
		" grip_socket=", sock.bone_name if sock != null else "null",
		" socket_to_grip_m=%.4f" % sock_dist, " hand_fracs=", vm.hand_screen_fracs(cam))

func _run() -> void:
	await _drive(0.5)
	movement.speed = 0.0
	await _drive(2.0)
	await _snap("01_idle_low_ready")
	vm.set_ads(true)
	await _drive(0.8)
	await _snap("02_ads_hold")
	vm.set_ads(false)
	await _drive(0.6)
	vm.play_melee(0.4)
	await _drive(0.4 * 0.48)
	await _snap("03_melee_contact")
	await _drive(0.6)
	movement.current_pose = PlayerMovement.Pose.SLIDE
	movement._slide_timer = GameConfig.SLIDE_SECS
	vm.play_melee(0.4)
	await _drive(0.1)
	await _snap("04_slide_entry_queued")
	movement._slide_timer = GameConfig.SLIDE_SECS * 0.4
	await _drive(0.4 * 0.48)
	await _snap("05_slide_melee_contact")
	print("FPV_UPPER_CAPTURE_DONE")
	get_tree().quit(0)

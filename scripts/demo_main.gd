extends Node3D
## Core slice: 36 m courtyard arena, one player with the 72-joint rig, warm sun,
## grey stone + green cover. Built in code, like the Unity ArenaBuilder.
## Flags (after --): --demo (auto-walk), --shot (save .100x/shots/core.png then quit),
## --quit-secs N (quit after N seconds), --tick (print a status line every 2 s).

const ARENA := 36.0
const WALL_H := 3.0

var player: TryHardsPlayer
var _tick_t := 0.0
var _elapsed := 0.0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_build_environment()
	_build_arena()
	player = _spawn_player()
	_setup_camera()
	if "--demo" in args:
		player.demo_mode = true
		print("DEMO on: player auto-walks, speed cycles walk/sprint/tac every 4 s")
	if "--tick" in args:
		set_process(true)
	if "--shot" in args:
		_schedule_shot()
	if "--quit-secs" in args:
		var i := args.find("--quit-secs")
		var secs := float(args[i + 1]) if i + 1 < args.size() else 10.0
		get_tree().create_timer(secs).timeout.connect(get_tree().quit)

func _process(delta: float) -> void:
	_elapsed += delta
	_tick_t += delta
	if _tick_t >= 2.0:
		_tick_t = 0.0
		print("TICK t=%.1f player=%s speed=%.2f anim=%s fps=%d" % [
			_elapsed, player.global_position, Vector2(player.velocity.x, player.velocity.z).length(),
			player.current_anim_name(), Engine.get_frames_per_second()])

func _schedule_shot() -> void:
	await get_tree().create_timer(3.0).timeout
	var img := get_viewport().get_texture().get_image()
	var path := "res://.100x/shots/core.png"
	var err := img.save_png(path)
	print("SHOT ", path, " err=", err, " size=", img.get_size())
	get_tree().quit()

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	return m

func _box(size: Vector3, pos: Vector3, mat: Material, collide := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		mi.add_child(body)
	return mi

func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.55, 0.75)
	sky_mat.sky_horizon_color = Color(0.85, 0.75, 0.6)
	sky_mat.ground_bottom_color = Color(0.2, 0.18, 0.15)
	sky_mat.ground_horizon_color = Color(0.7, 0.65, 0.55)
	sky_mat.sun_angle_max = 30.0
	sky.sky_material = sky_mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.7
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.2
	add_child(sun)

func _build_arena() -> void:
	var stone := _mat(Color(0.55, 0.55, 0.52))
	var stone_dark := _mat(Color(0.4, 0.4, 0.38))
	var cover := _mat(Color(0.25, 0.42, 0.22))
	# Ground, top at y=0.
	_box(Vector3(ARENA, 1.0, ARENA), Vector3(0, -0.5, 0), stone)
	# Perimeter walls.
	var h := ARENA / 2.0
	_box(Vector3(ARENA + 1.0, WALL_H, 0.5), Vector3(0, WALL_H / 2.0, -h), stone_dark)
	_box(Vector3(ARENA + 1.0, WALL_H, 0.5), Vector3(0, WALL_H / 2.0, h), stone_dark)
	_box(Vector3(0.5, WALL_H, ARENA + 1.0), Vector3(-h, WALL_H / 2.0, 0), stone_dark)
	_box(Vector3(0.5, WALL_H, ARENA + 1.0), Vector3(h, WALL_H / 2.0, 0), stone_dark)
	# Green cover blocks, seeded layout like the Unity scatter.
	_box(Vector3(3.0, 1.2, 1.0), Vector3(-8, 0.6, -4), cover)
	_box(Vector3(1.0, 1.2, 3.0), Vector3(6, 0.6, -8), cover)
	_box(Vector3(2.5, 1.0, 2.5), Vector3(9, 0.5, 6), cover)
	_box(Vector3(3.0, 1.4, 1.0), Vector3(-5, 0.7, 9), cover)
	# Ruined keep in the north-west corner.
	_box(Vector3(8.0, 6.0, 8.0), Vector3(-13, 3.0, -13), stone_dark)
	_box(Vector3(1.2, 1.0, 1.2), Vector3(-16, 6.5, -16), stone)
	_box(Vector3(1.2, 1.0, 1.2), Vector3(-10, 6.5, -16), stone)
	_box(Vector3(1.2, 1.0, 1.2), Vector3(-16, 6.5, -10), stone)
	print("ARENA OK 36x36 ground, 4 walls, 4 cover, keep")

func _spawn_player() -> TryHardsPlayer:
	var p := TryHardsPlayer.new()
	p.position = Vector3(0, 0.1, 10)
	p.rotation.y = PI
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	p.add_child(col)
	p.floor_snap_length = 0.3
	add_child(p)
	print("PLAYER OK spawn=(0, 0.1, 10)")
	return p

func _setup_camera() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(0, 2.2, 5.0)
	cam.rotation_degrees = Vector3(-10, 0, 0)
	cam.fov = 75.0
	cam.current = true
	player.add_child(cam)
	print("CAMERA OK third-person behind player")

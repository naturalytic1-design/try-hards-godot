extends SceneTree
## Phase 3 diagnostic renders: technical side/top/front views of
## actual hand-to-weapon contact, plus reload phase stills.
## Run: OUTDIR=$PWD/out/fpv-phase3/contact xvfb-run godot --path . --script tools/fpv_phase3_capture.gd

const RigScript := preload("res://scripts/fpv_bs_rig.gd")

var _root: Viewport
var _cam: Camera3D
var _rig: Node3D
var _outdir := "out/fpv-phase3/contact"


func _init() -> void:
	_run()


func _run() -> void:
	_outdir = OS.get_environment("OUTDIR")
	if _outdir == "":
		_outdir = ProjectSettings.globalize_path("res://out/fpv-phase3/contact")
	DirAccess.make_dir_recursive_absolute(_outdir)
	_root = root
	_root.size = Vector2i(1280, 720)
	var world := Node3D.new()
	_root.add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.32, 0.38, 0.44)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.78, 0.82)
	e.ambient_light_energy = 0.9
	env.environment = e
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.light_energy = 1.4
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	ground.mesh = plane
	ground.position.y = -0.55
	world.add_child(ground)
	_cam = Camera3D.new()
	_cam.fov = 55.0
	world.add_child(_cam)
	_rig = RigScript.new()
	world.add_child(_rig)
	await process_frame
	await process_frame

	# Technical views use identity rig pose so contact geometry is
	# not hidden by hip framing.
	for spec in [
		["idle", "idle", 0.0],
		["tactical-contact", "reload", 0.24],
		["tactical-mag-out", "reload", 0.54],
		["empty-mag-out", "reload_full", 0.48],
		["empty-charge-contact", "reload_full", 0.87],
		["empty-charge-pulled", "reload_full", 0.925],
	]:
		await _settle(spec[1], float(spec[2]))
		await _view(spec[0] + "-left", Vector3(-0.62, 0.08, -0.08), Vector3(0, 0.0, -0.08))
		await _view(spec[0] + "-right", Vector3(0.62, 0.10, 0.02), Vector3(0, 0.0, -0.05))
		await _view(spec[0] + "-top", Vector3(0.02, 0.72, -0.02), Vector3(0, 0.0, -0.08))
	print("PHASE3 CAPTURE DONE -> ", _outdir)
	quit(0)


func _settle(clip: String, frac: float) -> void:
	_rig.force_clip(clip)
	_rig.player.pause()
	_rig.player.seek(_rig.clip_length(clip) * frac, true)
	for i in 20:
		_rig._solve(1.0 / 60.0)
		await process_frame


func _view(name: String, pos: Vector3, target: Vector3) -> void:
	_cam.look_at_from_position(pos, target, Vector3.UP if absf(pos.y) < 0.6 else Vector3(0, 0, -1))
	await process_frame
	await process_frame
	_root.get_texture().get_image().save_png("%s/%s.png" % [_outdir, name])
	print("SHOT ", name, " weights=", _rig.interaction_weights(),
		" palm_errors=", _rig.palm_contact_errors())

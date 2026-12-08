## shot_arena_pvp.gd — headless screenshot helper for the PvP arena.
## Run under Xvfb (software GL): it builds the arena + sky + sun, moves
## one camera through 4 angles and saves out/pvp-shot1..4.png, then quits.
## Usage:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . \
##     --resolution 1280x720 -s res://tools/shot_arena_pvp.gd
## This is a dev tool only — it is not loaded by the game.
extends SceneTree

var _cam: Camera3D
var _frame := 0
var _shots: Array = []
var _taken := 0

func _initialize() -> void:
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
	root.add_child(env)

	ArenaPvP.build_arena(root)

	_cam = Camera3D.new()
	_cam.fov = 80.0
	_cam.near = 0.05
	_cam.far = 500.0
	_cam.current = true
	root.add_child(_cam)

	# [camera pos, look target, output file]
	_shots = [
		[Vector3(26.0, 24.0, 26.0), Vector3(0.0, 0.0, 0.0), "res://out/pvp-shot1-overview.png"],
		[Vector3(13.0, 1.7, 27.0), Vector3(0.0, 1.2, -8.0), "res://out/pvp-shot2-south-ground.png"],
		[Vector3(-27.0, 1.7, -27.0), Vector3(0.0, 1.5, 0.0), "res://out/pvp-shot3-nw-ground.png"],
		[Vector3(0.0, 4.2, 6.0), Vector3(0.0, 1.0, -28.0), "res://out/pvp-shot4-platform.png"],
	]
	_place_shot(0)

func _place_shot(i: int) -> void:
	# look_at() needs the node inside the tree (false during
	# _initialize); look_at_from_position() works immediately.
	_cam.look_at_from_position(_shots[i][0], _shots[i][1], Vector3.UP)

func _process(_delta: float) -> bool:
	_frame += 1
	# One shot every 7 frames (lets the frame actually render first).
	if _frame >= 7 and _taken < _shots.size() and (_frame - 7) % 7 == 0:
		var img: Image = root.get_texture().get_image()
		var path: String = _shots[_taken][2]
		var err: Error = img.save_png(path)
		print("[shot_arena_pvp] shot %d -> %s (%s)" % [_taken + 1, path, "OK" if err == OK else "ERR %s" % err])
		_taken += 1
		if _taken < _shots.size():
			_place_shot(_taken)
	if _taken >= _shots.size():
		print("[shot_arena_pvp] done, quitting")
		quit()
		return true
	return false

extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Pivot desync proof (Patrick 2026-12-19): real PlayerMovement +
## real UAL rig, one unbroken take. Sprint -> yaw-flick 180 (run
## pivot clip + camera lean from the SAME pivot_signal) -> slow
## turn (no clip, no lean) -> walk -> stick-snap 90 -> walk
## reversal -> stop. Overlay shows clip / signal / pivot roll /
## total camera roll per frame; CSV log + segment maxima printed.
## Desync check: frames with signal > 0.05 but no pivot-family
## clip playing must be 0 (old code leaned on its own read).
## Run: xvfb-run -a godot --path . --resolution 960x540 \
##   res://tools/pivot_sync_capture.tscn
const OUT := "res://out/pivot-sync/"
var _player: PlayerMovement
var _anim: CharacterAnimation
var _cam: Camera3D
var _label: Label
var _tick := 0
var _frame := 0
var _log: Array[String] = ["tick,segment,state,speed,clip,signal,pivot_roll_deg,camera_roll_deg"]
var _seg_max := {}
var _desync_frames := 0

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
	get_window().size = Vector2i(960, 540)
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
	_box(Vector3(0, -0.5, 0), Vector3(120, 1, 120), Color(0.32, 0.34, 0.38))
	for i in range(-8, 9):
		_box(Vector3(0, 0.01, -5.0 * i), Vector3(40, 0.02, 0.18), Color(0.9, 0.85, 0.3))
		_box(Vector3(5.0 * i, 0.01, 0), Vector3(0.18, 0.02, 40), Color(0.3, 0.75, 0.9))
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
	_anim = CharacterAnimation.new()
	_anim.name = "CharacterAnimation"
	_player.add_child(_anim)
	_anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	(_anim.get_child(0) as Node3D).rotation.y = PI
	_player.character_anim = _anim
	_player.global_position = Vector3(0, 0.05, 14)
	_cam = Camera3D.new()
	_cam.fov = 55.0
	add_child(_cam)
	_cam.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(12, 10)
	_label.add_theme_font_size_override("font_size", 24)
	_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	_label.add_theme_constant_override("shadow_offset_x", 2)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(_label)

func _segment(t: int) -> String:
	if t < 100: return "sprint"
	if t < 118: return "yaw-flick-180"
	if t < 220: return "sprint-back"
	if t < 280: return "slow-turn"
	if t < 340: return "walk"
	if t < 430: return "stick-snap-90"
	if t < 500: return "walk-reversal"
	return "stop"

func _input_for(t: int) -> InputFrame:
	var move := Vector2(0, 1)
	var look := Vector2.ZERO
	if t >= 100 and t < 118:
		look = Vector2(-0.18, 0) # yaw flick left, ~180 deg total
	elif t >= 220 and t < 280:
		look = Vector2(-0.02, 0) # slow turn, below flick threshold
	elif t >= 280 and t < 340:
		move = Vector2(0, 0.7) # walk
	elif t >= 340 and t < 430:
		move = Vector2(0.7, 0) # stick snap right 90
	elif t >= 430 and t < 500:
		move = Vector2(0, -0.7) # walk reversal
	elif t >= 500:
		move = Vector2.ZERO
	return InputFrame.new(t, move, look, 0, 0)

func _clip_name() -> String:
	if _anim.pivot_active(): return _anim.last_pivot()
	if _anim.run_pivot_active(): return _anim.last_run_pivot()
	if _anim.sprint_stop_active(): return _anim.last_sprint_stop_variant()
	return "-"

func _physics_process(_delta: float) -> void:
	_tick += 1
	_player.enqueue_input(_input_for(_tick))
	var seg := _segment(_tick)
	var sig: float = _anim.pivot_signal()
	var clip := _clip_name()
	if sig > 0.05 and clip == "-":
		_desync_frames += 1
	var m: Dictionary = _seg_max.get(seg, {"signal": 0.0, "roll": 0.0, "clip": "-"})
	m["signal"] = maxf(m["signal"], sig)
	m["roll"] = maxf(m["roll"], absf(_player.camera_roll_deg))
	if clip != "-":
		m["clip"] = clip
	_seg_max[seg] = m
	_log.append("%d,%s,%s,%.2f,%s,%.3f,%.2f,%.2f" % [_tick, seg,
		_player.state_name(), _player.speed, clip, sig,
		_player.pivot_amount * 3.0, _player.camera_roll_deg])
	_label.text = "%s  %s %.1f m/s\nclip=%s signal=%.2f pivot_roll=%.1fdeg cam_roll=%.1fdeg" % [
		seg, _player.state_name(), _player.speed, clip, sig,
		_player.pivot_amount * 3.0, _player.camera_roll_deg]
	var target: Vector3 = _player.global_position + Vector3(4.6, 2.4, 4.6)
	_cam.global_position = _cam.global_position.lerp(target, 0.08) \
		if _tick > 1 else target
	_cam.look_at(_player.global_position + Vector3(0, 1.0, 0))
	if _tick % 2 == 0 and _tick > 10:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(OUT + "frames/f%04d.png" % _frame)
		_frame += 1
	if _tick >= 560:
		var f := FileAccess.open(OUT + "log.csv", FileAccess.WRITE)
		f.store_string("\n".join(_log))
		f.close()
		for s in _seg_max:
			print("[pivot-sync] ", s, " max_signal=%.3f max_cam_roll=%.2f clip=%s" % [
				_seg_max[s]["signal"], _seg_max[s]["roll"], _seg_max[s]["clip"]])
		print("[pivot-sync] frames=", _frame, " desync_frames=", _desync_frames)
		get_tree().quit()

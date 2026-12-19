extends Node3D
## CODM top-5 render bench: real arena + sun + AAA env, camera
## panning, one graphics level per run. llvmpipe relative frame
## times only — NOT phone FPS. Args: -- --level=0 --label=before
var _level := 1
var _label := "bench"
var _cam: Camera3D
var _t := 0.0
var _frames: Array[float] = []
var _last := 0
var _warm_frames := 12
var _sample_frames := 40
var _seen := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="): _level = clampi(int(a.trim_prefix("--level=")), 0, 2)
		elif a.begins_with("--label="): _label = a.trim_prefix("--label=")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	get_window().size = Vector2i(960, 540)
	var gfx: GDScript = load("res://scripts/graphics_aaa.gd")
	add_child(gfx.make_world_environment())
	var arena = ArenaNeon.build_arena(self)
	_cam = Camera3D.new()
	_cam.fov = 82.0; _cam.near = 0.05; _cam.far = 220.0
	_cam.position = Vector3(-19.0, 2.4, 8.5)
	add_child(_cam); _cam.current = true
	var sun := find_child("Sun", true, false) as DirectionalLight3D
	FeelAdaptiveQuality.apply_level(_level, sun, get_viewport())
	print("[CODM_BENCH] label=%s level=%d render_scale=%.2f" % [_label, _level, get_viewport().scaling_3d_scale])
	_last = Time.get_ticks_usec()

func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := float(now - _last) / 1000.0
	_last = now
	_t += ms / 1000.0
	_cam.position.x = -19.0 + 14.0 * (0.5 + 0.5 * sin(_t * 0.7))
	_cam.look_at(Vector3(8.0, 1.0, -3.0), Vector3.UP)
	_seen += 1
	if _seen <= _warm_frames: return
	_frames.append(ms)
	if _frames.size() >= _sample_frames:
		var s := _frames.duplicate(); s.sort()
		var sum := 0.0
		for v in s: sum += v
		var mean := sum / maxf(1.0, float(s.size()))
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out/codm-opt"))
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://out/codm-opt/%s-level%d.png" % [_label, _level])
		var res := {"label": _label, "level": _level,
			"render_scale": get_viewport().scaling_3d_scale,
			"frames": s.size(), "mean_ms": snappedf(mean, 0.01),
			"p50_ms": snappedf(s[int(0.5 * (s.size() - 1))], 0.01),
			"p95_ms": snappedf(s[int(0.95 * (s.size() - 1))], 0.01),
			"rel_fps": snappedf(1000.0 / mean, 0.1),
			"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			"note": "xvfb/llvmpipe relative, NOT phone FPS"}
		var f := FileAccess.open("res://out/codm-opt/%s-level%d.json" % [_label, _level], FileAccess.WRITE)
		f.store_string(JSON.stringify(res, "\t")); f.close()
		print("[CODM_BENCH] ", JSON.stringify(res))
		get_tree().quit()

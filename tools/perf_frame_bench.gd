## Perf frame bench — RELATIVE frame times only.
##
## Runs the real main scene (neon arena + player + viewmodel
## SubViewport + 4 bots hunting) under xvfb/llvmpipe, auto-PLAYs,
## warms up, then records real frame intervals (Time ticks, not the
## possibly-capped _process delta) plus Performance monitors.
## llvmpipe is software GL on a shared VM CPU: these numbers are
## NOT phone FPS and must never be quoted as such. They only rank
## before/after on the same scene, resolution and method.
##
## Run:
##   xvfb-run -a --server-args="-screen 0 1280x720x24" \
##     $GODOT --path . --resolution 1280x720 \
##     res://tools/perf_frame_bench.tscn -- \
##     --label=baseline-med --graphics=1 --warmup=8 --seconds=10
## Options: --graphics=0|1|2 (Low/Med/High, session only),
## --low-processor=on|off|keep, --out=<res:// path>.json
extends Node3D

var _label := "bench"
var _graphics := 1
var _bots := 4
var _warmup := 8.0
var _seconds := 10.0
var _low_processor := "keep"
var _out := ""
var _t := 0.0
var _wall_start := 0
var _last_usec := 0
var _frames: Array[float] = [] # ms
var _proc_ms: Array[float] = []
var _phys_ms: Array[float] = []
var _draw_calls: Array[float] = []
var _prims: Array[float] = []
var _objects: Array[float] = []
var _rays_start := 0
var _main: Node = null
var _done := false

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--label="):
			_label = arg.trim_prefix("--label=")
		elif arg.begins_with("--graphics="):
			_graphics = clampi(int(arg.trim_prefix("--graphics=")), 0, 2)
		elif arg.begins_with("--bots="):
			_bots = clampi(int(arg.trim_prefix("--bots=")), 0, 20)
		elif arg.begins_with("--warmup="):
			_warmup = float(arg.trim_prefix("--warmup="))
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--low-processor="):
			_low_processor = arg.trim_prefix("--low-processor=")
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if _out == "":
		_out = "res://out/perf/bench-%s.json" % _label
	if _low_processor == "on":
		OS.low_processor_usage_mode = true
	elif _low_processor == "off":
		OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# Project window is 1920x1080; llvmpipe at that size is ~1 fps.
	# Shrink the actual window (same scene/method before+after).
	get_window().size = Vector2i(640, 360)
	get_window().content_scale_size = Vector2i(640, 360)
	var packed := load("res://main.tscn") as PackedScene
	_main = packed.instantiate()
	add_child(_main)
	# Session-only graphics level + uncap: the bench measures frame
	# COST, so Engine.max_fps (settings frame cap) must not mask it.
	var settings: Variant = _main.get("_settings")
	if settings != null:
		settings.graphics = _graphics
		settings.adaptive_quality = false # fixed level under test
		settings.training_bot_count = _bots
	_main.call("_apply_settings")
	Engine.max_fps = 0
	var mc: Variant = _main.get("_match_controller")
	if mc != null:
		mc.set_bot_count_override(_bots)
	var menu: Variant = _main.get("_menu")
	if menu != null:
		menu.set_bot_count(_bots)
		menu.on_play_pressed()
	_last_usec = Time.get_ticks_usec()
	_wall_start = _last_usec
	print("[PERF_BENCH] label=%s graphics=%d low_processor=%s (OS=%s) warmup=%.0fs seconds=%.0fs" % [
		_label, _graphics, _low_processor, str(OS.low_processor_usage_mode) + " proj=" + str(ProjectSettings.get_setting("application/run/low_processor_usage_mode", "?")), _warmup, _seconds])

func _process(delta: float) -> void:
	if _done:
		return
	var now := Time.get_ticks_usec()
	var frame_ms := float(now - _last_usec) / 1000.0
	_last_usec = now
	_t = float(now - _wall_start) / 1000000.0 # wall clock: game delta dilates under llvmpipe
	if _t < _warmup:
		if _frames.is_empty():
			_rays_start = WorldModel.perf_ray_count + BotController.perf_ray_count
		return
	if _frames.is_empty():
		_rays_start = WorldModel.perf_ray_count + BotController.perf_ray_count
	_frames.append(frame_ms)
	_proc_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_phys_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_draw_calls.append(Performance.get_monitor(
		Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_prims.append(Performance.get_monitor(
		Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_objects.append(Performance.get_monitor(
		Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	if _t >= _warmup + _seconds:
		_finish()

static func _stats(values: Array[float]) -> Dictionary:
	if values.is_empty():
		return {}
	var sorted := values.duplicate()
	sorted.sort()
	var sum := 0.0
	for v in sorted:
		sum += v
	var n := sorted.size()
	return {
		"mean": snappedf(sum / n, 0.01),
		"p50": snappedf(sorted[int(0.50 * (n - 1))], 0.01),
		"p95": snappedf(sorted[int(0.95 * (n - 1))], 0.01),
		"p99": snappedf(sorted[int(0.99 * (n - 1))], 0.01),
		"max": snappedf(sorted[n - 1], 0.01),
	}

func _finish() -> void:
	_done = true
	var spawner: Variant = _main.get("_spawner") if _main != null else null
	var bots := 0
	if spawner != null:
		bots = spawner.spawned_bots.size()
	var result := {
		"label": _label,
		"note": "xvfb/llvmpipe relative frame times, NOT phone FPS",
		"graphics_level": _graphics,
		"low_processor_usage_mode": OS.low_processor_usage_mode,
		"resolution": str(get_viewport().get_visible_rect().size),
		"warmup_s": _warmup,
		"sample_s": _seconds,
		"frames": _frames.size(),
		"bots_alive": bots,
		"frame_ms": _stats(_frames),
		"process_ms": _stats(_proc_ms),
		"physics_ms": _stats(_phys_ms),
		"draw_calls": _stats(_draw_calls),
		"primitives": _stats(_prims),
		"render_objects": _stats(_objects),
		"node_count": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		# Resident GPU memory at end of window (texture caps work,
		# 2026-12-21). Desktop llvmpipe loads the S3TC variants;
		# ETC2 on Android is the same bytes/px class (RGB 0.5,
		# RGBA/normal 1.0), so the delta transfers, absolutes are
		# llvmpipe, NOT a phone.
		"texture_mem_mb": snappedf(Performance.get_monitor(
			Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.01),
		"buffer_mem_mb": snappedf(Performance.get_monitor(
			Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, 0.01),
		"video_mem_mb": snappedf(Performance.get_monitor(
			Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.01),
		"los_cover_rays_in_window":
			WorldModel.perf_ray_count + BotController.perf_ray_count - _rays_start,
		"outfit_applies_total": WorldModel.perf_outfit_applies,
	}
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(_out.get_base_dir()))
	var f := FileAccess.open(_out, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(result, "\t"))
		f.close()
	print("[PERF_BENCH] %s" % JSON.stringify(result))
	get_tree().quit()

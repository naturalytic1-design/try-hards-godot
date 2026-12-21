class_name PerfProbe
extends CanvasLayer
## On-device performance overlay (Patrick 2026-12-19: FPS 12-15 on
## his phone — he needs the numbers on screen to tell us where the
## frame goes). Toggle: Settings > GFX > PERF OVERLAY (default ON
## until the phone verdict lands). Mouse/touch transparent, updates
## 2x/s so the overlay itself costs nothing measurable.
##
## Read it as: FPS + worst frame = how bad; Frame vs Physics =
## CPU split; Draw calls / Primitives = GPU load; tier/scale line
## = what adaptive quality actually chose on this device.

@export_range(0.25, 5.0, 0.25) var sample_interval: float = 0.5

## Set by main on every settings apply: "tier LOW scale 0.50 bots 4".
var info_text := ""

var _elapsed: float = 0.0
var _label: Label
var _worst_ms: float = 0.0
var _frames: int = 0
var _frame_sum_ms: float = 0.0
var _last_usec: int = 0

func _ready() -> void:
	layer = 100
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.45)
	bg.position = Vector2(8, 196) # below minimap/KILLS
	bg.size = Vector2(430, 176)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_label = Label.new()
	_label.position = Vector2(16, 202)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 17)
	_label.add_theme_color_override("font_color", Color.WHITE)
	_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	_label.add_theme_constant_override("shadow_offset_x", 2)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	add_child(_label)
	_last_usec = Time.get_ticks_usec()
	_update_overlay()

func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_usec > 0:
		var ms := float(now - _last_usec) / 1000.0
		# Ignore the first frame after a hitch/menu (>1 s is not play).
		if ms < 1000.0:
			_worst_ms = maxf(_worst_ms, ms)
			_frame_sum_ms += ms
			_frames += 1
	_last_usec = now
	_elapsed += delta
	if _elapsed < sample_interval:
		return
	_elapsed = 0.0
	_update_overlay()
	_worst_ms = 0.0
	_frame_sum_ms = 0.0
	_frames = 0

func _update_overlay() -> void:
	var fps: float = Performance.get_monitor(Performance.TIME_FPS)
	var frame_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var physics_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var nav_ms: float = Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0
	var draw_calls: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var primitives: float = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var render_objects: float = Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	var nodes: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var active_3d: float = Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)
	var collision_pairs: float = Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)
	var video_mem_mb: float = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
	var avg_ms := _frame_sum_ms / maxf(1.0, float(_frames))
	var vp := get_viewport()
	var res := vp.get_visible_rect().size if vp != null else Vector2.ZERO
	_label.text = (
		"FPS: %.0f   avg %.1f ms   worst %.0f ms\n" % [fps, avg_ms, _worst_ms]
		+ "Frame: %.1f ms   Physics: %.1f ms   Nav: %.1f ms\n" % [frame_ms, physics_ms, nav_ms]
		+ "Draw calls: %.0f   Primitives: %.0f\n" % [draw_calls, primitives]
		+ "Render objects: %.0f   Nodes: %.0f\n" % [render_objects, nodes]
		+ "3D active bodies: %.0f   Collision pairs: %.0f\n" % [active_3d, collision_pairs]
		+ "Video memory: %.0f MB   %dx%d\n" % [video_mem_mb, int(res.x), int(res.y)]
		+ info_text
	)

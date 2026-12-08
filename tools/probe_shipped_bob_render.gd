extends SceneTree
## Round 2 D1 — rendered-pixel bob proof through the SHIPPED wiring.
## Instances the real main.tscn under a real (Xvfb/GL) renderer,
## auto-PLAYs, walks via TouchUI demo_stick (the shipped MoveInput
## feed), and dumps viewport frames as JPGs so the gun's screen travel
## can be measured in RENDERED pixels, not projection math.
## Also prints a per-frame CSV line so the JPG measurement can be
## cross-checked against the projected grip marker in the same run.
## Run (workspace quota is full, so script + frames live in /tmp):
##   xvfb-run -a --server-args="-screen 0 1280x720x24" \
##     ~/workspace/tools/Godot_v4.7.2-stable_linux.x86_64 \
##     --path ~/workspace/try-hards-fpv-feel --resolution 1280x720 \
##     -s /tmp/probe_shipped_bob_render.gd
## Frames land in /tmp/bob-render/{idle,walk,stop,run}_f####.jpg
## and the CSV goes to stdout ([bob-render] lines).

const OUT_DIR := "out/round2-d1-render"

var _main: Node
var _movement
var _vm
var _touch_ui
var _camera: Camera3D
var _menu: Node

var _frame := 0
var _phase := "wire"
var _phase_frame := 0
var _played := false
var _landed_wait := 0
var _wired := false


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var scene: PackedScene = load("res://main.tscn")
	_main = scene.instantiate()
	root.add_child(_main)
	# NOTE: Main._ready runs after this _initialize returns, so the
	# node refs are wired lazily in _process (phase "wire"), not here.


func _wire() -> bool:
	# _ready has run once these are non-null.
	_movement = _main.get("_movement")
	_vm = _main.get("_viewmodel")
	_touch_ui = _main.get("_touch_ui")
	_menu = _main.get("_menu")
	if _movement != null and _movement.view_rig != null:
		_camera = _movement.view_rig.get_node_or_null("Camera3D")
	if _menu == null or _movement == null or _vm == null or _touch_ui == null:
		return false
	_wired = true
	print("[bob-render] wired; movement=%s vm=%s touch=%s camera=%s" % [
		_movement != null, _vm != null, _touch_ui != null, _camera != null])
	_set_phase("boot")
	return true


func _set_phase(p: String) -> void:
	_phase = p
	_phase_frame = 0
	print("[bob-render] phase=%s" % p)


func _capture(tag: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("[bob-render] %s frame %d: NO IMAGE" % [tag, _phase_frame])
		return
	var path := "%s/%s_f%04d.jpg" % [OUT_DIR, tag, _phase_frame]
	img.save_jpg(path, 0.88)


func _log_frame(tag: String) -> void:
	var speed := -1.0
	var bob_y := 0.0
	var gun_y := 0.0
	var proj_px := -1.0
	if _movement != null:
		speed = _movement.speed
	if _vm != null:
		bob_y = _vm._bob_offset.y
		if _vm._gun_root != null:
			gun_y = _vm._gun_root.position.y
		if _camera != null:
			var fracs: Array[Vector2] = _vm.hand_screen_fracs(_camera)
			if fracs.size() > 4:
				proj_px = fracs[4].y * _camera.get_viewport().get_visible_rect().size.y
	print("[bob-render] %s,%d,%.2f,%.5f,%.5f,%.1f" % [tag, _phase_frame, speed, bob_y, gun_y, proj_px])


func _process(delta: float) -> bool:
	_frame += 1
	_phase_frame += 1
	if not _wired:
		if _frame > 600:
			print("[bob-render] ERROR: Main._ready never wired")
			return true
		if _wire():
			pass
		else:
			return false
	match _phase:
		"boot":
			if _frame >= 30 and not _played:
				_played = true
				_menu.on_play_pressed()
				_set_phase("wait_land")
		"wait_land":
			if _movement != null and _movement.is_on_floor():
				_set_phase("settle")
			_landed_wait += 1
			if _landed_wait > 600:
				print("[bob-render] ERROR: player never landed")
				return true
		"settle":
			# 2 s: match-start swap-draw arc settles, gun at hip.
			if _phase_frame >= 120:
				_set_phase("idle")
		"idle":
			_capture("idle")
			_log_frame("idle")
			if _phase_frame >= 30:
				_touch_ui.demo_mode = true
				_touch_ui.demo_stick = Vector2(0.0, 0.87)
				_set_phase("walk")
		"walk":
			_capture("walk")
			_log_frame("walk")
			if _phase_frame >= 90:
				_touch_ui.demo_stick = Vector2.ZERO
				_set_phase("stop")
		"stop":
			_capture("stop")
			_log_frame("stop")
			if _phase_frame >= 60:
				_touch_ui.demo_stick = Vector2(0.0, 1.0)
				_set_phase("run")
		"run":
			_capture("run")
			_log_frame("run")
			if _phase_frame >= 90:
				_touch_ui.demo_mode = false
				_touch_ui.demo_stick = Vector2.ZERO
				print("[bob-render] DONE")
				return true
	return false

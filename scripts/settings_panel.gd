## SettingsPanel — Depth 2 + UI stream: the settings UI, built in code
## like the menu. A full-screen overlay (same industrial colours as the
## menu) with: look-sensitivity + hip-FOV + VOLUME sliders, Graphics
## LOW/MED/HIGH buttons, Frame Rate 30/60 buttons, and CLOSE (saves).
## The panel edits the TryHardsSettings object and calls `on_changed`
## after every edit, so main.gd can apply + save immediately — the player
## sees the change without leaving the menu. Volume applies itself
## (TryHardsSettings.apply_volume) and persists in user://settings.cfg,
## so it survives a restart. Layout is built from the LIVE viewport
## size (scale = height / 1080) and rebuilt on size_changed — the old
## fixed-pixel layout put CLOSE off-screen on a 720p phone.
## CUT HINT: delete this file + scripts/settings.gd, the SETTINGS button
## in menu_controller._build_menu, main._apply_settings() +
## main._adaptive_quality(), and the look_sensitivity / hip_fov_override
## hooks (their defaults preserve the old behaviour exactly).
class_name SettingsPanel
extends CanvasLayer

const COL_BG := Color(0.05, 0.07, 0.09, 1.0) # Fully opaque — the menu ghosted through the panel and made it look like a translucent overlay, not a screen of its own.
const COL_INK := Color(0.92, 0.93, 0.90)
const COL_ACCENT := Color(1.0, 0.30, 0.0)
const DISPLAY_FONT := preload("res://fonts/JetBrainsMono-Bold.ttf")

var settings: TryHardsSettings
var on_changed: Callable

var _root: Control
var _sens_slider: HSlider
var _sens_label: Label
var _fov_slider: HSlider
var _fov_label: Label
var _vol_slider: HSlider
var _vol_label: Label
var _gfx_buttons: Array[Button] = []
var _fps_buttons: Array[Button] = []

func setup(p_settings: TryHardsSettings, p_on_changed: Callable) -> void:
	settings = p_settings
	on_changed = p_on_changed
	# The panel must work while the tree is paused (it opens from the
	# pause menu mid-match), so it processes always.
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	visible = false
	_build()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_size_changed)

func _on_viewport_size_changed() -> void:
	if visible:
		_build()

func _build() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
		_gfx_buttons.clear()
		_fps_buttons.clear()
	var vp := get_viewport()
	var scale := TryHardsUiKit.scale_factor(vp)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)

	TryHardsUiKit.centred_label(_root, vp, scale, "SETTINGS", Vector2(0, -330), Vector2(600, 56), 56)
	_sens_label = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(0, -262), Vector2(800, 40), 32)
	_sens_slider = TryHardsUiKit.slider(_root, vp, scale, Vector2(0, -216), Vector2(800, 40), 0.5, 2.0, 0.1, settings.look_sensitivity)
	_sens_slider.value_changed.connect(_on_sens_changed)
	_fov_label = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(0, -170), Vector2(800, 40), 32)
	_fov_slider = TryHardsUiKit.slider(_root, vp, scale, Vector2(0, -124), Vector2(800, 40), 70.0, 90.0, 1.0, settings.hip_fov)
	_fov_slider.value_changed.connect(_on_fov_changed)
	_vol_label = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(0, -78), Vector2(800, 40), 32)
	_vol_slider = TryHardsUiKit.slider(_root, vp, scale, Vector2(0, -32), Vector2(800, 40), 0.0, 1.0, 0.05, settings.volume)
	_vol_slider.value_changed.connect(_on_vol_changed)
	_refresh_labels()

	TryHardsUiKit.centred_label(_root, vp, scale, "GRAPHICS", Vector2(0, 14), Vector2(800, 40), 32)
	var gfx_names := ["LOW", "MED", "HIGH"]
	for i in 3:
		var b := TryHardsUiKit.centred_button(_root, vp, scale, gfx_names[i], Vector2(-240 + i * 240, 74), Vector2(210, 70), 32, false)
		var level := i
		b.pressed.connect(func() -> void: _on_graphics_pressed(level))
		_gfx_buttons.append(b)
	TryHardsUiKit.centred_label(_root, vp, scale, "FRAME RATE", Vector2(0, 134), Vector2(800, 40), 32)
	for i in 2:
		var fps := 30 if i == 0 else 60
		var b := TryHardsUiKit.centred_button(_root, vp, scale, "%d FPS" % fps, Vector2(-120 + i * 240, 194), Vector2(210, 70), 32, false)
		b.pressed.connect(func() -> void: _on_fps_pressed(fps))
		_fps_buttons.append(b)
	_refresh_buttons()

	var close := TryHardsUiKit.centred_button(_root, vp, scale, "CLOSE", Vector2(0, 274), Vector2(300, 80), 44)
	close.pressed.connect(_on_close_pressed)

func _refresh_labels() -> void:
	_sens_label.text = "LOOK SENSITIVITY  %.1fx" % settings.look_sensitivity
	_fov_label.text = "HIP FOV  %d" % int(settings.hip_fov)
	_vol_label.text = "VOLUME  %d%%" % int(round(settings.volume * 100.0))

func _refresh_buttons() -> void:
	for i in _gfx_buttons.size():
		_set_selected(_gfx_buttons[i], settings.graphics == i)
	for i in _fps_buttons.size():
		_set_selected(_fps_buttons[i], settings.frame_rate == (30 if i == 0 else 60))

func _set_selected(b: Button, selected: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(1.0, 0.30, 0.0, 0.95) if selected else Color(0.15, 0.18, 0.22, 0.9)
	normal.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", normal)

func _on_sens_changed(value: float) -> void:
	settings.look_sensitivity = value
	_refresh_labels()
	_emit_changed()

func _on_fov_changed(value: float) -> void:
	settings.hip_fov = value
	_refresh_labels()
	_emit_changed()

func _on_vol_changed(value: float) -> void:
	settings.volume = value
	settings.apply_volume()
	_refresh_labels()
	_emit_changed()

func _on_graphics_pressed(level: int) -> void:
	settings.graphics = level
	_refresh_buttons()
	_emit_changed()

func _on_fps_pressed(fps: int) -> void:
	settings.frame_rate = fps
	_refresh_buttons()
	_emit_changed()

func _on_close_pressed() -> void:
	settings.save()
	visible = false

func _emit_changed() -> void:
	if on_changed.is_valid():
		on_changed.call()

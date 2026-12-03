## SettingsPanel — Depth 2: the settings UI, built in code like the menu.
## A full-screen overlay (same industrial colours as the menu) with:
## look-sensitivity + hip-FOV sliders, Graphics LOW/MED/HIGH buttons,
## Frame Rate 30/60 buttons, and CLOSE (saves). The panel edits the
## TryHardsSettings object and calls `on_changed` after every edit, so
## main.gd can apply + save immediately — the player sees the change
## without leaving the menu.
## CUT HINT: delete this file + scripts/settings.gd (see its header).
class_name SettingsPanel
extends CanvasLayer

const COL_BG := Color(0.05, 0.07, 0.09, 1.0) # Round-3 F10: fully opaque (was 0.97) — the menu ghosted through the panel and made it look like a translucent overlay, not a screen of its own.
const COL_INK := Color(0.92, 0.93, 0.90)
const COL_ACCENT := Color(0.85, 0.25, 0.20)
# Round-3 F8: the settings panel uses the JetBrains Mono Bold display
# font (OFL, res://fonts/) like the menu and HUD.
const DISPLAY_FONT := preload("res://fonts/JetBrainsMono-Bold.ttf")

var settings: TryHardsSettings
var on_changed: Callable

var _sens_slider: HSlider
var _sens_label: Label
var _fov_slider: HSlider
var _fov_label: Label
var _gfx_buttons: Array[Button] = []
var _fps_buttons: Array[Button] = []

func setup(p_settings: TryHardsSettings, p_on_changed: Callable) -> void:
	settings = p_settings
	on_changed = p_on_changed
	# Round-3 F2: the panel must work while the tree is paused (it
	# opens from the pause menu mid-match), so it processes always.
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	visible = false
	_build()

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var bg := ColorRect.new()
	bg.color = COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

	var title := _label("SETTINGS", Vector2(-300, -320), Vector2(600, 80), 64)
	root.add_child(title)
	_sens_label = _label("", Vector2(-400, -200), Vector2(800, 50), 36)
	root.add_child(_sens_label)
	_sens_slider = _slider(Vector2(-400, -150), Vector2(800, 40), 0.5, 2.0, 0.1, settings.look_sensitivity)
	_sens_slider.value_changed.connect(_on_sens_changed)
	root.add_child(_sens_slider)
	_fov_label = _label("", Vector2(-400, -60), Vector2(800, 50), 36)
	root.add_child(_fov_label)
	_fov_slider = _slider(Vector2(-400, -10), Vector2(800, 40), 70.0, 90.0, 1.0, settings.hip_fov)
	_fov_slider.value_changed.connect(_on_fov_changed)
	root.add_child(_fov_slider)
	_refresh_labels()

	var gfx_title := _label("GRAPHICS", Vector2(-400, 80), Vector2(800, 50), 36)
	root.add_child(gfx_title)
	var gfx_names := ["LOW", "MED", "HIGH"]
	for i in 3:
		var b := _button(gfx_names[i], Vector2(-330 + i * 230, 140), Vector2(200, 80), 36)
		var level := i
		b.pressed.connect(func() -> void: _on_graphics_pressed(level))
		_gfx_buttons.append(b)
		root.add_child(b)
	var fps_title := _label("FRAME RATE", Vector2(-400, 250), Vector2(800, 50), 36)
	root.add_child(fps_title)
	for i in 2:
		var fps := 30 if i == 0 else 60
		var b := _button("%d FPS" % fps, Vector2(-215 + i * 230, 310), Vector2(200, 80), 36)
		b.pressed.connect(func() -> void: _on_fps_pressed(fps))
		_fps_buttons.append(b)
		root.add_child(b)
	_refresh_buttons()

	var close := _button("CLOSE", Vector2(-150, 420), Vector2(300, 90), 44)
	close.pressed.connect(_on_close_pressed)
	root.add_child(close)

func _label(text: String, pos: Vector2, size: Vector2, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_font_override("font", DISPLAY_FONT) # Round-3 F8: mono display font.
	l.add_theme_color_override("font_color", COL_INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.position = pos
	l.size = size
	return l

func _slider(pos: Vector2, size: Vector2, min_v: float, max_v: float, step: float, value: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.set_anchors_preset(Control.PRESET_CENTER)
	s.position = pos
	s.size = size
	# Round-3 F10: the default HSlider is a thin grey track with a
	# ~14 px handle — a small thumb target next to the big chunky
	# buttons. Thicker track (a solid bar) + a large round grabber
	# (36 px, the accent red) so it matches the button style.
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.35, 0.38, 0.42)
	track.set_corner_radius_all(6)
	track.content_margin_top = 6.0
	track.content_margin_bottom = 6.0
	s.add_theme_stylebox_override("slider", track)
	var grabber := _make_circle_texture(Color(0.85, 0.25, 0.20), 48)
	s.add_theme_icon_override("grabber", grabber)
	s.add_theme_icon_override("grabber_highlight", grabber)
	return s

func _make_circle_texture(color: Color, px: int) -> ImageTexture:
	# A solid disc, for the slider grabber (same trick as the touch
	# joystick circles in touch_ui.gd).
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	for y in range(px):
		for x in range(px):
			var dx: float = (float(x) + 0.5) / px - 0.5
			var dy: float = (float(y) + 0.5) / px - 0.5
			var d: float = sqrt(dx * dx + dy * dy) * 2.0
			var a: float = 0.0 if d >= 1.0 else clampf((1.0 - d) * 8.0, 0.0, 1.0)
			var c := color
			c.a *= a
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

func _button(text: String, pos: Vector2, size: Vector2, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_font_override("font", DISPLAY_FONT) # Round-3 F8: mono display font.
	b.add_theme_color_override("font_color", Color.WHITE)
	b.set_anchors_preset(Control.PRESET_CENTER)
	b.position = pos
	b.size = size
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.15, 0.18, 0.22, 0.9)
	normal.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", normal)
	var pressed := StyleBoxFlat.new()
	pressed.bg_color = Color(0.85, 0.25, 0.20, 0.95)
	pressed.set_corner_radius_all(10)
	b.add_theme_stylebox_override("pressed", pressed)
	return b

func _refresh_labels() -> void:
	_sens_label.text = "LOOK SENSITIVITY  %.1fx" % settings.look_sensitivity
	_fov_label.text = "HIP FOV  %d" % int(settings.hip_fov)

func _refresh_buttons() -> void:
	for i in _gfx_buttons.size():
		_set_selected(_gfx_buttons[i], settings.graphics == i)
	for i in _fps_buttons.size():
		_set_selected(_fps_buttons[i], settings.frame_rate == (30 if i == 0 else 60))

func _set_selected(b: Button, selected: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.85, 0.25, 0.20, 0.95) if selected else Color(0.15, 0.18, 0.22, 0.9)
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

## KillFeed — twin kill feed (Patrick 2026-12-22, reference):
## plain right-aligned text top-right, no plate/background:
## killer white, [WEAPON] orange, victim orange, white skull glyph
## at the right edge (orange skull on a headshot). Newest on top,
## holds 4 s, fades over 1 s. Timing via advance_time(delta) so
## tests can fast-forward deterministically.
class_name KillFeed
extends Control

const FADE_AFTER_SECS := 4.0
const FADE_SECS := 1.0
const MAX_ENTRIES := 5
const ENTRY_HEIGHT_REF := 36.0 # ref px per row, 1920x1080 space

var _entries: Array[Dictionary] = [] # {label, skull, plain, age}
var _scale := 1.0

## Small skull glyph drawn per row (twin icon language).
class SkullGlyph:
	extends Control
	var ink := Color(0.97, 0.98, 0.99, 0.95)
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size / 2.0
		var u := minf(size.x, size.y) / 2.0
		draw_circle(c + Vector2(0, -0.16) * u + Vector2(0, 1.5), u * 0.52, Color(0, 0, 0, 0.45))
		draw_circle(c + Vector2(0, -0.16) * u, u * 0.52, ink)
		draw_rect(Rect2(c + Vector2(-0.30, 0.18) * u, Vector2(0.60, 0.44) * u), ink)
		var dark := Color(0.04, 0.05, 0.06, 0.9)
		draw_circle(c + Vector2(-0.22, -0.10) * u, u * 0.14, dark)
		draw_circle(c + Vector2(0.22, -0.10) * u, u * 0.14, dark)
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(0, 0.06) * u, c + Vector2(0.10, 0.28) * u,
			c + Vector2(-0.10, 0.28) * u]), dark)
		for i in range(-1, 2):
			draw_line(c + Vector2(float(i) * 0.18, 0.38) * u,
				c + Vector2(float(i) * 0.18, 0.60) * u, dark,
				maxf(1.2, u * 0.06), true)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup(scale: float) -> void:
	_scale = scale

func add_kill(killer: String, victim: String, headshot: bool = false, weapon: String = "") -> void:
	var plain := "%s  >  %s" % [killer, victim]
	if headshot:
		plain += "  •  HEADSHOT"
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.add_theme_font_size_override("normal_font_size", int(28 * _scale))
	rt.add_theme_font_override("normal_font", preload("res://fonts/BarlowCondensed-Medium.ttf"))
	rt.add_theme_color_override("default_color", Color(0.97, 0.98, 0.99))
	rt.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	rt.add_theme_constant_override("shadow_offset_x", 1)
	rt.add_theme_constant_override("shadow_offset_y", 1)
	var weap := ""
	if weapon != "":
		weap = "  [color=#ff7a1a][%s][/color]" % weapon.to_upper()
	rt.text = "[right][color=#f7f9fa]%s[/color]%s  [color=#ff7a1a]%s[/color][/right]" % [killer, weap, victim]
	var row := Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(420.0 * _scale, ENTRY_HEIGHT_REF * _scale)
	row.size = row.custom_minimum_size
	rt.set_anchors_preset(Control.PRESET_FULL_RECT)
	rt.offset_right = -40.0 * _scale # skull gutter
	row.add_child(rt)
	var skull := SkullGlyph.new()
	skull.position = Vector2(row.size.x - 34.0 * _scale, 1.0 * _scale)
	skull.size = Vector2(30.0, 30.0) * _scale
	# Skull stays white like the reference, headshot or not.
	row.add_child(skull)
	add_child(row)
	_entries.push_front({"label": row, "plain": plain, "age": 0.0})
	while _entries.size() > MAX_ENTRIES:
		var old: Dictionary = _entries.pop_back()
		(old["label"] as Node).queue_free()
	_layout()

func clear_feed() -> void:
	for e in _entries:
		(e["label"] as Node).queue_free()
	_entries.clear()

func entry_count() -> int:
	return _entries.size()

func entry_texts() -> Array[String]:
	var out: Array[String] = []
	for e in _entries:
		out.append(String(e["plain"]))
	return out

func advance_time(delta: float) -> void:
	var i := _entries.size() - 1
	while i >= 0:
		var e: Dictionary = _entries[i]
		e["age"] = float(e["age"]) + delta
		var age: float = e["age"]
		var label: Control = e["label"] as Control
		if age >= FADE_AFTER_SECS + FADE_SECS:
			label.queue_free()
			_entries.remove_at(i)
		elif age > FADE_AFTER_SECS:
			var a: float = 1.0 - (age - FADE_AFTER_SECS) / FADE_SECS
			label.modulate = Color(1, 1, 1, a)
		i -= 1
	if _entries.size() > 0:
		_layout()

func _layout() -> void:
	for i in _entries.size():
		var label: Control = _entries[i]["label"] as Control
		# Right-aligned to the feed's right edge; slide in from right.
		var age: float = _entries[i]["age"]
		var slide := 34.0 * _scale * (1.0 - clampf(age / 0.22, 0.0, 1.0))
		label.position = Vector2(size.x - label.size.x + slide,
			i * ENTRY_HEIGHT_REF * _scale)

func _process(delta: float) -> void:
	advance_time(delta)

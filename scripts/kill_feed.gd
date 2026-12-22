## KillFeed — the in-match kill feed (UI stream).
## Top-left, under the score: the most recent kill on top, up to
## MAX_ENTRIES, each entry fading out after FADE_AFTER_SECS.
## Data contract (Play stream): call add_kill(killer, victim, headshot)
## for every kill in the match — gun, knife and grenade kills all count.
## Until Play wires its feed in, TouchUI feeds it from combat:
## a confirmed kill is "YOU > BOT", a death is "BOT > YOU".
## Timing is driven by advance_time(delta) so GUT tests can fast-forward
## it deterministically; _process calls it every frame in the game.
class_name KillFeed
extends Control

const FADE_AFTER_SECS := 4.0 # an entry holds full-strength for 4 s…
const FADE_SECS := 1.0 # …then fades out over 1 s and is removed
const MAX_ENTRIES := 5
const ENTRY_HEIGHT_REF := 42.0 # ref px per row, in the 1920x1080 space

var _entries: Array[Dictionary] = [] # {label: Label, plain: String, age: float}
var _scale := 1.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup(scale: float) -> void:
	_scale = scale

func add_kill(killer: String, victim: String, headshot: bool = false) -> void:
	var plain := "%s  >  %s" % [killer, victim]
	if headshot:
		plain += "  •  HEADSHOT"
	# Backed plate (readable over bright ground/sky), sharp corners,
	# left edge coloured by relation: orange = your kill, cyan = your
	# death, grey = somebody else's fight. Killer white, victim muted;
	# YOU always reads in its relation colour.
	var edge := Color(0.45, 0.50, 0.56)
	if killer == "YOU":
		edge = Color(1.0, 0.42, 0.04)
	elif victim == "YOU":
		edge = Color(0.0, 0.85, 1.0)
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0) # no kill-feed bg (CODM plain text)
	box.border_color = edge
	box.border_width_left = 0
	box.border_width_bottom = 0
	box.skew = Vector2(-0.045, 0.0) # plates lean into the action
	box.set_corner_radius_all(0)
	box.shadow_color = Color(0, 0, 0, 0)
	box.shadow_size = int(5 * _scale)
	box.shadow_offset = Vector2(0, 2 * _scale)
	box.content_margin_left = 12 * _scale
	box.content_margin_right = 14 * _scale
	box.content_margin_top = 3 * _scale
	box.content_margin_bottom = 3 * _scale
	plate.add_theme_stylebox_override("panel", box)
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.add_theme_font_size_override("normal_font_size", int(29 * _scale))
	rt.add_theme_font_override("normal_font", TryHardsUiKit.DISPLAY_FONT_BOLD)
	rt.add_theme_color_override("default_color", Color(0.97, 0.98, 0.99))
	rt.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	rt.add_theme_constant_override("shadow_offset_x", 2)
	rt.add_theme_constant_override("shadow_offset_y", 2)
	rt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	rt.add_theme_constant_override("outline_size", 6)
	var kcol := "#ff6a1a" if killer == "YOU" else "#f7f9fa"
	var vcol := "#00d9ff" if victim == "YOU" else "#a8b2ba"
	var head := "  [color=#ff6a1a]• HEADSHOT[/color]" if headshot else ""
	rt.text = "[color=%s]%s[/color]  [color=#5c666e]›[/color]  [color=%s]%s[/color]%s" % [kcol, killer, vcol, victim, head]
	plate.add_child(rt)
	# RichTextLabel reports no minimum width in a container; size the
	# plate from the measured text so it hugs the entry.
	var plain_w := TryHardsUiKit.DISPLAY_FONT_BOLD.get_string_size(
		plain.replace("  >  ", "  ›  "), HORIZONTAL_ALIGNMENT_LEFT, -1,
		int(29 * _scale)).x
	rt.custom_minimum_size = Vector2(plain_w + 6 * _scale, 32 * _scale)
	rt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plate.custom_minimum_size = Vector2(plain_w + 38 * _scale, 38 * _scale)
	plate.size = plate.custom_minimum_size
	plate.position = Vector2.ZERO
	add_child(plate)
	_entries.push_front({"label": plate, "plain": plain, "age": 0.0})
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
		# Slide-in from the left edge over the first 0.22 s.
		var age: float = _entries[i]["age"]
		var slide := -34.0 * _scale * (1.0 - clampf(age / 0.22, 0.0, 1.0))
		label.position = Vector2(slide, i * ENTRY_HEIGHT_REF * _scale)

func _process(delta: float) -> void:
	advance_time(delta)

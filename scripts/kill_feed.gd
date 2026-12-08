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
const ENTRY_HEIGHT_REF := 44.0 # ref px per row, in the 1920x1080 space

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
	# The killer reads in the accent orange, the victim in white —
	# one glance says who won the fight. (RichTextLabel, so the
	# bbcode carries the colours; `plain` is the testable text.)
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.add_theme_font_size_override("normal_font_size", int(28 * _scale))
	rt.add_theme_font_override("normal_font", TryHardsUiKit.DISPLAY_FONT)
	rt.add_theme_color_override("default_color", Color.WHITE)
	var head := "  [color=#ff8c66]• HEADSHOT[/color]" if headshot else ""
	rt.text = "[color=#ff4d00]%s[/color]  >  %s%s" % [killer, victim, head]
	rt.position = Vector2.ZERO
	rt.size = Vector2(size.x, ENTRY_HEIGHT_REF * _scale)
	add_child(rt)
	_entries.push_front({"label": rt, "plain": plain, "age": 0.0})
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
		var label: RichTextLabel = e["label"] as RichTextLabel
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
		label.position = Vector2(0, i * ENTRY_HEIGHT_REF * _scale)

func _process(delta: float) -> void:
	advance_time(delta)

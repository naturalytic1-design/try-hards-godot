## MatchEndUI — the match-end screen (UI stream).
## The winner's name, the final score (kills/deaths per player, most
## kills on top), PLAY AGAIN and HOME. Replaces the old results panel
## that lived inside menu_controller.gd (TIME UP + this match's kills
## only — no per-player table, no winner name).
##
## Data contract (Play stream): MenuController passes the final table to
## show_match_end(winner_name, rows, is_best). Each row is a Dictionary:
##   {"name": String, "kills": int, "deaths": int}
## Rows arrive sorted by kills, best first; the screen re-sorts anyway.
## winner_name is the winning player's name ("YOU" for the local player).
## is_best marks a new personal best (solo: most kills in one match).
## Signals: play_again_requested, home_requested.
class_name MatchEndUI
extends CanvasLayer

signal play_again_requested
signal home_requested

var _root: Control
var _winner_name := ""
var _rows: Array = []
var _is_best := false
var _local_stats := "" # e.g. "DEATHS 1  •  ACCURACY 75%" — the local player's extra line, empty when Play does not supply one.
var _progression := "" # XP/medals/level-up lines from TryHardsProgress' report, empty when not supplied.
var _title_label: Label
var _table_label: Label
var _stats_label: Label

const MAX_TABLE_ROWS := 5 # the panel fits 5 rows; more players get an "… AND N MORE" line.

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 25
	visible = false
	_build()
	get_viewport().size_changed.connect(_on_viewport_size_changed)

func _on_viewport_size_changed() -> void:
	if visible:
		_build()

func show_match_end(winner_name: String, rows: Array, is_best: bool = false, local_stats: String = "", progression: String = "") -> void:
	_winner_name = winner_name
	_rows = rows.duplicate()
	_is_best = is_best
	_local_stats = local_stats
	_progression = progression
	visible = true
	_build()

func hide_match_end() -> void:
	visible = false

func winner_name() -> String:
	return _winner_name

func table_text() -> String:
	return _table_label.text if _table_label != null else ""

func stats_text() -> String:
	return _stats_label.text if _stats_label != null else ""

func progression_text() -> String:
	return _progression

func _sorted_rows() -> Array:
	var sorted: Array = _rows.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("kills", 0)) > int(b.get("kills", 0)))
	return sorted

func _build() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
	var vp := get_viewport()
	var scale := TryHardsUiKit.scale_factor(vp)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	TryHardsUiKit.full_rect_dim(_root, 0.85)
	# Meta panel geometry (820x900, progression block) + modes DRAW title.
	TryHardsUiKit.panel(_root, vp, scale, Vector2(0, 0), Vector2(820, 900))
	var title := "YOU WIN" if _winner_name == "YOU" else \
		"DRAW" if _winner_name == "DRAW" else "%s WINS" % _winner_name.to_upper()
	_title_label = TryHardsUiKit.centred_label(_root, vp, scale, title, Vector2(0, -380), Vector2(720, 80), 64)
	if _is_best:
		TryHardsUiKit.centred_label(_root, vp, scale, "NEW BEST!", Vector2(0, -305), Vector2(720, 44), 36, TryHardsUiKit.COL_OK)
	# The header uses the SAME format as the rows (28 chars, same font
	# size, same 720 px label) so its columns line up with the numbers
	# below — a hand-spaced header drifted off the columns.
	var header: String = "%-14s %5s %7s" % ["NAME", "KILLS", "DEATHS"]
	TryHardsUiKit.centred_label(_root, vp, scale, header, Vector2(0, -245), Vector2(720, 36), 28, TryHardsUiKit.COL_MUTE)
	var lines: Array[String] = []
	var shown := _sorted_rows()
	if shown.size() > MAX_TABLE_ROWS:
		shown = shown.slice(0, MAX_TABLE_ROWS)
	for r in shown:
		var d: Dictionary = r
		# Monospace table: the name column is padded, so the numbers
		# line up (JetBrains Mono is fixed-width by design).
		lines.append("%-14s %5d %7d" % [String(d.get("name", "?")).to_upper(), int(d.get("kills", 0)), int(d.get("deaths", 0))])
	if _sorted_rows().size() > MAX_TABLE_ROWS:
		lines.append("… AND %d MORE" % (_sorted_rows().size() - MAX_TABLE_ROWS))
	# The table label is top-aligned, so its CENTRE is its top plus
	# half its height: top -145, 6 lines max at ~35 px = 210 tall,
	# centre -40. (Positioning it by centre -120 put its first row
	# on top of NEW BEST! and the header.)
	_table_label = TryHardsUiKit.centred_label(_root, vp, scale, "\n".join(lines), Vector2(0, -110), Vector2(720, 210), 28)
	_table_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_stats_label = TryHardsUiKit.centred_label(_root, vp, scale, _local_stats, Vector2(0, 84), Vector2(720, 40), 28, TryHardsUiKit.COL_MUTE)
	# Progression block: XP breakdown, medals, level-ups (meta slice).
	# Up to 4 lines at 26 px; top-aligned so it grows downward.
	var prog := TryHardsUiKit.centred_label(_root, vp, scale, _progression, Vector2(0, 172), Vector2(780, 150), 22, TryHardsUiKit.COL_OK)
	prog.name = "ProgressionLabel"
	prog.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	prog.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prog.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var again := TryHardsUiKit.centred_button(_root, vp, scale, "PLAY AGAIN", Vector2(0, 318), Vector2(440, 100), 56)
	again.pressed.connect(func() -> void: play_again_requested.emit())
	var home := TryHardsUiKit.centred_button(_root, vp, scale, "HOME", Vector2(0, 410), Vector2(280, 64), 36, false)
	home.pressed.connect(func() -> void: home_requested.emit())

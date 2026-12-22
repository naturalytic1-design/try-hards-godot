## MatchEndUI — post-match results screen (BO6 wave 3 visual pass
## 2026-12-21). Landscape hero layout instead of the old portrait
## panel: left = VICTORY / winner hero type, XP earned, medal chips,
## local stat line; right = full scoreboard (rank, name, K, D, K/D,
## up to 10 rows, local row lit); PLAY AGAIN / HOME bottom-right.
##
## Data contract: MenuController passes the final table to
## show_match_end(winner_name, rows, is_best, local_stats,
## progression). Rows: {"name": String, "kills": int, "deaths": int}.
## winner_name is the winning player/team ("YOU" = local player).
## progression is the TryHardsProgress report text (XP line first,
## "MEDALS: A  •  B" line parsed into chips for display; the raw
## string stays available via progression_text()).
## Signals: play_again_requested, home_requested.
class_name MatchEndUI
extends CanvasLayer

signal play_again_requested
signal home_requested

var _root: Control
var _winner_name := ""
var _rows: Array = []
var _is_best := false
var _local_stats := ""
var _progression := ""
var _title_label: Label
var _table_text := ""
var _stats_label: Label

const MAX_TABLE_ROWS := 10 # full 5v5 table; more gets a "+N MORE" line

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
	return _table_text

func stats_text() -> String:
	return _stats_label.text if _stats_label != null else _local_stats

func progression_text() -> String:
	return _progression

func _sorted_rows() -> Array:
	var sorted: Array = _rows.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("kills", 0)) > int(b.get("kills", 0)))
	return sorted

func _kd(kills: int, deaths: int) -> String:
	return "%.2f" % (float(kills) / float(maxi(deaths, 1)))

func _build() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
	var vp := get_viewport()
	var scale := TryHardsUiKit.scale_factor(vp)
	var half_w := TryHardsUiKit.half_width(vp, scale)
	var left_x := -half_w + 56.0
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	# Flagship backdrop (2026-12-22 refs): gunmetal glass, cyan
	# slashes, horizon band — the results screen is a hero moment.
	UiFlagship.backdrop(_root, scale, 0.96)
	UiFlagship.glass(_root, scale, Vector2(0, 0),
		Vector2(half_w * 2.0 - 64.0, 1008), false, true)

	var rows_all := _sorted_rows()
	var won := _winner_name == "YOU"
	var title := "VICTORY" if won else \
		"DRAW" if _winner_name == "DRAW" else "%s WINS" % _winner_name.to_upper()
	var title_size := 132 if title.length() <= 8 else 92
	var eyebrow := TryHardsUiKit.centred_label(_root, vp, scale,
		"MATCH END  //  OPERATION COMPLETE", Vector2(left_x + 300.0, -468),
		Vector2(560, 34), 24, UiFlagship.CYAN, true)
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	eyebrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TryHardsUiKit.accent_bar(_root, scale, Vector2(left_x + 6.0, -392), Vector2(12, 118),
		UiFlagship.CYAN if won else UiFlagship.DANGER)
	_title_label = TryHardsUiKit.centred_label(_root, vp, scale, title,
		Vector2(left_x + 300.0, -392), Vector2(560, 130), title_size,
		TryHardsUiKit.COL_INK, true)
	_title_label.name = "ResultsTitle"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var sub_text := "MATCH COMPLETE"
	if won:
		sub_text = "YOU TOP THE TABLE" if not _sorted_rows().is_empty() \
			and String((_sorted_rows()[0] as Dictionary).get("name", "")) == "YOU" \
			else "MATCH COMPLETE"
	var sub := TryHardsUiKit.centred_label(_root, vp, scale, sub_text,
		Vector2(left_x + 300.0, -306), Vector2(560, 44), 36,
		TryHardsUiKit.COL_OK if won else TryHardsUiKit.COL_MUTE, true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if _is_best:
		var chip := TryHardsUiKit.panel(_root, vp, scale, Vector2(left_x + 150.0, -248), Vector2(300, 56))
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		TryHardsUiKit.accent_bar(_root, scale, Vector2(left_x + 5.0, -248), Vector2(10, 56))
		var best := TryHardsUiKit.centred_label(_root, vp, scale, "★ NEW BEST",
			Vector2(left_x + 158.0, -248), Vector2(284, 48), 36,
			UiFlagship.CYAN_BRIGHT, true)
		best.name = "NewBestChip"
		best.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	# --- Progression: XP hero number, breakdown, medal chips ---
	var prog_lines: PackedStringArray = _progression.split("\n") if _progression != "" else PackedStringArray()
	var y := -160.0
	var detail_lines: Array[String] = []
	var medals: Array[String] = []
	for line in prog_lines:
		if line.begins_with("MEDALS:"):
			for m in line.trim_prefix("MEDALS:").split("•"):
				var name: String = m.strip_edges()
				if name != "":
					medals.append(name)
		elif line.contains("XP") and detail_lines.is_empty() and y == -160.0:
			# First line: "+640 XP  •  LV 4 OPERATOR  •  XP 320/900"
			var xp_part: String = line.split("•")[0].strip_edges()
			var rest: String = "  •  ".join(line.split("•").slice(1)).strip_edges()
			var xp := TryHardsUiKit.centred_label(_root, vp, scale, xp_part,
				Vector2(left_x + 300.0, y), Vector2(560, 84), 76,
				TryHardsUiKit.COL_OK, true)
			xp.name = "XpEarned"
			xp.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			y += 62.0
			if rest != "":
				detail_lines.append(rest)
		else:
			detail_lines.append(line)
	for line in detail_lines:
		var l := TryHardsUiKit.centred_label(_root, vp, scale, line,
			Vector2(left_x + 300.0, y), Vector2(560, 40), 31,
			Color(0.82, 0.86, 0.92))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		y += 44.0
	if not medals.is_empty():
		y += 14.0
		var head := TryHardsUiKit.section_header(_root, vp, scale, "MEDALS",
			Vector2(left_x + 8.0, y), 30)
		head.name = "MedalsHeader"
		y += 52.0
		var chip_x := left_x
		for m in medals:
			var w := 56.0 + m.length() * 17.0
			if chip_x + w > left_x + 580.0:
				chip_x = left_x
				y += 68.0
			var plate := TryHardsUiKit.panel(_root, vp, scale,
				Vector2(chip_x + w / 2.0, y), Vector2(w, 56))
			plate.name = "MedalChip_%s" % m.replace(" ", "_")
			plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
			TryHardsUiKit.accent_bar(_root, scale, Vector2(chip_x + 5.0, y), Vector2(10, 56))
			var ml := TryHardsUiKit.centred_label(_root, vp, scale, "★ " + m,
				Vector2(chip_x + w / 2.0 + 8.0, y), Vector2(w - 16.0, 46), 30,
				UiFlagship.CYAN_BRIGHT, true)
			ml.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip_x += w + 16.0
		y += 56.0
	# XP progress bar from the real "XP 320/900" in the report.
	for line in detail_lines:
		var xp_at := line.find("XP ")
		if xp_at >= 0 and line.contains("/"):
			var frac := line.substr(xp_at + 3).split(" ")[0].split("/")
			if frac.size() == 2 and int(frac[1]) > 0:
				var xpl := TryHardsUiKit.centred_label(_root, vp, scale, "XP PROGRESS",
					Vector2(left_x + 120.0, maxf(y + 16.0, 122.0)), Vector2(240, 30), 20,
					UiFlagship.MUTE, true)
				xpl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
				xpl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				TryHardsUiKit.progress_bar(_root, vp, scale,
					Vector2(left_x + 280.0, maxf(y + 44.0, 150.0)),
					Vector2(560, 12), float(int(frac[0])) / float(int(frac[1])),
					UiFlagship.CYAN)
			break
	# Stat tiles from the local row + parsed accuracy (real data).
	var local_row: Dictionary = {}
	for d in rows_all:
		if String(d.get("name", "")).to_upper() == "YOU":
			local_row = d
	if not local_row.is_empty():
		var th := TryHardsUiKit.section_header(_root, vp, scale, "YOUR MATCH",
			Vector2(left_x + 8.0, 196), 30)
		th.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var acc := "—"
		var acc_at := _local_stats.find("ACCURACY ")
		if acc_at >= 0:
			acc = _local_stats.substr(acc_at + 9).split(" ")[0]
		var tiles := [["KILLS", str(int(local_row.get("kills", 0)))],
			["DEATHS", str(int(local_row.get("deaths", 0)))],
			["K / D", _kd(int(local_row.get("kills", 0)), int(local_row.get("deaths", 0)))],
			["ACCURACY", acc]]
		for i in tiles.size():
			var tx := left_x + 72.0 + i * 148.0
			UiFlagship.glass(_root, scale, Vector2(tx, 268), Vector2(136, 104), i == 0, true)
			var tl := TryHardsUiKit.centred_label(_root, vp, scale, tiles[i][0],
				Vector2(tx, 240), Vector2(136, 30), 21, UiFlagship.MUTE, true)
			tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var tv := TryHardsUiKit.centred_label(_root, vp, scale, tiles[i][1],
				Vector2(tx, 282), Vector2(136, 52), 44, UiFlagship.CYAN_BRIGHT, true)
			tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats_label = TryHardsUiKit.centred_label(_root, vp, scale, _local_stats,
		Vector2(left_x + 300.0, 352.0), Vector2(560, 42), 30,
		Color(0.75, 0.79, 0.85), true)
	_stats_label.name = "LocalStats"
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	# --- Top fraggers podium (centre column) ---
	var podium_rows := _sorted_rows().slice(0, 3)
	if not podium_rows.is_empty():
		TryHardsUiKit.section_header(_root, vp, scale, "TOP FRAGGERS",
			Vector2(-308.0, -392), 36)
		for i in podium_rows.size():
			var d: Dictionary = podium_rows[i]
			var py := -292.0 + i * 116.0
			var plate := TryHardsUiKit.panel(_root, vp, scale, Vector2(-120, py), Vector2(420, 104))
			plate.name = "PodiumRow_%d" % i
			plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
			TryHardsUiKit.accent_bar(_root, scale, Vector2(-325.0, py), Vector2(10, 104),
				UiFlagship.CYAN if i == 0 else Color(0.45, 0.48, 0.52))
			var rank := TryHardsUiKit.centred_label(_root, vp, scale, "#%d" % (i + 1),
				Vector2(-262, py), Vector2(110, 64), 54,
				UiFlagship.CYAN_BRIGHT if i == 0 else TryHardsUiKit.COL_MUTE, true)
			rank.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var pname := TryHardsUiKit.centred_label(_root, vp, scale,
				String(d.get("name", "?")).to_upper(), Vector2(-60, py - 20.0),
				Vector2(300, 48), 42, TryHardsUiKit.COL_INK, true)
			pname.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			pname.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var psub := TryHardsUiKit.centred_label(_root, vp, scale,
				"%d KILLS · %s K/D" % [int(d.get("kills", 0)),
					_kd(int(d.get("kills", 0)), int(d.get("deaths", 0)))],
				Vector2(-60, py + 26.0), Vector2(300, 36), 27, TryHardsUiKit.COL_OK, true)
			psub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			psub.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# --- Scoreboard (right) ---
	var board_x0 := 180.0
	var board_w := half_w - 56.0 - board_x0
	var board_cx := board_x0 + board_w / 2.0
	TryHardsUiKit.section_header(_root, vp, scale, "SCOREBOARD",
		Vector2(board_x0 + 8.0, -392), 36)
	# Column header
	var cols := [["#", 44.0], ["NAME", 150.0], ["K", board_w - 330.0],
		["D", board_w - 215.0], ["K/D", board_w - 110.0]]
	for c in cols:
		var h := TryHardsUiKit.centred_label(_root, vp, scale, String(c[0]),
			Vector2(board_x0 + float(c[1]), -338), Vector2(120, 34), 26,
			TryHardsUiKit.COL_MUTE, true)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if c[0] == "NAME" else HORIZONTAL_ALIGNMENT_CENTER
	var rows := _sorted_rows()
	var shown := rows.slice(0, MAX_TABLE_ROWS)
	var lines: Array[String] = []
	for i in shown.size():
		var d: Dictionary = shown[i]
		var pname := String(d.get("name", "?")).to_upper()
		var kills := int(d.get("kills", 0))
		var deaths := int(d.get("deaths", 0))
		lines.append("%s %d %d %s" % [pname, kills, deaths, _kd(kills, deaths)])
		var ry := -292.0 + i * 64.0
		var is_local := pname == "YOU"
		var plate := TryHardsUiKit.panel(_root, vp, scale, Vector2(board_cx, ry), Vector2(board_w, 56))
		plate.name = "ScoreRow_%d" % i
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if is_local:
			var st := StyleBoxFlat.new()
			st.bg_color = Color(0.0, 0.20, 0.28, 0.96)
			st.set_corner_radius_all(5)
			st.set_border_width_all(2)
			st.border_color = UiFlagship.CYAN
			plate.add_theme_stylebox_override("panel", st)
			TryHardsUiKit.accent_bar(_root, scale, Vector2(board_x0 + 5.0, ry), Vector2(10, 56))
		var ink := UiFlagship.CYAN_BRIGHT if i == 0 else TryHardsUiKit.COL_INK
		var rank := TryHardsUiKit.centred_label(_root, vp, scale, str(i + 1),
			Vector2(board_x0 + 44.0, ry), Vector2(64, 44), 34, ink, true)
		rank.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_lbl := TryHardsUiKit.centred_label(_root, vp, scale, pname,
			Vector2(board_x0 + 300.0, ry), Vector2(420, 44), 36, ink, true)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for j in 3:
			var val: String = [str(kills), str(deaths), _kd(kills, deaths)][j]
			var vl := TryHardsUiKit.centred_label(_root, vp, scale, val,
				Vector2(board_x0 + [board_w - 330.0, board_w - 215.0, board_w - 110.0][j], ry),
				Vector2(120, 44), 36, TryHardsUiKit.COL_INK, true)
			vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if rows.size() > MAX_TABLE_ROWS:
		lines.append("+%d MORE" % (rows.size() - MAX_TABLE_ROWS))
		var more := TryHardsUiKit.centred_label(_root, vp, scale,
			"+%d MORE" % (rows.size() - MAX_TABLE_ROWS),
			Vector2(board_cx, -292.0 + shown.size() * 64.0), Vector2(400, 40), 30,
			TryHardsUiKit.COL_MUTE, true)
		more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table_text = "\n".join(lines)

	# --- Actions bottom-right ---
	var again := TryHardsUiKit.centred_button(_root, vp, scale, "PLAY AGAIN",
		Vector2(half_w - 56.0 - 260.0, 432), Vector2(520, 116), 56)
	again.name = "PlayAgainButton"
	again.pressed.connect(func() -> void: play_again_requested.emit())
	var home := TryHardsUiKit.centred_button(_root, vp, scale, "HOME",
		Vector2(half_w - 56.0 - 520.0 - 16.0 - 150.0, 432), Vector2(300, 116), 44, false)
	home.name = "HomeButton"
	home.pressed.connect(func() -> void: home_requested.emit())
	UiFlagship.restyle(_root)

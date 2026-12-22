## Scoreboard — in-match standings overlay (Wave 3, 2026-12-21;
## flagship skin 2026-12-22, refs first). Tap SCORE (top-right,
## under the timer) or call toggle(): a centred gunmetal-glass
## panel, ranked rows from MatchController.get_standings(), rank
## medallions for the top 3, local row outlined cyan with a YOU
## chip + streak, K / D / K-D columns, and a footer race bar
## (kills to the target / to the leader — real standings data
## only, no invented score). No yellow. Rows refresh live while
## open (main re-feeds on every score change); fade via
## advance_time for tests/render.
class_name Scoreboard
extends Control

const COL_CYAN := Color(0.0, 0.90, 1.0)
const COL_ORANGE := Color(1.0, 0.30, 0.0) # enemy/danger only now
const COL_CYAN_BRIGHT := Color(0.45, 0.96, 1.0)
const COL_EDGE := Color(0.14, 0.38, 0.48)
const COL_INK := Color(0.93, 0.93, 0.93)
const COL_MUTE := Color(0.62, 0.66, 0.70)
const COL_PLATE := Color(0.04, 0.05, 0.07, 0.92)
const ROW_H := 62.0
const MAX_ROWS := 10

var _scale := 1.0
var _rows: Array = [] # standings dicts {id,name,is_bot,kills,deaths}
var _local_id := "local"
var _mode_label := "FREE FOR ALL"
var _timer_text := ""
var _target_kills := 0
var _local_streak := 0
var _open := false
var _fade := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

func setup(scale: float) -> void:
	_scale = scale
	queue_redraw()

func set_rows(rows: Array, local_id: String = "local") -> void:
	_rows = rows.duplicate()
	_local_id = local_id
	queue_redraw()

func set_header(mode_label: String, timer_text: String, target_kills: int, local_streak: int) -> void:
	_mode_label = mode_label
	_timer_text = timer_text
	_target_kills = target_kills
	_local_streak = local_streak
	queue_redraw()

func toggle() -> bool:
	set_open(not _open)
	return _open

func set_open(open: bool) -> void:
	_open = open
	if open:
		visible = true
	queue_redraw()

func is_open() -> bool:
	return _open

func row_count() -> int:
	return mini(_rows.size(), MAX_ROWS)

## Rank (1-based) of the local player in the current rows, 0 if absent.
func local_rank() -> int:
	for i in _rows.size():
		if String(_rows[i].get("id", "")) == _local_id:
			return i + 1
	return 0

static func kd_text(kills: int, deaths: int) -> String:
	if deaths <= 0:
		return "%.2f" % float(kills)
	return "%.2f" % (float(kills) / float(deaths))

func advance_time(delta: float) -> void:
	var target := 1.0 if _open else 0.0
	_fade = move_toward(_fade, target, delta * 6.0)
	if not _open and _fade <= 0.0:
		visible = false
	queue_redraw()

func _process(delta: float) -> void:
	if visible:
		advance_time(delta)

func _font() -> Font:
	return TryHardsUiKit.DISPLAY_FONT

func _text(at: Vector2, s: String, px: int, col: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var w := _font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px * _scale)).x
	var x := at.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= w / 2.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= w
	draw_string(_font(), Vector2(x, at.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px * _scale), col)

func _draw() -> void:
	if _fade <= 0.0:
		return
	var a := _fade
	# Dim + cool the match behind the panel.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.008, 0.02, 0.035, 0.62 * a))
	var rows := row_count()
	var w := 1180.0 * _scale
	var h := (212.0 + rows * ROW_H + 66.0) * _scale
	var rect := Rect2(size / 2.0 - Vector2(w, h) / 2.0, Vector2(w, h))
	var cut := 26.0 * _scale
	var p := rect.position
	var e := rect.position + rect.size
	var pts := PackedVector2Array([
		Vector2(p.x + cut, p.y), Vector2(e.x, p.y), Vector2(e.x, e.y - cut),
		Vector2(e.x - cut, e.y), Vector2(p.x, e.y), Vector2(p.x, p.y + cut)])
	draw_colored_polygon(pts, Color(0.030, 0.055, 0.080, 0.94 * a))
	# Header band + diagonal sheen, clipped by eye to the plate.
	draw_rect(Rect2(p + Vector2(cut, 2) * _scale, Vector2(w - cut - 4 * _scale, 128 * _scale)),
		Color(0.055, 0.095, 0.130, 0.85 * a))
	for i in 3:
		var sx := e.x - (300.0 - i * 90.0) * _scale
		draw_line(Vector2(sx, p.y + 4 * _scale), Vector2(sx - 70 * _scale, p.y + 128 * _scale),
			Color(COL_CYAN, 0.06 * a), 14.0 * _scale)
	var loop := pts.duplicate()
	loop.append(pts[0])
	draw_polyline(loop, Color(COL_EDGE, a), maxf(1.5, 2.0 * _scale))
	# Cyan corner ticks (top-left / bottom-right).
	draw_line(p + Vector2(cut, 0), p + Vector2(cut + 90, 0) * _scale, Color(COL_CYAN, a), 4.0 * _scale)
	draw_line(Vector2(e.x - cut - 90 * _scale, e.y), Vector2(e.x - cut, e.y), Color(COL_CYAN, a), 4.0 * _scale)
	# Header: eyebrow, mode, timer chip, target.
	_text(p + Vector2(48, 44) * _scale, "SCOREBOARD" +
		("  •  FIRST TO %d" % _target_kills if _target_kills > 0 else ""),
		22, Color(COL_CYAN, a))
	_text(p + Vector2(48, 102) * _scale, _mode_label, 54, Color(COL_INK, a))
	if _timer_text != "":
		var chip := Rect2(Vector2(e.x - 252 * _scale, p.y + 30 * _scale),
			Vector2(204, 76) * _scale)
		draw_rect(chip, Color(0.02, 0.04, 0.06, 0.9 * a))
		draw_rect(chip, Color(COL_EDGE, a), false, 2.0 * _scale)
		_text(Vector2(chip.position.x + 22 * _scale, p.y + 58 * _scale),
			"TIME", 20, Color(COL_MUTE, a))
		_text(Vector2(e.x - 70 * _scale, p.y + 92 * _scale), _timer_text, 48,
			Color(COL_INK, a), HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(p + Vector2(48, 132) * _scale, Vector2(e.x - 48 * _scale, p.y + 132 * _scale),
		Color(COL_CYAN, 0.8 * a), 3.0 * _scale)
	# Column heads.
	var cols := {"rank": 64.0, "name": 150.0, "k": 780.0, "d": 900.0, "kd": 1020.0}
	var hy := p.y + 168.0 * _scale
	_text(Vector2(p.x + cols["rank"] * _scale, hy), "#", 22, Color(COL_MUTE, a),
		HORIZONTAL_ALIGNMENT_CENTER)
	_text(p + Vector2(cols["name"], 168) * _scale, "OPERATOR", 22, Color(COL_MUTE, a))
	for key in ["k", "d", "kd"]:
		_text(Vector2(p.x + (cols[key] + 56.0) * _scale, hy),
			{"k": "KILLS", "d": "DEATHS", "kd": "K/D"}[key], 22,
			Color(COL_MUTE, a), HORIZONTAL_ALIGNMENT_RIGHT)
	# Rows.
	var leader_kills := int(_rows[0].get("kills", 0)) if rows > 0 else 0
	for i in rows:
		var row: Dictionary = _rows[i]
		var ry := p.y + (216.0 + i * ROW_H) * _scale
		var row_rect := Rect2(p.x + 24 * _scale, ry - 44 * _scale,
			w - 48 * _scale, (ROW_H - 8) * _scale)
		var is_local := String(row.get("id", "")) == _local_id
		if i == 0:
			draw_rect(row_rect, Color(0.0, 0.45, 0.62, 0.20 * a))
			draw_rect(Rect2(row_rect.position, Vector2(6 * _scale, row_rect.size.y)),
				Color(COL_CYAN, a))
		elif i % 2 == 1:
			draw_rect(row_rect, Color(1, 1, 1, 0.030 * a))
		if is_local:
			draw_rect(row_rect, Color(COL_CYAN_BRIGHT, 0.95 * a), false, 2.0 * _scale)
		# Rank medallion for the podium, plain numeral below.
		var rank_c := Vector2(p.x + cols["rank"] * _scale, ry - 12 * _scale)
		if i < 3:
			draw_arc(rank_c, 21 * _scale, 0, TAU, 40,
				Color(COL_CYAN if i == 0 else COL_MUTE, a), 2.5 * _scale)
			draw_circle(rank_c, 19 * _scale,
				Color(0.0, 0.35, 0.48, 0.35 * a) if i == 0 else Color(1, 1, 1, 0.05 * a))
		_text(Vector2(rank_c.x, ry), str(i + 1), 30,
			Color(COL_CYAN_BRIGHT if i == 0 else COL_INK if i < 3 else COL_MUTE, a),
			HORIZONTAL_ALIGNMENT_CENTER)
		var name := String(row.get("name", "?"))
		var is_bot := bool(row.get("is_bot", false))
		_text(Vector2(p.x + cols["name"] * _scale, ry), name, 34, Color(COL_INK, a))
		var name_w := _font().get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT,
			-1, int(34 * _scale)).x
		var tag_x: float = p.x + cols["name"] * _scale + name_w + 18 * _scale
		if is_local:
			var chip_w := 64.0 * _scale
			draw_rect(Rect2(tag_x, ry - 30 * _scale, chip_w, 34 * _scale),
				Color(COL_CYAN, 0.16 * a))
			draw_rect(Rect2(tag_x, ry - 30 * _scale, chip_w, 34 * _scale),
				Color(COL_CYAN, a), false, 1.5 * _scale)
			_text(Vector2(tag_x + chip_w / 2.0, ry - 5 * _scale), "YOU", 22,
				Color(COL_CYAN_BRIGHT, a), HORIZONTAL_ALIGNMENT_CENTER)
			tag_x += chip_w + 16 * _scale
			if _local_streak >= 2:
				_text(Vector2(tag_x, ry), "STREAK x%d" % _local_streak, 24,
					Color(COL_ORANGE, a))
		elif is_bot:
			_text(Vector2(tag_x, ry), "[BOT]", 22, Color(COL_MUTE, a))
		var kills := int(row.get("kills", 0))
		var deaths := int(row.get("deaths", 0))
		# Kill-share bar under the name (real data: vs the leader).
		if leader_kills > 0:
			var bar_w := 340.0 * _scale
			draw_rect(Rect2(p.x + cols["name"] * _scale, ry + 8 * _scale, bar_w, 4 * _scale),
				Color(1, 1, 1, 0.10 * a))
			draw_rect(Rect2(p.x + cols["name"] * _scale, ry + 8 * _scale,
				bar_w * clampf(float(kills) / float(leader_kills), 0.0, 1.0), 4 * _scale),
				Color(COL_CYAN if is_local or i == 0 else COL_MUTE, 0.75 * a))
		_text(Vector2(p.x + (cols["k"] + 56.0) * _scale, ry), str(kills), 34,
			Color(COL_INK, a), HORIZONTAL_ALIGNMENT_RIGHT)
		_text(Vector2(p.x + (cols["d"] + 56.0) * _scale, ry), str(deaths), 34,
			Color(COL_MUTE, a), HORIZONTAL_ALIGNMENT_RIGHT)
		_text(Vector2(p.x + (cols["kd"] + 56.0) * _scale, ry),
			kd_text(kills, deaths), 34,
			Color(COL_CYAN_BRIGHT if kills >= deaths else COL_INK, a),
			HORIZONTAL_ALIGNMENT_RIGHT)
	# Footer race bar: local kills toward the target (or leader).
	var fy := e.y - 42.0 * _scale
	var local_kills := 0
	for row in _rows:
		if String(row.get("id", "")) == _local_id:
			local_kills = int(row.get("kills", 0))
	var goal := _target_kills if _target_kills > 0 else leader_kills
	var rank := local_rank()
	var foot := "TAP SCORE TO CLOSE"
	if rank > 0 and goal > 0:
		foot = "YOU ARE #%d  •  %d / %d KILLS" % [rank, local_kills, goal]
		if local_kills >= goal:
			foot = "YOU ARE #%d  •  TARGET REACHED" % rank
		elif rank == 1:
			foot = "YOU LEAD  •  %d MORE TO WIN" % (goal - local_kills)
		else:
			foot = "YOU ARE #%d  •  %d KILLS BEHIND THE LEADER" % [rank, leader_kills - local_kills]
	_text(p + Vector2(48, 0) + Vector2(0, fy - p.y), foot, 22, Color(COL_MUTE, a))
	if goal > 0:
		var bar_x := p.x + 560.0 * _scale
		var bar_w := w - 560.0 * _scale - 48.0 * _scale
		draw_rect(Rect2(bar_x, fy - 14 * _scale, bar_w, 8 * _scale),
			Color(1, 1, 1, 0.12 * a))
		draw_rect(Rect2(bar_x, fy - 14 * _scale,
			bar_w * clampf(float(local_kills) / float(goal), 0.0, 1.0), 8 * _scale),
			Color(COL_CYAN, a))

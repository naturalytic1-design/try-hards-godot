## Scoreboard — in-match standings overlay (Wave 3, 2026-12-21).
## Tap SCORE (top-right, under the timer) or call toggle(): a centred
## gunmetal panel, ranked rows from MatchController.get_standings(),
## local player row lit with an orange bar, K / D / K-D columns and
## the local streak. Custom-drawn like RewardHud — cut corners, tier
## colours, no yellow. Rows refresh live while open (main re-feeds on
## every score change); fade via advance_time for tests/render.
class_name Scoreboard
extends Control

const COL_CYAN := Color(0.0, 0.90, 1.0)
const COL_ORANGE := Color(1.0, 0.30, 0.0)
const COL_INK := Color(0.93, 0.93, 0.93)
const COL_MUTE := Color(0.62, 0.66, 0.70)
const COL_PLATE := Color(0.04, 0.05, 0.07, 0.92)
const ROW_H := 58.0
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
	# dim the match behind the panel
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.02, 0.03, 0.55 * a))
	var rows := row_count()
	var w := 980.0 * _scale
	var h := (200.0 + rows * ROW_H + 56.0) * _scale
	var rect := Rect2(size / 2.0 - Vector2(w, h) / 2.0, Vector2(w, h))
	var cut := 22.0 * _scale
	var p := rect.position
	var e := rect.position + rect.size
	var pts := PackedVector2Array([
		Vector2(p.x + cut, p.y), Vector2(e.x, p.y), Vector2(e.x, e.y - cut),
		Vector2(e.x - cut, e.y), Vector2(p.x, e.y), Vector2(p.x, p.y + cut)])
	draw_colored_polygon(pts, Color(COL_PLATE, COL_PLATE.a * a))
	var loop := pts.duplicate()
	loop.append(pts[0])
	draw_polyline(loop, Color(0.35, 0.40, 0.46, a), maxf(1.5, 2.0 * _scale))
	# header: mode, timer, target
	_text(p + Vector2(44, 66) * _scale, _mode_label, 46, Color(COL_INK, a))
	_text(p + Vector2(44, 104) * _scale,
		"SCOREBOARD" + ("  •  FIRST TO %d" % _target_kills if _target_kills > 0 else ""),
		22, Color(COL_CYAN, a))
	if _timer_text != "":
		_text(Vector2(e.x - 44 * _scale, p.y + 66 * _scale), _timer_text, 46,
			Color(COL_INK, a), HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(p + Vector2(44, 128) * _scale, Vector2(e.x - 44 * _scale, p.y + 128 * _scale),
		Color(COL_ORANGE, a), 3.0 * _scale)
	# column heads
	var cols := {"rank": 44.0, "name": 130.0, "k": 640.0, "d": 740.0, "kd": 840.0}
	var hy := p.y + 162.0 * _scale
	_text(p + Vector2(cols["rank"], 162) * _scale, "#", 22, Color(COL_MUTE, a))
	_text(p + Vector2(cols["name"], 162) * _scale, "OPERATOR", 22, Color(COL_MUTE, a))
	for key in ["k", "d", "kd"]:
		_text(Vector2(p.x + (cols[key] + 60.0) * _scale, hy),
			{"k": "KILLS", "d": "DEATHS", "kd": "K/D"}[key], 22,
			Color(COL_MUTE, a), HORIZONTAL_ALIGNMENT_RIGHT)
	# rows
	for i in rows:
		var row: Dictionary = _rows[i]
		var ry := p.y + (200.0 + i * ROW_H) * _scale
		var is_local := String(row.get("id", "")) == _local_id
		if is_local:
			draw_rect(Rect2(p.x + 18 * _scale, ry - 40 * _scale,
				w - 36 * _scale, (ROW_H - 8) * _scale),
				Color(1.0, 0.30, 0.0, 0.16 * a))
			draw_rect(Rect2(p.x + 18 * _scale, ry - 40 * _scale,
				6 * _scale, (ROW_H - 8) * _scale), Color(COL_ORANGE, a))
		elif i % 2 == 1:
			draw_rect(Rect2(p.x + 18 * _scale, ry - 40 * _scale,
				w - 36 * _scale, (ROW_H - 8) * _scale),
				Color(1, 1, 1, 0.035 * a))
		var ink := Color(COL_INK, a)
		_text(Vector2(p.x + cols["rank"] * _scale, ry), str(i + 1), 30,
			Color(COL_ORANGE if i == 0 else COL_MUTE, a))
		var name := String(row.get("name", "?"))
		if bool(row.get("is_bot", false)):
			name += "  [BOT]"
		_text(Vector2(p.x + cols["name"] * _scale, ry), name, 32, ink)
		if is_local and _local_streak >= 2:
			var name_w := _font().get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT,
				-1, int(32 * _scale)).x
			_text(Vector2(p.x + cols["name"] * _scale + name_w + 22 * _scale, ry),
				"STREAK x%d" % _local_streak, 24, Color(COL_CYAN, a))
		var kills := int(row.get("kills", 0))
		var deaths := int(row.get("deaths", 0))
		_text(Vector2(p.x + (cols["k"] + 60.0) * _scale, ry), str(kills), 32, ink,
			HORIZONTAL_ALIGNMENT_RIGHT)
		_text(Vector2(p.x + (cols["d"] + 60.0) * _scale, ry), str(deaths), 32,
			Color(COL_MUTE, a), HORIZONTAL_ALIGNMENT_RIGHT)
		_text(Vector2(p.x + (cols["kd"] + 60.0) * _scale, ry),
			kd_text(kills, deaths), 32, ink, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(size.x / 2.0, e.y - 22 * _scale), "TAP SCORE TO CLOSE", 20,
		Color(COL_MUTE, a), HORIZONTAL_ALIGNMENT_CENTER)

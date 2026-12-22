## RewardHud — medal banner, announcer line, score popups and the
## streak call-in pill (Wave 3, 2026-12-21). One custom-drawn Control
## over the HUD: gunmetal plates with cut corners, tier-coloured medal
## discs (cyan standard / orange rare / white-hot elite — never
## yellow), JetBrains Mono display type to match TryHardsUiKit.
##
## Layout (1920x1080 reference space, centre-relative):
##   announcer  y -368  kicker + big title + subtitle, accent rules
##   medal      y -205  disc + title/sub + points plate, queued
##   popups     x +215  "+100 ELIMINATION" rising right of crosshair
##   streak pill y +332 banked streak = tap to call in; else UAV
##                      countdown, else next-streak progress pips
## Timing via advance_time(delta) (deterministic for tests/render).
class_name RewardHud
extends Control

signal streak_pill_tapped

const COL_CYAN := Color(0.0, 0.90, 1.0)
const COL_ORANGE := Color(1.0, 0.30, 0.0)
const COL_ORANGE_LT := Color(1.0, 0.55, 0.25)
const COL_INK := Color(0.93, 0.93, 0.93)
const COL_MUTE := Color(0.62, 0.66, 0.70)
const COL_PLATE := Color(0.05, 0.06, 0.08, 0.88)
const COL_PLATE_EDGE := Color(0.35, 0.40, 0.46, 0.9)
const TIER_COLS := [COL_CYAN, COL_ORANGE, Color(1.0, 0.97, 0.92)]

const MEDAL_HOLD := 2.4
const ANNOUNCER_HOLD := 2.6
const POPUP_SECS := 1.4

var _scale := 1.0
var _time := 0.0
var _medal_queue: Array[Dictionary] = []
var _medal: Dictionary = {}
var _medal_age := 0.0
var _announcer: Dictionary = {}
var _announcer_age := 0.0
var _popups: Array[Dictionary] = [] # {text, age}
var _banked_kind := ""
var _uav_active := false
var _uav_advanced := false
var _uav_secs := 0.0
var _streak := 0
var _next_kind := ""
var _to_next := 0
var _pill_rect := Rect2()

var _pill_button: Control

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Only the pill catches touch (STOP); the rest of the overlay is
	# glass so aim/stick touches pass through untouched.
	_pill_button = Control.new()
	_pill_button.name = "StreakPillButton"
	_pill_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_pill_button.visible = false
	_pill_button.gui_input.connect(_on_pill_gui_input)
	add_child(_pill_button)

func _on_pill_gui_input(event: InputEvent) -> void:
	if _banked_kind == "":
		return
	if (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed) \
			or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed):
		_pill_button.accept_event()
		streak_pill_tapped.emit()

func _sync_pill_button() -> void:
	if _pill_button == null:
		return
	var centre := _ref(0, 312)
	_pill_button.position = centre - Vector2(430, 84) * _scale / 2.0
	_pill_button.size = Vector2(430, 84) * _scale
	_pill_button.visible = _banked_kind != ""

func setup(scale: float) -> void:
	_scale = scale
	queue_redraw()

# --- feed API (main/TouchUI forward RewardLayer signals here) -------
func show_medal(medal_id: String, title: String, subtitle: String, points: int, tier: int) -> void:
	_medal_queue.append({"id": medal_id, "title": title, "sub": subtitle,
		"points": points, "tier": tier})
	if _medal.is_empty():
		_next_medal()

func show_announcer(text: String, subtitle: String) -> void:
	_announcer = {"text": text, "sub": subtitle}
	_announcer_age = 0.0
	queue_redraw()

func show_popup(points: int, label: String) -> void:
	_popups.push_front({"text": "+%d  %s" % [points, label], "age": 0.0})
	while _popups.size() > 4:
		_popups.pop_back()

func set_banked(kind: String) -> void:
	_banked_kind = kind
	_sync_pill_button()
	queue_redraw()

func set_uav(active: bool, advanced: bool, secs_left: float) -> void:
	_uav_active = active
	_uav_advanced = advanced
	_uav_secs = secs_left
	queue_redraw()

func set_streak(streak: int, next_kind: String, to_next: int) -> void:
	_streak = streak
	_next_kind = next_kind
	_to_next = to_next
	queue_redraw()

func clear_all() -> void:
	_medal_queue.clear()
	_medal = {}
	_announcer = {}
	_popups.clear()
	_banked_kind = ""
	_uav_active = false
	_streak = 0
	queue_redraw()

# test/render introspection
func current_medal_title() -> String:
	return String(_medal.get("title", ""))
func queued_medals() -> int:
	return _medal_queue.size()
func announcer_text() -> String:
	return String(_announcer.get("text", ""))
func pill_visible() -> bool:
	return _banked_kind != "" or _uav_active or _streak > 0
func pill_rect() -> Rect2:
	return _pill_rect

func _next_medal() -> void:
	if _medal_queue.is_empty():
		_medal = {}
		return
	_medal = _medal_queue.pop_front()
	_medal_age = 0.0

func advance_time(delta: float) -> void:
	_time += delta
	if not _medal.is_empty():
		_medal_age += delta
		if _medal_age >= MEDAL_HOLD:
			_next_medal()
	if not _announcer.is_empty():
		_announcer_age += delta
		if _announcer_age >= ANNOUNCER_HOLD:
			_announcer = {}
	for i in range(_popups.size() - 1, -1, -1):
		_popups[i]["age"] = float(_popups[i]["age"]) + delta
		if float(_popups[i]["age"]) >= POPUP_SECS:
			_popups.remove_at(i)
	if _uav_active:
		_uav_secs = maxf(0.0, _uav_secs - delta)
	_sync_pill_button()
	queue_redraw()

func _process(delta: float) -> void:
	advance_time(delta)


func _ref(x: float, y: float) -> Vector2:
	return Vector2(size.x / 2.0 + x * _scale, size.y / 2.0 + y * _scale)

func _font() -> Font:
	return TryHardsUiKit.DISPLAY_FONT

func _font_bold() -> Font:
	return TryHardsUiKit.DISPLAY_FONT_BOLD

func _text(at: Vector2, s: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER, bold := false) -> void:
	# draw_string alignment needs a width; offset manually instead.
	var f := _font_bold() if bold else _font()
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px * _scale)).x
	var x := at.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= w / 2.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= w
	draw_string(f, Vector2(x + 2.0 * _scale, at.y + 2.0 * _scale), s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px * _scale), Color(0, 0, 0, 0.85 * col.a))
	draw_string(f, Vector2(x, at.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px * _scale), col)

func _text_w(s: String, px: int) -> float:
	return _font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px * _scale)).x

## Cut-corner plate (the BO6 angular language, no rounded bubbles).
func _plate(rect: Rect2, fill: Color, edge: Color, cut: float) -> void:
	var c := cut * _scale
	var p := rect.position
	var e := rect.position + rect.size
	var pts := PackedVector2Array([
		p + Vector2(c, 0), e - Vector2(0, rect.size.y), e - Vector2(0, c),
		e - Vector2(c, 0), p + Vector2(0, rect.size.y), p + Vector2(0, c)])
	# fix winding: build explicitly clockwise from top-left cut
	pts = PackedVector2Array([
		Vector2(p.x + c, p.y), Vector2(e.x, p.y), Vector2(e.x, e.y - c),
		Vector2(e.x - c, e.y), Vector2(p.x, e.y), Vector2(p.x, p.y + c)])
	pass # Patrick 2026-12-22: kill/medal notifications no bg plate (CODM plain text)

func _draw() -> void:
	_pill_rect = Rect2()
	_draw_announcer()
	_draw_medal()
	_draw_popups()
	_draw_pill()

func _fade(age: float, hold: float) -> float:
	# pop-in 0.18 s (overshoot handled by scale), fade last 0.35 s
	if age < 0.18:
		return age / 0.18
	if age > hold - 0.35:
		return clampf((hold - age) / 0.35, 0.0, 1.0)
	return 1.0

func _draw_announcer() -> void:
	if _announcer.is_empty():
		return
	var a := _fade(_announcer_age, ANNOUNCER_HOLD)
	var rise := (1.0 - clampf(_announcer_age / 0.22, 0.0, 1.0)) * -14.0
	var centre := _ref(-56, -316 + rise) # stack sits left of the lean buttons
	# Dark wash plate so the callout covers the objective line cleanly.
	var tw := maxf(_text_w(String(_announcer["text"]), 58), 420.0 * _scale)
	_plate(Rect2(centre - Vector2(tw / 2.0 + 44.0 * _scale, 58.0 * _scale),
		Vector2(tw + 88.0 * _scale, 124.0 * _scale)),
		Color(COL_PLATE, 0.90 * a), Color(COL_CYAN, 0.35 * a), 16.0)
	_text(centre + Vector2(0, -34 * _scale), "—  A N N O U N C E R  —", 20,
		Color(COL_CYAN, a * 0.9))
	_text(centre + Vector2(0, 22 * _scale), String(_announcer["text"]), 58,
		Color(COL_INK, a), HORIZONTAL_ALIGNMENT_CENTER, true)
	var sub := String(_announcer.get("sub", ""))
	if sub != "":
		_text(centre + Vector2(0, 58 * _scale), sub.to_upper(), 24,
			Color(COL_MUTE, a))
	var w := maxf(_text_w(String(_announcer["text"]), 58), 320.0 * _scale) / 2.0 + 46.0 * _scale
	for sgn in [-1.0, 1.0]:
		var y := centre.y - 42.0 * _scale
		draw_line(Vector2(centre.x + sgn * (w - 90.0 * _scale), y),
			Vector2(centre.x + sgn * w, y), Color(COL_ORANGE, a), 3.0 * _scale)

func _draw_medal() -> void:
	if _medal.is_empty():
		return
	var a := _fade(_medal_age, MEDAL_HOLD)
	# scale pop with overshoot
	var t := clampf(_medal_age / 0.28, 0.0, 1.0)
	var pop := 1.0 + 0.14 * sin(t * PI) * (1.0 - t)
	var tier := int(_medal["tier"])
	var col: Color = TIER_COLS[clampi(tier, 0, 2)]
	var w := 560.0 * _scale * pop
	var h := 118.0 * _scale * pop
	var centre := _ref(-56, -196)
	var rect := Rect2(centre - Vector2(w, h) / 2.0, Vector2(w, h))
	_plate(rect, Color(COL_PLATE, COL_PLATE.a * a), Color(col, a * 0.95), 18.0)
	# tier stripe on the left edge
	draw_rect(Rect2(rect.position + Vector2(0, 14 * _scale),
		Vector2(6 * _scale, h - 28 * _scale)), Color(col, a))
	var disc_c := rect.position + Vector2(58 * _scale * pop, h / 2.0)
	_draw_medal_disc(disc_c, 50.0 * _scale * pop, String(_medal["id"]), col, a)
	var tx := rect.position.x + 136.0 * _scale * pop
	_text(Vector2(tx, centre.y - 6 * _scale), String(_medal["title"]), 46,
		Color(COL_INK, a), HORIZONTAL_ALIGNMENT_LEFT, true)
	# Segmented tier bar under the subtitle (reference-board read).
	for i in 10:
		var seg_col := col if i < 3 + tier * 3 else Color(1, 1, 1, 0.16)
		draw_rect(Rect2(tx + i * 26.0 * _scale, centre.y + 42.0 * _scale,
			20.0 * _scale, 5.0 * _scale), Color(seg_col, a))
	_text(Vector2(tx, centre.y + 34 * _scale), String(_medal["sub"]).to_upper(), 22,
		Color(COL_MUTE, a), HORIZONTAL_ALIGNMENT_LEFT)
	var pts := "+%d" % int(_medal["points"])
	_text(Vector2(rect.position.x + w - 26 * _scale, centre.y + 14 * _scale), pts, 40,
		Color(col, a), HORIZONTAL_ALIGNMENT_RIGHT)

## Medal disc: gunmetal coin, tier ring with tick marks, vector glyph.
func _draw_medal_disc(centre: Vector2, r: float, medal_id: String, col: Color, a: float) -> void:
	draw_circle(centre, r, Color(0, 0, 0, 0.25 * a))
	draw_arc(centre, r, 0, TAU, 48, Color(col, a), maxf(2.0, r * 0.09))
	draw_arc(centre, r * 0.78, 0, TAU, 48, Color(col, a * 0.45), maxf(1.0, r * 0.04))
	for i in 12:
		var ang := TAU * float(i) / 12.0
		var d := Vector2(cos(ang), sin(ang))
		draw_line(centre + d * r * 0.86, centre + d * r * 0.97,
			Color(col, a * 0.8), maxf(1.0, r * 0.05))
	var g := Color(COL_INK, a)
	var lw := maxf(2.0, r * 0.11)
	match medal_id:
		"headshot", "long_shot":
			draw_arc(centre, r * 0.38, 0, TAU, 32, g, lw)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(centre + d * r * 0.48, centre + d * r * 0.66, g, lw)
			draw_circle(centre, r * 0.09, Color(col, a))
		"double_kill", "triple_kill", "quad_kill", "fury_kill":
			var n: int = {"double_kill": 2, "triple_kill": 3, "quad_kill": 4, "fury_kill": 5}[medal_id]
			for i in n:
				var y := centre.y + (float(i) - float(n - 1) / 2.0) * r * 0.30
				draw_polyline(PackedVector2Array([
					Vector2(centre.x - r * 0.42, y + r * 0.14),
					Vector2(centre.x, y - r * 0.14),
					Vector2(centre.x + r * 0.42, y + r * 0.14)]), g, lw)
		"first_blood":
			var pts := PackedVector2Array()
			for i in 17:
				var ang := PI * float(i) / 16.0
				pts.append(centre + Vector2(cos(ang) * r * 0.34,
					sin(ang) * r * 0.34 + r * 0.16))
			pts.append(centre + Vector2(0, -r * 0.58))
			draw_colored_polygon(pts, Color(COL_ORANGE, a))
		"revenge":
			draw_arc(centre, r * 0.42, -0.4, PI * 1.35, 32, g, lw)
			var tip := centre + Vector2(cos(-0.4), sin(-0.4)) * r * 0.42
			draw_colored_polygon(PackedVector2Array([tip + Vector2(r * 0.30, -r * 0.05),
				tip + Vector2(-r * 0.05, -r * 0.32), tip + Vector2(-r * 0.02, r * 0.22)]), g)
		"comeback":
			draw_polyline(PackedVector2Array([
				centre + Vector2(-r * 0.45, r * 0.05), centre + Vector2(0, -r * 0.45),
				centre + Vector2(r * 0.45, r * 0.05)]), g, lw * 1.3)
			draw_line(centre + Vector2(-r * 0.45, r * 0.42),
				centre + Vector2(r * 0.45, r * 0.42), Color(col, a), lw)
		"point_blank":
			for rr in [0.55, 0.36, 0.17]:
				draw_arc(centre, r * rr, 0, TAU, 32, g, lw * 0.8)
			draw_circle(centre, r * 0.08, Color(col, a))
		"buzzkill":
			draw_colored_polygon(PackedVector2Array([
				centre + Vector2(r * 0.16, -r * 0.60), centre + Vector2(-r * 0.30, r * 0.10),
				centre + Vector2(-r * 0.02, r * 0.10), centre + Vector2(-r * 0.16, r * 0.60),
				centre + Vector2(r * 0.32, -r * 0.12), centre + Vector2(r * 0.02, -r * 0.12)]),
				Color(col, a))
		_: # streak medals: star, points grow with tier
			var spikes := 5
			var pts := PackedVector2Array()
			for i in spikes * 2:
				var ang := -PI / 2.0 + PI * float(i) / float(spikes)
				var rr := r * 0.58 if i % 2 == 0 else r * 0.26
				pts.append(centre + Vector2(cos(ang), sin(ang)) * rr)
			draw_colored_polygon(pts, g)

func _draw_popups() -> void:
	for i in _popups.size():
		var age := float(_popups[i]["age"])
		var a := clampf(1.6 - age / POPUP_SECS, 0.0, 1.0)
		var at := _ref(-332, -62 + i * 44 - age * 26.0) # left of crosshair: right side is the button cluster
		var pw := _text_w(String(_popups[i]["text"]), 32) + 34.0 * _scale
		_plate(Rect2(at - Vector2(14.0 * _scale, 30.0 * _scale),
			Vector2(pw, 42.0 * _scale)),
			Color(COL_PLATE, 0.78 * a), Color(COL_CYAN, 0.55 * a), 10.0)
		_text(at, String(_popups[i]["text"]), 32, Color(COL_CYAN, a),
			HORIZONTAL_ALIGNMENT_LEFT, true)

func _draw_pill() -> void:
	if not pill_visible():
		return
	var centre := _ref(0, 312)
	var w := 430.0 * _scale
	var h := 84.0 * _scale
	var rect := Rect2(centre - Vector2(w, h) / 2.0, Vector2(w, h))
	_pill_rect = rect
	if _banked_kind != "":
		var pulse := 0.75 + 0.25 * sin(_time * 5.0)
		_plate(rect, COL_PLATE, Color(COL_ORANGE, pulse), 16.0)
		_draw_radar_glyph(rect.position + Vector2(52 * _scale, h / 2.0), 26.0 * _scale, COL_ORANGE)
		_text(rect.position + Vector2(96 * _scale, h / 2.0 - 4 * _scale),
			_banked_kind.replace("_", " ") + " READY", 34, COL_INK, HORIZONTAL_ALIGNMENT_LEFT)
		_text(rect.position + Vector2(96 * _scale, h / 2.0 + 30 * _scale),
			"TAP TO CALL IN", 20, COL_ORANGE_LT, HORIZONTAL_ALIGNMENT_LEFT)
	elif _uav_active:
		_plate(rect, COL_PLATE, Color(COL_CYAN, 0.9), 16.0)
		_draw_radar_glyph(rect.position + Vector2(52 * _scale, h / 2.0), 26.0 * _scale, COL_CYAN)
		var label := ("ADVANCED UAV" if _uav_advanced else "UAV") + "  %d:%02d" % [
			int(_uav_secs) / 60, int(_uav_secs) % 60]
		_text(rect.position + Vector2(96 * _scale, h / 2.0 - 4 * _scale), label, 34,
			COL_INK, HORIZONTAL_ALIGNMENT_LEFT)
		# countdown bar
		var frac := clampf(_uav_secs / RewardLayer.UAV_SECS, 0.0, 1.0)
		var bar := Rect2(rect.position + Vector2(96 * _scale, h - 18 * _scale),
			Vector2((w - 122 * _scale) * frac, 5 * _scale))
		draw_rect(bar, COL_CYAN)
	else:
		# next-streak progress: pips toward the next streak reward
		var target := RewardLayer.UAV_KILLS if _next_kind == "UAV" else RewardLayer.ADV_UAV_KILLS
		var base := 0 if _next_kind == "UAV" else RewardLayer.UAV_KILLS
		_plate(rect, Color(COL_PLATE, 0.72), Color(COL_PLATE_EDGE, 0.7), 16.0)
		_draw_radar_glyph(rect.position + Vector2(52 * _scale, h / 2.0), 26.0 * _scale, COL_MUTE)
		_text(rect.position + Vector2(96 * _scale, h / 2.0 - 4 * _scale),
			"%s IN %d" % [_next_kind.replace("_", " "), _to_next], 30, COL_INK,
			HORIZONTAL_ALIGNMENT_LEFT)
		for i in range(base, target):
			var at := rect.position + Vector2((100 + (i - base) * 34) * _scale, h - 20 * _scale)
			var filled := i < _streak
			draw_rect(Rect2(at, Vector2(24 * _scale, 7 * _scale)),
				COL_ORANGE if filled else Color(0.3, 0.33, 0.37))

func _draw_radar_glyph(centre: Vector2, r: float, col: Color) -> void:
	draw_arc(centre, r, 0, TAU, 32, col, maxf(1.5, r * 0.09))
	draw_arc(centre, r * 0.62, 0, TAU, 32, Color(col, 0.55), maxf(1.0, r * 0.06))
	var sweep := _time * TAU / 2.4
	draw_line(centre, centre + Vector2(cos(sweep), sin(sweep)) * r, col, maxf(1.5, r * 0.09))
	draw_circle(centre, r * 0.12, col)

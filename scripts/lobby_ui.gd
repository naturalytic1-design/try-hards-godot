## LobbyUI — the pre-match LAN lobby (flagship UI 2026-12-22).
## After HOST or JOIN, before the match starts: eight operator
## slots (NetManager.MAX_PLAYERS) as cards — avatar, name, HOST
## crown / READY tag, empty slots dimmed — plus a squad plate with
## the player count, START MATCH (host only) and LEAVE. The screen
## renders only — the player list belongs to Net / Play.
##
## Data contract (Net stream): MenuController passes the player list to
## show_lobby(players, is_host) and set_players(players). Each player
## is a Dictionary: {"name": String, "is_host": bool}.
## Signals: start_requested — the host starts the match;
## leave_requested — leave the lobby, back to the home screen.
class_name LobbyUI
extends CanvasLayer

signal start_requested
signal leave_requested

const MAX_SLOTS := 8 # NetManager.MAX_PLAYERS (host + 7 clients)
const COL_BG := Color(0.03, 0.045, 0.07, 1.0)

var _root: Control
var _players: Array = []
var _is_host := false
var _title := "LOBBY"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 22
	visible = false
	_build()
	get_viewport().size_changed.connect(_on_viewport_size_changed)

func _on_viewport_size_changed() -> void:
	if visible:
		_build()

func show_lobby(players: Array, is_host: bool, title: String = "LOBBY") -> void:
	_players = players.duplicate()
	_is_host = is_host
	_title = title
	visible = true
	_build()

func hide_lobby() -> void:
	visible = false

func set_players(players: Array) -> void:
	_players = players.duplicate()
	if visible:
		_build()

func player_count() -> int:
	return _players.size()

func player_names() -> Array[String]:
	var out: Array[String] = []
	for p in _players:
		out.append(String((p as Dictionary).get("name", "?")))
	return out

func _icon(parent: Control, scale: float, path: String, ref_pos: Vector2,
		ref_size: Vector2, modulate := Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.modulate = modulate
	t.set_anchors_preset(Control.PRESET_CENTER)
	t.position = (ref_pos - ref_size / 2.0) * scale
	t.size = ref_size * scale
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t

func _build() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
	var vp := get_viewport()
	var scale := TryHardsUiKit.scale_factor(vp)
	var half_w := TryHardsUiKit.half_width(vp, scale)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	for i in 3:
		var slash := ColorRect.new()
		slash.color = Color(1.0, 0.30, 0.0, 0.05)
		slash.set_anchors_preset(Control.PRESET_CENTER)
		slash.position = Vector2(half_w - 420.0 + i * 150.0, -540.0) * scale
		slash.size = Vector2(46, 1080) * scale
		slash.rotation = 0.32
		slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(slash)
	var top_bar := TryHardsUiKit.panel(_root, vp, scale, Vector2(0, -488),
		Vector2(half_w * 2.0 + 40.0, 104))
	top_bar.name = "LobbyTopBar"
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left_x := -half_w + 40.0
	TryHardsUiKit.accent_bar(_root, scale, Vector2(left_x + 320.0, -434), Vector2(640, 5))
	var slash_lbl := TryHardsUiKit.centred_label(_root, vp, scale, "//",
		Vector2(left_x + 44.0, -488), Vector2(80, 64), 56, TryHardsUiKit.COL_ACCENT, true)
	slash_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := TryHardsUiKit.centred_label(_root, vp, scale, _title,
		Vector2(left_x + 300.0, -488), Vector2(440, 68), 62, TryHardsUiKit.COL_INK, true)
	title.name = "LobbyTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon(_root, scale, "res://assets/ui/icons/squad.svg",
		Vector2(half_w - 336.0, -488), Vector2(64, 64))
	var count := TryHardsUiKit.centred_label(_root, vp, scale,
		"%d / %d OPERATORS" % [_players.size(), MAX_SLOTS],
		Vector2(half_w - 140.0, -488), Vector2(240, 48), 38, TryHardsUiKit.COL_OK, true)
	count.name = "LobbyCount"
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grid_x0 := left_x
	var card_w := (half_w * 2.0 - 640.0) / 2.0
	for i in MAX_SLOTS:
		var cx := grid_x0 + card_w / 2.0 + (i % 2) * (card_w + 20.0)
		var cy := -290.0 + (i / 2) * 205.0
		var filled := i < _players.size()
		var plate := TryHardsUiKit.panel(_root, vp, scale, Vector2(cx, cy),
			Vector2(card_w, 180))
		plate.name = "LobbySlot%d" % i
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if filled:
			var d: Dictionary = _players[i]
			var host := bool(d.get("is_host", false))
			TryHardsUiKit.accent_bar(_root, scale,
				Vector2(cx - card_w / 2.0 + 5.0, cy), Vector2(10, 180),
				TryHardsUiKit.COL_ACCENT if host else TryHardsUiKit.COL_OK)
			_icon(_root, scale, "res://assets/ui/icons/avatar.svg",
				Vector2(cx - card_w / 2.0 + 82.0, cy), Vector2(100, 100))
			var name_lbl := TryHardsUiKit.centred_label(_root, vp, scale,
				String(d.get("name", "?")),
				Vector2(cx + 30.0, cy - 26.0), Vector2(card_w - 190.0, 56), 52,
				TryHardsUiKit.COL_INK, true)
			name_lbl.name = "LobbyPlayer%d" % i
			name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if host:
				_icon(_root, scale, "res://assets/ui/icons/crown.svg",
					Vector2(cx - card_w / 2.0 + 152.0, cy + 34.0), Vector2(44, 44))
			var tag := TryHardsUiKit.centred_label(_root, vp, scale,
				"HOST" if host else "READY",
				Vector2(cx + 56.0, cy + 34.0), Vector2(card_w - 240.0, 38), 30,
				TryHardsUiKit.COL_ACCENT if host else TryHardsUiKit.COL_OK, true)
			tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			_icon(_root, scale, "res://assets/ui/icons/avatar.svg",
				Vector2(cx - card_w / 2.0 + 82.0, cy), Vector2(100, 100),
				Color(1, 1, 1, 0.16))
			var empty := TryHardsUiKit.centred_label(_root, vp, scale,
				"WAITING FOR OPERATOR…",
				Vector2(cx + 30.0, cy), Vector2(card_w - 190.0, 44), 32,
				Color(0.42, 0.46, 0.52), true)
			empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rx := half_w - 270.0
	var plate := TryHardsUiKit.panel(_root, vp, scale, Vector2(rx, 0),
		Vector2(460, 820))
	plate.name = "LobbyActionPlate"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TryHardsUiKit.accent_bar(_root, scale, Vector2(rx - 225.0, 0), Vector2(10, 820))
	_icon(_root, scale, "res://assets/ui/icons/wifi.svg",
		Vector2(rx, -330), Vector2(120, 120))
	var status := TryHardsUiKit.centred_label(_root, vp, scale,
		"YOU ARE THE HOST" if _is_host else "WAITING FOR THE HOST TO START…",
		Vector2(rx, -222), Vector2(420, 76), 36,
		TryHardsUiKit.COL_INK if _is_host else TryHardsUiKit.COL_MUTE, true)
	status.name = "LobbyStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hint := TryHardsUiKit.centred_label(_root, vp, scale,
		"Same WiFi · up to %d operators" % MAX_SLOTS,
		Vector2(rx, -158), Vector2(420, 36), 26, Color(0.66, 0.70, 0.76))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _is_host:
		var ip_label := TryHardsUiKit.centred_label(_root, vp, scale,
			"HOST IP  %s" % _local_ip(),
			Vector2(rx, -104), Vector2(440, 44), 34,
			TryHardsUiKit.COL_ACCENT_LIGHT, true)
		ip_label.name = "HostIpLabel"
		ip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _is_host:
		var start := TryHardsUiKit.centred_button(_root, vp, scale,
			"START MATCH", Vector2(rx, 90), Vector2(400, 140), 52)
		start.name = "StartButton"
		start.add_theme_stylebox_override("normal", TryHardsUiKit.card_style(
			Color(1.0, 0.30, 0.0, 0.96), TryHardsUiKit.COL_ACCENT_LIGHT))
		start.alignment = HORIZONTAL_ALIGNMENT_LEFT
		start.pressed.connect(func() -> void: start_requested.emit())
		_icon(_root, scale, "res://assets/ui/icons/chevrons.svg",
			Vector2(rx + 156.0, 90), Vector2(56, 56))
	var leave := TryHardsUiKit.centred_button(_root, vp, scale,
		"LEAVE", Vector2(rx, 280), Vector2(320, 100), 40, false)
	leave.name = "LeaveButton"
	leave.pressed.connect(func() -> void: leave_requested.emit())

func _local_ip() -> String:
	for addr in IP.get_local_addresses():
		var a := str(addr)
		if a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172."):
			return a
	return "check WiFi"

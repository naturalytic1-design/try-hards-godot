## LobbyUI — the pre-match lobby (UI stream).
## After HOST or JOIN, before the match starts: the players in the
## match, a START MATCH button (host only), and a LEAVE button.
## The screen renders only — the player list belongs to Net / Play.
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

func _build() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
	var vp := get_viewport()
	var scale := TryHardsUiKit.scale_factor(vp)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	TryHardsUiKit.full_rect_dim(_root, 0.9)
	TryHardsUiKit.centred_label(_root, vp, scale, _title, Vector2(0, -320), Vector2(800, 80), 64)
	var header := "PLAYERS  •  %d" % _players.size()
	TryHardsUiKit.centred_label(_root, vp, scale, header, Vector2(0, -220), Vector2(800, 50), 32, TryHardsUiKit.COL_MUTE)
	var y := -150.0
	for p in _players:
		var d: Dictionary = p
		var line := String(d.get("name", "?"))
		if bool(d.get("is_host", false)):
			line += "  •  HOST"
		TryHardsUiKit.centred_label(_root, vp, scale, line, Vector2(0, y), Vector2(760, 50), 36)
		y += 64.0
	if _players.is_empty():
		TryHardsUiKit.centred_label(_root, vp, scale, "WAITING FOR PLAYERS…", Vector2(0, -150), Vector2(800, 50), 32, TryHardsUiKit.COL_MUTE)
	if _is_host:
		var start := TryHardsUiKit.centred_button(_root, vp, scale, "START MATCH", Vector2(0, 200), Vector2(480, 110), 56)
		start.pressed.connect(func() -> void: start_requested.emit())
		var leave := TryHardsUiKit.centred_button(_root, vp, scale, "LEAVE", Vector2(0, 340), Vector2(300, 90), 36, false)
		leave.pressed.connect(func() -> void: leave_requested.emit())
	else:
		TryHardsUiKit.centred_label(_root, vp, scale, "WAITING FOR THE HOST TO START…", Vector2(0, 200), Vector2(800, 50), 32, TryHardsUiKit.COL_MUTE)
		var leave := TryHardsUiKit.centred_button(_root, vp, scale, "LEAVE", Vector2(0, 340), Vector2(300, 90), 36, false)
		leave.pressed.connect(func() -> void: leave_requested.emit())

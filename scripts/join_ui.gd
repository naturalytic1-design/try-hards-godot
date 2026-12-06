## JoinUI — the JOIN MATCH screen (UI stream).
## Shows the LAN hosts the Net stream discovered: one row per host,
## "HOST NAME  •  3/8 PLAYERS", tap a row to join. Three states:
## SEARCHING ("SEARCHING FOR MATCHES…"), LIST, EMPTY ("NO MATCHES FOUND"
## + REFRESH). The screen renders only — discovery belongs to Net.
##
## Data contract (Net stream): MenuController passes Net's host list to
## set_hosts(hosts). Each host is a Dictionary:
##   {"id": String, "name": String, "player_count": int, "max_players": int}
## Signals: host_selected(host) — MenuController joins it through Net;
## back_requested — back to the home screen; refresh_requested — Net
## re-runs discovery. Until Net lands, MenuController drives the states
## itself (SEARCHING, then EMPTY after a few seconds with no hosts).
class_name JoinUI
extends CanvasLayer

signal host_selected(host: Dictionary)
signal back_requested
signal refresh_requested
signal join_ip_requested(address: String)

var _root: Control
var _hosts: Array = []
var _searching := true
var _ip_field: LineEdit
var _ip_text := "" # typed IP survives _build() rebuilds (viewport resize)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 22
	visible = false
	_build()
	get_viewport().size_changed.connect(_on_viewport_size_changed)

func _on_viewport_size_changed() -> void:
	if visible:
		_build()

func show_join() -> void:
	_searching = true
	_hosts = []
	visible = true
	_build()

func hide_join() -> void:
	visible = false

func set_hosts(hosts: Array) -> void:
	_searching = false
	_hosts = hosts.duplicate()
	if visible:
		_build()

func is_searching() -> bool:
	return _searching

func host_count() -> int:
	return _hosts.size()

func _build() -> void:
	# The IP field must survive rebuilds with its focus: when the
	# virtual keyboard appears the viewport resizes, _on_viewport_size_
	# changed rebuilds this screen, and a rebuilt LineEdit loses focus
	# (the keyboard then dismisses and the player can never type an
	# IP). Capture focus first, restore it on the new field.
	var ip_had_focus := _ip_field != null and _ip_field.has_focus()
	if _root != null:
		_root.queue_free()
		_root = null
	var vp := get_viewport()
	var scale := TryHardsUiKit.scale_factor(vp)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	TryHardsUiKit.full_rect_dim(_root, 0.9)
	TryHardsUiKit.centred_label(_root, vp, scale, "JOIN MATCH", Vector2(0, -320), Vector2(800, 80), 64)
	if _searching:
		TryHardsUiKit.centred_label(_root, vp, scale, "SEARCHING FOR MATCHES…", Vector2(0, -160), Vector2(800, 60), 36, TryHardsUiKit.COL_MUTE)
	elif _hosts.is_empty():
		TryHardsUiKit.centred_label(_root, vp, scale, "NO MATCHES FOUND", Vector2(0, -160), Vector2(800, 60), 36, TryHardsUiKit.COL_MUTE)
		TryHardsUiKit.centred_label(_root, vp, scale, "MAKE SURE YOU ARE ON THE SAME WI-FI", Vector2(0, -100), Vector2(800, 40), 24, TryHardsUiKit.COL_MUTE)
		var refresh := TryHardsUiKit.centred_button(_root, vp, scale, "REFRESH", Vector2(190, 340), Vector2(300, 90), 36, false)
		refresh.pressed.connect(func() -> void: refresh_requested.emit())
	else:
		var y := -180.0
		for host in _hosts:
			var h: Dictionary = host
			var row_text := "%s  •  %d/%d" % [
				String(h.get("name", "MATCH")),
				int(h.get("player_count", 1)),
				int(h.get("max_players", 8))]
			var row := TryHardsUiKit.centred_button(_root, vp, scale, row_text, Vector2(0, y), Vector2(760, 90), 32, false)
			var captured: Dictionary = h.duplicate()
			row.pressed.connect(func() -> void: host_selected.emit(captured))
			y += 110.0
	# Direct-IP row: visible in ALL states, below the host list / empty
	# message and above BACK. No LineEdit helper in UiKit, so it is built
	# directly following the same centred/viewport-scaled pattern.
	var ip := LineEdit.new()
	ip.name = "IpField"
	ip.placeholder_text = "HOST IP — e.g. 192.168.1.5"
	ip.text = _ip_text
	ip.add_theme_font_size_override("font_size", int(32 * scale))
	ip.add_theme_font_override("font", TryHardsUiKit.DISPLAY_FONT)
	ip.add_theme_color_override("font_color", TryHardsUiKit.COL_INK)
	ip.add_theme_color_override("font_placeholder_color", TryHardsUiKit.COL_MUTE)
	var ip_bg := StyleBoxFlat.new()
	ip_bg.bg_color = TryHardsUiKit.COL_PANEL
	ip_bg.set_corner_radius_all(12)
	ip_bg.set_border_width_all(2)
	ip_bg.border_color = Color(0.45, 0.48, 0.52)
	ip.add_theme_stylebox_override("normal", ip_bg)
	ip.add_theme_stylebox_override("focus", ip_bg)
	ip.set_anchors_preset(Control.PRESET_CENTER)
	ip.position = (Vector2(-140, 220) - Vector2(480, 90) / 2.0) * scale
	ip.size = Vector2(480, 90) * scale
	ip.text_changed.connect(func(new_text: String) -> void: _ip_text = new_text)
	_root.add_child(ip)
	_ip_field = ip
	if ip_had_focus:
		ip.grab_focus()
	var join_ip_btn := TryHardsUiKit.centred_button(_root, vp, scale, "JOIN", Vector2(270, 220), Vector2(220, 90), 36, false)
	join_ip_btn.name = "JoinIpButton"
	join_ip_btn.pressed.connect(_on_join_ip_pressed)
	var back_x := -190.0 if _hosts.is_empty() and not _searching else 0.0
	var back := TryHardsUiKit.centred_button(_root, vp, scale, "BACK", Vector2(back_x, 340), Vector2(300, 90), 36, false)
	back.pressed.connect(func() -> void: back_requested.emit())

func _on_join_ip_pressed() -> void:
	var address := ""
	if _ip_field != null:
		address = _ip_field.text.strip_edges()
	if address.is_empty():
		return
	join_ip_requested.emit(address)

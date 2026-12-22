## JoinUI — the JOIN MATCH screen (UI stream; flagship skin
## 2026-12-22, refs first: glass host cards with player pips +
## JOIN chip, radar searching state, manual-IP glass panel).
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
	var half_w := TryHardsUiKit.half_width(vp, scale)
	var left_x := -half_w + 72.0
	var right_x := half_w - 72.0
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	UiFlagship.backdrop(_root, scale, 0.96)
	UiFlagship.glass(_root, scale, Vector2(0, 0),
		Vector2(half_w * 2.0 - 64.0, 1008), false, true)
	# Header: title left, live status + refresh right.
	UiFlagship.header(_root, vp, scale, Vector2(left_x, -428),
		"JOIN MATCH", "LAN LOBBY  //  LOCAL NETWORK", 64)
	var status_text := "SEARCHING…"
	if not _searching:
		status_text = "%d MATCH%s FOUND" % [_hosts.size(),
			"" if _hosts.size() == 1 else "ES"]
	var status := UiFlagship.value_chip(_root, vp, scale,
		Vector2(right_x - 430.0, -428), Vector2(300, 56), status_text, 26)
	status.name = "JoinStatus"
	var refresh_top := TryHardsUiKit.centred_button(_root, vp, scale, "REFRESH",
		Vector2(right_x - 130.0, -428), Vector2(240, 64), 30, false)
	refresh_top.pressed.connect(func() -> void: refresh_requested.emit())
	UiFlagship.hairline(_root, scale, Vector2(0, -368), half_w * 2.0 - 144.0)

	if _searching:
		_build_searching(vp, scale)
	elif _hosts.is_empty():
		var none := TryHardsUiKit.centred_label(_root, vp, scale, "NO MATCHES FOUND",
			Vector2(0, -196), Vector2(1000, 72), 58, UiFlagship.INK, true)
		none.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var hint := TryHardsUiKit.centred_label(_root, vp, scale,
			"MAKE SURE YOU ARE ON THE SAME WI-FI AS THE HOST",
			Vector2(0, -128), Vector2(1100, 44), 28, UiFlagship.MUTE, false)
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var refresh := TryHardsUiKit.centred_button(_root, vp, scale, "REFRESH",
			Vector2(0, -36), Vector2(360, 84), 36, true)
		refresh.pressed.connect(func() -> void: refresh_requested.emit())
	else:
		# Host cards: full-width glass rows, name + count left
		# (text contract kept), player pips + JOIN chip right.
		var count := _hosts.size()
		var step := minf(122.0, 500.0 / float(maxi(count, 1)))
		var card_h := step - 16.0
		var y := -308.0 + step / 2.0
		for host in _hosts:
			var h: Dictionary = host
			var players := int(h.get("player_count", 1))
			var max_players := int(h.get("max_players", 8))
			var row_text := "%s  •  %d/%d" % [
				String(h.get("name", "MATCH")), players, max_players]
			var row := TryHardsUiKit.centred_button(_root, vp, scale, row_text,
				Vector2(0, y), Vector2(half_w * 2.0 - 144.0, card_h), 38, false)
			row.alignment = HORIZONTAL_ALIGNMENT_LEFT
			row.add_theme_constant_override("h_separation", 0)
			var captured: Dictionary = h.duplicate()
			row.pressed.connect(func() -> void: host_selected.emit(captured))
			UiFlagship.accent_bar_cyan(_root, scale,
				Vector2(left_x + 3.0, y), Vector2(6, card_h))
			# Player pips: filled = in lobby, hollow = open slot.
			var pip_x := right_x - 392.0
			for i in mini(max_players, 12):
				var pip := ColorRect.new()
				pip.color = UiFlagship.CYAN if i < players else Color(1, 1, 1, 0.14)
				pip.set_anchors_preset(Control.PRESET_CENTER)
				pip.position = (Vector2(pip_x + i * 20.0, y) - Vector2(6, 16)) * scale
				pip.size = Vector2(12, 32) * scale
				pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_root.add_child(pip)
			var chip := UiFlagship.value_chip(_root, vp, scale,
				Vector2(right_x - 92.0, y), Vector2(160, 58), "JOIN  ›", 30)
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			y += step

	# Manual-IP glass panel: visible in ALL states.
	UiFlagship.glass(_root, scale, Vector2(0, 292),
		Vector2(half_w * 2.0 - 144.0, 168), true, true)
	var ip_head := TryHardsUiKit.centred_label(_root, vp, scale, "MANUAL IP ADDRESS",
		Vector2(left_x + 320.0, 240), Vector2(560, 36), 26, UiFlagship.CYAN, true)
	ip_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	ip_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ip_hint := TryHardsUiKit.centred_label(_root, vp, scale,
		"ENTER THE HOST IP IF THE MATCH DOES NOT APPEAR ABOVE",
		Vector2(left_x + 420.0, 352), Vector2(760, 32), 21, UiFlagship.MUTE, false)
	ip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	ip_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ip := LineEdit.new()
	ip.name = "IpField"
	ip.placeholder_text = "HOST IP"
	ip.text = _ip_text
	ip.add_theme_font_size_override("font_size", int(34 * scale))
	ip.add_theme_font_override("font", TryHardsUiKit.MONO_FONT)
	ip.set_anchors_preset(Control.PRESET_CENTER)
	ip.position = (Vector2(left_x + 40.0, 300) - Vector2(0, 40)) * scale
	ip.size = Vector2(1080, 80) * scale
	ip.text_changed.connect(func(new_text: String) -> void: _ip_text = new_text)
	_root.add_child(ip)
	_ip_field = ip
	if ip_had_focus:
		ip.grab_focus()
	var join_ip_btn := TryHardsUiKit.centred_button(_root, vp, scale, "JOIN",
		Vector2(right_x - 190.0, 300), Vector2(300, 84), 38, true)
	join_ip_btn.name = "JoinIpButton"
	join_ip_btn.pressed.connect(_on_join_ip_pressed)
	# Footer: back left, same-Wi-Fi reminder right.
	var back := TryHardsUiKit.centred_button(_root, vp, scale, "‹  BACK",
		Vector2(left_x + 150.0, 452), Vector2(300, 76), 34, false)
	back.pressed.connect(func() -> void: back_requested.emit())
	var foot := TryHardsUiKit.centred_label(_root, vp, scale,
		"HOST AND GUESTS MUST SHARE ONE WI-FI NETWORK",
		Vector2(right_x - 380.0, 452), Vector2(760, 36), 22, UiFlagship.FAINT, false)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiFlagship.restyle(_root)
	# BACK keeps its plain label for players/tests scanning text.
	back.text = "BACK"

## Searching state: pulsing radar rings + copy. Rings are real
## controls tweened in place; rebuild frees them with the root.
func _build_searching(vp: Viewport, scale: float) -> void:
	var centre := Vector2(-330, -120)
	for i in 3:
		var d := 150.0 + i * 110.0
		var ring := Panel.new()
		ring.name = "KeepStyleRadar%d" % i
		ring.set_anchors_preset(Control.PRESET_CENTER)
		ring.position = (centre - Vector2(d, d) / 2.0) * scale
		ring.size = Vector2(d, d) * scale
		ring.pivot_offset = ring.size / 2.0
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0, 0, 0, 0)
		st.set_corner_radius_all(int(d * scale / 2.0))
		st.set_border_width_all(2)
		st.border_color = Color(UiFlagship.CYAN, 0.55 - i * 0.16)
		ring.add_theme_stylebox_override("panel", st)
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(ring)
		var tw := ring.create_tween().set_loops()
		tw.tween_property(ring, "modulate:a", 0.25, 0.9 + i * 0.25)
		tw.tween_property(ring, "modulate:a", 1.0, 0.9 + i * 0.25)
	var dot := ColorRect.new()
	dot.color = UiFlagship.CYAN_BRIGHT
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.position = (centre - Vector2(9, 9)) * scale
	dot.size = Vector2(18, 18) * scale
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dot)
	var head := TryHardsUiKit.centred_label(_root, vp, scale,
		"SEARCHING FOR MATCHES…", Vector2(300, -196), Vector2(820, 64), 50,
		UiFlagship.INK, true)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub := TryHardsUiKit.centred_label(_root, vp, scale,
		"SCANNING YOUR LOCAL NETWORK FOR HOSTS",
		Vector2(300, -128), Vector2(820, 40), 27, UiFlagship.MUTE, false)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub2 := TryHardsUiKit.centred_label(_root, vp, scale,
		"OR TYPE THE HOST IP BELOW", Vector2(300, -78), Vector2(820, 40), 27,
		UiFlagship.CYAN, true)
	sub2.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	sub2.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _on_join_ip_pressed() -> void:
	var address := ""
	if _ip_field != null:
		address = _ip_field.text.strip_edges()
	if address.is_empty():
		return
	join_ip_requested.emit(address)

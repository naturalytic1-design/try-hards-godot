## ChafmereMenu — mode select for the chafmere variant (integration
## code, ours): TRAINING (solo dummies), HOST LAN, JOIN LAN (found
## hosts list + room code + direct IP). Built ONCE with anchors —
## never rebuilt on viewport resize, so typing in the IP/code fields
## is never interrupted by a HUD rebuild (the on-screen keyboard
## resizing the viewport must not destroy the field being typed in).
class_name ChafmereMenu
extends CanvasLayer

signal training_pressed
signal host_pressed
signal join_ip_pressed(ip: String)
signal join_code_pressed(code: String)

var _status: Label
var _host_info: Label
var _found_box: VBoxContainer
var _ip_edit: LineEdit
var _code_edit: LineEdit
var _join_panel: PanelContainer
var _main_panel: PanelContainer

func _ready() -> void:
	layer = 20
	_build()

func _style_btn(b: Button, font_size: int = 44) -> Button:
	b.add_theme_font_size_override("font_size", font_size)
	b.custom_minimum_size = Vector2(560, 110)
	return b

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.08, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var title := Label.new()
	title.text = "TRY HARDS — CHAFMERE"
	title.add_theme_font_size_override("font_size", 64)
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.position = Vector2(-420, 40)
	add_child(title)
	var sub := Label.new()
	sub.text = "CAR-15  •  neon arena  •  LAN WiFi multiplayer"
	sub.add_theme_font_size_override("font_size", 30)
	sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	sub.position = Vector2(-380, 130)
	add_child(sub)

	_main_panel = _panel(Vector2(-300, -260))
	var mv := _main_panel.get_child(0) as VBoxContainer
	var training := _style_btn(Button.new())
	training.text = "TRAINING  (solo)"
	training.pressed.connect(func() -> void: training_pressed.emit())
	mv.add_child(training)
	var host := _style_btn(Button.new())
	host.text = "HOST  LAN  GAME"
	host.pressed.connect(func() -> void: host_pressed.emit())
	mv.add_child(host)
	var join := _style_btn(Button.new())
	join.text = "JOIN  LAN  GAME"
	join.pressed.connect(_show_join)
	mv.add_child(join)
	_host_info = Label.new()
	_host_info.add_theme_font_size_override("font_size", 34)
	_host_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host_info.custom_minimum_size = Vector2(560, 0)
	mv.add_child(_host_info)

	_join_panel = _panel(Vector2(-360, -330))
	_join_panel.visible = false
	var jv := _join_panel.get_child(0) as VBoxContainer
	var found_title := Label.new()
	found_title.text = "Games found on this WiFi (tap to join):"
	found_title.add_theme_font_size_override("font_size", 30)
	jv.add_child(found_title)
	_found_box = VBoxContainer.new()
	jv.add_child(_found_box)
	var none := Label.new()
	none.name = "NoneLabel"
	none.text = "Searching… (host must be on the same WiFi)"
	none.add_theme_font_size_override("font_size", 28)
	_found_box.add_child(none)
	_code_edit = _edit("Room code from host screen (7 chars)")
	jv.add_child(_code_edit)
	var join_code := _style_btn(Button.new(), 38)
	join_code.text = "JOIN BY CODE"
	join_code.pressed.connect(func() -> void:
		join_code_pressed.emit(_code_edit.text))
	jv.add_child(join_code)
	_ip_edit = _edit("Host IP address, e.g. 192.168.1.5")
	_ip_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	jv.add_child(_ip_edit)
	var join_ip := _style_btn(Button.new(), 38)
	join_ip.text = "JOIN BY IP"
	join_ip.pressed.connect(func() -> void:
		join_ip_pressed.emit(_ip_edit.text))
	jv.add_child(join_ip)
	var back := _style_btn(Button.new(), 34)
	back.text = "BACK"
	back.custom_minimum_size = Vector2(560, 84)
	back.pressed.connect(func() -> void:
		_join_panel.visible = false
		_main_panel.visible = true)
	jv.add_child(back)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 32)
	_status.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_status.position = Vector2(-500, -90)
	_status.custom_minimum_size = Vector2(1000, 60)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_status)

func _panel(offset: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.position = offset
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 22)
	p.add_child(v)
	add_child(p)
	return p

func _edit(placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.add_theme_font_size_override("font_size", 36)
	e.custom_minimum_size = Vector2(660, 92)
	e.virtual_keyboard_enabled = true
	return e

func _show_join() -> void:
	_main_panel.visible = false
	_join_panel.visible = true

func set_status(text: String) -> void:
	_status.text = text

func set_host_info(text: String) -> void:
	_host_info.text = text

## Refresh ONLY the found-hosts list (never the whole menu, never the
## text fields) so an in-progress typed IP/code survives discovery.
func set_discovered(hosts: Array) -> void:
	for c in _found_box.get_children():
		c.queue_free()
	if hosts.is_empty():
		var none := Label.new()
		none.text = "Searching… (host must be on the same WiFi)"
		none.add_theme_font_size_override("font_size", 28)
		_found_box.add_child(none)
		return
	for h in hosts:
		var b := _style_btn(Button.new(), 34)
		b.custom_minimum_size = Vector2(660, 88)
		b.text = "JOIN  %s   code %s" % [h.get("ip", "?"), h.get("code", "?")]
		var ip: String = h.get("ip", "")
		b.pressed.connect(func() -> void: join_ip_pressed.emit(ip))
		_found_box.add_child(b)

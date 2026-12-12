## TouchControls — mobile touch layer for the chafmere variant,
## ported from Try Hards' TouchUI layout/icons (scripts/touch_ui.gd:
## follow-thumb left joystick, right-thumb look drag, icon buttons
## FIRE/JUMP/ADS/CROUCH/RLD/SWAP at the same centre-relative
## 1920x1080 positions, our SVG icons in assets/ui/icons/).
## Chafmere is keyboard/mouse: this layer feeds its Input actions
## (left/right/up/down, Shoot, Reload, crouch, sprint, ui_accept)
## and calls player.camera_look() for look drags, so chafmere's
## controller/weapon state machine run unmodified.
class_name ChafmereTouchControls
extends CanvasLayer

signal ads_changed(held: bool)
signal swap_pressed

var player: Node # chafmere player_character (camera_look)
var _stick_touch := -1
var _stick_base := Vector2.ZERO
var _stick := Vector2.ZERO
var _aim_touch := -1
var _aim_last := Vector2.ZERO
var _base_draw: Control
var _knob_draw: Control
var _scale := 1.0

const BTN_LAYOUT := {
	"FIRE": [Vector2(770.0, -360.0), 200.0],
	"JUMP": [Vector2(540.0, -360.0), 150.0],
	"ADS": [Vector2(770.0, -140.0), 150.0],
	"CROUCH": [Vector2(540.0, -140.0), 150.0],
	"RLD": [Vector2(860.0, 80.0), 130.0],
	"SWAP": [Vector2(860.0, 250.0), 130.0],
}
const ICONS := {
	"FIRE": "res://assets/ui/icons/fire.svg",
	"JUMP": "res://assets/ui/icons/jump.svg",
	"ADS": "res://assets/ui/icons/ads.svg",
	"CROUCH": "res://assets/ui/icons/crouch.svg",
	"RLD": "res://assets/ui/icons/reload.svg",
	"SWAP": "res://assets/ui/icons/swap.svg",
}

func _ready() -> void:
	layer = 10
	_build()
	get_viewport().size_changed.connect(_build)

func _build() -> void:
	for c in get_children():
		c.queue_free()
	var vp := get_viewport().get_visible_rect().size
	_scale = vp.y / 1080.0
	var centre := vp * 0.5
	# Joystick base/knob (drawn circles, follow-thumb).
	_base_draw = _circle(150.0 * _scale, Color(1, 1, 1, 0.10))
	_knob_draw = _circle(62.0 * _scale, Color(1, 1, 1, 0.28))
	_base_draw.position = centre + Vector2(-780, 360) * _scale \
		- _base_draw.size * 0.5
	_knob_draw.position = _base_draw.position \
		+ (_base_draw.size - _knob_draw.size) * 0.5
	add_child(_base_draw)
	add_child(_knob_draw)
	for key in BTN_LAYOUT.keys():
		var pos: Vector2 = BTN_LAYOUT[key][0]
		var size: float = BTN_LAYOUT[key][1]
		var b := Button.new()
		b.text = key
		b.add_theme_font_size_override("font_size", int(34 * _scale))
		var icon_path: String = ICONS.get(key, "")
		if icon_path != "" and ResourceLoader.exists(icon_path):
			b.icon = load(icon_path)
			b.expand_icon = true
		b.custom_minimum_size = Vector2.ONE * size * _scale
		b.size = Vector2.ONE * size * _scale
		# Layout y is centre-relative with up positive in TouchUI.
		b.position = centre + Vector2(pos.x, -pos.y) * _scale - b.size * 0.5
		b.modulate = Color(1, 1, 1, 0.75)
		b.button_down.connect(_on_btn_down.bind(key))
		b.button_up.connect(_on_btn_up.bind(key))
		add_child(b)

func _circle(radius: float, color: Color) -> Control:
	var c := Control.new()
	c.size = Vector2.ONE * radius * 2.0
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		c.draw_circle(c.size * 0.5, radius, color))
	return c

func _action_event(action: String, pressed: bool) -> void:
	# Chafmere reads _input events, so action_press alone never
	# fires its weapon; parse a real action event + set held state.
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)

func _on_btn_down(key: String) -> void:
	match key:
		"FIRE": _action_event("Shoot", true)
		"JUMP": _action_event("ui_accept", true)
		"CROUCH": _action_event("crouch", true)
		"RLD": _action_event("Reload", true)
		"ADS": ads_changed.emit(true)
		"SWAP": swap_pressed.emit()

func _on_btn_up(key: String) -> void:
	match key:
		"FIRE": _action_event("Shoot", false)
		"JUMP": _action_event("ui_accept", false)
		"CROUCH": _action_event("crouch", false)
		"RLD": _action_event("Reload", false)
		"ADS": ads_changed.emit(false)

func _input(event: InputEvent) -> void:
	var vp := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if t.position.x < vp.x * 0.45 and _stick_touch == -1:
				_stick_touch = t.index
				_stick_base = t.position
				_base_draw.position = t.position - _base_draw.size * 0.5
				_knob_draw.position = t.position - _knob_draw.size * 0.5
			elif _aim_touch == -1:
				_aim_touch = t.index
				_aim_last = t.position
		else:
			if t.index == _stick_touch:
				_stick_touch = -1
				_stick = Vector2.ZERO
				_apply_stick()
			if t.index == _aim_touch:
				_aim_touch = -1
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _stick_touch:
			var off := (d.position - _stick_base) / (150.0 * _scale)
			_stick = off.limit_length(1.15)
			_knob_draw.position = _stick_base \
				+ _stick * 150.0 * _scale - _knob_draw.size * 0.5
			_apply_stick()
		elif d.index == _aim_touch:
			var rel := d.position - _aim_last
			_aim_last = d.position
			if player != null and player.has_method("camera_look"):
				player.camera_look(rel * 0.004)

func _apply_stick() -> void:
	# Feed chafmere's movement actions with analogue strength.
	_press("right", maxf(_stick.x, 0.0))
	_press("left", maxf(-_stick.x, 0.0))
	_press("down", maxf(_stick.y, 0.0))
	_press("up", maxf(-_stick.y, 0.0))
	if _stick.length() > 1.02:
		Input.action_press("sprint")
	else:
		Input.action_release("sprint")

func _press(action: String, strength: float) -> void:
	if strength > 0.12:
		Input.action_press(action, minf(strength, 1.0))
	else:
		Input.action_release(action)

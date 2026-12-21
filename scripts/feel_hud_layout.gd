## FeelHudLayout — custom HUD layout data model + persistence (gap #8e).
##
## The player drags, drops and resizes every HUD element (CODM
## playbook §3: custom layout is core, not a nicety). This class is
## the DATA side only: per-button position/scale/opacity overrides on
## top of TouchUI.BTN_LAYOUT, with reset-to-default and a
## serializable dict for user://settings.cfg. It never touches the
## HUD nodes — the TouchUI wiring (apply overrides in _build_hud,
## drag-to-move in the panel) lands after the prototype.
##
## Buttons are the TouchUI.BTN_LAYOUT keys (FIRE, JUMP, SLIDE, ADS,
## CROUCH, KNIFE, RLD, SWAP, NADES, SPRINT) plus JOYSTICK (the stick base).
## (No SLIDE button: crouch while running slides.)
## Positions are centre-relative reference-space Vector2s, exactly
## like BTN_LAYOUT; scale multiplies the button's reference size.
## Overrides are stored as plain data:
##   { "FIRE": {"pos": [x, y], "scale": 1.2, "opacity": 0.9} }
class_name FeelHudLayout
extends RefCounted

const KNOWN_BUTTONS: Array[String] = [
	"FIRE", "JUMP", "ADS", "CROUCH", "KNIFE", "RLD", "SWAP", "NADES", "SPRINT", "LEAN_L", "LEAN_R", "FIRE_L", "PRONE", "THROW", "USE", "JOYSTICK", "MINIMAP", "PING",
]
const DEFAULT_JOYSTICK_POS := Vector2(-780.0, 360.0) # TouchUI._stick_base_pos

var overrides: Dictionary = {} # name -> {"pos": Vector2, "scale": float, "opacity": float}

## Default position of a button (centre-relative reference space).
static func default_pos(name: String) -> Vector2:
	if name == "JOYSTICK":
		return DEFAULT_JOYSTICK_POS
	if name == "MINIMAP":
		return Vector2(-750.0, -335.0) # below KILLS score (was -390, overlapped it)
	if name == "PING":
		return Vector2(-520.0, -335.0)
	if TouchUI.BTN_LAYOUT.has(name):
		return (TouchUI.BTN_LAYOUT[name] as Array)[0]
	return Vector2.ZERO

## Default size of a button (reference space). Zero for unknown names.
static func default_size(name: String) -> Vector2:
	if name == "JOYSTICK":
		return Vector2(280, 280)
	if name == "MINIMAP":
		return Vector2(360, 231)
	if name == "PING":
		return Vector2(110, 110)
	if TouchUI.BTN_LAYOUT.has(name):
		return (TouchUI.BTN_LAYOUT[name] as Array)[1]
	return Vector2.ZERO

static func is_known(name: String) -> bool:
	return KNOWN_BUTTONS.has(name)

## Set (or replace) one button's override. Unknown names are refused
## (returns false) so a typo can never invent a HUD element.
func set_button(name: String, pos: Vector2, p_scale: float = 1.0, opacity: float = 1.0) -> bool:
	if not is_known(name):
		return false
	overrides[name] = {
		"pos": Vector2(clampf(pos.x, -960.0, 960.0), clampf(pos.y, -540.0, 540.0)),
		"scale": clampf(p_scale, 0.5, 2.0),
		"opacity": clampf(opacity, 0.2, 1.0),
	}
	return true

## Effective position/size/opacity for a button (override wins,
## otherwise the TouchUI default). Used by the wiring step.
func button_rect(name: String) -> Dictionary:
	var pos := default_pos(name)
	var size := default_size(name)
	var opacity := 1.0
	if overrides.has(name):
		var o: Dictionary = overrides[name]
		pos = o.get("pos", pos)
		var s: float = float(o.get("scale", 1.0))
		size = size * s
		opacity = float(o.get("opacity", 1.0))
	return {"pos": pos, "size": size, "opacity": opacity}

## Set one button's opacity (0.2-1.0), keeping pos/scale. This is
## what the HUD editor's OPACITY -/+ drives; opacity was stored and
## applied from the start but had no editor control (dead data).
func set_opacity(name: String, opacity: float) -> bool:
	if not is_known(name):
		return false
	var rect: Dictionary = button_rect(name)
	var base := default_size(name)
	var cur_scale := 1.0
	if base.x > 0.0:
		cur_scale = float(rect["size"].x) / base.x
	return set_button(name, rect["pos"], cur_scale, opacity)

## Current scale factor of a button (1.0 = reference size).
func button_scale(name: String) -> float:
	var base := default_size(name)
	if base.x <= 0.0:
		return 1.0
	return float(button_rect(name)["size"].x) / base.x

func reset_button(name: String) -> void:
	overrides.erase(name)

## Move one button, keeping its current scale/opacity (1.0 when it
## has no override yet). Returns false for unknown names.
func move_button(name: String, pos: Vector2) -> bool:
	if not is_known(name):
		return false
	var rect: Dictionary = button_rect(name)
	var base := default_size(name)
	var cur_scale := 1.0
	if base.x > 0.0:
		cur_scale = float(rect["size"].x) / base.x
	return set_button(name, pos, cur_scale, float(rect["opacity"]))

## Resize one button (scale 0.5–2.0), keeping its current
## position/opacity. Returns false for unknown names.
func resize_button(name: String, p_scale: float) -> bool:
	if not is_known(name):
		return false
	var rect: Dictionary = button_rect(name)
	return set_button(name, rect["pos"], p_scale, float(rect["opacity"]))

func reset_all() -> void:
	overrides.clear()

func has_override(name: String) -> bool:
	return overrides.has(name)

## Serializable form: positions as [x, y] arrays (ConfigFile-safe).
func to_dict() -> Dictionary:
	var out := {}
	for name in overrides:
		var o: Dictionary = overrides[name]
		var p: Vector2 = o.get("pos", Vector2.ZERO)
		out[name] = {"pos": [p.x, p.y], "scale": float(o.get("scale", 1.0)), "opacity": float(o.get("opacity", 1.0))}
	return out

## Parse a stored dict; unknown buttons and malformed entries are
## dropped, never crash. Returns a fresh layout.
static func from_dict(data: Dictionary) -> FeelHudLayout:
	var layout := FeelHudLayout.new()
	if data == null:
		return layout
	for name in data:
		if not is_known(String(name)):
			continue
		var o: Variant = data[name]
		if not (o is Dictionary):
			continue
		var pos := Vector2.ZERO
		var raw_pos: Variant = (o as Dictionary).get("pos", null)
		if raw_pos is Array and (raw_pos as Array).size() >= 2:
			pos = Vector2(float((raw_pos as Array)[0]), float((raw_pos as Array)[1]))
		elif raw_pos is Vector2:
			pos = raw_pos
		else:
			continue # a button with no usable position is not an override
		layout.set_button(String(name), pos,
			float((o as Dictionary).get("scale", 1.0)),
			float((o as Dictionary).get("opacity", 1.0)))
	return layout

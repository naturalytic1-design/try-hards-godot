## DamageDirectionIndicator — red arc(s) around the crosshair
## pointing at whoever just shot the player (Patrick 2026-12-20,
## Blood Strike-style hit direction, clean-room mechanism).
##
## Replaces the old single "^" label: up to MAX_ARCS attackers show
## at once (crossfire reads as two arcs, not one overwritten
## marker), each arc fades over LIFETIME_SECS, and a heavier hit
## draws a brighter/thicker arc. Re-hits from nearly the same
## bearing refresh that arc instead of stacking duplicates.
## Pure Control drawing, no textures, idle = zero callbacks.
class_name DamageDirectionIndicator
extends Control

const MAX_ARCS := 4
const LIFETIME_SECS := 0.9
const RADIUS_PX := 92.0 # at 1080p reference; scaled by caller via `ui_scale`
const ARC_SPAN_RAD := 0.85 # ~49 degrees of arc per attacker
const COL := Color(1.0, 0.22, 0.18)

var ui_scale := 1.0
# Each arc: {angle: float (0=ahead/up, +right, PI=behind),
#             age: float, strength: float 0..1}
var _arcs: Array[Dictionary] = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_process(false)

## Register a hit from `angle` (screen bearing, 0 = ahead).
## `amount` is damage taken; strength saturates at 40.
func show_hit(angle: float, amount: float = 10.0) -> void:
	var strength := clampf(0.45 + amount / 40.0 * 0.55, 0.45, 1.0)
	for arc in _arcs:
		if absf(angle_difference(float(arc["angle"]), angle)) < 0.35:
			arc["angle"] = angle
			arc["age"] = 0.0
			arc["strength"] = maxf(float(arc["strength"]), strength)
			set_process(true)
			queue_redraw()
			return
	_arcs.append({"angle": angle, "age": 0.0, "strength": strength})
	while _arcs.size() > MAX_ARCS:
		_arcs.pop_front()
	set_process(true)
	queue_redraw()

func arc_count() -> int:
	return _arcs.size()

func latest_angle() -> float:
	if _arcs.is_empty():
		return 0.0
	return float(_arcs[_arcs.size() - 1]["angle"])

func is_showing() -> bool:
	return not _arcs.is_empty()

func _process(delta: float) -> void:
	var alive: Array[Dictionary] = []
	for arc in _arcs:
		arc["age"] = float(arc["age"]) + delta
		if float(arc["age"]) < LIFETIME_SECS:
			alive.append(arc)
	_arcs = alive
	queue_redraw()
	if _arcs.is_empty():
		set_process(false)

func _draw() -> void:
	if _arcs.is_empty():
		return
	var centre := size / 2.0
	var radius := RADIUS_PX * ui_scale
	for arc in _arcs:
		var age := float(arc["age"])
		var fade := 1.0 - age / LIFETIME_SECS
		# Fast attack, smooth decay: full alpha for the first third.
		var alpha := clampf(fade * 1.5, 0.0, 1.0) * 0.92 * float(arc["strength"])
		var width := (5.0 + 5.0 * float(arc["strength"])) * ui_scale
		# Screen bearing 0 = up; draw_arc angles start at +X axis.
		var mid := float(arc["angle"]) - PI / 2.0
		var col := COL
		col.a = alpha
		# Dark under-stroke so the arc reads on bright sky too.
		var shadow := Color(0, 0, 0, alpha * 0.55)
		draw_arc(centre, radius, mid - ARC_SPAN_RAD / 2.0,
			mid + ARC_SPAN_RAD / 2.0, 24, shadow, width + 3.0 * ui_scale, true)
		draw_arc(centre, radius, mid - ARC_SPAN_RAD / 2.0,
			mid + ARC_SPAN_RAD / 2.0, 24, col, width, true)

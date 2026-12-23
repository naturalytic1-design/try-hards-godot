## TouchUI — port of Unity Assets/Scripts/UI/TouchUI.cs + HudBuilder.cs
## (which ported the Bevy touch HUD, wz-rust/src/hud/ + platform.rs).
## Mobile is the PRIMARY platform. PC keyboard/mouse is the same
## input through a different frontend.
##
## ENGINE-SPEC Step 1 (§1 input layer): TouchUI is an InputFrame
## PRODUCER. Each physics tick it builds one InputFrame (move,
## look delta accumulated from drags/gyro, button bitmask + edges,
## tick) and enqueues it into PlayerMovement; the simulation
## (movement + combat + look) reads only frames. TouchUI never
## writes sim fields and never calls combat directly. Look
## sensitivity/aim-assist scaling stays here (producer feel); the
## sim applies the resulting radians verbatim. This node ticks
## BEFORE the sim (process_physics_priority -10) so a frame built
## this tick is consumed this tick — no added input latency.
##
## Controls (same as Unity):
## - Left virtual joystick: OMNIDIRECTIONAL, follow-thumb (the base
##   recentres where the thumb lands, clamped to the left half).
##   Direction = movement direction, distance = speed. Outer ring = sprint
##   (5.5). Past the edge (stick > 1.15) = tactical sprint (7.0), any
##   direction. Pull DOWN = sprint backwards.
## - Right thumb drag: aim (TOUCH_AIM_GAIN 2.0x mouse sensitivity).
## - Buttons: FIRE (big, blood red — the one broken rule), JUMP (hold =
##   bunny hop), CROUCH (tap while running = slide in the joystick
##   direction; hold = crouch/prone), JUMP triple-tap = dive,
##   ADS (hold-zoom, works during slide), RLD, SWAP (tap = swap,
##   rapid double-tap = YY), KNIFE, NADES (hold to charge),
##   LEAN_L/LEAN_R (peek around cover; hold or tap-toggle from
##   settings, works in ADS unless peek+ADS is off),
##   SPRINT (tap once = sprint on in the stick direction without
##   pushing the stick to the edge, tap again = sprint off; stick
##   to edge still sprints, past edge still tac-sprints).
##   There is NO dedicated slide button (Patrick 2026-12-15).
##
## Layout: 1920x1080 landscape reference space, centre-relative positions
## from HudBuilder.cs, scaled by (viewport height / 1080) so the HUD never
## blows up on other screens. The stick is OUR custom follow-thumb
## Control (Patrick 2026-12-15: external joystick was sick, old one
## back) — centre = exact thumb landing point, direction/deadzone/
## sprint/tac through stick_vector(). Home position/size/opacity
## come from the custom HUD layout (JOYSTICK rect), editable in
## pause -> settings -> edit HUD layout.
## Input uses REAL touch events (InputEventScreenTouch/Drag); mouse is
## emulated as touch for desktop testing (project setting).
class_name TouchUI
extends CanvasLayer

signal pause_pressed # Round-3 F2: the HUD pause button asks the menu to pause the match.
signal ping_pressed # Minimap ping button: main raycasts crosshair and drops a ping marker.
signal scoreboard_pressed # SCORE button: main feeds standings + toggles the in-match scoreboard.
signal streak_pill_pressed # RewardHud pill: main calls in the banked streak (UAV).
signal hud_edit_finished # Fix-all 2026-12-15: DONE pressed; the settings panel restores menu/pause overlays it hid to reach the editor.

# Flagship HUD (Patrick 2026-12-22, reference board in
# ~/workspace/ui-hud-dec22/refs/): condensed grotesque display type
# matching TryHardsUiKit — the mono face read as a terminal.
const DISPLAY_FONT: Font = preload("res://fonts/BarlowCondensed-Bold.ttf")
const DISPLAY_FONT_MEDIUM: Font = preload("res://fonts/BarlowCondensed-SemiBold.ttf")
const COL_CYAN := Color(0.0, 0.85, 1.0) # legacy accents (objective/team only)
const COL_ORANGE := Color(1.0, 0.42, 0.05) # twin accent (reference orange)
const COL_INK := Color(0.97, 0.98, 0.99)
const HEALTH_BAR_W := 230.0 # twin health/armour segment track, ref px
const COL_PLATE := Color(0.015, 0.025, 0.035, 0.66)

# BUILD 13 Stream I: the nine action buttons show a picture, not text —
# Patrick: "real pictures on the buttons". Custom-drawn white SVG
# silhouettes (assets/ui/icons/, sources in SOURCES.md); Godot imports
# SVG as a texture. Pause "II" and the edit-mode DONE button keep text.
const BUTTON_ICONS := {
	"FIRE": preload("res://assets/ui/icons/fire.svg"),
	"JUMP": preload("res://assets/ui/icons/jump.svg"),
	"ADS": preload("res://assets/ui/icons/ads.svg"),
	"CROUCH": preload("res://assets/ui/icons/crouch.svg"),
	"KNIFE": preload("res://assets/ui/icons/knife.svg"),
	"RLD": preload("res://assets/ui/icons/reload.svg"),
	"SWAP": preload("res://assets/ui/icons/swap.svg"),
	"NADES": preload("res://assets/ui/icons/nades.svg"),
	"SPRINT": preload("res://assets/ui/icons/sprint.svg"),
	"FIRE_L": preload("res://assets/ui/icons/fire.svg"),
	"THROW": preload("res://assets/ui/icons/throw.svg"),
	"LEAN_L": preload("res://assets/ui/icons/lean_l.svg"),
	"LEAN_R": preload("res://assets/ui/icons/lean_r.svg"),
	"PRONE": preload("res://assets/ui/icons/prone.svg"),
	"USE": preload("res://assets/ui/icons/use.svg"),
	"PING": preload("res://assets/ui/icons/ping.svg"),
}

## Cut-corner HUD plate (flagship language): matte black slab, hairline
## edge, accent spine, cyan corner brackets, optional segmented pips
## along the bottom (ammo fraction). Pure drawing, mouse-transparent.
class HudPlate:
	extends Control
	var accent := Color(0.0, 0.85, 1.0)
	var spine := -1 # -1 left, +1 right, 0 none
	var cut := 14.0
	var fill := Color(0, 0, 0, 0) # Patrick 2026-12-22: no HUD plate bg (CODM/WZ plain text+bars)
	var pips_frac := -1.0 # <0 hides the pip row
	var pip_color := Color(1.0, 0.36, 0.04)
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		# Twin ammo cluster: no plate — one thin orange rule over the
		# counter (right segment, reference) + short underline under
		# AUTO. pips_frac still tracks mag fraction for diagnostics;
		# low mag turns the rule red.
		if pips_frac >= 0.0:
			var col := pip_color
			draw_line(Vector2(size.x * 0.52, 2.0), Vector2(size.x - 4.0, 2.0), col, 3.0, true)
			draw_line(Vector2(6.0, size.y - 4.0), Vector2(size.x * 0.24, size.y - 4.0), col, 3.0, true)

## Twin button ring: one thin white/translucent ring + whisper fill,
## no arcs/ticks/plates (reference). FIRE ring reads brighter.
class RingOverlay:
	extends Control
	var accent := Color(1, 1, 1)
	var hot := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 2.0
		if r <= 8.0:
			return
		draw_circle(c, r, Color(0.02, 0.03, 0.04, 0.10 if hot else 0.07))
		draw_arc(c, r, 0, TAU, 64, Color(1, 1, 1, 0.85 if hot else 0.55),
			maxf(2.0, r * 0.022), true)

## Twin joystick: big translucent disc, thin white rim, four small
## direction ticks; knob is a soft white disc (reference).
class StickRing:
	extends Control
	var knob := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		if knob:
			draw_circle(c + Vector2(0, r * 0.05), r * 0.97, Color(0, 0, 0, 0.22))
			draw_circle(c, r * 0.96, Color(0.96, 0.97, 0.98, 0.80))
			draw_circle(c, r * 0.72, Color(1, 1, 1, 0.20))
			draw_arc(c, r * 0.96, 0, TAU, 48, Color(1, 1, 1, 0.55), 1.5, true)
			return
		draw_circle(c, r * 0.99, Color(0.02, 0.03, 0.04, 0.10))
		draw_arc(c, r * 0.99, 0, TAU, 72, Color(1, 1, 1, 0.50), 2.0, true)
		for i in 4:
			var d := Vector2.from_angle(float(i) * PI / 2.0 - PI / 2.0)
			var side := Vector2(-d.y, d.x)
			var tip := c + d * r * 0.88
			draw_colored_polygon(PackedVector2Array([
				tip, tip - d * r * 0.09 - side * r * 0.055,
				tip - d * r * 0.09 + side * r * 0.055]),
				Color(1, 1, 1, 0.55))

## Segment ticks over a bar fill (health/stamina read as cells).
class SegmentTicks:
	extends Control
	var cells := 10
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		for i in range(1, cells):
			var x := size.x * float(i) / float(cells)
			draw_line(Vector2(x, 1), Vector2(x, size.y - 1), Color(0.01, 0.02, 0.03, 0.85), 2.5)


## Twin icon: thin white line/fill pictogram drawn in code to match
## the reference HUD glyphs (soft, no plate, no chunky cut-plate
## SVG). kind names: fire jump ads crouch reload nades knife swap
## sprint lean_l lean_r prone use ping gear menu eye skull person
## shield shield_plus backpack bullets plus_circle speaker.
class TwinIcon:
	extends Control
	var kind := "fire"
	var ink := Color(0.97, 0.98, 0.99, 0.95)
	func _init(p_kind: String = "fire") -> void:
		kind = p_kind
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		# No anchors here: static icons are positioned by rect;
		# button glyphs set FULL_RECT anchors explicitly.
	func _draw() -> void:
		var c := size / 2.0
		var u := minf(size.x, size.y) / 2.0
		if u <= 4.0:
			return
		# soft dark shadow pass, then ink pass
		_glyph(c + Vector2(0, u * 0.045), u, Color(0, 0, 0, 0.45))
		_glyph(c, u, ink)
	func _poly(c: Vector2, u: float, pts: Array, col: Color) -> void:
		var out := PackedVector2Array()
		for p in pts:
			out.append(c + (p as Vector2) * u)
		draw_colored_polygon(out, col)
	func _line(c: Vector2, u: float, a: Vector2, b: Vector2, col: Color, w: float = 0.09) -> void:
		draw_line(c + a * u, c + b * u, col, maxf(1.6, u * w), true)
	func _ring(c: Vector2, u: float, r: float, col: Color, w: float = 0.08) -> void:
		draw_arc(c, r * u, 0, TAU, 48, col, maxf(1.6, u * w), true)
	func _glyph(c: Vector2, u: float, col: Color) -> void:
		match kind:
			"fire":
				_ring(c, u, 0.58, col, 0.075)
				for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
					_line(c, u, d * 0.38, d * 0.90, col, 0.075)
				draw_circle(c, u * 0.09, col)
			"jump":
				_poly(c, u, [Vector2(0, -0.72), Vector2(0.52, -0.08),
					Vector2(0.20, -0.08), Vector2(0.20, 0.52),
					Vector2(-0.20, 0.52), Vector2(-0.20, -0.08),
					Vector2(-0.52, -0.08)], col)
				_line(c, u, Vector2(-0.20, 0.68), Vector2(0.20, 0.68), col, 0.10)
				_line(c, u, Vector2(-0.20, 0.84), Vector2(0.20, 0.84), col, 0.10)
			"ads":
				_ring(c, u, 0.56, col, 0.07)
				_ring(c, u, 0.34, col, 0.055)
				_line(c, u, Vector2(-0.88, 0), Vector2(0.88, 0), col, 0.06)
				_line(c, u, Vector2(0, -0.88), Vector2(0, 0.88), col, 0.06)
				draw_rect(Rect2(c + Vector2(-0.92, -0.16) * u, Vector2(0.18, 0.32) * u), col, false, maxf(1.6, u * 0.06))
				draw_rect(Rect2(c + Vector2(0.74, -0.16) * u, Vector2(0.18, 0.32) * u), col, false, maxf(1.6, u * 0.06))
				draw_circle(c, u * 0.10, col)
			"crouch": # SLIDE: crouching operator, rifle levelled left
				draw_circle(c + Vector2(0.28, -0.52) * u, u * 0.20, col)
				_poly(c, u, [Vector2(0.10, -0.34), Vector2(0.48, -0.30),
					Vector2(0.58, 0.28), Vector2(0.34, 0.62),
					Vector2(0.06, 0.30), Vector2(-0.06, -0.10)], col)
				_poly(c, u, [Vector2(0.06, 0.28), Vector2(0.34, 0.30),
					Vector2(0.30, 0.78), Vector2(0.02, 0.78),
					Vector2(-0.10, 0.44)], col)
				_poly(c, u, [Vector2(0.34, 0.52), Vector2(0.62, 0.52),
					Vector2(0.66, 0.80), Vector2(0.38, 0.80)], col)
				_line(c, u, Vector2(-0.88, -0.18), Vector2(0.16, -0.10), col, 0.11)
				_line(c, u, Vector2(-0.88, -0.02), Vector2(-0.30, 0.02), col, 0.07)
				_line(c, u, Vector2(-0.06, -0.06), Vector2(0.22, 0.22), col, 0.16)
			"reload": # tilted magazine
				var pts: Array = []
				for p in [Vector2(-0.36, -0.72), Vector2(0.22, -0.72),
						Vector2(0.40, 0.60), Vector2(-0.18, 0.76)]:
					pts.append((p as Vector2).rotated(0.32))
				_poly(c, u, pts, col)
				for i in 3:
					var y := -0.34 + float(i) * 0.34
					_line(c, u, Vector2(-0.24, y).rotated(0.32),
						Vector2(0.20, y).rotated(0.32),
						Color(0.05, 0.06, 0.07, col.a * 0.55), 0.06)
			"nades":
				var body := c + Vector2(-0.06, 0.14) * u
				draw_circle(body, u * 0.60, col)
				var dark := Color(0.05, 0.06, 0.07, col.a * 0.5)
				for i in range(-1, 2):
					draw_arc(body + Vector2(float(i) * 0.30, 0) * u, u * 0.52,
						-1.15, 1.15, 20, dark, maxf(1.2, u * 0.045), true)
					draw_arc(body + Vector2(0, float(i) * 0.30) * u, u * 0.52,
						0.45, PI - 0.45, 20, dark, maxf(1.2, u * 0.045), true)
				draw_rect(Rect2(c + Vector2(-0.24, -0.66) * u, Vector2(0.36, 0.30) * u), col)
				draw_arc(c + Vector2(0.34, -0.52) * u, u * 0.24, -1.4, 1.8, 20, col, maxf(1.6, u * 0.07), true)
			"knife":
				_poly(c, u, [Vector2(0.10, -0.80), Vector2(0.34, -0.30),
					Vector2(-0.06, 0.34), Vector2(-0.30, 0.10)], col)
				_line(c, u, Vector2(-0.14, 0.30), Vector2(-0.44, 0.72), col, 0.17)
			"swap":
				_line(c, u, Vector2(-0.62, -0.30), Vector2(0.44, -0.30), col, 0.11)
				_poly(c, u, [Vector2(0.44, -0.52), Vector2(0.78, -0.30), Vector2(0.44, -0.08)], col)
				_line(c, u, Vector2(0.62, 0.30), Vector2(-0.44, 0.30), col, 0.11)
				_poly(c, u, [Vector2(-0.44, 0.08), Vector2(-0.78, 0.30), Vector2(-0.44, 0.52)], col)
			"sprint":
				for k in 2:
					var y := -0.42 + float(k) * 0.52
					var pts := PackedVector2Array([
						c + Vector2(-0.55, y + 0.34) * u, c + Vector2(0, y) * u,
						c + Vector2(0.55, y + 0.34) * u])
					draw_polyline(pts, col, maxf(2.0, u * 0.13), true)
			"lean_l", "lean_r":
				var sgn := -1.0 if kind == "lean_l" else 1.0
				_line(c, u, Vector2(-sgn * 0.42, -0.66), Vector2(-sgn * 0.42, 0.66), col, 0.11)
				var pts := PackedVector2Array([
					c + Vector2(-sgn * 0.05, -0.42) * u, c + Vector2(sgn * 0.48, 0) * u,
					c + Vector2(-sgn * 0.05, 0.42) * u])
				draw_polyline(pts, col, maxf(2.0, u * 0.13), true)
			"prone":
				draw_circle(c + Vector2(0, -0.46) * u, u * 0.20, col)
				_poly(c, u, [Vector2(-0.95, 0.30), Vector2(-0.30, -0.16),
					Vector2(0.30, -0.16), Vector2(0.95, 0.30),
					Vector2(0.30, 0.16), Vector2(-0.30, 0.16)], col)
			"use", "backpack":
				var bx := -0.18 if kind == "use" else 0.0
				draw_rect(Rect2(c + Vector2(bx - 0.42, -0.58) * u,
					Vector2(0.84, 1.24) * u), col, false, maxf(1.8, u * 0.09))
				draw_arc(c + Vector2(bx, -0.58) * u, u * 0.26, PI, TAU, 20, col, maxf(1.8, u * 0.09), true)
				draw_rect(Rect2(c + Vector2(bx - 0.42, -0.58) * u,
					Vector2(0.84, 0.42) * u), col)
				draw_rect(Rect2(c + Vector2(bx - 0.26, 0.10) * u,
					Vector2(0.52, 0.42) * u), col, false, maxf(1.5, u * 0.07))
				if kind == "use":
					_line(c, u, Vector2(0.62, 0.42), Vector2(0.62, -0.34), col, 0.11)
					_poly(c, u, [Vector2(0.38, -0.30), Vector2(0.62, -0.62), Vector2(0.86, -0.30)], col)
			"ping", "speaker":
				_poly(c, u, [Vector2(-0.66, -0.20), Vector2(-0.34, -0.20),
					Vector2(0.06, -0.56), Vector2(0.06, 0.56),
					Vector2(-0.34, 0.20), Vector2(-0.66, 0.20)], col)
				for i in 2:
					draw_arc(c + Vector2(0.10, 0) * u, u * (0.34 + float(i) * 0.28),
						-0.95, 0.95, 20, col, maxf(1.8, u * 0.09), true)
			"gear":
				for i in 8:
					var d := Vector2.from_angle(float(i) * TAU / 8.0)
					_line(c, u, d * 0.52, d * 0.82, col, 0.26)
				draw_circle(c, u * 0.58, col)
				draw_circle(c, u * 0.26, Color(0.05, 0.06, 0.07, col.a * 0.85))
			"menu":
				for i in 3:
					var y := -0.42 + float(i) * 0.42
					draw_circle(c + Vector2(-0.62, y) * u, u * 0.09, col)
					_line(c, u, Vector2(-0.38, y), Vector2(0.68, y), col, 0.13)
			"eye":
				var pts := PackedVector2Array()
				for i in 25:
					var t := float(i) / 24.0
					pts.append(c + Vector2(lerpf(-0.85, 0.85, t),
						-sin(t * PI) * 0.48) * u)
				for i in range(24, -1, -1):
					var t := float(i) / 24.0
					pts.append(c + Vector2(lerpf(-0.85, 0.85, t),
						sin(t * PI) * 0.48) * u)
				pts.append(pts[0])
				draw_polyline(pts, col, maxf(1.8, u * 0.08), true)
				_ring(c, u, 0.26, col, 0.08)
				draw_circle(c, u * 0.10, col)
			"skull":
				draw_circle(c + Vector2(0, -0.16) * u, u * 0.52, col)
				draw_rect(Rect2(c + Vector2(-0.30, 0.18) * u, Vector2(0.60, 0.44) * u), col)
				var dark := Color(0.04, 0.05, 0.06, col.a * 0.9)
				draw_circle(c + Vector2(-0.22, -0.10) * u, u * 0.14, dark)
				draw_circle(c + Vector2(0.22, -0.10) * u, u * 0.14, dark)
				_poly(c, u, [Vector2(0, 0.06), Vector2(0.10, 0.28), Vector2(-0.10, 0.28)], dark)
				for i in range(-1, 2):
					_line(c, u, Vector2(float(i) * 0.18, 0.38),
						Vector2(float(i) * 0.18, 0.60), dark, 0.06)
			"person":
				draw_circle(c + Vector2(0, -0.42) * u, u * 0.30, col)
				var pts := PackedVector2Array()
				for i in 17:
					var a := PI + PI * float(i) / 16.0
					pts.append(c + Vector2(cos(a) * 0.58, 0.72 + sin(a) * 0.62) * u)
				draw_colored_polygon(pts, col)
			"shield", "shield_plus":
				var pts := PackedVector2Array([
					c + Vector2(-0.52, -0.62) * u, c + Vector2(0.52, -0.62) * u,
					c + Vector2(0.52, 0.05) * u, c + Vector2(0, 0.72) * u,
					c + Vector2(-0.52, 0.05) * u, c + Vector2(-0.52, -0.62) * u])
				draw_polyline(pts, col, maxf(1.8, u * 0.09), true)
				if kind == "shield_plus":
					_line(c, u, Vector2(-0.26, -0.08), Vector2(0.26, -0.08), col, 0.15)
					_line(c, u, Vector2(0, -0.34), Vector2(0, 0.18), col, 0.15)
			"bullets":
				for i in 4:
					var x := -0.54 + float(i) * 0.36
					_poly(c, u, [Vector2(x - 0.11, -0.28), Vector2(x, -0.66),
						Vector2(x + 0.11, -0.28), Vector2(x + 0.11, 0.52),
						Vector2(x - 0.11, 0.52)], col)
					_line(c, u, Vector2(x - 0.13, 0.62), Vector2(x + 0.13, 0.62), col, 0.09)
			"plus_circle":
				_ring(c, u, 0.62, col, 0.09)
				_line(c, u, Vector2(-0.34, 0), Vector2(0.34, 0), col, 0.14)
				_line(c, u, Vector2(0, -0.34), Vector2(0, 0.34), col, 0.14)
			_:
				_ring(c, u, 0.5, col)

## Twin compass strip: translucent band, degree/cardinal labels every
## 15 degrees, centre heading in orange with a white caret above,
## orange diamond marker at a set bearing (ping/objective).
class CompassStrip:
	extends Control
	var heading_deg := 270.0
	var marker_deg := -1.0
	var font: Font = null
	var ui_scale := 1.0
	const PX_PER_DEG := 3.55
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func set_heading(deg: float) -> void:
		var d := fmod(deg + 360.0, 360.0)
		if absf(d - heading_deg) > 0.05:
			heading_deg = d
			queue_redraw()
	func _label_for(deg: int) -> String:
		match deg:
			0: return "N"
			45: return "NE"
			90: return "E"
			135: return "SE"
			180: return "S"
			225: return "SW"
			270: return "W"
			315: return "NW"
		return str(deg)
	func _draw() -> void:
		if font == null:
			return
		var sc := ui_scale
		var band := Rect2(0, 14.0 * sc, size.x, size.y - 14.0 * sc)
		for i in 24:
			var fx := float(i) / 24.0
			draw_rect(Rect2(fx * band.size.x, band.position.y,
				band.size.x / 24.0 + 1.0, band.size.y),
				Color(0.32, 0.36, 0.40, 0.30 * sin(fx * PI)))
		var cx := size.x / 2.0
		var base := int(round(heading_deg / 15.0)) * 15
		for k in range(-8, 9):
			var deg := base + k * 15
			var rel := wrapf(float(deg) - heading_deg, -180.0, 180.0)
			var x := cx + rel * PX_PER_DEG * sc
			if x < 8.0 * sc or x > size.x - 8.0 * sc:
				continue
			var edge := clampf(1.0 - absf(rel) / 115.0, 0.0, 1.0)
			var a := 0.25 + 0.75 * edge
			draw_line(Vector2(x, band.position.y + 2.0 * sc),
				Vector2(x, band.position.y + 13.0 * sc),
				Color(1, 1, 1, 0.75 * a), maxf(1.5, 2.0 * sc), true)
			var norm := ((deg % 360) + 360) % 360
			var txt := _label_for(norm)
			var cardinal := norm % 45 == 0
			var px := int((28.0 if cardinal else 25.0) * sc)
			var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var col := Color(1, 1, 1, a)
			draw_string(font, Vector2(x - w / 2.0 + 1.5 * sc,
				band.position.y + 38.0 * sc + 1.5 * sc), txt,
				HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, 0.55 * a))
			draw_string(font, Vector2(x - w / 2.0,
				band.position.y + 38.0 * sc), txt,
				HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
		# Centre heading: orange degrees + white caret above the band.
		var htxt := str(int(round(heading_deg)) % 360)
		var hpx := int(27.0 * sc)
		var hw := font.get_string_size(htxt, HORIZONTAL_ALIGNMENT_LEFT, -1, hpx).x
		draw_rect(Rect2(cx - hw / 2.0 - 7.0 * sc, band.position.y + 12.0 * sc,
			hw + 14.0 * sc, 30.0 * sc), Color(0.05, 0.06, 0.07, 0.28))
		draw_string(font, Vector2(cx - hw / 2.0, band.position.y + 38.0 * sc),
			htxt, HORIZONTAL_ALIGNMENT_LEFT, -1, hpx, Color(1.0, 0.48, 0.08, 1.0))
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - 9.0 * sc, 2.0 * sc), Vector2(cx + 9.0 * sc, 2.0 * sc),
			Vector2(cx, 13.0 * sc)]), Color(1, 1, 1, 0.95))
		if marker_deg >= 0.0:
			var rel := wrapf(marker_deg - heading_deg, -180.0, 180.0)
			var x := cx + clampf(rel, -108.0, 108.0) * PX_PER_DEG * sc
			var y := 7.0 * sc
			var r := 9.5 * sc
			draw_colored_polygon(PackedVector2Array([
				Vector2(x, y - r), Vector2(x + r * 0.72, y),
				Vector2(x, y + r), Vector2(x - r * 0.72, y)]),
				Color(1.0, 0.48, 0.08, 1.0))
			draw_arc(Vector2(x, y), r * 0.45, 0, TAU, 4,
				Color(0.05, 0.05, 0.05, 0.8), maxf(1.2, 1.6 * sc), true)


# Stick calibration (2026-12-15, after the multi-touch fix; all
# distances in 1920x1080 reference px, scaled by _scale on device):
# - Travel: JOYSTICK_RADIUS 140 = the visual base radius (280/2),
#   ~13% of screen height to full deflection (was 110: full speed
#   on a ~73 px thumb move — twitchy / uncontrollable).
# - Deadzone: 0.14 of travel = ~20 px of thumb roll ignored, then
#   rescaled so speed still ramps from 0 (no jump at the edge).
# - Analog response: remapped magnitude ^ STICK_RESPONSE_EXP.
#   1.15 makes low/mid stick finer than linear (half of the
#   remapped travel = 0.45 speed, quarter = 0.20) for precise
#   strafing, while full travel is still exactly 1.0.
# - Sprint: GameConfig.STICK_SPRINT_THRESHOLD (remapped 0.88) is
#   reached at ~0.91 raw travel (~128 px, just inside the ring);
#   tac sprint past the edge at 1.15 raw (~161 px) with the
#   1.04 release latch (TAC_ENGAGE_MAG / TAC_RELEASE_MAG below).
const JOYSTICK_RADIUS := 140.0 # = base radius (280/2): knob travel matches visual base, px in the 1920x1080 reference space
const STICK_DEADZONE := 0.14 # external tuning adopted 2026-12-13 (was 0.18): earlier response, rescale ramp keeps it smooth; ignore tiny thumb offsets so the player does not drift
const STICK_RESPONSE_EXP := 1.15 # analog curve exponent (see calibration note above)
const STICK_TAC := 1.15 # past the edge = tac sprint
const LOOK_SENS_RAD := 0.00095 # per canvas px, mouse; touch x TOUCH_AIM_GAIN. Was 0.0012 (132 deg per half-screen swipe — too hot to track, Patrick 2026-12-19); now ~104 deg hip.
const ADS_FOV_COMP := 0.72 # ADS world FOV 55 vs hip 90: tan ratio 0.52, scope sens 0.75 alone left ADS crosshair ~44% faster on screen than hip. 0.75 x 0.72 = 0.54 effective, screen-speed matched.
const SNAP_TICK_STRENGTH := 0.18 # fraction of remaining snap offset, once per physics tick (never per drag event)
const ADS_SENS_FALLBACK := 0.75 # COBRA ads_sensitivity_multiplier

# HudBuilder.cs button layout (centre-relative, 1920x1080).
const BTN_LAYOUT := {
	# Twin layout (Patrick 2026-12-22): positions/sizes measured off
	# the generated reference (2048x1152 -> 1920x1080 ref space).
	"FIRE": [Vector2(812.0, 163.0), Vector2(170.0, 170.0), true],
	"JUMP": [Vector2(620.0, 149.0), Vector2(128.0, 128.0), true],
	"ADS": [Vector2(690.0, 8.0), Vector2(132.0, 132.0), true],
	"CROUCH": [Vector2(629.0, 252.0), Vector2(110.0, 110.0), true],
	"KNIFE": [Vector2(-276.0, 468.0), Vector2(64.0, 64.0), false],
	"RLD": [Vector2(460.0, 149.0), Vector2(128.0, 128.0), false],
	"SWAP": [Vector2(872.0, -165.0), Vector2(66.0, 66.0), false],
	"NADES": [Vector2(826.0, -34.0), Vector2(128.0, 128.0), true],
	"SPRINT": [Vector2(854.0, -113.0), Vector2(64.0, 64.0), true],
	"LEAN_L": [Vector2(-648.0, -205.0), Vector2(62.0, 62.0), true],
	"LEAN_R": [Vector2(-574.0, -205.0), Vector2(62.0, 62.0), true],
	"FIRE_L": [Vector2(-620.0, 40.0), Vector2(130.0, 130.0), true],
	"PRONE": [Vector2(-712.0, 32.0), Vector2(150.0, 62.0), true],
	"THROW": [Vector2(688.0, -150.0), Vector2(84.0, 84.0), false],
	"USE": [Vector2(779.0, -160.0), Vector2(76.0, 76.0), true],
}

var movement: PlayerMovement
var combat: PlayerCombat
var viewmodel: Node # TryHardsViewmodel (optional; ADS sensitivity)
var look_sensitivity := 1.0 # Depth 2 settings: multiplies the aim gain

# Feel stream (gap #8 wiring): the settings object main hands over
# via apply_feel_settings, plus the live feel nodes. All four systems
# read from `settings` and degrade to defaults when it is null, so
# the HUD works before main applies settings (and in tests).
var settings: TryHardsSettings = null
var damage_numbers: FeelDamageNumbers = null # pooled floating numbers + crosshair pulse
var gyro_aim: FeelGyroAim = null # gyroscope aim node (mode/gain from settings)
var aim_assist := FeelAimAssist.new() # ADS-only magnet + snap (our own tunables)
var hud_layout := FeelHudLayout.new() # custom HUD layout overrides (persisted in settings)
var hud_edit_mode := false # drag-to-move HUD editing; input is swallowed while on
var _hud_buttons: Dictionary = {} # layout key -> Button (FIRE/JUMP/.../NADES)
var _edit_done_button: Button = null # "DONE — SAVE LAYOUT", only in edit mode
var _edit_toolbar: Array[Button] = [] # RESET / SIZE- / SIZE+ (Patrick 2026-12-13: reset + touch resize; wheel-only resize was desktop-only)
var _edit_selected_name := "" # last button touched in edit mode; SIZE-/+ act on it
var _edit_readout: Label = null # selected name + size% + opacity% (edit mode)
var _edit_dim: ColorRect = null # edit-mode backdrop dim
var _edit_readout_panel: Panel = null
var _edit_highlight: Panel = null # orange outline over the selected element
var _edit_drag_name := "" # layout key being dragged, "" = none
var _edit_drag_touch := -1 # touch index doing the drag (-2 = mouse)
var _edit_drag_offset := Vector2.ZERO # touch point minus button top-left, screen px

# Demo mode (headless verification): main.gd drives the stick directly.
var demo_mode := false
var demo_stick := Vector2.ZERO

var _stick := Vector2.ZERO # -1..1.15, the stick half of the frame
# Fix-all 2026-12-15 (analog unpredictable sliding/combos): tac
# sprint (the SPRINT frame bit) had NO hysteresis — it toggled on
# stick length crossing 1.15, which the thumb does with micro-jitter
# at full push. Movement slide-cancels on a FRESH sprint press, so
# jitter off/on the edge cancelled slides at random. The latch
# engages at full push and only releases well inside it, so a
# re-press is a deliberate push past the edge again.
const TAC_ENGAGE_MAG := 1.15 # raw thumb offset / radius, past the edge
const TAC_RELEASE_MAG := 1.04 # ease back inside this to release tac
var _tac_latched := false
var _stick_touch := -1 # touch index owning the stick, -1 = free
var _stick_centre := Vector2.ZERO # viewport px, exact thumb landing point
var _stick_radius_px := 140.0 # knob travel px; follows HUD-layout size
var _rebuild_pending := false # viewport resized mid-touch; rebuild when free
var hud_settings_path := TryHardsSettings.PATH # save target (tests point it at a temp file)
var _jump_held := false
var _fire_held := false
var _ads_held := false
var _grenade_held := false
var _lean_held_l := false # physical LEAN_L button down
var _lean_held_r := false # physical LEAN_R button down
var _lean_toggled := 0 # tap mode: -1 left / 0 straight / +1 right
var _fire_held_l := false # left fire button physical down
var _ads_physical := false
var _ads_on := false # resolved ADS bit (tap/hold/hybrid)
var _ads_was_on := false # ADS state when the current press began
var _ads_press_t := 0.0
var _mode_time := 0.0 # physics clock for tap/hold discrimination
const HYBRID_TAP_SECS := 0.30 # shorter press = tap, longer = hold
var _crouch_physical := false
var _crouch_held := false # mirror of _crouch_physical (tests/tools read it)
var _crouch_toggled := false
var _prone_physical := false
var _use_held := false # USE button (Phase 4 revive/plate)
var _prone_toggled := false
var _sprint_toggled := false # dedicated SPRINT button: tap on / tap off
var _pending_pressed := 0 # tap-button edges since the last tick (KNIFE/RLD/SWAP)
var _pending_look := Vector2.ZERO # radians accumulated since the last tick
# Phase 3 accel curve stroke tracking (touch/mouse look): distance
# travelled in the current stroke + last event time for speed.
var _look_stroke_px := 0.0
var _look_last_msec := -100000
const CURVE_SPEED_REF_PX_S := 900.0 # neutral thumb speed
const CURVE_DISTANCE_REF_PX := 700.0 # reference stroke travel
const CURVE_STROKE_GAP_MSEC := 250 # pause longer than this = new stroke

## Accel-curve multiplier for one look delta (Phase 3). FIXED
## (default) returns exactly 1.0 and touches no state that matters.
## dt_secs is the time since the previous look event; tests pass it
## explicitly, production measures it. Stroke distance accumulates
## across events until reset_look_stroke() / a long pause.
func accel_multiplier_for(delta_px: Vector2, dt_secs: float) -> float:
	if settings == null or settings.accel_curve == TryHardsSettings.ACCEL_FIXED:
		return 1.0
	_look_stroke_px += delta_px.length()
	var speed := delta_px.length() / maxf(dt_secs, 0.004)
	return FeelSensitivity.curve_multiplier(settings.accel_curve,
		speed / CURVE_SPEED_REF_PX_S,
		_look_stroke_px / CURVE_DISTANCE_REF_PX,
		settings.accel_strength)

func reset_look_stroke() -> void:
	_look_stroke_px = 0.0

func _on_gyro_calibrated(offset: Vector3) -> void:
	if settings != null:
		settings.gyro_calibration = offset
		settings.save(hud_settings_path)
var _pending_previewed := Vector2.ZERO # part of _pending_look already shown to the camera at render rate
var _prev_buttons := 0 # last tick's held mask, for edge derivation
var _frame_tick := 0
var _aim_touch := -1
var _aim_last := Vector2.ZERO
var _prev_r := false
var _prev_i := false # inspect key edge (Step 2)
var _prev_q := false
var _stick_base_pos := Vector2(-712.0, 185.0) # centre-relative, reference space — BOTTOM-left (Review F1: -360 was the TOP row, under the KILLS label).
var _scale := 1.0

var _aim_area: Control
var _stick_base: Control # custom stick base (HUD layout/edit target)
var _stick_knob: Control # custom stick knob
var _ammo_label: Label
var _weapon_label: Label # Round-3 F6: the current weapon name ("AK • AUTO") above the ammo counter.
var _nades_button: Button # Round-3 F5: the NADES button, so its count + spent state can be updated.
var _nades_count_label: Label # BUILD 13 Stream I: the NADES button is an icon now, so its "x1"/"x0" count lives on a small badge label in its bottom-right corner (a Button cannot show icon + text side by side and stay readable at 130 px).
var _pause_button: Button # Round-3 F2: the pause button ("II", top-right), emits pause_pressed.
var _health_label: Label
var _health_bar: ColorRect
var _stamina_bar: ColorRect # BUILD 11 (Stream A): tac-sprint stamina fill, resized in _process from movement.stamina
var _score_label: Label
var _timer_label: Label
var _objective_label: Label # Hardpoint team score / hill state (top-centre).
var _crosshair: Hitmarker # same node as _hitmarker: "+" morphs to X/star on hit
var _hitmarker: Hitmarker
var _hitmarker_timer := 0.0
var _hit_streak := 0 # consecutive hits <0.6s apart: pop escalates
var _damage_dir: DamageDirectionIndicator # red arcs toward attackers (multi-arc)
var _damage_dir_angle := 0.0 # latest screen angle, 0 = attacker ahead
var last_haptic_ms := 0 # last vibration length fired (tests/diagnostics)
var _haptic_cooldown := 0.0 # throttle: auto fire must not buzz solid
var _match_hint: Label # Round-3 F3: the opening cue ("PUSH THE LEFT STICK TO MOVE..."), shown at match start and faded out after 4 s.
var _match_hint_timer := 0.0
var minimap: Minimap # radar top-left, HUD-editor movable (MINIMAP key); main feeds actors/reveals/pings.
var kill_feed: KillFeed # UI stream: the kill feed (top-left, under the score). Fed by the MatchController's kill_feed signal (via kill_feed_add) — the single feed source.
var reward_hud: RewardHud # Wave 3: medal banner / announcer / score popups / streak pill. Fed by main from RewardLayer signals.
var scoreboard: Scoreboard # Wave 3: in-match standings overlay (SCORE button, top-right).
var _scoreboard_button: Button
var effects: EffectsManager = null # set by main.gd; kill-confirm banner on a confirmed kill.
var _damage_flash: ColorRect
var _armor_bar: ColorRect
var _ammo_plate: HudPlate
var _objective_plate: HudPlate
var _armor_label: Label
var _downed_label: Label
var _lowhp_vignette: TextureRect
var _suppression_vignette: TextureRect # Phase 5 grey edge wash
var _suppression_wash: ColorRect # Phase 5 blur-lite centre wash
var _flash_whiteout: ColorRect # Phase 6 flash whiteout
var _stun_vignette: TextureRect # Phase 6 stun slate edges
var _cook_track: ColorRect # Phase 6 fuse bar track
var _cook_fill: ColorRect
var _cook_label: Label
var _equipment_label: Label
var _reserve_label: Label # twin "/120" reserve count
var _location_label: Label # twin map name right of minimap (2 lines)
var _location_under_label: Label # twin map name under minimap
var _ping_label: Label # twin "Ping 28" bottom-left corner
var _compass: CompassStrip
var _alive_count := -1 # person count (main feeds); -1 = deaths fallback
var _map_name := "Container Yard"
var _ping_ms := -1
var _pickup_label: Label # weapon pickup prompt (Patrick 2026-12-21)
var _pickup_list: PickupList # WZ nearby-loot menu (Patrick 2026-12-21)
var _heartbeat_left := 0.0
var _lowhp_t := 0.0
## HUD context throttle (perf-cpu-dec23): revive/pickup scans are
## get_nodes_in_group allocations (pickup list = 3 groups + sort +
## dictionaries) and ran EVERY _process frame. Context prompts at
## 10 Hz are indistinguishable; bars/pulses stay per-frame.
var _context_acc := 1.0 # first scan immediate
var _context_revive_near := false
var _context_drop: WeaponPickup = null
static var perf_context_scans := 0 # probe: context scan rounds
var _last_armor_text := ""
var _last_equipment_text := ""
var _last_lowhp_amount := -1.0
var _last_health := -1.0 # -1 = unknown (first reading sets it, no flash)
var _hud_root: Control

func _ready() -> void:
	# Round-3 F2: the HUD must keep processing while the tree is
	# paused, or the pause button (and the RESUME path through it)
	# would be dead. Look input is guarded by get_tree().paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Input producer ticks before the simulation (default 0) so the
	# frame built this tick is the frame consumed this tick.
	process_physics_priority = -10
	layer = 10
	_build_hud()
	# Feel stream: the damage-numbers layer (above the HUD, below the
	# settings panel) and the gyro node live on the TouchUI itself, not
	# in _hud_root, so a HUD rebuild never destroys them.
	damage_numbers = FeelDamageNumbers.new()
	damage_numbers.name = "DamageNumbers"
	add_child(damage_numbers)
	gyro_aim = FeelGyroAim.new()
	gyro_aim.name = "GyroAim"
	add_child(gyro_aim)
	# Phone fix (2026-12-04): the HUD is laid out from the viewport
	# size at _ready time, and a phone's window size can still be
	# settling then. If the size changes after startup, re-lay the
	# HUD out from the live size instead of leaving it off-screen.
	get_viewport().size_changed.connect(_on_viewport_size_changed)

func rebuild_hud() -> void:
	# Phone fix (2026-12-04): the HUD is laid out once in _ready,
	# from the viewport size at that moment. On a phone the window
	# size can still be settling then, so the layout can land
	# off-screen and the controls never show — while the menu (centre
	# anchors) still works. Rebuilding at PLAY lays it out from the
	# live size. The stick state resets too, so a touch cannot get
	# stuck across the rebuild.
	if _hud_root != null:
		_hud_root.free()
		_hud_root = null
	_stick = Vector2.ZERO
	_aim_touch = -1
	_aim_last = Vector2.ZERO
	# Fix-all 2026-12-15: held-button state must die with the freed
	# buttons. Their button_up can never fire, so a FIRE/JUMP/ADS
	# held across a rebuild (viewport resize, settings apply) stayed
	# held forever — firing/jumping with no finger down.
	_fire_held = false
	_jump_held = false
	_ads_held = false
	_grenade_held = false
	_lean_held_l = false
	_lean_held_r = false
	_fire_held_l = false
	_ads_physical = false
	_ads_on = false
	_crouch_physical = false
	_crouch_held = false
	_crouch_toggled = false
	_prone_physical = false
	_prone_toggled = false
	_use_held = false
	_pending_pressed = 0
	_pending_look = Vector2.ZERO
	_pending_previewed = Vector2.ZERO
	_tac_latched = false
	_stick_touch = -1
	_edit_drag_name = ""
	_edit_drag_touch = -1
	_rebuild_pending = false
	_build_hud()

## Pure stick mapping (screen-space normalised offset -> move vector).
## Up = forward (+y), right = +x, deadzone rescaled, tac past 1.15.
static func stick_vector(local: Vector2, deadzone: float = STICK_DEADZONE) -> Vector2:
	var mag := local.length()
	if mag < deadzone:
		return Vector2.ZERO
	# Deadzone remap: inverse_lerp gives 0 at the deadzone edge and
	# 1 at full deflection, so speed ramps smoothly with no jump.
	# The response exponent then softens low/mid stick (finer
	# analog control) without moving either endpoint.
	var t := pow(clampf(inverse_lerp(deadzone, 1.0, mag), 0.0, 1.0),
		STICK_RESPONSE_EXP)
	if mag > STICK_TAC:
		t = STICK_TAC + 0.01
	var dir := local / mag
	# Diagonal clamp: direction is normalised before scaling, so a
	# diagonal thumb is never faster than a straight one (the only
	# length past 1.0 is the deliberate past-edge tac allowance).
	return (Vector2(dir.x, -dir.y) * t).limit_length(STICK_TAC + 0.01)

## Any finger currently owning a control? Rebuilding then frees the
## control under that finger: the stick touch is lost (new joystick
## never saw the press) and held buttons stick on. is_pressed was
## the old guard — it reads false inside the deadzone while the
## finger is still down, so rebuilds still landed mid-touch.
func _any_touch_held() -> bool:
	return _aim_touch != -1 or _edit_drag_touch != -1 \
		or _fire_held or _jump_held or _crouch_physical or _ads_physical \
		or _grenade_held or _lean_held_l or _lean_held_r or _fire_held_l or _prone_physical \
		or _stick_touch != -1

func _on_viewport_size_changed() -> void:
	# Keep the layout honest if the window size settles or changes
	# after startup (gesture bar, split-screen). Only while the HUD
	# is up — rebuilding in the menu would fight the menu's layout.
	if not visible:
		return
	if _any_touch_held():
		_rebuild_pending = true # applied in _physics_process once free
	else:
		rebuild_hud()

## Hitmarker (one-frame hit feedback, Ask 12): visible for 0.12 s after
## a confirmed hit, red on a kill. Damage flash (Pass 3): fades out
## over ~0.35 s after a hit on the player.
func _process(delta: float) -> void:
	# Render-rate look preview: show accumulated drag to the camera
	# spring now instead of waiting for the next physics tick (at
	# low FPS / capped physics steps that wait is the choppiness).
	# The InputFrame still carries the full look for the sim;
	# PlayerMovement subtracts the previewed part so nothing
	# double-applies.
	if movement != null and not get_tree().paused and not hud_edit_mode:
		var fresh: Vector2 = _pending_look - _pending_previewed
		if fresh != Vector2.ZERO and movement.has_method("add_look_preview"):
			movement.add_look_preview(fresh)
			_pending_previewed = _pending_look
	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if _hitmarker != null:
			# Pop decays back to 1.0 instead of snapping off at full size.
			_hitmarker.scale = _hitmarker.scale.move_toward(Vector2.ONE, delta * 2.5) # survives a 15fps frame
		if _hitmarker_timer <= 0.0 and _hitmarker != null:
			_hit_streak = 0
			# Settle back to the "+" crosshair (never hides: it IS
			# the crosshair; ADS hides it via cod_vm_variant).
			_hitmarker.clear_hit()
			_hitmarker.scale = Vector2.ONE
	# Damage arcs track the live camera yaw so they stay glued to
	# their attacker while the player turns (WZ feel pass). Only
	# while an arc is up (<=0.9 s per hit), one call a frame.
	_update_damage_dir_facing()
	if _match_hint_timer > 0.0:
		_match_hint_timer -= delta
		if _match_hint_timer <= 0.0 and _match_hint != null:
			_match_hint.visible = false
	if _damage_flash != null and _damage_flash.color.a > 0.0:
		var c := _damage_flash.color
		c.a = maxf(0.0, c.a - delta / 0.35 * 0.28)
		_damage_flash.color = c
	if _haptic_cooldown > 0.0:
		_haptic_cooldown -= delta
	# Bloom crosshair: the "+" gap tracks live spread+bloom so hip
	# spray accuracy is readable (Blood Strike/CODM mechanism).
	# ADS hides the crosshair, so this only matters at hip.
	if _crosshair != null and combat != null and not combat.is_ads:
		_crosshair.set_bloom_px(combat.current_spread_deg() * 9.4 * _scale)
	if _compass != null and movement != null:
		_compass.set_heading(-rad_to_deg(movement.camera_yaw()))
	# Tac-sprint stamina bar (BUILD 11, Stream A): the fill tracks
	# movement.stamina 0..1. # Ice-white while tac sprint is available (no amber/yellow),
	# red below the 0.5 lockout-release line — the pool must refill
	# past half before tac sprint engages again.
	_tick_low_hp(delta)
	_tick_suppression_overlay()
	_tick_equipment_overlay()
	if _stamina_bar != null and movement != null:
		var frac: float = clampf(movement.stamina, 0.0, 1.0)
		# B2: only touch the Control when the bar visibly changes
		# (size/color writes queue a canvas redraw every frame).
		var bar_w := HEALTH_BAR_W * _scale * frac
		if absf(bar_w - _stamina_bar.size.x) > 0.5:
			_stamina_bar.size.x = bar_w
		var bar_col := Color(0.72, 0.94, 1.0) if frac >= GameConfig.TAC_STAMINA_LOCKOUT_RELEASE else Color(0.95, 0.22, 0.16)
		if _stamina_bar.color != bar_col:
			_stamina_bar.color = bar_col

## Low-HP feedback (Phase 4): below 35 HP (or downed) the screen
## desaturates, a dark-red vignette pulses, and a heartbeat plays
## faster as HP falls. Above the threshold everything restores.
## Also refreshes armour bar / downed banner / USE visibility.
func _tick_low_hp(delta: float) -> void:
	_lowhp_t += delta
	if combat == null:
		return
	_context_acc += delta
	var context_due := _context_acc >= 0.1
	if context_due:
		_context_acc = 0.0
		perf_context_scans += 1
		_context_revive_near = not combat.is_downed \
			and combat.revive_candidate() != null
		_context_drop = combat.weapon_pickup_candidate() \
			if not combat.is_dead else null
	# Armour + plates HUD (label text only on change: a text write
	# re-runs label layout/shaping every frame).
	if _armor_bar != null:
		_armor_bar.visible = true # twin armour segments always read
		var armor_w := HEALTH_BAR_W * _scale * clampf(combat.armor / PlayerCombat.MAX_ARMOR, 0.0, 1.0)
		if absf(armor_w - _armor_bar.size.x) > 0.5:
			_armor_bar.size.x = armor_w
	if _armor_label != null:
		_armor_label.visible = true
		var armor_text := "%d" % combat.plates_carried
		if armor_text != _last_armor_text:
			_last_armor_text = armor_text
			_armor_label.text = armor_text
	# Downed banner + revive prompt.
	if _downed_label != null:
		if combat.is_downed:
			_downed_label.visible = true
			var downed_text := "DOWNED - BLEEDING OUT %ds" % int(ceil(combat.bleed_left))
			if _downed_label.text != downed_text:
				_downed_label.text = downed_text
		elif _context_revive_near:
			_downed_label.visible = true
			var revive_text := "HOLD USE TO REVIVE %d%%" % int(combat.revive_progress * 100.0)
			if _downed_label.text != revive_text:
				_downed_label.text = revive_text
		else:
			_downed_label.visible = false
	# LAN revive heartbeat while USE held near a downed teammate.
	if _use_held:
		var patient := _lan_downed_nearby()
		if patient != null:
			var net := get_tree().get_first_node_in_group("tryhards_net_manager")
			if net != null:
				net.request_revive_hold(patient.peer_id)
	# WZ pickup list menu: nearby gun/ammo/armour/equipment,
	# nearest first, tap a row to claim that exact drop. The old
	# single prompt stays as fallback only if the list is empty.
	if _pickup_list != null and context_due:
		_pickup_list.refresh(combat)
	if _pickup_label != null:
		var drop: WeaponPickup = _context_drop \
			if _context_drop != null and is_instance_valid(_context_drop) else null
		_pickup_label.visible = drop != null \
			and (_pickup_list == null or not _pickup_list.visible)
		if drop != null and _pickup_label.text != drop.prompt_text():
			_pickup_label.text = drop.prompt_text()
	# USE button follows context (revive target appearing etc).
	var use_btn: Button = _hud_buttons.get("USE")
	if use_btn != null and not hud_edit_mode:
		use_btn.visible = _use_button_wanted()
	# Low-HP pulse/desat/heartbeat.
	var frac := clampf(combat.health / GameConfig.MAX_HEALTH, 0.0, 1.0)
	var amount := 0.0
	if combat.is_downed:
		amount = 1.0
	elif not combat.is_dead and frac < 0.35:
		amount = 1.0 - frac / 0.35
	if absf(amount - _last_lowhp_amount) > 0.001:
		_last_lowhp_amount = amount
		GraphicsAAA.set_low_hp_desaturation(amount * 0.85)
	if _lowhp_vignette != null:
		var pulse := 0.65 + 0.35 * sin(_lowhp_t * lerpf(4.0, 9.0, amount))
		var alpha := amount * 0.75 * pulse
		if absf(alpha - _lowhp_vignette.modulate.a) > 0.002:
			_lowhp_vignette.modulate = Color(1, 1, 1, alpha)
	if amount > 0.0 and not combat.is_dead:
		_heartbeat_left -= delta
		if _heartbeat_left <= 0.0:
			AudioManager.play_heartbeat(amount)
			_heartbeat_left = lerpf(1.05, 0.55, amount)
	else:
		_heartbeat_left = 0.0

## Suppression overlay alpha from combat state (Phase 5).
func _tick_suppression_overlay() -> void:
	var amount := 0.0
	if combat != null and not combat.is_dead:
		amount = clampf(combat.suppression, 0.0, 1.0)
	if _suppression_vignette != null \
			and absf(amount * 0.85 - _suppression_vignette.modulate.a) > 0.002:
		_suppression_vignette.modulate = Color(0.30, 0.33, 0.38, amount * 0.85)
	if _suppression_wash != null \
			and absf(amount * 0.10 - _suppression_wash.color.a) > 0.002:
		_suppression_wash.color = Color(0.45, 0.48, 0.52, amount * 0.10)

## Flash whiteout / stun vignette / cook fuse bar / equipment
## readout from combat state (Phase 6).
func _tick_equipment_overlay() -> void:
	if combat == null:
		return
	if _flash_whiteout != null \
			and absf(combat.flash_alpha() - _flash_whiteout.color.a) > 0.002:
		_flash_whiteout.color = Color(1, 1, 1, combat.flash_alpha())
	if _stun_vignette != null \
			and absf(combat.stun_strength() * 0.8 - _stun_vignette.modulate.a) > 0.002:
		_stun_vignette.modulate = Color(0.20, 0.28, 0.45,
			combat.stun_strength() * 0.8)
	if _equipment_label != null:
		var equipment_text := combat.equipment_name().capitalize()
		if equipment_text != _last_equipment_text:
			_last_equipment_text = equipment_text
			_equipment_label.text = equipment_text
	var cooking := combat.cooking
	if _cook_track != null:
		_cook_track.visible = cooking
	if _cook_fill != null:
		_cook_fill.visible = cooking
		if cooking:
			var left := 1.0 - combat.cook_frac()
			_cook_fill.size.x = 256.0 * _scale * left
			_cook_fill.color = Color(1.0, lerpf(0.08, 0.45, left), 0.08)
	if _cook_label != null:
		_cook_label.visible = cooking
		if cooking:
			var fuse_left := Grenade.fuse_for_kind(combat.equipment_kind) \
				- combat.cook_elapsed
			_cook_label.text = "COOKING %s  %.1fs" % [combat.equipment_name(), fuse_left]

func _scale_factor() -> float:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	return maxf(vp.y / 1080.0, 0.25)

func _to_screen(ref_pos: Vector2) -> Vector2:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	return Vector2(vp.x / 2.0 + ref_pos.x * _scale, vp.y / 2.0 + ref_pos.y * _scale)

## Apply the HUD-layout JOYSTICK rect to our custom stick: home
## centre (from _stick_base_pos), base/knob size, opacity, and knob
## travel radius (resizing the stick scales its travel with it).
## Called at build and live from the HUD editor.
func _apply_stick_layout(joy_size: Vector2, opacity: float) -> void:
	if _stick_base == null or _stick_knob == null:
		return
	_stick_radius_px = JOYSTICK_RADIUS * _scale * (joy_size.x / 280.0)
	_stick_base.size = joy_size * _scale
	_stick_base.position = _to_screen(_stick_base_pos) - _stick_base.size / 2.0
	_stick_base.modulate = Color(1, 1, 1, opacity)
	_stick_knob.size = Vector2(118.0, 118.0) # twin white knob ~120 ref px at default base * _scale * (joy_size.x / 280.0)
	_stick_knob.position = (_stick_base.size - _stick_knob.size) / 2.0

## Tac-sprint latch with hysteresis (pure, testable): engage past
## the edge, release only well inside it. Without this, thumb
## jitter at the edge toggled the SPRINT bit every few frames and
## movement read each re-engage as a fresh sprint press — which
## slide-cancels. See _tac_latched. Input is the raw thumb offset
## magnitude (1.0 = base edge, 1.15 = tac edge).
static func tac_latch(prev: bool, local_mag: float) -> bool:
	if prev:
		return local_mag >= TAC_RELEASE_MAG
	return local_mag >= TAC_ENGAGE_MAG

## Gate the stick off in menu / HUD edit / demo / pause and reset
## it on the way out: a finger lifted while gated never delivers
## its release, so without this the touch index stayed claimed and
## the stick ghost-moved on re-enable (pause/settings fix). Aim
## gets the same reset — a stranded _aim_touch blocked every
## later aim press until that index happened to be reused.
func _gate_stick() -> void:
	var active := visible and not hud_edit_mode and not demo_mode \
		and not get_tree().paused
	if not active:
		if _stick_touch != -1:
			_end_stick()
		_aim_touch = -1

# --- Joystick: follow-thumb, base recentres on first touch ---
## One place begins a stick touch: the base control's gui_input AND
## the AimArea both call this, so a thumb landing anywhere in the
## left half moves the player — not only a tap on the 280 px base.
## The base recentres where the thumb lands, clamped on-screen so
## it never covers the buttons; the math centre is the exact thumb
## point (clamping it gave a phantom offset — player moved before
## the thumb dragged, in a direction the thumb never chose).
func _begin_stick(screen_pos: Vector2, index: int) -> void:
	if _stick_touch != -1 or hud_edit_mode or demo_mode \
			or get_tree().paused or not visible:
		return
	if _is_on_hud_button(screen_pos):
		return # a button customised into the left half stays tappable
	var joy_mode: int = settings.joystick_mode if settings != null else TryHardsSettings.JOY_FLOATING
	if joy_mode == TryHardsSettings.JOY_FIXED:
		# Fixed stick: only a press on/near the home base grabs it;
		# the centre never moves from home.
		var home := _to_screen(_stick_base_pos)
		if screen_pos.distance_to(home) > _stick_base.size.x * 0.75:
			return
		_stick_touch = index
		_stick_centre = home
		_stick = Vector2.ZERO
		_tac_latched = false
		_update_stick(screen_pos)
		return
	_stick_touch = index
	_stick_centre = screen_pos
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var vis := Vector2(clampf(screen_pos.x, _stick_base.size.x / 2.0, vp.x / 2.0),
		clampf(screen_pos.y, _stick_base.size.y / 2.0, vp.y - _stick_base.size.y / 2.0))
	_stick_base.position = vis - _stick_base.size / 2.0
	_stick = Vector2.ZERO
	_tac_latched = false
	_stick_knob.position = (_stick_base.size - _stick_knob.size) / 2.0

func _end_stick() -> void:
	_stick_touch = -1
	_stick = Vector2.ZERO
	_tac_latched = false
	if _stick_base != null and _stick_knob != null:
		_stick_knob.position = (_stick_base.size - _stick_knob.size) / 2.0
		# Follow stick returns to its layout home on release;
		# floating (default) stays where it landed, as before.
		if settings != null and settings.joystick_mode == TryHardsSettings.JOY_FOLLOW:
			var rect: Dictionary = hud_layout.button_rect("JOYSTICK")
			_apply_stick_layout(rect["size"], float(rect["opacity"]))

## Multi-touch routing (2026-12-15): the stick and aim own
## INDEPENDENT touch indices, claimed by screen half in either
## landing order. Every handler (AimArea, stick base, and _input
## for fingers ending over buttons) funnels drags/releases
## through these two helpers, so a finger always drives/frees
## exactly its own control wherever it ends up. Returns true when
## the index was claimed (the event is ours).
func _drag_touch(index: int, viewport_pos: Vector2) -> bool:
	if index != -1 and index == _stick_touch:
		_update_stick(viewport_pos)
		return true
	if index != -1 and index == _aim_touch:
		_apply_aim_delta(viewport_pos - _aim_last)
		_aim_last = viewport_pos
		return true
	return false

func _release_touch(index: int) -> bool:
	if index != -1 and index == _stick_touch:
		_end_stick()
		return true
	if index != -1 and index == _aim_touch:
		_aim_touch = -1
		reset_look_stroke() # finger up: next swipe is a fresh stroke
		return true
	return false

func _on_stick_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			# A press on the base is a stick press even while aim
			# is held; a second press while the stick is held is
			# ignored (never becomes aim).
			if _stick_touch == -1 and touch.index != _aim_touch \
					and not hud_edit_mode and not get_tree().paused:
				_begin_stick(_base_local_to_viewport(touch.position), touch.index)
		else:
			# Releases are never gated: an aim finger ending over
			# the base frees aim, the stick finger frees the stick.
			_release_touch(touch.index)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if hud_edit_mode or get_tree().paused:
			if drag.index == _aim_touch:
				_aim_last = _base_local_to_viewport(drag.position)
			return
		_drag_touch(drag.index, _base_local_to_viewport(drag.position))

# gui_input positions are LOCAL to the receiving control, but
# _begin_stick/_update_stick work in viewport space (the base's
# centre is a viewport point). The AimArea handler is already
# viewport space (full-rect at the origin); the base handler was fed
# its local positions raw, so a thumb landing ON the base recentred
# it to a clamped corner and every drag computed from the wrong
# origin — the stick did not follow the drag direction (BUILD 13).
# Coordinate spaces (verified headless at 960x540 / 2560x1080
# windows, stretch canvas_items + aspect expand): the viewport
# applies the stretch transform BEFORE delivering _input/gui_input,
# so event positions, get_global_rect() and get_visible_rect() are
# all in canvas space — applying get_global_transform_with_canvas
# or the stretch transform again would double-transform. The one
# real flaw in rect.position + local was ignoring the base's own
# scale/rotation; the global transform handles both and reduces to
# the old sum for the unscaled base we ship.
func _base_local_to_viewport(base_local: Vector2) -> Vector2:
	return _stick_base.get_global_transform() * base_local

func _deadzone() -> float:
	return settings.stick_deadzone if settings != null else STICK_DEADZONE

func _update_stick(screen_pos: Vector2) -> void:
	var local: Vector2 = (screen_pos - _stick_centre) / _stick_radius_px
	var mag: float = local.length()
	# Follow stick: past the tac edge the base chases the thumb,
	# keeping deflection pinned at tac instead of stretching.
	if settings != null and settings.joystick_mode == TryHardsSettings.JOY_FOLLOW \
			and mag > STICK_TAC:
		_stick_centre = screen_pos - local.normalized() * STICK_TAC * _stick_radius_px
		var vp: Vector2 = get_viewport().get_visible_rect().size
		var vis := Vector2(clampf(_stick_centre.x, _stick_base.size.x / 2.0, vp.x / 2.0),
			clampf(_stick_centre.y, _stick_base.size.y / 2.0, vp.y - _stick_base.size.y / 2.0))
		_stick_base.position = vis - _stick_base.size / 2.0
		local = (screen_pos - _stick_centre) / _stick_radius_px
		mag = local.length()
	_tac_latched = tac_latch(_tac_latched, mag)
	if mag < _deadzone():
		_stick = Vector2.ZERO
		_stick_knob.position = (_stick_base.size - _stick_knob.size) / 2.0
		return
	if mag > STICK_TAC:
		# Past the edge = tac sprint. Clamp a hair PAST the edge
		# (not exactly on it): normalized() in float32 can land the
		# clamped magnitude 1 ulp below 1.15, and the feed's >= then
		# reads it as "not tac". 1.16 vs 1.15 is invisible
		# downstream: wish_mag clamps to 1.0 in PlayerMovement.
		local = local.normalized() * (STICK_TAC + 0.01)
	# Screen y is down; stick up = forward. Deadzone rescale: speed
	# ramps smoothly 0->1 from deadzone edge to full deflection, so
	# direction is exactly the thumb direction at every magnitude.
	_stick = stick_vector(local, _deadzone())
	if _tac_latched and _stick != Vector2.ZERO:
		# Hold tac through the hysteresis band: direction follows
		# the thumb, magnitude stays past the edge until release.
		_stick = _stick.normalized() * (STICK_TAC + 0.01)
	elif not _tac_latched:
		_stick = _stick.limit_length(1.0)
	var knob_local: Vector2 = local * _stick_radius_px
	knob_local = knob_local.limit_length(_stick_radius_px)
	_stick_knob.position = (_stick_base.size - _stick_knob.size) / 2.0 + knob_local

func _build_hud() -> void:
	_scale = _scale_factor()
	_hud_buttons.clear()
	_nades_count_label = null
	_edit_done_button = null
	_edit_toolbar.clear()
	_edit_readout = null
	_edit_highlight = null
	_edit_dim = null
	_edit_readout_panel = null
	_hud_root = Control.new()
	_hud_root.name = "HudRoot"
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_root)

	# Aim area FIRST (bottom of the draw order).
	_aim_area = Control.new()
	_aim_area.name = "AimArea"
	_aim_area.set_anchors_preset(Control.PRESET_FULL_RECT)
	_aim_area.gui_input.connect(_on_aim_gui_input)
	_hud_root.add_child(_aim_area)

	# Crosshair + hit star are ONE centre element (Patrick
	# 2026-12-22): idle "+" ticks, on hit four diagonal star ticks
	# radiate around the same centre. Named "Crosshair" so the ADS
	# hide (cod_vm_variant) still works.
	_crosshair = Hitmarker.new()
	_crosshair.name = "Crosshair"
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.position = -_crosshair.size / 2.0
	_hud_root.add_child(_crosshair)
	_hitmarker = _crosshair

	_damage_dir = DamageDirectionIndicator.new()
	_damage_dir.name = "DamageDirection"
	_damage_dir.ui_scale = _scale
	_hud_root.add_child(_damage_dir)

	_damage_flash = ColorRect.new()
	_damage_flash.name = "DamageFlash"
	_damage_flash.color = Color(0.8, 0.05, 0.05, 0.0)
	_damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_damage_flash)
	_lowhp_vignette = TextureRect.new()
	_lowhp_vignette.name = "LowHpVignette"
	_lowhp_vignette.texture = _make_vignette_texture()
	_lowhp_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lowhp_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_lowhp_vignette.modulate = Color(1, 1, 1, 0)
	_lowhp_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_lowhp_vignette)
	_suppression_wash = ColorRect.new()
	_suppression_wash.name = "SuppressionWash"
	_suppression_wash.color = Color(0.45, 0.48, 0.52, 0.0)
	_suppression_wash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_suppression_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_suppression_wash)
	_suppression_vignette = TextureRect.new()
	_suppression_vignette.name = "SuppressionVignette"
	_suppression_vignette.texture = _make_vignette_texture()
	_suppression_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_suppression_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_suppression_vignette.modulate = Color(0.30, 0.33, 0.38, 0.0)
	_suppression_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_suppression_vignette)
	_stun_vignette = TextureRect.new()
	_stun_vignette.name = "StunVignette"
	_stun_vignette.texture = _make_vignette_texture()
	_stun_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stun_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_stun_vignette.modulate = Color(0.20, 0.28, 0.45, 0.0)
	_stun_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_stun_vignette)
	_flash_whiteout = ColorRect.new()
	_flash_whiteout.name = "FlashWhiteout"
	_flash_whiteout.color = Color(1, 1, 1, 0)
	_flash_whiteout.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_whiteout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_flash_whiteout)

	_match_hint = _make_label("PUSH THE LEFT STICK TO MOVE  •  TAP SPRINT: SPRINT ON/OFF\nSTICK TO EDGE = SPRINT  •  PAST EDGE = TAC SPRINT\nSLIDE: TAP CROUCH WHILE RUNNING  •  DIVE: TRIPLE-TAP JUMP", Vector2(-700.0, 100.0), Vector2(1400.0, 130.0), 28)
	_match_hint.name = "MatchHint"
	_match_hint.visible = false

	# --- Twin top-left: circular minimap + location text ---
	var mm_rect: Dictionary = hud_layout.button_rect("MINIMAP")
	minimap = Minimap.new()
	minimap.name = "Minimap"
	minimap.position = _to_screen(mm_rect["pos"]) - (mm_rect["size"] as Vector2) * _scale / 2.0
	minimap.size = (mm_rect["size"] as Vector2) * _scale
	minimap.modulate = Color(1, 1, 1, float(mm_rect["opacity"]))
	if settings != null:
		minimap.rotate_with_player = settings.minimap_rotate
	_hud_root.add_child(minimap)
	_location_label = _make_label("Try Hards\n" + _map_name,
		Vector2(-632.0, -502.0), Vector2(320.0, 68.0), 26)
	_location_label.name = "LocationLabel"
	_location_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_location_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# Speaker/ping button under the minimap + location name beside it.
	var ping_rect: Dictionary = hud_layout.button_rect("PING")
	var ping_btn := _make_button("PING", ping_rect["pos"], ping_rect["size"], Color(0, 0, 0, 0), false)
	ping_btn.modulate = Color(1, 1, 1, float(ping_rect["opacity"]))
	_hud_buttons["PING"] = ping_btn
	ping_btn.button_down.connect(func() -> void:
		if not hud_edit_mode and not get_tree().paused:
			ping_pressed.emit())
	_location_under_label = _make_label(_map_name,
		Vector2(-818.0, -222.0), Vector2(320.0, 36.0), 26)
	_location_under_label.name = "LocationUnderLabel"
	_location_under_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	# --- Twin top-centre compass ---
	_compass = CompassStrip.new()
	_compass.name = "Compass"
	_compass.font = DISPLAY_FONT_MEDIUM
	_compass.ui_scale = _scale
	_compass.position = _to_screen(Vector2(-390.0, -522.0))
	_compass.size = Vector2(780.0, 58.0) * _scale
	_hud_root.add_child(_compass)

	# Objective line (team modes): plain text under the compass.
	_objective_plate = _add_plate(Vector2(-466.0, -452.0), Vector2(820.0, 40.0), COL_ORANGE, 0)
	_objective_plate.visible = false
	_objective_label = _make_label("", Vector2(-406.0, -452.0), Vector2(700.0, 40.0), 28)
	_objective_label.name = "ObjectiveLabel"
	_objective_label.visible = false

	# --- Twin top-right: gear (pause) + menu (scoreboard) + eye ---
	_pause_button = _make_button("II", Vector2(826.0, -488.0), Vector2(58.0, 58.0), Color(0, 0, 0, 0), false)
	_pause_button.pressed.connect(func() -> void:
		pause_pressed.emit())
	_scoreboard_button = _make_button("SCORE", Vector2(886.0, -488.0), Vector2(58.0, 58.0), Color(0, 0, 0, 0), false)
	_scoreboard_button.button_down.connect(func() -> void:
		if not hud_edit_mode and not get_tree().paused:
			scoreboard_pressed.emit())
	var insp_button := _make_button("INSP", Vector2(886.0, -436.0), Vector2(58.0, 44.0), Color(0, 0, 0, 0), false)
	insp_button.pressed.connect(func() -> void:
		_pending_pressed |= InputFrame.Btn.INSPECT)

	# Kill feed: plain right-aligned text under the icons.
	kill_feed = KillFeed.new()
	kill_feed.name = "KillFeed"
	kill_feed.position = _to_screen(Vector2(300.0, -432.0))
	kill_feed.size = Vector2(592.0, 170.0) * _scale
	kill_feed.setup(_scale)
	_hud_root.add_child(kill_feed)

	# Counts row: person icon + alive, skull icon + kills; timer
	# small underneath (reference has no timer; kept functional).
	_add_icon("person", Vector2(760.0, -308.0), Vector2(38.0, 38.0))
	_add_icon("skull", Vector2(840.0, -308.0), Vector2(38.0, 38.0))
	_score_label = _make_label("0        0", Vector2(686.0, -328.0), Vector2(196.0, 40.0), 32)
	_score_label.name = "ScoreLabel"
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_timer_label = _make_label("5:00", Vector2(762.0, -288.0), Vector2(120.0, 30.0), 24)
	_timer_label.name = "TimerLabel"
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_timer_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))

	# Reward layer HUD (medal/announcer/popups/streak pill).
	reward_hud = RewardHud.new()
	reward_hud.name = "RewardHud"
	reward_hud.setup(_scale)
	reward_hud.streak_pill_tapped.connect(func() -> void:
		if not hud_edit_mode and not get_tree().paused:
			streak_pill_pressed.emit())
	_hud_root.add_child(reward_hud)
	scoreboard = Scoreboard.new()
	scoreboard.name = "Scoreboard"
	scoreboard.setup(_scale)
	_hud_root.add_child(scoreboard)

	# --- Twin bottom-left vitals ---
	# person icon + orange segmented health + "100"
	_add_icon("person", Vector2(-883.0, 410.0), Vector2(36.0, 36.0))
	_add_icon("shield", Vector2(-883.0, 437.0), Vector2(34.0, 34.0))
	var health_track := ColorRect.new()
	health_track.name = "HealthTrack"
	health_track.color = Color(0.02, 0.03, 0.04, 0.45)
	health_track.position = _to_screen(Vector2(-857.0, 398.0))
	health_track.size = Vector2(HEALTH_BAR_W, 23.0) * _scale
	health_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(health_track)
	_health_bar = ColorRect.new()
	_health_bar.name = "HealthBar"
	_health_bar.color = COL_ORANGE
	_health_bar.position = _to_screen(Vector2(-857.0, 398.0))
	_health_bar.size = Vector2(HEALTH_BAR_W, 23.0) * _scale
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_health_bar)
	_add_segment_ticks(Vector2(-857.0, 398.0), Vector2(HEALTH_BAR_W, 23.0), 12)
	_health_label = _make_label("100", Vector2(-618.0, 392.0), Vector2(84.0, 40.0), 34)
	_health_label.name = "HealthLabel"
	_health_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	# shield icon + white segmented armour bar
	var armor_track := ColorRect.new()
	armor_track.name = "ArmorTrack"
	armor_track.color = Color(0.02, 0.03, 0.04, 0.45)
	armor_track.position = _to_screen(Vector2(-857.0, 428.0))
	armor_track.size = Vector2(HEALTH_BAR_W, 19.0) * _scale
	armor_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(armor_track)
	_armor_bar = ColorRect.new()
	_armor_bar.name = "ArmorBar"
	_armor_bar.color = Color(0.97, 0.98, 0.99)
	_armor_bar.position = _to_screen(Vector2(-857.0, 428.0))
	_armor_bar.size = Vector2(0.0, 19.0) * _scale
	_armor_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_armor_bar)
	_add_segment_ticks(Vector2(-857.0, 428.0), Vector2(HEALTH_BAR_W, 19.0), 10)
	# Tac stamina: slim ice line under the armour track.
	var stamina_track := ColorRect.new()
	stamina_track.name = "StaminaTrack"
	stamina_track.color = Color(1, 1, 1, 0.14)
	stamina_track.position = _to_screen(Vector2(-857.0, 450.0))
	stamina_track.size = Vector2(HEALTH_BAR_W, 4.0) * _scale
	stamina_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(stamina_track)
	_stamina_bar = ColorRect.new()
	_stamina_bar.name = "StaminaBar"
	_stamina_bar.color = Color(0.72, 0.94, 1.0)
	_stamina_bar.position = _to_screen(Vector2(-857.0, 450.0))
	_stamina_bar.size = Vector2(HEALTH_BAR_W, 4.0) * _scale
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_stamina_bar)
	# backpack row: icon, plates count, plus-in-circle, tactical name
	_add_icon("backpack", Vector2(-883.0, 473.0), Vector2(36.0, 36.0))
	_armor_label = _make_label("0", Vector2(-852.0, 456.0), Vector2(44.0, 36.0), 30)
	_armor_label.name = "ArmorLabel"
	_armor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_add_icon("plus_circle", Vector2(-786.0, 473.0), Vector2(38.0, 38.0))
	_equipment_label = _make_label("Tactical", Vector2(-758.0, 456.0), Vector2(220.0, 36.0), 27)
	_equipment_label.name = "EquipmentLabel"
	_equipment_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_ping_label = _make_label("", Vector2(-948.0, 504.0), Vector2(160.0, 30.0), 22)
	_ping_label.name = "PingLabel"
	_ping_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_ping_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_refresh_ping_label()

	_downed_label = _make_label("", Vector2(-500.0, -215.0), Vector2(1000.0, 60.0), 44)
	_downed_label.name = "DownedLabel"
	_downed_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.25))
	_downed_label.visible = false
	_pickup_label = _make_label("", Vector2(-500.0, 170.0), Vector2(1000.0, 50.0), 36)
	_pickup_label.name = "PickupLabel"
	_pickup_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.15))
	_pickup_label.visible = false
	_pickup_list = PickupList.new()
	_pickup_list.ui_scale = _scale
	_pickup_list.position = Vector2(36.0 * _scale,
		_to_screen(Vector2(0.0, -66.0)).y)
	_hud_root.add_child(_pickup_list)

	# --- Twin bottom-right ammo cluster ---
	_ammo_plate = _add_plate(Vector2(548.0, 392.0), Vector2(368.0, 104.0), COL_ORANGE, -1)
	_ammo_plate.name = "AmmoPanel"
	_ammo_plate.pips_frac = 1.0
	_ammo_label = _make_label("30", Vector2(548.0, 396.0), Vector2(118.0, 64.0), 64)
	_ammo_label.name = "AmmoLabel"
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_reserve_label = _make_label("/ --", Vector2(672.0, 420.0), Vector2(110.0, 40.0), 32)
	_reserve_label.name = "ReserveLabel"
	_reserve_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_reserve_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.72))
	_weapon_label = _make_label("AUTO", Vector2(548.0, 458.0), Vector2(320.0, 36.0), 27)
	_weapon_label.name = "WeaponLabel"
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_add_icon("bullets", Vector2(807.0, 444.0), Vector2(58.0, 66.0))
	_add_icon("shield_plus", Vector2(873.0, 444.0), Vector2(56.0, 62.0))

	# Cook fuse bar below the crosshair while the pin is pulled.
	_cook_track = ColorRect.new()
	_cook_track.name = "CookTrack"
	_cook_track.color = Color(0.0, 0.0, 0.0, 0.5)
	_cook_track.position = _to_screen(Vector2(-130.0, 118.0))
	_cook_track.size = Vector2(260.0, 16.0) * _scale
	_cook_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cook_track.visible = false
	_hud_root.add_child(_cook_track)
	_cook_fill = ColorRect.new()
	_cook_fill.name = "CookFill"
	_cook_fill.color = Color(1.0, 0.45, 0.10)
	_cook_fill.position = _to_screen(Vector2(-128.0, 120.0))
	_cook_fill.size = Vector2(256.0, 12.0) * _scale
	_cook_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cook_fill.visible = false
	_hud_root.add_child(_cook_fill)
	_cook_label = _make_label("", Vector2(-160.0, 140.0), Vector2(320.0, 36.0), 26)
	_cook_label.name = "CookLabel"
	_cook_label.visible = false

	# Prone glyph above the joystick (reference); the PRONE button,
	# when enabled, sits on the same spot and takes the touch.
	_add_icon("prone", Vector2(-712.0, 24.0), Vector2(172.0, 72.0))

	# Joystick, bottom-left: follow-thumb stick, layout-editable.
	var joy_rect: Dictionary = hud_layout.button_rect("JOYSTICK")
	_stick_base_pos = joy_rect["pos"]
	var joy_size: Vector2 = joy_rect["size"]
	_stick_base = Control.new()
	_stick_base.name = "JoystickBase"
	_stick_base.gui_input.connect(_on_stick_gui_input)
	var base_bg := StickRing.new()
	_stick_base.add_child(base_bg)
	_stick_knob = Control.new()
	_stick_knob.name = "JoystickKnob"
	_stick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var knob_bg := StickRing.new()
	knob_bg.knob = true
	_stick_knob.add_child(knob_bg)
	_stick_base.add_child(_stick_knob)
	_hud_root.add_child(_stick_base)
	_apply_stick_layout(joy_size, float(joy_rect["opacity"]))

	# Action buttons (twin cluster + kept extras, layout-editable).
	for label in BTN_LAYOUT:
		var spec: Array = BTN_LAYOUT[label]
		var hold: bool = spec[2]
		var rect: Dictionary = hud_layout.button_rect(label)
		var btn := _make_button(label, rect["pos"], rect["size"], Color(0, 0, 0, 0), hold, label)
		btn.modulate = Color(1, 1, 1, float(rect["opacity"]))
		_hud_buttons[label] = btn
		if label == "NADES":
			_nades_button = btn
			_nades_count_label = _make_nades_badge(btn)
			_update_nades_button()

	_refresh_conditional_buttons()
	# Quick weapon switch tap target over the ammo cluster.
	var weapon_tap := Button.new()
	weapon_tap.name = "WeaponTap"
	weapon_tap.position = _to_screen(Vector2(548.0, 392.0))
	weapon_tap.size = Vector2(368.0, 104.0) * _scale
	weapon_tap.modulate = Color(1, 1, 1, 0)
	weapon_tap.visible = settings != null and settings.quick_switch
	weapon_tap.button_down.connect(func() -> void:
		if not hud_edit_mode and not get_tree().paused:
			_pending_pressed |= InputFrame.Btn.SWAP)
	_hud_root.add_child(weapon_tap)

	if hud_edit_mode:
		_show_edit_done_button()

## Static twin glyph at a centre-relative ref position.
func _add_icon(kind: String, ref_centre: Vector2, ref_size: Vector2) -> TwinIcon:
	var icon := TwinIcon.new(kind)
	icon.name = "Icon_" + kind
	icon.position = _to_screen(ref_centre) - ref_size * _scale / 2.0
	icon.size = ref_size * _scale
	_hud_root.add_child(icon)
	return icon

## Map/location name feed (main, on map apply): twin location text.
func set_map_name(map_name: String) -> void:
	_map_name = map_name
	if _location_label != null:
		_location_label.text = "Try Hards\n" + map_name
	if _location_under_label != null:
		_location_under_label.text = map_name

## Alive count for the person tally (main feeds; kills come from
## combat score). -1 keeps the deaths fallback.
func set_alive_count(n: int) -> void:
	_alive_count = n
	_refresh_score_label()

## Network ping for the corner readout; -1 hides it (offline).
func set_ping_ms(ms: int) -> void:
	_ping_ms = ms
	_refresh_ping_label()

func _refresh_ping_label() -> void:
	if _ping_label != null:
		_ping_label.text = "Ping %d" % _ping_ms if _ping_ms >= 0 else ""
		_ping_label.visible = _ping_ms >= 0

## Compass diamond marker bearing (ping/objective); -1 clears.
func set_compass_marker(bearing_deg: float) -> void:
	if _compass != null:
		_compass.marker_deg = bearing_deg
		_compass.queue_redraw()

func _show_edit_done_button() -> void:
	if _hud_root == null:
		return
	_edit_done_button = _make_button("DONE", Vector2(0.0, -460.0), Vector2(380.0, 64.0), Color(0.0, 0.0, 0.0, 0.6), false, "DONE — SAVE")
	_edit_done_button.pressed.connect(func() -> void: set_hud_edit_mode(false))
	# Edit toolbar: RESET restores defaults; SIZE-/+ resize the last
	# touched button (touch has no mouse wheel). Drag moves buttons.
	_edit_toolbar.clear()
	var reset_btn := _make_button("RESET", Vector2(-700.0, -190.0), Vector2(260.0, 64.0), Color(0.0, 0.0, 0.0, 0.6), false, "RESET")
	reset_btn.pressed.connect(func() -> void: reset_hud_layout()) # rebuild re-shows toolbar (edit mode still on)
	var smaller := _make_button("SIZEMINUS", Vector2(-700.0, -110.0), Vector2(260.0, 64.0), Color(0.0, 0.0, 0.0, 0.6), false, "SIZE -")
	smaller.pressed.connect(func() -> void: _edit_resize_selected(-0.1))
	var bigger := _make_button("SIZEPLUS", Vector2(-700.0, -30.0), Vector2(260.0, 64.0), Color(0.0, 0.0, 0.0, 0.6), false, "SIZE +")
	bigger.pressed.connect(func() -> void: _edit_resize_selected(0.1))
	# Opacity row (2026-12-21): layout opacity was stored+applied
	# but unreachable in the editor — CODM's button transparency.
	var op_less := _make_button("OPACITYMINUS", Vector2(-700.0, 50.0), Vector2(260.0, 64.0), Color(0.0, 0.0, 0.0, 0.6), false, "OPACITY -")
	op_less.pressed.connect(func() -> void: _edit_opacity_selected(-0.1))
	var op_more := _make_button("OPACITYPLUS", Vector2(-700.0, 130.0), Vector2(260.0, 64.0), Color(0.0, 0.0, 0.0, 0.6), false, "OPACITY +")
	op_more.pressed.connect(func() -> void: _edit_opacity_selected(0.1))
	_edit_toolbar = [reset_btn, smaller, bigger, op_less, op_more]
	# Selected-element readout + outline, so SIZE/OPACITY never act
	# on an invisible target.
	# Dim the live HUD so the toolbar/readout/outline read as the
	# editor layer, not more gameplay buttons.
	_edit_dim = ColorRect.new()
	_edit_dim.color = Color(0.02, 0.03, 0.04, 0.45)
	_edit_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_edit_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_edit_dim)
	_hud_root.move_child(_edit_dim, 1) # above aim area, below HUD
	_edit_readout_panel = Panel.new()
	_edit_readout_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rp := StyleBoxFlat.new()
	rp.bg_color = Color(0.05, 0.06, 0.08, 0.92)
	rp.set_corner_radius_all(3)
	rp.set_border_width_all(2)
	rp.border_color = Color(1.0, 0.30, 0.0, 0.9)
	_edit_readout_panel.add_theme_stylebox_override("panel", rp)
	_edit_readout_panel.position = _to_screen(Vector2(-400.0, 196.0))
	_edit_readout_panel.size = Vector2(800.0, 68.0) * _scale
	_hud_root.add_child(_edit_readout_panel)
	_edit_readout = _make_label("", Vector2(-380.0, 204.0), Vector2(760.0, 52.0), 34)
	_edit_highlight = Panel.new()
	_edit_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hl := StyleBoxFlat.new()
	hl.bg_color = Color(1.0, 0.30, 0.0, 0.08)
	hl.set_border_width_all(3)
	hl.border_color = Color(1.0, 0.30, 0.0, 0.95)
	hl.set_corner_radius_all(3)
	_edit_highlight.add_theme_stylebox_override("panel", hl)
	_hud_root.add_child(_edit_highlight)
	_refresh_edit_readout()

func _edit_resize_selected(step: float) -> void:
	if _edit_selected_name == "":
		return
	var rect: Dictionary = hud_layout.button_rect(_edit_selected_name)
	var cur_scale: float = float((rect["size"] as Vector2).x) / FeelHudLayout.default_size(_edit_selected_name).x
	resize_hud_button(_edit_selected_name, cur_scale + step)
	_refresh_edit_readout()

func _edit_opacity_selected(step: float) -> void:
	if _edit_selected_name == "":
		return
	var rect: Dictionary = hud_layout.button_rect(_edit_selected_name)
	set_hud_button_opacity(_edit_selected_name, float(rect["opacity"]) + step)
	_refresh_edit_readout()

## Readout + outline follow the selected element (name, size %,
## opacity %). Safe when the editor UI is not built.
func _refresh_edit_readout() -> void:
	if not hud_edit_mode or _edit_selected_name == "":
		return
	var rect: Dictionary = hud_layout.button_rect(_edit_selected_name)
	if _edit_readout != null and is_instance_valid(_edit_readout):
		_edit_readout.text = "EDITING %s  SIZE %d%%  OPACITY %d%%" % [
			_edit_selected_name,
			int(round(hud_layout.button_scale(_edit_selected_name) * 100.0)),
			int(round(float(rect["opacity"]) * 100.0))]
	if _edit_highlight != null and is_instance_valid(_edit_highlight):
		var cr := _hud_control_rect(_edit_selected_name)
		if cr.size.x > 0.0:
			_edit_highlight.visible = true
			_edit_highlight.position = cr.position - Vector2(6, 6) * _scale
			_edit_highlight.size = cr.size + Vector2(12, 12) * _scale
			_hud_root.move_child(_edit_highlight, _hud_root.get_child_count() - 1)
		else:
			_edit_highlight.visible = false

func _make_circle_texture(color: Color) -> ImageTexture:
	# Soft round sprite: 128 px, alpha falls off at the rim.
	const PX := 128
	var img := Image.create(PX, PX, false, Image.FORMAT_RGBA8)
	for y in range(PX):
		for x in range(PX):
			var dx: float = (float(x) + 0.5) / PX - 0.5
			var dy: float = (float(y) + 0.5) / PX - 0.5
			var d: float = sqrt(dx * dx + dy * dy) * 2.0 # 0 centre, 1 edge
			var a: float = 0.0 if d >= 1.0 else clampf((1.0 - d) * 8.0, 0.0, 1.0)
			var c := color
			c.a *= a
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

## Lean icon, code-drawn white silhouette (cover wall + head/torso
## peeking past it + chevron): this Godot build cannot import new
## SVG/PNG assets headless, so the picture is generated like the
## joystick circles instead of preloaded. Cached per side.
static var _lean_textures: Dictionary = {}
static func _make_lean_texture(side: int) -> ImageTexture:
	if _lean_textures.has(side):
		return _lean_textures[side]
	const PX := 128
	var img := Image.create(PX, PX, false, Image.FORMAT_RGBA8)
	for y in PX:
		for x in PX:
			var u := float(x) / PX # 0..1, mirrored for left lean
			var v := float(y) / PX
			if side < 0:
				u = 1.0 - u
			var inside := false
			# Cover wall (left slab).
			inside = inside or (u > 0.16 and u < 0.30 and v > 0.14 and v < 0.86)
			# Head peeking right of the wall.
			inside = inside or Vector2(u - 0.58, v - 0.27).length() < 0.11
			# Torso leaning out (slanted bar) + leg.
			inside = inside or (absf(u - (0.52 - (v - 0.38) * 0.35)) < 0.055 and v > 0.36 and v < 0.72)
			inside = inside or (u > 0.40 and u < 0.50 and v > 0.68 and v < 0.90)
			# Chevron pointing the lean way.
			inside = inside or (u > 0.74 and u < 0.90 and absf(v - 0.50) < (0.90 - u) * 0.9 + 0.015)
			if inside:
				img.set_pixel(x, y, Color.WHITE)
	var tex := ImageTexture.create_from_image(img)
	_lean_textures[side] = tex
	return tex

static var _vignette_texture: ImageTexture = null
static func _make_vignette_texture() -> ImageTexture:
	if _vignette_texture != null:
		return _vignette_texture
	var w := 256
	var h := 144
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var d := Vector2(float(x) / w - 0.5, float(y) / h - 0.5).length() * 2.0
			var a := clampf((d - 0.55) / 0.45, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.45, 0.02, 0.02, a * a))
	_vignette_texture = ImageTexture.create_from_image(img)
	return _vignette_texture

## Backing plate in reference space (top-left ref_pos).
func _add_plate(ref_pos: Vector2, ref_size: Vector2, accent: Color, spine: int) -> HudPlate:
	var plate := HudPlate.new()
	plate.accent = accent
	plate.spine = spine
	plate.cut = 14.0 * _scale
	plate.position = _to_screen(ref_pos)
	plate.size = ref_size * _scale
	_hud_root.add_child(plate)
	return plate

func _add_segment_ticks(ref_pos: Vector2, ref_size: Vector2, cells: int) -> void:
	var ticks := SegmentTicks.new()
	ticks.cells = cells
	ticks.position = _to_screen(ref_pos)
	ticks.size = ref_size * _scale
	_hud_root.add_child(ticks)

func _make_label(text: String, ref_pos: Vector2, ref_size: Vector2, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", int(font_size * _scale))
	label.add_theme_font_override("font", DISPLAY_FONT_MEDIUM)
	label.add_theme_color_override("font_color", Color(0.97, 0.98, 0.99))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	label.add_theme_constant_override("shadow_offset_x", maxi(1, int(2 * _scale)))
	label.add_theme_constant_override("shadow_offset_y", maxi(1, int(2 * _scale)))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = _to_screen(ref_pos)
	label.size = ref_size * _scale
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(label)
	return label

func _make_button(label: String, ref_pos: Vector2, ref_size: Vector2, bg: Color, hold: bool, display_text: String = "") -> Button:
	var btn := Button.new()
	btn.name = "Btn_" + label
	# Twin faces: thin ring + white line glyph + caption under the
	# ring where the reference labels it (RELOAD/SLIDE/ADS). Gear =
	# pause, menu = scoreboard, eye = inspect, speaker = ping.
	const GLYPHS := {
		"FIRE": "fire", "FIRE_L": "fire", "JUMP": "jump", "ADS": "ads",
		"CROUCH": "crouch", "KNIFE": "knife", "RLD": "reload",
		"SWAP": "swap", "NADES": "nades", "SPRINT": "sprint",
		"LEAN_L": "lean_l", "LEAN_R": "lean_r", "PRONE": "prone",
		"THROW": "nades", "USE": "use", "PING": "speaker",
		"II": "gear", "SCORE": "menu", "INSP": "eye",
	}
	const RINGED := ["FIRE", "FIRE_L", "JUMP", "ADS", "CROUCH", "RLD",
		"NADES", "THROW", "LEAN_L", "LEAN_R"]
	const CAPTIONS := {"RLD": "RELOAD", "CROUCH": "SLIDE", "ADS": "ADS"}
	var shown := display_text if display_text != "" else label
	var is_icon := label in GLYPHS
	if is_icon:
		btn.text = ""
	else:
		btn.text = shown
		btn.add_theme_font_size_override("font_size", int(34 * _scale) if shown.length() <= 6 else int(28 * _scale))
	btn.add_theme_font_override("font", DISPLAY_FONT_MEDIUM)
	btn.position = _to_screen(ref_pos) - ref_size * _scale / 2.0
	btn.size = ref_size * _scale
	var hot := label in ["FIRE", "FIRE_L"]
	var radius := int(minf(ref_size.x, ref_size.y) * 0.5 * _scale)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0) # no button bg, ring only
	normal.set_corner_radius_all(radius)
	btn.add_theme_stylebox_override("normal", normal)
	var pressed := StyleBoxFlat.new()
	pressed.bg_color = Color(1, 1, 1, 0.16)
	pressed.set_corner_radius_all(radius)
	pressed.set_border_width_all(maxi(2, int(2.5 * _scale)))
	pressed.border_color = Color(1, 1, 1, 0.85)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("hover", normal)
	btn.add_theme_stylebox_override("focus", normal)
	btn.add_theme_stylebox_override("disabled", normal)
	btn.add_theme_color_override("font_color", Color(0.97, 0.98, 0.99))
	btn.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	btn.add_theme_constant_override("shadow_offset_x", 2)
	btn.add_theme_constant_override("shadow_offset_y", 2)
	if label in RINGED:
		var ring := RingOverlay.new()
		ring.hot = hot
		btn.add_child(ring)
	if is_icon:
		var glyph := TwinIcon.new(GLYPHS[label])
		glyph.name = "Glyph"
		var inset := 0.10 if label in RINGED else 0.04
		glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
		glyph.offset_left = ref_size.x * inset * _scale
		glyph.offset_top = ref_size.y * inset * _scale
		glyph.offset_right = -ref_size.x * inset * _scale
		glyph.offset_bottom = -ref_size.y * inset * _scale
		if label in ["LEAN_L", "LEAN_R", "KNIFE", "SWAP", "USE", "SPRINT"]:
			glyph.ink = Color(0.97, 0.98, 0.99, 0.72)
		btn.add_child(glyph)
	if label in CAPTIONS:
		var cap := Label.new()
		cap.name = "Caption"
		cap.text = CAPTIONS[label]
		cap.add_theme_font_override("font", DISPLAY_FONT_MEDIUM)
		cap.add_theme_font_size_override("font_size", int(24 * _scale))
		cap.add_theme_color_override("font_color", Color(0.97, 0.98, 0.99, 0.95))
		cap.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
		cap.add_theme_constant_override("shadow_offset_x", 1)
		cap.add_theme_constant_override("shadow_offset_y", 1)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cap.position = Vector2(-40.0 * _scale, ref_size.y * _scale + 2.0 * _scale)
		cap.size = Vector2((ref_size.x + 80.0) * _scale, 30.0 * _scale)
		btn.add_child(cap)
	_hud_root.add_child(btn)
	match label:
		"FIRE":
			btn.button_down.connect(func() -> void: _fire_held = true)
			btn.button_up.connect(func() -> void: _fire_held = false)
		"FIRE_L":
			btn.button_down.connect(func() -> void: _fire_held_l = true)
			btn.button_up.connect(func() -> void: _fire_held_l = false)
		"JUMP":
			btn.button_down.connect(func() -> void: _jump_held = true)
			btn.button_up.connect(func() -> void: _jump_held = false)
		"ADS":
			btn.button_down.connect(func() -> void: _ads_button(true))
			btn.button_up.connect(func() -> void: _ads_button(false))
		"CROUCH":
			btn.button_down.connect(func() -> void:
				_crouch_physical = true
				_crouch_held = true
				if settings != null and settings.crouch_mode == TryHardsSettings.BTN_TAP:
					_crouch_toggled = not _crouch_toggled)
			btn.button_up.connect(func() -> void:
				_crouch_physical = false
				_crouch_held = false)
		"PRONE":
			btn.button_down.connect(func() -> void:
				_prone_physical = true
				if settings != null and settings.prone_mode == TryHardsSettings.BTN_TAP:
					_prone_toggled = not _prone_toggled)
			btn.button_up.connect(func() -> void: _prone_physical = false)
		"THROW":
			btn.button_down.connect(func() -> void:
				_pending_pressed |= InputFrame.Btn.THROW)
		"KNIFE":
			# BUILD 13 Stream I: no click on HUD buttons. Tap = button_down (see SLIDE).
			btn.button_down.connect(func() -> void:
				_pending_pressed |= InputFrame.Btn.KNIFE)
		"RLD":
			btn.button_down.connect(func() -> void: # tap = button_down (see SLIDE)
				_pending_pressed |= InputFrame.Btn.RELOAD)
		"SWAP":
			btn.button_down.connect(func() -> void: # tap = button_down (see SLIDE)
				_pending_pressed |= InputFrame.Btn.SWAP)
		"NADES":
			btn.button_down.connect(func() -> void: _grenade_held = true)
			btn.button_up.connect(func() -> void: _grenade_held = false)
		"LEAN_L", "LEAN_R":
			# Lean/peek (Phase 1): HOLD mode leans while down; TAP
			# mode toggles on button_down (same side = straighten,
			# other side = switch). The pressed stylebox stays lit
			# on the active side in tap mode.
			var side := -1 if label == "LEAN_L" else 1
			btn.toggle_mode = true
			btn.set_pressed_no_signal(_lean_toggled == side)
			btn.button_down.connect(func() -> void:
				if hud_edit_mode or get_tree().paused:
					btn.set_pressed_no_signal(_lean_toggled == side)
					return
				if side < 0:
					_lean_held_l = true
				else:
					_lean_held_r = true
				if settings != null and settings.lean_mode == TryHardsSettings.LEAN_TAP:
					_lean_toggled = 0 if _lean_toggled == side else side
					_refresh_lean_buttons())
			btn.button_up.connect(func() -> void:
				if side < 0:
					_lean_held_l = false
				else:
					_lean_held_r = false
				_refresh_lean_buttons())
		"USE":
			btn.button_down.connect(func() -> void: _use_held = true)
			btn.button_up.connect(func() -> void: _use_held = false)
		"SPRINT":
			# Tap-toggle sprint (Patrick 2026-12-15): tap once =
			# sprint on, tap again = sprint off. Fires on
			# button_DOWN like every tap action; the pressed
			# stylebox stays lit while toggled on.
			btn.toggle_mode = true
			btn.set_pressed_no_signal(_sprint_toggled)
			btn.button_down.connect(func() -> void:
				if hud_edit_mode or get_tree().paused:
					btn.set_pressed_no_signal(_sprint_toggled)
					return
				_sprint_toggled = not _sprint_toggled
				btn.set_pressed_no_signal(_sprint_toggled))
	return btn

func wire_player(p_movement: PlayerMovement, p_combat: PlayerCombat, p_viewmodel: Node = null) -> void:
	movement = p_movement
	combat = p_combat
	viewmodel = p_viewmodel
	if combat != null:
		combat.ammo_changed.connect(_on_ammo_changed)
		combat.health_changed.connect(_on_health_changed)
		combat.hit_confirmed.connect(_on_hit_confirmed)
		combat.damage_taken.connect(_on_damage_taken)
		combat.score_changed.connect(_on_score_changed)
		# UI stream: deaths feed the score label + the kill feed.
		combat.died.connect(_on_died)
		# Round-3 F6: the weapon label also follows weapon_changed
		# (emitted on every swap), so the name updates even when the
		# ammo count does not (a swap between two full mags).
		combat.weapon_changed.connect(_on_weapon_changed)
		# Round-3 F5: the NADES button follows the grenade count via
		# the grenades_changed signal (emitted on throw and on
		# respawn) — the single source of truth for the count.
		combat.grenades_changed.connect(_update_nades_button)

## Feel stream apply (gap #8 wiring): main.gd calls this from
## _apply_settings (startup + every settings-panel change) with the
## one settings object, so the feel systems follow the saved values
## live. Called with null it clears to defaults. The HUD rebuilds so
## a changed layout is visible without restarting; the rebuild is
## safe mid-match because the panel is open while the tree is paused.
## INTEGRATE (main.gd _apply_settings, after the look_sensitivity line):
##   _touch_ui.apply_feel_settings(_settings)
func apply_feel_settings(s: TryHardsSettings) -> void:
	settings = s
	if s == null:
		return
	if gyro_aim != null:
		gyro_aim.mode = s.gyro_mode
		gyro_aim.sensitivity = s.gyro_sensitivity
		gyro_aim.scope_sens = s.gyro_scope_sens.duplicate()
		gyro_aim.deadzone = s.gyro_deadzone
		gyro_aim.calibration_offset = s.gyro_calibration
		gyro_aim.accel_curve = s.accel_curve
		gyro_aim.accel_strength = s.accel_strength
		gyro_aim.invert_yaw = s.gyro_invert_x
		gyro_aim.invert_pitch = s.gyro_invert_y
		if not gyro_aim.calibration_finished.is_connected(_on_gyro_calibrated):
			gyro_aim.calibration_finished.connect(_on_gyro_calibrated)
		gyro_aim.reset()
	if aim_assist != null:
		aim_assist.enabled = s.aim_assist
		aim_assist.magnet_radius_deg = s.aim_assist_magnet_deg
		aim_assist.slowdown = s.aim_assist_slowdown
		aim_assist.snap_window_deg = s.aim_assist_snap_deg
	hud_layout = FeelHudLayout.from_dict(s.hud_layout)
	if _hud_root != null:
		rebuild_hud()
	# Phase 8 crosshair/hitmarker/damage-number customisation.
	if _crosshair != null:
		_crosshair.apply_customisation(s.crosshair_color(),
			s.crosshair_size, s.crosshair_gap, s.crosshair_dot,
			s.crosshair_outline, s.hitmarker_style,
			s.crosshair_opacity, s.crosshair_thickness)
	if damage_numbers != null:
		damage_numbers.size_scale = s.damage_number_size
	if minimap != null:
		minimap.rotate_with_player = s.minimap_rotate

## Current scope key for the per-scope sensitivity / gyro resolvers.
## ADS wins (the "ads" slider); hipfire is "standard". The other
## scope keys (red_dot, tactical, sniper, 3x/4x/6x/8x) are persisted
## and resolvable today, and this is the ONE function to extend when
## the gunsmith stream adds scope attachments (map the equipped
## scope to a SCOPE_KEYS entry here).
func current_scope_key() -> String:
	if combat != null and combat.is_ads:
		return "ads"
	return "standard"

## One-frame hit feedback (CODM §11): hitmarker + damage number +
## crosshair pulse on the SAME frame as a confirmed hit. Local hits
## (bot/dummy/grenade) arrive via combat.hit_confirmed; remote hits
## (client shooting a remote player) via show_remote_hit_confirmed.
## The combat signal carries no hit position, so the number pops at
## the crosshair with a small sideways jitter — it is feedback on the
## shot just fired, not a world-space label.
func show_hit_feedback(damage: float, headshot: bool, killed: bool,
		target_key: String = "") -> void:
	show_hitmarker(damage, headshot, killed)
	_haptic(headshot, killed)
	if damage_numbers == null or _crosshair == null:
		return
	if settings != null and settings.damage_number_style \
			== TryHardsSettings.DMG_OFF:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var centre := vp / 2.0
	if settings == null or settings.damage_number_style \
			== TryHardsSettings.DMG_ACCUMULATED:
		# One growing number pinned above the crosshair (no jitter:
		# the stack must read as a single counter).
		var key := target_key
		if key == "" and combat != null:
			key = combat.last_hit_victim_id
		damage_numbers.show_accumulated(
			centre + Vector2(0.0, -64.0 * _scale), damage, killed, headshot, key)
	else:
		var pos := centre + Vector2(randf_range(-36.0, 36.0), randf_range(-58.0, -24.0))
		damage_numbers.show_damage_number(pos, damage, killed, headshot)
	# No separate crosshair scale-pulse: the crosshair itself
	# morphs + -> X/star and pulses (show_hitmarker -> hit_pulse).

## Remote hit feedback: the server confirmation for a shot at a
## remote player comes back async, so main.gd calls this from the Net
## remote_hit_confirmed handler. Same one-frame feedback as a local
## hit (hitmarker + number + pulse, kill confirm included).
## INTEGRATE (main.gd _on_remote_hit_confirmed, after the
## show_hitmarker line): _touch_ui.show_remote_hit_confirmed(damage, headshot, killed)
## That line may replace the show_hitmarker call — this includes it.
func show_remote_hit_confirmed(damage: float, headshot: bool, killed: bool,
		target_key: String = "") -> void:
	show_hit_feedback(damage, headshot, killed, target_key)

## Haptic tick on a confirmed hit (Patrick 2026-12-20, Blood Strike
## mechanism): short for body, stronger for headshot, strongest on
## kill. Settings toggle; desktop/emulator safely no-op (only real
## Android/iOS vibrates). Throttled so 800rpm does not buzz solid;
## a kill always fires.
func _haptic(headshot: bool, killed: bool) -> void:
	if settings != null and not settings.haptics:
		return
	if _haptic_cooldown > 0.0 and not killed:
		return
	_haptic_cooldown = 0.05
	last_haptic_ms = 45 if killed else (28 if headshot else 14)
	if OS.has_feature("android") or OS.has_feature("ios"):
		Input.vibrate_handheld(last_haptic_ms)

func _on_ammo_changed(ammo_in_mag: int, mag_size: int) -> void:
	# Round-3 F11: just the mag count — there is no reserve, so the
	# "/ mag" half could never change. Round-3 F6: the weapon name
	# updates here too (swap emits ammo_changed), so a SWAP is
	# readable at a glance ("AK • AUTO" / "MP5 • AUTO" / "Glock • SEMI").
	if _ammo_label != null:
		_ammo_label.text = "%d" % ammo_in_mag
	if _reserve_label != null:
		var reserve: int = combat.reserve_ammo if combat != null else -1
		_reserve_label.text = "/ %d" % reserve if reserve >= 0 else "/ \u221e"
		var frac := float(ammo_in_mag) / maxf(1.0, float(mag_size))
		_ammo_label.add_theme_color_override("font_color",
			COL_ORANGE if frac <= 0.25 else Color(0.97, 0.98, 0.99))
		if _ammo_plate != null:
			_ammo_plate.pips_frac = frac
			_ammo_plate.pip_color = Color(0.95, 0.22, 0.16) if frac <= 0.25 else COL_ORANGE
			_ammo_plate.queue_redraw()
	_update_weapon_label()

func _on_weapon_changed(_weapon_kind: int) -> void:
	# Round-3 F6: the weapon label follows the swap signal directly.
	_update_weapon_label()

func _update_weapon_label() -> void:
	if _weapon_label != null and combat != null:
		var gun := combat.current_gun()
		var mode: String = "AUTO"
		if gun != null:
			mode = ["AUTO", "BURST", "SEMI"][clampi(int(combat.fire_mode), 0, 2)]
			var cat: String = ["AR", "SMG", "LMG", "SNIPER", "SHOTGUN", "PISTOL"][clampi(int(gun.category), 0, 5)]
			_weapon_label.text = "%s    %s    [%s]" % [mode, gun.display_name.to_upper(), cat]
		else:
			_weapon_label.text = mode

## Team-mode HUD (top-centre): team scores + the mode state from
## the LOCAL team's perspective. Colours match the zone visuals
## (team 1 cyan / team 2 orange-red, contested white). Domination
## chips: [A] = ours, (A) = enemy, A = neutral, A62% = capture in
## progress, A! = contested. TDM/Domination append the respawn
## wave countdown. Called throttled from main, never per frame.
func set_objective(state: Dictionary, local_team: int) -> void:
	if _objective_label == null:
		return
	if _objective_plate != null:
		_objective_plate.visible = true
	var t1 := int(state.get("team1_score", 0))
	var t2 := int(state.get("team2_score", 0))
	var mode := int(state.get("mode", MatchController.GameMode.HARDPOINT))
	if mode == MatchController.GameMode.KILL_CONFIRMED:
		var mine_kc := t1 if local_team == 1 else t2
		var theirs_kc := t2 if local_team == 1 else t1
		_objective_label.add_theme_font_size_override("font_size", int(28 * _scale))
		_objective_label.position = _to_screen(Vector2(-496.0, -414.0))
		_objective_label.text = "KC %d—%d  •  TAGS %d" % [
			t1, t2, int(state.get("tag_count", 0))]
		_objective_label.add_theme_color_override("font_color",
			Color(0.15, 0.85, 1.0) if mine_kc > theirs_kc else
			Color(1.0, 0.42, 0.12) if theirs_kc > mine_kc else
			Color(0.75, 0.95, 1.0))
		_objective_label.visible = true
		return
	if mode == MatchController.GameMode.GUN_GAME:
		_objective_label.add_theme_font_size_override("font_size", int(24 * _scale))
		_objective_label.position = _to_screen(Vector2(-696.0, -414.0))
		var lvl := int(state.get("gg_local_level", 0))
		var leader_name := String(state.get("gg_leader_name", ""))
		var leader_lvl := int(state.get("gg_leader_level", 0))
		_objective_label.text = "GG %d/%d %s  •  %s %d" % [
			lvl + 1, int(state.get("gg_ladder_size", 18)),
			MatchController.gg_weapon_name(int(state.get("gg_local_weapon", 0))).to_upper(),
			leader_name, leader_lvl + 1]
		_objective_label.add_theme_color_override("font_color",
			Color(0.15, 0.85, 1.0) if lvl >= leader_lvl else Color(0.75, 0.95, 1.0))
		_objective_label.visible = true
		return
	_objective_label.add_theme_font_size_override("font_size", int(32 * _scale))
	_objective_label.position = _to_screen(Vector2(-406.0, -414.0))
	if mode == MatchController.GameMode.TDM or mode == MatchController.GameMode.DOMINATION:
		var mine := t1 if local_team == 1 else t2
		var theirs := t2 if local_team == 1 else t1
		var col2 := Color(0.15, 0.85, 1.0) if mine > theirs else \
			Color(1.0, 0.42, 0.12) if theirs > mine else Color(0.75, 0.95, 1.0)
		var wave := int(ceil(float(state.get("respawn_wave_in", 0.0))))
		if mode == MatchController.GameMode.TDM:
			_objective_label.text = "TDM %d—%d  •  FIRST TO %d  •  WAVE %ds" % [
				t1, t2, int(state.get("score_to_win", 40)), wave]
		else:
			var chips: Array[String] = []
			for pt in state.get("points", []):
				var pd: Dictionary = pt
				var letter := String(pd.get("letter", "?"))
				var owner := int(pd.get("owner", 0))
				var meter := float(pd.get("meter", 0.0))
				if bool(pd.get("contested", false)):
					chips.append(letter + "!")
				elif absf(meter) > 0.02 and absf(meter) < 0.98:
					chips.append("%s%d%%" % [letter, int(round(absf(meter) * 100.0))])
				elif owner == local_team:
					chips.append("[%s]" % letter)
				elif owner != 0:
					chips.append("(%s)" % letter)
				else:
					chips.append(letter)
			_objective_label.text = "DOM %d—%d  •  %s  •  WAVE %ds" % [
				t1, t2, " ".join(chips), wave]
		_objective_label.add_theme_color_override("font_color", col2)
		_objective_label.visible = true
		return
	var hill_no := int(state.get("hill_index", 0)) + 1
	var hill_count := int(state.get("hill_count", 5))
	var left := int(ceil(float(state.get("hill_time_left", 0.0))))
	var holder := int(state.get("hill_holder", 0))
	var contested := bool(state.get("hill_contested", false))
	var status := "NEUTRAL"
	var col := Color(0.75, 0.95, 1.0)
	if contested:
		status = "CONTESTED"
		col = Color.WHITE
	elif holder != 0 and holder == local_team:
		status = "YOUR HILL"
		col = Color(0.15, 0.85, 1.0)
	elif holder != 0:
		status = "ENEMY"
		col = Color(1.0, 0.42, 0.12)
	_objective_label.text = "HP %d—%d  •  %d/%d %d:%02d  •  %s" % [
		t1, t2, hill_no, hill_count, left / 60, left % 60, status]
	_objective_label.add_theme_color_override("font_color", col)
	_objective_label.visible = true

func hide_objective() -> void:
	if _objective_label != null:
		_objective_label.visible = false

func objective_text() -> String:
	return _objective_label.text if _objective_label != null else ""

func show_match_hint() -> void:
	# Round-3 F3: called on PLAY — shows the opening cue for 6 s
	# (two lines now, incl. the dive gesture), then _process hides it.
	if _match_hint != null:
		_match_hint.visible = true
		_match_hint_timer = 6.0

## BUILD 13 Stream I: the NADES button is an icon now, so its grenade
## count ("x1"/"x0") lives on this small badge in the button's
## bottom-right corner. The badge is a child of the button, so it
## follows the button through layout moves and rebuilds.
func _make_nades_badge(btn: Button) -> Label:
	var badge := Label.new()
	badge.name = "NadesCount"
	badge.text = "x1"
	badge.add_theme_font_override("font", DISPLAY_FONT)
	badge.add_theme_font_size_override("font_size", int(26 * _scale))
	badge.add_theme_color_override("font_color", Color.WHITE)
	badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	badge.add_theme_constant_override("outline_size", 4)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.anchor_left = 1.0
	badge.anchor_right = 1.0
	badge.anchor_top = 0.5
	badge.anchor_bottom = 0.5
	badge.offset_left = -44.0 * _scale
	badge.offset_top = -18.0 * _scale
	badge.offset_right = -2.0 * _scale
	badge.offset_bottom = 18.0 * _scale
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(badge)
	return badge

func _update_nades_button(_grenades: int = -1) -> void:
	# Round-3 F5: the NADES button shows its count ("x1") and dims
	# when spent ("x0") — 1 grenade per life, and a tap after the
	# throw used to do nothing with no feedback. Connected to
	# combat.grenades_changed, which passes the new count; the default
	# (-1) means "read it from combat" (the _build_hud call).
	# BUILD 13 Stream I: the count is the badge label now — the button
	# itself carries the grenade icon, not the "NADES\nx1" text.
	if _nades_button == null:
		return
	var n: int = _grenades if _grenades >= 0 else (combat.grenades if combat != null else 1)
	if _nades_count_label != null:
		_nades_count_label.text = "x%d" % n
	_nades_button.modulate = Color(1, 1, 1, 1) if n > 0 else Color(1, 1, 1, 0.4)

func _on_health_changed(health: float) -> void:
	if _health_label != null:
		_health_label.text = "%d" % int(health)
	if _health_bar != null:
		_health_bar.size.x = HEALTH_BAR_W * _scale * clampf(health / GameConfig.MAX_HEALTH, 0.0, 1.0)
		_health_bar.color = COL_ORANGE if health > 15.0 else Color(0.95, 0.22, 0.16)
	# Damage flash (Pass 3): fire only on a DECREASE (a respawn refills
	# to 100, which is an increase and must not flash).
	if _last_health >= 0.0 and health < _last_health and _damage_flash != null:
		var c := _damage_flash.color
		c.a = 0.28
		_damage_flash.color = c
	_last_health = health

func _on_hit_confirmed(_damage: float, _headshot: bool, killed: bool) -> void:
	# The kill feed is fed by the MatchController now (kill_feed signal
	# -> kill_feed_add, real killer/victim names) — this handler only
	# owns the one-frame hit feedback (hitmarker + damage number +
	# crosshair pulse). Dummy hits never emit killed=true, so the
	# kill confirm never fires for a practice target.
	show_hit_feedback(_damage, _headshot, killed)

## Flash the hitmarker (and the kill confirm on a kill). Public so the
## lead can show a server-confirmed remote hit: a client shooting a
## remote player gets no combat.hit_confirmed (the damage went to the
## server and the confirmation comes back async), so main calls this
## from the Net remote_hit_confirmed handler.
func show_hitmarker(_damage: float, headshot: bool, killed: bool) -> void:
	if _hitmarker == null:
		return
	if killed and effects != null:
		effects.kill_confirm(combat.last_hit_victim_name if combat != null else "", headshot)
	# Variants: kill red + dot, headshot orange-red, plain white.
	# No yellow/gold. Sustained hits escalate the pop a touch so a
	# mag-dump reads hotter than the first round (streak resets when
	# the hold expires).
	_hit_streak += 1
	_hitmarker.set_variant(headshot, killed)
	_hitmarker.hit_pulse() # "+" morphs to X/star, pulses, settles back
	_hitmarker.pivot_offset = _hitmarker.size / 2.0
	var pop := (1.25 if killed else (1.15 if headshot else 1.05)) \
		+ minf(float(_hit_streak - 1), 6.0) * 0.03
	_hitmarker.scale = Vector2(pop, pop)
	_hitmarker_timer = Hitmarker.HOLD_SECS # readable hold; hits restart it

## World bearing to an attacker: 0 = -Z, +PI/2 = +X. Pure +
## testable. This is what the arc stores; the screen angle is
## derived from it + the live camera yaw every frame.
static func damage_world_bearing(player_pos: Vector3,
		from_pos: Vector3) -> float:
	var to_attacker := from_pos - player_pos
	to_attacker.y = 0.0
	if to_attacker.length() < 0.01:
		return 0.0
	return atan2(to_attacker.x, -to_attacker.z)

## Screen angle to an attacker: 0 = ahead (marker above crosshair),
## +PI/2 = attacker on the right, PI = behind. Pure + testable.
## `player_yaw` must be the CAMERA yaw (movement.camera_yaw()):
## the local player's body yaw stays 0, the view rig carries the
## look yaw, so body yaw here pointed every arc wrong by the full
## turn angle (WZ feel pass fix).
static func damage_direction_angle(player_pos: Vector3, player_yaw: float,
		from_pos: Vector3) -> float:
	return wrapf(damage_world_bearing(player_pos, from_pos) + player_yaw,
		-PI, PI)

func _on_damage_taken(amount: float, from_pos: Vector3) -> void:
	if movement == null or from_pos == Vector3.ZERO:
		return
	show_damage_direction(from_pos, amount)
	# Vignette strength follows the hit: a 8-dmg MP5 tick is a
	# flicker, a 22-dmg headshot is a proper red wash.
	if _damage_flash != null:
		var c := _damage_flash.color
		c.a = clampf(0.16 + amount / 100.0 * 0.9, 0.16, 0.45)
		_damage_flash.color = c

## Point a direction arc at an attacker (stacks with other arcs).
## Stores the world bearing + live camera yaw so the arc tracks
## the attacker as the player turns (see _update_damage_dir_facing).
func show_damage_direction(from_pos: Vector3, amount: float = 10.0) -> void:
	if _damage_dir == null or movement == null:
		return
	var bearing := damage_world_bearing(movement.global_position, from_pos)
	_damage_dir.set_facing_yaw(movement.camera_yaw())
	_damage_dir_angle = _damage_dir.screen_angle(bearing)
	_damage_dir.ui_scale = _scale
	_damage_dir.show_hit_world(bearing, amount)

## Keep the arcs glued to their attackers: feed the live camera
## yaw while any arc is up, and keep the diagnostic angle current.
func _update_damage_dir_facing() -> void:
	if _damage_dir == null or movement == null \
			or not _damage_dir.is_showing():
		return
	_damage_dir.set_facing_yaw(movement.camera_yaw())
	_damage_dir_angle = _damage_dir.latest_angle()

func damage_direction_visible() -> bool:
	return _damage_dir != null and _damage_dir.is_showing()

func damage_direction_angle_now() -> float:
	return _damage_dir_angle

func _on_score_changed(kills: int) -> void:
	_refresh_score_label()

func _on_died() -> void:
	# A death updates the score; the feed entry comes from the
	# MatchController (kill_feed signal), which names the real killer.
	_refresh_score_label()

func _refresh_score_label() -> void:
	if _score_label != null and combat != null:
		var alive := _alive_count if _alive_count >= 0 else combat.deaths
		_score_label.text = "%d        %d" % [alive, combat.kills]

## Kill-feed entry point (UI stream): the Play stream calls this with
## the real killer/victim names for every kill in the match (gun, knife
## and grenade). Solo mode feeds "YOU > BOT" / "BOT > YOU" from combat.
func kill_feed_add(killer: String, victim: String, headshot: bool = false, weapon: String = "") -> void:
	if kill_feed != null:
		kill_feed.add_kill(killer, victim, headshot, weapon)

# --- Reward layer pass-throughs (Wave 3; main forwards RewardLayer) --
func reward_medal(medal_id: String, title: String, subtitle: String, points: int, tier: int) -> void:
	if reward_hud != null:
		reward_hud.show_medal(medal_id, title, subtitle, points, tier)

func reward_announcer(text: String, subtitle: String) -> void:
	if reward_hud != null:
		reward_hud.show_announcer(text, subtitle)

func reward_popup(points: int, label: String) -> void:
	if reward_hud != null:
		reward_hud.show_popup(points, label)

func reward_set_banked(kind: String) -> void:
	if reward_hud != null:
		reward_hud.set_banked(kind)

func reward_set_uav(active: bool, advanced: bool, secs_left: float) -> void:
	if reward_hud != null:
		reward_hud.set_uav(active, advanced, secs_left)
	if minimap != null:
		minimap.set_uav(active, advanced)

func reward_set_streak(streak: int, next_kind: String, to_next: int) -> void:
	if reward_hud != null:
		reward_hud.set_streak(streak, next_kind, to_next)

func reward_clear() -> void:
	if reward_hud != null:
		reward_hud.clear_all()
	if minimap != null:
		minimap.set_uav(false)
	if scoreboard != null:
		scoreboard.set_open(false)

## Feed fresh standings and flip the overlay. Returns open state.
func toggle_scoreboard(rows: Array, timer_text: String, target_kills: int, local_streak: int, mode_label: String = "FREE FOR ALL") -> bool:
	if scoreboard == null:
		return false
	scoreboard.set_rows(rows, "local")
	scoreboard.set_header(mode_label, timer_text, target_kills, local_streak)
	return scoreboard.toggle()

## Live-refresh rows while the board is open (score changed).
func refresh_scoreboard(rows: Array, timer_text: String, target_kills: int, local_streak: int, mode_label: String = "FREE FOR ALL") -> void:
	if scoreboard != null and scoreboard.is_open():
		scoreboard.set_rows(rows, "local")
		scoreboard.set_header(mode_label, timer_text, target_kills, local_streak)

## Called by the menu controller (it owns the countdown) when the
## displayed second changes. M:SS, e.g. 4:37.
func set_timer(secs_left: float) -> void:
	if _timer_label == null:
		return
	var total: int = int(ceil(secs_left))
	_timer_label.text = "%d:%02d" % [total / 60, total % 60]

func _set_ads(on: bool) -> void:
	_ads_button(on)

## ADS button modes (Phase 2). HOLD (default): ADS while down.
## TAP: each press toggles. HYBRID: quick tap toggles, long hold
## is hold-to-ADS (release drops). _ads_held is the resolved bit.
func _ads_button(on: bool) -> void:
	if hud_edit_mode or get_tree().paused:
		return
	var mode: int = settings.ads_mode if settings != null else TryHardsSettings.ADS_HOLD
	if on:
		_ads_physical = true
		_ads_was_on = _ads_on
		_ads_press_t = _mode_time
		match mode:
			TryHardsSettings.ADS_TAP:
				_ads_on = not _ads_on
			_:
				_ads_on = true
	else:
		_ads_physical = false
		match mode:
			TryHardsSettings.ADS_HOLD:
				_ads_on = false
			TryHardsSettings.ADS_HYBRID:
				if _mode_time - _ads_press_t < HYBRID_TAP_SECS:
					_ads_on = not _ads_was_on # tap toggles
				else:
					_ads_on = false # hold release drops
	_ads_held = _ads_on

## Resolved crouch bit: hold mode = physical (+keyboard C), tap
## mode = toggle state. Sim slide/dive edges derive from this bit.
func crouch_bit() -> bool:
	if Input.is_physical_key_pressed(KEY_C):
		return true
	if settings != null and settings.crouch_mode == TryHardsSettings.BTN_TAP:
		return _crouch_toggled
	return _crouch_physical

## Resolved prone bit (only sent when the prone button is shown;
## keyboard V holds prone on desktop).
func prone_bit() -> bool:
	if settings != null and settings.hide_prone:
		return false
	if Input.is_physical_key_pressed(KEY_V):
		return true
	if settings != null and settings.prone_mode == TryHardsSettings.BTN_TAP:
		return _prone_toggled
	return _prone_physical

## Conditional Phase 2 buttons: visible only when enabled, except
## in HUD edit mode where all are shown so they can be placed.
## USE shows when it can do something: plates modes (plate up)
## or a downed revivable combatant in range.
func _use_button_wanted() -> bool:
	return true # twin backpack/plate button always reads (reference)
	if settings != null and settings.health_mode in [TryHardsSettings.HEALTH_PLATES, TryHardsSettings.HEALTH_BOTH]:
		return true
	if combat != null and combat.revive_candidate() != null:
		return true
	if combat != null and combat.weapon_pickup_candidate() != null:
		return true
	return _lan_downed_nearby() != null

## Nearest downed LAN puppet in revive range, or null.
func _lan_downed_nearby() -> PlayerSync:
	if combat == null or not is_inside_tree():
		return null
	var net := get_tree().get_first_node_in_group("tryhards_net_manager")
	if net == null or not net.is_in_match():
		return null
	var best: PlayerSync = null
	var best_d := PlayerCombat.REVIVE_RANGE_M + 0.9
	for node in net.get_node("Players").get_children():
		var sync := node as PlayerSync
		if sync != null and not sync.is_local and sync.is_downed:
			var d := combat.global_position.distance_to(sync.global_position)
			if d < best_d:
				best_d = d
				best = sync
	return best

func _refresh_conditional_buttons() -> void:
	var show := {
		"FIRE_L": settings != null and settings.left_fire,
		"PRONE": settings != null and not settings.hide_prone,
		"THROW": settings != null and settings.split_throw,
		"USE": _use_button_wanted(),
	}
	for key in show:
		var b: Button = _hud_buttons.get(key)
		if b != null:
			b.visible = hud_edit_mode or bool(show[key])

## Auto-fire cone check (pure): any target direction within
## cone_deg of the aim direction.
static func auto_fire_target(aim_dir: Vector3, target_dirs: Array, cone_deg: float = 4.0) -> bool:
	if aim_dir.length_squared() < 0.001:
		return false
	var aim := aim_dir.normalized()
	for d in target_dirs:
		if d is Vector3 and (d as Vector3).length_squared() > 0.001:
			if rad_to_deg(aim.angle_to((d as Vector3).normalized())) <= cone_deg:
				return true
	return false

## Resolved FIRE/ADS frame bits (Phase 2 modes). HYBRID fire =
## current behaviour; HIP fire drops ADS while firing; ADS fire
## auto-engages ADS while firing; auto-fire adds FIRE at hip.
func fire_ads_bits() -> int:
	var fire_now: bool = _fire_held or _fire_held_l or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var ads_now: bool = _ads_on
	var fire_mode: int = settings.fire_mode if settings != null else TryHardsSettings.FIRE_HYBRID
	if fire_now and fire_mode == TryHardsSettings.FIRE_ADS:
		ads_now = true
	elif fire_now and fire_mode == TryHardsSettings.FIRE_HIP:
		ads_now = false
	if not fire_now and not ads_now and _auto_fire_now():
		fire_now = true
	var bits := 0
	if fire_now:
		bits |= InputFrame.Btn.FIRE
	if ads_now:
		bits |= InputFrame.Btn.ADS
	return bits

func _auto_fire_now() -> bool:
	if settings == null or not settings.auto_fire or _grenade_held:
		return false
	if combat == null or movement == null or movement.view_rig == null:
		return false
	var aim_dir: Vector3 = -movement.view_rig.global_transform.basis.z
	return auto_fire_target(aim_dir, _collect_target_dirs())

## Resolved lean for this tick: -1 left / 0 / +1 right. HOLD mode
## reads the physical buttons (+ keyboard Z/X); TAP mode reads the
## toggle (keyboard still holds). peek_ads OFF suppresses lean
## while ADS is held. Pure given the state vars — tests drive it.
func lean_side() -> int:
	var side := 0
	if settings != null and settings.lean_mode == TryHardsSettings.LEAN_TAP:
		side = _lean_toggled
	else:
		side = (1 if _lean_held_r else 0) - (1 if _lean_held_l else 0)
	if Input.is_physical_key_pressed(KEY_Z):
		side = -1
	if Input.is_physical_key_pressed(KEY_X):
		side = 1
	if _ads_held and settings != null and not settings.peek_ads:
		return 0
	return side

func _refresh_lean_buttons() -> void:
	var tap: bool = settings != null and settings.lean_mode == TryHardsSettings.LEAN_TAP
	for key in ["LEAN_L", "LEAN_R"]:
		var b: Button = _hud_buttons.get(key)
		if b == null:
			continue
		var side := -1 if key == "LEAN_L" else 1
		b.set_pressed_no_signal(_lean_toggled == side if tap \
			else (_lean_held_l if side < 0 else _lean_held_r))

func _ads_sensitivity_mult() -> float:
	# Legacy: the viewmodel's ADS multiplier (0.75 fallback). The look
	# path no longer uses this — per-scope sensitivity
	# (FeelSensitivity, settings scope_sens["ads"]) is the single
	# authority now, and with defaults it agrees with 0.75. Kept so
	# anything still reading the viewmodel multiplier keeps working.
	if viewmodel != null and viewmodel.has_method("get_ads_sensitivity_multiplier"):
		return viewmodel.get_ads_sensitivity_multiplier()
	return ADS_SENS_FALLBACK if (combat != null and combat.is_ads) else 1.0

# --- Aim: right-thumb drag ---
## A touch in the LEFT half is a stick touch, not aim: the AimArea
## is full-screen, so a bottom-left thumb used to aim instead of
## moving — the stick was only grabbable on its base. The stick
## base + buttons sit above the AimArea, so a touch on them never
## reaches here; only free-area touches arrive.
func _on_aim_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed:
			# Releases are never gated by edit mode / pause: a
			# finger lifted under an overlay must still free its
			# index, or the claim strands and blocks the next press.
			_release_touch(touch.index)
			return
		# Edit mode / pause: nothing may claim a touch (it would
		# strand the index and fight the editor drag).
		if hud_edit_mode or get_tree().paused:
			return
		if touch.index == _stick_touch or touch.index == _aim_touch:
			return # duplicate press for an already-claimed finger
		# Claim by screen half, independently of the other thumb:
		# gating this on _aim_touch == -1 (the old code) meant an
		# aim-first landing blocked the stick entirely, and a
		# second left touch fell through and stole aim.
		var vp: Vector2 = get_viewport().get_visible_rect().size
		if touch.position.x < vp.x / 2.0:
			if _stick_touch == -1:
				_begin_stick(touch.position, touch.index)
			# Stick already held: a second left touch is ignored,
			# never aim. A left touch on a customised button also
			# lands here (_begin_stick refuses it) and stays unclaimed.
			return
		if _aim_touch == -1:
			_aim_touch = touch.index
			_aim_last = touch.position
		# Aim already held: a second right touch is ignored.
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if hud_edit_mode or get_tree().paused:
			# No look/stick motion under an overlay, but track the
			# aim finger so resume does not jump by the gated delta.
			if drag.index == _aim_touch:
				_aim_last = drag.position
			return
		_drag_touch(drag.index, drag.position)

func _apply_aim_delta(delta: Vector2) -> void:
	# Touch path: TOUCH_AIM_GAIN (2.0x mouse sensitivity).
	_apply_look_delta(delta, LOOK_SENS_RAD * GameConfig.TOUCH_AIM_GAIN)

func _apply_mouse_delta(delta: Vector2) -> void:
	# Desktop mouse path: no touch gain.
	_apply_look_delta(delta, LOOK_SENS_RAD)

func _apply_look_delta(delta: Vector2, base_gain: float) -> void:
	if movement == null or movement.view_rig == null:
		return
	# Round-3 F2: no look input while the tree is paused (the pause
	# menu is up) — the player can tap RESUME, not spin the camera
	# behind the pause panel. Same for HUD edit mode: dragging a
	# button must not spin the camera.
	if get_tree().paused or hud_edit_mode:
		return
	var is_ads := combat != null and combat.is_ads
	# Per-scope sensitivity (CODM §3): scope value x camera/firing,
	# NOT one global number. look_sensitivity stays the master
	# multiplier on top. With defaults this matches the old behaviour
	# exactly (ADS 0.75x, hipfire 1.0x, camera/firing 1.0x).
	var gain: float = base_gain * FeelSensitivity.multiplier(settings, current_scope_key(), is_ads, _fire_held or _fire_held_l) * look_sensitivity
	# Sprint sensitivity (Phase 2, default 1.0 = unchanged).
	if settings != null and movement != null and movement.state in [PlayerMovement.State.SPRINT, PlayerMovement.State.TAC_SPRINT]:
		gain *= settings.sprint_sensitivity
	# Accel curve (Phase 3; FIXED default = exactly 1.0).
	var now_msec := Time.get_ticks_msec()
	if now_msec - _look_last_msec > CURVE_STROKE_GAP_MSEC:
		reset_look_stroke()
	var look_dt := clampf(float(now_msec - _look_last_msec) / 1000.0, 0.004, 0.25)
	_look_last_msec = now_msec
	gain *= accel_multiplier_for(delta, look_dt)
	if is_ads:
		gain *= ADS_FOV_COMP
	# Drag deltas are canvas px (1920x1080 reference, stretch
	# canvas_items + expand). On wider-than-16:9 phones the visible
	# height stays 1080 so gain per thumb-travel is already fixed;
	# on narrower aspects the visible height grows past 1080 and the
	# same thumb travel yields more canvas px = hotter sens.
	# Normalise to the 1080 reference so sens is aspect-independent.
	# (3D render scale does NOT affect input coordinates.)
	var vp_h: float = get_viewport().get_visible_rect().size.y
	if vp_h > 1.0:
		delta *= clampf(1080.0 / vp_h, 0.7, 1.3)
	var look_rad: Vector2 = delta * gain
	# Vertical sensitivity + invert-Y (settings audit 2026-12-21):
	# pitch-only gain, applied before aim assist so the assist sees
	# the player's real intended delta. Defaults = old behaviour.
	if settings != null:
		look_rad.y *= settings.vertical_sensitivity
		if settings.invert_look_y:
			look_rad.y = -look_rad.y
	# Aim assist (ADS-only): slow the look near a target + snap inside
	# the window. Target dirs come from combat when it exposes them;
	# with none, the delta passes through unchanged (see
	# _collect_target_dirs).
	look_rad = _apply_aim_assist(look_rad, is_ads)
	# §1: look rides the next InputFrame; the sim applies it to
	# the rig on its tick (same radians, same sensitivity math).
	_pending_look += look_rad

## Aim assist for one look delta: magnet slowdown + snap, ADS-only,
## from the FeelAimAssist tunables in settings. Public so tests can
## drive it with injected target directions.
func assist_look_delta(aim_dir: Vector3, raw_delta: Vector2, target_dirs: Array, is_ads: bool) -> Vector2:
	if aim_assist == null:
		return raw_delta
	return aim_assist.apply_delta(aim_dir, raw_delta, target_dirs, is_ads)

func _apply_aim_assist(raw: Vector2, is_ads: bool) -> Vector2:
	if aim_assist == null or not aim_assist.enabled:
		return raw
	if movement == null or movement.view_rig == null:
		return raw
	var dirs: Array = _collect_target_dirs()
	if dirs.is_empty():
		return raw
	var aim_dir: Vector3 = -movement.view_rig.global_transform.basis.z
	# Slowdown only per drag event; snap is applied once per tick
	# in _physics_process (see FeelAimAssist.snap_once).
	return aim_assist.apply_delta(aim_dir, raw, dirs, is_ads, false)

## Target directions for aim assist (camera -> each live target).
## PlayerCombat.visible_target_dirs() supplies live, in-cone,
## LOS-clear chest directions (cached ~30 Hz). No combat / no
## targets returns [] and the delta passes through unchanged.
func _collect_target_dirs() -> Array:
	if combat != null and combat.has_method("visible_target_dirs"):
		var dirs: Variant = combat.call("visible_target_dirs")
		if dirs is Array:
			return dirs
	return []

## Gyroscope aim, one physics frame: the gyro delta (already scaled
## by mode / global gain / per-scope multiplier) accumulates into
## the frame look exactly like a touch delta. Thumb does the
## flicks, gyro does micro-correction and recoil control (CODM §3).
func _apply_gyro_delta(delta: float) -> void:
	if gyro_aim == null or movement == null or movement.view_rig == null:
		return
	if get_tree().paused or hud_edit_mode:
		return
	var is_ads := combat != null and combat.is_ads
	var g: Vector2 = gyro_aim.gyro_delta(delta, is_ads, current_scope_key())
	if g == Vector2.ZERO:
		return
	_pending_look += g # same frame path as touch look (§1)

# --- Custom HUD layout: drag-to-move / wheel-to-resize (edit mode) ---
## Enter or leave HUD edit mode. Leaving saves the layout to
## settings (persisted in user://settings.cfg). While editing, all
## gameplay input is swallowed (see _input / _physics_process) and a
## DONE button offers the way out.
func set_hud_edit_mode(on: bool) -> void:
	if on == hud_edit_mode:
		return
	hud_edit_mode = on
	_refresh_conditional_buttons()
	_gate_stick() # entering edit resets the stick at once
	if on:
		# Show the stick at its layout home so the editor drags that.
		var rect: Dictionary = hud_layout.button_rect("JOYSTICK")
		_stick_base_pos = rect["pos"]
		_apply_stick_layout(rect["size"], float(rect["opacity"]))
	_edit_drag_name = ""
	_edit_drag_touch = -1
	if on:
		# SIZE-/+ need a target before the first drag; default to
		# FIRE so tapping SIZE first is never a dead button.
		if _edit_selected_name == "":
			_edit_selected_name = "FIRE"
		_show_edit_done_button()
	else:
		if _edit_done_button != null and is_instance_valid(_edit_done_button):
			_edit_done_button.queue_free()
		_edit_done_button = null
		for b in _edit_toolbar:
			if is_instance_valid(b):
				b.queue_free()
		_edit_toolbar.clear()
		if _edit_readout != null and is_instance_valid(_edit_readout):
			_edit_readout.queue_free()
		_edit_readout = null
		if _edit_highlight != null and is_instance_valid(_edit_highlight):
			_edit_highlight.queue_free()
		_edit_highlight = null
		if _edit_dim != null and is_instance_valid(_edit_dim):
			_edit_dim.queue_free()
		_edit_dim = null
		if _edit_readout_panel != null and is_instance_valid(_edit_readout_panel):
			_edit_readout_panel.queue_free()
		_edit_readout_panel = null
		save_hud_layout()
		hud_edit_finished.emit() # panel restores menu/pause overlays

## Persist the current layout overrides into settings.
func save_hud_layout() -> void:
	if settings != null:
		settings.hud_layout = hud_layout.to_dict()
		settings.save(hud_settings_path)

## Drop all overrides (back to the TouchUI defaults) and save.
func reset_hud_layout() -> void:
	hud_layout.reset_all()
	save_hud_layout()
	if _hud_root != null:
		rebuild_hud()

## Move one button (reference space, centre-relative). Keeps its
## scale/opacity. Returns false for unknown names. The control moves
## live; the caller saves (edit mode saves on DONE).
func move_hud_button(button_name: String, ref_pos: Vector2) -> bool:
	if not hud_layout.move_button(button_name, ref_pos):
		return false
	_apply_hud_button_rect(button_name)
	return true

## Resize one button (scale 0.5–2.0 of its reference size). Keeps its
## position/opacity. Returns false for unknown names.
func resize_hud_button(button_name: String, p_scale: float) -> bool:
	if not hud_layout.resize_button(button_name, p_scale):
		return false
	_apply_hud_button_rect(button_name)
	return true

## Set one button's opacity (0.2-1.0), keeping pos/scale; the
## control fades live, the caller saves (edit mode saves on DONE).
func set_hud_button_opacity(button_name: String, opacity: float) -> bool:
	if not hud_layout.set_opacity(button_name, opacity):
		return false
	_apply_hud_button_rect(button_name)
	return true

func _apply_hud_button_rect(button_name: String) -> void:
	var rect: Dictionary = hud_layout.button_rect(button_name)
	var pos: Vector2 = rect["pos"]
	var size: Vector2 = rect["size"]
	var opacity: float = float(rect["opacity"])
	if button_name == "JOYSTICK":
		_stick_base_pos = pos
		_apply_stick_layout(size, opacity)
		return
	if button_name == "MINIMAP":
		if minimap != null:
			minimap.position = _to_screen(pos) - size * _scale / 2.0
			minimap.size = size * _scale
			minimap.modulate = Color(1, 1, 1, opacity)
		return
	var btn: Button = _hud_buttons.get(button_name)
	if btn == null:
		return
	btn.position = _to_screen(pos) - size * _scale / 2.0
	btn.size = size * _scale
	btn.modulate = Color(1, 1, 1, opacity)

## True when a screen point lands on a HUD action/pause button:
## those touches belong to the button, never the stick.
func _is_on_hud_button(screen_pos: Vector2) -> bool:
	for key in _hud_buttons:
		var btn: Button = _hud_buttons[key]
		if btn != null and btn.is_visible_in_tree() \
				and btn.get_global_rect().has_point(screen_pos):
			return true
	if _pause_button != null and _pause_button.is_visible_in_tree() \
			and _pause_button.get_global_rect().has_point(screen_pos):
		return true
	if _scoreboard_button != null and _scoreboard_button.is_visible_in_tree() \
			and _scoreboard_button.get_global_rect().has_point(screen_pos):
		return true
	return reward_hud != null and reward_hud.pill_visible() \
		and reward_hud.pill_rect().has_point(screen_pos)

## Button (or joystick) under a screen point, "" when none. The DONE
## button is not editable, so it never matches here.
func _hud_button_at(screen_pos: Vector2) -> String:
	# Buttons draw above the joystick base, so they win the hit
	# test too — a button customised over the stick must drag the
	# button the player sees on top, not the base underneath it.
	for key in _hud_buttons:
		var btn: Button = _hud_buttons[key]
		if btn != null and btn.get_global_rect().has_point(screen_pos):
			return String(key)
	if minimap != null and minimap.get_global_rect().has_point(screen_pos):
		return "MINIMAP"
	if _stick_base != null and _stick_base.get_global_rect().has_point(screen_pos):
		return "JOYSTICK"
	return ""

func _hud_control_rect(button_name: String) -> Rect2:
	if button_name == "JOYSTICK":
		return _stick_base.get_global_rect() if _stick_base != null else Rect2()
	if button_name == "MINIMAP":
		return minimap.get_global_rect() if minimap != null else Rect2()
	var btn: Button = _hud_buttons.get(button_name)
	return btn.get_global_rect() if btn != null else Rect2()

## Drag target: top-left screen px -> centre-relative reference pos.
func _drag_hud_button_to(top_left: Vector2) -> void:
	if _edit_drag_name == "":
		return
	var rect: Dictionary = hud_layout.button_rect(_edit_drag_name)
	var size: Vector2 = (rect["size"] as Vector2) * _scale
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var centre := top_left + size / 2.0
	var ref := Vector2((centre.x - vp.x / 2.0) / _scale, (centre.y - vp.y / 2.0) / _scale)
	move_hud_button(_edit_drag_name, ref)
	_refresh_edit_readout()

func _input(event: InputEvent) -> void:
	if not hud_edit_mode:
		# Claimed stick/aim fingers are routed here, before GUI
		# hit-testing: gui_input only reaches the control under the
		# finger, so a stick/aim drag or release ending over a
		# button (or the base/AimArea boundary) was swallowed and
		# the index stranded. _input positions are viewport space,
		# same as the AimArea handler. Unclaimed indices (button
		# fingers) pass through untouched. Marking handled stops
		# the same drag/release being delivered again via gui_input.
		if event is InputEventScreenTouch:
			var touch := event as InputEventScreenTouch
			if not touch.pressed and _release_touch(touch.index):
				get_viewport().set_input_as_handled()
		elif event is InputEventScreenDrag:
			var drag := event as InputEventScreenDrag
			if drag.index != -1 and (drag.index == _stick_touch \
					or drag.index == _aim_touch):
				# _input fires even when the HUD is hidden (menu)
				# or in demo mode, where gui_input never would:
				# releases above still free the index, but a
				# still-down finger must not drag stick/aim there.
				if get_tree().paused or not visible or demo_mode:
					if drag.index == _aim_touch:
						_aim_last = drag.position
				else:
					_drag_touch(drag.index, drag.position)
				get_viewport().set_input_as_handled()
		return
	# Edit mode swallows gameplay input: a touch on a button drags
	# the button, a touch anywhere else does nothing (it must not aim
	# or move the stick), except the DONE button, which keeps working.
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _edit_done_button != null and _edit_done_button.get_global_rect().has_point(touch.position):
				return # let the DONE button have it
			for b in _edit_toolbar:
				if is_instance_valid(b) and b.get_global_rect().has_point(touch.position):
					return # RESET / SIZE buttons
			var hit := _hud_button_at(touch.position)
			if hit != "":
				_edit_drag_name = hit
				_edit_selected_name = hit
				_refresh_edit_readout()
				_edit_drag_touch = touch.index
				_edit_drag_offset = touch.position - _hud_control_rect(hit).position
			get_viewport().set_input_as_handled()
		elif touch.index == _edit_drag_touch:
			_edit_drag_name = ""
			_edit_drag_touch = -1
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _edit_drag_touch and _edit_drag_name != "":
			_drag_hud_button_to(drag.position - _edit_drag_offset)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _edit_done_button != null and _edit_done_button.get_global_rect().has_point(mb.position):
					return
				for b in _edit_toolbar:
					if is_instance_valid(b) and b.get_global_rect().has_point(mb.position):
						return
				var hit := _hud_button_at(mb.position)
				if hit != "":
					_edit_drag_name = hit
					_edit_selected_name = hit
					_refresh_edit_readout()
					_edit_drag_touch = -2 # mouse drag
					_edit_drag_offset = mb.position - _hud_control_rect(hit).position
				get_viewport().set_input_as_handled()
			elif _edit_drag_touch == -2:
				_edit_drag_name = ""
				_edit_drag_touch = -1
				get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var hit := _hud_button_at(mb.position)
			if hit != "":
				var cur: Dictionary = hud_layout.button_rect(hit)
				var base: Vector2 = FeelHudLayout.default_size(hit)
				var cur_scale := 1.0
				if base.x > 0.0:
					cur_scale = float(cur["size"].x) / base.x
				var step := 0.1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -0.1
				resize_hud_button(hit, cur_scale + step)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _edit_drag_touch == -2 and _edit_drag_name != "":
			_drag_hud_button_to(mm.position - _edit_drag_offset)
			get_viewport().set_input_as_handled()

# --- Produce one InputFrame every physics tick (§1) ---
func _physics_process(_delta: float) -> void:
	_mode_time += _delta
	# Deferred viewport-resize rebuild: land it the first tick no
	# finger owns a control (see _on_viewport_size_changed).
	if _rebuild_pending and visible and not _any_touch_held():
		rebuild_hud()
	if movement == null or combat == null:
		return
	# Gyroscope aim accumulates into this tick's look (mode / gain /
	# per-scope values from settings).
	_apply_gyro_delta(_delta)
	_gate_stick()
	var stick := _stick
	if demo_mode:
		stick = demo_stick
	# Keyboard frontend (desktop testing): same frame as the stick.
	var kb := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		kb.y += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		kb.y -= 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		kb.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		kb.x += 1.0
	if kb.length_squared() > 0.01:
		stick = kb.normalized() * minf(kb.length(), 1.0)
	var buttons := 0
	if _jump_held or Input.is_physical_key_pressed(KEY_SPACE):
		buttons |= InputFrame.Btn.JUMP
	if crouch_bit():
		buttons |= InputFrame.Btn.CROUCH
	if prone_bit():
		buttons |= InputFrame.Btn.PRONE
	if stick.length() >= STICK_TAC or Input.is_physical_key_pressed(KEY_SHIFT):
		buttons |= InputFrame.Btn.SPRINT
	if _sprint_toggled:
		buttons |= InputFrame.Btn.SPRINT_BTN
	buttons |= fire_ads_bits()
	if _grenade_held:
		buttons |= InputFrame.Btn.GRENADE
	if _use_held or Input.is_physical_key_pressed(KEY_F):
		buttons |= InputFrame.Btn.USE
	# Lean/peek (Phase 1): HUD LEAN_L/LEAN_R buttons (tap/hold from
	# settings) + keyboard Z/X, resolved in lean_side(). Bots/net
	# carry the same frame bits. Inspect is INSP + I key below.
	var lean := lean_side()
	if lean < 0:
		buttons |= InputFrame.Btn.LEAN_LEFT
	elif lean > 0:
		buttons |= InputFrame.Btn.LEAN_RIGHT
	# One-frame keyboard tap edges (holding R must not restart the
	# reload, holding Q must not swap every frame).
	var r_down: bool = Input.is_physical_key_pressed(KEY_R)
	var q_down: bool = Input.is_physical_key_pressed(KEY_Q)
	var i_down: bool = Input.is_physical_key_pressed(KEY_I)
	if i_down and not _prev_i:
		_pending_pressed |= InputFrame.Btn.INSPECT
	_prev_i = i_down
	if r_down and not _prev_r:
		_pending_pressed |= InputFrame.Btn.RELOAD
	if q_down and not _prev_q:
		_pending_pressed |= InputFrame.Btn.SWAP
	_prev_r = r_down
	_prev_q = q_down
	# Paused: produce nothing. Frames queued during pause would
	# replay as stale input on resume; held state is re-read fresh
	# next tick, edges/look from the pause are discarded.
	if get_tree().paused:
		_pending_pressed = 0
		_pending_look = Vector2.ZERO
		_pending_previewed = Vector2.ZERO
		_prev_buttons = buttons
		return
	_frame_tick += 1
	if hud_edit_mode:
		# HUD edit mode: freeze gameplay input so dragging buttons
		# cannot move/shoot/swap mid-edit. ADS held state is carried
		# so combat does not toggle ADS off underneath the editor.
		_pending_pressed = 0
		_pending_look = Vector2.ZERO
		_pending_previewed = Vector2.ZERO
		_prev_buttons = buttons
		var edit_buttons: int = InputFrame.Btn.ADS if _ads_held else 0
		movement.enqueue_input(InputFrame.new(_frame_tick, Vector2.ZERO,
			Vector2.ZERO, edit_buttons, 0, 0, _frame_tick))
		return
	# Edges from the held-mask diff. CROUCH pressed is masked out
	# here because the sim derives the crouch tap from the held
	# rising edge itself (tap crouch while running = slide).
	var pressed: int = (buttons & ~_prev_buttons & ~InputFrame.Btn.CROUCH) \
		| _pending_pressed
	var released: int = _prev_buttons & ~buttons
	_prev_buttons = buttons
	_pending_pressed = 0
	var look := _pending_look
	_pending_look = Vector2.ZERO
	_pending_previewed = Vector2.ZERO
	# Aim-assist snap, once per tick, partial strength, only while
	# the player is actually aiming (thumb down or look this tick).
	# Aim direction includes this tick's queued look so the snap
	# measures the remaining offset, not the stale pre-drag one.
	if combat.is_ads and aim_assist != null and aim_assist.enabled \
			and (_aim_touch != -1 or look != Vector2.ZERO) \
			and movement.view_rig != null:
		var dirs: Array = _collect_target_dirs()
		if not dirs.is_empty():
			var rig_rot: Vector3 = movement.view_rig.rotation
			var aim_dir: Vector3 = (Basis(Vector3.UP, rig_rot.y - look.x) \
				* Basis(Vector3.RIGHT, rig_rot.x - look.y)) * Vector3.FORWARD
			look += aim_assist.snap_once(aim_dir, dirs, true, SNAP_TICK_STRENGTH)
	movement.enqueue_input(InputFrame.new(_frame_tick, stick, look,
		buttons, pressed, released, _frame_tick))

func _unhandled_input(event: InputEvent) -> void:
	# Desktop mouse look: click to capture, ESC releases. Phone uses touch.
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and movement != null:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		_apply_mouse_delta(mm.relative)
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.keycode == KEY_ESCAPE and k.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## Hitmarker / crosshair — AAA hit confirmation (Patrick 2026-12-17).
##
## Clean-room mechanism (Warzone-style feedback, our own drawing):
## idle the crosshair is a "+" (4 cardinal ticks + centre dot); the
## frame a bullet hits, the SAME ticks rotate 45 degrees into an
## "X", four shorter star ticks fade in between them (the "*"),
## the whole mark expands and pulses (gap oscillates with decay),
## coloured by variant — body white, headshot orange-red, kill red
## + centre dot — then it settles back to "+". Patrick asked for it
## very small, with the short star arms bobbing up/down in sequence
## during the pulse so the hit reads as motion, not a static stamp.
## No yellow/gold, no
## font glyph, no separate box. Dark shadow pass under every tick
## so it reads on bright sky and dark ground alike.
## TouchUI owns variant timing/pop scale; this node owns the morph.
class_name Hitmarker
extends Control

const COL_BODY := Color(1, 1, 1, 0.95)
const COL_HEADSHOT := Color(1.0, 0.42, 0.16, 0.98) # orange-red, not gold
const COL_KILL := Color(1.0, 0.16, 0.16, 0.98)
const MORPH_SECS := 0.025 # + -> X snap (~2 frames at 60 fps)
const PULSE_SECS := 0.22 # sharp pulse: instant kick, fast decay
const HOLD_SECS := 0.34 # X stays readable ~5 frames even at 15 fps (Patrick phone)

var color: Color = COL_BODY
var tick_len := 9.0 # X tick length at morph 1 (still small, readable at low fps)
var gap := 4.0 # X centre gap half-extent at morph 1
var width := 2.6
var show_dot := false # kill variant centre dot
# Customisation (Patrick 2026-12-20 Phase 8). Defaults are the
# exact pre-Phase-8 mark. Style: 0 classic (+ -> X/star morph),
# 1 X only (no star), 2 plus (no morph, colour flash), 3 off
# (idle crosshair only, hits do not mark).
var idle_color: Color = COL_BODY # player-picked crosshair colour
var size_scale := 1.0 # 0.5-2.0 tick length
var gap_extra := 0.0 # 0-12 extra px of centre gap
var dot_enabled := true
var outline_enabled := true
var style := 0

## Apply the player's crosshair choices (settings -> TouchUI).
func apply_customisation(p_color: Color, p_size: float, p_gap: float,
		p_dot: bool, p_outline: bool, p_style: int) -> void:
	idle_color = p_color
	size_scale = clampf(p_size, 0.5, 2.0)
	gap_extra = clampf(p_gap, 0.0, 12.0)
	dot_enabled = p_dot
	outline_enabled = p_outline
	style = clampi(p_style, 0, 3)
	if style >= 2:
		morph = 0.0
		_morph_target = 0.0
	queue_redraw()
var bloom_px := 0.0 # extra idle-crosshair gap from live spread+bloom
var morph := 0.0 # 0 = "+" crosshair, 1 = X/star hitmarker
var _morph_target := 0.0
var _pulse_t := -1.0 # -1 idle, else seconds into the pulse

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(40, 40)
	size = Vector2(40, 40)
	pivot_offset = size / 2.0
	set_process(false)

## Variant colours/sizes. Called on the hit frame only.
func set_variant(headshot: bool, killed: bool) -> void:
	if killed:
		color = COL_KILL
		tick_len = 11.0
		show_dot = true
	elif headshot:
		color = COL_HEADSHOT
		tick_len = 10.0
		show_dot = false
	else:
		color = COL_BODY
		tick_len = 9.0
		show_dot = false
	queue_redraw()

## Bullet hit: morph + -> X/star and start the pulse. Repeated
## hits restart the pulse (sustained fire keeps it alive, like
## Warzone). `snap` jumps straight to X (captures/tests).
func hit_pulse(snap := false) -> void:
	if style == 3:
		return # hitmarker off: the crosshair stays idle
	_morph_target = 0.0 if style == 2 else 1.0
	_pulse_t = 0.0
	if snap:
		morph = 1.0
	set_process(true)
	queue_redraw()

## Feedback over: settle back to the "+" crosshair, white.
func clear_hit() -> void:
	_morph_target = 0.0
	_pulse_t = -1.0
	set_variant(false, false)
	set_process(true)
	queue_redraw()

## Hip-fire spread readout: idle "+" ticks spread apart with bloom.
## Only redraws on a visible change (per-frame churn guard).
func set_bloom_px(px: float) -> void:
	var v := clampf(px, 0.0, 30.0)
	if absf(v - bloom_px) > 0.5:
		bloom_px = v
		queue_redraw()

func is_morphed() -> bool:
	return morph > 0.5

## Vertical bob for one short star arm. Arms are phase-offset around
## the mark, so they ripple up/down instead of moving as one block.
## Kept to about a pixel at game size: visible motion, still tiny.
func star_arm_bob(arm: int) -> float:
	if _pulse_t < 0.0 or morph <= 0.05:
		return 0.0
	var p := clampf(_pulse_t / PULSE_SECS, 0.0, 1.0)
	var phase := p * TAU * 2.0 + float(arm) * PI / 2.0
	return sin(phase) * 1.5 * morph * (1.0 - p * 0.5)

func _process(delta: float) -> void:
	var step := delta / MORPH_SECS
	morph = move_toward(morph, _morph_target, step)
	if _pulse_t >= 0.0:
		_pulse_t += delta
		if _pulse_t >= PULSE_SECS:
			_pulse_t = -1.0
	queue_redraw()
	if morph == _morph_target and _pulse_t < 0.0:
		set_process(false) # idle "+": zero callbacks

func _draw() -> void:
	var c := size / 2.0
	# Pulse: instant outward kick on the hit frame, then a fast
	# decaying oscillation (out-in-out) — reads as a snap, not a
	# slow breath. Patrick 2026-12-17: previous pulse too slow.
	var pulse := 0.0
	if _pulse_t >= 0.0:
		var p := clampf(_pulse_t / PULSE_SECS, 0.0, 1.0)
		pulse = cos(p * TAU * 1.5) * pow(1.0 - p, 1.5) * 3.2
	# Morph interpolates angle (+ cardinal -> X diagonal), gap and
	# length; colour blends white -> variant as it morphs.
	var ang := lerpf(0.0, PI / 4.0, morph)
	var g := lerpf(3.2 + bloom_px, gap, morph) + pulse + gap_extra
	var len := (lerpf(6.0, tick_len, morph) + pulse * 0.4) * size_scale
	# Idle colour is the player's pick; a hit blends to the variant
	# colour (plus style flashes colour without morphing).
	var flash := morph
	if style == 2 and _pulse_t >= 0.0:
		flash = 1.0 - clampf(_pulse_t / HOLD_SECS, 0.0, 1.0)
	var col := idle_color.lerp(color, flash)
	if outline_enabled:
		_draw_ticks(c + Vector2(0.7, 0.7), Color(0, 0, 0, 0.75), width + 1.0, ang, g, len)
	_draw_ticks(c, col, width, ang, g, len)
	# Star ticks: shorter, between the X arms, fade in with morph —
	# the "*" read at the pulse peak. Classic style only.
	if morph > 0.05 and style == 0:
		var star_col := col
		star_col.a *= morph * 0.55
		var shadow := Color(0, 0, 0, 0.4 * morph)
		_draw_ticks(c + Vector2(0.7, 0.7), shadow, 1.1, ang + PI / 4.0, g + 2.0, len * 0.45, true)
		_draw_ticks(c, star_col, 0.9, ang + PI / 4.0, g + 2.0, len * 0.45, true)
	# Centre dot: idle crosshair dot (player toggle); the kill
	# variant dot always shows in variant red.
	if dot_enabled or show_dot:
		var dot_col := idle_color.lerp(color, flash) if show_dot else idle_color
		if outline_enabled:
			draw_circle(c + Vector2(0.7, 0.7), 1.5, Color(0, 0, 0, 0.75))
		draw_circle(c, 1.1 if not show_dot else 1.6, dot_col)

func _draw_ticks(c: Vector2, col: Color, w: float, base_ang: float,
		g: float, len: float, bob := false) -> void:
	for i in 4:
		var dir := Vector2.from_angle(base_ang + float(i) * PI / 2.0)
		var lift := Vector2(0.0, star_arm_bob(i)) if bob else Vector2.ZERO
		draw_line(c + lift + dir * g, c + lift + dir * (g + len), col, w, true)

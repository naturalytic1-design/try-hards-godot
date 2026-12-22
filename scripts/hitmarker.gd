## Hitmarker / crosshair — AAA hit confirmation (Patrick 2026-12-17).
##
## Clean-room mechanism (Warzone-style feedback, our own drawing):
## idle the crosshair is a "+" (4 cardinal ticks + centre dot); the
## frame a bullet hits, the SAME ticks rotate 45 degrees into an
## "X", four shorter star ticks fade in between them (the "*"),
## the whole mark pops (fast expand, then shrink/fade in 80-150 ms),
## coloured by variant — body white, headshot orange-red, kill red
## + centre dot — then it settles back to "+". Patrick asked for it
## very small, with the short star arms bobbing up/down in sequence
## during the pulse so the hit reads as motion, not a static stamp.
## No yellow/gold, no
## font glyph, no separate box. Dark shadow pass under every tick
## so it reads on bright sky and dark ground alike.
## TouchUI owns the readable hold + its scale pop; this node owns
## the morph and the pop envelope (they stack, neither replaces).
class_name Hitmarker
extends Control

const COL_BODY := Color(1, 1, 1, 0.95)
const COL_HEADSHOT := Color(1.0, 0.42, 0.16, 0.98) # orange-red, not gold
const COL_KILL := Color(1.0, 0.16, 0.16, 0.98)
const MORPH_SECS := 0.025 # + -> X snap (~2 frames at 60 fps)
# Pop envelope per variant [body, headshot, kill]: total expand ->
# shrink/fade feel stays inside 80-150 ms, bigger + longer the
# stronger the hit. The X itself then holds at resting size for
# HOLD_SECS (TouchUI timer) so it stays readable at 15 fps; the
# pop is the motion, the hold is the read. PULSE_SECS is kept as
# the longest (kill) pop for existing callers/tests.
const POP_SECS := [0.09, 0.115, 0.15]
const POP_AMP := [0.12, 0.20, 0.32] # peak extra scale fraction
const POP_AMP_CAP := 0.42 # stacked rapid hits never exceed this
const PULSE_SECS := 0.15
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
var opacity := 1.0 # 0.2-1.0 whole-mark alpha (settings)
var thickness_scale := 1.0 # 0.5-2.0 tick width (settings)

## Apply the player's crosshair choices (settings -> TouchUI).
func apply_customisation(p_color: Color, p_size: float, p_gap: float,
		p_dot: bool, p_outline: bool, p_style: int,
		p_opacity: float = 1.0, p_thickness: float = 1.0) -> void:
	idle_color = p_color
	size_scale = clampf(p_size, 0.5, 2.0)
	gap_extra = clampf(p_gap, 0.0, 12.0)
	dot_enabled = p_dot
	outline_enabled = p_outline
	style = clampi(p_style, 0, 3)
	opacity = clampf(p_opacity, 0.2, 1.0)
	thickness_scale = clampf(p_thickness, 0.5, 2.0)
	if style >= 2:
		morph = 0.0
		_morph_target = 0.0
	if style == 3: # off: no pop may linger from a previous style
		_pop_intensity = 0.0
		_pop_decay = 0.0
		_pulse_t = -1.0
	queue_redraw()
var bloom_px := 0.0 # extra idle-crosshair gap from live spread+bloom
var morph := 0.0 # 0 = "+" crosshair, 1 = X/star hitmarker
var _morph_target := 0.0
var _pulse_t := -1.0 # -1 idle, else seconds since the pop started
var _variant_rank := 0 # 0 body, 1 headshot, 2 kill (displayed)
var _pending_rank := -1 # rank of the hit set_variant just announced
var _pop_intensity := 0.0 # live extra scale fraction; decays to 0
var _pop_decay := 0.0 # intensity per second (amp / pop secs)

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(40, 40)
	size = Vector2(40, 40)
	pivot_offset = size / 2.0
	set_process(false)

## Variant colours/sizes. Called on the hit frame only. While a
## pop is live a weaker hit never downgrades the displayed variant
## (kill red does not drop to body white mid-pop); it still stacks
## intensity via _pending_rank. Upgrades always apply at once.
func set_variant(headshot: bool, killed: bool) -> void:
	var rank := 2 if killed else (1 if headshot else 0)
	_pending_rank = rank
	if _pop_intensity > 0.001 and rank < _variant_rank:
		queue_redraw()
		return
	_variant_rank = rank
	if killed:
		color = COL_KILL
		tick_len = 11.0
		gap = 4.4
		show_dot = true
	elif headshot:
		color = COL_HEADSHOT
		tick_len = 10.0
		gap = 4.2
		show_dot = false
	else:
		color = COL_BODY
		tick_len = 9.0
		gap = 3.8
		show_dot = false
	queue_redraw()

## Bullet hit: morph + -> X/star and pop. The pop lands at full
## amplitude on the hit frame (no slow attack), then shrinks and
## fades linearly over POP_SECS[rank]. Rapid hits STACK: each adds
## its amplitude on top of whatever intensity is still live
## (capped), so sustained fire reads hotter and a weaker hit can
## never restart the envelope at a smaller size. `snap` jumps
## straight to X (captures/tests).
func hit_pulse(snap := false) -> void:
	if style == 3:
		_pending_rank = -1
		return # hitmarker off: the crosshair stays idle
	_morph_target = 0.0 if style == 2 else 1.0
	var rank := _pending_rank if _pending_rank >= 0 else _variant_rank
	_pending_rank = -1
	var was_active := _pop_intensity > 0.001
	_pop_intensity = minf(POP_AMP_CAP, _pop_intensity + POP_AMP[rank])
	var decay: float = POP_AMP[rank] / POP_SECS[rank]
	# A stacked pop decays at least as fast as its strongest hit,
	# so stacking adds size, not a long slow tail.
	_pop_decay = maxf(_pop_decay, decay) if was_active else decay
	if _pulse_t < 0.0:
		_pulse_t = 0.0
	if snap and style != 2:
		morph = 1.0
	set_process(true)
	queue_redraw()

## Live pop scale multiplier (1.0 at rest). TouchUI's own scale
## pop multiplies on top of this; neither cancels the other.
func pop_scale() -> float:
	return 1.0 + _pop_intensity

func pop_intensity() -> float:
	return _pop_intensity

func pop_active() -> bool:
	return _pop_intensity > 0.001

## Feedback over: settle back to the "+" crosshair, white.
func clear_hit() -> void:
	_morph_target = 0.0
	_pulse_t = -1.0
	_pop_intensity = 0.0
	_pop_decay = 0.0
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
	if _pulse_t < 0.0 or morph <= 0.05 or _pop_intensity <= 0.001:
		return 0.0
	# Phase runs on pop age (stacked hits keep the ripple going
	# instead of restarting it); amplitude fades with intensity.
	var phase := (_pulse_t / PULSE_SECS) * TAU * 2.0 + float(arm) * PI / 2.0
	var fade := clampf(_pop_intensity / POP_AMP[_variant_rank], 0.0, 1.0)
	return sin(phase) * 1.5 * morph * fade

func _process(delta: float) -> void:
	var step := delta / MORPH_SECS
	morph = move_toward(morph, _morph_target, step)
	if _pop_intensity > 0.0:
		# Shrink/fade: linear decay lands a lone pop exactly on
		# POP_SECS[rank]; stacked intensity takes proportionally
		# longer, which is the sustained-fire read.
		_pop_intensity = maxf(0.0, _pop_intensity - _pop_decay * delta)
		_pulse_t += delta
		if _pop_intensity <= 0.0:
			_pulse_t = -1.0
			_pop_decay = 0.0
	queue_redraw()
	if morph == _morph_target and _pop_intensity <= 0.0:
		set_process(false) # idle "+": zero callbacks

func _draw() -> void:
	var c := size / 2.0
	# Pop: full amplitude on the hit frame, then shrink/fade over
	# 80-150 ms (see POP_SECS). It scales gap, length, width and
	# dot together so the whole mark breathes as one piece.
	# Bloom and the player's gap_extra stay unscaled: bloom is a
	# spread readout, not part of the mark, and at rest (pop 1.0)
	# the geometry is exactly the pre-pop mark.
	var pop := pop_scale()
	var pop_fade := clampf(_pop_intensity / POP_AMP[_variant_rank], 0.0, 1.0)
	# Morph interpolates angle (+ cardinal -> X diagonal), gap and
	# length; colour blends white -> variant as it morphs.
	var ang := lerpf(0.0, PI / 4.0, morph)
	var g := lerpf(3.2, gap, morph) * pop + bloom_px * (1.0 - morph) + gap_extra
	var len := lerpf(6.0, tick_len, morph) * pop * size_scale
	var w := width * thickness_scale * (1.0 + _pop_intensity * 0.7)
	# Idle colour is the player's pick; a hit blends to the variant
	# colour (plus style flashes colour without morphing, fading
	# with the pop instead of lingering for the whole hold).
	var flash := morph
	if style == 2:
		flash = pop_fade
	var col := idle_color.lerp(color, flash)
	col.a *= opacity
	if outline_enabled:
		_draw_ticks(c + Vector2(0.7, 0.7), Color(0, 0, 0, 0.75 * opacity), w + 1.0, ang, g, len)
	_draw_ticks(c, col, w, ang, g, len)
	# Star ticks: shorter, between the X arms — the "*" read at the
	# pop peak, fading out as the pop shrinks. Classic style only.
	if morph > 0.05 and style == 0 and pop_fade > 0.01:
		var star_col := col
		star_col.a *= morph * 0.55 * pop_fade
		var shadow := Color(0, 0, 0, 0.4 * morph * pop_fade)
		_draw_ticks(c + Vector2(0.7, 0.7), shadow, 1.1, ang + PI / 4.0, g + 2.0, len * 0.45, true)
		_draw_ticks(c, star_col, 0.9, ang + PI / 4.0, g + 2.0, len * 0.45, true)
	# Centre dot: idle crosshair dot (player toggle); the kill
	# variant dot always shows in variant red.
	# Kill confirm: broken orange ring snaps around the X.
	if show_dot and morph > 0.05:
		var rr := (gap + tick_len + 5.0) * pop
		var rc := Color(COL_KILL, 0.85 * morph * opacity)
		draw_arc(c, rr, -2.6, -1.15, 20, rc, 2.0, true)
		draw_arc(c, rr, 0.55, 2.0, 20, rc, 2.0, true)
	if dot_enabled or show_dot:
		var dot_col := idle_color.lerp(color, flash) if show_dot else idle_color
		dot_col.a *= opacity
		if outline_enabled:
			draw_circle(c + Vector2(0.7, 0.7), 1.5 * pop, Color(0, 0, 0, 0.75 * opacity))
		draw_circle(c, (1.1 if not show_dot else 1.6) * pop, dot_col)

func _draw_ticks(c: Vector2, col: Color, w: float, base_ang: float,
		g: float, len: float, bob := false) -> void:
	# Tapered blade ticks (flagship pass): wide at the root, pointed
	# at the tip — reads as a machined mark, not four sticks.
	for i in 4:
		var dir := Vector2.from_angle(base_ang + float(i) * PI / 2.0)
		var side := Vector2(-dir.y, dir.x)
		var lift := Vector2(0.0, star_arm_bob(i)) if bob else Vector2.ZERO
		var root := c + lift + dir * g
		var tip := c + lift + dir * (g + len)
		draw_colored_polygon(PackedVector2Array([
			root - side * w * 0.62, root + side * w * 0.62,
			tip + side * w * 0.16, tip - side * w * 0.16]), col)

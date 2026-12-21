## FeelDamageNumbers — one-frame hit feedback, standalone (gap #8a).
##
## The hitmarker + damage number + crosshair pulse are ONE feedback
## event on a confirmed hit (CODM playbook §11: all three channels the
## same frame). This node owns the damage-number half + the pulse API;
## the hitmarker itself and the hit sound already live in TouchUI /
## AudioManager. Pooled labels (no Instantiate per shot — the GC-spike
## rule from §11), max 8 live numbers, oldest reused.
##
## WIRING (post-prototype, in touch_ui._on_hit_confirmed):
##   damage_numbers.show_damage_number(_screen_pos_of_hit, _damage, killed, _headshot)
##   damage_numbers.pulse_crosshair(_crosshair)
## The hit position is a SCREEN position (the HUD projects the world
## hit point with the camera); this node never touches the 3D scene,
## so it is unit-testable headless.
##   show_damage_number(screen_pos, amount, killed=false, headshot=false)
##   pulse_crosshair(target: Control) — scales the target 1.0 -> 1.35 -> 1.0 over 0.12 s
class_name FeelDamageNumbers
extends CanvasLayer

const DISPLAY_FONT: Font = preload("res://fonts/BarlowCondensed-Bold.ttf")
const POOL_SIZE := 8 # max live numbers; oldest is reused, never more
const LIFETIME_SECS := 0.75 # a number lives under a second
const RISE_PX_PER_SEC := 90.0 # floats upward while fading
const FADE_START := 0.42 # full alpha until here, then fades out
const NORMAL_SIZE := 42
const HEADSHOT_SIZE := 50
const KILL_SIZE := 60
const COL_NORMAL := Color(1, 1, 1, 0.95)
# Patrick 2026-12-17: no yellow/gold hit feedback. Headshot reads
# orange-red (matches the hitmarker ticks), kill red.
const COL_HEADSHOT := Color(1.0, 0.42, 0.16, 0.98)
const COL_KILL := Color(1.0, 0.16, 0.16, 0.98)

var _pool: Array[Label] = []
var _pool_age: Array[float] = [] # -1 = free, else seconds alive
var _pool_start: Array[Vector2] = []
var _next := 0
var _total_spawned := 0
# Accumulated mode (Patrick 2026-12-20, Blood Strike "Classic
# Accumulated" mechanism, clean-room): hits on the SAME target stack
# into one growing number instead of flooding the reticle. Resets
# after ACCUM_WINDOW_SECS with no hit, on target switch, and after
# a kill (the kill shows the final total, then the stack clears).
const ACCUM_WINDOW_SECS := 1.2
var _accum_total := 0.0
var _accum_target := ""
var _accum_slot := -1
var _accum_age := 0.0 # seconds since last stacked hit
var _accum_head := false # any headshot in the current stack
var size_scale := 1.0 # Phase 8 player size 0.6-1.6 (1 = old sizes)
var _pulse_target: Control = null
var _pulse_t := -1.0 # -1 = no pulse running
const PULSE_SECS := 0.12
const PULSE_PEAK := 1.35

func _ready() -> void:
	layer = 12 # above the HUD (layer 10), below the settings panel (30)
	var slanted := FontVariation.new()
	slanted.base_font = DISPLAY_FONT
	slanted.variation_transform = Transform2D(Vector2(1, 0), Vector2(-0.12, 1), Vector2.ZERO)
	for i in POOL_SIZE:
		var l := Label.new()
		l.name = "DamageNumber%d" % i
		l.add_theme_font_override("font", slanted)
		l.add_theme_font_size_override("font_size", NORMAL_SIZE)
		l.add_theme_color_override("font_color", COL_NORMAL)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		l.add_theme_constant_override("outline_size", 9)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(l)
		_deactivate(l) # pooled: hidden + process-disabled, zero idle cost
		_pool.append(l)
		_pool_age.append(-1.0)
		_pool_start.append(Vector2.ZERO)
	set_process(false) # idle pool: zero callbacks until the next hit


static func _activate(l: Label) -> void:
	l.process_mode = Node.PROCESS_MODE_INHERIT
	l.visible = true


static func _deactivate(l: Label) -> void:
	l.visible = false
	l.process_mode = Node.PROCESS_MODE_DISABLED

## Spawn one floating number. `amount` is the damage dealt (0 for a
## dummy/practice hit — still shows, like the dummy hitmarker).
## Returns the label used (the pool slot), so tests can inspect it.
func show_damage_number(screen_pos: Vector2, amount: float, killed: bool = false, headshot: bool = false) -> Label:
	var l: Label = _pool[_next]
	var slot := _next
	_next = (_next + 1) % POOL_SIZE
	l.text = "%d" % int(round(amount))
	l.add_theme_font_size_override("font_size", int(round(
		(KILL_SIZE if killed else (HEADSHOT_SIZE if headshot else NORMAL_SIZE))
		* size_scale)))
	l.add_theme_color_override("font_color", COL_KILL if killed else (COL_HEADSHOT if headshot else COL_NORMAL))
	# Centre the label on the hit point (its size is set before positioning).
	l.size = Vector2(120, 50)
	l.pivot_offset = l.size / 2.0
	l.scale = Vector2.ONE * 1.5 # hard pop-in, decays fast in _process
	l.position = screen_pos - l.size / 2.0
	_activate(l)
	set_process(true)
	l.modulate = Color(1, 1, 1, 1)
	_pool_age[slot] = 0.0
	_pool_start[slot] = l.position
	_total_spawned += 1
	return l

## Accumulated hit: stack onto the live number for this target.
## Returns the label. Kill finalises (red, biggest) and clears.
func show_accumulated(screen_pos: Vector2, amount: float, killed: bool = false,
		headshot: bool = false, target_key: String = "") -> Label:
	if target_key == "" or target_key != _accum_target or _accum_slot < 0 \
			or _pool_age[_accum_slot] < 0.0:
		_accum_total = 0.0
		_accum_head = false
		_accum_target = target_key
		_accum_slot = _next
	_accum_total += amount
	_accum_head = _accum_head or headshot
	_accum_age = 0.0
	# Reuse the stack's own label in place: reposition to the latest
	# hit point, refresh age so it holds while the spray lands.
	var slot := _accum_slot
	_next = slot # show_damage_number takes _next; point it at our slot
	var l := show_damage_number(screen_pos, _accum_total, killed,
		headshot or _accum_head)
	# Size grows a little with the total: 100+ (a full-health kill
	# stack) reads bigger than the first 10.
	if not killed:
		var grow := int(minf(_accum_total / 100.0, 1.0) * 10.0)
		l.add_theme_font_size_override("font_size", int(round(
			((HEADSHOT_SIZE if _accum_head else NORMAL_SIZE) + grow)
			* size_scale)))
	_pool_age[slot] = 0.0
	if killed:
		_accum_total = 0.0
		_accum_target = ""
		_accum_slot = -1
		_accum_head = false
	return l

func accumulated_total() -> float:
	return _accum_total

## Crosshair pulse: the HUD passes its own crosshair Control, this
## node scales it 1.0 -> 1.35 -> 1.0 over 0.12 s (the hitmarker
## duration). A second hit restarts the pulse from the peak.
func pulse_crosshair(target: Control) -> void:
	if target == null:
		return
	_pulse_target = target
	_pulse_t = 0.0
	set_process(true)
	target.pivot_offset = target.size / 2.0
	target.scale = Vector2.ONE * PULSE_PEAK

func active_count() -> int:
	var n := 0
	for age in _pool_age:
		if age >= 0.0:
			n += 1
	return n

func total_spawned() -> int:
	return _total_spawned

func _process(delta: float) -> void:
	if _accum_slot >= 0:
		_accum_age += delta
		if _accum_age >= ACCUM_WINDOW_SECS:
			_accum_total = 0.0
			_accum_target = ""
			_accum_slot = -1
			_accum_head = false
		elif _pool_age[_accum_slot] >= 0.0:
			# Hold the stack readable while hits keep landing: pin
			# its age just before fade until the window closes.
			_pool_age[_accum_slot] = minf(_pool_age[_accum_slot], FADE_START - 0.01)
	for i in POOL_SIZE:
		if _pool_age[i] < 0.0:
			continue
		_pool_age[i] += delta
		var age: float = _pool_age[i]
		if age >= LIFETIME_SECS:
			_deactivate(_pool[i])
			_pool_age[i] = -1.0
			continue
		_pool[i].position = _pool_start[i] + Vector2(0, -RISE_PX_PER_SEC * age)
		_pool[i].scale = _pool[i].scale.move_toward(Vector2.ONE, delta * 4.5)
		if age > FADE_START:
			var a := 1.0 - (age - FADE_START) / (LIFETIME_SECS - FADE_START)
			_pool[i].modulate = Color(1, 1, 1, clampf(a, 0.0, 1.0))
	if _pulse_t >= 0.0 and _pulse_target != null:
		_pulse_t += delta
		if _pulse_t >= PULSE_SECS:
			_pulse_target.scale = Vector2.ONE
			_pulse_target = null
			_pulse_t = -1.0
		else:
			# Pop on the hit frame (peak), then decay back to 1.0 —
			# the same shape as the hitmarker's kill pop.
			var p: float = _pulse_t / PULSE_SECS
			var s: float = 1.0 + (PULSE_PEAK - 1.0) * (1.0 - p)
			_pulse_target.scale = Vector2.ONE * s
	if active_count() == 0 and _pulse_t < 0.0:
		set_process(false) # idle again: zero callbacks until next hit

## InputFrame — ENGINE-SPEC §1 input layer (Step 1).
##
## One frame per physics tick, produced by a frontend (TouchUI
## touch/keyboard/mouse today; bots in Step 5 and netcode in Step 7
## later) and consumed ONLY by the simulation (PlayerMovement +
## PlayerCombat). The simulation never reads touch events or the
## Input singleton — it reads frames. That is the seam that makes
## bots, replay and server-authoritative netcode possible without
## touching gameplay code: a bot or a remote client is just another
## producer enqueueing frames into PlayerMovement.enqueue_input().
##
## Field conventions (identical to the pre-seam field feed, so feel
## is preserved exactly):
## - move: x = strafe right, y = forward (stick up = +1). Magnitude
##   is the speed fraction; the stick may report up to ~1.16 past
##   the edge (tac sprint), the sim clamps the wish magnitude to 1.
## - look_delta: radians (x = yaw, y = pitch), ALREADY scaled by
##   the producer (touch gain, per-scope sensitivity, aim assist,
##   gyro). The sim applies it to the view rig verbatim:
##   yaw -= look_delta.x, pitch = clamp(pitch - look_delta.y).
## - buttons: held bitmask (Button bits). pressed / released: the
##   edges that happened since the previous tick. Edges are
##   producer-computed so a replayed/remote frame carries them
##   explicitly instead of the sim diffing held states.
## - tick: producer tick number, strictly increasing per producer.
##   The sim records the last consumed tick (combat dedupes on it);
##   netcode will use it for prediction/reconciliation (§8).
## - render_tick: the tick whose rendered frame the player was
##   looking at when this input was produced (lag-compensation
##   rewind seam, §8: server rewinds hitboxes up to 200 ms).
##   Producers stamp it with their current tick today (no render
##   interpolation offset exists yet); the field + wire form land
##   now so netcode needs no format change. Defaults to tick.
class_name InputFrame
extends RefCounted

enum Btn {
	JUMP = 1,
	CROUCH = 2, # held = crouch/dive/g-slide hold; pressed edge = crouch TAP (slide entry / prone exit)
	SPRINT = 4, # tac-sprint request (Shift / stick past edge)
	FIRE = 8,
	ADS = 16,
	RELOAD = 32,
	SLIDE = 64, # slide tap edge (bots); players slide with crouch while running — no slide button
	SWAP = 128,
	KNIFE = 256,
	GRENADE = 512, # held = charging; released edge = throw (sim times the hold)
	INSPECT = 1024, # pressed edge = start weapon inspect (§4/§5, Step 2)
	LEAN_LEFT = 2048, # held = lean left (§3 Layer C spine roll)
	LEAN_RIGHT = 4096, # held = lean right
	SPRINT_BTN = 8192,
	PRONE = 16384, # held = prone button (Phase 2; only sent when prone button shown)
	THROW = 32768, # pressed edge = split-throw quick full-power throw (Phase 2)
	USE = 65536, # held = context use (Phase 4: hold to revive / tap to plate up) # dedicated SPRINT button toggled ON: sprint (5.5) in stick direction without full deflection; stick past edge / Shift (SPRINT) stays tac (7.0)
}

var tick: int = 0
var render_tick: int = 0
var move: Vector2 = Vector2.ZERO
var look_delta: Vector2 = Vector2.ZERO
var buttons: int = 0
var pressed: int = 0
var released: int = 0

func _init(p_tick: int = 0, p_move: Vector2 = Vector2.ZERO,
		p_look_delta: Vector2 = Vector2.ZERO, p_buttons: int = 0,
		p_pressed: int = 0, p_released: int = 0,
		p_render_tick: int = -1) -> void:
	tick = p_tick
	render_tick = p_tick if p_render_tick < 0 else p_render_tick
	move = p_move
	look_delta = p_look_delta
	buttons = p_buttons
	pressed = p_pressed
	released = p_released

func is_held(button: int) -> bool:
	return (buttons & button) != 0

func was_pressed(button: int) -> bool:
	return (pressed & button) != 0

func was_released(button: int) -> bool:
	return (released & button) != 0

## A copy with edges and look cleared — what the sim reuses when a
## producer misses a tick (held state persists, one-shot actions do
## not repeat).
func held_only(p_tick: int) -> InputFrame:
	return InputFrame.new(p_tick, move, Vector2.ZERO, buttons, 0, 0, render_tick)

func duplicate_frame() -> InputFrame:
	return InputFrame.new(tick, move, look_delta, buttons, pressed, released, render_tick)

## Wire form for Step 7 netcode / replay files. Plain types only.
func to_dict() -> Dictionary:
	return {
		"tick": tick,
		"render_tick": render_tick,
		"move": [move.x, move.y],
		"look": [look_delta.x, look_delta.y],
		"buttons": buttons,
		"pressed": pressed,
		"released": released,
	}

static func from_dict(d: Dictionary) -> InputFrame:
	var m: Array = d.get("move", [0.0, 0.0])
	var l: Array = d.get("look", [0.0, 0.0])
	return InputFrame.new(
		int(d.get("tick", 0)),
		Vector2(float(m[0]), float(m[1])),
		Vector2(float(l[0]), float(l[1])),
		int(d.get("buttons", 0)),
		int(d.get("pressed", 0)),
		int(d.get("released", 0)),
		int(d.get("render_tick", d.get("tick", 0))))

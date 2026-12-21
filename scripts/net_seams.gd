## NetSeams — ENGINE-SPEC §8 networking seams (transport-free).
##
## Patrick lifted the FPV gate Dec 12 17:00 WAT and ordered the
## remaining features built; §8 is first. LAN itself stays PARKED:
## nothing here opens a socket, starts discovery, or changes the
## existing TryHardsNetManager behaviour. These are the pure,
## testable pieces a server-authoritative transport will plug into:
##
## - Fixed tick clock (60 Hz sim) + snapshot cadence (20 Hz, inside
##   the spec's 20-30 Hz band).
## - InputBuffer: client command redundancy (each packet carries the
##   last 3 InputFrames, so one dropped packet loses no input),
##   server-side dedupe/out-of-order rejection, and held-only fill
##   for a tick whose frame never arrived (edges never repeat).
## - Snapshot wire packing with quantized position (1 cm) and
##   angles (0.001 rad) per §8 "position (quantized)".
## - History: per-peer snapshot ring for lag compensation. Rewind
##   is capped at 200 ms (12 ticks @60 Hz); a render_tick from the
##   future or older than the cap is rejected/clamped explicitly,
##   never silently trusted (anti-cheat seam).
## - Predictor: client prediction bookkeeping + reconciliation.
##   The movement step itself is injected as a Callable so the
##   exact PlayerMovement step can be replayed later; this class
##   owns only the ack/error/replay accounting.
## - Loopback: in-process client<->server queues with simulated
##   latency in ticks, so offline mode runs the same input/snapshot
##   loop §8 requires ("Net as a local loopback") and tests can
##   prove the loop without a network.
## - Room codes: 6-character unambiguous join codes (Armour study
##   lesson: room-code join UX over raw IP). Codec/validation only;
##   wiring it to discovery is LAN work and stays parked.
##
## Three-way state split (FPSSample lesson): authoritative state is
## what the server snapshot says (PlayerSnapshot from the wire),
## predicted state is Predictor's local replay, rendered state is
## PlayerSnapshot.Buffer's interpolated sample. They are separate
## objects on purpose; never write rendered state back into either
## of the other two.
##
## devloglogan's MultiplayerFPSTutorial (MIT) was reviewed for this
## step: its MultiplayerSpawner/Synchronizer model is owner-
## authoritative and does not fit §8 server-authoritative input, so
## no code was taken; nothing to credit for this file.
class_name NetSeams
extends RefCounted

const TICK_RATE := 60
const SNAPSHOT_RATE := 20 # Hz; spec band 20-30
const SNAPSHOT_EVERY_TICKS := TICK_RATE / SNAPSHOT_RATE # 3
const MAX_REWIND_TICKS := 12 # 200 ms @ 60 Hz (spec cap)
const INPUT_REDUNDANCY := 3 # frames per input packet
const POS_QUANTUM := 0.01 # metres
const ANGLE_QUANTUM := 0.001 # radians
const ROOM_CODE_LENGTH := 6
const ROOM_CODE_ALPHABET := "ABCDEFGHJKMNPQRSTUVWXYZ23456789" # no 0/O/1/I/L

static func should_snapshot(tick: int) -> bool:
	return tick >= 0 and tick % SNAPSHOT_EVERY_TICKS == 0

static func tick_to_seconds(tick: int) -> float:
	return float(tick) / float(TICK_RATE)

# --- Quantized snapshot wire form -----------------------------------

static func quantize(value: float, quantum: float) -> int:
	return int(round(value / quantum))

static func dequantize(value: int, quantum: float) -> float:
	return float(value) * quantum

## PlayerSnapshot -> compact wire Dictionary (ints for position and
## angles; discrete state verbatim). Includes the full §8 replicated
## set: position, yaw, pitch, movement state, weapon id/state,
## ammo, health, armor, outfit id, alive.
static func pack_snapshot(s: PlayerSnapshot) -> Dictionary:
	return {
		"tick": s.tick,
		"pos": [quantize(s.position.x, POS_QUANTUM),
			quantize(s.position.y, POS_QUANTUM),
			quantize(s.position.z, POS_QUANTUM)],
		"yaw": quantize(s.yaw, ANGLE_QUANTUM),
		"pitch": quantize(s.pitch, ANGLE_QUANTUM),
		"movement_state": s.movement_state,
		"weapon_id": s.weapon_id,
		"weapon_state": s.weapon_state,
		"stance": s.stance,
		"speed": quantize(s.speed, POS_QUANTUM),
		"move_dir": [quantize(s.move_dir.x, ANGLE_QUANTUM),
			quantize(s.move_dir.y, ANGLE_QUANTUM)],
		"ads": s.ads,
		"lean": quantize(s.lean, ANGLE_QUANTUM),
		"ladder_dir": s.ladder_dir,
		"ammo": s.ammo,
		"health": s.health,
		"armor": s.armor,
		"outfit_id": s.outfit_id,
		"alive": s.alive,
	}

static func unpack_snapshot(d: Dictionary) -> PlayerSnapshot:
	var s := PlayerSnapshot.new()
	s.tick = int(d.get("tick", 0))
	s.time = tick_to_seconds(s.tick)
	var p: Array = d.get("pos", [0, 0, 0])
	s.position = Vector3(
		dequantize(int(p[0]), POS_QUANTUM),
		dequantize(int(p[1]), POS_QUANTUM),
		dequantize(int(p[2]), POS_QUANTUM))
	s.yaw = dequantize(int(d.get("yaw", 0)), ANGLE_QUANTUM)
	s.pitch = dequantize(int(d.get("pitch", 0)), ANGLE_QUANTUM)
	s.movement_state = int(d.get("movement_state", 0))
	s.weapon_id = String(d.get("weapon_id", ""))
	s.weapon_state = int(d.get("weapon_state", 0))
	s.stance = int(d.get("stance", PlayerSnapshot.Stance.STAND))
	s.speed = dequantize(int(d.get("speed", 0)), POS_QUANTUM)
	var md: Array = d.get("move_dir", [0, 1000])
	s.move_dir = Vector2(
		dequantize(int(md[0]), ANGLE_QUANTUM),
		dequantize(int(md[1]), ANGLE_QUANTUM))
	s.ads = bool(d.get("ads", false))
	s.lean = dequantize(int(d.get("lean", 0)), ANGLE_QUANTUM)
	s.ladder_dir = int(d.get("ladder_dir", 0))
	s.ammo = int(d.get("ammo", 0))
	s.health = int(d.get("health", 100))
	s.armor = int(d.get("armor", 0))
	s.outfit_id = String(d.get("outfit_id", "default"))
	s.alive = bool(d.get("alive", true))
	return s

# --- Room codes ------------------------------------------------------

## Deterministic from a seed so tests/hosts can reproduce a code;
## hosts seed it from a random source in real use.
static func make_room_code(seed_value: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var code := ""
	for i in ROOM_CODE_LENGTH:
		code += ROOM_CODE_ALPHABET[rng.randi_range(0, ROOM_CODE_ALPHABET.length() - 1)]
	return code

static func normalize_room_code(raw: String) -> String:
	return raw.strip_edges().to_upper().replace("-", "").replace(" ", "")

static func valid_room_code(raw: String) -> bool:
	var code := normalize_room_code(raw)
	if code.length() != ROOM_CODE_LENGTH:
		return false
	for i in code.length():
		if not ROOM_CODE_ALPHABET.contains(code[i]):
			return false
	return true

# --- Input command buffer (redundancy + dedupe + held fill) ---------

class InputBuffer:
	extends RefCounted

	var _frames: Dictionary = {} # tick -> InputFrame
	var _highest_tick := -1
	var last_consumed_tick := -1

	## Record a locally produced frame (client side) or a received
	## frame (server side). Returns false for duplicates and for
	## frames at/behind the consumed tick (stale replays).
	func push(frame: InputFrame) -> bool:
		if frame == null or frame.tick <= last_consumed_tick:
			return false
		if _frames.has(frame.tick):
			return false
		_frames[frame.tick] = frame.duplicate_frame()
		_highest_tick = maxi(_highest_tick, frame.tick)
		return true

	## Client packet: the newest INPUT_REDUNDANCY frames as dicts,
	## oldest first. One lost packet still delivers every input.
	func build_packet() -> Array:
		var ticks: Array = _frames.keys()
		ticks.sort()
		var out: Array = []
		for t in ticks.slice(maxi(0, ticks.size() - NetSeams.INPUT_REDUNDANCY)):
			out.append((_frames[t] as InputFrame).to_dict())
		return out

	## Server side: ingest a packet, returns how many frames were
	## new (duplicates from redundancy are expected and dropped).
	func receive_packet(packet: Array) -> int:
		var added := 0
		for d in packet:
			if d is Dictionary and push(InputFrame.from_dict(d)):
				added += 1
		return added

	## The frame the server sim consumes for `tick`: the exact frame
	## if it arrived, else a held-only fill from `previous` (held
	## buttons persist, edges/look do not repeat), else null before
	## any input exists. Consuming advances the ack watermark.
	func pop_for_tick(tick: int, previous: InputFrame) -> InputFrame:
		last_consumed_tick = maxi(last_consumed_tick, tick)
		if _frames.has(tick):
			var f: InputFrame = _frames[tick]
			_frames.erase(tick)
			return f
		if previous != null:
			return previous.held_only(tick)
		return null

	func highest_tick() -> int:
		return _highest_tick

	func pending_count() -> int:
		return _frames.size()

	## Drop everything at/behind an ack (client trimming history
	## the server has confirmed).
	func trim_through(tick: int) -> void:
		for t in _frames.keys():
			if int(t) <= tick:
				_frames.erase(t)

# --- Lag-compensation history ---------------------------------------

class History:
	extends RefCounted

	const MAX_HISTORY_TICKS := 60 # keep 1 s; rewind cap is tighter

	var _by_peer: Dictionary = {} # peer_id -> Array[PlayerSnapshot]

	func record(peer_id: int, snap: PlayerSnapshot) -> void:
		if snap == null:
			return
		if not _by_peer.has(peer_id):
			_by_peer[peer_id] = []
		var ring: Array = _by_peer[peer_id]
		if not ring.is_empty() and snap.tick <= (ring[-1] as PlayerSnapshot).tick:
			return # out-of-order/duplicate tick cannot be rewound to
		ring.append(snap.duplicate_snapshot())
		while ring.size() > MAX_HISTORY_TICKS:
			ring.pop_front()

	## Rewind a peer to what the shooter saw at `render_tick`, as of
	## server tick `server_tick`. Returns {ok, reason, snapshot,
	## used_tick}. Future render ticks are rejected outright; ticks
	## older than the 200 ms cap clamp to the cap and say so.
	func rewind(peer_id: int, render_tick: int, server_tick: int) -> Dictionary:
		if render_tick > server_tick:
			return {"ok": false, "reason": "future_render_tick",
				"snapshot": null, "used_tick": -1}
		if not _by_peer.has(peer_id) or (_by_peer[peer_id] as Array).is_empty():
			return {"ok": false, "reason": "no_history",
				"snapshot": null, "used_tick": -1}
		var clamped := false
		var want := render_tick
		if server_tick - want > NetSeams.MAX_REWIND_TICKS:
			want = server_tick - NetSeams.MAX_REWIND_TICKS
			clamped = true
		var ring: Array = _by_peer[peer_id]
		var best: PlayerSnapshot = null
		for s in ring:
			if (s as PlayerSnapshot).tick <= want:
				best = s
			else:
				break
		if best == null:
			return {"ok": false, "reason": "before_history",
				"snapshot": null, "used_tick": -1}
		return {"ok": true,
			"reason": "clamped_to_200ms" if clamped else "exact",
			"snapshot": best.duplicate_snapshot(),
			"used_tick": best.tick}

	func forget(peer_id: int) -> void:
		_by_peer.erase(peer_id)

# --- Client prediction / reconciliation ------------------------------

class Predictor:
	extends RefCounted

	## Phase A (seq/ack/correction): the live 20 Hz state packet
	## carries a monotonic seq; the client records its predicted
	## (locally simulated) position per seq here, the server acks
	## seq + its validated position, and correction_for_ack()
	## turns the drift at that seq into a delta for the CURRENT
	## position — movement since the acked seq is preserved, no
	## input replay needed (inputs are not on the wire yet;
	## reconcile() below is the later replay seam). 128 entries
	## at 20 Hz = 6.4 s of unacked history, far past any LAN RTT.
	##
	## Phase B accounting: with smoothed application a correction
	## is still partly pending while later claims/acks fly, and
	## each ack's raw auth-minus-predicted repeats drift already
	## issued (ack bursts after a latency spike multi-applied one
	## clamp in Phase A; a continuing burst over-corrected by the
	## pending remainder). So each record also stores the
	## cumulative correction APPLIED when the claim was sent, and
	## the Predictor tracks cumulative correction ISSUED:
	##   desired_total = auth - (predicted - applied_at_send)
	##   delta         = desired_total - issued_cum
	## i.e. only the not-yet-issued part of the drift is issued.
	## A delta that would claw back an issued correction (server
	## baseline moved toward the claim) is dropped, never applied
	## in reverse. Acks that merely ratify a claim unchanged
	## (reason accepted/spawn_reset) carry no correction
	## information — the baseline follows claims — so the caller
	## marks them correction_bearing=false; they only advance
	## the watermark and never cancel a pending correction.
	const MAX_PREDICTED := 128
	const DEFAULT_DEADBAND_M := 0.02 # below this, drift is noise

	var _predicted: Dictionary = {} # seq -> {pos, applied_cum}
	var last_acked_tick := -1
	var _issued_cum := Vector3.ZERO

	func record_prediction(tick: int, position: Vector3,
			applied_cum: Vector3 = Vector3.ZERO) -> void:
		if tick <= last_acked_tick or not position.is_finite():
			return # already acked (or garbage): never resurrect it
		_predicted[tick] = {"pos": position, "applied_cum": applied_cum}
		while _predicted.size() > MAX_PREDICTED:
			var oldest := tick
			for t in _predicted.keys():
				oldest = mini(oldest, int(t))
			_predicted.erase(oldest)

	func pending_count() -> int:
		return _predicted.size()

	## Drop pending predictions but KEEP the ack watermark (and
	## the caller's seq counter keeps climbing): respawn / match
	## start teleports the player, so a pre-teleport ack must
	## never yank the new life back, while a stale ack arriving
	## after it is still recognised as stale. Issued-correction
	## accounting resets with the life (caller zeroes its
	## applied cumulative to match).
	func clear_pending() -> void:
		_predicted.clear()
		_issued_cum = Vector3.ZERO

	## Server acked `seq` at authoritative `auth_position`.
	## Returns {ok, stale, reason, error_m, delta}: delta is the
	## not-yet-issued part of the drift (ZERO inside the
	## deadband / already issued / not correction-bearing), to
	## be queued for smoothed application to the current
	## position. A stale ack (seq at/behind the watermark —
	## reordered unreliable packets) changes nothing. An ack
	## for a seq we no longer hold (pruned / cleared on respawn)
	## advances the watermark but applies no delta: without the
	## predicted position the drift is unknowable and guessing
	## would yank the player.
	func correction_for_ack(seq: int, auth_position: Vector3,
			deadband_m: float = DEFAULT_DEADBAND_M,
			correction_bearing: bool = true) -> Dictionary:
		if seq <= last_acked_tick:
			return {"ok": false, "stale": true, "reason": "stale_ack",
				"error_m": 0.0, "delta": Vector3.ZERO}
		if not auth_position.is_finite():
			return {"ok": false, "stale": false, "reason": "bad_geometry",
				"error_m": 0.0, "delta": Vector3.ZERO}
		var known: bool = _predicted.has(seq)
		var delta := Vector3.ZERO
		var error_m := 0.0
		var reason := "unknown_seq"
		if known:
			var rec: Dictionary = _predicted[seq]
			var raw: Vector3 = auth_position - (rec["pos"] as Vector3)
			error_m = raw.length()
			if not correction_bearing:
				reason = "accepted_no_correction"
			elif error_m <= deadband_m:
				reason = "within_deadband"
			else:
				var desired: Vector3 = auth_position \
					- ((rec["pos"] as Vector3) - (rec["applied_cum"] as Vector3))
				delta = desired - _issued_cum
				if delta.length() <= deadband_m or delta.dot(desired) <= 0.0:
					delta = Vector3.ZERO
					reason = "already_corrected"
				else:
					_issued_cum += delta
					reason = "corrected"
		last_acked_tick = seq
		for t in _predicted.keys():
			if int(t) <= seq:
				_predicted.erase(t)
		return {"ok": known, "stale": false, "reason": reason,
			"error_m": error_m, "delta": delta}

	## Server confirmed authoritative position at `auth_tick`.
	## Replays every still-unacked input after it through `step`
	## (Callable(position: Vector3, frame: InputFrame) -> Vector3)
	## and returns {error_m, corrected_position, replayed_ticks}.
	## error_m is how far prediction had drifted at the ack tick.
	func reconcile(auth_tick: int, auth_position: Vector3,
			unacked_inputs: Array, step: Callable) -> Dictionary:
		if auth_tick <= last_acked_tick:
			return {"error_m": 0.0, "corrected_position": auth_position,
				"replayed_ticks": 0, "stale": true}
		var error_m := 0.0
		if _predicted.has(auth_tick):
			error_m = ((_predicted[auth_tick] as Dictionary)["pos"] as Vector3) \
				.distance_to(auth_position)
		last_acked_tick = maxi(last_acked_tick, auth_tick)
		for t in _predicted.keys():
			if int(t) <= auth_tick:
				_predicted.erase(t)
		var pos := auth_position
		var replayed := 0
		var sorted := unacked_inputs.duplicate()
		sorted.sort_custom(func(a: InputFrame, b: InputFrame) -> bool:
			return a.tick < b.tick)
		for f in sorted:
			if (f as InputFrame).tick <= auth_tick:
				continue
			pos = step.call(pos, f)
			_predicted[(f as InputFrame).tick] = \
				{"pos": pos, "applied_cum": _issued_cum}
			replayed += 1
		return {"error_m": error_m, "corrected_position": pos,
			"replayed_ticks": replayed, "stale": false}

# --- Phase B: smoothed correction application -----------------------
#
# Phase A applied the whole correction delta in one frame: a 0.5 m
# clamp read as a visible rubber-band snap. Production shooters
# spread reconciliation error over ~100-200 ms and snap only when
# the error is too large to hide (teleport reject / respawn-grade
# drift). CorrectionSmoother is that spread, pure and testable:
# add() queues a delta (returning the portion to snap instantly),
# step(dt) returns this frame's slice — exponential decay (tau
# 60 ms, ~95% applied in 180 ms) hard-capped at MAX_APPLY_SPEED so
# no single frame moves the player faster than a walk, which also
# keeps the correction's own motion inside the server's speed
# credit instead of spending it in one packet and re-clamping.
# Pending remainder is NOT cancelled by later acks that merely
# ratify partially-corrected claims (auth == predicted): the
# server baseline follows claims, so only a fresh clamp carries
# new information (see Predictor's Phase B accounting).

class CorrectionSmoother:
	extends RefCounted

	const SNAP_THRESHOLD_M := 1.25 # beyond this, hiding it is worse
	const MAX_APPLY_SPEED_MPS := 3.5
	const TAU_SECS := 0.06
	const FLUSH_M := 0.002 # remainder below this applies whole

	var _pending := Vector3.ZERO

	## Queue <delta>; returns the portion to apply instantly
	## (the whole accumulated error when it exceeds the snap
	## threshold, else ZERO).
	func add(delta: Vector3) -> Vector3:
		if not delta.is_finite():
			return Vector3.ZERO
		_pending += delta
		if _pending.length() > SNAP_THRESHOLD_M:
			var snap := _pending
			_pending = Vector3.ZERO
			return snap
		return Vector3.ZERO

	## This frame's slice of the pending correction.
	func step(dt: float) -> Vector3:
		if _pending == Vector3.ZERO or dt <= 0.0 or is_nan(dt):
			return Vector3.ZERO
		var want := _pending * (1.0 - exp(-dt / TAU_SECS))
		var cap := MAX_APPLY_SPEED_MPS * dt
		if want.length() > cap:
			want = want.normalized() * cap
		if (_pending - want).length() < FLUSH_M:
			want = _pending
		_pending -= want
		return want

	func pending() -> Vector3:
		return _pending

	func pending_m() -> float:
		return _pending.length()

	## Respawn / match start / match end: a queued correction
	## belongs to the old life/position, never the new one.
	func clear() -> void:
		_pending = Vector3.ZERO

# --- Offline loopback transport --------------------------------------

class Loopback:
	extends RefCounted

	var latency_ticks: int
	var _to_server: Array = [] # {deliver_tick, packet}
	var _to_client: Array = [] # {deliver_tick, snapshot}

	func _init(p_latency_ticks: int = 0) -> void:
		latency_ticks = maxi(0, p_latency_ticks)

	func send_input_packet(now_tick: int, packet: Array) -> void:
		_to_server.append({"deliver_tick": now_tick + latency_ticks,
			"packet": packet})

	func send_snapshot(now_tick: int, packed: Dictionary) -> void:
		_to_client.append({"deliver_tick": now_tick + latency_ticks,
			"snapshot": packed})

	func poll_server(now_tick: int) -> Array:
		return _drain(_to_server, now_tick, "packet")

	func poll_client(now_tick: int) -> Array:
		return _drain(_to_client, now_tick, "snapshot")

	func _drain(queue: Array, now_tick: int, key: String) -> Array:
		var out: Array = []
		var keep: Array = []
		for item in queue:
			if int(item["deliver_tick"]) <= now_tick:
				out.append(item[key])
			else:
				keep.append(item)
		queue.clear()
		queue.append_array(keep)
		return out

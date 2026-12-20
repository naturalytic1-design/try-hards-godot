## LagCompensation — Phase 9 (Patrick 2026-12-20): bounded
## hitbox-history rewind for LAN server-validated gun rays.
##
## The problem: a client renders remote players INTERP_DELAY behind
## (100 ms snapshot buffer) and its shot claim takes a network trip
## back, so by the time the server validates, the target has moved
## on — a fair hit on the shooter's screen reads as "behind cover"
## on the server. The fix every shooter uses: the server keeps a
## short ring buffer of each player's validated position / facing /
## stance / hitbox capsules, and validates the shot against where
## the target WAS when the shooter saw it.
##
## Bounds (anti-cheat, all enforced here + in NetManager):
##   - History is HISTORY_MSEC (1 s) per player, pruned on record.
##   - Rewind is clamped to MAX_REWIND_MSEC (200 ms): a shooter on
##     600 ms ping gets 200 ms of compensation, never 600 — beyond
##     the bound the target's cover wins, exactly as it should.
##   - The ping feeding the rewind is the SERVER-measured ENet RTT
##     when available (a claimed ping can only lower it, never raise
##     it past measured + slack); claimed ping/age/timestamp values
##     are sanity-checked (finite, non-negative, not from the
##     future, not older than the history) and absurd claims reject.
##   - No rewind through respawn/teleport: spawn resets, respawns,
##     match starts and detected position discontinuities break the
##     history (epoch++ + clear), so a shot can never be validated
##     against the target's previous life / pre-teleport position.
##
## Pure data + math (no nodes): NetManager records samples from its
## validated registry and asks plan_rewind()/sample_at() during
## validate_damage_request; ShotPipeline.validate_rewound_ray does
## the geometry against the sample's hitbox capsules.
class_name LagCompensation
extends RefCounted

const HISTORY_MSEC := 1000 # ring buffer depth per player
const MAX_REWIND_MSEC := 200 # hard compensation cap
const INTERP_DELAY_MSEC := 100 # client snapshot buffer (PlayerSnapshot)
const FUTURE_SLACK_MSEC := 50 # claimed timestamp this far ahead = clock jitter
const MAX_CLAIMED_PING_MSEC := 5000 # beyond this the claim is forged/absurd
const MAX_SHOT_AGE_MSEC := 1000 # claim queued longer than this = stale
const MEASURED_PING_SLACK_MSEC := 50 # claimed may exceed measured by this
## A recorded jump faster than this (plus slack) between two close
## samples is a teleport discontinuity: history breaks there.
const MAX_PLAUSIBLE_SPEED_MPS := 14.0 # above g-slide cap 11.6 + margin
const DISCONTINUITY_SLACK_M := 1.5

## peer_id -> {epoch: int, barrier_msec: int, samples: Array[Dictionary]}
## sample: {msec, position, yaw, pitch, movement_state, stance,
##          hitboxes: Array of {zone, a, b, radius}}
var _history: Dictionary = {}

## Record one validated sample. Samples older than the history
## window (relative to this sample) are pruned. A position jump no
## legit movement explains breaks the history first (teleport), so
## interpolation can never smear a body across the map.
func record(peer_id: int, msec: int, position: Vector3, yaw: float,
		pitch: float, movement_state: int, stance: int,
		hitboxes: Array = []) -> void:
	if not position.is_finite():
		return
	var entry := _entry(peer_id)
	var samples: Array = entry["samples"]
	if not samples.is_empty():
		var last: Dictionary = samples[samples.size() - 1]
		var dt_msec: int = msec - int(last["msec"])
		if dt_msec < 0:
			return # out-of-order sample: never rewrite the past
		if dt_msec == 0:
			samples[samples.size() - 1] = _make_sample(msec, position,
				yaw, pitch, movement_state, stance, hitboxes)
			return
		var jump: float = position.distance_to(last["position"])
		var plausible: float = MAX_PLAUSIBLE_SPEED_MPS \
			* float(dt_msec) / 1000.0 + DISCONTINUITY_SLACK_M
		if jump > plausible:
			break_history(peer_id, msec, "teleport_discontinuity")
			entry = _entry(peer_id)
			samples = entry["samples"]
	samples.append(_make_sample(msec, position, yaw, pitch,
		movement_state, stance, hitboxes))
	var cutoff: int = msec - HISTORY_MSEC
	while samples.size() > 1 and int((samples[0] as Dictionary)["msec"]) < cutoff:
		samples.pop_front()

## Break a player's history: respawn / spawn reset / match start /
## teleport. Samples from before the break are gone, so sample_at()
## can never reach across it into the previous life.
func break_history(peer_id: int, msec: int, _reason: String = "") -> void:
	var entry := _entry(peer_id)
	entry["epoch"] = int(entry["epoch"]) + 1
	entry["barrier_msec"] = msec
	(entry["samples"] as Array).clear()

func forget(peer_id: int) -> void:
	_history.erase(peer_id)

func clear() -> void:
	_history.clear()

func sample_count(peer_id: int) -> int:
	if not _history.has(peer_id):
		return 0
	return ((_history[peer_id] as Dictionary)["samples"] as Array).size()

func epoch(peer_id: int) -> int:
	if not _history.has(peer_id):
		return 0
	return int((_history[peer_id] as Dictionary)["epoch"])

## Interpolated sample at <msec>, or {} when the history does not
## cover that moment (before the oldest sample, before a respawn
## barrier, or no samples). After the newest sample the newest is
## returned (the target has not moved since, as far as the server
## knows). Hitbox capsules come from the nearest sample, carried
## rigidly to the interpolated position + yaw so pose follows both.
func sample_at(peer_id: int, msec: int) -> Dictionary:
	if not _history.has(peer_id):
		return {}
	var entry: Dictionary = _history[peer_id]
	if msec < int(entry["barrier_msec"]):
		return {}
	var samples: Array = entry["samples"]
	if samples.is_empty():
		return {}
	var first: Dictionary = samples[0]
	if msec < int(first["msec"]):
		return {}
	var last: Dictionary = samples[samples.size() - 1]
	if msec >= int(last["msec"]):
		return _copy_sample(last)
	for i in range(samples.size() - 1):
		var a: Dictionary = samples[i]
		var b: Dictionary = samples[i + 1]
		var a_msec: int = int(a["msec"])
		var b_msec: int = int(b["msec"])
		if msec >= a_msec and msec <= b_msec:
			var t := 0.0
			if b_msec > a_msec:
				t = float(msec - a_msec) / float(b_msec - a_msec)
			var pos: Vector3 = (a["position"] as Vector3).lerp(
				b["position"], t)
			var nearest: Dictionary = a if t < 0.5 else b
			var nearest_pos: Vector3 = nearest["position"]
			var out := _copy_sample(nearest)
			out["msec"] = msec
			out["position"] = pos
			out["yaw"] = lerp_angle(float(a["yaw"]), float(b["yaw"]), t)
			out["pitch"] = lerpf(float(a["pitch"]), float(b["pitch"]), t)
			# Capsules ride the nearest pose, rigidly carried to the
			# interpolated moment: translate to the interpolated
			# position AND rotate about it by the yaw delta from
			# the nearest sample. Translation alone left a turning
			# target's capsules at the nearest sample's heading
			# while position/yaw beside them were interpolated —
			# a shoulder/head capsule could sit a body's width
			# from where the rewound body actually faced.
			var yaw_delta: float = wrapf(
				float(out["yaw"]) - float(nearest["yaw"]), -PI, PI)
			var boxes: Array = []
			for box in nearest["hitboxes"]:
				var shifted: Dictionary = (box as Dictionary).duplicate()
				shifted["a"] = pos + ((box["a"] as Vector3)
					- nearest_pos).rotated(Vector3.UP, yaw_delta)
				shifted["b"] = pos + ((box["b"] as Vector3)
					- nearest_pos).rotated(Vector3.UP, yaw_delta)
				boxes.append(shifted)
			out["hitboxes"] = boxes
			return out
	return {}

## Decide how far to rewind one gun claim. Pure + static so the
## bounds are unit-testable without a match.
## Inputs (all msec, server clock domain for now/shot):
##   now_msec: server time the claim is validated
##   claimed_ping_msec: shooter's claimed RTT (-1 = no claim, old
##     client / direct test call: no rewind, legacy behaviour)
##   measured_ping_msec: server-measured RTT for the shooter
##     (-1 = unavailable, e.g. host shooter or unit test)
##   shot_age_msec: age of the shot when the client sent the claim
##     (0 for a fresh shot; -1 = not claimed)
##   shot_msec: claimed shot time in server domain (-1 = not
##     claimed; production clients send age+ping, never an absolute
##     clock the server cannot verify — this field exists for
##     clock-synced callers and tests, and is bounded hard)
## Returns {ok, rewind_msec, target_msec, reason}. Rewind =
## INTERP + RTT (state trip out + interp buffer + claim trip back
## ages the rendered pose by RTT + INTERP) + shot age, clamped to
## MAX_REWIND_MSEC. A claimed ping above the server measurement
## (+ slack) is cut to the measurement: claiming lag you do not
## have buys no extra rewind.
static func plan_rewind(now_msec: int, claimed_ping_msec: float,
		measured_ping_msec: float, shot_age_msec: float,
		shot_msec: int) -> Dictionary:
	var reject := func(reason: String) -> Dictionary:
		return {"ok": false, "rewind_msec": 0,
			"target_msec": now_msec, "reason": reason}
	if is_nan(claimed_ping_msec) or is_inf(claimed_ping_msec) \
			or claimed_ping_msec < -1.0 \
			or claimed_ping_msec > MAX_CLAIMED_PING_MSEC:
		return reject.call("bad_ping_claim")
	if is_nan(shot_age_msec) or is_inf(shot_age_msec) \
			or shot_age_msec < -1.0:
		return reject.call("bad_shot_age")
	if shot_age_msec > MAX_SHOT_AGE_MSEC:
		return reject.call("shot_claim_stale")
	if shot_msec >= 0:
		if shot_msec > now_msec + FUTURE_SLACK_MSEC:
			return reject.call("shot_timestamp_future")
		if shot_msec < now_msec - HISTORY_MSEC:
			return reject.call("shot_timestamp_too_old")
	if claimed_ping_msec < 0.0 and shot_msec < 0:
		# No latency information at all: validate against the
		# present, exactly as before Phase 9.
		return {"ok": true, "rewind_msec": 0,
			"target_msec": now_msec, "reason": "no_ping_claim"}
	var rtt := maxf(claimed_ping_msec, 0.0)
	if measured_ping_msec >= 0.0 and not is_nan(measured_ping_msec) \
			and not is_inf(measured_ping_msec):
		rtt = minf(rtt, measured_ping_msec + MEASURED_PING_SLACK_MSEC) \
			if claimed_ping_msec >= 0.0 else measured_ping_msec
	var age := maxf(shot_age_msec, 0.0)
	var rewind := INTERP_DELAY_MSEC + rtt + age
	if shot_msec >= 0:
		# Never rewind further than the claimed shot moment, and a
		# shot older than the compensation bound is beyond help:
		# the bound is the bound (cover wins past 200 ms).
		var implied_age: int = now_msec - shot_msec
		if implied_age > MAX_REWIND_MSEC + FUTURE_SLACK_MSEC:
			return reject.call("rewind_beyond_bound")
		rewind = minf(rewind, float(maxi(implied_age, 0)))
	rewind = clampf(rewind, 0.0, float(MAX_REWIND_MSEC))
	var rewind_i := int(round(rewind))
	return {"ok": true, "rewind_msec": rewind_i,
		"target_msec": now_msec - rewind_i, "reason": "rewind"}

func _entry(peer_id: int) -> Dictionary:
	if not _history.has(peer_id):
		_history[peer_id] = {"epoch": 0, "barrier_msec": -1,
			"samples": []}
	return _history[peer_id]

func _make_sample(msec: int, position: Vector3, yaw: float,
		pitch: float, movement_state: int, stance: int,
		hitboxes: Array) -> Dictionary:
	return {"msec": msec, "position": position, "yaw": yaw,
		"pitch": pitch, "movement_state": movement_state,
		"stance": stance, "hitboxes": hitboxes.duplicate(true)}

func _copy_sample(sample: Dictionary) -> Dictionary:
	return sample.duplicate(true)

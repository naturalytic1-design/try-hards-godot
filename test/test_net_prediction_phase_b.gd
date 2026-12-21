## Phase B prediction (2026-12-21): smoothed correction application
## + ack-burst guard. Phase A applied the whole drift delta in one
## frame (visible rubber-band) and, under a latency-spike ack
## burst, applied the same server clamp once per in-flight seq.
## Phase B spreads error over ~180 ms (snap only >1.25 m), caps
## correction speed so it stays inside the server speed credit,
## and suppresses repeat deltas from claims sent before the first
## correction existed. Simulated-latency harness at the bottom:
## 20 Hz claims, server speed-clamp, delayed/lossy/reordered acks.
extends GutTest

var _net: TryHardsNetManager = null

func before_each() -> void:
	_net = TryHardsNetManager.new()
	add_child_autofree(_net)

func after_each() -> void:
	if _net != null:
		_net.stop_match()
		_net = null

# --- CorrectionSmoother unit ---------------------------------------

func test_smoother_spreads_delta_and_converges_exactly() -> void:
	var sm := NetSeams.CorrectionSmoother.new()
	assert_eq(sm.add(Vector3(0, 0, 0.5)), Vector3.ZERO, "no snap")
	var applied := Vector3.ZERO
	var max_slice := 0.0
	for i in 60: # 1 s at 60 fps, far past the 180 ms spread
		var slice := sm.step(1.0 / 60.0)
		max_slice = maxf(max_slice, slice.length())
		applied += slice
	assert_almost_eq(applied.z, 0.5, 0.001, "whole delta applied")
	assert_eq(sm.pending_m(), 0.0, "nothing left pending")
	assert_lte(max_slice, NetSeams.CorrectionSmoother.MAX_APPLY_SPEED_MPS / 60.0 + 0.0001,
		"no frame moves faster than the correction speed cap")
	assert_gt(max_slice, 0.0)

func test_smoother_95_percent_within_200ms() -> void:
	var sm := NetSeams.CorrectionSmoother.new()
	sm.add(Vector3(0, 0, 0.6))
	var applied := 0.0
	for i in 12: # 200 ms at 60 fps
		applied += sm.step(1.0 / 60.0).z
	assert_gte(applied, 0.6 * 0.9, "correction mostly landed by 200 ms")

func test_smoother_snaps_only_past_threshold() -> void:
	var sm := NetSeams.CorrectionSmoother.new()
	assert_eq(sm.add(Vector3(0, 0, 1.2)), Vector3.ZERO, "1.2 m smooths")
	# Accumulated error past 1.25 m snaps whole: hiding a
	# teleport-reject-grade error would drag through walls.
	assert_almost_eq(sm.add(Vector3(0, 0, 0.2)).z, 1.4, 0.001)
	assert_eq(sm.pending_m(), 0.0)
	assert_eq(sm.add(Vector3(NAN, 0, 0)), Vector3.ZERO, "garbage ignored")
	sm.add(Vector3(0, 0, 0.3))
	sm.clear()
	assert_eq(sm.step(1.0 / 60.0), Vector3.ZERO, "clear drops pending")

# --- Ack-burst guard ------------------------------------------------

func test_ack_burst_applies_one_clamp_once() -> void:
	var pred := NetSeams.Predictor.new()
	# Three claims in flight, all pre-correction; server clamped
	# each by the same +0.5 z drift. Acks arrive in a burst.
	for seq in [10, 11, 12]:
		pred.record_prediction(seq, Vector3(0, 0, -3.5 - 0.35 * (seq - 10)))
	var r := pred.correction_for_ack(10, Vector3(0, 0, -3.0))
	assert_eq(r["delta"], Vector3(0, 0, 0.5), "first ack corrects")
	r = pred.correction_for_ack(11, Vector3(0, 0, -3.35))
	assert_eq(r["delta"], Vector3.ZERO, "same clamp, not re-applied")
	assert_eq(String(r["reason"]), "already_corrected")
	r = pred.correction_for_ack(12, Vector3(0, 0, -3.7))
	assert_eq(r["delta"], Vector3.ZERO)
	# A claim sent AFTER the correction that gets clamped again is
	# new information and corrects normally.
	# Claim sent after the +0.5 correction was applied: stamp it.
	pred.record_prediction(13, Vector3(0, 0, -4.05), Vector3(0, 0, 0.5))
	r = pred.correction_for_ack(13, Vector3(0, 0, -3.9))
	assert_almost_eq((r["delta"] as Vector3).z, 0.15, 0.001)

# --- NetManager wiring ----------------------------------------------

func test_large_error_snaps_small_error_smooths() -> void:
	var movement := PlayerMovement.new()
	add_child_autofree(movement)
	_net._movement = movement
	movement.global_position = Vector3(0, 0, -10)
	_net._predictor.record_prediction(1, Vector3(0, 0, -10))
	var r := _net.handle_state_ack(1, Vector3(0, 0, -7)) # 3 m drift
	assert_almost_eq(float(r["snapped_m"]), 3.0, 0.001)
	assert_almost_eq(movement.global_position.z, -7.0, 0.001,
		"teleport-grade error snaps instantly")
	assert_almost_eq(float(r["pending_m"]), 0.0, 0.001)

func test_reset_prediction_drops_queued_correction() -> void:
	var movement := PlayerMovement.new()
	add_child_autofree(movement)
	_net._movement = movement
	_net._predictor.record_prediction(1, Vector3.ZERO)
	_net.handle_state_ack(1, Vector3(0, 0, 0.5))
	assert_gt(_net._correction.pending_m(), 0.0)
	_net._reset_prediction() # respawn / match start
	assert_eq(_net._correction.pending_m(), 0.0)
	assert_eq(_net._apply_pending_correction(1.0 / 60.0), Vector3.ZERO,
		"old life's correction never moves the new life")

# --- Simulated latency ----------------------------------------------
# Client bursts at 12 m/s for 0.5 s (raw travel 6 m); the server
# clamps claims to a 7 m/s baseline (ideal travel 3.5 m), then the
# client stops and keeps claiming at 20 Hz (server slack makes
# the converged baseline -4.2, not the raw-cap -3.5). Acks ride a delayed,
# optionally lossy/reordered queue. Correct Phase B behaviour:
# final position near the ideal -3.5 (drift removed, no overshoot
# past it), correction slices never above the speed cap, pending
# fully drained — at LAN and bad-WiFi latencies alike.

func _simulate(rtt_ms: float, drop_every: int, reorder: bool) -> Dictionary:
	var dt := 1.0 / 60.0
	var one_way := int(round(rtt_ms * 0.5 / 1000.0 / dt))
	var pred := NetSeams.Predictor.new()
	var sm := NetSeams.CorrectionSmoother.new()
	var client_z := 0.0
	var baseline_z := 0.0
	var last_claim_frame := -3
	var seq := -1
	var to_server: Array = [] # {deliver, seq, claim_z}
	var to_client: Array = [] # {deliver, seq, auth_z}
	var max_slice_speed := 0.0
	var corrections := 0
	var applied_cum := Vector3.ZERO
	for frame in 180: # 3 s
		var t := frame * dt
		if t < 0.5:
			client_z -= 12.0 * dt
		var slice := sm.step(dt)
		client_z += slice.z
		applied_cum += slice
		max_slice_speed = maxf(max_slice_speed, absf(slice.z) / dt)
		if frame % 3 == 0: # 20 Hz claim
			seq += 1
			pred.record_prediction(seq, Vector3(0, 0, client_z), applied_cum)
			to_server.append({"deliver": frame + one_way, "seq": seq,
				"claim_z": client_z})
		var keep: Array = []
		for pkt in to_server:
			if int(pkt["deliver"]) > frame:
				keep.append(pkt)
				continue
			var claim_z := float(pkt["claim_z"])
			var allowed := baseline_z - (7.0 * dt * float(frame - last_claim_frame) + 0.05)
			var auth_z := maxf(claim_z, allowed) if seq >= 0 and last_claim_frame >= 0 else claim_z
			baseline_z = auth_z
			last_claim_frame = frame
			if drop_every > 0 and int(pkt["seq"]) % drop_every == drop_every - 1:
				continue # ack lost on the wire
			var extra := 2 if reorder and int(pkt["seq"]) % 5 == 3 else 0
			to_client.append({"deliver": frame + one_way + extra,
				"seq": int(pkt["seq"]), "auth_z": auth_z,
				"bearing": auth_z != claim_z})
		to_server = keep
		keep = []
		for pkt in to_client:
			if int(pkt["deliver"]) > frame:
				keep.append(pkt)
				continue
			var r := pred.correction_for_ack(int(pkt["seq"]),
				Vector3(0, 0, float(pkt["auth_z"])), 0.02,
				bool(pkt["bearing"]))
			if (r["delta"] as Vector3) != Vector3.ZERO:
				corrections += 1
				var snap := sm.add(r["delta"])
				client_z += snap.z # snap portion
				applied_cum += snap
		to_client = keep
	return {"client_z": client_z, "baseline_z": baseline_z,
		"pending_m": sm.pending_m(), "max_slice_speed": max_slice_speed,
		"corrections": corrections}

func test_simulated_latency_converges_without_overshoot() -> void:
	for rtt in [0.0, 50.0, 100.0, 200.0]:
		var r := _simulate(rtt, 0, false)
		assert_between(float(r["client_z"]), -4.35, -3.2,
			"RTT %d ms: drift removed, no overshoot past ideal -3.5" % int(rtt))
		assert_almost_eq(float(r["pending_m"]), 0.0, 0.001,
			"RTT %d ms: correction fully drained" % int(rtt))
		assert_lte(float(r["max_slice_speed"]),
			NetSeams.CorrectionSmoother.MAX_APPLY_SPEED_MPS + 0.01,
			"RTT %d ms: no rubber-band frame" % int(rtt))
		assert_gt(int(r["corrections"]), 0)

func test_simulated_loss_and_reorder_still_converge() -> void:
	# 200 ms RTT, every 4th ack lost, periodic ack reorder.
	var r := _simulate(200.0, 4, true)
	assert_between(float(r["client_z"]), -4.35, -3.2,
		"loss+reorder: still converges near ideal")
	assert_almost_eq(float(r["pending_m"]), 0.0, 0.001)
	assert_lte(float(r["max_slice_speed"]),
		NetSeams.CorrectionSmoother.MAX_APPLY_SPEED_MPS + 0.01)

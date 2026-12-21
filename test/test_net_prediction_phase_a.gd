## Phase A seq/ack/correction (2026-12-20): state packets carry a
## monotonic seq, the server drops reordered/duplicate seqs and
## acks seq + validated position to the sender, and the client
## applies auth-minus-predicted drift as a delta on its current
## position. Legacy seq=-1 packets keep pre-Phase-A behaviour.
extends GutTest

var _net: TryHardsNetManager = null

func before_each() -> void:
	_net = TryHardsNetManager.new()
	add_child_autofree(_net)

func after_each() -> void:
	if _net != null:
		_net.stop_match()
		_net = null

func _validated_pos(peer_id: int) -> Vector3:
	return _net.get_player_info(peer_id)["position"]

# --- Predictor correction math -------------------------------------

func test_correction_delta_is_auth_minus_predicted_at_seq() -> void:
	var pred := NetSeams.Predictor.new()
	pred.record_prediction(10, Vector3(0, 0, -3.5))
	pred.record_prediction(11, Vector3(0, 0, -3.85))
	# Server clamped seq 10 to z=-3.0: drift is +0.5 z, applied as
	# a delta on wherever the client is NOW (travel preserved).
	var r := pred.correction_for_ack(10, Vector3(0, 0, -3.0))
	assert_true(bool(r["ok"]))
	assert_almost_eq(float(r["error_m"]), 0.5, 0.001)
	assert_eq(r["delta"], Vector3(0, 0, 0.5))
	assert_eq(pred.last_acked_tick, 10)
	assert_eq(pred.pending_count(), 1, "seq 11 still unacked")

func test_correction_deadband_and_stale_ack_move_nothing() -> void:
	var pred := NetSeams.Predictor.new()
	pred.record_prediction(1, Vector3.ZERO)
	var r := pred.correction_for_ack(1, Vector3(0.01, 0, 0))
	assert_eq(r["delta"], Vector3.ZERO, "1 cm drift is inside deadband")
	assert_eq(String(r["reason"]), "within_deadband")
	# Reordered ack for an older seq: stale, no delta, no rewind.
	pred.record_prediction(2, Vector3(0, 0, -1))
	r = pred.correction_for_ack(1, Vector3(0, 0, 5))
	assert_true(bool(r["stale"]))
	assert_eq(r["delta"], Vector3.ZERO)
	assert_eq(pred.last_acked_tick, 1, "watermark never moves back")
	assert_eq(pred.pending_count(), 1, "seq 2 prediction survives")

func test_unknown_seq_ack_advances_watermark_without_delta() -> void:
	var pred := NetSeams.Predictor.new()
	pred.record_prediction(5, Vector3.ZERO)
	pred.clear_pending() # respawn: pending dropped, watermark kept
	var r := pred.correction_for_ack(5, Vector3(0, 0, -50))
	assert_false(bool(r["ok"]))
	assert_eq(String(r["reason"]), "unknown_seq")
	assert_eq(r["delta"], Vector3.ZERO,
		"no predicted position = no guessed yank across respawn")
	assert_eq(pred.last_acked_tick, 5)
	pred.record_prediction(5, Vector3.ZERO)
	assert_eq(pred.pending_count(), 0, "acked seq cannot be re-recorded")

func test_predictor_history_is_bounded() -> void:
	var pred := NetSeams.Predictor.new()
	for seq in range(0, NetSeams.Predictor.MAX_PREDICTED + 50):
		pred.record_prediction(seq, Vector3(float(seq), 0, 0))
	assert_eq(pred.pending_count(), NetSeams.Predictor.MAX_PREDICTED)

# --- Server seq dedupe + ack verdicts -------------------------------

func _host_with_peer7() -> void:
	assert_eq(_net.host_match("Host"), OK, "host first")
	# Sparse worktree (scripts+test only): the first remote puppet
	# cannot load its rig GLB and push_errors loudly by design.
	# Expect exactly that error there; in a full tree it loads.
	var rig_missing: bool = not PlayerSync._assets_loaded \
		and not ResourceLoader.exists(PlayerSync.RIG_PATH)
	_net._add_remote_player(7, "Client")
	if rig_missing:
		assert_engine_error_count(1, "rig GLB absent in sparse tree")
		assert_push_error_count(1, "rig load failure is loud, not silent")

func test_server_drops_stale_and_duplicate_seq() -> void:
	_host_with_peer7()
	var v := _net._server_accept_state(7, Vector3.ZERO, 0.0, 0.0,
		-1, 100000, -1, Vector2.ZERO, -1.0, 10)
	assert_true(bool(v["ok"]), "spawn seq 10 accepted")
	assert_true(bool(v["ack"]), "seq packet is acked")
	assert_eq(int(v["seq"]), 10)
	# Reordered older packet and a duplicate of the newest: both
	# dropped before they can move the baseline or spend credit.
	v = _net._server_accept_state(7, Vector3(0, 0, -0.35), 0.0, 0.0,
		-1, 100050, -1, Vector2.ZERO, -1.0, 9)
	assert_false(bool(v["ok"]))
	assert_eq(String(v["reason"]), "stale_seq")
	assert_false(bool(v["ack"]), "stale seq is not acked")
	v = _net._server_accept_state(7, Vector3(0, 0, -0.35), 0.0, 0.0,
		-1, 100050, -1, Vector2.ZERO, -1.0, 10)
	assert_eq(String(v["reason"]), "stale_seq", "duplicate seq dropped")
	assert_eq(_validated_pos(7), Vector3.ZERO, "baseline unmoved")
	v = _net._server_accept_state(7, Vector3(0, 0, -0.35), 0.0, 0.0,
		-1, 100050, -1, Vector2.ZERO, -1.0, 11)
	assert_true(bool(v["ok"]), "next seq accepted")
	assert_eq(_validated_pos(7), Vector3(0, 0, -0.35))

func test_teleport_reject_still_acks_authoritative_position() -> void:
	_host_with_peer7()
	_net._server_accept_state(7, Vector3.ZERO, 0.0, 0.0,
		-1, 100000, -1, Vector2.ZERO, -1.0, 1)
	var v := _net._server_accept_state(7, Vector3(0, 0, -100), 0.0, 0.0,
		-1, 100050, -1, Vector2.ZERO, -1.0, 2)
	assert_false(bool(v["ok"]))
	assert_eq(String(v["reason"]), "teleport_rejected")
	assert_true(bool(v["ack"]),
		"rejected claim acks the baseline so the client corrects")
	assert_eq(v["position"], Vector3.ZERO)

func test_legacy_seq_minus_one_keeps_old_behaviour() -> void:
	_host_with_peer7()
	var v := _net._server_accept_state(7, Vector3.ZERO, 0.0, 0.0, -1, 100000)
	assert_true(bool(v["ok"]), "legacy spawn accepted")
	assert_false(bool(v["ack"]), "legacy packet gets no ack")
	v = _net._server_accept_state(7, Vector3(0, 0, -0.35), 0.0, 0.0, -1, 100050)
	assert_true(bool(v["ok"]), "legacy move accepted, no dedupe")
	assert_eq(_validated_pos(7), Vector3(0, 0, -0.35))

func test_dead_pending_seq_cannot_be_overwritten_by_stale() -> void:
	_host_with_peer7()
	_net._server_accept_state(7, Vector3.ZERO, 0.0, 0.0,
		-1, 100000, -1, Vector2.ZERO, -1.0, 1)
	(_net._players[7] as Dictionary)["health"] = 0.0
	var v := _net._server_accept_state(7, Vector3(50, 0, 50), 0.0, 0.0,
		-1, 101000, -1, Vector2.ZERO, -1.0, 5)
	assert_eq(String(v["reason"]), "dead_pending_respawn")
	assert_false(bool(v["ack"]), "no correction ack while dead")
	v = _net._server_accept_state(7, Vector3(-50, 0, -50), 0.0, 0.0,
		-1, 101050, -1, Vector2.ZERO, -1.0, 4)
	assert_eq(String(v["reason"]), "stale_seq")
	assert_eq((_net._players[7] as Dictionary)["pending_respawn_position"],
		Vector3(50, 0, 50), "stale packet cannot move the respawn spot")

# --- Relay reorder + client correction application ------------------

func test_reordered_relay_never_overwrites_newer_puppet_state() -> void:
	_host_with_peer7()
	var sync := _net._players_root.get_node("7") as PlayerSync
	sync._rpc_state(7, Vector3(0, 0, -5), 0.0, 0.0, -1, -1,
		Vector2.ZERO, -1.0, 20)
	assert_eq(sync._target_position, Vector3(0, 0, -5))
	sync._rpc_state(7, Vector3(0, 0, -4), 0.0, 0.0, -1, -1,
		Vector2.ZERO, -1.0, 19)
	assert_eq(sync._target_position, Vector3(0, 0, -5),
		"older relay dropped")
	sync._rpc_state(7, Vector3(0, 0, -6), 0.0, 0.0, -1, -1,
		Vector2.ZERO, -1.0, 21)
	assert_eq(sync._target_position, Vector3(0, 0, -6), "newer relay lands")

func test_handle_state_ack_corrects_current_position_by_delta() -> void:
	# Offline manager = client side for correction purposes (host
	# authority is covered by the guard below).
	var movement := PlayerMovement.new()
	add_child_autofree(movement)
	_net._movement = movement
	movement.global_position = Vector3(0, 0, -4.2) # travelled past seq 3
	_net._predictor.record_prediction(3, Vector3(0, 0, -3.5))
	var r := _net.handle_state_ack(3, Vector3(0, 0, -3.0))
	assert_eq(r["delta"], Vector3(0, 0, 0.5))
	# Phase B: 0.5 m is smoothed, not snapped — position has not
	# moved yet, the delta is queued (see phase_b tests).
	assert_almost_eq(movement.global_position.z, -4.2, 0.001,
		"small correction does not rubber-band in one frame")
	assert_almost_eq(float(r["pending_m"]), 0.5, 0.001)
	for i in 60:
		_net._apply_pending_correction(1.0 / 60.0)
	assert_almost_eq(movement.global_position.z, -3.7, 0.01,
		"smoothed delta lands on current position: travel preserved")
	assert_eq(_net.corrections_applied, 1)
	# Same ack again (reordered duplicate): stale, no double-apply.
	r = _net.handle_state_ack(3, Vector3(0, 0, -3.0))
	assert_true(bool(r["stale"]))
	assert_almost_eq(movement.global_position.z, -3.7, 0.01)
	assert_eq(_net.corrections_applied, 1)

func test_host_never_corrects_itself() -> void:
	_host_with_peer7()
	_net._predictor.record_prediction(1, Vector3.ZERO)
	var r := _net.handle_state_ack(1, Vector3(0, 0, -10))
	assert_eq(String(r["reason"]), "host_authority")
	assert_eq(r["delta"], Vector3.ZERO)

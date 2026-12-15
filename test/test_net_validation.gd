## Net validation tests — server-side movement caps + tracked grenades.
##
## The server must not accept client-reported positions at face value
## (teleport/speed cheats, and the damage validator reading raw
## client positions), and grenade damage must be tied to a grenade
## the server tracked from its throw, never a bare client blast claim.
## Times are explicit (now_msec) so the caps are deterministic.
extends GutTest

var _net: TryHardsNetManager = null

func before_each() -> void:
	_net = TryHardsNetManager.new()
	add_child_autofree(_net)

func after_each() -> void:
	if _net != null:
		_net.stop_match()
		_net = null

func _health(peer_id: int) -> float:
	return float(_net.get_player_info(peer_id)["health"])

func _validated_pos(peer_id: int) -> Vector3:
	return _net.get_player_info(peer_id)["position"]

## Host + peers 7 (shooter, origin) and 8 (target, 10 m ahead),
## placed through the movement validator's spawn reset.
func _setup_duel() -> void:
	assert_eq(_net.host_match("Host"), OK, "host first")
	_net._add_remote_player(7, "Shooter")
	_net._add_remote_player(8, "Target")
	var v7 := _net._server_accept_state(7, Vector3.ZERO, 0.0, 0.0, -1, 100000)
	assert_true(bool(v7["ok"]), "spawn state accepted")
	var v8 := _net._server_accept_state(8, Vector3(0.0, 0.0, -10.0),
		0.0, 0.0, -1, 100000)
	assert_true(bool(v8["ok"]), "spawn state accepted")

# --- Movement validation ---

func test_legit_tac_slide_and_mantle_moves_accepted() -> void:
	await _setup_duel()
	# Tac sprint 7.0 m/s at 20 Hz = 0.35 m per packet.
	var verdict := _net._server_accept_state(7, Vector3(0.0, 0.0, -0.35),
		0.0, 0.0, -1, 100050)
	assert_true(bool(verdict["ok"]), "tac-sprint step accepted")
	assert_eq(verdict["position"], Vector3(0.0, 0.0, -0.35),
		"legit position accepted unclamped")
	# Slide/g-slide burst ~10 m/s = 0.5 m per packet.
	verdict = _net._server_accept_state(7, Vector3(0.0, 0.0, -0.85),
		0.0, 0.0, -1, 100100)
	assert_true(bool(verdict["ok"]), "slide-speed step accepted")
	assert_eq(verdict["position"], Vector3(0.0, 0.0, -0.85))
	# Mantle/jump rise: +0.5 m in one packet (10 m/s up).
	verdict = _net._server_accept_state(7, Vector3(0.0, 0.5, -0.85),
		0.0, 0.0, -1, 100150)
	assert_true(bool(verdict["ok"]), "mantle/jump rise accepted")
	assert_eq(verdict["position"], Vector3(0.0, 0.5, -0.85))

func test_teleport_rejected_and_baseline_unmoved() -> void:
	await _setup_duel()
	var verdict := _net._server_accept_state(7, Vector3(0.0, 0.0, -100.0),
		0.0, 0.0, -1, 100050)
	assert_false(bool(verdict["ok"]), "100 m teleport in 50 ms rejected")
	assert_eq(String(verdict["reason"]), "teleport_rejected")
	assert_eq(_validated_pos(7), Vector3.ZERO,
		"validated position does not move on a rejected teleport")
	# The damage validator reads the validated position only: after
	# the teleport attempt, a gun claim with its origin next to the
	# target (where the cheater claimed to be) is still rejected,
	# because server-side the shooter never left the origin.
	var claim := {"kind": "gun", "origin": Vector3(0.0, 1.6, -9.0),
		"hit_position": Vector3(0.0, 1.2, -10.0), "zone": "torso"}
	var dmg := _net.validate_damage_request(8, 34.0, false, 7, claim, 100100)
	assert_false(bool(dmg["ok"]), "shot from teleported position rejected")
	assert_eq(String(dmg["reason"]), "origin_too_far_from_shooter")
	assert_eq(_health(8), 100.0, "target untouched")

func test_too_fast_move_clamped_to_credit() -> void:
	await _setup_duel()
	# 6 m in 50 ms is impossible but not a gross teleport: clamped
	# to the distance credit (cap 11 m/s, burst ~3.5 m), not accepted
	# at face value and not rejected outright.
	var verdict := _net._server_accept_state(7, Vector3(0.0, 0.0, -6.0),
		0.0, 0.0, -1, 100050)
	assert_true(bool(verdict["ok"]), "near-impossible move clamped, not dropped")
	assert_eq(String(verdict["reason"]), "clamped_speed")
	var accepted: Vector3 = verdict["position"]
	assert_lt(accepted.length(), 6.0, "clamped short of the claim")
	assert_gt(accepted.length(), 2.0, "clamped to roughly the credit")
	assert_eq(_validated_pos(7), accepted, "baseline is the clamped position")

func test_packet_flooding_cannot_bank_slack() -> void:
	await _setup_duel()
	# 20 packets at the SAME instant, each claiming +0.7 m: total
	# validated travel is bounded by the credit bucket, not 14 m.
	var claimed := Vector3.ZERO
	for i in 20:
		claimed.z -= 0.7
		_net._server_accept_state(7, claimed, 0.0, 0.0, -1, 100000)
	assert_lt(absf(_validated_pos(7).z), 5.0,
		"flooding same-instant packets gains no extra distance")

func test_respawn_resets_movement_baseline() -> void:
	await _setup_duel()
	# Peer 7 dies server-side; its respawn state packet (far away)
	# arrives BEFORE the respawn RPC: stashed, not applied while dead.
	(_net._players[7] as Dictionary)["health"] = 0.0
	var verdict := _net._server_accept_state(7, Vector3(50.0, 0.0, 50.0),
		0.0, 0.0, -1, 101000)
	assert_false(bool(verdict["ok"]), "dead player's state not applied")
	assert_eq(_validated_pos(7), Vector3.ZERO, "baseline stays at death spot")
	assert_true(_net._handle_respawned(7, 101050), "respawn honoured")
	assert_eq(_health(7), 100.0)
	assert_eq(_validated_pos(7), Vector3(50.0, 0.0, 50.0),
		"pending respawn position becomes the baseline")
	# And movement from the new spawn is validated normally again.
	verdict = _net._server_accept_state(7, Vector3(50.0, 0.0, 49.65),
		0.0, 0.0, -1, 101100)
	assert_true(bool(verdict["ok"]), "post-respawn move accepted")
	# Respawn-first ordering: die again, respawn RPC first, then the
	# far-away spawn packet is accepted via the reset flag.
	(_net._players[7] as Dictionary)["health"] = 0.0
	assert_true(_net._handle_respawned(7, 102000), "second respawn honoured")
	verdict = _net._server_accept_state(7, Vector3(-40.0, 0.0, -40.0),
		0.0, 0.0, -1, 102050)
	assert_true(bool(verdict["ok"]), "spawn packet after respawn accepted")
	assert_eq(_validated_pos(7), Vector3(-40.0, 0.0, -40.0))

func test_state_rpc_relays_only_validated_position() -> void:
	await _setup_duel()
	var sync := _net._players_root.get_node("7") as PlayerSync
	# Direct call (sender 0 -> the node's own peer): a teleport claim
	# must not move the server puppet's target.
	sync._target_position = Vector3.ZERO
	sync._has_target = true
	sync._rpc_state_to_server(Vector3(0.0, 0.0, -100.0), 0.0, 0.0)
	assert_eq(sync._target_position, Vector3.ZERO,
		"teleport claim does not move the server puppet")
	assert_eq(_validated_pos(7), Vector3.ZERO)

# --- Tracked grenades ---

func _blast_claim(blast: Vector3, grenade_id: int) -> Dictionary:
	return {"kind": "other", "blast_position": blast,
		"grenade_id": grenade_id}

func test_forged_grenade_claim_rejected() -> void:
	await _setup_duel()
	# No grenade was ever thrown: bare and invented-id claims fail.
	for grenade_id in [0, 999]:
		var verdict := _net.validate_damage_request(8, 98.0, false, 7,
			_blast_claim(Vector3(0.0, 0.0, -10.0), grenade_id), 102500)
		assert_false(bool(verdict["ok"]),
			"forged grenade claim (id %d) rejected" % grenade_id)
		assert_eq(String(verdict["reason"]), "untracked_grenade")
	_net._handle_damage_request(8, 98.0, false, 7,
		_blast_claim(Vector3(0.0, 0.0, -10.0), 0), 102500)
	assert_eq(_health(8), 100.0, "forged blast deals no damage")

func test_tracked_grenade_damages_once_per_target() -> void:
	await _setup_duel()
	_net._add_remote_player(9, "Bystander")
	_net._server_accept_state(9, Vector3(2.0, 0.0, -10.0), 0.0, 0.0, -1, 100000)
	# Throw registered at t=100000 from the shooter's validated
	# position, toward the target; fuse ends at 102500.
	var grenade_id := _net.register_grenade_throw(7,
		Vector3(0.0, 1.4, 0.0), Vector3(0.0, 3.0, -12.0), 100000)
	assert_gt(grenade_id, 0, "throw registers")
	# Too early: the grenade has not exploded yet.
	var verdict := _net.validate_damage_request(8, 98.0, false, 7,
		_blast_claim(Vector3(0.0, 0.0, -10.0), grenade_id), 101000)
	assert_false(bool(verdict["ok"]), "pre-fuse claim rejected")
	assert_eq(String(verdict["reason"]), "grenade_not_exploded_yet")
	# At fuse end the tracked blast damages, recomputed server-side.
	_net._handle_damage_request(8, 9999.0, false, 7,
		_blast_claim(Vector3(0.0, 0.0, -10.0), grenade_id), 102500)
	assert_lt(_health(8), 100.0, "tracked grenade damages the target")
	assert_gt(_health(8), 0.0, "damage capped at grenade falloff, not 9999")
	var hp_after := _health(8)
	# Replay against the same target is rejected...
	verdict = _net.validate_damage_request(8, 98.0, false, 7,
		_blast_claim(Vector3(0.0, 0.0, -10.0), grenade_id), 102600)
	assert_false(bool(verdict["ok"]), "replayed claim rejected")
	assert_eq(String(verdict["reason"]), "grenade_target_already_hit")
	_net._handle_damage_request(8, 98.0, false, 7,
		_blast_claim(Vector3(0.0, 0.0, -10.0), grenade_id), 102600)
	assert_eq(_health(8), hp_after, "replay deals no second hit")
	# ...but the same blast can still hurt a second player.
	_net._handle_damage_request(9, 98.0, false, 7,
		_blast_claim(Vector3(0.0, 0.0, -10.0), grenade_id), 102600)
	assert_lt(_health(9), 100.0, "same grenade damages a second target")
	# Another peer cannot claim this grenade as theirs.
	verdict = _net.validate_damage_request(7, 98.0, false, 9,
		_blast_claim(Vector3(0.0, 0.0, -1.0), grenade_id), 102600)
	assert_false(bool(verdict["ok"]), "someone else's grenade rejected")
	assert_eq(String(verdict["reason"]), "grenade_not_yours")

func test_grenade_registration_bounds() -> void:
	await _setup_duel()
	# Origin nowhere near the thrower's validated position.
	assert_eq(_net.register_grenade_throw(7, Vector3(0.0, 1.4, -9.0),
		Vector3(0.0, 0.0, -12.0), 100000), 0,
		"throw from a teleported origin refused")
	# Throw speed the combat code cannot produce (max 22 m/s).
	assert_eq(_net.register_grenade_throw(7, Vector3(0.0, 1.4, 0.0),
		Vector3(0.0, 0.0, -60.0), 100000), 0,
		"impossible throw speed refused")
	# Legit throw registers; a second one this life does not
	# (PlayerCombat carries one grenade per life).
	var grenade_id := _net.register_grenade_throw(7,
		Vector3(0.0, 1.4, 0.0), Vector3(0.0, 3.0, -12.0), 100000)
	assert_gt(grenade_id, 0, "legit throw registers")
	assert_eq(_net.register_grenade_throw(7, Vector3(0.0, 1.4, 0.0),
		Vector3(0.0, 3.0, -12.0), 100100), 0,
		"second grenade this life refused")
	# Blast further than this grenade could have travelled
	# (12 m/s horizontal x 2.5 s fuse + slack ~= 32 m): put the
	# target there server-side and claim the blast on them.
	_net._update_registry_state(8, Vector3(0.0, 0.0, -60.0), 0.0, 0.0)
	var verdict := _net.validate_damage_request(8, 98.0, false, 7,
		_blast_claim(Vector3(0.0, 0.0, -60.0), grenade_id), 102500)
	assert_false(bool(verdict["ok"]), "blast beyond grenade travel rejected")
	assert_eq(String(verdict["reason"]), "blast_beyond_grenade_travel")
	assert_eq(_health(8), 100.0)

func test_offline_grenade_path_still_applies_locally() -> void:
	# No match: bots/offline keep the direct local path.
	var s := PlayerSync.new()
	s.peer_id = 7
	s.is_local = false
	add_child_autofree(s)
	assert_false(s.report_grenade_hit(30.0, Vector3.ZERO, 0),
		"offline grenade hit does not kill")
	assert_eq(s.health, 70.0, "offline grenade damage applies locally")

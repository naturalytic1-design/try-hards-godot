## Omnimovement replication tests — slide/dive/prone/sprint state +
## direction over the wire, remote puppet animation, and state-aware
## server movement caps.
##
## State packets carry movement_state (RemoteState), move_dir
## (strafe, forward relative to yaw) and speed on top of pos/yaw/
## pitch. The server validates position claims with a refill rate
## for the claimed state (slide/dive fast but window-bounded,
## prone/crouch slow, teleport rejected whatever state is claimed)
## and relays only the sanitized omni state; the remote puppet
## feeds it through its snapshot buffer to drive_remote/WorldModel.
## Times are explicit (now_msec) so the caps are deterministic.
extends GutTest

const RS := CharacterAnimation.RemoteState
const MS := PlayerMovement.State
const POSE := PlayerMovement.Pose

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

## Host + peer 7 placed through the validator's spawn reset.
func _setup_peer() -> void:
	assert_eq(_net.host_match("Host"), OK, "host first")
	_net._add_remote_player(7, "Remote")
	var v := _net._server_accept_state(7, Vector3.ZERO, 0.0, 0.0, -1, 100000)
	assert_true(bool(v["ok"]), "spawn state accepted")

## Feed <count> 20 Hz packets claiming <step> per packet in <state>,
## each claim built on the last VALIDATED position (so a clamp shows
## up as reason clamped_speed, not a growing teleport delta).
## Returns the last verdict; <start_msec> is the first packet time.
func _feed(peer_id: int, step: Vector3, state: int, count: int,
		start_msec: int, speed: float = -1.0) -> Dictionary:
	var verdict: Dictionary = {}
	var dir := Vector2(step.x, -step.z)
	dir = dir.normalized() if dir.length() > 0.01 else Vector2.ZERO
	for i in count:
		var claim: Vector3 = _validated_pos(peer_id) + step
		verdict = _net._server_accept_state(peer_id, claim, 0.0, 0.0,
			-1, start_msec + i * 50, state, dir, speed)
	return verdict

# --- Local movement -> replicated state mapping ---

func test_omni_state_mapping_slide_dive_prone_sprint_direction() -> void:
	# Slide forward.
	var omni := TryHardsNetManager.omni_state_for(MS.SLIDE, POSE.SLIDE,
		7.15, Vector3(0.0, 0.0, -7.15), 0.0)
	assert_eq(int(omni["movement_state"]), RS.SLIDE)
	assert_almost_eq((omni["move_dir"] as Vector2).y, 1.0, 0.001)
	assert_almost_eq(float(omni["speed"]), 7.15, 0.001)
	# Dive is AIR + Pose.DIVE, not a jump.
	omni = TryHardsNetManager.omni_state_for(MS.AIR, POSE.DIVE,
		8.65, Vector3(0.0, 3.5, -8.65), 0.0)
	assert_eq(int(omni["movement_state"]), RS.DIVE, "dive replicates as DIVE")
	omni = TryHardsNetManager.omni_state_for(MS.AIR, POSE.STAND,
		5.0, Vector3(0.0, 5.0, -5.0), 0.0)
	assert_eq(int(omni["movement_state"]), RS.JUMP, "plain air is JUMP")
	# Prone crawl + crouch.
	omni = TryHardsNetManager.omni_state_for(MS.PRONE, POSE.PRONE,
		2.0, Vector3(0.0, 0.0, -2.0), 0.0)
	assert_eq(int(omni["movement_state"]), RS.PRONE)
	omni = TryHardsNetManager.omni_state_for(MS.CROUCH_WALK, POSE.CROUCH,
		2.5, Vector3(2.5, 0.0, 0.0), 0.0)
	assert_eq(int(omni["movement_state"]), RS.CROUCH)
	assert_almost_eq((omni["move_dir"] as Vector2).x, 1.0, 0.001,
		"crouch strafe direction replicates")
	# Omnidirectional tac sprint: MOVE + tac speed, direction BACKWARD
	# relative to facing (yaw 0, velocity +Z) — not a forward run.
	omni = TryHardsNetManager.omni_state_for(MS.TAC_SPRINT, POSE.STAND,
		7.0, Vector3(0.0, 0.0, 7.0), 0.0)
	assert_eq(int(omni["movement_state"]), RS.MOVE)
	assert_almost_eq(float(omni["speed"]), 7.0, 0.001, "tac speed replicates")
	assert_almost_eq((omni["move_dir"] as Vector2).y, -1.0, 0.001,
		"backward sprint direction replicates")
	# Direction is relative to yaw: facing +X (yaw -PI/2), moving +X
	# is forward.
	omni = TryHardsNetManager.omni_state_for(MS.SPRINT, POSE.STAND,
		5.5, Vector3(5.5, 0.0, 0.0), -PI / 2.0)
	assert_almost_eq((omni["move_dir"] as Vector2).y, 1.0, 0.001,
		"move_dir is yaw-relative")

func test_sanitize_omni_bounds_claimed_state() -> void:
	var omni := TryHardsNetManager.sanitize_omni(999,
		Vector2(NAN, INF), 9999.0)
	assert_eq(int(omni["movement_state"]), -1, "bogus state -> unknown")
	assert_eq(omni["move_dir"], Vector2.ZERO, "non-finite dir -> zero")
	assert_almost_eq(float(omni["speed"]), TryHardsNetManager.MOVE_MAX_SPEED_MPS,
		0.001, "speed clamped to slide cap")
	omni = TryHardsNetManager.sanitize_omni(RS.SLIDE, Vector2(30.0, 40.0), NAN)
	assert_eq(int(omni["movement_state"]), RS.SLIDE)
	assert_almost_eq((omni["move_dir"] as Vector2).length(), 1.0, 0.001,
		"direction clamped to unit length")
	assert_eq(float(omni["speed"]), -1.0, "NaN speed -> unknown")

# --- Remote state round-trip: client claim -> server -> puppet ---

func test_remote_state_round_trip_slide_then_dive_then_prone() -> void:
	await _setup_peer()
	var puppet := _net._players_root.get_node("7") as PlayerSync
	assert_not_null(puppet.character_anim, "puppet has a rig driver")
	# Client claim (direct call: sender 0 = the node's own peer):
	# sliding forward at slide-entry speed.
	puppet._rpc_state_to_server(Vector3(0.0, 0.0, -0.36), 0.0, 0.0, -1,
		RS.SLIDE, Vector2(0.0, 1.0), 7.15)
	assert_eq(puppet._target_movement_state, RS.SLIDE,
		"server puppet target carries SLIDE")
	assert_eq(puppet._target_move_dir, Vector2(0.0, 1.0))
	assert_almost_eq(puppet._target_speed, 7.15, 0.001)
	var info := _net.get_player_info(7)
	assert_eq(int(info["movement_state"]), RS.SLIDE, "registry carries SLIDE")
	assert_eq(info["move_dir"], Vector2(0.0, 1.0))
	# Drive the puppet: the snapshot buffer must deliver SLIDE to
	# drive_remote (anim _remote_state) and the WorldModel stance.
	for i in 30:
		puppet._target_position += Vector3(0.0, 0.0, -7.15 / 60.0)
		puppet._process(1.0 / 60.0)
	assert_eq(puppet.character_anim._remote_state, RS.SLIDE,
		"remote puppet animates the slide")
	if puppet.world_model != null:
		assert_eq(puppet.world_model.stance(), PlayerSnapshot.Stance.SLIDE,
			"world model stance is SLIDE")
	# Relay form (server -> client) with DIVE: same fields land.
	puppet._rpc_state(7, puppet._target_position + Vector3(0.0, 0.2, -0.4),
		0.0, 0.0, -1, RS.DIVE, Vector2(0.0, 1.0), 8.65)
	assert_eq(puppet._target_movement_state, RS.DIVE)
	for i in 30:
		puppet._target_position += Vector3(0.0, 0.0, -8.65 / 60.0)
		puppet._process(1.0 / 60.0)
	assert_eq(puppet.character_anim._remote_state, RS.DIVE,
		"remote puppet animates the dive")
	# Prone toggle at a standstill: no position change, the state
	# change alone must push a snapshot and drop the stance.
	puppet._rpc_state(7, puppet._target_position, 0.0, 0.0, -1,
		RS.PRONE, Vector2.ZERO, 0.0)
	for i in 30:
		puppet._process(1.0 / 60.0)
	assert_eq(puppet.character_anim._remote_state, RS.PRONE,
		"stationary prone toggle reaches the puppet")
	if puppet.world_model != null:
		assert_eq(puppet.world_model.stance(), PlayerSnapshot.Stance.PRONE)

func test_remote_sprint_direction_reaches_snapshot() -> void:
	await _setup_peer()
	var puppet := _net._players_root.get_node("7") as PlayerSync
	# Tac-sprinting BACKWARD (toward +Z while facing -Z).
	puppet._rpc_state(7, Vector3(0.0, 0.0, 0.35), 0.0, 0.0, -1,
		RS.MOVE, Vector2(0.0, -1.0), 7.0)
	for i in 30:
		puppet._target_position += Vector3(0.0, 0.0, 7.0 / 60.0)
		puppet._process(1.0 / 60.0)
	var sample := puppet._buffer.sample(puppet._clock)
	assert_not_null(sample)
	assert_eq(sample.movement_state, RS.MOVE)
	assert_almost_eq(sample.move_dir.y, -1.0, 0.01,
		"backward sprint direction survives interpolation")
	assert_almost_eq(sample.speed, 7.0, 0.01, "tac speed survives")

func test_legacy_packet_without_omni_fields_still_drives_move() -> void:
	await _setup_peer()
	var puppet := _net._players_root.get_node("7") as PlayerSync
	puppet._rpc_state(7, Vector3(0.0, 0.0, -0.25), 0.0, 0.0)
	assert_eq(puppet._target_movement_state, -1, "legacy state is unknown")
	for i in 30:
		puppet._target_position += Vector3(0.0, 0.0, -5.0 / 60.0)
		puppet._process(1.0 / 60.0)
	assert_eq(puppet.character_anim._remote_state, RS.MOVE,
		"legacy packet still derives MOVE from position delta")

# --- State-aware server caps ---

func test_legit_slide_dive_and_omni_sprint_speeds_accepted() -> void:
	await _setup_peer()
	# G-slide sustained: 11.1 m/s for the full 1.2 s slide (24
	# packets). Above the old flat 11.0 refill; the slide cap
	# (11.6) must accept every packet unclamped.
	var verdict := _feed(7, Vector3(0.0, 0.0, -11.1 * 0.05), RS.SLIDE,
		24, 100050, 11.1)
	assert_true(bool(verdict["ok"]))
	assert_eq(String(verdict["reason"]), "accepted",
		"sustained g-slide speed is not clamped")
	assert_almost_eq(_validated_pos(7).z, -11.1 * 1.2, 0.01)
	# Slide -> dive: 8.65 m/s airborne dive packets accepted.
	verdict = _feed(7, Vector3(0.0, 0.0, -8.65 * 0.05), RS.DIVE,
		6, 101300, 8.65)
	assert_eq(String(verdict["reason"]), "accepted", "dive speed accepted")
	# Land prone, stand, then omnidirectional tac sprint BACKWARD at
	# 7.0 (and knife-tac 7.7 forward): MOVE cap accepts both.
	verdict = _feed(7, Vector3(0.0, 0.0, 7.0 * 0.05), RS.MOVE,
		20, 102000, 7.0)
	assert_eq(String(verdict["reason"]), "accepted",
		"backward tac sprint accepted")
	verdict = _feed(7, Vector3(0.0, 0.0, -7.7 * 0.05), RS.MOVE,
		20, 103500, 7.7)
	assert_eq(String(verdict["reason"]), "accepted",
		"knife tac sprint accepted")
	# Legit prone crawl 2.0 and crouch-walk 2.5 sustained.
	verdict = _feed(7, Vector3(0.0, 0.0, -2.0 * 0.05), RS.PRONE,
		20, 105000, 2.0)
	assert_eq(String(verdict["reason"]), "accepted", "prone crawl accepted")
	verdict = _feed(7, Vector3(0.0, 0.0, -2.5 * 0.05), RS.CROUCH,
		20, 106500, 2.5)
	assert_eq(String(verdict["reason"]), "accepted", "crouch-walk accepted")

func test_slide_claim_cannot_sustain_slide_speed_forever() -> void:
	await _setup_peer()
	# Claiming SLIDE at 11.1 m/s for 6 s: inside the 2 s boost
	# window it pays, after it the refill falls to base and the
	# claim gets clamped — total validated travel is well short of
	# the 66.6 m claimed, and no packet is rejected outright.
	var verdict := _feed(7, Vector3(0.0, 0.0, -11.1 * 0.05), RS.SLIDE,
		120, 100050, 11.1)
	assert_true(bool(verdict["ok"]), "clamped, not dropped")
	assert_eq(String(verdict["reason"]), "clamped_speed",
		"slide speed stops paying after the boost window")
	assert_gt(_validated_pos(7).z, -63.0,
		"validated travel bounded below the claimed 66.6 m")
	# Re-arm: 0.5 s of honest MOVE, then a fresh slide pays again.
	_feed(7, Vector3(0.0, 0.0, -5.5 * 0.05), RS.MOVE, 10, 106100, 5.5)
	verdict = _feed(7, Vector3(0.0, 0.0, -11.1 * 0.05), RS.SLIDE,
		10, 106700, 11.1)
	assert_eq(String(verdict["reason"]), "accepted",
		"slide window re-arms after non-boost state")

func test_alternating_states_cannot_restart_boost_window() -> void:
	await _setup_peer()
	# SLIDE/MOVE alternating every packet at slide speed: the boost
	# window runs from the first slide claim and is not restarted
	# by the brief MOVE packets, so by 3 s the claim clamps.
	var verdict: Dictionary = {}
	for i in 60:
		var state := RS.SLIDE if i % 2 == 0 else RS.MOVE
		verdict = _net._server_accept_state(7,
			_validated_pos(7) + Vector3(0.0, 0.0, -11.1 * 0.05),
			0.0, 0.0, -1, 100050 + i * 50, state, Vector2(0.0, 1.0), 11.1)
	assert_eq(String(verdict["reason"]), "clamped_speed",
		"alternating states cannot keep slide refill alive")

func test_prone_claim_at_sprint_speed_clamped() -> void:
	await _setup_peer()
	# Honestly-reported PRONE moving at sprint speed: the banked
	# credit absorbs the entry burst, then the prone refill (2.6)
	# clamps sustained travel far below the claim.
	var verdict := _feed(7, Vector3(0.0, 0.0, -5.5 * 0.05), RS.PRONE,
		60, 100050, 5.5)
	assert_eq(String(verdict["reason"]), "clamped_speed")
	assert_gt(_validated_pos(7).z, -13.0,
		"prone-claim travel bounded (claimed 16.5 m)")

func test_teleport_rejected_whatever_state_claimed() -> void:
	await _setup_peer()
	for state in [RS.SLIDE, RS.DIVE, RS.MOVE, RS.PRONE]:
		var verdict := _net._server_accept_state(7,
			Vector3(0.0, 0.0, -100.0), 0.0, 0.0, -1, 100050,
			state, Vector2(0.0, 1.0), 11.0)
		assert_false(bool(verdict["ok"]),
			"100 m teleport claiming state %d rejected" % state)
		assert_eq(String(verdict["reason"]), "teleport_rejected")
		assert_eq(_validated_pos(7), Vector3.ZERO, "baseline unmoved")
	# Slide-claim packet flooding at one instant is credit-bounded.
	var claimed := Vector3.ZERO
	for i in 20:
		claimed.z -= 0.7
		_net._server_accept_state(7, claimed, 0.0, 0.0, -1, 100000,
			RS.SLIDE, Vector2(0.0, 1.0), 11.0)
	assert_lt(absf(_validated_pos(7).z), 5.0,
		"flooding slide packets gains no extra distance")

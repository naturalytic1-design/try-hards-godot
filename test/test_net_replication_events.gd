## LAN replication events (Patrick 2026-12-20): suppression shot
## relay, death/ragdoll event impulse, killcam remote samples,
## grenade visual replica. All events/params — no bone
## transforms cross the wire; each peer simulates its own body.
extends GutTest

var _net: TryHardsNetManager = null

func before_each() -> void:
	_net = TryHardsNetManager.new()
	add_child_autofree(_net)

func after_each() -> void:
	if _net != null:
		_net.stop_match()
		_net = null

## Host (peer 1 at origin) + shooter 7 at origin + victim 8 at
## (0.7, 0, -10): a shot down -Z passes 0.7 m from victim's eye.
func _setup_range() -> void:
	assert_eq(_net.host_match("Host"), OK, "host first")
	_net._add_remote_player(7, "Shooter")
	_net._add_remote_player(8, "Victim")
	_net._server_accept_state(7, Vector3.ZERO, 0.0, 0.0, -1, 100000)
	_net._server_accept_state(8, Vector3(0.7, 0.0, -10.0),
		0.0, 0.0, -1, 100000)
	_net._update_registry_state(1, Vector3(20.0, 0.0, 20.0), 0.0, 0.0)

# --- Suppression shot relay ---

func test_shot_relay_near_miss_recomputed_server_side() -> void:
	_setup_range()
	var verdict := _net._handle_shot_event(7,
		Vector3(0.0, 1.55, 0.0), Vector3(0.0, 1.55, -30.0),
		WeaponDefs.WeaponKind.AK, 0, 100000)
	assert_true(bool(verdict["ok"]), "legit shot relays")
	var near: Dictionary = verdict["near"]
	assert_true(near.has(8), "victim inside suppression radius")
	assert_almost_eq(float(near[8]), 0.7, 0.01,
		"distance recomputed from validated position")
	assert_false(near.has(7), "shooter never suppresses self")
	assert_false(near.has(1), "host far from the line untouched")

func test_shot_relay_hit_peer_excluded_and_far_shot_clean() -> void:
	_setup_range()
	# The peer actually hit takes damage, not near-miss.
	var verdict := _net._handle_shot_event(7,
		Vector3(0.0, 1.55, 0.0), Vector3(0.0, 1.55, -10.0),
		WeaponDefs.WeaponKind.AK, 8, 100000)
	assert_true(bool(verdict["ok"]))
	assert_false((verdict["near"] as Dictionary).has(8),
		"hit peer excluded from suppression")
	# A shot nowhere near anyone suppresses nobody.
	verdict = _net._handle_shot_event(7,
		Vector3(0.0, 1.55, 0.0), Vector3(30.0, 1.55, 0.0),
		WeaponDefs.WeaponKind.AK, 0, 101000)
	assert_true(bool(verdict["ok"]))
	assert_true((verdict["near"] as Dictionary).is_empty())

func test_shot_relay_rejects_forged_origin_rate_and_dead() -> void:
	_setup_range()
	# Origin nowhere near the shooter's validated position.
	var verdict := _net._handle_shot_event(7,
		Vector3(0.0, 1.55, -9.0), Vector3(0.0, 1.55, -30.0),
		WeaponDefs.WeaponKind.AK, 0, 100000)
	assert_false(bool(verdict["ok"]))
	assert_eq(String(verdict["reason"]), "origin_too_far_from_shooter")
	# Absurd segment length.
	verdict = _net._handle_shot_event(7,
		Vector3(0.0, 1.55, 0.0), Vector3(0.0, 1.55, -900.0),
		WeaponDefs.WeaponKind.AK, 0, 100000)
	assert_false(bool(verdict["ok"]))
	assert_eq(String(verdict["reason"]), "segment_out_of_range")
	# Sustained rate above the equipped gun's interval is capped
	# (claimed faster weapon changes nothing: server gun rules).
	verdict = _net._handle_shot_event(7,
		Vector3(0.0, 1.55, 0.0), Vector3(0.0, 1.55, -30.0),
		WeaponDefs.WeaponKind.MP5, 0, 100000)
	assert_true(bool(verdict["ok"]), "first shot relays")
	assert_eq(int(verdict["weapon_kind"]), WeaponDefs.WeaponKind.AK,
		"relayed weapon is the server-tracked gun, not the claim")
	var rejected := 0
	for i in 20:
		var v := _net._handle_shot_event(7,
			Vector3(0.0, 1.55, 0.0), Vector3(0.0, 1.55, -30.0),
			WeaponDefs.WeaponKind.MP5, 0, 100000)
		if not bool(v["ok"]):
			rejected += 1
	assert_gt(rejected, 15, "same-instant shot flood rate-limited")
	# Dead shooter cannot suppress anyone.
	(_net._players[7] as Dictionary)["health"] = 0.0
	verdict = _net._handle_shot_event(7,
		Vector3(0.0, 1.55, 0.0), Vector3(0.0, 1.55, -30.0),
		WeaponDefs.WeaponKind.AK, 0, 200000)
	assert_false(bool(verdict["ok"]))
	assert_eq(String(verdict["reason"]), "shooter_dead")

func test_remote_shot_applies_suppression_to_local_combat() -> void:
	var combat := PlayerCombat.new()
	combat.is_local_player = true
	add_child_autofree(combat)
	_net.register_local_player(null, combat)
	var seen: Array = []
	_net.remote_shot.connect(func(shooter: int, _o: Vector3,
			_e: Vector3, _w: int, dist: float) -> void:
		seen.append([shooter, dist]))
	_net._on_remote_shot(7, Vector3(0, 1.55, 0), Vector3(0, 1.55, -30),
		WeaponDefs.WeaponKind.AK, 0.4)
	assert_gt(combat.suppression, 0.3,
		"near-miss distance becomes local suppression")
	assert_eq(combat.near_miss_count, 1)
	assert_eq(seen.size(), 1, "presentation signal fired")
	# A far shot (dist -1) renders but does not suppress.
	var before := combat.suppression
	_net._on_remote_shot(7, Vector3(0, 1.55, 0), Vector3(30, 1.55, 0),
		WeaponDefs.WeaponKind.AK, -1.0)
	assert_almost_eq(combat.suppression, before, 0.001)

func test_host_victim_suppressed_by_client_shot() -> void:
	assert_eq(_net.host_match("Host"), OK)
	_net._add_remote_player(7, "Shooter")
	_net._server_accept_state(7, Vector3.ZERO, 0.0, 0.0, -1, 100000)
	_net._update_registry_state(1, Vector3(0.7, 0.0, -10.0), 0.0, 0.0)
	var combat := PlayerCombat.new()
	combat.is_local_player = true
	add_child_autofree(combat)
	_net.register_local_player(null, combat)
	var verdict := _net._handle_shot_event(7,
		Vector3(0.0, 1.55, 0.0), Vector3(0.0, 1.55, -30.0),
		WeaponDefs.WeaponKind.AK, 0, 100000)
	assert_true(bool(verdict["ok"]))
	assert_gt(combat.suppression, 0.0,
		"host's own combat suppressed by the relayed near-miss")

# --- Death / ragdoll event impulse ---

func test_impulse_for_params() -> void:
	var impulse := RagdollDeath.impulse_for(
		Vector3(0, 0, -10), Vector3(0, 1.55, 0), false,
		WeaponDefs.WeaponKind.AK)
	assert_almost_eq(impulse.z, -1.9, 0.01,
		"body knocked away from the attacker")
	assert_almost_eq(impulse.y, 0.9, 0.01, "slight lift")
	var head := RagdollDeath.impulse_for(
		Vector3(0, 0, -10), Vector3(0, 1.55, 0), true,
		WeaponDefs.WeaponKind.AK)
	assert_lt(head.z, impulse.z, "headshot snaps harder")
	var frag := RagdollDeath.impulse_for(
		Vector3(0, 0, -10), Vector3(0, 0, -12), false,
		WeaponDefs.WeaponKind.GRENADE)
	assert_almost_eq(frag.z, 3.4, 0.01,
		"blast throws the body away from the blast, hardest")
	assert_eq(RagdollDeath.impulse_for(Vector3.ZERO, Vector3.ZERO),
		Vector3.ZERO, "unknown attacker = plain drop")

func test_death_event_remote_corpse_visible_nonhittable() -> void:
	_setup_range()
	var sync := _net._players_root.get_node("8") as PlayerSync
	sync.set_state_direct(Vector3(0.7, 0.0, -10.0), 0.0, 0.0)
	var events: Array = []
	_net.player_death_event.connect(func(victim: int, killer: int,
			_f: Vector3, _h: bool, _w: int, impulse: Vector3) -> void:
		events.append([victim, killer, impulse]))
	var killed := _net._apply_damage_authoritative(8, 200.0, false, 7,
		Vector3(0.0, 1.55, 0.0), WeaponDefs.WeaponKind.AK)
	assert_true(killed, "lethal damage kills")
	assert_eq(events.size(), 1, "one death event broadcast")
	assert_eq(int(events[0][0]), 8)
	assert_eq(int(events[0][1]), 7)
	assert_lt((events[0][2] as Vector3).z, -1.0,
		"impulse carries the knock-away direction")
	assert_true(sync.death_event_active, "corpse state latched")
	assert_true(sync.visible,
		"remote corpse stays visible (no vanish on death)")
	assert_true(sync._shape.disabled, "corpse is non-hittable")
	assert_eq(sync.death_killer_peer_id, 7)
	# Respawn health broadcast clears the corpse.
	sync.apply_remote_health(100.0, false, 0)
	assert_false(sync.death_event_active, "respawn clears corpse")
	assert_true(sync.visible)
	assert_false(sync._shape.disabled, "hittable again after respawn")

func test_death_event_local_victim_stashes_impulse() -> void:
	assert_eq(_net.host_match("Host"), OK)
	_net._add_remote_player(7, "Shooter")
	_net._server_accept_state(7, Vector3(0, 0, -10), 0.0, 0.0, -1, 100000)
	_net._update_registry_state(1, Vector3.ZERO, 0.0, 0.0)
	var combat := PlayerCombat.new()
	combat.is_local_player = true
	add_child_autofree(combat)
	_net.register_local_player(null, combat)
	_net._apply_damage_authoritative(1, 200.0, true, 7,
		Vector3(0.0, 1.55, -10.0), WeaponDefs.WeaponKind.AK)
	assert_true(combat.is_dead, "health mirror force-died the host")
	assert_eq(combat.last_hit_from(), Vector3(0.0, 1.55, -10.0),
		"death cam/ragdoll know the real attacker position")
	# Impulse was consumed by _die (pending cleared either way).
	assert_eq(combat.pending_death_impulse(), Vector3.ZERO)

func test_death_event_duplicate_ignored_and_impulse_clamped() -> void:
	_setup_range()
	var sync := _net._players_root.get_node("8") as PlayerSync
	sync.apply_death_event(7, Vector3(0, 1.55, 0), false,
		WeaponDefs.WeaponKind.AK, Vector3(0, 0, -100.0))
	assert_true(sync.death_event_active)
	assert_almost_eq(sync.death_impulse.length(), 6.0, 0.01,
		"forged launch impulse clamped")
	sync.apply_death_event(9, Vector3.ZERO, true,
		WeaponDefs.WeaponKind.GRENADE, Vector3.UP)
	assert_eq(sync.death_killer_peer_id, 9,
		"signal params update, corpse itself not restarted")

# --- Killcam remote samples ---

func test_killcam_remote_replay_from_replicated_samples() -> void:
	var killcam := Killcam.new()
	add_child_autofree(killcam)
	var body := Node3D.new()
	add_child_autofree(body)
	killcam.register_remote("7", "Shooter", body)
	# 3 s of 20 Hz relayed samples: killer strafes +X, yaw sweeps.
	for i in 61:
		killcam._time = float(i) / 20.0
		killcam.ingest_remote_sample("7",
			Vector3(float(i) * 0.1, 0.0, -10.0),
			float(i) * 0.01, -0.05, WeaponDefs.WeaponKind.AK, true)
	killcam._time = 3.0
	killcam.note_attacker("7", WeaponDefs.WeaponKind.AK)
	assert_true(killcam.start_replay(),
		"remote killer replays from replicated samples")
	assert_eq(killcam.killer_name, "Shooter")
	assert_false(body.visible, "killer puppet hidden during replay")
	var pose := killcam.replay_pose_at(1.5)
	assert_gt((pose["pos"] as Vector3).x, 2.0,
		"camera retraces the killer's replicated path")
	assert_almost_eq((pose["pos"] as Vector3).y, 1.55, 0.01,
		"eye height over the replicated body origin")
	killcam.stop_replay()
	assert_true(body.visible, "puppet restored after replay")

func test_killcam_remote_needs_history_and_unregister() -> void:
	var killcam := Killcam.new()
	add_child_autofree(killcam)
	killcam.register_remote("7", "Shooter")
	killcam._time = 1.0
	killcam.ingest_remote_sample("7", Vector3.ZERO, 0.0, 0.0)
	killcam.note_attacker("7")
	assert_false(killcam.start_replay(),
		"one sample is not a replay (death cam carries it)")
	killcam.unregister("7")
	assert_false(killcam.is_tracked("7"))
	assert_eq(killcam.last_attacker_id(), "",
		"peer leaving clears attribution")

func test_net_feeds_remote_samples_not_own_echo() -> void:
	assert_eq(_net.host_match("Host"), OK)
	_net._add_remote_player(7, "Shooter")
	var seen: Array = []
	_net.remote_player_sample.connect(func(peer_id: int, _p: Vector3,
			_y: float, _pi: float, _w: int, _a: bool) -> void:
		seen.append(peer_id))
	_net._feed_remote_sample(7, Vector3(1, 0, -5), 0.3, -0.1,
		WeaponDefs.WeaponKind.AK)
	_net._feed_remote_sample(1, Vector3.ZERO, 0.0, 0.0,
		WeaponDefs.WeaponKind.AK)
	assert_eq(seen, [7], "remote samples feed, own echo does not")

# --- Grenade visual replica ---

func test_grenade_throw_spawns_replica_on_other_peers() -> void:
	_setup_range()
	# Client 7 throws: the host (another peer) spawns the replica.
	var grenade_id := _net.register_grenade_throw(7,
		Vector3(0.0, 1.4, 0.0), Vector3(0.0, 3.0, -12.0), 100000,
		Grenade.Kind.SMOKE, 1.2)
	assert_gt(grenade_id, 0, "throw registers")
	assert_eq(_net.grenade_replica_count(), 1,
		"replica spawned on the host phone")
	var replica: Grenade = _net._grenade_replicas[grenade_id]
	assert_true(replica.is_replica)
	assert_eq(replica.kind, Grenade.Kind.SMOKE)
	assert_eq(replica.replica_thrower_peer_id, 7)
	assert_almost_eq(replica.fuse_left(), 1.2, 0.05,
		"replica carries the remaining fuse")
	assert_eq(replica.collision_layer, 0,
		"replica never blocks bodies or shots")
	assert_eq(replica.global_position, Vector3(0.0, 1.4, 0.0))

func test_own_throw_never_replicates_and_replica_never_damages() -> void:
	assert_eq(_net.host_match("Host"), OK)
	_net._update_registry_state(1, Vector3.ZERO, 0.0, 0.0)
	var grenade_id := _net.register_grenade_throw(1,
		Vector3(0.0, 1.4, 0.0), Vector3(0.0, 3.0, -12.0), 100000)
	assert_gt(grenade_id, 0)
	assert_eq(_net.grenade_replica_count(), 0,
		"thrower holds the real body, no replica")
	# A frag replica expiring next to the local player shakes/
	# suppresses locally but deals NO damage (server claims own
	# health) and frees itself.
	var combat := PlayerCombat.new()
	combat.is_local_player = true
	add_child_autofree(combat)
	var replica := _net._spawn_grenade_replica(99, 7,
		Grenade.Kind.FRAG, Vector3(2.0, 1.0, 0.0),
		Vector3.ZERO, 2.5)
	assert_not_null(replica)
	var hp := combat.health
	replica.explode_now()
	assert_eq(combat.health, hp, "replica frag deals no damage")
	assert_gt(combat.suppression, 0.0,
		"local feel still applies (shake/suppression)")
	assert_true(replica.is_queued_for_deletion(),
		"replica frees at fuse expiry")
	# Duplicate spawn for the same id is idempotent.
	var again := _net._spawn_grenade_replica(99, 7,
		Grenade.Kind.FRAG, Vector3.ZERO, Vector3.ZERO, 2.5)
	assert_eq(again, replica, "one replica per grenade id")

## TryHardsNetManager — LAN PvP networking for Try Hards (Godot 4 ENet).
##
## INTEGRATION (for the rebuild lead — the 5 lines for main.gd):
##   1. In main.gd _ready(), after the player is built:
##        _net = TryHardsNetManager.new()
##        _net.name = "NetManager"
##        add_child(_net)
##        _net.register_local_player(_movement, _combat)
##   2. The UI stream calls _net.host_match(player_name) to host, or
##      _net.discover_hosts() then _net.join_match(address) to join.
##   3. On match end / quit to menu: _net.stop_match().
##   4. Optional wiring (hitmarker + score for the UI stream):
##        _net.remote_hit_confirmed.connect(
##            func(dmg, head, killed): _combat.hit_confirmed.emit(dmg, head, killed))
##        _net.score_updated.connect(func(peer_id, kills): pass) # HUD scoreboard
##        _net.player_health_updated.connect(func(peer_id, hp): pass) # health bars
##   5. In PvP the lead must NOT spawn bots (BotSpawner stays idle) — the
##      remote players ARE the opponents. PlayerSync nodes are the hittable
##      bodies (collision layer 2, same as bots), so the existing hitscan in
##      player_combat.gd hits them and routes damage through this manager.
##
## NETWORK FACTS (fixed, documented):
##   - Game traffic: ENet (UDP) on port 7777 (GAME_PORT).
##   - LAN discovery: UDP broadcast on port 7778 (DISCOVERY_PORT).
##     Host listens on 7778 and answers "TRYHARDS" discovery requests;
##     clients broadcast a request and collect replies. A device is either
##     a host or a client, so the two sockets never clash on one device.
##   - Topology: server-authoritative. The host (peer id 1) owns every
##     player's health/kills; clients send state + damage requests to the
##     host, the host relays state and broadcasts health/score to all.
##   - State (position/yaw/pitch + omnimovement movement_state/
##     move_dir/speed) is unreliable RPC at 20 Hz; health, kills,
##     announce and roster are reliable RPCs.
##   - A client leaving never crashes the host: peer_disconnected removes
##     the registry entry + frees the remote player node, match continues.
##   - If the host leaves, clients get server_disconnected, clean up, and
##     get match_ended("Server left the match") — back to menu, no crash.
##
## HEADLESS TESTABILITY: the discovery packet codec, the player registry
## and disconnect cleanup are pure/testable (see test/test_net.gd). Real
## ENet host+join+sync+disconnect is proven by the two-process smoke test
## tools/net_smoke_test.sh (QA owns the live two-device test).
class_name TryHardsNetManager
extends Node

## Fixed ports. ENet game traffic is UDP 7777; discovery is UDP 7778.
const GAME_PORT := 7777
const DISCOVERY_PORT := 7778
const DISCOVERY_MAGIC := "TRYHARDS" # 8 ASCII bytes, first in every discovery packet
const PROTOCOL_VERSION := 1
const MAX_PLAYERS := 8 # host + 7 clients
const STATE_SEND_HZ := 20.0
## Phase A seq/ack/correction: every state packet carries a
## monotonic seq (host relays carry it too, so receivers drop
## reordered relays); the server acks seq + validated position to
## the sender only; the client records its predicted position per
## seq (NetSeams.Predictor) and applies auth-minus-predicted as a
## delta on its current position when drift exceeds the deadband.
## Seq never resets within a session (respawn/match-start clear
## pending predictions only), so an in-flight old packet can
## never look newer than the next one. Legacy packets (seq -1)
## keep the pre-Phase-A behaviour exactly: no dedupe, no ack.
const CORRECTION_DEADBAND_M := 0.02
const DISCOVERY_BROADCAST_INTERVAL_SECS := 0.5
const DISCOVERY_STALE_SECS := 5.0
const BROADCAST_ADDRESS := "255.255.255.255"
const DISCOVERY_TYPE_REQUEST := 1
const DISCOVERY_TYPE_REPLY := 2

## Server damage validation (anti-cheat): a client's damage claim is
## never trusted. The server recomputes damage from the shooter's
## server-tracked equipped GunData + falloff + the zone its own
## re-raycast finds, and rejects claims that fail identity / alive /
## spawn-protection / range / LOS / rate checks (see
## validate_damage_request). Tolerances absorb 20 Hz state +
## 100 ms interpolation + LAN latency, nothing more.
const DAMAGE_ORIGIN_TOLERANCE_M := 2.5 # claimed eye vs server shooter pos
const DAMAGE_HIT_TOLERANCE_M := 1.25 # claimed hit point vs target capsule
const DAMAGE_RANGE_TOLERANCE_M := 5.0 # beyond GameConfig.SHOT_RANGE
const DAMAGE_EYE_HEIGHT_M := 1.6
const DAMAGE_OTHER_MIN_INTERVAL_MSEC := 2000 # legacy; grenade claims are bound per tracked grenade+target instead

## Phase 9 lag compensation: the server records every player's
## validated position/facing/stance/hitbox capsules into a 1 s ring
## buffer (LagCompensation) and validates gun claims against the
## target's pose at (now - rewind), rewind = interp delay + shooter
## RTT + shot age clamped to 200 ms. Ping is server-measured from
## ENet when available; a claimed ping can only lower the rewind.
## Respawn/spawn/match-start/teleport break the history, so no
## shot validates against a previous life. Claims with no ping
## information (old clients, direct test calls) validate against
## the present exactly as before Phase 9.

## Server movement validation (anti-teleport/speed): a client's state
## packet is a CLAIM, checked against its last VALIDATED position with
## a leaky-bucket distance credit (credit refills at the speed cap, so
## flooding packets cannot bank the per-packet slack). The refill rate
## is STATE-AWARE (omnimovement): the packet's movement_state picks
## the cap, each above that state's legit speed — tac sprint any
## direction 7.0 (x1.1 knife = 7.7), bhop/air hard-capped 8.0, slide
## start 5.5*1.1+1.1 = 7.15, dive = slide + 1.5 boost = 8.65,
## g-slide = bhop-cap 8.0 * 1.38 = 11.04 (+ slide steer ~1.16x),
## crouch 2.5, prone 2.0. The banked credit absorbs state-transition
## packets (slide-end crouch still carrying slide velocity, dive
## landing prone with the g-slide boost decaying). Slide/dive refill
## is a BOUNDED boost window, not a permanent claim: after
## MOVE_BOOST_WINDOW_MSEC of continuous slide/dive claims (a legit
## slide is 1.2 s, slide->dive->prone fits inside) the refill falls
## back to base until a non-boost state re-arms it, so claiming
## SLIDE forever cannot sustain slide speed. A slow state honestly
## reported (prone/crouch) refills slow; a cheater reporting MOVE
## instead is still bounded by the MOVE/JUMP caps. Rise cap covers
## jump velocity sqrt(2*29*1.8) ~= 10.2 m/s and mantle climbs; fall
## cap covers long drops under gravity 29. Impossible-but-near
## claims are CLAMPED to the credit; gross teleports are REJECTED
## outright, whatever state they claim. Respawn and match start
## reset the baseline (see _server_accept_state).
const MOVE_MAX_SPEED_MPS := 11.6 # slide cap; also sizes the credit bucket
const MOVE_BASE_SPEED_MPS := 8.6 # unknown/legacy state: bhop 8.0 + margin
const MOVE_GROUND_SPEED_MPS := 8.2 # IDLE/MOVE: tac+knife 7.7 + margin
const MOVE_AIR_SPEED_MPS := 8.6 # JUMP/MANTLE: bhop cap 8.0 / mantle peak
const MOVE_SLIDE_SPEED_MPS := 11.6 # g-slide 11.04 + steer + margin
const MOVE_DIVE_SPEED_MPS := 9.4 # dive 8.65 + margin
const MOVE_CROUCH_SPEED_MPS := 3.2 # crouch-walk 2.5 + margin
const MOVE_PRONE_SPEED_MPS := 2.6 # prone 2.0 + margin (credit eats bursts)
const MOVE_LADDER_SPEED_MPS := 3.2 # ladder strafe/detach horizontal
const MOVE_BOOST_WINDOW_MSEC := 2000 # max continuous slide/dive refill
const MOVE_BOOST_REARM_MSEC := 350 # non-boost time that re-arms the window
const MOVE_MAX_RISE_MPS := 12.0
const MOVE_MAX_FALL_MPS := 45.0
const MOVE_SLACK_M := 0.75 # burst allowance on top of the refill
const MOVE_CREDIT_WINDOW_SECS := 0.25 # max banked credit, in seconds of cap
const MOVE_GROSS_TELEPORT_M := 25.0 # beyond credit+this: reject, don't clamp

## Server-tracked grenades: the throw is registered with the server
## (thrower from the RPC sender, origin checked against the thrower's
## VALIDATED position, speed capped at the combat throw lerp max
## 22 m/s + margin, one per life like PlayerCombat.grenades). An
## explosion claim must name a tracked grenade, land inside its fuse
## window, and put the blast within the distance that grenade could
## physically have travelled — a bare client blast claim is rejected.
const GRENADE_MAX_THROW_SPEED_MPS := 23.5
const GRENADE_ORIGIN_TOLERANCE_M := 2.5 # muzzle vs validated thrower pos
const GRENADE_BLAST_SLACK_M := 2.0
const GRENADE_EARLY_TOLERANCE_MSEC := 350 # claim this early vs fuse end
const GRENADE_LATE_TOLERANCE_MSEC := 1500 # lag spike after fuse end

enum NetState { OFFLINE, HOSTING, CLIENT }

## Emitted when a discovery reply arrives (also collected in discovered_hosts).
signal host_discovered(host_info: Dictionary)
## A peer joined the match (name may still be a placeholder until announce).
signal peer_joined(peer_id: int, player_name: String)
## A peer left / dropped. The match keeps running.
signal peer_left(peer_id: int)
## The local match ended (we stopped, or the server went away).
signal match_ended(reason: String)
## A join attempt failed (server unreachable / refused).
signal connection_failed(reason: String)
## The match is live: hosting started, or we connected to a host.
signal match_started
## The server confirmed one of OUR shots (hitmarker + score feed).
## victim_peer_id names the player the shot killed (0 when the shot
## did not kill): the client records the kill from this id, never from
## a remembered last target — fast successive shots at two targets
## would otherwise misattribute the kill.
signal remote_hit_confirmed(damage: float, headshot: bool, killed: bool, victim_peer_id: int)
## Server-authoritative kill: <shooter> killed <victim> (both peer ids).
## Fires on the HOST only (only the server runs the damage authority).
## The lead's wiring records remote-vs-remote kills from this; local
## kills are already covered by PlayerCombat.kill_attributed, and the
## local player's death is covered by PlayerSync.killed_by + died, so
## the handler skips those two cases to avoid double-recording.
signal pvp_kill(shooter_peer_id: int, victim_peer_id: int)
## The host pressed START (or PLAY AGAIN): everyone starts the match.
## Fires on the host when start_match_for_all() runs, and on every
## client when the broadcast RPC arrives. This is NOT match_started
## (which means "hosting started / connected") — the adapter forwards
## this one as match_started so the menu starts the match on all peers.
signal match_start_broadcast
## Any player's kill count changed (server broadcast).
signal score_updated(peer_id: int, kills: int)
## Any player's health changed (server broadcast).
signal player_health_updated(peer_id: int, health: float)
## The host broadcast the full match snapshot (scores, standings,
## timer, winner, state). Fires on clients when the broadcast RPC
## arrives. The client's controller applies it — this is how clients
## learn remote-vs-remote kills, the standings, and the match end.
signal match_snapshot_received(snapshot: Dictionary)
## Server-validated equipment effect on the LOCAL player
## (Phase 6): flash/stun kind, detonation pos, duration secs
## computed by the host. Main applies it to local combat.
signal equipment_effect(kind: int, pos: Vector3, duration: float)
## Another peer's smoke detonated (Phase 6): spawn cloud +
## register the LOS volume locally. Thrower already has it.
signal smoke_cloud(pos: Vector3)
## Another peer fired (suppression shot relay): segment + weapon
## for tracer/muzzle/sound/minimap in main. near_miss_dist >= 0
## means it passed that close to the LOCAL eye (server-computed
## from validated positions); suppression is already applied to
## the local combat before this fires. Never fires for own shots.
signal remote_shot(shooter_peer_id: int, origin: Vector3,
	end: Vector3, weapon_kind: int, near_miss_dist: float)
## Server death event (params only, before the health mirror):
## who died, who killed them, attacker pos, headshot, weapon,
## chest-velocity impulse. Main feeds killcam attribution.
signal player_death_event(victim_peer_id: int, killer_peer_id: int,
	from_pos: Vector3, headshot: bool, weapon_kind: int,
	impulse: Vector3)
## Replicated state sample for a remote peer (20 Hz relay, host
## and clients alike): killcam remote tracking in main. Body
## origin pos + yaw/pitch/weapon params only.
signal remote_player_sample(peer_id: int, pos: Vector3, yaw: float,
	pitch: float, weapon_kind: int, alive: bool)
## A remote throw's visual replica spawned locally (diagnostics/
## main hooks). The replica node itself is managed here.
signal grenade_replica_spawned(grenade_id: int,
	thrower_peer_id: int, kind: int)
## Phase A prediction: the server acked one of our state seqs and
## its validated position had drifted <error_m> from our predicted
## position at that seq; the correction delta was queued for
## Phase B smoothed application (movement since the acked seq
## preserved; only >1.25 m errors snap instantly).
signal prediction_corrected(seq: int, error_m: float)

var state: int = NetState.OFFLINE
var player_name := "Player"
## The host's MatchController, wired by the lead (main.gd). Used for
## the server-side spawn-protection check: the host's controller is
## the authority and tracks every rostered player's protection.
var match_controller: MatchController = null
## Health mode ruling the match (Phase 4): host's setting, set by
## main._apply_settings. Server regen/bleed/revive/plates follow
## it; clients mirror broadcasts.
var health_mode := TryHardsSettings.HEALTH_REGEN
var _health_broadcast_t := 0.0

## peer_id -> {peer_id, name, position: Vector3, yaw, pitch, health, kills}
var _players: Dictionary = {}
var _movement: PlayerMovement = null
var _combat: PlayerCombat = null
var _local_sync: PlayerSync = null
var _players_root: Node3D = null
var _peer: ENetMultiplayerPeer = null
var _responder: PacketPeerUDP = null # host: answers discovery requests on 7778
var _scanner: PacketPeerUDP = null # client: broadcasts requests, collects replies
var _discovering := false
var _discovered: Dictionary = {} # address -> {name, address, port, player_count, last_seen_msec}
var _last_broadcast_msec := 0
var _state_send_t := 0.0
var _sync_script: Script = load("res://scripts/player_sync.gd")
## Server-only: shooter peer_id -> earliest msec the next accepted
## damage claim of each kind may land (token-bucket style: half an
## interval of jitter grace, sustained rate capped at the gun's
## fire interval). Keys: "<peer>:gun" / ":melee" / ":other".
var _damage_next_allowed_msec: Dictionary = {}
var _stock_guns: Dictionary = {} # WeaponKind -> GunData (server caps)
## Server-only: grenade_id -> {thrower, origin, velocity, thrown_msec,
## hit_targets: Dictionary, self_damage_reported: bool}.
var _grenades: Dictionary = {}
var _next_grenade_id := 1
## Client-only: FIFO of Callables awaiting a grenade registration ack.
var _pending_grenade_callbacks: Array = []
## Phase 9: server-side hitbox history for lag-comp rewind.
var _lag := LagCompensation.new()
## Live grenade visual replicas by server grenade id (other
## peers' throws on this phone). Self-free at fuse expiry.
var _grenade_replicas: Dictionary = {}
var _grenade_script: Script = load("res://scripts/grenade.gd")
## Weapon drops (Patrick 2026-12-21): server drop_id ->
## {kind, mag, reserve, pos}; every phone's replica by id.
var _weapon_drops: Dictionary = {}
var _weapon_drop_nodes: Dictionary = {}
var _next_drop_id := 1
## Phase A: outbound state seq (monotonic, never resets) + client
## prediction bookkeeping.
var _state_seq := -1
var _predictor := NetSeams.Predictor.new()
## Phase B: correction deltas spread over ~180 ms (snap >1.25 m)
## instead of Phase A's one-frame rubber-band.
var _correction := NetSeams.CorrectionSmoother.new()
## Cumulative correction actually applied to the movement node;
## stamped into each prediction record so ack accounting can tell
## drift already issued from drift still owed (Phase B).
var _correction_applied_cum := Vector3.ZERO
var corrections_applied := 0 # telemetry/tests
var last_correction_error_m := 0.0
var _last_reject_log_msec := -100000 # telemetry throttle

func _ready() -> void:
	# Grenade (spawned by PlayerCombat, which has no net reference)
	# finds the manager through this group to register its throw.
	add_to_group("tryhards_net_manager")
	_players_root = Node3D.new()
	_players_root.name = "Players"
	add_child(_players_root)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func _process(delta: float) -> void:
	_poll_discovery_responder()
	_poll_discovery_scanner()
	if _discovering:
		_prune_stale_hosts()
	if state == NetState.OFFLINE:
		return
	if not is_server():
		_apply_pending_correction(delta)
	if is_server():
		_tick_server_health(delta)
	_state_send_t += delta
	if _state_send_t >= 1.0 / STATE_SEND_HZ:
		_state_send_t = 0.0
		_broadcast_local_state()

# ---------------------------------------------------------------- host/join

## Start hosting a match on GAME_PORT (7777). Returns OK or an Error.
## Also starts the discovery responder so LAN clients can find us.
func host_match(p_name: String = "Player") -> Error:
	if state != NetState.OFFLINE:
		push_warning("[Net] host_match: already in a match (state %d)" % state)
		return ERR_ALREADY_IN_USE
	player_name = p_name
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(GAME_PORT, MAX_PLAYERS - 1)
	if err != OK:
		push_error("[Net] host_match: create_server failed: %s" % err)
		return err
	_peer = peer
	multiplayer.multiplayer_peer = peer
	state = NetState.HOSTING
	_register_self()
	_ensure_local_sync()
	_start_discovery_responder()
	print("[Net] Hosting on port %d as '%s' (peer %d)" % [GAME_PORT, player_name, local_peer_id()])
	TelemetryLog.log_event("NET", "hosting port=%d" % GAME_PORT)
	match_started.emit()
	return OK

## Join a match at address (LAN IP or 127.0.0.1 for the smoke test).
## Returns OK if the client peer was created; the connection itself is
## async — match_started fires on connect, connection_failed on failure.
func join_match(address: String, p_name: String = "Player", port: int = GAME_PORT) -> Error:
	if state != NetState.OFFLINE:
		push_warning("[Net] join_match: already in a match (state %d)" % state)
		return ERR_ALREADY_IN_USE
	player_name = p_name
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(address, port)
	if err != OK:
		push_error("[Net] join_match: create_client failed: %s" % err)
		return err
	_peer = peer
	multiplayer.multiplayer_peer = peer
	state = NetState.CLIENT
	_register_self()
	_ensure_local_sync()
	print("[Net] Joining %s:%d as '%s'" % [address, port, player_name])
	TelemetryLog.log_event("NET", "joining %s:%d" % [address, port])
	return OK

## Leave the match cleanly (host or client). Safe to call when offline.
func stop_match() -> void:
	if state == NetState.OFFLINE and _peer == null:
		return
	_stop_discovery_responder()
	stop_discovery()
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = null
	state = NetState.OFFLINE
	_clear_match_state()
	print("[Net] Match stopped")
	TelemetryLog.log_event("NET", "match stopped")
	match_ended.emit("Left the match")

## Host only: tell EVERYONE the match starts now (lobby START / PLAY
## AGAIN). Broadcasts the RPC to all clients and fires locally too, so
## the host's own menu starts from the same signal. Clients ignore this
## call — only the host may start a match for everyone.
func start_match_for_all() -> void:
	if not is_server():
		return
	# Everyone is teleported to a spawn point for the (re)start: reset
	# every movement baseline + grenade allowance so the spawn jump is
	# not read as a teleport cheat.
	for peer_id in _players.keys():
		var entry: Dictionary = _players[peer_id]
		entry["position_reset"] = true
		entry["grenade_available"] = true
		entry["equipment_kind"] = -1
		entry["equipment_count"] = 0
		# Phase 9: everyone teleports to spawn — no rewind across it.
		_lag.break_history(peer_id, Time.get_ticks_msec(),
			"match_start")
	_grenades.clear()
	_reset_prediction() # spawn teleport: no pre-start ack yanks us
	TelemetryLog.log_event("NET", "match start broadcast players=%d" \
		% _players.size())
	rpc("_rpc_match_started")
	match_start_broadcast.emit()

## Host only: broadcast the full match snapshot (MatchController
## .get_snapshot()) to every client. Call it on every score change,
## on match end, and when a peer joins (full state for the newcomer).
## The snapshot carries state + winner + standings, so this is also
## the match-end broadcast: a client applying a snapshot whose state
## is ENDED ends its local match and shows the host's standings.
## Clients ignore this call — only the host may broadcast.
func broadcast_match_snapshot(snapshot: Dictionary) -> void:
	if not is_server():
		return
	rpc("_rpc_match_snapshot", snapshot)

func is_in_match() -> bool:
	return state != NetState.OFFLINE

func is_server() -> bool:
	return state == NetState.HOSTING

func local_peer_id() -> int:
	# No peer assigned yet (offline, before host/join): get_unique_id()
	# errors out loud, so return 0 (never a valid peer id) instead.
	if multiplayer.multiplayer_peer == null:
		return 0
	return multiplayer.get_unique_id()

## The lead calls this once in main.gd _ready(). Stored until a match
## starts; the local PlayerSync node is created by host/join_match.
func register_local_player(movement: PlayerMovement, combat: PlayerCombat) -> void:
	_movement = movement
	_combat = combat
	if _combat != null:
		_combat.health_changed.connect(_on_local_health_changed)
		_combat.respawned.connect(_on_local_respawned)
		if not _combat.plate_used.is_connected(_on_local_plate_used):
			_combat.plate_used.connect(_on_local_plate_used)
		# BUILD 13 Stream V: every weapon swap broadcasts the draw, so
		# the other phone plays the third-person draw-from-the-back
		# instead of the gun appearing in the hands.
		_combat.weapon_changed.connect(_on_local_weapon_changed)

# ---------------------------------------------------------------- discovery

## Start broadcasting discovery requests on the LAN. Replies arrive via
## host_discovered and accumulate in get_discovered_hosts(). Safe to call
## while hosting too (a host can also scan), but the UI only needs it pre-join.
func start_discovery() -> void:
	if _discovering:
		return
	var udp := PacketPeerUDP.new()
	var err: Error = udp.bind(0) # ephemeral port: replies come back here
	if err != OK:
		push_warning("[Net] start_discovery: could not bind a UDP socket: %s" % err)
		return
	udp.set_broadcast_enabled(true)
	_scanner = udp
	_discovering = true
	_discovered.clear()
	_last_broadcast_msec = 0
	print("[Net] Discovery scan started (broadcast port %d)" % DISCOVERY_PORT)

func stop_discovery() -> void:
	if not _discovering:
		return
	_discovering = false
	if _scanner != null:
		_scanner.close()
		_scanner = null

## One-shot scan: broadcast for timeout_secs, then return the hosts found.
## Each entry: {name, address, port, player_count}. Empty = none found.
func discover_hosts(timeout_secs: float = 2.0) -> Array:
	start_discovery()
	await get_tree().create_timer(timeout_secs).timeout
	stop_discovery()
	return get_discovered_hosts()

## Copy of the hosts found by the current/last scan, sorted by address.
func get_discovered_hosts() -> Array:
	var out: Array = []
	for address in _discovered.keys():
		out.append((_discovered[address] as Dictionary).duplicate())
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["address"]) < String(b["address"]))
	return out

# ---------------------------------------------------------------- players

## Copy of one player's registry entry, or {} if unknown.
func get_player_info(peer_id: int) -> Dictionary:
	if _players.has(peer_id):
		return (_players[peer_id] as Dictionary).duplicate()
	return {}

## Copy of the whole registry (peer_id -> entry).
func get_all_players() -> Dictionary:
	return _players.duplicate(true)

## A shot from the local player hit a remote player. Routes to the
## server (directly if we ARE the server) as a CLAIM: <damage> and
## <headshot> are advisory only — the server validates the claim
## (identity from the RPC sender, equipped GunData, range, LOS
## re-raycast, fire-interval rate limit) and recomputes the damage
## before applying it. <claim> carries the geometry the server
## checks: {kind: "gun"|"melee"|"other", origin, hit_position, zone,
## melee_stab, blast_position}. A claim with no kind/geometry is
## rejected server-side, so forged bare damage numbers do nothing.
func report_hit(target_peer_id: int, damage: float, headshot: bool,
		claim: Dictionary = {}) -> void:
	if not is_in_match():
		return
	# Phase 9: stamp gun claims with our measured RTT to the server
	# (0 on the host) + shot age, so the server can rewind the
	# target to the pose we saw. Advisory only — the server bounds
	# it by its own measurement and the 200 ms cap.
	if String(claim.get("kind", "")) == "gun" \
			and not claim.has("ping_msec"):
		claim = claim.duplicate()
		claim["ping_msec"] = measured_ping_msec(
			1 if not is_server() else local_peer_id())
		if not claim.has("shot_age_msec"):
			claim["shot_age_msec"] = 0.0
	if is_server():
		_handle_damage_request(target_peer_id, damage, headshot,
			local_peer_id(), claim)
		return
	if _local_sync != null and _peer != null \
			and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_local_sync.rpc_id(1, "_rpc_damage_request", target_peer_id, damage,
			headshot, local_peer_id(), claim)

## Local player fired a shot along origin->end (PlayerCombat, hit
## or miss). Relayed so every other phone sees/hears it and the
## player it nearly hit gets suppression. hit_peer_id: the peer
## actually hit (excluded from near-miss), -1 = hit a bot, 0 =
## world/miss. Params only; the server validates + recomputes.
func report_shot(origin: Vector3, end: Vector3, weapon_kind: int,
		hit_peer_id: int = 0) -> void:
	if not is_in_match():
		return
	if is_server():
		_handle_shot_event(local_peer_id(), origin, end,
			weapon_kind, hit_peer_id)
	elif _local_sync != null and _peer != null \
			and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_local_sync.rpc_id(1, "_rpc_shot_to_server", origin, end,
			weapon_kind, hit_peer_id)

## Server-only: validate one shot event and relay it. The claimed
## segment is never trusted for suppression: near-miss distances
## are recomputed HERE from each peer's validated position, the
## weapon/rate come from the server-tracked equipped gun, and a
## wall between muzzle and closest point kills the near-miss.
## Returns {ok, reason, weapon_kind, near: {peer_id: dist}}.
func _handle_shot_event(shooter_peer_id: int, origin: Vector3,
		end: Vector3, _claimed_weapon_kind: int, hit_peer_id: int,
		now_msec: int = -1) -> Dictionary:
	var now: int = now_msec if now_msec >= 0 else Time.get_ticks_msec()
	var reject := func(reason: String) -> Dictionary:
		return {"ok": false, "reason": reason, "weapon_kind": -1,
			"near": {}}
	if not _players.has(shooter_peer_id):
		return reject.call("unknown_shooter")
	var shooter_entry: Dictionary = _players[shooter_peer_id]
	if float(shooter_entry["health"]) <= 0.0 \
			or bool(shooter_entry.get("downed", false)):
		return reject.call("shooter_dead")
	if not origin.is_finite() or not end.is_finite():
		return reject.call("non_finite_segment")
	var segment_len := origin.distance_to(end)
	if segment_len < 0.1 \
			or segment_len > GameConfig.SHOT_RANGE + DAMAGE_RANGE_TOLERANCE_M:
		return reject.call("segment_out_of_range")
	var shooter_eye := _server_position_of(shooter_peer_id) \
		+ Vector3.UP * DAMAGE_EYE_HEIGHT_M
	if origin.distance_to(shooter_eye) > DAMAGE_ORIGIN_TOLERANCE_M:
		return reject.call("origin_too_far_from_shooter")
	# Weapon + fire interval as the SERVER knows them (state/swap
	# tracked), never the claimed kind: claiming a faster gun
	# cannot raise the suppression/tracer rate.
	var gun := _equipped_gun_for(shooter_peer_id)
	var weapon_kind: int = int(shooter_entry.get("weapon_kind",
		WeaponDefs.WeaponKind.AK))
	if not GunData.GUN_PATHS.has(weapon_kind):
		weapon_kind = WeaponDefs.WeaponKind.AK
	var interval_msec := int(round(gun.interval_secs() * 1000.0))
	var rate_key := "%d:shot" % shooter_peer_id
	if not _damage_rate_ok(rate_key, interval_msec, now):
		return reject.call("rate_limited")
	_damage_rate_consume(rate_key, interval_msec, now)
	# Near-miss per peer from validated positions (eye 1.55 m,
	# same geometry as PlayerCombat._notify_near_misses).
	var near: Dictionary = {}
	for peer_id in _players.keys():
		if peer_id == shooter_peer_id or peer_id == hit_peer_id:
			continue
		var entry: Dictionary = _players[peer_id]
		if float(entry["health"]) <= 0.0 \
				or bool(entry.get("downed", false)):
			continue
		var eye := _server_position_of(peer_id) + Vector3.UP * 1.55
		if origin.distance_to(eye) < 2.0:
			continue # point-blank muzzle, not a passing bullet
		var closest := PlayerCombat.segment_point_closest(origin, end, eye)
		if float(closest["t"]) <= 0.01:
			continue # behind the shooter
		if float(closest["dist"]) > PlayerCombat.SUPPRESSION_RADIUS_M:
			continue
		if _world_occluded(origin, closest["point"], shooter_peer_id):
			continue # no suppression through cover
		near[peer_id] = float(closest["dist"])
	# Bots live on the host: a CLIENT's shot suppresses host bots
	# here (the host's own shots already did it locally in combat;
	# hit_peer_id -1 means a bot took the hit, not a near-miss).
	if shooter_peer_id != local_peer_id() and hit_peer_id != -1 \
			and is_inside_tree():
		for node in get_tree().get_nodes_in_group("combatants"):
			var c := node as PlayerCombat
			if c == null or c == _combat or c.is_local_player \
					or c.is_dead or c.is_downed:
				continue
			var eye := c.eye_position()
			if origin.distance_to(eye) < 2.0:
				continue
			var closest := PlayerCombat.segment_point_closest(
				origin, end, eye)
			if float(closest["t"]) > 0.01 \
					and float(closest["dist"]) \
						<= PlayerCombat.SUPPRESSION_RADIUS_M \
					and not _world_occluded(origin, closest["point"],
						shooter_peer_id):
				c.register_near_miss(float(closest["dist"]), origin,
					weapon_kind)
	# Relay to everyone but the shooter (they have local effects).
	for peer_id in _players.keys():
		if peer_id == shooter_peer_id:
			continue
		var dist := float(near.get(peer_id, -1.0))
		if peer_id == local_peer_id():
			_on_remote_shot(shooter_peer_id, origin, end,
				weapon_kind, dist)
		elif _peer_connected(peer_id):
			var node: Node = _players_root.get_node_or_null(
				str(shooter_peer_id))
			if node != null:
				(node as PlayerSync).rpc_id(peer_id,
					"_rpc_remote_shot", shooter_peer_id, origin, end,
					weapon_kind, dist)
	return {"ok": true, "reason": "relayed",
		"weapon_kind": weapon_kind, "near": near}

## A relayed remote shot reached this phone: apply suppression
## when the server says it passed close to our eye, reveal the
## shooter on the minimap, and hand the segment to main for
## tracer/muzzle/sound. Own shots never land here.
func _on_remote_shot(shooter_peer_id: int, origin: Vector3,
		end: Vector3, weapon_kind: int, near_miss_dist: float) -> void:
	if shooter_peer_id == local_peer_id():
		return
	if near_miss_dist >= 0.0 and _combat != null:
		_combat.register_near_miss(near_miss_dist, origin, weapon_kind)
	var node: Node = _players_root.get_node_or_null(str(shooter_peer_id)) \
		if _players_root != null else null
	if node is PlayerSync:
		(node as PlayerSync).fired.emit()
	remote_shot.emit(shooter_peer_id, origin, end, weapon_kind,
		near_miss_dist)

## Killcam feed: one replicated sample for a remote peer. Called
## from the state relay paths (host: validated client state;
## client: server relay). Own echo never feeds.
func _feed_remote_sample(peer_id: int, pos: Vector3, yaw: float,
		pitch: float, weapon_kind: int) -> void:
	if peer_id == local_peer_id() or not pos.is_finite():
		return
	var alive := true
	if _players.has(peer_id):
		var entry: Dictionary = _players[peer_id]
		alive = float(entry.get("health", 100.0)) > 0.0 \
			or bool(entry.get("downed", false))
	remote_player_sample.emit(peer_id, pos, yaw, pitch,
		weapon_kind, alive)

# ---------------------------------------------------------------- codec
# Discovery packet layout (all Godot-side, encode/decode are paired):
#   request: MAGIC(8) + version(u8) + type(u8=1)
#   reply:   MAGIC(8) + version(u8) + type(u8=2) + name_len(u8)
#            + name(utf8) + game_port(u16) + player_count(u8)
# Anything else (bad magic, wrong version, unknown type, truncated)
# decodes to {} and is ignored.

static func encode_discovery_request() -> PackedByteArray:
	var data := PackedByteArray()
	data.append_array(DISCOVERY_MAGIC.to_utf8_buffer())
	data.append(PROTOCOL_VERSION)
	data.append(DISCOVERY_TYPE_REQUEST)
	return data

static func encode_discovery_reply(host_name: String, game_port: int, player_count: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.append_array(DISCOVERY_MAGIC.to_utf8_buffer())
	data.append(PROTOCOL_VERSION)
	data.append(DISCOVERY_TYPE_REPLY)
	var name_bytes: PackedByteArray = host_name.to_utf8_buffer()
	data.append(mini(name_bytes.size(), 255))
	data.append_array(name_bytes.slice(0, mini(name_bytes.size(), 255)))
	data.resize(data.size() + 2)
	data.encode_u16(data.size() - 2, game_port)
	data.append(clampi(player_count, 0, 255))
	return data

static func decode_discovery_packet(data: PackedByteArray) -> Dictionary:
	if data.size() < 10:
		return {}
	if data.slice(0, 8).get_string_from_utf8() != DISCOVERY_MAGIC:
		return {}
	if data.decode_u8(8) != PROTOCOL_VERSION:
		return {}
	var ptype: int = data.decode_u8(9)
	if ptype == DISCOVERY_TYPE_REQUEST:
		return {"type": "request", "version": PROTOCOL_VERSION}
	if ptype != DISCOVERY_TYPE_REPLY:
		return {}
	if data.size() < 11:
		return {}
	var name_len: int = data.decode_u8(10)
	if data.size() < 11 + name_len + 3:
		return {}
	var out := {"type": "reply", "version": PROTOCOL_VERSION}
	out["name"] = data.slice(11, 11 + name_len).get_string_from_utf8()
	out["port"] = data.decode_u16(11 + name_len)
	out["player_count"] = data.decode_u8(13 + name_len)
	return out

# ---------------------------------------------------------------- internals

func _register_self() -> void:
	_players[local_peer_id()] = {
		"peer_id": local_peer_id(), "name": player_name,
		"position": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0,
		"health": GameConfig.MAX_HEALTH, "kills": 0,
		"armor": 0.0, "plates": 0, "downed": false, "bleed_left": 0.0,
		"last_damage_msec": -100000, "last_attacker": 0,
		"revive_progress": 0.0, "revive_by": 0, "revive_heartbeat_msec": -100000,
		"last_plate_msec": -100000, "team": 1,
		"weapon_kind": _combat.current_weapon if _combat != null \
			else WeaponDefs.WeaponKind.AK,
		# Movement validation baseline (server): last validated
		# position lives in "position" above; these track the credit
		# buckets and respawn/spawn resets. "position_reset" accepts
		# the next state packet wherever it lands (spawn/respawn).
		"has_validated_position": false, "position_reset": true,
		"validated_msec": 0, "move_credit_m": _move_credit_cap(),
		"rise_credit_m": _rise_credit_cap(),
		"fall_credit_m": _fall_credit_cap(),
		"pending_respawn_position": null,
		"grenade_available": true,
		"equipment_kind": -1, "equipment_count": 0,
		# Omnimovement replication (last accepted/relayed state):
		# RemoteState (-1 = unknown/legacy), body-local move
		# direction (strafe, forward), horizontal speed m/s.
		"movement_state": -1, "move_dir": Vector2.ZERO, "speed": -1.0,
		"boost_started_msec": -1, "non_boost_since_msec": -1,
		"last_state_seq": -1, # Phase A: newest accepted state seq
	}

func _ensure_local_sync() -> void:
	if _local_sync != null:
		return
	var sync: PlayerSync = _sync_script.new()
	sync.peer_id = local_peer_id()
	sync.player_name = player_name
	sync.is_local = true
	sync.net_manager = self
	sync.name = str(local_peer_id())
	_players_root.add_child(sync)
	_local_sync = sync

func _add_remote_player(peer_id: int, p_name: String) -> PlayerSync:
	if peer_id == local_peer_id():
		return null
	var existing: Node = _players_root.get_node_or_null(str(peer_id))
	if existing != null:
		return existing as PlayerSync
	if not _players.has(peer_id):
		_players[peer_id] = {
			"peer_id": peer_id, "name": p_name,
			"position": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0,
			"health": GameConfig.MAX_HEALTH, "kills": 0,
			"armor": 0.0, "plates": 0, "downed": false, "bleed_left": 0.0,
			"last_damage_msec": -100000, "last_attacker": 0,
			"revive_progress": 0.0, "revive_by": 0, "revive_heartbeat_msec": -100000,
			"last_plate_msec": -100000, "team": 1,
			# Server-tracked equipped gun (state/swap packets update
			# it); damage validation caps to THIS gun, never to a
			# kind named in the damage claim itself.
			"weapon_kind": WeaponDefs.WeaponKind.AK,
			# Movement validation baseline (server): last validated
			# position lives in "position" above; these track the credit
			# buckets and respawn/spawn resets. "position_reset" accepts
			# the next state packet wherever it lands (spawn/respawn).
			"has_validated_position": false, "position_reset": true,
			"validated_msec": 0, "move_credit_m": _move_credit_cap(),
			"rise_credit_m": _rise_credit_cap(),
			"fall_credit_m": _fall_credit_cap(),
			"pending_respawn_position": null,
			"grenade_available": true,
			"equipment_kind": -1, "equipment_count": 0,
			# Omnimovement replication (see _register_self).
			"movement_state": -1, "move_dir": Vector2.ZERO, "speed": -1.0,
			"boost_started_msec": -1, "non_boost_since_msec": -1,
			"last_state_seq": -1, # Phase A (see _register_self)
		}
	else:
		(_players[peer_id] as Dictionary)["name"] = p_name
	var sync: PlayerSync = _sync_script.new()
	sync.peer_id = peer_id
	sync.player_name = p_name
	sync.is_local = false
	sync.net_manager = self
	sync.name = str(peer_id)
	_players_root.add_child(sync)
	return sync

func _remove_remote_player(peer_id: int) -> void:
	_players.erase(peer_id)
	_lag.forget(peer_id)
	for grenade_id in _grenades.keys():
		if int((_grenades[grenade_id] as Dictionary)["thrower"]) == peer_id:
			_grenades.erase(grenade_id)
	var node: Node = _players_root.get_node_or_null(str(peer_id))
	if node != null:
		node.queue_free()

func _clear_match_state() -> void:
	_reset_prediction() # seq counter keeps climbing (Phase A)
	_players.clear()
	_lag.clear()
	_damage_next_allowed_msec.clear()
	_grenades.clear()
	_pending_grenade_callbacks.clear()
	for grenade_id in _grenade_replicas.keys():
		var replica: Node = _grenade_replicas[grenade_id]
		if is_instance_valid(replica):
			replica.queue_free()
	_grenade_replicas.clear()
	_discovered.clear()
	if _local_sync != null:
		_local_sync.queue_free()
		_local_sync = null
	for child in _players_root.get_children():
		child.queue_free()

func _broadcast_local_state() -> void:
	if _local_sync == null or _movement == null:
		return
	var pos: Vector3 = _movement.global_position
	var yaw := 0.0
	var pitch := 0.0
	if _movement.view_rig != null:
		yaw = _movement.view_rig.rotation.y
		pitch = _movement.view_rig.rotation.x
	# Omnimovement state for the remote puppet: slide/dive/prone/
	# crouch/sprint state + direction relative to the facing yaw, so
	# a backward/strafe tac sprint animates as one (not a forward run).
	var omni := omni_state_for(_movement.state, _movement.current_pose,
		_movement.speed, _movement.velocity, yaw)
	# Host's own registry mirrors the omni fields (position/credits
	# stay untouched: the host is trusted and _server_position_of
	# reads its movement node directly).
	if is_server() and _players.has(local_peer_id()):
		var own: Dictionary = _players[local_peer_id()]
		own["movement_state"] = omni["movement_state"]
		own["move_dir"] = omni["move_dir"]
		own["speed"] = omni["speed"]
		# Phase 9: host history at the same 20 Hz as state sends,
		# so client shots at the host rewind like any other target.
		var own_stance := PlayerSync.stance_for_state(
			int(omni["movement_state"]))
		_lag.record(local_peer_id(), Time.get_ticks_msec(), pos,
			yaw, pitch, int(omni["movement_state"]), own_stance,
			_hitbox_segments_of(local_peer_id(), pos, own_stance))
	# Health/kills are NOT in the state packet: the server owns them
	# (see _rpc_health / _rpc_score); a stale state packet must never
	# overwrite a reliable health update.
	_state_seq += 1
	if not is_server():
		# Predicted position for this seq: the server ack will be
		# measured against exactly this (Phase A correction).
		_predictor.record_prediction(_state_seq, pos,
			_correction_applied_cum)
	elif _players.has(local_peer_id()):
		(_players[local_peer_id()] as Dictionary)["last_state_seq"] = _state_seq
	_local_sync.broadcast_state(pos, yaw, pitch,
		_combat.current_weapon if _combat != null else -1,
		int(omni["movement_state"]), omni["move_dir"], float(omni["speed"]),
		_state_seq)

## Local movement -> replicated omnimovement state. Pure mapping
## (testable without a movement node): PlayerMovement.State/Pose +
## horizontal velocity + facing yaw -> {movement_state: RemoteState,
## move_dir: Vector2 (strafe, forward) unit direction relative to
## yaw, speed: horizontal m/s}. Sprint/tac are MOVE + speed (the
## puppet's drive_remote reads tac off speed > 6.2); direction is
## what makes omnidirectional sprint read correctly. Dive is AIR
## with Pose.DIVE (PlayerMovement._diving's public pose view).
static func omni_state_for(move_state: int, pose: int, speed: float,
		velocity: Vector3, yaw: float) -> Dictionary:
	var remote := CharacterAnimation.RemoteState.MOVE
	match move_state:
		PlayerMovement.State.SLIDE:
			remote = CharacterAnimation.RemoteState.SLIDE
		PlayerMovement.State.PRONE, PlayerMovement.State.DOWNED:
			remote = CharacterAnimation.RemoteState.PRONE
		PlayerMovement.State.CROUCH_IDLE, PlayerMovement.State.CROUCH_WALK:
			remote = CharacterAnimation.RemoteState.CROUCH
		PlayerMovement.State.AIR:
			remote = CharacterAnimation.RemoteState.DIVE \
				if pose == PlayerMovement.Pose.DIVE \
				else CharacterAnimation.RemoteState.JUMP
		PlayerMovement.State.MANTLE:
			remote = CharacterAnimation.RemoteState.MANTLE
		PlayerMovement.State.LADDER:
			remote = CharacterAnimation.RemoteState.LADDER
		PlayerMovement.State.DEAD:
			remote = CharacterAnimation.RemoteState.DEAD
		PlayerMovement.State.IDLE:
			remote = CharacterAnimation.RemoteState.IDLE \
				if speed < 0.1 else CharacterAnimation.RemoteState.MOVE
		_: # WALK / SPRINT / TAC_SPRINT: MOVE, speed tells them apart
			remote = CharacterAnimation.RemoteState.MOVE
	var horiz := Vector2(velocity.x, velocity.z).length()
	# Mantle velocity is zeroed (scripted climb); its speed is not
	# locomotion. Everywhere else take the fresher of the measured
	# speed and the current velocity (slide/dive entry tick).
	var out_speed := horiz if move_state == PlayerMovement.State.MANTLE \
		else maxf(horiz, speed)
	var move_dir := Vector2.ZERO
	if horiz > 0.01:
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		move_dir = Vector2(flat.dot(right), flat.dot(forward)).normalized()
	return {"movement_state": remote, "move_dir": move_dir,
		"speed": out_speed}

## Sanitize a claimed omnimovement state before it is stored,
## relayed, or fed to a puppet: unknown state -> -1 (legacy/derive),
## non-finite direction -> ZERO, direction clamped to unit length,
## speed clamped to the slide cap (-1 = unknown stays unknown).
## The claimed speed/direction are animation data only; movement
## validation always measures the position delta itself.
static func sanitize_omni(movement_state: int, move_dir: Vector2,
		speed: float) -> Dictionary:
	var clean_state := movement_state \
		if movement_state >= CharacterAnimation.RemoteState.IDLE \
		and movement_state <= CharacterAnimation.RemoteState.MANTLE \
		else -1
	var clean_dir := Vector2.ZERO
	if move_dir.is_finite():
		clean_dir = move_dir.limit_length(1.0)
	var clean_speed := -1.0
	if not is_nan(speed) and not is_inf(speed) and speed >= 0.0:
		clean_speed = minf(speed, MOVE_MAX_SPEED_MPS)
	return {"movement_state": clean_state, "move_dir": clean_dir,
		"speed": clean_speed}

## TRUSTED registry write (server relay received by a client, the
## host's own state, test setup): position/yaw/pitch only — health and
## kills are server-authoritative and never come from state packets.
## A client's state claim on the SERVER must go through
## _server_accept_state below, never straight here.
func _update_registry_state(peer_id: int, pos: Vector3, yaw: float,
		pitch: float, weapon_kind: int = -1, movement_state: int = -1,
		move_dir: Vector2 = Vector2.ZERO, speed: float = -1.0,
		now_msec: int = -1) -> void:
	if not _players.has(peer_id):
		return
	var entry: Dictionary = _players[peer_id]
	entry["position"] = pos
	entry["yaw"] = yaw
	entry["pitch"] = pitch
	entry["has_validated_position"] = true
	entry["position_reset"] = false
	entry["validated_msec"] = now_msec if now_msec >= 0 \
		else Time.get_ticks_msec()
	entry["move_credit_m"] = _move_credit_cap()
	entry["rise_credit_m"] = _rise_credit_cap()
	entry["fall_credit_m"] = _fall_credit_cap()
	var omni := sanitize_omni(movement_state, move_dir, speed)
	entry["movement_state"] = omni["movement_state"]
	entry["move_dir"] = omni["move_dir"]
	entry["speed"] = omni["speed"]
	if GunData.GUN_PATHS.has(weapon_kind):
		entry["weapon_kind"] = weapon_kind
	if is_server():
		_record_history(peer_id, int(entry["validated_msec"]))

## Phase 9: record the peer's current validated registry state +
## hitbox capsules into the lag-comp ring buffer (server only).
func _record_history(peer_id: int, now_msec: int) -> void:
	if not _players.has(peer_id):
		return
	var entry: Dictionary = _players[peer_id]
	var pos: Vector3 = entry.get("position", Vector3.ZERO)
	var movement_state := int(entry.get("movement_state", -1))
	var stance := PlayerSync.stance_for_state(movement_state)
	_lag.record(peer_id, now_msec, pos,
		float(entry.get("yaw", 0.0)), float(entry.get("pitch", 0.0)),
		movement_state, stance,
		_hitbox_segments_of(peer_id, pos, stance))

## Hitbox capsules for a peer, aligned to its validated position:
## the puppet's pose shape, shifted from the puppet's interpolated
## spot to the validated spot (the puppet trails validation by the
## interp buffer). A puppet more than 3 m from validation is not
## describing this body right now — return no capsules and the
## rewound ray uses axis geometry instead of a stranger's pose.
## Same for a puppet whose STANCE differs from the validated stance
## (audit G4): for ~100 ms after slide/prone/dive entry the puppet
## still shows the pre-transition pose, and shifting that standing
## pose to the post-transition position records a target shape the
## shooter never saw there (mirror-image on exit: low pose at the
## exposed spot, fair hits reject). Record [] instead and let the
## stance-aware fallback (ShotPipeline G2) judge the sample.
func _hitbox_segments_of(peer_id: int, validated_pos: Vector3,
		validated_stance: int) -> Array:
	var boxes: Hitboxes = null
	var body_pos := validated_pos
	if peer_id == local_peer_id() and _movement != null:
		body_pos = _movement.global_position
		if _movement.world_model != null:
			boxes = _movement.world_model.hitboxes
	else:
		var node: Node = _players_root.get_node_or_null(str(peer_id)) \
			if _players_root != null else null
		if node is PlayerSync:
			var sync := node as PlayerSync
			body_pos = sync.global_position
			if sync.world_model != null:
				boxes = sync.world_model.hitboxes
	if boxes == null:
		return []
	if boxes.stance() != validated_stance:
		return [] # transition hybrid: see header (audit G4)
	var shift: Vector3 = validated_pos - body_pos
	if shift.length() > 3.0:
		return []
	var segments := boxes.capsule_segments()
	if shift.length() > 0.001:
		for segment in segments:
			segment["a"] = (segment["a"] as Vector3) + shift
			segment["b"] = (segment["b"] as Vector3) + shift
	return segments

## Server-measured RTT to a peer in msec (ENet statistic), 0 for
## the host itself, -1 when unavailable (offline / not connected /
## unit test). This is the ping the lag-comp bound trusts; a
## client's claimed ping can only lower the rewind.
func measured_ping_msec(peer_id: int) -> float:
	if peer_id == local_peer_id():
		return 0.0
	if _peer == null or not multiplayer.get_peers().has(peer_id):
		return -1.0 # get_peer() on an unknown id errors out loud
	var packet_peer := _peer.get_peer(peer_id)
	if packet_peer == null:
		return -1.0
	var rtt := packet_peer.get_statistic(
		ENetPacketPeer.PEER_ROUND_TRIP_TIME)
	return float(rtt) if rtt > 0 else -1.0

static func _move_credit_cap() -> float:
	return MOVE_MAX_SPEED_MPS * MOVE_CREDIT_WINDOW_SECS + MOVE_SLACK_M

static func _rise_credit_cap() -> float:
	return MOVE_MAX_RISE_MPS * MOVE_CREDIT_WINDOW_SECS + MOVE_SLACK_M

static func _fall_credit_cap() -> float:
	return MOVE_MAX_FALL_MPS * MOVE_CREDIT_WINDOW_SECS + MOVE_SLACK_M

## Horizontal credit refill rate (m/s) for a claimed movement state.
## Slide/dive refill fast only inside the bounded boost window (see
## MOVE_BOOST_*): the window starts on the first boost claim, keeps
## running through brief non-boost packets (alternating SLIDE/MOVE
## cannot restart it), and re-arms only after MOVE_BOOST_REARM_MSEC
## of non-boost state. Mutates the entry's boost bookkeeping.
func _move_refill_mps(entry: Dictionary, movement_state: int,
		now: int) -> float:
	var boost_mps := 0.0
	if movement_state == CharacterAnimation.RemoteState.SLIDE:
		boost_mps = MOVE_SLIDE_SPEED_MPS
	elif movement_state == CharacterAnimation.RemoteState.DIVE:
		boost_mps = MOVE_DIVE_SPEED_MPS
	if boost_mps > 0.0:
		entry["non_boost_since_msec"] = -1
		if int(entry.get("boost_started_msec", -1)) < 0:
			entry["boost_started_msec"] = now
		if now - int(entry["boost_started_msec"]) \
				<= MOVE_BOOST_WINDOW_MSEC:
			return boost_mps
		return MOVE_BASE_SPEED_MPS # window spent: slide claim no longer pays
	if int(entry.get("boost_started_msec", -1)) >= 0:
		if int(entry.get("non_boost_since_msec", -1)) < 0:
			entry["non_boost_since_msec"] = now
		elif now - int(entry["non_boost_since_msec"]) \
				>= MOVE_BOOST_REARM_MSEC:
			entry["boost_started_msec"] = -1
			entry["non_boost_since_msec"] = -1
	match movement_state:
		CharacterAnimation.RemoteState.IDLE, \
		CharacterAnimation.RemoteState.MOVE:
			return MOVE_GROUND_SPEED_MPS
		CharacterAnimation.RemoteState.JUMP, \
		CharacterAnimation.RemoteState.MANTLE:
			return MOVE_AIR_SPEED_MPS
		CharacterAnimation.RemoteState.CROUCH:
			return MOVE_CROUCH_SPEED_MPS
		CharacterAnimation.RemoteState.PRONE:
			return MOVE_PRONE_SPEED_MPS
		CharacterAnimation.RemoteState.LADDER:
			return MOVE_LADDER_SPEED_MPS
		_:
			return MOVE_BASE_SPEED_MPS

## Server-only: validate one client's state CLAIM against its last
## validated position. Returns {ok, position, reason, movement_state,
## move_dir, speed}: on ok the registry baseline moves to <position>
## (the claim itself, or the claim clamped to the distance credit
## when it was merely too fast) and the sanitized omnimovement state
## is stored for relay; on reject the baseline does not move and
## nothing is relayed. Spawn/respawn resets (position_reset, set on
## join, match start and respawn) accept the next packet wherever it
## lands. A state packet from a dead player is stashed as the
## pending respawn position and only becomes the baseline when the
## respawn itself is honoured, so packet ordering (unreliable state
## vs reliable respawn) cannot be used to teleport while alive.
##
## Phase A: <seq> is the sender's monotonic state sequence (-1 =
## legacy packet, no dedupe/ack). A seq at/behind the newest one
## already consumed for this peer is a reordered/duplicate
## unreliable packet: dropped as "stale_seq" before it can move
## the baseline, overwrite the pending respawn, or spend credit.
## Every verdict carries {seq, ack}: ack=true means the caller
## should ack seq + verdict position back to the sender (accepted,
## clamped, or teleport-rejected — the ack position is then the
## authoritative spot the client corrects toward); dead-pending,
## stale and bad-geometry verdicts ack nothing.
func _server_accept_state(peer_id: int, pos: Vector3, yaw: float,
		pitch: float, weapon_kind: int = -1, now_msec: int = -1,
		movement_state: int = -1, move_dir: Vector2 = Vector2.ZERO,
		speed: float = -1.0, seq: int = -1) -> Dictionary:
	var now: int = now_msec if now_msec >= 0 else Time.get_ticks_msec()
	var omni := sanitize_omni(movement_state, move_dir, speed)
	if not _players.has(peer_id):
		return {"ok": false, "position": Vector3.ZERO,
			"reason": "unknown_peer", "seq": seq, "ack": false}
	var entry: Dictionary = _players[peer_id]
	var baseline: Vector3 = entry.get("position", Vector3.ZERO)
	if not pos.is_finite() or is_nan(yaw) or is_inf(yaw) \
			or is_nan(pitch) or is_inf(pitch):
		return {"ok": false, "position": baseline,
			"reason": "bad_geometry", "seq": seq, "ack": false}
	if seq >= 0:
		if seq <= int(entry.get("last_state_seq", -1)):
			return {"ok": false, "position": baseline,
				"reason": "stale_seq", "seq": seq, "ack": false}
		entry["last_state_seq"] = seq
	if float(entry["health"]) <= 0.0 and not bool(entry.get("downed", false)):
		entry["pending_respawn_position"] = pos
		entry["pending_respawn_yaw"] = yaw
		entry["pending_respawn_pitch"] = pitch
		entry["pending_respawn_movement_state"] = omni["movement_state"]
		entry["pending_respawn_move_dir"] = omni["move_dir"]
		entry["pending_respawn_speed"] = omni["speed"]
		return {"ok": false, "position": baseline,
			"reason": "dead_pending_respawn", "seq": seq, "ack": false}
	if bool(entry.get("position_reset", false)) \
			or not bool(entry.get("has_validated_position", false)):
		_store_validated_state(entry, pos, yaw, pitch, weapon_kind, now,
			int(omni["movement_state"]), omni["move_dir"],
			float(omni["speed"]))
		# Phase 9: spawn/respawn teleport — history breaks here,
		# the new life's first sample is the spawn position.
		_lag.break_history(peer_id, now, "spawn_reset")
		_record_history(peer_id, now)
		return {"ok": true, "position": pos, "reason": "spawn_reset",
			"movement_state": omni["movement_state"],
			"move_dir": omni["move_dir"], "speed": omni["speed"],
			"seq": seq, "ack": seq >= 0}
	# Refill the distance credits for the elapsed server time. The
	# bucket caps are what stop packet flooding from banking slack:
	# sustained speed can never exceed the state cap, however many
	# packets arrive.
	var dt := clampf(float(now - int(entry.get("validated_msec", now))) / 1000.0,
		0.0, 1.0)
	entry["validated_msec"] = now
	var move_credit := minf(float(entry.get("move_credit_m", 0.0)) \
		+ _move_refill_mps(entry, int(omni["movement_state"]), now) * dt,
		_move_credit_cap())
	var rise_credit := minf(float(entry.get("rise_credit_m", 0.0)) \
		+ MOVE_MAX_RISE_MPS * dt, _rise_credit_cap())
	var fall_credit := minf(float(entry.get("fall_credit_m", 0.0)) \
		+ MOVE_MAX_FALL_MPS * dt, _fall_credit_cap())
	var delta: Vector3 = pos - baseline
	var horiz := Vector2(delta.x, delta.z)
	var horiz_dist := horiz.length()
	var vert_credit := rise_credit if delta.y >= 0.0 else fall_credit
	if horiz_dist > move_credit + MOVE_GROSS_TELEPORT_M \
			or absf(delta.y) > vert_credit + MOVE_GROSS_TELEPORT_M:
		entry["move_credit_m"] = move_credit
		entry["rise_credit_m"] = rise_credit
		entry["fall_credit_m"] = fall_credit
		return {"ok": false, "position": baseline,
			"reason": "teleport_rejected", "seq": seq, "ack": seq >= 0}
	var accepted := pos
	var reason := "accepted"
	if horiz_dist > move_credit:
		var scaled := horiz * (move_credit / horiz_dist)
		accepted.x = baseline.x + scaled.x
		accepted.z = baseline.z + scaled.y
		reason = "clamped_speed"
	if absf(delta.y) > vert_credit:
		accepted.y = baseline.y + signf(delta.y) * vert_credit
		reason = "clamped_speed"
	entry["move_credit_m"] = move_credit - minf(horiz_dist, move_credit)
	if delta.y >= 0.0:
		entry["rise_credit_m"] = rise_credit - minf(delta.y, rise_credit)
		entry["fall_credit_m"] = fall_credit
	else:
		entry["fall_credit_m"] = fall_credit - minf(-delta.y, fall_credit)
		entry["rise_credit_m"] = rise_credit
	entry["position"] = accepted
	entry["yaw"] = yaw
	entry["pitch"] = pitch
	entry["movement_state"] = omni["movement_state"]
	entry["move_dir"] = omni["move_dir"]
	entry["speed"] = omni["speed"]
	if GunData.GUN_PATHS.has(weapon_kind):
		entry["weapon_kind"] = weapon_kind
	_record_history(peer_id, now)
	return {"ok": true, "position": accepted, "reason": reason,
		"movement_state": omni["movement_state"],
		"move_dir": omni["move_dir"], "speed": omni["speed"],
		"seq": seq, "ack": seq >= 0}

func _store_validated_state(entry: Dictionary, pos: Vector3, yaw: float,
		pitch: float, weapon_kind: int, now: int,
		movement_state: int = -1, move_dir: Vector2 = Vector2.ZERO,
		speed: float = -1.0) -> void:
	entry["position"] = pos
	entry["yaw"] = yaw
	entry["pitch"] = pitch
	entry["has_validated_position"] = true
	entry["position_reset"] = false
	entry["validated_msec"] = now
	entry["move_credit_m"] = _move_credit_cap()
	entry["rise_credit_m"] = _rise_credit_cap()
	entry["fall_credit_m"] = _fall_credit_cap()
	var omni := sanitize_omni(movement_state, move_dir, speed)
	entry["movement_state"] = omni["movement_state"]
	entry["move_dir"] = omni["move_dir"]
	entry["speed"] = omni["speed"]
	# Spawn/respawn: a fresh life gets a fresh slide/dive window.
	entry["boost_started_msec"] = -1
	entry["non_boost_since_msec"] = -1
	if GunData.GUN_PATHS.has(weapon_kind):
		entry["weapon_kind"] = weapon_kind

## Respawn / match start / match end: drop pending predictions
## AND any queued smoothed correction — both belong to the old
## position. Seq counter and ack watermark keep climbing.
func _reset_prediction() -> void:
	_predictor.clear_pending()
	_correction.clear()
	_correction_applied_cum = Vector3.ZERO

## Phase B client correction: the server acked our state <seq> at
## authoritative <auth_position> (PlayerSync._rpc_state_ack, sender
## already checked to be the server). Drift at that seq becomes a
## delta queued in the CorrectionSmoother and spread over the
## following frames by _apply_pending_correction (travel since the
## acked packet preserved, velocity untouched, next move_and_slide
## depenetrates); only accumulated error past the snap threshold
## applies instantly. Inside the deadband, stale acks, burst-
## superseded acks and acks for cleared/pruned seqs move nothing.
## The host never corrects (it is the authority). Returns the
## Predictor verdict plus {snapped_m, pending_m}.
func handle_state_ack(seq: int, auth_position: Vector3,
		ack_reason: String = "") -> Dictionary:
	if is_server():
		return {"ok": false, "stale": false, "reason": "host_authority",
			"error_m": 0.0, "delta": Vector3.ZERO,
			"snapped_m": 0.0, "pending_m": _correction.pending_m()}
	# Only clamp/reject verdicts carry correction information;
	# an accepted claim's auth position just echoes the claim
	# (baseline follows claims) and must not cancel a pending
	# smoothed correction. Empty reason = direct/legacy call.
	var bearing := ack_reason != "accepted" and ack_reason != "spawn_reset"
	var verdict := _predictor.correction_for_ack(seq, auth_position,
		CORRECTION_DEADBAND_M, bearing)
	var delta: Vector3 = verdict["delta"]
	var snapped := Vector3.ZERO
	if delta != Vector3.ZERO:
		snapped = _correction.add(delta)
		if snapped != Vector3.ZERO and _movement != null:
			_movement.global_position += snapped
			_correction_applied_cum += snapped
		corrections_applied += 1
		last_correction_error_m = float(verdict["error_m"])
		prediction_corrected.emit(seq, last_correction_error_m)
	verdict["snapped_m"] = snapped.length()
	verdict["pending_m"] = _correction.pending_m()
	return verdict

## One frame of Phase B smoothed correction (called from _process
## on clients; extracted so tests drive it without a match).
## Returns the slice applied this frame.
func _apply_pending_correction(dt: float) -> Vector3:
	var slice := _correction.step(dt)
	if slice != Vector3.ZERO and _movement != null:
		_movement.global_position += slice
		_correction_applied_cum += slice
	return slice

## Local player threw a grenade (Grenade.init finds us via group):
## register it with the server so the explosion can be validated
## against a tracked grenade. <on_registered> is called with the
## server grenade id, or 0 when registration was refused/unavailable
## (offline, not connected) — an id-0 grenade still explodes locally
## for bots/offline, it just cannot damage remote players.
func report_grenade_throw(origin: Vector3, velocity: Vector3,
		on_registered: Callable, kind: int = Grenade.Kind.FRAG,
		fuse_secs: float = -1.0) -> void:
	if not is_in_match():
		if on_registered.is_valid():
			on_registered.call(0)
		return
	if is_server():
		var grenade_id := register_grenade_throw(local_peer_id(), origin,
			velocity, -1, kind, fuse_secs)
		if on_registered.is_valid():
			on_registered.call(grenade_id)
		return
	if _local_sync != null and _peer != null \
			and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_pending_grenade_callbacks.append(on_registered)
		_local_sync.rpc_id(1, "_rpc_grenade_throw_to_server", origin, velocity,
			kind, fuse_secs)
	elif on_registered.is_valid():
		on_registered.call(0)

## Local equipment detonated (non-frag): ask the server to
## validate + broadcast the effect. Host validates directly.
func report_equipment_detonation(grenade_id: int, kind: int, pos: Vector3) -> void:
	if not is_in_match() or grenade_id <= 0:
		return
	if is_server():
		_handle_equipment_detonation(local_peer_id(), grenade_id, kind, pos)
	elif _local_sync != null and _peer != null \
			and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_local_sync.rpc_id(1, "_rpc_equipment_detonation_to_server",
			grenade_id, kind, pos)

## Server-only: validate an equipment detonation against the
## tracked throw (thrower, kind, fuse window incl. cook, travel
## bounds, once only), then broadcast: smoke cloud to everyone
## but the thrower; flash/stun duration per peer computed HERE
## from validated position/yaw + occlusion. Returns accepted.
func _handle_equipment_detonation(thrower_peer_id: int, grenade_id: int,
		kind: int, pos: Vector3, now_msec: int = -1) -> bool:
	var now: int = now_msec if now_msec >= 0 else Time.get_ticks_msec()
	if grenade_id <= 0 or not _grenades.has(grenade_id):
		return false
	var grenade: Dictionary = _grenades[grenade_id]
	if int(grenade["thrower"]) != thrower_peer_id:
		return false
	if int(grenade.get("kind", Grenade.Kind.FRAG)) != kind \
			or kind == Grenade.Kind.FRAG or bool(grenade.get("detonated", false)):
		return false
	if not pos.is_finite():
		return false
	var fuse_msec := int(round(float(grenade.get("fuse_secs",
		GameConfig.GRENADE_FUSE_SECS)) * 1000.0))
	var explode_msec := int(grenade["thrown_msec"]) + fuse_msec
	if now < explode_msec - GRENADE_EARLY_TOLERANCE_MSEC \
			or now > explode_msec + GRENADE_LATE_TOLERANCE_MSEC:
		return false
	var origin: Vector3 = grenade["origin"]
	var velocity: Vector3 = grenade["velocity"]
	var fuse_secs := float(grenade.get("fuse_secs", GameConfig.GRENADE_FUSE_SECS))
	var horiz_travel := Vector2(pos.x - origin.x, pos.z - origin.z).length()
	var max_horiz := Vector2(velocity.x, velocity.z).length() * fuse_secs \
		+ GRENADE_BLAST_SLACK_M
	var apex := origin.y + GRENADE_BLAST_SLACK_M
	if velocity.y > 0.0:
		apex += velocity.y * velocity.y / (2.0 * GameConfig.GRAVITY)
	if horiz_travel > max_horiz or pos.y > apex or pos.y < origin.y - 30.0:
		return false
	grenade["detonated"] = true
	if kind == Grenade.Kind.SMOKE:
		for peer_id in _players.keys():
			if peer_id == thrower_peer_id:
				continue
			if peer_id == local_peer_id():
				smoke_cloud.emit(pos)
			elif _peer_connected(peer_id):
				var node: Node = _players_root.get_node_or_null(str(peer_id))
				if node != null:
					(node as PlayerSync).rpc_id(peer_id, "_rpc_smoke_cloud", pos)
		return true
	# Flash / stun: per-peer duration from validated state.
	for peer_id in _players.keys():
		var entry: Dictionary = _players[peer_id]
		if float(entry["health"]) <= 0.0:
			continue
		var peer_pos := _server_position_of(peer_id)
		var eye := peer_pos + Vector3.UP * 1.6
		var dist := eye.distance_to(pos)
		var occluded := _blast_occluded(pos, eye, peer_id)
		var duration := 0.0
		if kind == Grenade.Kind.FLASH:
			var yaw := float(entry.get("yaw", 0.0))
			if peer_id == local_peer_id() and _movement != null \
					and _movement.view_rig != null:
				yaw = _movement.view_rig.rotation.y
			var facing := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var to_blast := pos - eye
			var dot := facing.dot(to_blast.normalized()) \
				if to_blast.length() > 0.01 else 1.0
			duration = Grenade.flash_duration_for(dist, dot, occluded)
		else:
			duration = Grenade.stun_duration_for(dist, occluded)
		if duration <= 0.15:
			continue
		if peer_id == local_peer_id():
			equipment_effect.emit(kind, pos, duration)
		elif _peer_connected(peer_id):
			var node: Node = _players_root.get_node_or_null(str(peer_id))
			if node != null:
				(node as PlayerSync).rpc_id(peer_id,
					"_rpc_equipment_effect", kind, pos, duration)
	return true

func _peer_connected(peer_id: int) -> bool:
	return _peer != null \
		and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED \
		and multiplayer.get_peers().has(peer_id)

## World occlusion between a blast and a peer's eye (server ray;
## no world in unit tests = unoccluded).
func _blast_occluded(from_pos: Vector3, eye: Vector3, _peer_id: int) -> bool:
	if not is_inside_tree():
		return false
	var space := get_tree().root.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from_pos, eye)
	query.collision_mask = 1
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	return not hit.is_empty() \
		and from_pos.distance_to(hit["position"]) < from_pos.distance_to(eye) - 0.3

## Client: the server acked (or refused) our grenade registration.
func _on_grenade_registered(grenade_id: int) -> void:
	if _pending_grenade_callbacks.is_empty():
		return
	var callback: Callable = _pending_grenade_callbacks.pop_front()
	if callback.is_valid():
		callback.call(grenade_id)

## Server-only: register a grenade throw. <thrower_peer_id> MUST come
## from the RPC sender (or the host's own id). Returns the grenade id,
## or 0 when refused: unknown/dead thrower, no grenade left this life,
## origin not near the thrower's validated position, or a throw speed
## the combat code cannot produce.
func register_grenade_throw(thrower_peer_id: int, origin: Vector3,
		velocity: Vector3, now_msec: int = -1,
		kind: int = Grenade.Kind.FRAG, fuse_secs: float = -1.0) -> int:
	var now: int = now_msec if now_msec >= 0 else Time.get_ticks_msec()
	_prune_grenades(now)
	if not _players.has(thrower_peer_id):
		return 0
	if not Grenade.is_valid_kind(kind):
		return 0
	# Cooked fuse must be plausible for the kind (Phase 6).
	var fuse := Grenade.fuse_for_kind(kind) if fuse_secs < 0.0 else fuse_secs
	if fuse < 0.05 or fuse > Grenade.fuse_for_kind(kind) + 0.1:
		return 0
	var entry: Dictionary = _players[thrower_peer_id]
	if float(entry["health"]) <= 0.0:
		return 0
	# Equipment inventory (Phase 6): first throw of a life fixes
	# the kind and grants its spawn count; later throws must
	# match the kind and have count left. grenade_available stays
	# synced for legacy readers.
	var equipped := int(entry.get("equipment_kind", -1))
	if equipped < 0:
		equipped = kind
		entry["equipment_kind"] = kind
		entry["equipment_count"] = Grenade.SPAWN_COUNTS[kind]
	elif equipped != kind:
		return 0
	if int(entry.get("equipment_count", 0)) <= 0:
		return 0
	if not origin.is_finite() or not velocity.is_finite():
		return 0
	if velocity.length() > GRENADE_MAX_THROW_SPEED_MPS:
		return 0
	var thrower_pos := _server_position_of(thrower_peer_id)
	if origin.distance_to(thrower_pos + Vector3(0.0, 1.4, 0.0)) \
			> GRENADE_ORIGIN_TOLERANCE_M:
		return 0
	var grenade_id := _next_grenade_id
	_next_grenade_id += 1
	_grenades[grenade_id] = {
		"thrower": thrower_peer_id, "origin": origin,
		"velocity": velocity, "thrown_msec": now,
		"hit_targets": {}, "self_damage_reported": false,
		"kind": kind, "fuse_secs": fuse, "detonated": false,
	}
	entry["equipment_count"] = int(entry["equipment_count"]) - 1
	entry["grenade_available"] = int(entry["equipment_count"]) > 0
	# Visual replica relay: every OTHER phone spawns the flying
	# body from these params (origin/velocity/kind/fuse). The
	# thrower already has the real grenade; damage/effects stay
	# on the tracked-grenade claim path, replicas never damage.
	_broadcast_grenade_replica(grenade_id, thrower_peer_id, kind,
		origin, velocity, fuse)
	return grenade_id

## Server: relay a tracked throw's visual replica to all peers
## but the thrower (host applies locally when a client threw).
func _broadcast_grenade_replica(grenade_id: int,
		thrower_peer_id: int, kind: int, origin: Vector3,
		velocity: Vector3, fuse_secs: float) -> void:
	if thrower_peer_id != local_peer_id():
		_spawn_grenade_replica(grenade_id, thrower_peer_id, kind,
			origin, velocity, fuse_secs)
	var node: Node = _players_root.get_node_or_null(str(thrower_peer_id)) \
		if _players_root != null else null
	if node != null:
		# Broadcast includes the thrower; their handler ignores
		# their own replica (they hold the real body).
		(node as PlayerSync).rpc("_rpc_grenade_replica", grenade_id,
			thrower_peer_id, kind, origin, velocity, fuse_secs)

## Spawn the visual-only replica of another peer's throw on this
## phone. Idempotent per grenade id; own throws never replicate.
func _spawn_grenade_replica(grenade_id: int, thrower_peer_id: int,
		kind: int, origin: Vector3, velocity: Vector3,
		fuse_secs: float) -> Grenade:
	if thrower_peer_id == local_peer_id() \
			or not Grenade.is_valid_kind(kind) \
			or not origin.is_finite() or not velocity.is_finite():
		return null
	if _grenade_replicas.has(grenade_id) \
			and is_instance_valid(_grenade_replicas[grenade_id]):
		return _grenade_replicas[grenade_id]
	var replica: Grenade = _grenade_script.new()
	replica.name = "GrenadeReplica%d" % grenade_id
	add_child(replica)
	replica.global_position = origin
	replica.init_replica(velocity.limit_length(
		GRENADE_MAX_THROW_SPEED_MPS), kind, fuse_secs,
		grenade_id, thrower_peer_id)
	_grenade_replicas[grenade_id] = replica
	replica.tree_exited.connect(func() -> void:
		_grenade_replicas.erase(grenade_id))
	grenade_replica_spawned.emit(grenade_id, thrower_peer_id, kind)
	return replica

## Live replica count (diagnostics/tests).
func grenade_replica_count() -> int:
	var count := 0
	for grenade_id in _grenade_replicas.keys():
		if is_instance_valid(_grenade_replicas[grenade_id]):
			count += 1
	return count

## --- Weapon drops (Patrick 2026-12-21) ---
## Local death: register the drop. Host assigns the id and
## broadcasts; client asks the server (returns -1: the relay
## spawns our replica too, one spawn path for everyone).
func report_weapon_drop(kind: int, mag: int, reserve: int,
		pos: Vector3) -> int:
	if not is_in_match() or not GunData.GUN_PATHS.has(kind) \
			or not pos.is_finite():
		return 0
	if is_server():
		_server_register_drop(local_peer_id(), kind, mag, reserve, pos)
		return -1 # broadcast already spawned the host replica
	if _local_sync != null:
		_local_sync.rpc_id(1, "_rpc_weapon_drop_to_server", kind, mag,
			reserve, pos)
	return -1

func _server_register_drop(owner_peer: int, kind: int, mag: int,
		reserve: int, pos: Vector3) -> int:
	if not GunData.GUN_PATHS.has(kind) or not pos.is_finite():
		return 0
	var gun := GunData.load_for_kind(kind)
	mag = clampi(mag, 0, gun.mag_size + 1)
	reserve = clampi(reserve, -1, maxi(gun.reserve_cap, 0) * 3)
	var id := _next_drop_id
	_next_drop_id += 1
	_weapon_drops[id] = {"kind": kind, "mag": mag,
		"reserve": reserve, "pos": pos, "owner": owner_peer}
	_broadcast_weapon_drop(id, kind, mag, reserve, pos)
	return id

func _broadcast_weapon_drop(id: int, kind: int, mag: int,
		reserve: int, pos: Vector3) -> void:
	# Host phone: spawn unless the host's own combat already did
	# (its drop_id matches, tracked in _weapon_drop_nodes by the
	# combat-spawned node registering itself via _ready group scan
	# is overkill — host death returns the id before spawning).
	if not _weapon_drop_nodes.has(id):
		_spawn_weapon_drop(id, kind, mag, reserve, pos)
	var node: Node = _players_root.get_node_or_null(str(local_peer_id())) \
		if _players_root != null else null
	if node != null:
		(node as PlayerSync).rpc("_rpc_weapon_drop", id, kind, mag,
			reserve, pos)

func _spawn_weapon_drop(id: int, kind: int, mag: int,
		reserve: int, pos: Vector3) -> WeaponPickup:
	if _weapon_drop_nodes.has(id) \
			and is_instance_valid(_weapon_drop_nodes[id]):
		return _weapon_drop_nodes[id]
	var pickup := WeaponPickup.new()
	pickup.name = "WeaponDrop%d" % id
	pickup.setup(kind, mag, reserve, id)
	add_child(pickup)
	pickup.global_position = pos
	_weapon_drop_nodes[id] = pickup
	pickup.tree_exited.connect(func() -> void:
		_weapon_drop_nodes.erase(id))
	return pickup

## Local pickup claim: tell the server what the drop became
## (the gun we swapped out). Server validates range + relays.
func report_weapon_pickup(id: int, taken_kind: int, taken_mag: int,
		taken_reserve: int, left_kind: int, left_mag: int,
		left_reserve: int, pos: Vector3) -> void:
	if not is_in_match():
		return
	if is_server():
		_server_weapon_pickup(local_peer_id(), id, left_kind,
			left_mag, left_reserve, pos)
	elif _local_sync != null:
		_local_sync.rpc_id(1, "_rpc_weapon_pickup_to_server", id,
			left_kind, left_mag, left_reserve, pos)

func _server_weapon_pickup(peer_id: int, id: int, left_kind: int,
		left_mag: int, left_reserve: int, pos: Vector3) -> bool:
	if not _weapon_drops.has(id) or not GunData.GUN_PATHS.has(left_kind):
		return false
	var drop: Dictionary = _weapon_drops[id]
	# Range check against the claimant's validated position.
	var claimant := _server_position_of(peer_id)
	if claimant != Vector3.ZERO \
			and claimant.distance_to(drop["pos"]) > 4.0:
		return false
	var gun := GunData.load_for_kind(left_kind)
	left_mag = clampi(left_mag, 0, gun.mag_size + 1)
	left_reserve = clampi(left_reserve, -1, maxi(gun.reserve_cap, 0) * 3)
	drop["kind"] = left_kind
	drop["mag"] = left_mag
	drop["reserve"] = left_reserve
	# Relay to everyone except the claimant (already swapped).
	var node: Node = _players_root.get_node_or_null(str(local_peer_id())) \
		if _players_root != null else null
	if node != null:
		(node as PlayerSync).rpc("_rpc_weapon_drop_swap", id,
			left_kind, left_mag, left_reserve, peer_id)
	if peer_id != local_peer_id() and _weapon_drop_nodes.has(id):
		(_weapon_drop_nodes[id] as WeaponPickup).apply_remote_swap(
			left_kind, left_mag, left_reserve)
	return true

func _apply_weapon_drop_swap(id: int, kind: int, mag: int,
		reserve: int, claimant_peer: int) -> void:
	if claimant_peer == local_peer_id():
		return
	if _weapon_drop_nodes.has(id) \
			and is_instance_valid(_weapon_drop_nodes[id]):
		(_weapon_drop_nodes[id] as WeaponPickup).apply_remote_swap(
			kind, mag, reserve)

func weapon_drop_count() -> int:
	return _weapon_drops.size()

func _prune_grenades(now: int) -> void:
	for grenade_id in _grenades.keys():
		var g: Dictionary = _grenades[grenade_id]
		var fuse_msec := int(round(float(g.get("fuse_secs",
			GameConfig.GRENADE_FUSE_SECS)) * 1000.0))
		var thrown := int(g["thrown_msec"])
		if now > thrown + fuse_msec + GRENADE_LATE_TOLERANCE_MSEC + 5000:
			_grenades.erase(grenade_id)

## Server-side: record a peer's equipped gun from its swap packet.
func _update_registry_weapon(peer_id: int, weapon_kind: int) -> void:
	if _players.has(peer_id) and GunData.GUN_PATHS.has(weapon_kind):
		(_players[peer_id] as Dictionary)["weapon_kind"] = weapon_kind

func _update_registry_kills(peer_id: int, new_kills: int) -> void:
	if _players.has(peer_id):
		(_players[peer_id] as Dictionary)["kills"] = new_kills

## Server-only: validate one damage CLAIM and, if it passes, apply
## the server-recomputed damage. This is the ONLY entry point a
## client's claim may take (_rpc_damage_request / report_hit);
## _apply_damage_authoritative below is trusted server-internal
## application and is not an RPC. Returns true if the hit killed.
func _handle_damage_request(target_peer_id: int, claimed_damage: float,
		claimed_headshot: bool, shooter_peer_id: int,
		claim: Dictionary, now_msec: int = -1) -> bool:
	var verdict := validate_damage_request(target_peer_id, claimed_damage,
		claimed_headshot, shooter_peer_id, claim, now_msec)
	if not bool(verdict.get("ok", false)):
		# Phase 9 telemetry: rejected claims are the anti-cheat /
		# lag-comp signal, throttled so a spammer cannot flood the log.
		var now := now_msec if now_msec >= 0 else Time.get_ticks_msec()
		if now - _last_reject_log_msec >= 2000:
			_last_reject_log_msec = now
			TelemetryLog.log_event("NET",
				"damage claim rejected shooter=%d target=%d kind=%s reason=%s" \
				% [shooter_peer_id, target_peer_id,
					String(claim.get("kind", "?")),
					String(verdict.get("reason", "?"))])
		return false
	_damage_rate_consume(String(verdict["rate_key"]),
		int(verdict["interval_msec"]),
		now_msec if now_msec >= 0 else Time.get_ticks_msec())
	# A tracked grenade damages each target at most once: consume
	# this target on the grenade record now the claim is accepted.
	var grenade_id := int(verdict.get("grenade_id", 0))
	if grenade_id > 0 and _grenades.has(grenade_id):
		((_grenades[grenade_id] as Dictionary)["hit_targets"] \
			as Dictionary)[target_peer_id] = true
	# Death-event params from the validated claim: attacker/blast
	# position + weapon, so every peer's corpse impulse and the
	# victim's killcam name the same killer the server credited.
	var claim_kind := String(claim.get("kind", ""))
	var from_pos := _server_position_of(shooter_peer_id)
	var weapon_kind := int((_players.get(shooter_peer_id, {}) as Dictionary).get(
		"weapon_kind", WeaponDefs.WeaponKind.AK))
	if claim_kind == "gun" and claim.get("origin") is Vector3:
		from_pos = claim["origin"]
	elif claim_kind == "melee":
		weapon_kind = WeaponDefs.WeaponKind.KNIFE
	elif claim_kind == "other":
		weapon_kind = WeaponDefs.WeaponKind.GRENADE
		if claim.get("blast_position") is Vector3:
			from_pos = claim["blast_position"]
	return _apply_damage_authoritative(target_peer_id,
		float(verdict["damage"]), bool(verdict["headshot"]), shooter_peer_id,
		from_pos, weapon_kind)

## Pure validation (no state mutated; rate limit is checked, not
## consumed — _handle_damage_request consumes on accept, so a
## rejected forgery never eats the shooter's next legit shot).
## <shooter_peer_id> MUST come from the RPC sender (or the host's own
## id for its local shots), never from a client-supplied argument.
## Returns {ok, damage, headshot, zone, reason, rate_key,
## interval_msec}; damage/headshot are the SERVER's numbers.
func validate_damage_request(target_peer_id: int, claimed_damage: float,
		_claimed_headshot: bool, shooter_peer_id: int,
		claim: Dictionary, now_msec: int = -1) -> Dictionary:
	var now: int = now_msec if now_msec >= 0 else Time.get_ticks_msec()
	var reject := func(reason: String) -> Dictionary:
		return {"ok": false, "damage": 0.0, "headshot": false,
			"zone": "torso", "reason": reason, "rate_key": "",
			"interval_msec": 0}
	if is_nan(claimed_damage) or is_inf(claimed_damage) or claimed_damage < 0.0:
		return reject.call("bad_claimed_damage")
	if not _players.has(shooter_peer_id):
		return reject.call("unknown_shooter")
	if not _players.has(target_peer_id):
		return reject.call("unknown_target")
	var target_entry: Dictionary = _players[target_peer_id]
	var shooter_entry: Dictionary = _players[shooter_peer_id]
	if float(target_entry["health"]) <= 0.0 and not bool(target_entry.get("downed", false)):
		return reject.call("target_dead") # downed targets can be finished
	var controller_id := "local" if target_peer_id == local_peer_id() \
		else str(target_peer_id)
	if match_controller != null \
			and match_controller.is_spawn_protected(controller_id):
		return reject.call("spawn_protected")
	# Hardpoint friendly fire off, host-authoritative: the host
	# controller knows both teams (host = "local", clients = peer id).
	if match_controller != null and match_controller.is_hardpoint() \
			and shooter_peer_id != target_peer_id:
		var shooter_cid := "local" if shooter_peer_id == local_peer_id() \
			else str(shooter_peer_id)
		var shooter_team := match_controller.get_team(shooter_cid)
		if shooter_team != 0 and shooter_team == match_controller.get_team(controller_id):
			return reject.call("friendly_fire")
	var kind := String(claim.get("kind", ""))
	var shooter_pos := _server_position_of(shooter_peer_id)
	var target_pos := _server_position_of(target_peer_id)
	match kind:
		"gun":
			if shooter_peer_id == target_peer_id:
				return reject.call("self_shot")
			if float(shooter_entry["health"]) <= 0.0:
				return reject.call("shooter_dead")
			var gun := _equipped_gun_for(shooter_peer_id)
			if gun == null:
				return reject.call("no_equipped_gun")
			var origin_v: Variant = claim.get("origin", null)
			var hit_v: Variant = claim.get("hit_position", null)
			if not (origin_v is Vector3) or not (hit_v is Vector3):
				return reject.call("missing_geometry")
			var origin: Vector3 = origin_v
			var hit_pos: Vector3 = hit_v
			if not origin.is_finite() or not hit_pos.is_finite():
				return reject.call("bad_geometry")
			# Phase 9 lag compensation: bound the rewind by the
			# shooter's ping (server-measured when available, claim
			# can only lower it), hard-capped at 200 ms, with
			# timestamp/age sanity. No ping claim = no rewind.
			var ping_v: Variant = claim.get("ping_msec", -1.0)
			var age_v: Variant = claim.get("shot_age_msec", -1.0)
			var shot_v: Variant = claim.get("shot_msec", -1)
			if not (ping_v is int or ping_v is float) \
					or not (age_v is int or age_v is float) \
					or not (shot_v is int or shot_v is float):
				return reject.call("bad_ping_claim")
			var plan := LagCompensation.plan_rewind(now,
				float(ping_v), measured_ping_msec(shooter_peer_id),
				float(age_v), int(shot_v))
			if not bool(plan.get("ok", false)):
				return reject.call(String(plan.get("reason",
					"rewind_rejected")))
			var rewind_msec := int(plan.get("rewind_msec", 0))
			var sample: Dictionary = {}
			var eff_shooter_pos := shooter_pos
			var eff_target_pos := target_pos
			if rewind_msec > 0:
				sample = _lag.sample_at(target_peer_id,
					int(plan["target_msec"]))
				if sample.is_empty():
					# History does not cover that moment (just
					# spawned/respawned, or older than the ring):
					# never reach across the barrier — validate
					# live instead, which is strictly harder.
					rewind_msec = 0
				else:
					eff_target_pos = sample["position"]
					var shooter_sample := _lag.sample_at(
						shooter_peer_id, int(plan["target_msec"]))
					if not shooter_sample.is_empty():
						eff_shooter_pos = shooter_sample["position"]
			var eye: Vector3 = eff_shooter_pos \
				+ Vector3(0.0, DAMAGE_EYE_HEIGHT_M, 0.0)
			if origin.distance_to(eye) > DAMAGE_ORIGIN_TOLERANCE_M:
				return reject.call("origin_too_far_from_shooter")
			var hit_xz := Vector2(hit_pos.x - eff_target_pos.x,
				hit_pos.z - eff_target_pos.z)
			# Stance-aware height cap (audit G3): the gate used to
			# accept a hit point up to +2.3 m for ANY stance, so a
			# prone target (head ~0.45 m) could be "hit" at standing
			# head height over low cover. Cap by the rewound
			# sample's stance (live claims: the registry state;
			# downed reads prone), axis top + slack.
			var gate_stance := PlayerSnapshot.Stance.STAND
			var gate_state := -1
			if rewind_msec > 0:
				gate_stance = int(sample.get("stance", gate_stance))
				gate_state = int(sample.get("movement_state", -1))
			else:
				gate_state = int(target_entry.get(
					"movement_state", -1))
				gate_stance = PlayerSync.stance_for_state(gate_state)
				if bool(target_entry.get("downed", false)):
					gate_stance = PlayerSnapshot.Stance.PRONE
			var hit_cap_y: float = eff_target_pos.y \
				+ ShotPipeline.stance_hit_cap_y(gate_stance, gate_state)
			if hit_xz.length() > DAMAGE_HIT_TOLERANCE_M \
					or hit_pos.y < eff_target_pos.y - 0.5 \
					or hit_pos.y > hit_cap_y:
				return reject.call("hit_point_not_on_target")
			var dist: float = origin.distance_to(hit_pos)
			if dist > GameConfig.SHOT_RANGE + DAMAGE_RANGE_TOLERANCE_M:
				return reject.call("out_of_range")
			# Re-raycast on the server: LOS, wall, body-block and the
			# hit zone (headshot only if the SERVER ray finds head).
			# Rewound claims ray against the recorded hitbox capsules
			# (target's current body excluded — it is elsewhere now);
			# live claims ray against today's hitboxes as before.
			var space: PhysicsDirectSpaceState3D = null
			if is_inside_tree() and _players_root != null:
				space = _players_root.get_world_3d().direct_space_state
			var ray: Dictionary
			if rewind_msec > 0:
				var exclude := _shooter_exclude_rids(shooter_peer_id)
				exclude.append_array(
					_shooter_exclude_rids(target_peer_id))
				ray = ShotPipeline.validate_rewound_ray(space, origin,
					hit_pos, sample, exclude, gun)
			else:
				ray = ShotPipeline.validate_server_ray(space, origin,
					hit_pos, _server_body_of(target_peer_id),
					target_pos,
					_shooter_exclude_rids(shooter_peer_id), gun)
			if not bool(ray.get("ok", false)):
				return reject.call(String(ray.get("reason", "ray_rejected")))
			var zone := String(ray.get("zone", "torso"))
			# Shotgun pellets: client claims how many pellets hit;
			# server caps at the gun's pellet count and by range
			# (the cone cannot put every pellet on one body far out).
			var pellets_claimed := int(claim.get("pellets_hit", 1))
			var pellets_max := maxi(gun.pellet_count, 1)
			if dist > 12.0:
				pellets_max = maxi(1, int(ceil(pellets_max \
					* clampf(12.0 / dist, 0.25, 1.0))))
			var pellets_hit := clampi(pellets_claimed, 1, pellets_max)
			var damage: float = gun.damage_for(dist, zone, false) \
				* pellets_hit
			if bool(ray.get("penetrated", false)):
				damage *= gun.penetration_damage_mult
			var interval_msec := int(round(gun.interval_secs() * 1000.0))
			var rate_key := "%d:gun" % shooter_peer_id
			if not _damage_rate_ok(rate_key, interval_msec, now):
				return reject.call("rate_limited")
			return {"ok": true, "damage": damage, "headshot": zone == "head",
				"zone": zone, "reason": String(ray.get("reason", "")),
				"rate_key": rate_key, "interval_msec": interval_msec,
				"rewind_msec": rewind_msec}
		"melee":
			if shooter_peer_id == target_peer_id:
				return reject.call("self_melee")
			if float(shooter_entry["health"]) <= 0.0:
				return reject.call("shooter_dead")
			if shooter_pos.distance_to(target_pos) \
					> GameConfig.KNIFE_REACH + 1.7: # lunge travel + lag slack (Phase 6)
				return reject.call("melee_out_of_reach")
			if _world_occluded(shooter_pos + Vector3(0.0, DAMAGE_EYE_HEIGHT_M, 0.0),
					target_pos + Vector3(0.0, 1.0, 0.0), shooter_peer_id):
				return reject.call("occluded")
			var stab := bool(claim.get("melee_stab", false))
			var damage: float = GameConfig.KNIFE_STAB_DAMAGE if stab \
				else GameConfig.KNIFE_SLASH_DAMAGE
			# Backstab x2 only if SERVER geometry puts the attacker
			# behind the target's server-tracked facing.
			var yaw := float(target_entry.get("yaw", 0.0))
			if target_peer_id == local_peer_id() and _movement != null \
					and _movement.view_rig != null:
				yaw = _movement.view_rig.rotation.y
			var facing := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var to_attacker: Vector3 = shooter_pos - target_pos
			to_attacker.y = 0.0
			if to_attacker.length() > 0.01 \
					and to_attacker.normalized().dot(facing) < -0.3:
				damage *= 2.0
			var interval_msec := int(round((GameConfig.KNIFE_STAB_SECS if stab
				else GameConfig.KNIFE_SLASH_SECS) * 1000.0))
			var rate_key := "%d:melee" % shooter_peer_id
			if not _damage_rate_ok(rate_key, interval_msec, now):
				return reject.call("rate_limited")
			return {"ok": true, "damage": damage, "headshot": false,
				"zone": "torso", "reason": "melee_validated",
				"rate_key": rate_key, "interval_msec": interval_msec}
		"other":
			# Explosive (grenade) claims: the blast must belong to a
			# grenade the SERVER tracked from its throw (registered
			# origin/velocity/time, thrower = this shooter). A bare
			# client blast claim, an unknown/replayed grenade id, a
			# claim outside the fuse window, or a blast further than
			# that grenade could physically have travelled is
			# rejected. Damage is recomputed from the blast distance
			# to the target's VALIDATED position. Own-grenade
			# self-damage stays legal; kill credit for self is
			# suppressed in _apply_damage_authoritative. One hit per
			# target per grenade replaces the old flat rate limit,
			# so one blast can still hurt several players.
			var grenade_id := int(claim.get("grenade_id", 0))
			if grenade_id <= 0 or not _grenades.has(grenade_id):
				return reject.call("untracked_grenade")
			var grenade: Dictionary = _grenades[grenade_id]
			if int(grenade["thrower"]) != shooter_peer_id:
				return reject.call("grenade_not_yours")
			if (grenade["hit_targets"] as Dictionary).has(target_peer_id):
				return reject.call("grenade_target_already_hit")
			var fuse_secs := float(grenade.get("fuse_secs",
				GameConfig.GRENADE_FUSE_SECS))
			var fuse_msec := int(round(fuse_secs * 1000.0))
			var explode_msec := int(grenade["thrown_msec"]) + fuse_msec
			if now < explode_msec - GRENADE_EARLY_TOLERANCE_MSEC:
				return reject.call("grenade_not_exploded_yet")
			if now > explode_msec + GRENADE_LATE_TOLERANCE_MSEC:
				return reject.call("grenade_claim_too_late")
			# Flash/smoke deal no damage - a damage claim naming
			# one is a forgery (Phase 6).
			var g_kind := int(grenade.get("kind", Grenade.Kind.FRAG))
			if g_kind == Grenade.Kind.FLASH or g_kind == Grenade.Kind.SMOKE:
				return reject.call("equipment_no_damage")
			var blast_v: Variant = claim.get("blast_position", null)
			if not (blast_v is Vector3):
				return reject.call("missing_blast_position")
			var blast: Vector3 = blast_v
			if not blast.is_finite():
				return reject.call("bad_geometry")
			# Bounded by the tracked throw: horizontal travel cannot
			# exceed horizontal throw speed x fuse (bounces/friction
			# only shed speed), and the blast cannot sit above the
			# throw's ballistic apex under gravity 29.
			var origin: Vector3 = grenade["origin"]
			var velocity: Vector3 = grenade["velocity"]
			var horiz_travel := Vector2(blast.x - origin.x,
				blast.z - origin.z).length()
			var max_horiz := Vector2(velocity.x, velocity.z).length() \
				* fuse_secs + GRENADE_BLAST_SLACK_M
			if horiz_travel > max_horiz:
				return reject.call("blast_beyond_grenade_travel")
			var apex := origin.y + GRENADE_BLAST_SLACK_M
			if velocity.y > 0.0:
				apex += velocity.y * velocity.y / (2.0 * GameConfig.GRAVITY)
			if blast.y > apex or blast.y < origin.y - 30.0:
				return reject.call("blast_beyond_grenade_travel")
			var blast_dist: float = blast.distance_to(
				target_pos + Vector3(0.0, 0.9, 0.0))
			var blast_radius := Grenade.STUN_RADIUS_M \
				if g_kind == Grenade.Kind.STUN else GameConfig.GRENADE_RADIUS
			if blast_dist > blast_radius + 1.0:
				return reject.call("blast_too_far_from_target")
			var centre_damage := Grenade.STUN_DAMAGE \
				if g_kind == Grenade.Kind.STUN else GameConfig.GRENADE_DAMAGE
			var damage: float = centre_damage * clampf(
				1.0 - blast_dist / blast_radius, 0.0, 1.0)
			if damage <= 0.0:
				return reject.call("blast_no_damage")
			return {"ok": true, "damage": damage, "headshot": false,
				"zone": "torso", "reason": "tracked_grenade",
				"rate_key": "grenade:%d:%d" % [grenade_id, target_peer_id],
				"interval_msec": 0, "grenade_id": grenade_id}
		_:
			return reject.call("unknown_claim_kind")

## Token-bucket rate check: half an interval of jitter grace so
## bunched LAN packets from legit auto fire are not eaten, while
## sustained claims faster than the gun's interval are rejected.
func _damage_rate_ok(rate_key: String, interval_msec: int, now_msec: int) -> bool:
	var next_allowed: int = int(_damage_next_allowed_msec.get(rate_key, 0))
	return now_msec >= next_allowed - interval_msec / 2

func _damage_rate_consume(rate_key: String, interval_msec: int, now_msec: int) -> void:
	var next_allowed: int = int(_damage_next_allowed_msec.get(rate_key, 0))
	_damage_next_allowed_msec[rate_key] = maxi(now_msec, next_allowed) + interval_msec

## The shooter's equipped GunData as the SERVER knows it: the host's
## own tuned gun, or the stock .tres for the kind tracked from a
## remote peer's state/swap packets (attachments a client claims
## can never raise the cap).
func _equipped_gun_for(peer_id: int) -> GunData:
	if peer_id == local_peer_id() and _combat != null:
		return _combat.current_gun()
	var kind: int = WeaponDefs.WeaponKind.AK
	if _players.has(peer_id):
		kind = int((_players[peer_id] as Dictionary).get(
			"weapon_kind", WeaponDefs.WeaponKind.AK))
	if not GunData.GUN_PATHS.has(kind):
		kind = WeaponDefs.WeaponKind.AK
	if not _stock_guns.has(kind):
		_stock_guns[kind] = GunData.load_for_kind(kind)
	return _stock_guns[kind]

## Server's position for a peer, for damage/grenade validation: the
## host's real movement node, or a remote peer's last VALIDATED
## registry position. Never the puppet's interpolation target — that
## is raw client-reported state and must not feed the validator.
func _server_position_of(peer_id: int) -> Vector3:
	if peer_id == local_peer_id() and _movement != null:
		return _movement.global_position
	if _players.has(peer_id):
		return (_players[peer_id] as Dictionary).get("position", Vector3.ZERO)
	return Vector3.ZERO

## Body whose hitboxes belong to this peer (host: the real movement
## body; remote: its PlayerSync puppet).
func _server_body_of(peer_id: int) -> Node:
	if peer_id == local_peer_id() and _movement != null:
		return _movement
	if _players_root == null:
		return null
	return _players_root.get_node_or_null(str(peer_id))

func _shooter_exclude_rids(peer_id: int) -> Array:
	var exclude: Array = []
	if peer_id == local_peer_id() and _combat != null:
		exclude.append_array(_combat.shot_exclude_rids())
	var node: Node = _players_root.get_node_or_null(str(peer_id)) \
		if _players_root != null else null
	if node is CollisionObject3D:
		exclude.append((node as CollisionObject3D).get_rid())
	if node is PlayerSync:
		var sync := node as PlayerSync
		if sync.world_model != null and sync.world_model.hitboxes != null:
			for rid in sync.world_model.hitboxes.rids():
				exclude.append(rid)
	return exclude

func _world_occluded(from: Vector3, to: Vector3, shooter_peer_id: int) -> bool:
	if not is_inside_tree() or _players_root == null:
		return false
	var hit := ShotPipeline._ray_world_only(
		_players_root.get_world_3d().direct_space_state,
		from, to, _shooter_exclude_rids(shooter_peer_id))
	return not hit.is_empty() and from.distance_to(hit["position"]) \
		< from.distance_to(to) - 0.4

func _regen_on() -> bool:
	return health_mode == TryHardsSettings.HEALTH_REGEN \
		or health_mode == TryHardsSettings.HEALTH_BOTH

func _plates_on() -> bool:
	return health_mode == TryHardsSettings.HEALTH_PLATES \
		or health_mode == TryHardsSettings.HEALTH_BOTH

## Spawn health state for an entry (respawn / match start).
func _reset_entry_health(entry: Dictionary) -> void:
	entry["health"] = GameConfig.MAX_HEALTH
	entry["armor"] = PlayerCombat.PLATE_ARMOR if _plates_on() else 0.0
	entry["plates"] = 2 if _plates_on() else 0
	entry["downed"] = false
	entry["bleed_left"] = 0.0
	entry["revive_progress"] = 0.0
	entry["revive_by"] = 0
	entry["last_damage_msec"] = -100000

func _broadcast_health_state(peer_id: int, killed: bool = false, shooter: int = 0) -> void:
	if not _players.has(peer_id):
		return
	var entry: Dictionary = _players[peer_id]
	var hp := float(entry["health"])
	var node: Node = _players_root.get_node_or_null(str(peer_id))
	if node != null:
		(node as PlayerSync).rpc("_rpc_health_state", hp, float(entry.get("armor", 0.0)),
			bool(entry.get("downed", false)), killed, shooter)
		(node as PlayerSync).apply_remote_health(hp, killed, shooter,
			float(entry.get("armor", 0.0)), bool(entry.get("downed", false)))
	else:
		player_health_updated.emit(peer_id, hp)

## Server health tick: regen, bleed-out, revive channels.
func _tick_server_health(delta: float) -> void:
	var now := Time.get_ticks_msec()
	_health_broadcast_t += delta
	var periodic := _health_broadcast_t >= 0.5
	if periodic:
		_health_broadcast_t = 0.0
	for peer_id in _players.keys():
		var entry: Dictionary = _players[peer_id]
		var hp := float(entry["health"])
		if bool(entry.get("downed", false)):
			var reviver: int = int(entry.get("revive_by", 0))
			var channel_live := reviver != 0 and _players.has(reviver) \
				and float((_players[reviver] as Dictionary)["health"]) > 0.0 \
				and not bool((_players[reviver] as Dictionary).get("downed", false)) \
				and now - int(entry.get("revive_heartbeat_msec", -100000)) < 600 \
				and (entry["position"] as Vector3).distance_to(
					(_players[reviver] as Dictionary)["position"]) <= 3.5
			if channel_live:
				entry["revive_progress"] = float(entry.get("revive_progress", 0.0)) \
					+ delta / PlayerCombat.REVIVE_SECS
				if float(entry["revive_progress"]) >= 1.0:
					entry["downed"] = false
					entry["bleed_left"] = 0.0
					entry["revive_progress"] = 0.0
					entry["revive_by"] = 0
					entry["health"] = PlayerCombat.REVIVE_HEALTH
					entry["last_damage_msec"] = now
					_broadcast_health_state(peer_id)
					continue
			else:
				entry["revive_progress"] = 0.0
				entry["revive_by"] = 0
				entry["bleed_left"] = float(entry.get("bleed_left", 0.0)) - delta
				if float(entry["bleed_left"]) <= 0.0:
					entry["downed"] = false
					entry["bleed_left"] = 0.0
					var bleed_killer := int(entry.get("last_attacker", 0))
					_credit_kill(bleed_killer, peer_id)
					_broadcast_death_event(peer_id, bleed_killer,
						_server_position_of(bleed_killer), false, -1)
					_broadcast_health_state(peer_id, true, bleed_killer)
					continue
			if periodic:
				_broadcast_health_state(peer_id)
		elif hp > 0.0 and hp < GameConfig.MAX_HEALTH and _regen_on() \
				and now - int(entry.get("last_damage_msec", -100000)) >= int(PlayerCombat.REGEN_DELAY_SECS * 1000.0):
			entry["health"] = minf(GameConfig.MAX_HEALTH, hp + PlayerCombat.REGEN_RATE * delta)
			if periodic or float(entry["health"]) >= GameConfig.MAX_HEALTH:
				_broadcast_health_state(peer_id)

func _credit_kill(shooter_peer_id: int, victim_peer_id: int) -> void:
	if shooter_peer_id != 0 and shooter_peer_id != victim_peer_id and _players.has(shooter_peer_id):
		var shooter_entry: Dictionary = _players[shooter_peer_id]
		shooter_entry["kills"] = int(shooter_entry["kills"]) + 1
		_broadcast_score(shooter_peer_id, int(shooter_entry["kills"]))
		pvp_kill.emit(shooter_peer_id, victim_peer_id)

## Client USE heartbeat near a downed teammate (server validates).
func _handle_revive_hold(reviver_peer_id: int, target_peer_id: int) -> bool:
	if not _players.has(reviver_peer_id) or not _players.has(target_peer_id):
		return false
	var reviver: Dictionary = _players[reviver_peer_id]
	var target: Dictionary = _players[target_peer_id]
	if float(reviver["health"]) <= 0.0 or bool(reviver.get("downed", false)):
		return false
	if not bool(target.get("downed", false)):
		return false
	if int(reviver.get("team", 1)) != int(target.get("team", 1)):
		return false
	if (reviver["position"] as Vector3).distance_to(target["position"]) > 3.5:
		return false
	target["revive_by"] = reviver_peer_id
	target["revive_heartbeat_msec"] = Time.get_ticks_msec()
	return true

## Local player revive heartbeat (host direct / client RPC).
func request_revive_hold(target_peer_id: int) -> void:
	if not is_in_match() or _local_sync == null:
		return
	if is_server():
		_handle_revive_hold(local_peer_id(), target_peer_id)
	elif _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_local_sync.rpc_id(1, "_rpc_revive_hold", target_peer_id)

## Plate channel finished claim (bounded trust, rate-limited).
func _handle_plate_used(peer_id: int) -> bool:
	if not _plates_on() or not _players.has(peer_id):
		return false
	var entry: Dictionary = _players[peer_id]
	var now := Time.get_ticks_msec()
	if float(entry["health"]) <= 0.0 or bool(entry.get("downed", false)):
		return false
	if float(entry.get("armor", 0.0)) >= PlayerCombat.MAX_ARMOR:
		return false
	if int(entry.get("plates", 0)) <= 0:
		return false
	if now - int(entry.get("last_plate_msec", -100000)) < int(PlayerCombat.PLATE_USE_SECS * 1000.0):
		return false
	entry["last_plate_msec"] = now
	entry["plates"] = int(entry["plates"]) - 1
	entry["armor"] = minf(PlayerCombat.MAX_ARMOR,
		float(entry.get("armor", 0.0)) + PlayerCombat.PLATE_ARMOR)
	_broadcast_health_state(peer_id)
	return true

## Server-only TRUSTED application of already-validated damage to a
## registry entry, broadcast the result. Not an RPC: client claims
## reach this only through _handle_damage_request's validation.
## Returns true if the hit killed the target. Spawn-protected targets
## take no damage at all (the server enforces what the victim's local
## combat also enforces — without this the server could kill a player
## during their 3 s protection and the feed would credit WORLD).
func _apply_damage_authoritative(target_peer_id: int, damage: float, headshot: bool, shooter_peer_id: int, from_pos: Vector3 = Vector3.ZERO, weapon_kind: int = -1) -> bool:
	if not _players.has(target_peer_id):
		return false
	# The controller rosters the host as "local", never as "1" — map
	# the target peer id to the controller id, or the host would never
	# be spawn-protected server-side (a remote could kill the host
	# during its 3 s post-respawn window).
	var controller_id := "local" if target_peer_id == local_peer_id() else str(target_peer_id)
	if match_controller != null and match_controller.is_spawn_protected(controller_id):
		return false
	var entry: Dictionary = _players[target_peer_id]
	entry["last_damage_msec"] = Time.get_ticks_msec()
	if shooter_peer_id != 0:
		entry["last_attacker"] = shooter_peer_id
	var killed := false
	if bool(entry.get("downed", false)):
		# Finishing damage burns the bleed timer.
		entry["bleed_left"] = float(entry.get("bleed_left", 0.0)) - damage * 0.15
		if float(entry["bleed_left"]) <= 0.0:
			entry["downed"] = false
			entry["bleed_left"] = 0.0
			killed = true
	else:
		var remaining := damage
		var armor_now := float(entry.get("armor", 0.0))
		if armor_now > 0.0 and remaining > 0.0:
			var absorbed := minf(armor_now, remaining)
			entry["armor"] = armor_now - absorbed
			remaining -= absorbed
		var hp: float = maxf(float(entry["health"]) - remaining, 0.0)
		entry["health"] = hp
		if hp <= 0.0:
			# Downed instead of dead when a teammate can revive
			# (2+ players) and the hit is not massive overkill.
			# Hardpoint (CODM MP): no downed/revive, death is death.
			var hardpoint := match_controller != null and match_controller.is_hardpoint()
			if not hardpoint and _players.size() >= 3 and damage < PlayerCombat.DOWNED_OVERKILL: # 1v1 FFA: no reviver exists, instant kill
				entry["downed"] = true
				entry["bleed_left"] = PlayerCombat.BLEED_SECS
				entry["revive_progress"] = 0.0
				entry["revive_by"] = 0
			else:
				killed = true
	if killed:
		# Phase 9: death breaks history; respawn starts a new epoch.
		_lag.break_history(target_peer_id, Time.get_ticks_msec(),
			"death")
		TelemetryLog.log_event("NET", "kill shooter=%d victim=%d" \
			% [shooter_peer_id, target_peer_id])
		_credit_kill(shooter_peer_id, target_peer_id)
		# Death event BEFORE the health mirror: params only
		# (killer/from/headshot/weapon/impulse), so the victim's
		# ragdoll + killcam and every remote corpse agree.
		_broadcast_death_event(target_peer_id, shooter_peer_id,
			from_pos if from_pos != Vector3.ZERO \
				else _server_position_of(shooter_peer_id),
			headshot, weapon_kind)
	_broadcast_health_state(target_peer_id, killed, shooter_peer_id)
	# Hit confirmation goes to the shooter only (hitmarker + score feed).
	# The confirmation names the victim (0 when the shot did not kill)
	# so the client records the kill from the server's id, not from a
	# remembered last target.
	if shooter_peer_id != local_peer_id():
		var shooter_node: Node = _players_root.get_node_or_null(str(shooter_peer_id))
		if shooter_node != null and multiplayer.get_peers().has(shooter_peer_id):
			(shooter_node as PlayerSync).rpc_id(shooter_peer_id, "_rpc_hit_confirmed", damage, headshot, killed, target_peer_id if killed else 0)
	else:
		remote_hit_confirmed.emit(damage, headshot, killed, target_peer_id if killed else 0)
	return killed

func _broadcast_score(peer_id: int, kills: int) -> void:
	score_updated.emit(peer_id, kills)
	var node: Node = _players_root.get_node_or_null(str(peer_id))
	if node != null:
		(node as PlayerSync).rpc("_rpc_score", peer_id, kills)
	elif peer_id == local_peer_id() and _local_sync != null:
		_local_sync.rpc("_rpc_score", peer_id, kills)

## Server: broadcast one death as params only — killer, attacker
## position, headshot, weapon, and the chest-velocity impulse
## computed HERE from the victim's validated position. No bone
## transforms ever cross the wire; each peer's local ragdoll
## (victim's own body + every remote puppet) applies the same
## impulse to its own skeleton. Applied locally on the host and
## RPC'd to clients via the victim's PlayerSync node.
func _broadcast_death_event(victim_peer_id: int, killer_peer_id: int,
		from_pos: Vector3, headshot: bool, weapon_kind: int) -> void:
	var victim_pos := _server_position_of(victim_peer_id)
	var impulse := RagdollDeath.impulse_for(victim_pos, from_pos,
		headshot, weapon_kind)
	var node: Node = _players_root.get_node_or_null(str(victim_peer_id)) \
		if _players_root != null else null
	if node != null:
		(node as PlayerSync).rpc("_rpc_death_event", killer_peer_id,
			from_pos, headshot, weapon_kind, impulse)
		(node as PlayerSync).apply_death_event(killer_peer_id,
			from_pos, headshot, weapon_kind, impulse)
	else:
		player_death_event.emit(victim_peer_id, killer_peer_id,
			from_pos, headshot, weapon_kind, impulse)

## Server-only: a client reports its OWN health dropped (grenade
## self-damage). Bounded trust: health may only decrease, by at most
## one grenade centre hit, AND the drop must match a server-tracked
## grenade of this peer inside its explosion window (once per
## grenade) — a bare claim cannot fake damage/death either.
func _handle_report_health(peer_id: int, new_health: float,
		now_msec: int = -1) -> bool:
	if not _players.has(peer_id) or is_nan(new_health):
		return false
	var now: int = now_msec if now_msec >= 0 else Time.get_ticks_msec()
	var current: float = float((_players[peer_id] as Dictionary)["health"])
	var clamped: float = clampf(new_health, 0.0, GameConfig.MAX_HEALTH)
	if clamped >= current or current - clamped > GameConfig.GRENADE_DAMAGE:
		return false
	for grenade_id in _grenades.keys():
		var grenade: Dictionary = _grenades[grenade_id]
		if int(grenade["thrower"]) != peer_id \
				or bool(grenade["self_damage_reported"]):
			continue
		var fuse_msec := int(round(float(grenade.get("fuse_secs",
			GameConfig.GRENADE_FUSE_SECS)) * 1000.0))
		var explode_msec := int(grenade["thrown_msec"]) + fuse_msec
		if now >= explode_msec - GRENADE_EARLY_TOLERANCE_MSEC \
				and now <= explode_msec + GRENADE_LATE_TOLERANCE_MSEC:
			grenade["self_damage_reported"] = true
			_server_set_health(peer_id, clamped)
			return true
	return false

## Server-only: a client says it respawned. Only a dead player may
## respawn back to full health. Respawn also resets the movement
## baseline (the spawn teleport is legal) and refills the grenade:
## a state packet that arrived while dead becomes the baseline now;
## otherwise the next state packet is accepted wherever it lands.
func _handle_respawned(peer_id: int, now_msec: int = -1) -> bool:
	if not _players.has(peer_id):
		return false
	var entry: Dictionary = _players[peer_id]
	if float(entry["health"]) > 0.0 or bool(entry.get("downed", false)):
		return false
	var now: int = now_msec if now_msec >= 0 else Time.get_ticks_msec()
	entry["grenade_available"] = true
	entry["equipment_kind"] = -1
	entry["equipment_count"] = 0
	var pending: Variant = entry.get("pending_respawn_position", null)
	if pending is Vector3:
		_store_validated_state(entry, pending,
			float(entry.get("pending_respawn_yaw", 0.0)),
			float(entry.get("pending_respawn_pitch", 0.0)), -1, now,
			int(entry.get("pending_respawn_movement_state", -1)),
			entry.get("pending_respawn_move_dir", Vector2.ZERO),
			float(entry.get("pending_respawn_speed", -1.0)))
		entry["pending_respawn_position"] = null
	else:
		entry["position_reset"] = true
	# Phase 9: new life, new history — no rewind into the old one.
	_lag.break_history(peer_id, now, "respawn")
	if pending is Vector3:
		_record_history(peer_id, now)
	_server_set_health(peer_id, GameConfig.MAX_HEALTH)
	return true

## Server-only: set a player's health and tell everyone (respawn / self-damage).
## A drop to 0 (own-grenade death) is a real death: death event
## first (impulse away from own position = plain drop, killer =
## self), then the health mirror with killed=true so the victim
## force-dies and remote puppets corpse instead of vanishing.
func _server_set_health(peer_id: int, hp: float) -> void:
	if not _players.has(peer_id):
		return
	var entry: Dictionary = _players[peer_id]
	var was_alive := float(entry["health"]) > 0.0
	if hp >= GameConfig.MAX_HEALTH:
		_reset_entry_health(entry)
	else:
		entry["health"] = hp
		entry["last_damage_msec"] = Time.get_ticks_msec()
	if hp <= 0.0 and was_alive:
		_broadcast_death_event(peer_id, peer_id,
			_server_position_of(peer_id), false,
			WeaponDefs.WeaponKind.GRENADE)
		_broadcast_health_state(peer_id, true, peer_id)
	else:
		_broadcast_health_state(peer_id)

# --- local combat watchers (grenade self-damage, respawn) ---

func _on_local_health_changed(new_health: float) -> void:
	# A local damage source (grenade) changed our health. In a match the
	# server owns health, so a client reports it; the host applies it.
	# Server-mirrored updates set _local_sync._applying_server_health and
	# are ignored here, or the mirror would echo back forever.
	if not is_in_match() or _local_sync == null or _local_sync._applying_server_health:
		return
	if _combat != null and _combat.is_downed:
		return # server owns the downed/bleed state
	if is_server():
		_server_set_health(local_peer_id(), new_health)
	elif _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_local_sync.rpc_id(1, "_rpc_report_health", new_health)

func _on_local_plate_used() -> void:
	if not is_in_match() or _local_sync == null:
		return
	if is_server():
		_handle_plate_used(local_peer_id())
	elif _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_local_sync.rpc_id(1, "_rpc_plate_used")

func _on_local_respawned() -> void:
	_reset_prediction() # new life: pre-death acks must not yank us
	if not is_in_match() or _local_sync == null:
		return
	if is_server():
		if _players.has(local_peer_id()):
			var entry: Dictionary = _players[local_peer_id()]
			entry["grenade_available"] = true
			entry["equipment_kind"] = -1
			entry["equipment_count"] = 0
			entry["position_reset"] = true
		_server_set_health(local_peer_id(), GameConfig.MAX_HEALTH)
	elif _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_local_sync.rpc_id(1, "_rpc_respawned")

## BUILD 13 Stream V: the local player swapped weapons — broadcast the
## draw event so every other phone plays the third-person
## draw-from-the-back. broadcast_swap() no-ops when not in a match.
func _on_local_weapon_changed(weapon_kind: int) -> void:
	if _local_sync == null:
		return
	_local_sync.broadcast_swap(weapon_kind)

# --- multiplayer signals ---

func _on_peer_connected(peer_id: int) -> void:
	if state == NetState.OFFLINE or peer_id == local_peer_id():
		return
	_add_remote_player(peer_id, "Player %d" % peer_id)
	print("[Net] Peer %d joined" % peer_id)
	peer_joined.emit(peer_id, "Player %d" % peer_id)
	if is_server():
		# Send the newcomer the roster so it knows everyone already here.
		var roster: Array = []
		for id in _players.keys():
			var e: Dictionary = _players[id]
			roster.append({"peer_id": id, "name": String(e["name"])})
		rpc_id(peer_id, "_rpc_roster", roster)

func _on_peer_disconnected(peer_id: int) -> void:
	# A client left or dropped. Remove them cleanly; the match continues.
	# Never crashes: unknown ids and offline state are no-ops.
	if peer_id == local_peer_id():
		return
	var had_player := _players.has(peer_id)
	_remove_remote_player(peer_id)
	if had_player:
		print("[Net] Peer %d left, match continues (%d players left)" % [peer_id, _players.size()])
		peer_left.emit(peer_id)

func _on_connected_to_server() -> void:
	print("[Net] Connected to host")
	# The announce RPC lives on THIS node (NetManager), not the sync node.
	rpc_id(1, "_rpc_announce_to_server", player_name)
	match_started.emit()

func _on_connection_failed() -> void:
	push_warning("[Net] Connection failed")
	state = NetState.OFFLINE
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = null
	_clear_match_state()
	connection_failed.emit("Could not reach the host")

func _on_server_disconnected() -> void:
	push_warning("[Net] Server disconnected")
	state = NetState.OFFLINE
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = null
	_clear_match_state()
	match_ended.emit("Server left the match")

# --- match-level RPCs (on this node; same path on every peer) ---

## Client -> server: "I am <name>". Server relays it to everyone.
@rpc("any_peer", "reliable")
func _rpc_announce_to_server(p_name: String) -> void:
	if not is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0 or not _players.has(sender):
		return
	(_players[sender] as Dictionary)["name"] = p_name
	var node: Node = _players_root.get_node_or_null(str(sender))
	if node != null:
		(node as PlayerSync).player_name = p_name
	rpc("_rpc_player_announced", sender, p_name)

## Server -> all: peer <peer_id> is called <p_name>.
@rpc("reliable")
func _rpc_player_announced(peer_id: int, p_name: String) -> void:
	if peer_id == local_peer_id():
		if _players.has(peer_id):
			(_players[peer_id] as Dictionary)["name"] = p_name
		return
	var sync := _add_remote_player(peer_id, p_name)
	if sync != null:
		sync.player_name = p_name
	peer_joined.emit(peer_id, p_name)

## Server -> one newcomer: everyone already in the match.
@rpc("reliable")
func _rpc_roster(roster: Array) -> void:
	for entry in roster:
		var id := int(entry["peer_id"])
		if id == local_peer_id():
			continue
		_add_remote_player(id, String(entry["name"]))
		# The newcomer must roster the players already here (the host
		# included) — otherwise its MatchController never learns them
		# and the kill feed / standings miss the host.
		peer_joined.emit(id, String(entry["name"]))

## Server -> all: the host pressed START — everyone starts the match.
## Only the server (sender 1) may send this; a client forging it is ignored.
@rpc("any_peer", "reliable")
func _rpc_match_started() -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	_reset_prediction() # spawn teleport (see start_match_for_all)
	match_start_broadcast.emit()

## Server -> all: the host's full match snapshot (scores, standings,
## timer, winner, state). Only the server (sender 1) may send this.
@rpc("any_peer", "reliable")
func _rpc_match_snapshot(snapshot: Dictionary) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	match_snapshot_received.emit(snapshot)

# --- discovery internals ---

func _start_discovery_responder() -> void:
	var udp := PacketPeerUDP.new()
	# D-03: PacketPeerUDP has no listen() in Godot 4.7.2 — bind() is the call.
	var err: Error = udp.bind(DISCOVERY_PORT)
	if err != OK:
		push_warning("[Net] Discovery responder could not bind port %d: %s (hosting continues, LAN discovery off)" % [DISCOVERY_PORT, err])
		return
	_responder = udp
	print("[Net] Discovery responder listening on UDP %d" % DISCOVERY_PORT)

func _stop_discovery_responder() -> void:
	if _responder != null:
		_responder.close()
		_responder = null

func _poll_discovery_responder() -> void:
	if _responder == null:
		return
	while _responder.get_available_packet_count() > 0:
		var packet: PackedByteArray = _responder.get_packet()
		var sender_ip := _responder.get_packet_ip()
		var sender_port := _responder.get_packet_port()
		var decoded := decode_discovery_packet(packet)
		if decoded.get("type", "") != "request":
			continue
		var reply := encode_discovery_reply(player_name, GAME_PORT, _players.size())
		_responder.set_dest_address(sender_ip, sender_port)
		_responder.put_packet(reply)

func _poll_discovery_scanner() -> void:
	if not _discovering or _scanner == null:
		return
	var now := Time.get_ticks_msec()
	if now - _last_broadcast_msec >= int(DISCOVERY_BROADCAST_INTERVAL_SECS * 1000.0):
		_last_broadcast_msec = now
		_scanner.set_dest_address(BROADCAST_ADDRESS, DISCOVERY_PORT)
		_scanner.put_packet(encode_discovery_request())
	while _scanner.get_available_packet_count() > 0:
		var packet: PackedByteArray = _scanner.get_packet()
		var sender_ip := _scanner.get_packet_ip()
		var decoded := decode_discovery_packet(packet)
		if decoded.get("type", "") != "reply":
			continue
		var info := {
			"name": String(decoded["name"]), "address": sender_ip,
			"port": int(decoded["port"]), "player_count": int(decoded["player_count"]),
			"last_seen_msec": Time.get_ticks_msec(),
		}
		var is_new := not _discovered.has(sender_ip)
		_discovered[sender_ip] = info
		if is_new:
			print("[Net] Discovered host '%s' at %s:%d (%d players)" % [info["name"], sender_ip, info["port"], info["player_count"]])
			host_discovered.emit(info.duplicate())

func _prune_stale_hosts() -> void:
	var now := Time.get_ticks_msec()
	for address in _discovered.keys():
		var entry: Dictionary = _discovered[address]
		if now - int(entry["last_seen_msec"]) > DISCOVERY_STALE_SECS * 1000:
			_discovered.erase(address)

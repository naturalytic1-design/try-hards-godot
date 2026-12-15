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
##   - State (position/yaw/pitch) is unreliable RPC at 20 Hz; health,
##     kills, announce and roster are reliable RPCs.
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
const DAMAGE_OTHER_MIN_INTERVAL_MSEC := 2000 # explosive/other claims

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

var state: int = NetState.OFFLINE
var player_name := "Player"
## The host's MatchController, wired by the lead (main.gd). Used for
## the server-side spawn-protection check: the host's controller is
## the authority and tracks every rostered player's protection.
var match_controller: MatchController = null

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

func _ready() -> void:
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
	match_ended.emit("Left the match")

## Host only: tell EVERYONE the match starts now (lobby START / PLAY
## AGAIN). Broadcasts the RPC to all clients and fires locally too, so
## the host's own menu starts from the same signal. Clients ignore this
## call — only the host may start a match for everyone.
func start_match_for_all() -> void:
	if not is_server():
		return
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
	if is_server():
		_handle_damage_request(target_peer_id, damage, headshot,
			local_peer_id(), claim)
		return
	if _local_sync != null and _peer != null \
			and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_local_sync.rpc_id(1, "_rpc_damage_request", target_peer_id, damage,
			headshot, local_peer_id(), claim)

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
		"weapon_kind": _combat.current_weapon if _combat != null \
			else WeaponDefs.WeaponKind.AK,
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
			# Server-tracked equipped gun (state/swap packets update
			# it); damage validation caps to THIS gun, never to a
			# kind named in the damage claim itself.
			"weapon_kind": WeaponDefs.WeaponKind.AK,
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
	var node: Node = _players_root.get_node_or_null(str(peer_id))
	if node != null:
		node.queue_free()

func _clear_match_state() -> void:
	_players.clear()
	_damage_next_allowed_msec.clear()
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
	# Health/kills are NOT in the state packet: the server owns them
	# (see _rpc_health / _rpc_score); a stale state packet must never
	# overwrite a reliable health update.
	_local_sync.broadcast_state(pos, yaw, pitch,
		_combat.current_weapon if _combat != null else -1)

## Registry write from a state packet (position/yaw/pitch only — health
## and kills are server-authoritative and never come from state packets).
func _update_registry_state(peer_id: int, pos: Vector3, yaw: float,
		pitch: float, weapon_kind: int = -1) -> void:
	if not _players.has(peer_id):
		return
	var entry: Dictionary = _players[peer_id]
	entry["position"] = pos
	entry["yaw"] = yaw
	entry["pitch"] = pitch
	if GunData.GUN_PATHS.has(weapon_kind):
		entry["weapon_kind"] = weapon_kind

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
		return false
	_damage_rate_consume(String(verdict["rate_key"]),
		int(verdict["interval_msec"]),
		now_msec if now_msec >= 0 else Time.get_ticks_msec())
	return _apply_damage_authoritative(target_peer_id,
		float(verdict["damage"]), bool(verdict["headshot"]), shooter_peer_id)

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
	if float(target_entry["health"]) <= 0.0:
		return reject.call("target_dead")
	var controller_id := "local" if target_peer_id == local_peer_id() \
		else str(target_peer_id)
	if match_controller != null \
			and match_controller.is_spawn_protected(controller_id):
		return reject.call("spawn_protected")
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
			var eye: Vector3 = shooter_pos + Vector3(0.0, DAMAGE_EYE_HEIGHT_M, 0.0)
			if origin.distance_to(eye) > DAMAGE_ORIGIN_TOLERANCE_M:
				return reject.call("origin_too_far_from_shooter")
			var hit_xz := Vector2(hit_pos.x - target_pos.x, hit_pos.z - target_pos.z)
			if hit_xz.length() > DAMAGE_HIT_TOLERANCE_M \
					or hit_pos.y < target_pos.y - 0.5 \
					or hit_pos.y > target_pos.y + 2.3:
				return reject.call("hit_point_not_on_target")
			var dist: float = origin.distance_to(hit_pos)
			if dist > GameConfig.SHOT_RANGE + DAMAGE_RANGE_TOLERANCE_M:
				return reject.call("out_of_range")
			# Re-raycast on the server: LOS, wall, body-block and the
			# hit zone (headshot only if the SERVER ray finds head).
			var space: PhysicsDirectSpaceState3D = null
			if is_inside_tree() and _players_root != null:
				space = _players_root.get_world_3d().direct_space_state
			var ray := ShotPipeline.validate_server_ray(space, origin, hit_pos,
				_server_body_of(target_peer_id), target_pos,
				_shooter_exclude_rids(shooter_peer_id), gun)
			if not bool(ray.get("ok", false)):
				return reject.call(String(ray.get("reason", "ray_rejected")))
			var zone := String(ray.get("zone", "torso"))
			var damage: float = gun.damage_for(dist, zone, false)
			if bool(ray.get("penetrated", false)):
				damage *= gun.penetration_damage_mult
			var interval_msec := int(round(gun.interval_secs() * 1000.0))
			var rate_key := "%d:gun" % shooter_peer_id
			if not _damage_rate_ok(rate_key, interval_msec, now):
				return reject.call("rate_limited")
			return {"ok": true, "damage": damage, "headshot": zone == "head",
				"zone": zone, "reason": String(ray.get("reason", "")),
				"rate_key": rate_key, "interval_msec": interval_msec}
		"melee":
			if shooter_peer_id == target_peer_id:
				return reject.call("self_melee")
			if float(shooter_entry["health"]) <= 0.0:
				return reject.call("shooter_dead")
			if shooter_pos.distance_to(target_pos) \
					> GameConfig.KNIFE_REACH + 1.0: # + lag slack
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
			# Explosive (grenade) claims: no server-simulated grenade
			# exists, so bound them hard — blast must be within the
			# grenade radius of the target and a plausible throw of
			# the shooter, damage is recomputed from blast distance
			# (capped at GRENADE_DAMAGE), one claim per 2 s. Own-
			# grenade self-damage stays legal; kill credit for self
			# is already suppressed in _apply_damage_authoritative.
			var blast_v: Variant = claim.get("blast_position", null)
			if not (blast_v is Vector3):
				return reject.call("missing_blast_position")
			var blast: Vector3 = blast_v
			if not blast.is_finite():
				return reject.call("bad_geometry")
			var blast_dist: float = blast.distance_to(
				target_pos + Vector3(0.0, 0.9, 0.0))
			if blast_dist > GameConfig.GRENADE_RADIUS + 1.0:
				return reject.call("blast_too_far_from_target")
			if blast.distance_to(shooter_pos) > 40.0:
				return reject.call("blast_too_far_from_shooter")
			var damage: float = GameConfig.GRENADE_DAMAGE * clampf(
				1.0 - blast_dist / GameConfig.GRENADE_RADIUS, 0.0, 1.0)
			if damage <= 0.0:
				return reject.call("blast_no_damage")
			var rate_key := "%d:other" % shooter_peer_id
			if not _damage_rate_ok(rate_key, DAMAGE_OTHER_MIN_INTERVAL_MSEC, now):
				return reject.call("rate_limited")
			return {"ok": true, "damage": damage, "headshot": false,
				"zone": "torso", "reason": "explosive_bounded",
				"rate_key": rate_key,
				"interval_msec": DAMAGE_OTHER_MIN_INTERVAL_MSEC}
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

## Server's best position for a peer: the host's real movement node,
## a remote peer's latest state-packet target (not the interpolated
## puppet, which lags 100 ms behind), else the registry entry.
func _server_position_of(peer_id: int) -> Vector3:
	if peer_id == local_peer_id() and _movement != null:
		return _movement.global_position
	var node: Node = _players_root.get_node_or_null(str(peer_id)) \
		if _players_root != null else null
	if node is PlayerSync and (node as PlayerSync)._has_target:
		return (node as PlayerSync)._target_position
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

## Server-only TRUSTED application of already-validated damage to a
## registry entry, broadcast the result. Not an RPC: client claims
## reach this only through _handle_damage_request's validation.
## Returns true if the hit killed the target. Spawn-protected targets
## take no damage at all (the server enforces what the victim's local
## combat also enforces — without this the server could kill a player
## during their 3 s protection and the feed would credit WORLD).
func _apply_damage_authoritative(target_peer_id: int, damage: float, headshot: bool, shooter_peer_id: int) -> bool:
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
	var hp: float = float(entry["health"]) - damage
	hp = maxf(hp, 0.0)
	entry["health"] = hp
	var killed := hp <= 0.0
	if killed and shooter_peer_id != target_peer_id and _players.has(shooter_peer_id):
		var shooter_entry: Dictionary = _players[shooter_peer_id]
		shooter_entry["kills"] = int(shooter_entry["kills"]) + 1
		_broadcast_score(shooter_peer_id, int(shooter_entry["kills"]))
		# Server-authoritative kill event (host only): the lead records
		# remote-vs-remote kills from this signal.
		pvp_kill.emit(shooter_peer_id, target_peer_id)
	# Tell every peer the target's new health (the target mirrors it
	# into its local combat; the shooter gets its hit confirmation).
	# rpc() does not invoke locally, so the server's own copy of the
	# node is updated by a direct call (which also emits the signal).
	var target_node: Node = _players_root.get_node_or_null(str(target_peer_id))
	if target_node != null:
		(target_node as PlayerSync).rpc("_rpc_health", hp, killed, shooter_peer_id)
		(target_node as PlayerSync).apply_remote_health(hp, killed, shooter_peer_id)
	else:
		player_health_updated.emit(target_peer_id, hp)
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

## Server-only: a client reports its OWN health dropped (grenade
## self-damage). Bounded trust: health may only decrease, by at
## most one grenade centre hit per report — a client can never
## heal itself or set an arbitrary value through this path.
func _handle_report_health(peer_id: int, new_health: float) -> bool:
	if not _players.has(peer_id) or is_nan(new_health):
		return false
	var current: float = float((_players[peer_id] as Dictionary)["health"])
	var clamped: float = clampf(new_health, 0.0, GameConfig.MAX_HEALTH)
	if clamped >= current or current - clamped > GameConfig.GRENADE_DAMAGE:
		return false
	_server_set_health(peer_id, clamped)
	return true

## Server-only: a client says it respawned. Only a dead player may
## respawn back to full health.
func _handle_respawned(peer_id: int) -> bool:
	if not _players.has(peer_id):
		return false
	if float((_players[peer_id] as Dictionary)["health"]) > 0.0:
		return false
	_server_set_health(peer_id, GameConfig.MAX_HEALTH)
	return true

## Server-only: set a player's health and tell everyone (respawn / self-damage).
func _server_set_health(peer_id: int, hp: float) -> void:
	if not _players.has(peer_id):
		return
	(_players[peer_id] as Dictionary)["health"] = hp
	var node: Node = _players_root.get_node_or_null(str(peer_id))
	if node != null:
		(node as PlayerSync).rpc("_rpc_health", hp, false, 0)
		(node as PlayerSync).apply_remote_health(hp, false, 0)
	else:
		player_health_updated.emit(peer_id, hp)

# --- local combat watchers (grenade self-damage, respawn) ---

func _on_local_health_changed(new_health: float) -> void:
	# A local damage source (grenade) changed our health. In a match the
	# server owns health, so a client reports it; the host applies it.
	# Server-mirrored updates set _local_sync._applying_server_health and
	# are ignored here, or the mirror would echo back forever.
	if not is_in_match() or _local_sync == null or _local_sync._applying_server_health:
		return
	if is_server():
		_server_set_health(local_peer_id(), new_health)
	elif _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_local_sync.rpc_id(1, "_rpc_report_health", new_health)

func _on_local_respawned() -> void:
	if not is_in_match() or _local_sync == null:
		return
	if is_server():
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

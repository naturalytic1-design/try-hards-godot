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

## A shot from the local player hit a remote player. Routes to the server
## (directly if we ARE the server). The server applies the damage
## authoritatively and broadcasts the new health + hit confirmation.
func report_hit(target_peer_id: int, damage: float, headshot: bool) -> void:
	if not is_in_match():
		return
	if is_server():
		_apply_damage_authoritative(target_peer_id, damage, headshot, local_peer_id())
		return
	if _local_sync != null and _peer != null \
			and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_local_sync.rpc_id(1, "_rpc_damage_request", target_peer_id, damage, headshot, local_peer_id())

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
	_local_sync.broadcast_state(pos, yaw, pitch)

## Registry write from a state packet (position/yaw/pitch only — health
## and kills are server-authoritative and never come from state packets).
func _update_registry_state(peer_id: int, pos: Vector3, yaw: float, pitch: float) -> void:
	if not _players.has(peer_id):
		return
	var entry: Dictionary = _players[peer_id]
	entry["position"] = pos
	entry["yaw"] = yaw
	entry["pitch"] = pitch

func _update_registry_kills(peer_id: int, new_kills: int) -> void:
	if _players.has(peer_id):
		(_players[peer_id] as Dictionary)["kills"] = new_kills

## Server-only: apply damage to a registry entry, broadcast the result.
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
		if shooter_node != null:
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
func _on_local_weapon_changed(_weapon_kind: int) -> void:
	if _local_sync == null:
		return
	_local_sync.broadcast_swap()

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

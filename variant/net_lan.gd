## ChafmereNet — LAN WiFi multiplayer for the chafmere variant
## (integration code, ours; chafmere core untouched). ENet UDP 7777
## for gameplay, UDP broadcast 7778 magic "TRYHARDS" for discovery.
## Room code = host IPv4 encoded base32 (7 chars), so joining by code
## works even where broadcast discovery is blocked by the router.
## Host-authoritative health: damage requests go to peer 1, health /
## death / respawn are broadcast by the host. Position sync is
## unreliable RPC at the caller's throttle rate.
class_name ChafmereNet
extends Node

signal status(text: String)
signal host_ready(room_code: String, ip: String)
signal joined_ok
signal join_failed(reason: String)
signal discovered(hosts: Array)
signal remote_state(peer_id: int, pos: Vector3, yaw: float, pitch: float)
signal damage_request(victim_id: int, amount: float, attacker_id: int)
signal health_update(peer_id: int, hp: float, dead: bool, killer_id: int)
signal respawn_event(peer_id: int, spawn_index: int)
signal shot_fx(peer_id: int, from_pos: Vector3, dir: Vector3)

const GAME_PORT := 7777
const DISCOVERY_PORT := 7778
const MAGIC := "TRYHARDS"
const MAX_PLAYERS := 8
const CODE_ALPHABET := "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"

var is_host := false
var is_online := false
var room_code := ""
var local_ip := ""

var _peer: ENetMultiplayerPeer
var _discovery: PacketPeerUDP
var _broadcast_timer := 0.0
var _broadcasting := false
var _found: Dictionary = {} # ip -> {code, name, seen_msec}

func _ready() -> void:
	multiplayer.connected_to_server.connect(func() -> void:
		is_online = true
		joined_ok.emit()
		status.emit("Connected to host"))
	multiplayer.connection_failed.connect(func() -> void:
		join_failed.emit("Connection failed — check same WiFi / IP / code")
		status.emit("Connection failed"))
	multiplayer.server_disconnected.connect(func() -> void:
		is_online = false
		status.emit("Host disconnected"))

# --- room code <-> IPv4 -------------------------------------------------
static func ip_to_code(ip: String) -> String:
	var parts := ip.split(".")
	if parts.size() != 4:
		return ""
	var v := 0
	for p in parts:
		v = (v << 8) | (int(p) & 0xFF)
	var code := ""
	for i in 7:
		code = CODE_ALPHABET[v & 31] + code
		v >>= 5
	return code

static func code_to_ip(code: String) -> String:
	var c := code.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if c.length() != 7:
		return ""
	var v := 0
	for i in c.length():
		var idx := CODE_ALPHABET.find(c[i])
		if idx < 0:
			return ""
		v = (v << 5) | idx
	return "%d.%d.%d.%d" % [(v >> 24) & 0xFF, (v >> 16) & 0xFF,
		(v >> 8) & 0xFF, v & 0xFF]

static func find_local_ip() -> String:
	var best := ""
	for addr in IP.get_local_addresses():
		if addr.contains(":"):
			continue # IPv6
		if addr.begins_with("127."):
			continue
		if addr.begins_with("192.168.") or addr.begins_with("10."):
			return addr
		if addr.begins_with("172."):
			var second := int(addr.split(".")[1])
			if second >= 16 and second <= 31 and best == "":
				best = addr
	return best if best != "" else "127.0.0.1"

# --- host / join ---------------------------------------------------------
func host_game() -> Error:
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(GAME_PORT, MAX_PLAYERS)
	if err != OK:
		status.emit("Host failed (error %d) — port %d busy?" % [err, GAME_PORT])
		return err
	multiplayer.multiplayer_peer = _peer
	is_host = true
	is_online = true
	local_ip = find_local_ip()
	room_code = ip_to_code(local_ip)
	_start_broadcast()
	host_ready.emit(room_code, local_ip)
	status.emit("Hosting on %s  code %s" % [local_ip, room_code])
	return OK

func join_game(ip: String) -> Error:
	ip = ip.strip_edges()
	if ip == "":
		join_failed.emit("Enter an IP address or room code")
		return ERR_INVALID_PARAMETER
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(ip, GAME_PORT)
	if err != OK:
		join_failed.emit("Join failed (error %d)" % err)
		return err
	multiplayer.multiplayer_peer = _peer
	is_host = false
	local_ip = find_local_ip()
	status.emit("Joining %s …" % ip)
	return OK

func join_by_code(code: String) -> Error:
	var ip := code_to_ip(code)
	if ip == "":
		join_failed.emit("Room code must be 7 letters/digits from the host screen")
		return ERR_INVALID_PARAMETER
	return join_game(ip)

func leave() -> void:
	if _discovery != null:
		_discovery.close()
		_discovery = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_host = false
	is_online = false
	_broadcasting = false

# --- discovery -----------------------------------------------------------
func _start_broadcast() -> void:
	if _discovery != null:
		_discovery.close()
	_discovery = PacketPeerUDP.new()
	_discovery.set_broadcast_enabled(true)
	_discovery.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_broadcasting = true

func start_discovery_listen() -> void:
	if _discovery != null and not is_host:
		return
	_discovery = PacketPeerUDP.new()
	var err := _discovery.bind(DISCOVERY_PORT)
	if err != OK:
		status.emit("Discovery listen failed (error %d); type IP/code instead" % err)
		_discovery = null

func _process(delta: float) -> void:
	if _discovery == null:
		return
	if is_host and _broadcasting:
		_broadcast_timer -= delta
		if _broadcast_timer <= 0.0:
			_broadcast_timer = 1.0
			var msg := "%s|%s|%s|%d" % [MAGIC, room_code, local_ip, GAME_PORT]
			_discovery.put_packet(msg.to_utf8_buffer())
	else:
		var changed := false
		while _discovery.get_available_packet_count() > 0:
			var pkt := _discovery.get_packet().get_string_from_utf8()
			var sender := _discovery.get_packet_ip()
			var parts := pkt.split("|")
			if parts.size() >= 4 and parts[0] == MAGIC:
				var ip := parts[2] if parts[2] != "" else sender
				_found[ip] = {"code": parts[1], "ip": ip,
					"seen": Time.get_ticks_msec()}
				changed = true
		# Prune stale hosts (>4 s without a broadcast).
		var now := Time.get_ticks_msec()
		for ip in _found.keys():
			if now - int(_found[ip]["seen"]) > 4000:
				_found.erase(ip)
				changed = true
		if changed:
			discovered.emit(_found.values())

# --- gameplay RPCs -------------------------------------------------------
func send_state(pos: Vector3, yaw: float, pitch: float) -> void:
	if is_online:
		_rpc_state.rpc(pos, yaw, pitch)

@rpc("any_peer", "call_remote", "unreliable")
func _rpc_state(pos: Vector3, yaw: float, pitch: float) -> void:
	remote_state.emit(multiplayer.get_remote_sender_id(), pos, yaw, pitch)

func request_damage(victim_id: int, amount: float) -> void:
	if not is_online:
		return
	if is_host:
		damage_request.emit(victim_id, amount, 1)
	else:
		_rpc_damage.rpc_id(1, victim_id, amount)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_damage(victim_id: int, amount: float) -> void:
	if is_host:
		damage_request.emit(victim_id, amount,
			multiplayer.get_remote_sender_id())

func broadcast_health(peer_id: int, hp: float, dead: bool, killer_id: int) -> void:
	if is_host:
		_rpc_health.rpc(peer_id, hp, dead, killer_id)

@rpc("authority", "call_local", "reliable")
func _rpc_health(peer_id: int, hp: float, dead: bool, killer_id: int) -> void:
	health_update.emit(peer_id, hp, dead, killer_id)

func broadcast_respawn(peer_id: int, spawn_index: int) -> void:
	if is_host:
		_rpc_respawn.rpc(peer_id, spawn_index)

@rpc("authority", "call_local", "reliable")
func _rpc_respawn(peer_id: int, spawn_index: int) -> void:
	respawn_event.emit(peer_id, spawn_index)

func send_shot(from_pos: Vector3, dir: Vector3) -> void:
	if is_online:
		_rpc_shot.rpc(from_pos, dir)

@rpc("any_peer", "call_remote", "unreliable")
func _rpc_shot(from_pos: Vector3, dir: Vector3) -> void:
	shot_fx.emit(multiplayer.get_remote_sender_id(), from_pos, dir)

## TryHardsNetAdapter — translates between MenuController's Net contract
## (see scripts/menu_controller.gd + docs/ui-integration.md) and the real
## TryHardsNetManager API (scripts/net_manager.gd). The two do NOT match:
## different method names, different signals, different host dicts — and
## the raw Net `match_started` fires when HOSTING starts, which would
## skip the lobby and flip HOST MATCH straight to PLAY if MenuController
## heard it directly. This adapter sits between them and fixes all of it.
##
## MenuController contract (exposed here, exact names):
##   methods: start_host(), start_discovery(), stop_discovery(),
##            join_host(host: Dictionary), join_ip(address: String),
##            start_match(), leave_match()
##   signals: hosts_updated(hosts), players_updated(players),
##            host_started(match_info), joined_match(match_info),
##            match_started(), join_failed(reason)
## Host dict out: {"id","name","address","port","player_count","max_players"}.
## Player dict out: {"name","is_host"}.
##
## The wrapped node is duck-typed on purpose (stored as Node, every call
## guarded by has_method, every signal connect by has_signal), so tests
## can drive this with a fake node and a null/offline node never crashes.
class_name TryHardsNetAdapter
extends Node

signal hosts_updated(hosts: Array)
signal players_updated(players: Array)
signal host_started(match_info: Dictionary)
signal joined_match(match_info: Dictionary)
signal match_started()
signal join_failed(reason: String)

const LOCAL_PLAYER_NAME := "YOU"
const DEFAULT_GAME_PORT := 7777
const MAX_PLAYERS := 8

var _net: Node = null

func _init(net_node: Node = null) -> void:
	_net = net_node
	if _net == null:
		return
	if _net.has_signal("host_discovered"):
		_net.host_discovered.connect(_on_net_host_discovered)
	if _net.has_signal("peer_joined"):
		_net.peer_joined.connect(_on_net_peer_joined)
	if _net.has_signal("peer_left"):
		_net.peer_left.connect(_on_net_peer_left)
	if _net.has_signal("match_started"):
		_net.match_started.connect(_on_net_match_started)
	if _net.has_signal("connection_failed"):
		_net.connection_failed.connect(_on_net_connection_failed)
	if _net.has_signal("match_ended"):
		_net.match_ended.connect(_on_net_match_ended)
	if _net.has_signal("match_start_broadcast"):
		_net.match_start_broadcast.connect(_on_net_match_start_broadcast)

## Is the wrapped net in a match (hosting or joined)?
func is_in_match() -> bool:
	if _net == null or not _net.has_method("is_in_match"):
		return false
	return bool(_net.is_in_match())

## Are we the host (server) of this match?
func is_host() -> bool:
	if _net == null or not _net.has_method("is_server"):
		return false
	return bool(_net.is_server())

## Host a match as YOU. On OK the lobby opens (host_started) with just
## the local player — match_started is NOT emitted here: hosting is not
## starting the match, the lobby must stay up until START is pressed.
func start_host() -> void:
	if _net == null or not _net.has_method("host_match"):
		return
	var err: Variant = _net.host_match(LOCAL_PLAYER_NAME)
	if err != OK and err != null:
		return
	host_started.emit({})
	players_updated.emit([{"name": LOCAL_PLAYER_NAME, "is_host": true}])

func start_discovery() -> void:
	if _net == null or not _net.has_method("start_discovery"):
		return
	_net.start_discovery()

func stop_discovery() -> void:
	if _net == null or not _net.has_method("stop_discovery"):
		return
	_net.stop_discovery()

## Join a discovered host (a translated host dict from hosts_updated).
func join_host(host: Dictionary) -> void:
	if _net == null or not _net.has_method("join_match"):
		return
	_net.join_match(str(host.get("address", "")), LOCAL_PLAYER_NAME, int(host.get("port", DEFAULT_GAME_PORT)))

## Join by a typed IP address (the JoinUI direct-IP field).
func join_ip(address: String) -> void:
	if _net == null or not _net.has_method("join_match"):
		return
	_net.join_match(address, LOCAL_PLAYER_NAME, DEFAULT_GAME_PORT)

## The lobby START button (and the host's PLAY AGAIN). The host's call
## broadcasts "match started" to every peer via the net; the broadcast
## (local + RPC) is what fires match_started on all sides. With no real
## net (fake/null in tests) it just emits locally.
func start_match() -> void:
	if _net != null and _net.has_method("start_match_for_all"):
		_net.start_match_for_all()
		return
	match_started.emit()

func leave_match() -> void:
	if _net == null or not _net.has_method("stop_match"):
		return
	_net.stop_match()

# --- Net signal handlers ---

func _on_net_host_discovered(info: Dictionary) -> void:
	hosts_updated.emit(_translated_hosts(info))

func _on_net_peer_joined(_peer_id: int, _player_name: String) -> void:
	_rebuild_players()

func _on_net_peer_left(_peer_id: int) -> void:
	_rebuild_players()

## The raw Net match_started fires BOTH when hosting starts and when a
## client connects. As the server it means hosting started — ignore it,
## the lobby stays up. As a client it means we connected — joined_match.
func _on_net_match_started() -> void:
	if _net != null and _net.has_method("is_server") and bool(_net.is_server()):
		return
	joined_match.emit({})

func _on_net_connection_failed(reason: String) -> void:
	join_failed.emit(reason)

## The host pressed START: the broadcast reached us (locally on the
## host, by RPC on a client) — the menu starts the match on this peer.
func _on_net_match_start_broadcast() -> void:
	match_started.emit()

## No MenuController signal for this: match end is handled by the lead's
## wiring, not the lobby/join flow. Connected only so the signal is
## observed, never dropped silently.
func _on_net_match_ended(_reason: String) -> void:
	pass

# --- Translation ---

## Discovered hosts in the MenuController shape. Prefers the net node's
## full list (get_discovered_hosts); falls back to the single host from
## the signal for duck-typed nodes that do not keep a list.
func _translated_hosts(fallback: Dictionary) -> Array:
	var raw_hosts: Array = []
	if _net != null and _net.has_method("get_discovered_hosts"):
		raw_hosts = _net.get_discovered_hosts()
	elif not fallback.is_empty():
		raw_hosts = [fallback]
	var out: Array = []
	for raw in raw_hosts:
		out.append(_translate_host(raw))
	return out

func _translate_host(raw: Dictionary) -> Dictionary:
	var address := String(raw.get("address", ""))
	return {
		"id": address,
		"name": String(raw.get("name", "MATCH")),
		"address": address,
		"port": int(raw.get("port", DEFAULT_GAME_PORT)),
		"player_count": int(raw.get("player_count", 1)),
		"max_players": MAX_PLAYERS,
	}

## Player list from the net registry, host (peer id 1) first, then by
## peer id. Each entry: {"name", "is_host"}.
func _rebuild_players() -> void:
	if _net == null or not _net.has_method("get_all_players"):
		return
	var all: Dictionary = _net.get_all_players()
	var ids: Array = all.keys()
	ids.sort_custom(func(a: int, b: int) -> bool:
		if (a == 1) != (b == 1):
			return a == 1
		return a < b)
	var players: Array = []
	for id in ids:
		var entry: Dictionary = all[id]
		players.append({
			"name": String(entry.get("name", "Player %d" % int(id))),
			"is_host": int(id) == 1,
		})
	players_updated.emit(players)

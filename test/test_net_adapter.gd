## NetAdapter tests — the translator between MenuController's Net contract
## and TryHardsNetManager's real API. A fake Net node stands in for the
## real manager: same methods/signals, fully controllable by the test.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
extends GutTest

class FakeNet extends Node:
	signal host_discovered(info: Dictionary)
	signal peer_joined(peer_id: int, player_name: String)
	signal peer_left(peer_id: int)
	signal match_started
	signal connection_failed(reason: String)
	signal match_ended(reason: String)

	var server := false
	var host_match_calls: Array = []
	var join_match_calls: Array = []
	var discovery_started := false
	var discovery_stopped := false
	var match_stopped := false
	var players: Dictionary = {}
	var discovered: Array = []

	func host_match(p_name: String) -> Error:
		host_match_calls.append(p_name)
		return OK

	func join_match(address: String, p_name: String, port: int = 7777) -> Error:
		join_match_calls.append({"address": address, "name": p_name, "port": port})
		return OK

	func start_discovery() -> void:
		discovery_started = true

	func stop_discovery() -> void:
		discovery_stopped = true

	func stop_match() -> void:
		match_stopped = true

	func is_server() -> bool:
		return server

	func get_all_players() -> Dictionary:
		return players.duplicate(true)

	func get_discovered_hosts() -> Array:
		return discovered.duplicate()

var _fake: FakeNet
var _adapter: TryHardsNetAdapter

func before_each() -> void:
	_fake = FakeNet.new()
	add_child_autofree(_fake)
	_adapter = TryHardsNetAdapter.new(_fake)
	add_child_autofree(_adapter)

func _capture(signal_name: String) -> Dictionary:
	var got := {"count": 0, "args": []}
	_adapter.connect(signal_name, func(a: Variant = null) -> void:
		got["count"] += 1
		got["args"].append(a))
	return got

# --- start_host ---

func test_start_host_emits_host_started_and_players_no_match_started() -> void:
	watch_signals(_adapter)
	var players_got := _capture("players_updated")
	_adapter.start_host()
	assert_eq(_fake.host_match_calls, ["YOU"], "host_match is called as YOU")
	assert_signal_emitted(_adapter, "host_started", "host_started fires")
	assert_signal_emitted(_adapter, "players_updated", "players_updated fires")
	assert_signal_not_emitted(_adapter, "match_started", "hosting must NOT emit match_started — the lobby stays up")
	assert_eq(players_got["args"][0], [{"name": "YOU", "is_host": true}], "the lobby lists just YOU as host")

func test_start_host_when_net_is_null_is_safe() -> void:
	var adapter := TryHardsNetAdapter.new(null)
	add_child_autofree(adapter)
	watch_signals(adapter)
	adapter.start_host()
	assert_signal_not_emitted(adapter, "host_started", "no net node, no host_started, no crash")

# --- join_host / join_ip ---

func test_join_host_calls_join_match_with_address_and_port() -> void:
	_adapter.join_host({"id": "192.168.1.2", "name": "HOST1", "address": "192.168.1.2", "port": 7777, "player_count": 3, "max_players": 8})
	assert_eq(_fake.join_match_calls.size(), 1, "one join attempt")
	assert_eq(_fake.join_match_calls[0]["address"], "192.168.1.2", "joins the host's address")
	assert_eq(_fake.join_match_calls[0]["name"], "YOU", "joins as YOU")
	assert_eq(_fake.join_match_calls[0]["port"], 7777, "joins on the host's port")

func test_join_host_defaults_to_port_7777() -> void:
	_adapter.join_host({"address": "10.0.0.9"})
	assert_eq(_fake.join_match_calls[0]["port"], 7777, "a host without a port joins on 7777")

func test_join_ip_calls_join_match_with_given_address() -> void:
	_adapter.join_ip("192.168.1.5")
	assert_eq(_fake.join_match_calls.size(), 1, "one join attempt")
	assert_eq(_fake.join_match_calls[0]["address"], "192.168.1.5", "joins the typed address")
	assert_eq(_fake.join_match_calls[0]["name"], "YOU", "joins as YOU")
	assert_eq(_fake.join_match_calls[0]["port"], 7777, "direct IP joins on 7777")

func test_join_with_null_net_is_safe() -> void:
	var adapter := TryHardsNetAdapter.new(null)
	add_child_autofree(adapter)
	adapter.join_host({"address": "192.168.1.2"})
	adapter.join_ip("192.168.1.2")
	adapter.start_discovery()
	adapter.stop_discovery()
	adapter.leave_match()
	adapter.start_match() # start_match needs no net node at all
	assert_true(true, "every method is safe with a null net node")

# --- discovery ---

func test_start_and_stop_discovery_forward_to_net() -> void:
	_adapter.start_discovery()
	assert_true(_fake.discovery_started, "start_discovery reaches the net node")
	_adapter.stop_discovery()
	assert_true(_fake.discovery_stopped, "stop_discovery reaches the net node")

func test_host_discovered_emits_translated_hosts() -> void:
	_fake.discovered = [{"name": "HOST1", "address": "192.168.1.2", "port": 7777, "player_count": 3}]
	var got := _capture("hosts_updated")
	_fake.host_discovered.emit({"name": "HOST1", "address": "192.168.1.2", "port": 7777, "player_count": 3})
	assert_eq(got["count"], 1, "one hosts_updated per discovery")
	assert_eq(got["args"][0], [{"id": "192.168.1.2", "name": "HOST1", "address": "192.168.1.2", "port": 7777, "player_count": 3, "max_players": 8}], "the host dict is translated to the MenuController shape")

func test_host_discovered_keeps_every_discovered_host() -> void:
	_fake.discovered = [
		{"name": "A", "address": "192.168.1.2", "port": 7777, "player_count": 1},
		{"name": "B", "address": "192.168.1.3", "port": 7777, "player_count": 2},
	]
	var got := _capture("hosts_updated")
	_fake.host_discovered.emit(_fake.discovered[1])
	assert_eq((got["args"][0] as Array).size(), 2, "the full discovered list is re-emitted, not just the new host")
	assert_eq((got["args"][0] as Array)[1]["id"], "192.168.1.3", "second host keeps its address as id")

# --- raw match_started: client vs server ---

func test_net_match_started_as_client_emits_joined_match() -> void:
	_fake.server = false
	watch_signals(_adapter)
	_fake.match_started.emit()
	assert_signal_emitted(_adapter, "joined_match", "a client connecting emits joined_match")
	assert_signal_not_emitted(_adapter, "match_started", "connecting is not starting the match")

func test_net_match_started_as_server_is_ignored() -> void:
	_fake.server = true
	watch_signals(_adapter)
	_fake.match_started.emit()
	assert_signal_not_emitted(_adapter, "joined_match", "hosting starting must NOT look like joining")
	assert_signal_not_emitted(_adapter, "match_started", "hosting starting must NOT start the match — the lobby stays up")

# --- players ---

func test_peer_joined_rebuilds_players_host_first() -> void:
	_fake.players = {
		2: {"peer_id": 2, "name": "BOB"},
		1: {"peer_id": 1, "name": "YOU"},
	}
	var got := _capture("players_updated")
	_fake.peer_joined.emit(2, "BOB")
	assert_eq(got["args"][0], [{"name": "YOU", "is_host": true}, {"name": "BOB", "is_host": false}], "host first, then the new peer")

func test_peer_left_rebuilds_players_without_the_leaver() -> void:
	_fake.players = {1: {"peer_id": 1, "name": "YOU"}}
	var got := _capture("players_updated")
	_fake.peer_left.emit(2)
	assert_eq(got["args"][0], [{"name": "YOU", "is_host": true}], "only the host remains after the peer leaves")

# --- failure + lobby actions ---

func test_connection_failed_emits_join_failed() -> void:
	var got := _capture("join_failed")
	_fake.connection_failed.emit("Could not reach the host")
	assert_eq(got["args"][0], "Could not reach the host", "the failure reason reaches the UI")

func test_start_match_emits_match_started() -> void:
	watch_signals(_adapter)
	_adapter.start_match()
	assert_signal_emitted(_adapter, "match_started", "the lobby START button fires match_started")

func test_leave_match_stops_the_net_match() -> void:
	_adapter.leave_match()
	assert_true(_fake.match_stopped, "leave_match calls stop_match on the net node")

## Net smoke test — real ENet host + client in two headless processes.
## Run via tools/net_smoke_test.sh (it launches host, then client, then
## checks both logs for the SMOKE markers). Or manually:
##   godot --headless --path . -s tools/net_smoke_test.gd -- \
##     --net-role host --net-log /tmp/net-host.log --net-quit-secs 14
##   godot --headless --path . -s tools/net_smoke_test.gd -- \
##     --net-role client --net-log /tmp/net-client.log --net-quit-secs 9
## The driver gates on: host_ready, peer_connected, saw_client_state,
## damage_applied (host health 100 -> 66), peer_left, host_still_running,
## client_connected, saw_host_state, hit_applied, client_left.
## Discovery on loopback is logged but NOT gated (broadcast delivery to
## 255.255.255.255 on loopback varies by OS; the real LAN check is QA's).
extends SceneTree

var _role := ""
var _log_path := ""
var _quit_secs := 14.0
var _log_file: FileAccess = null
var _elapsed := 0.0
var _started := false
var _net: TryHardsNetManager = null
var _movement: PlayerMovement = null
var _combat: PlayerCombat = null
var _connected := false
var _did_discovery := false
var _did_join := false
var _hit_sent := false
var _hit_verified := false
var _state_verified := false
var _first_host_pos := Vector3.INF
var _first_client_pos := Vector3.INF
var _left_logged := false
var _done := false

func _log(msg: String) -> void:
	var line := "[SMOKE %s t=%.1f] %s" % [_role, _elapsed, msg]
	print(line)
	if _log_file != null:
		_log_file.store_line(line)
		_log_file.flush()

func _process(delta: float) -> bool:
	if not _started:
		_started = true
		_setup()
	_elapsed += delta
	if _role == "host":
		_tick_host()
	else:
		_tick_client()
	if _elapsed >= _quit_secs and not _done:
		_done = true
		_log("done quitting")
		quit()
	return false

func _setup() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--net-role" and i + 1 < args.size():
			_role = args[i + 1]
		elif args[i] == "--net-log" and i + 1 < args.size():
			_log_path = args[i + 1]
		elif args[i] == "--net-quit-secs" and i + 1 < args.size():
			_quit_secs = float(args[i + 1])
	if _log_path != "":
		_log_file = FileAccess.open(_log_path, FileAccess.WRITE)
	_log("starting role=%s quit_secs=%.0f" % [_role, _quit_secs])

	_net = load("res://scripts/net_manager.gd").new()
	root.add_child(_net)
	# Dummy local player: a real PlayerMovement + PlayerCombat walking
	# forward, so the state stream has real moving positions to sync.
	_movement = PlayerMovement.new()
	root.add_child(_movement)
	_combat = PlayerCombat.new()
	_combat.movement = _movement
	_movement.add_child(_combat)
	_movement.move_input = Vector2(0.0, 1.0)
	_net.register_local_player(_movement, _combat)

	if _role == "host":
		_net.peer_joined.connect(func(id: int, _n: String) -> void: _log("peer_connected id=%d" % id))
		_net.peer_left.connect(func(id: int) -> void:
			_log("peer_left id=%d" % id)
			_log("host_still_running state=%d players=%d" % [_net.state, _net.get_all_players().size()])
		)
		_net.player_health_updated.connect(func(id: int, hp: float) -> void:
			_log("health_updated peer=%d hp=%.0f" % [id, hp])
			if id == 1 and hp == 66.0:
				_log("damage_applied health=66")
		)
		var err := _net.host_match("SmokeHost")
		if err != OK:
			_log("host_ready FAILED err=%s" % err)
		else:
			_log("host_ready port=%d" % TryHardsNetManager.GAME_PORT)
	else:
		_net.match_started.connect(func() -> void:
			_connected = true
			_log("client_connected")
		)
		_net.connection_failed.connect(func(reason: String) -> void: _log("client_connection_failed %s" % reason))
		_net.start_discovery()

func _tick_host() -> void:
	if _net == null or not _net.is_in_match():
		return
	for id in _net.get_all_players().keys():
		if int(id) == 1:
			continue
		var pos: Vector3 = (_net.get_player_info(int(id)) as Dictionary)["position"]
		if _first_client_pos == Vector3.INF:
			_first_client_pos = pos
		elif pos.distance_to(_first_client_pos) > 0.5:
			_log("saw_client_state id=%d pos=%s (moved %.1f m)" % [int(id), pos, pos.distance_to(_first_client_pos)])
			_first_client_pos = Vector3.INF # log once per move burst, not every frame
			# (resetting to INF re-arms: next frame sets a new baseline)

func _tick_client() -> void:
	if _net == null:
		return
	if not _did_discovery and _elapsed >= 2.5:
		_did_discovery = true
		var hosts: Array = _net.get_discovered_hosts()
		_log("discovered %d hosts" % hosts.size())
		for h in hosts:
			_log("discovered host name=%s address=%s port=%d players=%d" % [h["name"], h["address"], h["port"], h["player_count"]])
		_net.stop_discovery()
	if not _did_join and _elapsed >= 3.0:
		_did_join = true
		var err := _net.join_match("127.0.0.1", "SmokeClient")
		_log("join_match err=%s" % err)
	if _connected and not _hit_sent and _elapsed >= 5.0:
		_hit_sent = true
		_net.report_hit(1, 34.0, false)
		_log("hit_sent target=1 dmg=34")
	if _connected and _hit_sent and not _hit_verified:
		var info := _net.get_player_info(1)
		if info.has("health") and float(info["health"]) == 66.0:
			_hit_verified = true
			_log("hit_applied host_health=66")
	if _connected and not _state_verified:
		var info := _net.get_player_info(1)
		if info.has("position"):
			var pos: Vector3 = info["position"]
			if _first_host_pos == Vector3.INF:
				_first_host_pos = pos
			elif pos.distance_to(_first_host_pos) > 0.5:
				_state_verified = true
				_log("saw_host_state pos=%s (moved %.1f m)" % [pos, pos.distance_to(_first_host_pos)])
	if _connected and not _left_logged and _elapsed >= 7.5:
		_left_logged = true
		_net.stop_match()
		_log("client_left")

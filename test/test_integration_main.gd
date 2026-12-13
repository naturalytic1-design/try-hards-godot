## Integration test — the lead's main.gd wiring (ArenaNeon + MatchController
## + EffectsManager + AudioManager + kill attribution + HUD feed).
## Instantiates the real Main scene headless and drives one full PvP flow:
## PLAY starts the controller, bots fill to 4, a kill lands in the
## controller + feed + HUD, a death is attributed to the last attacker,
## the timer drives the HUD, and a short match ends on the standings screen.
##
## ONE test, ONE Main instantiation, SYNCHRONOUS by design: Main._ready
## runs on add_child, and the spawner / controller are driven by calling
## their _process(delta) directly. Six separate tests (one Main each)
## took 20+ min in this sandbox — the headless render loop under llvmpipe
## is ~5-10 s/frame with the full arena + rigs, and GUT awaits frames
## between tests — while the same flow in one instantiation runs in
## seconds. The wiring proven here is identical either way.
extends GutTest

var _main: Node = null

func before_each() -> void:
	var scene: PackedScene = load("res://main.tscn")
	_main = scene.instantiate()
	add_child_autofree(_main)
	# _ready runs synchronously on add_child — no frame wait needed.

func _menu() -> MenuController:
	return _main.get_node("MenuController") as MenuController

func _controller() -> MatchController:
	return _main.get_node("MatchController") as MatchController

func _combat() -> PlayerCombat:
	return _main.get_node("Player/PlayerCombat") as PlayerCombat

func _touch_ui() -> TouchUI:
	return _main.get_node("TouchUI") as TouchUI

func _spawner() -> BotSpawner:
	return _main.get_node("BotSpawner") as BotSpawner

# Drive the spawner N logic steps (it tops up one bot per step).
func _drive_spawner(steps: int) -> void:
	for i in range(steps):
		_spawner()._process(0.25) # spawn interval 0.2s (startup-lag stagger)

# Drive the match clock forward by `seconds` of game time.
func _drive_controller(seconds: float) -> void:
	var steps := int(ceil(seconds / 0.016))
	for i in range(steps):
		_controller()._process(0.016)

func test_full_pvp_flow() -> void:
	# 1. The wiring exists: neon arena (not the old ArenaPvP town),
	# MatchController, EffectsManager, menu hands the timer to the controller.
	assert_not_null(_main.get_node_or_null("ArenaNeon"), "the neon arena is built, not the old town")
	assert_null(_main.get_node_or_null("ArenaPvP"), "the old ArenaPvP map is gone from the played game")
	assert_null(_main.get_node_or_null("ArenaBuilder"), "the old arena is gone")
	assert_not_null(_controller(), "the MatchController exists")
	assert_not_null(_main.get_node_or_null("EffectsManager"), "the EffectsManager exists")
	assert_true(_menu().match_controller_owns_match, "the menu hands the timer + match end to the controller")
	assert_eq(_controller().spawn_points.size(), 8, "the controller uses the PvP spawn points")
	assert_true(_controller().has_player("local"), "the local player is on the roster")

	# 1b. FeelWire (BUILD 10): Main._apply_settings wires the feel
	# systems (damage numbers, per-scope sens, gyro, aim assist, HUD
	# layout) into TouchUI — not just the look sensitivity.
	assert_not_null(_touch_ui().settings, "Main applied the settings object to TouchUI (FeelWire)")
	assert_eq(_touch_ui().aim_assist.enabled, _touch_ui().settings.aim_assist, "aim assist follows the saved setting")
	assert_eq(_touch_ui().gyro_aim.mode, _touch_ui().settings.gyro_mode, "gyro mode follows the saved setting")
	assert_eq(_touch_ui().gyro_aim.sensitivity, _touch_ui().settings.gyro_sensitivity, "gyro sensitivity follows the saved setting")

	# 1c. Viewmodel wiring (BUILD 10 Integrate): the viewmodel's setup
	# got the real combat + movement, so its fire recoil/flash, gun
	# swap visuals, bob, FOV kick and sway are live — they were
	# silently dead before (setup ran with null combat + movement
	# because the viewmodel was built before combat existed).
	var vm: Node = _main.find_child("Viewmodel", true, false)
	assert_not_null(vm, "the viewmodel exists")
	assert_not_null(vm.get("_movement"), "the viewmodel has the movement (bob/sway/FOV kick live)")
	assert_not_null(vm.get("_combat"), "the viewmodel has the combat (fire/swap signals live)")
	assert_true(_combat().weapon_changed.is_connected(Callable(vm, "_on_combat_weapon_changed")), "the viewmodel listens for weapon swaps")
	assert_true(_combat().fired.is_connected(Callable(vm, "_on_combat_fired")), "the viewmodel listens for shots fired")

	# 2. PLAY starts the match and four bots fill it.
	_menu().match_length_secs = 2.0
	_menu().on_play_pressed()
	_drive_spawner(8)
	assert_eq(_controller().state, MatchController.MatchState.PLAYING, "PLAY starts the match")
	assert_eq(_spawner().alive_count(), 4, "four bots fill the match")
	assert_eq(_controller().bot_count(), 4, "the controller rosters four bots")

	# 3. The controller timer drives the HUD (the menu's own countdown
	# is off — the label only moves on the controller's time_changed).
	_drive_controller(0.05)
	assert_eq(_touch_ui()._timer_label.text, "0:02", "the HUD timer shows the match length from the controller")

	# 4. A kill is attributed to the controller, the feed and the HUD.
	_combat().kill_attributed.emit("bot-1", WeaponDefs.WeaponKind.AK)
	assert_eq(_controller().get_kills("local"), 1, "the controller credits the kill")
	assert_eq(_touch_ui().kill_feed.entry_count(), 1, "the kill lands on the feed")
	assert_eq(_touch_ui().kill_feed.entry_texts()[0], "YOU  >  BOT-1", "the feed names killer and victim")
	assert_eq(_combat().kills, 0, "the HUD score is not double-counted by the wiring (combat.kills moves only on a real shot)")

	# 5. A death is attributed to the last attacker.
	_controller().record_damage("local", "bot-2", 5.0, WeaponDefs.WeaponKind.AK)
	_combat().apply_damage(1000.0, false, Vector3.ZERO)
	assert_true(_combat().is_dead, "the lethal hit kills the player")
	assert_eq(_controller().get_deaths("local"), 1, "the controller records the death")
	assert_eq(_controller().get_kills("bot-2"), 1, "the kill is credited to the last attacker")
	assert_eq(_touch_ui().kill_feed.entry_count(), 2, "the death lands on the feed")
	# The feed is newest-first: [0] is the death just recorded.
	assert_eq(_touch_ui().kill_feed.entry_texts()[0], "BOT-2  >  YOU", "the feed names the killer bot")

	# 6. At time-up the match ends on the standings screen. One more
	# kill first, so YOU (2 kills) clearly beats BOT-2 (1) — no tie.
	_combat().kill_attributed.emit("bot-3", WeaponDefs.WeaponKind.AK)
	_drive_controller(3.0)
	assert_true(_menu().match_end_ui != null and _menu().match_end_ui.visible, "the match-end screen shows at time-up")
	assert_eq(_menu().match_end_ui.winner_name(), "YOU", "the winner is the player with the kill")
	assert_true(_menu().match_end_ui.table_text().contains("BOT-1"), "the standings name the bot")
	assert_eq(_controller().state, MatchController.MatchState.ENDED, "the controller is ENDED")

## Net wiring (Slice 2) — host AND client on ONE Main, one NetManager,
## sequentially (host -> stop -> join). Two separate Mains timed out in
## this sandbox (GUT inter-test frames with the full scene are minutes
## each), so the phases share the Main: the host phase proves peer
## join/leave + pvp_kill + killed_by attribution; the client phase
## proves the async hit-confirm mirror. A real NetManager hosts/joins
## headless; peers and kills are driven by emitting the Net signals
## directly (no real second peer is needed to prove the wiring).
func test_net_pvp_wiring() -> void:
	var net: TryHardsNetManager = _main.get_node("NetManager") as TryHardsNetManager
	assert_not_null(net, "the NetManager exists")
	assert_not_null(_main.get_node_or_null("NetAdapter"), "the NetAdapter exists")
	assert_eq(_menu().net, _main.get_node("NetAdapter"), "the menu uses the adapter")

	# --- HOST phase ---
	assert_eq(net.host_match("YOU"), OK, "hosting starts headless")
	assert_true(net.is_server(), "we are the host")
	_menu().on_play_pressed()
	assert_eq(_controller().state, MatchController.MatchState.PLAYING, "PLAY starts the match")
	net.peer_joined.emit(2, "FRIEND")
	net.peer_joined.emit(3, "PAL")
	assert_true(_controller().has_player("2"), "the roster has the first remote human")
	assert_true(_controller().has_player("3"), "the roster has the second remote human")
	# Remote kills remote: recorded from pvp_kill.
	net.pvp_kill.emit(2, 3)
	assert_eq(_controller().get_kills("2"), 1, "the remote kill is credited to the shooter")
	assert_eq(_controller().get_deaths("3"), 1, "the remote kill is recorded as the victim's death")
	assert_eq(_touch_ui().kill_feed.entry_count(), 1, "the remote kill lands on the feed")
	assert_eq(_touch_ui().kill_feed.entry_texts()[0], "FRIEND  >  PAL", "the feed names the remote killer and victim")
	# Local shooter: skipped (kill_attributed covers it).
	net.pvp_kill.emit(1, 2)
	assert_eq(_controller().get_kills("local"), 0, "a local-shooter pvp_kill is skipped, not double-recorded")
	assert_eq(_controller().get_deaths("2"), 0, "the skipped kill records no death")
	# Local victim: skipped (killed_by + died covers it).
	net.pvp_kill.emit(2, 1)
	assert_eq(_controller().get_deaths("local"), 0, "a local-victim pvp_kill is skipped, not double-recorded")
	# Our death by a remote shooter: killed_by names them first, so
	# the death is attributed to FRIEND, not WORLD.
	_main._connect_local_sync()
	var sync: PlayerSync = net._local_sync
	assert_not_null(sync, "the local sync exists after hosting")
	sync.apply_remote_health(0.0, true, 2)
	assert_true(_combat().is_dead, "the server health update kills the player")
	assert_eq(_controller().get_deaths("local"), 1, "the death is recorded once")
	assert_eq(_controller().get_kills("2"), 2, "the kill is credited to the remote shooter (1 remote + 1 on us)")
	assert_eq(_touch_ui().kill_feed.entry_texts()[0], "FRIEND  >  YOU", "the feed names the remote killer")
	net.peer_left.emit(3)
	assert_false(_controller().has_player("3"), "a peer leaving drops them from the roster")

	# --- CLIENT phase (same NetManager: stop the host, then go client) ---
	# stop_match emits match_ended, which quits the local controller
	# match (roster cleared) — so the client phase rebuilds it.
	net.stop_match()
	# NOTE: no real join_match() here on purpose. A real client peer
	# starts a connection attempt to 127.0.0.1:7777, and the sandbox
	# blocks all UDP sends — the attempt retries, close() sends a
	# disconnect ("Sending failed!"), and the run hangs at exit.
	# join_match itself is covered by test_net.gd (27/27); what this
	# phase must prove is the lead's client-side wiring, which only
	# needs the CLIENT state (is_server() == false).
	net.state = TryHardsNetManager.NetState.CLIENT
	assert_false(net.is_server(), "we are a client, not the host")
	assert_true(net.is_in_match(), "the client is in a match")
	_controller().add_local_player("YOU")
	net.peer_joined.emit(2, "HOST")
	_controller().start_match(300.0)
	assert_eq(_controller().state, MatchController.MatchState.PLAYING, "the client match restarts")
	assert_true(_controller().has_player("2"), "the roster has the host")
	# Our shot at the host: the confirmation comes back async (no
	# combat.hit_confirmed on the client), so the mirror must show the
	# hitmarker and record the kill from the victim id the server
	# names in the confirmation — NOT from the remembered last
	# target. Here the remembered target is deliberately wrong ("3"):
	# the kill must still credit the host ("2").
	_combat().last_hit_victim_id = "3"
	net.remote_hit_confirmed.emit(34.0, false, true, 2)
	assert_true(_touch_ui()._hitmarker.visible, "the confirmed hit shows the hitmarker")
	assert_eq(_controller().get_kills("local"), 1, "the client mirrors its kill into the controller")
	assert_eq(_combat().kills, 1, "the client mirrors its kill into the HUD score")
	assert_eq(_touch_ui().kill_feed.entry_texts()[0], "YOU  >  HOST", "the mirrored kill lands on the feed")
	# A non-kill confirmed hit: hitmarker, no kill.
	_combat().last_hit_victim_id = "2"
	net.remote_hit_confirmed.emit(34.0, false, false, 0)
	assert_eq(_controller().get_kills("local"), 1, "a non-kill hit adds no kill")
	# Teardown guards: no bot spawns on GUT's teardown frames, and the
	# NetManager fully offline (the faked CLIENT state would otherwise
	# keep its per-frame broadcast path live while Main is freed).
	_spawner().set_target_count(0)
	net.state = TryHardsNetManager.NetState.OFFLINE
	# No stop_match() here on purpose: closing a client peer that is
	# mid-connection-attempt sends a disconnect packet, and the sandbox
	# blocks all UDP sends ("Sending failed!" engine error, which GUT
	# counts as an unexpected error). The Main teardown frees the
	# NetManager and its peer without sending. The transition
	# stop_match() above is fine — the server peer has no connection
	# to disconnect, so its close sends nothing.

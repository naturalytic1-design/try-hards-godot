## MatchController tests (Play stream).
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
## The controller is driven WITHOUT a scene tree: _process is stepped
## by hand, so every timing rule is deterministic.
extends GutTest

const AK := WeaponDefs.WeaponKind.AK

var _mc: MatchController = null

func _make_controller() -> MatchController:
	_mc = MatchController.new()
	return _mc

func after_each() -> void:
	# The controller is driven off-tree (manual _process steps), so
	# free it by hand — otherwise every test leaves 1 orphan.
	if _mc != null and is_instance_valid(_mc):
		_mc.free()
	_mc = null

func _solo_match(mc: MatchController) -> void:
	mc.add_local_player("YOU")
	mc.start_match()

func _step(mc: MatchController, secs: float) -> void:
	var remaining := secs
	while remaining > 0.0:
		var dt := minf(remaining, 0.1)
		mc._process(dt)
		remaining -= dt

# --- State machine -----------------------------------------------------

func test_starts_in_lobby() -> void:
	var mc := _make_controller()
	assert_eq(mc.state, MatchController.MatchState.LOBBY, "fresh controller is in LOBBY")
	assert_eq(mc.time_left, MatchController.MATCH_LENGTH_SECS, "timer starts at 5:00")

func test_start_match_resets_scores_and_timer() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	mc.record_kill("local", "bot-1", AK)
	assert_eq(mc.get_kills("local"), 1, "one kill recorded")
	mc.start_match()
	assert_eq(mc.get_kills("local"), 0, "restart resets kills")
	assert_eq(mc.get_deaths("bot-1"), 0, "restart resets deaths")
	assert_eq(mc.time_left, MatchController.MATCH_LENGTH_SECS, "restart refills the timer")
	assert_eq(mc.state, MatchController.MatchState.PLAYING, "restart is PLAYING")

func test_kill_before_start_does_not_count() -> void:
	var mc := _make_controller()
	mc.add_local_player("YOU")
	assert_false(mc.record_kill("local", "bot-1", AK), "no kill counts before start_match")
	assert_eq(mc.get_kills("local"), 0, "score stays 0 in LOBBY")

# --- Score / death / respawn --------------------------------------------

func test_kill_increments_killer_score_and_victim_death() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	assert_true(mc.record_kill("local", "bot-1", AK), "kill records")
	assert_eq(mc.get_kills("local"), 1, "killer +1 kill")
	assert_eq(mc.get_deaths("bot-1"), 1, "victim +1 death")
	assert_false(mc.is_alive("bot-1"), "victim is dead")
	assert_eq(mc.get_health("bot-1"), 0.0, "victim health is 0")

func test_second_kill_on_dead_victim_is_ignored() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	mc.record_kill("local", "bot-1", AK)
	assert_false(mc.record_kill("local", "bot-1", AK), "a corpse cannot be killed twice")
	assert_eq(mc.get_kills("local"), 1, "no double-count")
	assert_eq(mc.get_deaths("bot-1"), 1, "no double death")

func test_death_triggers_respawn_after_delay() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	watch_signals(mc)
	mc.record_kill("local", "bot-1", AK)
	_step(mc, MatchController.RESPAWN_DELAY_SECS - 0.5)
	assert_false(mc.is_alive("bot-1"), "still dead before the delay elapses")
	_step(mc, 0.6)
	assert_true(mc.is_alive("bot-1"), "alive again after the respawn delay")
	assert_eq(mc.get_health("bot-1"), GameConfig.MAX_HEALTH, "respawn refills health")
	assert_signal_emitted(mc, "respawn_ready", "respawn_ready fires")
	assert_signal_emitted(mc, "player_respawned", "player_respawned fires")

func test_spawn_protection_after_respawn() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	mc.record_kill("local", "bot-1", AK)
	_step(mc, MatchController.RESPAWN_DELAY_SECS + 0.1)
	assert_true(mc.is_spawn_protected("bot-1"), "protected right after respawn")
	_step(mc, MatchController.SPAWN_PROTECTION_SECS + 0.1)
	assert_false(mc.is_spawn_protected("bot-1"), "protection expires after 3 s")

func test_record_damage_then_death_attributes_killer() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	# A bot shoots the player: damage reported, then the player dies.
	mc.record_damage("local", "bot-2", 5.0, AK)
	mc.record_damage("local", "bot-2", 5.0, AK)
	assert_true(mc.record_death("local", AK), "death records")
	assert_eq(mc.get_kills("bot-2"), 1, "kill credited to the last attacker")
	assert_eq(mc.get_deaths("local"), 1, "victim +1 death")

func test_death_with_no_attacker_is_world_kill() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	mc.record_death("local", AK)
	assert_eq(mc.get_deaths("local"), 1, "death still counts")
	assert_eq(mc.get_kills("bot-1"), 0, "no bot is credited for an unattributed death")

func test_suicide_counts_death_not_kill() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	assert_true(mc.record_kill("local", "local", AK), "suicide records")
	assert_eq(mc.get_deaths("local"), 1, "suicide +1 death")
	assert_eq(mc.get_kills("local"), 0, "suicide gives no kill credit")

# --- Win ------------------------------------------------------------------

func test_first_to_ten_kills_wins() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	watch_signals(mc)
	for i in range(9):
		mc.record_kill("local", "bot-1", AK)
		_step(mc, MatchController.RESPAWN_DELAY_SECS + 0.1)
	assert_eq(mc.state, MatchController.MatchState.PLAYING, "9 kills: still playing")
	mc.record_kill("local", "bot-1", AK)
	assert_eq(mc.state, MatchController.MatchState.ENDED, "10th kill ends the match")
	assert_eq(mc.winner_id, "local", "the 10-kill player is the winner")
	assert_eq(mc.end_reason, "kill_limit", "reason is kill_limit")
	assert_signal_emitted(mc, "match_ended", "match_ended fires")
	assert_false(mc.record_kill("local", "bot-2", AK), "no kills count after the match ends")

func test_timer_end_picks_most_kills() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	mc.record_kill("local", "bot-1", AK)
	mc.record_kill("local", "bot-2", AK)
	mc.record_kill("bot-3", "local", AK)
	_step(mc, MatchController.MATCH_LENGTH_SECS + 0.1)
	assert_eq(mc.state, MatchController.MatchState.ENDED, "timer end ends the match")
	assert_eq(mc.winner_id, "local", "most kills (2 vs 1) wins at time-up")
	assert_eq(mc.end_reason, "time_up", "reason is time_up")

func test_timer_end_tie_goes_to_fewest_deaths() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	mc.record_kill("local", "bot-1", AK)
	mc.record_kill("bot-2", "local", AK)
	# 1 kill each; local has 1 death, bot-2 has 0 deaths -> bot-2 wins.
	_step(mc, MatchController.MATCH_LENGTH_SECS + 0.1)
	assert_eq(mc.winner_id, "bot-2", "tied kills: fewest deaths wins")

func test_timer_counts_down_and_emits_each_second() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	watch_signals(mc)
	_step(mc, 2.5)
	assert_almost_eq(mc.time_left, MatchController.MATCH_LENGTH_SECS - 2.5, 0.15, "timer counts down")
	assert_signal_emitted(mc, "time_changed", "time_changed fires as seconds tick")

# --- Kill feed --------------------------------------------------------------

func test_kill_feed_entry() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	watch_signals(mc)
	mc.record_kill("local", "bot-1", AK)
	# NOTE: assert_signal_emitted_with_parameters cannot compare this
	# signal's mixed params (String + bool) — GUT's comparator errors
	# on String vs int inside the watcher. Assert the emission, then
	# check the exact values on the stored feed entry instead.
	assert_signal_emitted(mc, "kill_feed", "kill_feed signal fires on a kill")
	var feed := mc.get_kill_feed()
	assert_eq(feed.size(), 1, "one feed entry stored")
	assert_eq(feed[0]["killer_name"], "YOU", "stored entry names the killer")
	assert_eq(feed[0]["victim_name"], "BOT-1", "stored entry names the victim")
	assert_eq(feed[0]["weapon_name"], "AK", "stored entry names the weapon")
	assert_eq(feed[0]["killer_is_bot"], false, "stored entry flags the killer as human")
	assert_eq(feed[0]["victim_is_bot"], true, "stored entry flags the victim as a bot")

func test_kill_feed_keeps_only_last_five() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	for i in range(7):
		mc.record_kill("local", "bot-1", AK)
		_step(mc, MatchController.RESPAWN_DELAY_SECS + 0.1)
	assert_eq(mc.get_kill_feed().size(), MatchController.KILL_FEED_MAX, "feed caps at 5")

# --- Bot filler ---------------------------------------------------------------

func test_solo_match_fills_four_bots() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	assert_eq(mc.bot_count(), 4, "solo host gets 4 bots")
	assert_eq(mc.get_player_name("bot-1"), "BOT-1", "bot 1 is labelled BOT-1")
	assert_true(mc.is_bot("bot-1"), "bot 1 is flagged as a bot")
	assert_eq(mc.get_player_name("bot-4"), "BOT-4", "bot 4 is labelled BOT-4")

func test_human_join_removes_one_bot() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	watch_signals(mc)
	mc.on_human_joined("peer-1", "ACE")
	assert_eq(mc.human_count(), 2, "two humans now")
	assert_eq(mc.bot_count(), 3, "one bot steps aside per human join")
	assert_false(mc.has_player("bot-4"), "the highest-numbered bot leaves first")
	assert_signal_emitted(mc, "bots_needed_changed", "filler change is signalled")

func test_human_leave_refills_bots() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	mc.on_human_joined("peer-1", "ACE")
	mc.on_human_left("peer-1")
	assert_eq(mc.bot_count(), 4, "bots refill when the human leaves")
	assert_true(mc.has_player("bot-4"), "BOT-4 returns")

func test_five_humans_means_no_bots() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	for i in range(4):
		mc.on_human_joined("peer-%d" % (i + 1), "P%d" % (i + 1))
	assert_eq(mc.bot_count(), 0, "a full 5-human lobby has no filler bots")
	assert_eq(mc.player_count(), 5, "5 humans, 0 bots")

func test_no_bots_flag_forces_zero_bots() -> void:
	# Round 2 capture flag: "--no-bots" empties the arena.
	var mc := _make_controller()
	mc.no_bots = true
	_solo_match(mc)
	assert_eq(mc.desired_bot_count(), 0, "no-bots flag wants 0 bots")
	assert_eq(mc.bot_count(), 0, "no bots are added with the flag on")
	assert_eq(mc.player_count(), 1, "only the local player remains")

func test_no_bots_flag_clears_existing_bots() -> void:
	# Flag flipped on after a normal match started: the next sync
	# (here, a fresh start_match) must remove the filler bots.
	var mc := _make_controller()
	_solo_match(mc)
	assert_eq(mc.bot_count(), 4, "baseline: solo match fills 4 bots")
	mc.no_bots = true
	mc.start_match()
	assert_eq(mc.bot_count(), 0, "flag on clears the filler bots")
	assert_false(mc.has_player("bot-1"), "BOT-1 is gone with the flag on")

# --- Standings / rematch / home ------------------------------------------------

func test_standings_sorted_by_kills_then_deaths() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	mc.record_kill("bot-2", "local", AK)
	mc.record_kill("local", "bot-1", AK)
	mc.record_kill("local", "bot-3", AK)
	var standings := mc.get_standings()
	assert_eq(standings[0]["id"], "local", "2 kills leads the table")
	assert_eq(standings[0]["kills"], 2, "leader has 2 kills")
	assert_eq(standings[1]["id"], "bot-2", "1 kill is second")
	assert_eq(standings[1]["deaths"], 0, "second has 0 deaths")

func test_play_again_restarts_match() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	_step(mc, MatchController.MATCH_LENGTH_SECS + 0.1)
	assert_eq(mc.state, MatchController.MatchState.ENDED, "match ended")
	mc.play_again()
	assert_eq(mc.state, MatchController.MatchState.PLAYING, "play again restarts")
	assert_eq(mc.get_kills("local"), 0, "scores reset on play again")
	assert_eq(mc.time_left, MatchController.MATCH_LENGTH_SECS, "timer refilled on play again")

func test_quit_to_home_returns_to_lobby() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	mc.quit_to_home()
	assert_eq(mc.state, MatchController.MatchState.LOBBY, "home is LOBBY")
	assert_eq(mc.player_count(), 0, "roster cleared on quit to home")

# --- Spawns ---------------------------------------------------------------------

func test_spawn_point_is_spread_from_enemies() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	# An enemy sits on the south spawn; the pick must avoid it.
	var spawn := mc.pick_spawn_point([Vector3(0.0, 1.2, 27.0)])
	assert_true(spawn.distance_to(Vector3(0.0, 1.2, 27.0)) > 8.0,
		"respawn point is spread away from the live enemy")

func test_spawn_point_falls_back_without_map() -> void:
	var mc := _make_controller()
	var spawn := mc.pick_spawn_point()
	assert_true(ArenaBuilder.SPAWNS.has(spawn), "default pick comes from ArenaBuilder.SPAWNS")

# --- Net snapshot -----------------------------------------------------------------

func test_snapshot_roundtrip() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	mc.record_kill("local", "bot-1", AK)
	var snap := mc.get_snapshot()
	var mc2 := _make_controller()
	mc2.apply_snapshot(snap)
	assert_eq(mc2.get_kills("local"), 1, "snapshot carries kills")
	assert_eq(mc2.get_deaths("bot-1"), 1, "snapshot carries deaths")
	assert_eq(mc2.bot_count(), 4, "snapshot carries the bot roster")
	assert_eq(mc2.state, MatchController.MatchState.PLAYING, "snapshot carries state")

# --- Snapshot state transitions (Net replication: judge round 1 B1/B2) ---

func test_snapshot_playing_emits_match_started() -> void:
	var mc := _make_controller()
	watch_signals(mc)
	var host := MatchController.new()
	_solo_match(host)
	mc.apply_snapshot(host.get_snapshot())
	assert_signal_emitted(mc, "match_started", "a LOBBY controller applying a PLAYING snapshot starts")
	assert_eq(mc.state, MatchController.MatchState.PLAYING, "state is PLAYING after the snapshot")
	host.free()

func test_snapshot_ended_emits_match_ended() -> void:
	var mc := _make_controller()
	_solo_match(mc)
	watch_signals(mc)
	var host := MatchController.new()
	_solo_match(host)
	host.record_kill("local", "bot-1", AK)
	host.time_left = 0.5
	_step(host, 1.0) # timer expires -> host ends, local wins on kills
	assert_eq(host.state, MatchController.MatchState.ENDED, "host ended on the timer")
	mc.apply_snapshot(host.get_snapshot())
	assert_signal_emitted(mc, "match_ended", "a PLAYING controller applying an ENDED snapshot ends")
	assert_eq(mc.winner_id, "local", "snapshot carries the winner id")
	assert_eq(mc.get_kills("local"), 1, "snapshot carries the host standings")
	host.free()

func test_snapshot_reapply_same_state_emits_nothing() -> void:
	var mc := _make_controller()
	var host := MatchController.new()
	_solo_match(host)
	var snap := host.get_snapshot()
	mc.apply_snapshot(snap)
	watch_signals(mc)
	mc.apply_snapshot(snap)
	assert_signal_not_emitted(mc, "match_started", "re-applying the same PLAYING snapshot emits nothing")
	assert_signal_not_emitted(mc, "match_ended", "re-applying the same PLAYING snapshot emits nothing")
	host.free()

# --- Snapshot client identity (judge round 2) ---
# The host's snapshot names the host "local" and the client "2".
# The client must keep "local" = itself after applying it, or its own
# kills/deaths (recorded as "local") would credit the host.

func test_snapshot_remap_keeps_client_local_identity() -> void:
	var host := MatchController.new()
	host.add_local_player("YOU")
	host.add_player("2", "FRIEND", false)
	host.start_match()
	host.record_kill("local", "bot-1", AK) # host has 1 kill
	var snap := host.get_snapshot()
	var mc := _make_controller()
	mc.add_local_player("YOU")
	mc.add_player("1", "HOST", false)
	mc.start_match()
	mc.apply_snapshot(MatchController.remap_snapshot_for_client(snap, 2, "YOU"))
	assert_eq(mc.get_kills("1"), 1, "the host's kill stays on the host's record")
	assert_eq(mc.get_kills("local"), 0, "the client's own kills are its own, not the host's")
	assert_eq(mc.get_deaths("local"), 0, "the client's own deaths are its own")
	assert_eq(mc.get_player_name("local"), "YOU", "the client's own display name survives the remap")
	assert_true(mc.record_kill("local", "1", AK), "the client can kill the host")
	assert_eq(mc.get_kills("local"), 1, "the client's kill credits the client")
	assert_eq(mc.get_deaths("1"), 1, "the host's death is recorded")
	assert_true(mc.record_death("local", AK, "1"), "the client can die to the host")
	assert_eq(mc.get_deaths("local"), 1, "the client's death credits the client")
	host.free()

func test_snapshot_remap_winner_name_both_directions() -> void:
	# Host wins: the client must NOT see "YOU WIN" — the remapped
	# winner is the host ("1", "HOST").
	var host := MatchController.new()
	host.add_local_player("YOU")
	host.add_player("2", "FRIEND", false)
	host.start_match()
	host.record_kill("local", "bot-1", AK) # host has 1 kill
	host.time_left = 0.5
	_step(host, 1.0) # host wins on the timer (1 kill vs 0)
	assert_eq(host.state, MatchController.MatchState.ENDED, "host ended on the timer")
	var snap := host.get_snapshot()
	assert_eq(String(snap["winner_id"]), "local", "host snapshot names the host local")
	var remapped := MatchController.remap_snapshot_for_client(snap, 2, "YOU")
	assert_eq(String(remapped["winner_id"]), "1", "host win remaps to peer 1")
	assert_eq(String(remapped["winner_name"]), "HOST", "host win shows HOST, never YOU WIN to the client")
	# Client wins: the client must see "YOU WIN".
	var host2 := MatchController.new()
	host2.add_local_player("YOU")
	host2.add_player("2", "FRIEND", false)
	host2.start_match()
	host2.record_kill("2", "bot-1", AK) # client (peer 2) has the kill
	host2.time_left = 0.5
	_step(host2, 1.0) # client wins on the timer
	assert_eq(host2.state, MatchController.MatchState.ENDED, "host2 ended on the timer")
	var snap2 := host2.get_snapshot()
	assert_eq(String(snap2["winner_id"]), "2", "client-win snapshot names peer 2")
	var remapped2 := MatchController.remap_snapshot_for_client(snap2, 2, "YOU")
	assert_eq(String(remapped2["winner_id"]), "local", "client win remaps to local")
	assert_eq(String(remapped2["winner_name"]), "YOU", "client win shows YOU WIN")
	host.free()
	host2.free()

func test_snapshot_remap_winner_name_unknown_winner_cleared() -> void:
	# Hardening (BUILD 10): if winner_id matches no player in the
	# remapped array, the host's verbatim winner_name must NOT be
	# copied — a losing client would otherwise see "YOU WIN".
	var host := MatchController.new()
	host.add_local_player("YOU")
	host.add_player("2", "FRIEND", false)
	host.start_match()
	host.record_kill("local", "bot-1", AK) # host has 1 kill
	host.time_left = 0.5
	_step(host, 1.0) # host wins on the timer
	assert_eq(host.state, MatchController.MatchState.ENDED, "host ended on the timer")
	var snap := host.get_snapshot()
	assert_eq(String(snap["winner_name"]), "YOU", "host snapshot names the host YOU")
	# Simulate a stale/unknown winner id: no player in the snapshot
	# carries it (e.g. the winner left before the snapshot arrived).
	snap["winner_id"] = "99"
	var remapped := MatchController.remap_snapshot_for_client(snap, 2, "YOU")
	assert_eq(String(remapped["winner_id"]), "99", "unknown winner id passes through untouched")
	assert_eq(String(remapped["winner_name"]), "", "unknown winner clears the name — never a stale YOU WIN")
	# The remap must not mutate the host's snapshot.
	assert_eq(String(snap["winner_name"]), "YOU", "remap leaves the host snapshot untouched")
	host.free()

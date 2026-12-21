## Hardpoint mode tests (BO6/CODM audit 2026-12-21).
## Controller driven off-tree with manual _process steps, same
## deterministic pattern as test_match_controller.gd.
extends GutTest

const AK := WeaponDefs.WeaponKind.AK
var _mc: MatchController = null

func _make() -> MatchController:
	_mc = MatchController.new()
	return _mc

func after_each() -> void:
	if _mc != null and is_instance_valid(_mc):
		_mc.free()
	_mc = null

func _hardpoint(mc: MatchController) -> void:
	mc.set_game_mode(MatchController.GameMode.HARDPOINT)
	mc.add_local_player("YOU")
	mc.start_match()

func _step(mc: MatchController, secs: float) -> void:
	var remaining := secs
	while remaining > 0.0:
		var dt := minf(remaining, 0.1)
		mc._process(dt)
		remaining -= dt

func test_solo_hardpoint_is_5v5_with_local_team1() -> void:
	var mc := _make()
	_hardpoint(mc)
	assert_eq(mc.player_count(), 10, "5v5 = 10 combatants")
	assert_eq(mc.bot_count(), 9, "9 filler bots solo")
	assert_eq(mc.get_team("local"), 1, "local is team 1 (east)")
	assert_eq(mc.team_count(1), 5, "team 1 full")
	assert_eq(mc.team_count(2), 5, "team 2 full")
	for i in range(1, 5):
		assert_eq(mc.get_team("bot-%d" % i), 1, "bot-%d allied" % i)
	for i in range(5, 10):
		assert_eq(mc.get_team("bot-%d" % i), 2, "bot-%d enemy" % i)

func test_ffa_unchanged_teams_zero_and_four_bots() -> void:
	var mc := _make()
	mc.add_local_player("YOU")
	mc.start_match()
	assert_eq(mc.bot_count(), 4, "FFA solo still 4 bots")
	assert_eq(mc.get_team("local"), 0, "FFA has no teams")
	assert_false(mc.is_hardpoint(), "default mode FFA")

func test_sole_occupancy_scores_one_per_second() -> void:
	var mc := _make()
	_hardpoint(mc)
	mc.set_player_position("local", mc.hill_position())
	_step(mc, 3.05)
	assert_eq(mc.team_score(1), 3, "3 s sole occupancy = 3 pts")
	assert_eq(mc.team_score(2), 0, "enemy scores nothing")
	assert_eq(mc.hill_holder, 1, "team 1 holds")
	assert_false(mc.hill_contested, "not contested")

func test_contested_hill_scores_nobody() -> void:
	var mc := _make()
	_hardpoint(mc)
	mc.set_player_position("local", mc.hill_position())
	mc.set_player_position("bot-5", mc.hill_position() + Vector3(1, 0, 0))
	_step(mc, 3.05)
	assert_true(mc.hill_contested, "both teams on hill = contested")
	assert_eq(mc.hill_holder, 0, "no holder while contested")
	assert_eq(mc.team_score(1), 0, "contested: team 1 no score")
	assert_eq(mc.team_score(2), 0, "contested: team 2 no score")

func test_outside_radius_and_roof_do_not_score() -> void:
	var mc := _make()
	_hardpoint(mc)
	mc.set_player_position("local", mc.hill_position() + Vector3(10, 0, 0))
	_step(mc, 2.05)
	assert_eq(mc.team_score(1), 0, "outside radius scores nothing")
	mc.set_player_position("local", mc.hill_position() + Vector3(0, 6, 0))
	_step(mc, 2.05)
	assert_eq(mc.team_score(1), 0, "roof above centre hill does not count")

func test_dead_player_does_not_hold_hill() -> void:
	var mc := _make()
	_hardpoint(mc)
	mc.set_player_position("local", mc.hill_position())
	mc.record_kill("bot-5", "local", AK)
	_step(mc, 2.05)
	assert_eq(mc.team_score(1), 0, "dead holder scores nothing")

func test_hill_rotates_every_60s() -> void:
	var mc := _make()
	_hardpoint(mc)
	assert_eq(mc.hill_index, 0, "starts on hill 1 (centre)")
	watch_signals(mc)
	_step(mc, MatchController.HP_HILL_SECS + 0.15)
	assert_eq(mc.hill_index, 1, "rotates to hill 2 after 60 s")
	assert_signal_emitted(mc, "hill_changed", "rotation signalled")
	_step(mc, MatchController.HP_HILL_SECS * 4.0 + 0.15)
	assert_eq(mc.hill_index, 0, "sequence wraps after hill 5")

func test_first_to_150_wins() -> void:
	var mc := _make()
	_hardpoint(mc)
	mc.team_scores[1] = MatchController.HP_SCORE_TO_WIN - 1
	mc.set_player_position("local", mc.hill_position())
	_step(mc, 1.05)
	assert_eq(mc.state, MatchController.MatchState.ENDED, "150 ends the match")
	assert_eq(mc.winner_id, "team1", "team 1 wins")
	assert_eq(mc.winner_name, "TEAM 1", "winner named by team")
	assert_eq(mc.end_reason, "score_limit", "reason score_limit")

func test_time_up_higher_team_score_wins_and_tie_draws() -> void:
	var mc := _make()
	_hardpoint(mc)
	mc.team_scores[2] = 40
	mc.team_scores[1] = 39
	_step(mc, MatchController.MATCH_LENGTH_SECS + 0.15)
	assert_eq(mc.winner_id, "team2", "higher score at time-up wins")
	var mc2 := MatchController.new()
	_hardpoint(mc2)
	_step(mc2, MatchController.MATCH_LENGTH_SECS + 0.15)
	assert_eq(mc2.winner_name, "DRAW", "exact tie is a draw")
	mc2.free()

func test_friendly_kill_never_counts_but_enemy_kill_does() -> void:
	var mc := _make()
	_hardpoint(mc)
	assert_false(mc.record_kill("local", "bot-1", AK), "teammate kill rejected")
	assert_eq(mc.get_deaths("bot-1"), 0, "teammate death not counted")
	assert_true(mc.is_alive("bot-1"), "teammate still alive in roster")
	assert_true(mc.record_kill("local", "bot-5", AK), "enemy kill counts")
	assert_eq(mc.get_kills("local"), 1, "kill credited")
	# Kills never end a Hardpoint match (objective does).
	assert_eq(mc.state, MatchController.MatchState.PLAYING, "still playing")

func test_team_side_respawn_points() -> void:
	var mc := _make()
	mc.spawn_points = ArenaNeon.get_spawn_points()
	_hardpoint(mc)
	for i in range(12):
		assert_true(mc.pick_spawn_point([], 1).x > 0.0, "team 1 respawns east")
		assert_true(mc.pick_spawn_point([], 2).x < 0.0, "team 2 respawns west")

func test_snapshot_carries_mode_teams_and_hill() -> void:
	var mc := _make()
	_hardpoint(mc)
	mc.team_scores[1] = 42
	mc.team_scores[2] = 37
	mc.hill_index = 2
	mc.hill_holder = 1
	var snap := mc.get_snapshot()
	var client := MatchController.new()
	client.objective_authoritative = false
	client.apply_snapshot(snap)
	assert_true(client.is_hardpoint(), "client learns the mode")
	assert_eq(client.team_score(1), 42, "team 1 score synced")
	assert_eq(client.team_score(2), 37, "team 2 score synced")
	assert_eq(client.hill_index, 2, "hill synced")
	assert_eq(client.get_team("bot-5"), 2, "bot teams synced")
	# Non-authoritative client never scores its own copy.
	client.set_player_position("local", client.hill_position())
	var remaining := 3.0
	while remaining > 0.0:
		client._process(0.1)
		remaining -= 0.1
	assert_eq(client.team_score(1), 42, "client does not tick scoring")
	client.free()

func test_lan_two_humans_split_teams_bots_fill() -> void:
	var mc := _make()
	mc.set_game_mode(MatchController.GameMode.HARDPOINT)
	mc.add_local_player("YOU")
	mc.on_human_joined("7", "Player 7")
	mc.start_match()
	assert_eq(mc.get_team("local"), 1, "host team 1")
	assert_eq(mc.get_team("7"), 2, "client team 2")
	assert_eq(mc.team_count(1), 5, "team 1 filled to 5")
	assert_eq(mc.team_count(2), 5, "team 2 filled to 5")
	assert_eq(mc.bot_count(), 8, "8 bots fill 2 humans to 5v5")

func test_objective_offset_ring_inside_hill() -> void:
	for i in range(1, 10):
		var off := BotSpawner.objective_offset_for("bot-%d" % i)
		assert_true(Vector2(off.x, off.z).length() < MatchController.HP_HILL_RADIUS,
			"bot-%d slot inside hill radius" % i)

func test_menu_game_mode_selector() -> void:
	var m := MenuController.new()
	add_child_autofree(m)
	await wait_frames(3)
	assert_eq(m.selected_game_mode, MatchController.GameMode.FFA, "FFA default")
	assert_not_null(m.find_child("GameModeHardpoint", true, false), "hardpoint card exists")
	m.select_game_mode(MatchController.GameMode.HARDPOINT)
	assert_eq(m.selected_game_mode, MatchController.GameMode.HARDPOINT, "hardpoint selected")
	var info := m.find_child("HardpointInfo", true, false) as Label
	assert_true(info.visible, "5v5 info replaces stepper in training")
	var minus := m.find_child("BotCountMinus", true, false) as Button
	assert_false(minus.visible, "stepper hidden in hardpoint")
	m.select_mode(MenuController.LobbyMode.LAN)
	var host := m.find_child("HostButton", true, false) as Button
	assert_true(host.visible, "LAN host still available with hardpoint")

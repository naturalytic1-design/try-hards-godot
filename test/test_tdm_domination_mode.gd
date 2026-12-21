## TDM + Domination mode tests (BO6/CODM modes, 2026-12-21).
## Controller driven off-tree with manual _process steps, same
## deterministic pattern as test_hardpoint_mode.gd.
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

func _start(mc: MatchController, mode: int) -> void:
	mc.set_game_mode(mode)
	mc.add_local_player("YOU")
	mc.start_match()

func _step(mc: MatchController, secs: float) -> void:
	var remaining := secs
	while remaining > 0.0:
		var dt := minf(remaining, 0.1)
		mc._process(dt)
		remaining -= dt

# --- TDM -------------------------------------------------------------

func test_tdm_solo_is_5v5_and_kill_scores_team_point() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.TDM)
	assert_eq(mc.player_count(), 10, "5v5 = 10 combatants")
	assert_eq(mc.get_team("local"), 1, "local team 1")
	assert_true(mc.record_kill("local", "bot-5", AK), "enemy kill counts")
	assert_eq(mc.team_score(1), 1, "kill = +1 team point")
	assert_eq(mc.team_score(2), 0, "enemy no point")
	assert_true(mc.record_kill("bot-6", "bot-1", AK), "enemy kill on ally counts")
	assert_eq(mc.team_score(2), 1, "their kill = their point")

func test_tdm_friendly_fire_and_suicide_score_nothing() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.TDM)
	assert_false(mc.record_kill("local", "bot-1", AK), "teammate kill rejected")
	assert_eq(mc.team_score(1), 0, "no point for friendly fire")
	assert_true(mc.record_death("local", AK, "local"), "suicide death counts")
	assert_eq(mc.get_deaths("local"), 1, "death recorded")
	assert_eq(mc.team_score(1), 0, "suicide gives nobody a point")
	assert_eq(mc.team_score(2), 0, "suicide gives enemy no point")

func test_tdm_first_to_40_wins() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.TDM)
	mc.team_scores[1] = MatchController.TDM_SCORE_TO_WIN - 1
	watch_signals(mc)
	assert_true(mc.record_kill("local", "bot-5", AK), "winning kill")
	assert_eq(mc.state, MatchController.MatchState.ENDED, "40 ends the match")
	assert_eq(mc.winner_id, "team1", "team 1 wins")
	assert_eq(mc.winner_name, "TEAM 1", "winner named by team")
	assert_eq(mc.end_reason, "score_limit", "reason score_limit")
	assert_signal_emitted(mc, "team_score_changed", "score signalled")

func test_tdm_time_up_higher_score_wins_tie_draws() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.TDM)
	mc.team_scores[2] = 12
	mc.team_scores[1] = 9
	_step(mc, MatchController.MATCH_LENGTH_SECS + 0.15)
	assert_eq(mc.winner_id, "team2", "higher score at time-up wins")
	var mc2 := MatchController.new()
	_start(mc2, MatchController.GameMode.TDM)
	_step(mc2, MatchController.MATCH_LENGTH_SECS + 0.15)
	assert_eq(mc2.winner_name, "DRAW", "exact tie is a draw")
	mc2.free()

func test_tdm_personal_kill_limit_does_not_end_match() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.TDM)
	for i in range(MatchController.KILLS_TO_WIN):
		var victim := "bot-%d" % (5 + (i % 5))
		mc.record_kill("local", victim, AK)
		_step(mc, MatchController.RESPAWN_WAVE_SECS) # wave revives victims
	assert_eq(mc.get_kills("local"), MatchController.KILLS_TO_WIN, "10 personal kills")
	assert_eq(mc.state, MatchController.MatchState.PLAYING,
		"FFA kill limit does not end a TDM match")

# --- Respawn waves -----------------------------------------------------

func test_wave_respawn_at_math() -> void:
	# Wave ticks at 5/10/15...; min 2 s dead.
	assert_eq(MatchController.wave_respawn_at(0.0), 5.0, "die at 0 -> wave 5")
	assert_eq(MatchController.wave_respawn_at(2.9), 5.0, "die 2.9 -> wave 5 (2.1 s dead)")
	assert_eq(MatchController.wave_respawn_at(3.1), 10.0, "die 3.1 -> too soon for wave 5, waits to 10")
	assert_eq(MatchController.wave_respawn_at(8.0), 10.0, "die 8 -> wave 10")

func test_wave_dead_return_together() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.DOMINATION)
	_step(mc, 1.0)
	mc.record_kill("bot-5", "local", AK) # local dies at t=1
	_step(mc, 1.0)
	mc.record_kill("local", "bot-6", AK) # rejected: local dead? killer alive check is victim-side only
	mc.record_kill("bot-1", "bot-6", AK) # bot-6 dies at t=2
	assert_false(mc.is_alive("local"), "local dead before wave")
	assert_false(mc.is_alive("bot-6"), "bot-6 dead before wave")
	_step(mc, 2.9) # t=4.9, wave at 5 not reached
	assert_false(mc.is_alive("local"), "still dead just before wave")
	_step(mc, 0.2) # t=5.1, wave fired
	assert_true(mc.is_alive("local"), "local back on the wave")
	assert_true(mc.is_alive("bot-6"), "bot-6 back on the SAME wave")
	assert_true(mc.is_spawn_protected("local"), "spawn protection on wave respawn")

func test_hardpoint_and_ffa_keep_flat_respawn() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.HARDPOINT)
	mc.record_kill("bot-5", "local", AK)
	_step(mc, MatchController.RESPAWN_DELAY_SECS + 0.05)
	assert_true(mc.is_alive("local"), "hardpoint flat 3 s respawn unchanged")

# --- Domination --------------------------------------------------------

func test_dom_start_owners_a_home_b_neutral_c_enemy() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.DOMINATION)
	assert_eq(mc.dom_point_owner(0), 1, "A starts team 1")
	assert_eq(mc.dom_point_owner(1), 0, "B starts neutral")
	assert_eq(mc.dom_point_owner(2), 2, "C starts team 2")
	var state := mc.get_objective_state()
	assert_eq(state["points"].size(), 3, "HUD state carries A/B/C")
	assert_eq(state["points"][0]["letter"], "A", "point 0 is A")
	assert_eq(state["score_to_win"], MatchController.DOM_SCORE_TO_WIN, "target 150")

func test_dom_owned_points_score_each_tick() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.DOMINATION)
	_step(mc, MatchController.DOM_SCORE_TICK_SECS + 0.05)
	assert_eq(mc.team_score(1), 1, "A scores +1 per tick")
	assert_eq(mc.team_score(2), 1, "C scores +1 per tick")
	_step(mc, MatchController.DOM_SCORE_TICK_SECS)
	assert_eq(mc.team_score(1), 2, "second tick, second point")

func test_dom_capture_neutral_b_solo() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.DOMINATION)
	mc.set_player_position("local", MatchController.DOM_POINTS[1])
	watch_signals(mc)
	_step(mc, MatchController.DOM_CAPTURE_SECS - 0.5)
	assert_eq(mc.dom_point_owner(1), 0, "not yet captured before capture time")
	_step(mc, 1.0)
	assert_eq(mc.dom_point_owner(1), 1, "B captured by sole occupancy")
	assert_signal_emitted(mc, "point_owner_changed", "capture signalled")

func test_dom_neutralize_then_capture_enemy_point() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.DOMINATION)
	mc.set_player_position("local", MatchController.DOM_POINTS[2]) # C, enemy-owned
	_step(mc, MatchController.DOM_CAPTURE_SECS + 0.2)
	assert_eq(mc.dom_point_owner(2), 0, "C neutralised first (stops scoring)")
	_step(mc, MatchController.DOM_CAPTURE_SECS + 0.2)
	assert_eq(mc.dom_point_owner(2), 1, "then captured outright")

func test_dom_contested_point_meter_frozen() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.DOMINATION)
	mc.set_player_position("local", MatchController.DOM_POINTS[1])
	mc.set_player_position("bot-5", MatchController.DOM_POINTS[1] + Vector3(1, 0, 0))
	_step(mc, MatchController.DOM_CAPTURE_SECS + 1.0)
	assert_eq(mc.dom_point_owner(1), 0, "contested B never captures")
	assert_true(bool(mc.dom_points[1]["contested"]), "point reads contested")
	assert_almost_eq(float(mc.dom_points[1]["meter"]), 0.0, 0.001, "meter frozen at 0")

func test_dom_extra_capturer_speeds_capture() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.DOMINATION)
	mc.set_player_position("local", MatchController.DOM_POINTS[1])
	mc.set_player_position("bot-1", MatchController.DOM_POINTS[1] + Vector3(1, 0, 0))
	# 2 capturers = 1.5x rate: capture in ~3.34 s, before solo 5 s.
	_step(mc, 3.6)
	assert_eq(mc.dom_point_owner(1), 1, "two capturers take B faster than solo")

func test_dom_first_to_150_wins() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.DOMINATION)
	mc.team_scores[1] = MatchController.DOM_SCORE_TO_WIN - 1
	_step(mc, MatchController.DOM_SCORE_TICK_SECS + 0.05) # A ticks the winner
	assert_eq(mc.state, MatchController.MatchState.ENDED, "150 ends the match")
	assert_eq(mc.winner_id, "team1", "team 1 wins")
	assert_eq(mc.end_reason, "score_limit", "reason score_limit")

func test_dom_kills_do_not_score_team_points() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.DOMINATION)
	assert_true(mc.record_kill("local", "bot-5", AK), "kill counts personally")
	assert_eq(mc.team_score(1), 0, "but Domination points come from flags")

# --- Bots play objectives ----------------------------------------------

func test_bot_objective_points_spread_over_unowned_flags() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.DOMINATION)
	# Team 1 bots (bot-1..4): attack B/C, spread by rank, never A
	# (already owned) while flags remain to take.
	var targets := {}
	for i in range(1, 5):
		var pt := mc.bot_objective_point("bot-%d" % i)
		assert_ne(pt, MatchController.DOM_POINTS[0],
			"bot-%d does not stack owned A" % i)
		targets[pt] = true
	assert_eq(targets.size(), 2, "team spread over both attack flags")
	# All flags owned -> defend spread.
	mc.dom_points[1]["owner"] = 1
	mc.dom_points[2]["owner"] = 1
	var defend := {}
	for i in range(1, 5):
		defend[mc.bot_objective_point("bot-%d" % i)] = true
	assert_true(defend.size() >= 2, "defence spreads over owned flags")

func test_bot_objective_tdm_pushes_mid_hardpoint_hill() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.TDM)
	assert_eq(mc.bot_objective_point("bot-1"), Vector3.ZERO, "TDM bots push centre")
	var mc2 := MatchController.new()
	_start(mc2, MatchController.GameMode.HARDPOINT)
	assert_eq(mc2.bot_objective_point("bot-1"), mc2.hill_position(),
		"Hardpoint bots still take the hill")
	mc2.free()

# --- LAN replication -----------------------------------------------------

func test_snapshot_carries_dom_points_wave_clock_and_mode() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.DOMINATION)
	_step(mc, 3.0)
	mc.set_player_position("local", MatchController.DOM_POINTS[1])
	_step(mc, 2.0) # partial B capture meter
	mc.team_scores[1] = 33
	var snap := mc.get_snapshot()
	var client := MatchController.new()
	client.objective_authoritative = false
	client.apply_snapshot(MatchController.remap_snapshot_for_client(snap, 7, "YOU"))
	assert_true(client.is_domination(), "client learns Domination")
	assert_eq(client.team_score(1), 33, "score synced")
	assert_eq(client.dom_point_owner(0), 1, "A owner synced")
	assert_eq(client.dom_point_owner(2), 2, "C owner synced")
	assert_almost_eq(float(client.dom_points[1]["meter"]),
		float(mc.dom_points[1]["meter"]), 0.001, "capture meter synced")
	assert_almost_eq(client.respawn_wave_in(), mc.respawn_wave_in(), 0.001,
		"wave clock synced")
	# Non-authoritative client never captures/scores its own copy.
	client.set_player_position("local", MatchController.DOM_POINTS[1])
	var before := client.team_score(1)
	for i in range(60):
		client._process(0.1)
	assert_eq(client.team_score(1), before, "client does not tick scoring")
	assert_eq(client.dom_point_owner(1), 0, "client does not capture locally")
	client.free()

func test_snapshot_tdm_team_winner_perspective_free() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.TDM)
	mc.team_scores[1] = MatchController.TDM_SCORE_TO_WIN - 1
	mc.record_kill("local", "bot-5", AK)
	var client := MatchController.new()
	client.apply_snapshot(MatchController.remap_snapshot_for_client(
		mc.get_snapshot(), 7, "YOU"))
	assert_eq(client.winner_id, "team1", "team winner survives remap")
	assert_eq(client.winner_name, "TEAM 1", "losing client not shown YOU WIN")
	client.free()

# --- HUD + menu ------------------------------------------------------------

func test_hud_objective_text_tdm_and_dom() -> void:
	var ui := TouchUI.new()
	add_child_autofree(ui)
	await wait_frames(2)
	var mc := _make()
	_start(mc, MatchController.GameMode.TDM)
	mc.team_scores[1] = 12
	mc.team_scores[2] = 9
	ui.set_objective(mc.get_objective_state(), 1)
	assert_string_contains(ui.objective_text(), "TDM 12—9", "TDM score in HUD")
	assert_string_contains(ui.objective_text(), "WAVE", "wave countdown in HUD")
	var mc2 := MatchController.new()
	_start(mc2, MatchController.GameMode.DOMINATION)
	ui.set_objective(mc2.get_objective_state(), 1)
	assert_string_contains(ui.objective_text(), "[A]", "owned A chip")
	assert_string_contains(ui.objective_text(), "(C)", "enemy C chip")
	mc2.free()

func test_menu_game_mode_grid_tdm_domination() -> void:
	var m := MenuController.new()
	add_child_autofree(m)
	await wait_frames(3)
	assert_not_null(m.find_child("GameModeTdm", true, false), "TDM card exists")
	assert_not_null(m.find_child("GameModeDomination", true, false),
		"Domination card exists")
	m.select_game_mode(MatchController.GameMode.DOMINATION)
	assert_eq(m.selected_game_mode, MatchController.GameMode.DOMINATION,
		"domination selected")
	var info := m.find_child("HardpointInfo", true, false) as Label
	assert_true(info.visible, "5v5 info replaces stepper")
	assert_string_contains(info.text, "CAPTURE A B C", "domination info text")
	var minus := m.find_child("BotCountMinus", true, false) as Button
	assert_false(minus.visible, "stepper hidden in domination")
	m.select_game_mode(MatchController.GameMode.TDM)
	assert_string_contains(info.text, "FIRST TO 40", "tdm info text")
	m.select_game_mode(MatchController.GameMode.FFA)
	assert_true(minus.visible, "stepper back in FFA")

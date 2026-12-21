## Kill Confirmed + Gun Game mode tests (BO6 wave 3, 2026-12-21).
## Controller driven off-tree with manual _process steps, same
## deterministic pattern as test_tdm_domination_mode.gd.
extends GutTest

const AK := WeaponDefs.WeaponKind.AK
const KNIFE := WeaponDefs.WeaponKind.KNIFE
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

# --- Kill Confirmed ----------------------------------------------------

func test_kc_solo_is_5v5_and_kill_drops_tag_without_scoring() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.KILL_CONFIRMED)
	assert_eq(mc.player_count(), 10, "5v5 = 10 combatants")
	assert_eq(mc.get_team("local"), 1, "local team 1")
	mc.set_player_position("bot-5", Vector3(4, 0, -2))
	watch_signals(mc)
	assert_true(mc.record_kill("local", "bot-5", AK), "enemy kill counts")
	assert_eq(mc.team_score(1), 0, "kill alone scores nothing in KC")
	assert_eq(mc.kc_tags.size(), 1, "tag dropped")
	assert_eq(int(mc.kc_tags[0]["team"]), 2, "tag carries victim team")
	assert_eq(mc.kc_tags[0]["position"], Vector3(4, 0, -2),
		"tag where the victim fell")
	assert_signal_emitted(mc, "tag_dropped", "drop signalled")

func test_kc_enemy_pickup_confirms_and_scores() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.KILL_CONFIRMED)
	mc.set_player_position("bot-5", Vector3(4, 0, -2))
	mc.record_kill("local", "bot-5", AK)
	mc.set_player_position("local", Vector3(4.5, 0, -2))
	watch_signals(mc)
	_step(mc, 0.1)
	assert_eq(mc.team_score(1), 1, "confirm = +1 team point")
	assert_eq(mc.kc_tags.size(), 0, "tag consumed")
	assert_signal_emitted(mc, "tag_collected", "collect signalled")
	var rows := mc.get_standings()
	assert_eq(rows[0]["id"], "local", "confirmer tops KC standings")
	assert_eq(int(rows[0]["confirms"]), 1, "confirm on the record")

func test_kc_teammate_pickup_denies_without_scoring() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.KILL_CONFIRMED)
	mc.set_player_position("bot-1", Vector3(-6, 0, 3))
	mc.record_kill("bot-5", "bot-1", AK) # ally dies, team-1 tag drops
	assert_eq(mc.kc_tags.size(), 1, "tag dropped")
	mc.set_player_position("local", Vector3(-6, 0, 3.4))
	_step(mc, 0.1)
	assert_eq(mc.team_score(1), 0, "deny scores no point")
	assert_eq(mc.team_score(2), 0, "enemy gets nothing either")
	assert_eq(mc.kc_tags.size(), 0, "tag recovered")
	assert_eq(int(mc.get_standings()[0]["denies"]) +
		int(mc.get_standings()[1]["denies"]), 1, "deny on a record")

func test_kc_tag_expires_and_suicide_still_drops_tag() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.KILL_CONFIRMED)
	mc.set_player_position("local", Vector3(10, 0, 0))
	assert_true(mc.record_death("local", AK, "local"), "suicide death counts")
	assert_eq(mc.kc_tags.size(), 1, "suicide still drops a tag")
	_step(mc, MatchController.KC_TAG_LIFETIME_SECS + 0.2)
	assert_eq(mc.kc_tags.size(), 0, "stale tag despawned")
	assert_eq(int(mc.get_objective_state()["tag_count"]), 0,
		"HUD state agrees")

func test_kc_first_to_60_confirms_wins() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.KILL_CONFIRMED)
	mc.team_scores[1] = MatchController.KC_SCORE_TO_WIN - 1
	mc.set_player_position("bot-5", Vector3.ZERO)
	mc.record_kill("local", "bot-5", AK)
	mc.set_player_position("local", Vector3(0.5, 0, 0))
	_step(mc, 0.1)
	assert_eq(mc.state, MatchController.MatchState.ENDED, "60 ends it")
	assert_eq(mc.winner_id, "team1", "team 1 wins")
	assert_eq(mc.end_reason, "score_limit", "reason score_limit")

func test_kc_friendly_fire_rejected_and_wave_respawn() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.KILL_CONFIRMED)
	assert_false(mc.record_kill("local", "bot-1", AK),
		"teammate kill rejected")
	assert_eq(mc.kc_tags.size(), 0, "no tag for friendly fire")
	assert_true(mc.uses_respawn_waves(), "KC respawns in waves")
	_step(mc, 1.0)
	mc.record_kill("bot-5", "local", AK)
	_step(mc, 3.9)
	assert_false(mc.is_alive("local"), "dead before the wave")
	_step(mc, 0.2)
	assert_true(mc.is_alive("local"), "back on the wave")

func test_kc_bot_objective_is_nearest_tag_else_mid() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.KILL_CONFIRMED)
	assert_eq(mc.bot_objective_point("bot-1"), Vector3.ZERO,
		"no tags: push mid")
	mc.set_player_position("bot-5", Vector3(12, 0, 0))
	mc.record_kill("local", "bot-5", AK)
	mc.set_player_position("bot-6", Vector3(-12, 0, 0))
	mc.record_kill("local", "bot-6", AK)
	mc.set_player_position("bot-1", Vector3(10, 0, 0))
	assert_eq(mc.bot_objective_point("bot-1"), Vector3(12, 0, 0),
		"bot plays the nearest tag")

func test_kc_snapshot_tags_and_client_never_collects() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.KILL_CONFIRMED)
	mc.set_player_position("bot-5", Vector3(4, 0, -2))
	mc.record_kill("local", "bot-5", AK)
	mc.team_scores[1] = 7
	var client := MatchController.new()
	client.objective_authoritative = false
	client.apply_snapshot(MatchController.remap_snapshot_for_client(
		mc.get_snapshot(), 7, "YOU"))
	assert_true(client.is_kill_confirmed(), "client learns KC")
	assert_eq(client.team_score(1), 7, "score synced")
	assert_eq(client.kc_tags.size(), 1, "tag synced")
	assert_eq(client.kc_tags[0]["position"], Vector3(4, 0, -2),
		"tag position synced")
	client.set_player_position("local", Vector3(4, 0, -2))
	for i in range(10):
		client._process(0.1)
	assert_eq(client.team_score(1), 7, "client never collects its copy")
	assert_eq(client.kc_tags.size(), 1, "client tag waits for host")
	client.free()

# --- Gun Game ------------------------------------------------------------

func test_gg_ladder_is_17_guns_plus_knife_rung() -> void:
	assert_eq(MatchController.gg_ladder_size(), 18, "18 rungs")
	var seen := {}
	for kind in MatchController.GG_LADDER:
		assert_false(seen.has(kind), "rung %d unique" % kind)
		seen[kind] = true
		if kind != KNIFE:
			assert_true(GunData.GUN_PATHS.has(kind),
				"rung %d is a real shipped gun" % kind)
	assert_eq(MatchController.GG_LADDER[17], KNIFE, "knife is the final rung")
	assert_eq(MatchController.gg_weapon_name(KNIFE), "KNIFE", "knife named")

func test_gg_roster_ffa_family_and_rung_kill_levels_up() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.GUN_GAME)
	assert_eq(mc.player_count(), 5, "FFA filler: host + 4 bots")
	assert_false(mc.is_team_mode(), "Gun Game has no teams")
	assert_eq(mc.get_team("local"), 0, "local teamless")
	var rung0 := mc.gg_weapon_of("local")
	watch_signals(mc)
	assert_true(mc.record_kill("local", "bot-1", rung0), "rung kill counts")
	assert_eq(mc.gg_level_of("local"), 1, "levelled up")
	assert_eq(mc.gg_weapon_of("local"), MatchController.GG_LADDER[1],
		"next rung gun")
	assert_signal_emitted(mc, "gg_level_changed", "level signalled")

func test_gg_off_rung_and_grenade_kills_do_not_climb() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.GUN_GAME)
	assert_true(mc.record_kill("local", "bot-1", AK),
		"off-rung kill still counts personally")
	assert_eq(mc.gg_level_of("local"), 0, "but does not climb")
	_step(mc, MatchController.RESPAWN_DELAY_SECS + 0.1)
	assert_true(mc.record_kill("local", "bot-1",
		WeaponDefs.WeaponKind.GRENADE), "grenade kill counts")
	assert_eq(mc.gg_level_of("local"), 0, "grenade never climbs")

func test_gg_knife_kill_demotes_victim_killer_stays() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.GUN_GAME)
	mc._set_gg_level("bot-1", 5)
	assert_true(mc.record_kill("local", "bot-1", KNIFE), "knife kill counts")
	assert_eq(mc.gg_level_of("bot-1"), 4, "victim demoted a rung")
	assert_eq(mc.gg_level_of("local"), 0, "killer does not advance")
	assert_eq(mc.state, MatchController.MatchState.PLAYING,
		"early knife kill does not end the match")

func test_gg_suicide_demotes_with_floor() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.GUN_GAME)
	mc._set_gg_level("local", 3)
	assert_true(mc.record_death("local", AK, "local"), "suicide counts")
	assert_eq(mc.gg_level_of("local"), 2, "suicide demotes")
	_step(mc, MatchController.RESPAWN_DELAY_SECS + 0.1)
	mc._set_gg_level("local", 0)
	mc.record_death("local", AK, "local")
	assert_eq(mc.gg_level_of("local"), 0, "demotion floors at rung 0")

func test_gg_final_knife_kill_wins() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.GUN_GAME)
	mc._set_gg_level("local", MatchController.gg_ladder_size() - 1)
	assert_eq(mc.gg_weapon_of("local"), KNIFE, "on the knife rung")
	assert_true(mc.record_kill("local", "bot-1", KNIFE), "final knife kill")
	assert_eq(mc.state, MatchController.MatchState.ENDED, "match over")
	assert_eq(mc.winner_id, "local", "ladder completer wins")
	assert_eq(mc.end_reason, "ladder_complete", "reason ladder_complete")

func test_gg_time_up_highest_rung_wins_and_no_ffa_kill_limit() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.GUN_GAME)
	for i in range(MatchController.KILLS_TO_WIN):
		var victim := "bot-%d" % (1 + (i % 4))
		mc.record_kill("local", victim, mc.gg_weapon_of("local"))
		_step(mc, MatchController.RESPAWN_DELAY_SECS + 0.1)
	assert_eq(mc.get_kills("local"), MatchController.KILLS_TO_WIN,
		"10 personal kills")
	assert_eq(mc.state, MatchController.MatchState.PLAYING,
		"FFA kill limit does not end Gun Game")
	assert_eq(mc.gg_level_of("local"), MatchController.KILLS_TO_WIN,
		"every rung kill climbed")
	mc._set_gg_level("bot-2", 12)
	_step(mc, MatchController.MATCH_LENGTH_SECS)
	assert_eq(mc.winner_id, "bot-2", "highest rung at time-up wins")
	assert_eq(mc.get_standings()[0]["id"], "bot-2",
		"standings sorted by rung")

func test_gg_snapshot_carries_levels() -> void:
	var mc := _make()
	_start(mc, MatchController.GameMode.GUN_GAME)
	mc._set_gg_level("local", 6)
	mc._set_gg_level("bot-1", 9)
	var client := MatchController.new()
	client.objective_authoritative = false
	client.apply_snapshot(MatchController.remap_snapshot_for_client(
		mc.get_snapshot(), 7, "YOU"))
	assert_true(client.is_gun_game(), "client learns Gun Game")
	assert_eq(client.gg_level_of("1"), 6, "host rung synced (remapped)")
	assert_eq(client.gg_level_of("bot-1"), 9, "bot rung synced")
	assert_eq(client.gg_leader_id(), "bot-1", "leader from snapshot")
	client.free()

func test_gg_combat_force_equip_and_weapon_lock() -> void:
	var combat := PlayerCombat.new()
	add_child_autofree(combat)
	combat.weapon_locked = true
	combat.force_equip(MatchController.GG_LADDER[5])
	assert_eq(combat.current_weapon, MatchController.GG_LADDER[5],
		"rung gun equipped")
	assert_eq(combat.previous_weapon, MatchController.GG_LADDER[5],
		"no secondary to swap to")
	assert_true(combat.ammo_in_mag > 0, "full mag on equip")
	combat.swap_weapon()
	assert_eq(combat.current_weapon, MatchController.GG_LADDER[5],
		"swap locked out")
	assert_eq(combat.pickup_weapon(AK, 30, 90), {},
		"ground pickup locked out")
	combat.force_equip(KNIFE)
	assert_eq(combat.current_weapon, KNIFE, "knife rung equipped")
	assert_eq(combat.ammo_in_mag, 0, "knife has no mag")

# --- HUD + menu + rewards -------------------------------------------------

func test_hud_objective_text_kc_and_gg() -> void:
	var ui := TouchUI.new()
	add_child_autofree(ui)
	await wait_frames(2)
	var mc := _make()
	_start(mc, MatchController.GameMode.KILL_CONFIRMED)
	mc.team_scores[1] = 12
	mc.team_scores[2] = 9
	mc.set_player_position("bot-5", Vector3.ZERO)
	mc.record_kill("local", "bot-5", AK)
	ui.set_objective(mc.get_objective_state(), 1)
	assert_string_contains(ui.objective_text(), "KC 12—9", "KC score in HUD")
	assert_string_contains(ui.objective_text(), "TAGS 1", "live tags in HUD")
	var mc2 := MatchController.new()
	_start(mc2, MatchController.GameMode.GUN_GAME)
	mc2._set_gg_level("local", 6)
	mc2._set_gg_level("bot-1", 9)
	ui.set_objective(mc2.get_objective_state(), 1)
	assert_string_contains(ui.objective_text(), "GG 7/18", "rung in HUD")
	assert_string_contains(ui.objective_text(), "BOT-1 10",
		"leader in HUD")
	mc2.free()

func test_menu_grid_six_modes_no_overlap() -> void:
	var m := MenuController.new()
	add_child_autofree(m)
	await wait_frames(3)
	var names := ["GameModeFfa", "GameModeTdm", "GameModeKillConfirmed",
		"GameModeHardpoint", "GameModeDomination", "GameModeGunGame"]
	var rects: Array[Rect2] = []
	for node_name in names:
		var card := m.find_child(node_name, true, false) as Button
		assert_not_null(card, "%s card exists" % node_name)
		rects.append(Rect2(card.position, card.size))
	for i in range(rects.size()):
		for j in range(i + 1, rects.size()):
			assert_false(rects[i].intersects(rects[j]),
				"cards %d/%d do not overlap" % [i, j])
	var loadout := m.find_child("LoadoutButton", true, false) as Button
	assert_not_null(loadout, "loadout card exists")
	for r in rects:
		assert_true(r.position.y + r.size.y <= loadout.position.y + 1.0,
			"grid clears the loadout card")
	m.select_game_mode(MatchController.GameMode.KILL_CONFIRMED)
	var info := m.find_child("HardpointInfo", true, false) as Label
	assert_true(info.visible, "KC 5v5 info replaces stepper")
	assert_string_contains(info.text, "COLLECT TAGS", "KC info text")
	m.select_game_mode(MatchController.GameMode.GUN_GAME)
	assert_eq(m.selected_game_mode, MatchController.GameMode.GUN_GAME,
		"gun game selected")
	var minus := m.find_child("BotCountMinus", true, false) as Button
	assert_true(minus.visible, "stepper back for Gun Game (FFA family)")
	assert_false(info.visible, "team info hidden in Gun Game")

func test_rewards_tag_and_level_hooks() -> void:
	var rewards := RewardLayer.new()
	add_child_autofree(rewards)
	watch_signals(rewards)
	rewards.on_tag_collected(true)
	assert_true(rewards.medals_earned.has("kill_confirmed"),
		"confirm medal earned")
	rewards.on_tag_collected(false)
	assert_true(rewards.medals_earned.has("tag_denied"),
		"deny medal earned")
	rewards.on_gg_level_changed(6, 18, "MP5", false)
	assert_signal_emitted(rewards, "announcer", "level-up announced")
	rewards.on_gg_level_changed(5, 18, "CLASSIC SMG", true)
	assert_signal_emitted(rewards, "announcer", "demotion announced")

func test_announcer_mode_motifs_exist() -> void:
	var am := TryHardsAudioManager.new()
	add_child_autofree(am)
	am.reset_announcer_match()
	assert_true(am.play_announcer("kill_confirmed", 1000), "confirm motif")
	assert_true(am.play_announcer("level_up", 5000), "level-up motif")
	assert_true(am.play_announcer("demoted", 9000), "demoted motif")
	assert_true(am.play_announcer("tag_denied", 13000), "deny motif")

func test_kill_tag_visual_colours_by_relation() -> void:
	var tag := KillTag.new()
	add_child_autofree(tag)
	await wait_frames(2)
	tag.set_tag({"id": 3, "team": 2, "position": Vector3(2, 0, 2)}, 1)
	assert_true(tag.visible, "enemy tag visible")
	assert_eq(tag.tag_id, 3, "tag id carried")
	var gem := tag.find_child("TagDiamond", true, false) as Node3D
	assert_not_null(gem, "diamond built")
	tag.hide_tag()
	assert_false(tag.visible, "hidden on collect/expire")

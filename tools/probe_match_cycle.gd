## Match-cycle probe (Play stream) — headless proof of a full match.
##
## Run:
##   godot --headless -s tools/probe_match_cycle.gd --path .
##
## Drives MatchController through a whole match with NO scene tree:
## start -> kill registers -> death -> respawn after the delay ->
## score updates -> a win triggers -> match-end standings exist.
## Prints [MATCH] lines; exits 0 on success, 1 on any failed check.
extends SceneTree

var _failures := 0

func _check(cond: bool, label: String) -> void:
	if cond:
		print("[MATCH] PASS: %s" % label)
	else:
		_failures += 1
		print("[MATCH] FAIL: %s" % label)

func _step(mc: MatchController, secs: float) -> void:
	var remaining := secs
	while remaining > 0.0:
		var dt := minf(remaining, 0.1)
		mc._process(dt)
		remaining -= dt

func _init() -> void:
	print("[MATCH] --- Try Hards match-cycle probe (Play stream) ---")
	var mc := MatchController.new()
	mc.kill_feed.connect(func(killer: String, victim: String, weapon: String, kb: bool, vb: bool) -> void:
		print("[MATCH] KILL FEED: %s -> %s [%s] (killer_bot=%s victim_bot=%s)" % [killer, victim, weapon, kb, vb]))
	mc.match_ended.connect(func(winner_id: String, winner_name: String, reason: String) -> void:
		print("[MATCH] MATCH ENDED: winner=%s (%s) reason=%s" % [winner_name, winner_id, reason]))
	mc.respawn_ready.connect(func(p_id: String, spawn: Vector3) -> void:
		print("[MATCH] RESPAWN READY: %s at %s" % [p_id, spawn]))

	# 1. Match starts (solo host + bot filler).
	_check(mc.state == MatchController.MatchState.LOBBY, "starts in LOBBY")
	mc.add_local_player("YOU")
	mc.start_match(60.0) # short match for the probe; shipped length is 300 s.
	_check(mc.state == MatchController.MatchState.PLAYING, "match starts -> PLAYING")
	_check(mc.bot_count() == 4, "solo match fills 4 bots (BOT-1..BOT-4)")
	_check(mc.time_left == 60.0, "timer is 60 s for this probe")

	# 2. A kill registers: YOU shoot BOT-1 (AK, 34 dmg a hit in the
	# real game — here the controller records the kill itself).
	_check(mc.record_kill("local", "bot-1", WeaponDefs.WeaponKind.AK), "kill registers")
	_check(mc.get_kills("local") == 1, "score updates: YOU 1 kill")
	_check(mc.get_deaths("bot-1") == 1, "score updates: BOT-1 1 death")
	_check(not mc.is_alive("bot-1"), "death: BOT-1 is dead")
	_check(mc.get_kill_feed().size() == 1, "kill feed has 1 entry")

	# 3. Respawn after the delay (+ spawn protection).
	_step(mc, MatchController.RESPAWN_DELAY_SECS - 0.5)
	_check(not mc.is_alive("bot-1"), "still dead before the 3 s respawn delay")
	_step(mc, 0.6)
	_check(mc.is_alive("bot-1"), "respawned after the delay")
	_check(mc.is_spawn_protected("bot-1"), "spawn protection active after respawn")
	_check(mc.get_health("bot-1") == GameConfig.MAX_HEALTH, "respawn refills health to 100")

	# 4. A bot kills the player (damage reported, then death).
	mc.record_damage("local", "bot-2", 5.0, WeaponDefs.WeaponKind.AK)
	_check(mc.record_death("local", WeaponDefs.WeaponKind.AK), "player death records")
	_check(mc.get_kills("bot-2") == 1, "bot kill credited via last-attacker attribution")
	_check(mc.get_deaths("local") == 1, "player death counted")

	# 5. Human joins -> a bot steps aside; leaves -> bots refill.
	mc.on_human_joined("peer-1", "ACE")
	_check(mc.bot_count() == 3, "human join removes one bot (4 -> 3)")
	mc.on_human_left("peer-1")
	_check(mc.bot_count() == 4, "human leave refills bots (3 -> 4)")

	# 6. Win: first to 10 kills. YOU have 1; add 9 more.
	for i in range(9):
		mc.record_kill("local", "bot-1", WeaponDefs.WeaponKind.AK)
		_step(mc, MatchController.RESPAWN_DELAY_SECS + 0.1)
	_check(mc.state == MatchController.MatchState.ENDED, "10th kill ends the match")
	_check(mc.winner_id == "local", "winner is YOU")
	_check(mc.end_reason == "kill_limit", "win reason is kill_limit")

	# 7. Match-end standings exist.
	var standings := mc.get_standings()
	_check(standings.size() == 5, "standings list all 5 combatants")
	_check(String(standings[0]["id"]) == "local" and int(standings[0]["kills"]) == 10,
		"standings leader is YOU with 10 kills")
	print("[MATCH] STANDINGS:")
	for s in standings:
		print("[MATCH]   %s  kills=%d deaths=%d bot=%s" % [s["name"], s["kills"], s["deaths"], s["is_bot"]])

	# 8. Play Again restarts; Home returns to lobby.
	mc.play_again()
	_check(mc.state == MatchController.MatchState.PLAYING, "play again restarts the match")
	_check(mc.get_kills("local") == 0, "play again resets scores")
	mc.quit_to_home()
	_check(mc.state == MatchController.MatchState.LOBBY, "home returns to LOBBY")

	print("[MATCH] --- probe %s (%d failures) ---" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)

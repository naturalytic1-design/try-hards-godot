## MatchController — the PvP match rules for Try Hards (Play stream).
##
## The match state machine: LOBBY -> PLAYING -> ENDED.
## Owns: the match timer, per-player kills/deaths, death + respawn
## (delay + spawn protection + a spread-out spawn point), the win
## condition (first to 10 kills, else most kills at time-up), the kill
## feed data, the bot filler, and the final standings.
##
## What it does NOT own (other streams / existing code):
## - Health and damage live in PlayerCombat / BotController
##   (apply_damage, hit_confirmed). This controller only OBSERVES
##   deaths and ATTRIBUTES kills; it never rewrites the damage path.
## - The hitmarker lives in TouchUI (_on_hit_confirmed, fed by
##   PlayerCombat.hit_confirmed). Nothing to add here.
## - Replication lives with the Net stream (see "FOR NET" below).
## - Spawn points live with the Map stream (see "FOR MAP" below).
## - Rendering lives with the UI stream (see "FOR UI" below).
##
## ------------------------------------------------------------------
## INTEGRATION — what the rebuild lead wires in main.gd (this file
## is deliberately NOT wired in yet: main.gd is not a Play file).
##
##   var match_controller := MatchController.new()
##   match_controller.name = "MatchController"
##   add_child(match_controller)
##   # Local player (solo practice): the host is always "local".
##   match_controller.add_local_player("YOU")
##   # Human peers (Net stream): on peer join/leave call
##   #   match_controller.on_human_joined(peer_id, peer_name)
##   #   match_controller.on_human_left(peer_id)
##   # Bots are roster entries only — the spawner still creates the
##   # bodies. Listen for bots_needed_changed(count) and spawn /
##   # remove BotSpawner bots to match (see "BOT FILLER" below).
##   # On PLAY (MenuController.on_play_pressed, after the state flip):
##   #   match_controller.start_match()
##   # On match end, UI shows get_standings(); PLAY AGAIN calls
##   #   match_controller.play_again()
##   # and MENU calls match_controller.quit_to_home().
##
## Death / kill attribution (the damage path reports INTO here):
##   # Player kills a bot (or a player): PlayerCombat.hit_confirmed
##   # fires with killed=true on the SHOOTER's combat. The lead wires
##   # it with the victim known at the call site — see "ATTRIBUTION
##   # GAP" below; until that hook lands, the working path is:
##   #   combat.hit_confirmed.connect(func(_dmg, _hs, killed):
##   #       if killed: match_controller.record_kill("local", <victim_id>, combat.current_weapon))
##   # A bot kills the player: BotController._try_shoot calls
##   # target_combat.apply_damage directly, so the controller learns
##   # it from the victim side:
##   #   combat.died.connect(func():
##   #       match_controller.record_death("local", WeaponDefs.WeaponKind.AK))
##   # record_death credits the kill to the last attacker recorded
##   # via record_damage (see below) — so bot fire must ALSO report:
##   #   in BotController._try_shoot, before apply_damage, add ONE line:
##   #   match_controller.record_damage("local", my_bot_id, BOT_SHOT_DAMAGE, WeaponDefs.WeaponKind.AK)
##   # (bot_controller.gd is not a Play file — the lead adds that line,
##   # or the Anim/Map owner of bots does. Without it, bot kills of
##   # the player still count as deaths, but the killer is "WORLD".)
##   # Grenade / knife kills report the same way through
##   # PlayerCombat.hit_confirmed (killed=true) / register_grenade_hit.
##
## Respawn (the delay + protection NEED two small edits the lead
## makes in player_combat.gd — Play may not edit that file):
##   # 1. Respawn delay: PlayerCombat._respawn fires after
##   #    GameConfig.RESPAWN_DELAY_SECS (0 = instant, as shipped).
##   #    Add an exported var `respawn_delay_secs` defaulting to the
##   #    const, use it in _die(), and let MatchController set it:
##   #      combat.respawn_delay_secs = MatchController.RESPAWN_DELAY_SECS
##   #    Until then, MatchController still schedules the respawn
##   #    (respawn_ready) and the player respawns instantly — the
##   #    delay is a match-rule number this file owns, the enforcement
##   #    is one line in _die().
##   # 2. Spawn protection: PlayerCombat.apply_damage has no
##   #    invulnerability check. Add, at the top of apply_damage:
##   #      if match_controller != null and match_controller.is_spawn_protected("local"):
##   #          return false
##   #    (MatchController grants protection in _do_respawn and
##   #    tracks it in is_spawn_protected(); the same check belongs
##   #    in BotController.apply_damage for bots, keyed by bot id.)
##   # 3. Spread-out respawn point: PlayerCombat._respawn teleports
##   #    to ArenaBuilder.random_spawn(). After the respawned signal,
##   #    the lead moves the player to the controller's pick:
##   #      combat.respawned.connect(func():
##   #          movement.global_position = match_controller.pick_spawn_point(live_enemy_positions()))
##   #    (respawn_ready already carries that point — see below.)
##
## ------------------------------------------------------------------
## FOR NET — what must be replicated (authoritative on the host):
##   get_snapshot() -> Dictionary: { state, time_left, winner_id,
##     winner_name, end_reason, players: [{ id, name, is_bot, kills,
##     deaths, alive, health }] }. Send it on every score_changed /
##     match_ended, and on join (full state). Clients apply it with
##     apply_snapshot(d) and render from the same getters the UI uses.
##   Per-player replicated fields: id, name, is_bot, kills, deaths,
##   alive, health. Match fields: state, time_left, winner.
##   Events to forward (host -> all peers): kill_feed entries,
##   match_started, match_ended. The host is the ONLY writer of
##   score; a client never calls record_kill directly.
##
## FOR MAP — spawn points:
##   MatchController.spawn_points: Array[Vector3]. If empty it falls
##   back to ArenaBuilder.SPAWNS (the 8 current respawn points).
##   The Map stream's new map should EITHER keep ArenaBuilder.SPAWNS
##   up to date OR set match_controller.spawn_points to its own list
##   (same contract: flat, in-bounds, >= 4 m from cover). Ideal API:
##   ArenaPvP.get_spawn_points() -> Array[Vector3]; the lead assigns
##   its result to spawn_points at match start. pick_spawn_point()
##   picks the point FARTHEST from live enemies (spread-out), so a
##   player never respawns on top of their killer.
##
## FOR UI — what to render, and the exact signal / function:
##   Kill feed: signal kill_feed(killer_name, victim_name,
##     weapon_name, killer_is_bot, victim_is_bot). The UI appends one
##     row per emission ("KILLER  [WEAPON]  VICTIM", bot names already
##     read "BOT-1"). get_kill_feed() returns the last 5 entries as
##     Dictionaries { killer_name, victim_name, weapon_name,
##     killer_is_bot, victim_is_bot } for a late-joining render.
##   Score: signal score_changed(player_id, kills, deaths) — the HUD
##     kills label follows it; get_standings() is the match-end table.
##   Timer: signal time_changed(secs_left: float) — same M:SS format
##     the HUD already uses (TouchUI.set_timer).
##   Match end: signal match_ended(winner_id, winner_name, reason)
##     with reason "kill_limit" or "time_up"; the results screen
##     reads get_standings() and the winner from it. PLAY AGAIN ->
##     play_again(); MENU -> quit_to_home().
##   Respawn: signal respawn_ready(player_id, spawn_point) — the
##     lead teleports the body there; signal player_respawned(id)
##     is the UI cue (respawn banner / health refill).
##
## BOT FILLER RULE (chosen, documented):
##   Target total combatants = 5 (the host + 4). Bots fill the gap:
##   bots = max(0, 5 - human_count). Solo host -> 4 bots (BOT-1..4,
##   the current practice count, unchanged). Each human who joins
##   removes ONE bot (highest-numbered first); when the last human
##   leaves, bots refill back to 4. Training Ground overrides the
##   filler with the lobby bot-count stepper (Patrick 2026-12-19):
##   set_bot_count_override(0..20) pins the bot count for solo
##   training; -1 restores the filler rule (LAN). Bots are labelled:
##   name "BOT-1".."BOT-4", is_bot = true, and the kill feed shows
##   the BOT- prefix. Bots never count toward the win on their own
##   beyond their kills — a bot CAN win a solo-practice match on
##   kills (it is a filler opponent, and the standings say BOT-1).
class_name MatchController
extends Node

enum MatchState { LOBBY, PLAYING, ENDED }
## Game modes (BO6/CODM audit 2026-12-21): FFA is the shipped
## Training/LAN deathmatch (first to 10 kills). HARDPOINT is the
## CODM objective mode: 5v5 teams, one rotating hill, sole
## occupancy scores 1 pt/s, first team to 150 (or higher score at
## time-up) wins. Friendly fire is off in HARDPOINT.
enum GameMode { FFA, HARDPOINT }

## Match rules (the numbers the task pins down).
const MATCH_LENGTH_SECS := 300.0 # 5:00 — matches GameConfig.MATCH_LENGTH_SECS.
const KILLS_TO_WIN := 10 # first to 10 kills ends the match at once.
const RESPAWN_DELAY_SECS := 3.0 # "a few seconds" dead before respawn.
const SPAWN_PROTECTION_SECS := 3.0 # brief invulnerability after respawn.
const TOTAL_COMBATANTS_TARGET := 5 # host + 4 filler (solo = 4 bots).
const MAX_BOTS := 20 # Training stepper cap (Patrick 2026-12-19); LAN filler stays 4.
const KILL_FEED_MAX := 5 # entries kept for a late-joining UI render.
const DAMAGE_ATTRIBUTION_WINDOW_SECS := 5.0 # a death within 5 s of
# a hit is credited to that hit's attacker (record_damage -> record_death).
# --- Hardpoint (CODM numbers, tuned to the 56x36 m yard) ---
const HP_TEAM_SIZE := 5 # 5v5; bots fill empty slots on the host/solo.
const HP_SCORE_TO_WIN := 150 # CODM Hardpoint target.
const HP_HILL_SECS := 60.0 # hill rotates every 60 s (CODM).
const HP_HILL_RADIUS := 4.5 # capture radius (m, flat distance).
const HP_HILL_HEIGHT_TOL := 3.0 # roof above the centre tunnel does not count.
## Hill sequence on ArenaNeon, in rotation order: centre tunnel,
## then the four flank connectors (rotational pairs, neither base
## favoured). All five sit in open lane ground, clear of layout
## solids, reachable from both bases inside one rotation.
const HP_HILLS: Array[Vector3] = [
	Vector3(0.0, 0.0, 0.0), # 1 centre tunnel
	Vector3(-13.0, 0.0, -14.0), # 2 north-west flank
	Vector3(13.0, 0.0, 14.0), # 3 south-east flank
	Vector3(13.0, 0.0, -14.0), # 4 north-east flank
	Vector3(-13.0, 0.0, 14.0), # 5 south-west flank
]

signal match_started
signal match_ended(winner_id: String, winner_name: String, reason: String)
signal kill_feed(killer_name: String, victim_name: String, weapon_name: String, killer_is_bot: bool, victim_is_bot: bool)
signal score_changed(player_id: String, kills: int, deaths: int)
signal player_died(player_id: String)
signal player_respawned(player_id: String)
signal respawn_ready(player_id: String, spawn_point: Vector3)
signal time_changed(secs_left: float)
signal bots_needed_changed(count: int)
signal returned_home
## Hardpoint: a team scored (LAN host re-broadcasts the snapshot;
## HUD/zone read get_objective_state()).
signal team_score_changed(team: int, score: int)
signal hill_changed(hill_index: int)

var state: int = MatchState.LOBBY
var time_left := MATCH_LENGTH_SECS
var match_length_secs := MATCH_LENGTH_SECS
var bot_count_override := -1 # -1 = filler rule (LAN); 0..20 = lobby Training stepper pin (Patrick 2026-12-19)
var winner_id := ""
var winner_name := ""
var end_reason := "" # "kill_limit" | "time_up" | "" while playing.
var spawn_points: Array[Vector3] = [] # Map stream: set to the new map's
# spawn list; empty = fall back to ArenaBuilder.SPAWNS.
var game_mode: int = GameMode.FFA
## LAN clients apply the host snapshot; only the host (or solo)
## ticks hill scoring, or every peer would score its own copy.
var objective_authoritative := true
var team_scores: Array[int] = [0, 0, 0] # index by team (1/2); [0] unused.
var hill_index := 0
var hill_time_left := HP_HILL_SECS
var hill_holder := 0 # team currently scoring (sole occupancy), else 0.
var hill_contested := false # both teams on the hill: nobody scores.
var _hill_score_accum := 0.0 # fractional seconds toward the next point.

var _players: Dictionary = {} # id (String) -> record Dictionary.
var _order: Array[String] = [] # insertion order (host first) — the
# tiebreak order when kills AND deaths are equal at time-up.
var _kill_feed: Array[Dictionary] = []
var _elapsed := 0.0 # match clock, advanced only by _process while PLAYING.
var _last_timer_second := -1

## One roster record. health is REPORTED in (combat.health_changed ->
## set_health); the controller never damages anyone itself.
func _new_record(p_id: String, p_name: String, p_is_bot: bool) -> Dictionary:
	return {
		"id": p_id, "name": p_name, "is_bot": p_is_bot,
		"kills": 0, "deaths": 0, "alive": true,
		"health": GameConfig.MAX_HEALTH,
		"respawn_at": -1.0, "protection_until": -1.0,
		"last_attacker_id": "", "last_damage_at": -1.0,
		"last_kill_at": -1.0, "position": Vector3.ZERO,
		"position_valid": false, "team": 0, "objective_time": 0.0,
	}

# --- Roster ---------------------------------------------------------

func add_player(p_id: String, display_name: String, is_bot: bool) -> bool:
	if p_id == "" or _players.has(p_id):
		return false
	_players[p_id] = _new_record(p_id, display_name, is_bot)
	_order.append(p_id)
	return true

func remove_player(p_id: String) -> bool:
	if not _players.has(p_id):
		return false
	_players.erase(p_id)
	_order.erase(p_id)
	return true

func has_player(p_id: String) -> bool:
	return _players.has(p_id)

func player_count() -> int:
	return _players.size()

func human_count() -> int:
	var n := 0
	for p_id in _players:
		if not bool(_players[p_id]["is_bot"]):
			n += 1
	return n

func bot_count() -> int:
	var n := 0
	for p_id in _players:
		if bool(_players[p_id]["is_bot"]):
			n += 1
	return n

func get_player_name(p_id: String) -> String:
	if not _players.has(p_id):
		return ""
	return String(_players[p_id]["name"])

## Client-side snapshot remap (Net replication). The host's snapshot
## names the host "local" and every client str(peer_id) — but on a
## client "local" must stay the CLIENT itself, or the client's own
## kills/deaths (recorded as "local" by main.gd) would credit the
## host, and its own spawn protection would read the host's record.
## So swap the two ids: host "local" -> "1" (the host is always peer
## 1), and str(local_peer_id) -> "local". The winner id gets the same
## swap. The host's entry is renamed "HOST": the host calls itself
## "YOU", and copied verbatim a losing client would see "YOU WIN"
## (and its standings would list two "YOU"s). The client's own
## display name is preserved (the host calls it "Player N", the
## client calls itself "YOU"). Returns a deep copy; the host's
## snapshot is never mutated. Callers pass a peer id < 2 only when
## confused — then the snapshot is returned unchanged.
static func remap_snapshot_for_client(snapshot: Dictionary, local_peer_id: int, local_name: String = "") -> Dictionary:
	var out: Dictionary = snapshot.duplicate(true)
	if local_peer_id < 2:
		return out
	var mine := str(local_peer_id)
	var players: Array = out.get("players", [])
	for p in players:
		var pd: Dictionary = p
		var pid := String(pd.get("id", ""))
		if pid == "local":
			pd["id"] = "1"
			pd["name"] = "HOST"
		elif pid == mine:
			pd["id"] = "local"
			if local_name != "":
				pd["name"] = local_name
	var w := String(out.get("winner_id", ""))
	if w == "local":
		out["winner_id"] = "1"
	elif w == mine:
		out["winner_id"] = "local"
	# Winner name follows the winner id: look it up in the remapped
	# players, so the client sees the right banner (host wins ->
	# "HOST", client wins -> "YOU"). Without this the host's "YOU"
	# would be copied verbatim and a losing client shown "YOU WIN".
	if String(out.get("winner_id", "")) in ["team1", "team2"]:
		pass # Hardpoint team winner: name is perspective-free.
	elif String(out.get("winner_id", "")) != "":
		var winner_found := false
		for p in players:
			var pd2: Dictionary = p
			if String(pd2.get("id", "")) == String(out.get("winner_id", "")):
				out["winner_name"] = String(pd2.get("name", ""))
				winner_found = true
				break
		if not winner_found:
			out["winner_name"] = ""
	return out

func is_bot(p_id: String) -> bool:
	return _players.has(p_id) and bool(_players[p_id]["is_bot"])

func is_alive(p_id: String) -> bool:
	return _players.has(p_id) and bool(_players[p_id]["alive"])

## Who last damaged this player (reward layer REVENGE tracking).
func last_attacker_of(p_id: String) -> String:
	if not _players.has(p_id):
		return ""
	return String(_players[p_id].get("last_attacker_id", ""))

func get_kills(p_id: String) -> int:
	return int(_players[p_id]["kills"]) if _players.has(p_id) else 0

func get_deaths(p_id: String) -> int:
	return int(_players[p_id]["deaths"]) if _players.has(p_id) else 0

func get_team(p_id: String) -> int:
	return int(_players[p_id]["team"]) if _players.has(p_id) else 0

func team_count(team: int) -> int:
	var n := 0
	for p_id in _players:
		if int(_players[p_id]["team"]) == team:
			n += 1
	return n

func team_score(team: int) -> int:
	return team_scores[team] if team >= 1 and team <= 2 else 0

func is_hardpoint() -> bool:
	return game_mode == GameMode.HARDPOINT

## Select the mode for the next match (menu card). Safe in LOBBY /
## ENDED; mid-match switches are ignored so a stray tap cannot
## rewrite a running match's rules.
func set_game_mode(mode: int) -> void:
	if state == MatchState.PLAYING:
		return
	game_mode = mode

func hill_position() -> Vector3:
	return HP_HILLS[hill_index % HP_HILLS.size()]

func next_hill_position() -> Vector3:
	return HP_HILLS[(hill_index + 1) % HP_HILLS.size()]

## Everything the HUD + zone visual render, one dict.
func get_objective_state() -> Dictionary:
	return {"mode": game_mode, "team1_score": team_scores[1],
		"team2_score": team_scores[2], "score_to_win": HP_SCORE_TO_WIN,
		"hill_index": hill_index, "hill_count": HP_HILLS.size(),
		"hill_position": hill_position(),
		"next_hill_position": next_hill_position(),
		"hill_time_left": hill_time_left, "hill_holder": hill_holder,
		"hill_contested": hill_contested, "hill_radius": HP_HILL_RADIUS}

func get_health(p_id: String) -> float:
	return float(_players[p_id]["health"]) if _players.has(p_id) else 0.0

func set_health(p_id: String, hp: float) -> void:
	if _players.has(p_id):
		_players[p_id]["health"] = clampf(hp, 0.0, GameConfig.MAX_HEALTH)

## The lead feeds live body positions in (once per second is plenty)
## so pick_spawn_point can keep respawns away from live enemies.
func set_player_position(p_id: String, pos: Vector3) -> void:
	if _players.has(p_id):
		_players[p_id]["position"] = pos
		_players[p_id]["position_valid"] = true

func is_spawn_protected(p_id: String) -> bool:
	if not _players.has(p_id):
		return false
	return _elapsed < float(_players[p_id]["protection_until"])

# --- Match flow -----------------------------------------------------

func add_local_player(display_name: String = "YOU") -> bool:
	return add_player("local", display_name, false)

## Start (or restart) a match: scores, timer and feed reset, bots
## filled to the 5-combatant target, state PLAYING.
func start_match(p_match_length_secs: float = MATCH_LENGTH_SECS) -> void:
	match_length_secs = p_match_length_secs
	time_left = p_match_length_secs
	_elapsed = 0.0
	_last_timer_second = -1
	winner_id = ""
	winner_name = ""
	end_reason = ""
	_kill_feed.clear()
	for p_id in _players:
		var rec: Dictionary = _players[p_id]
		rec["kills"] = 0
		rec["deaths"] = 0
		rec["alive"] = true
		rec["health"] = GameConfig.MAX_HEALTH
		rec["respawn_at"] = -1.0
		rec["protection_until"] = -1.0
		rec["last_attacker_id"] = ""
		rec["last_damage_at"] = -1.0
		rec["last_kill_at"] = -1.0
		rec["objective_time"] = 0.0
		rec["position_valid"] = false
	team_scores = [0, 0, 0]
	hill_index = 0
	hill_time_left = HP_HILL_SECS
	hill_holder = 0
	hill_contested = false
	_hill_score_accum = 0.0
	_sync_bot_filler()
	_assign_teams()
	state = MatchState.PLAYING
	match_started.emit()

## Play Again from the match-end screen: a fresh match, same roster.
func play_again() -> void:
	start_match(match_length_secs)

## Home from the match-end screen (or quit mid-match): back to the
## lobby, roster cleared — the next PLAY rebuilds it.
func quit_to_home() -> void:
	team_scores = [0, 0, 0]
	hill_index = 0
	hill_time_left = HP_HILL_SECS
	hill_holder = 0
	hill_contested = false
	state = MatchState.LOBBY
	time_left = match_length_secs
	winner_id = ""
	winner_name = ""
	end_reason = ""
	_kill_feed.clear()
	_players.clear()
	_order.clear()
	returned_home.emit()

func _process(delta: float) -> void:
	if state != MatchState.PLAYING:
		return
	_elapsed += delta
	time_left = maxf(0.0, time_left - delta)
	var shown_second: int = int(ceil(time_left))
	if shown_second != _last_timer_second:
		_last_timer_second = shown_second
		time_changed.emit(time_left)
	# Respawns due: revive, grant spawn protection, hand the lead a
	# spread-out spawn point to teleport the body to.
	for p_id in _order:
		var rec: Dictionary = _players[p_id]
		if not bool(rec["alive"]) and float(rec["respawn_at"]) >= 0.0 and _elapsed >= float(rec["respawn_at"]):
			_do_respawn(p_id)
	if is_hardpoint() and objective_authoritative:
		_tick_hardpoint(delta)
		if state != MatchState.PLAYING:
			return # hill score reached the target inside the tick.
	if time_left <= 0.0:
		if is_hardpoint():
			var w := _pick_hardpoint_time_winner()
			_end_match(w, "time_up", "DRAW" if w == "" else "")
		else:
			_end_match(_pick_time_winner(), "time_up")

# --- Hardpoint --------------------------------------------------------

## Team assignment at match start. FFA: everyone team 0. Hardpoint:
## humans alternate 1/2 in roster order (host/local is team 1, the
## east base), then bots fill the remaining slots team 1 first, so
## solo reads YOU + BOT-1..4 vs BOT-5..9 and a 2-human LAN lobby
## reads 1 human + 4 bots per side. Mid-match joiners take the
## smaller team (on_human_joined); existing bodies never flip.
func _assign_teams() -> void:
	if not is_hardpoint():
		for p_id in _players:
			_players[p_id]["team"] = 0
		return
	var counts := {1: 0, 2: 0}
	var next_human_team := 1
	for p_id in _order:
		var rec: Dictionary = _players[p_id]
		if not bool(rec["is_bot"]):
			rec["team"] = next_human_team
			counts[next_human_team] += 1
			next_human_team = 2 if next_human_team == 1 else 1
	for p_id in _order:
		var rec: Dictionary = _players[p_id]
		if bool(rec["is_bot"]):
			var team := 1 if int(counts[1]) < HP_TEAM_SIZE else 2
			if int(counts[1]) >= HP_TEAM_SIZE and int(counts[2]) >= HP_TEAM_SIZE:
				team = 1 if int(counts[1]) <= int(counts[2]) else 2
			rec["team"] = team
			counts[team] += 1

## One authoritative hill tick: rotation timer, occupancy from the
## fed positions (alive, position_valid, inside radius + height
## band), contested = both teams present = no score, sole
## occupancy = 1 pt per full second + objective_time credit.
func _tick_hardpoint(delta: float) -> void:
	hill_time_left -= delta
	if hill_time_left <= 0.0:
		hill_index = (hill_index + 1) % HP_HILLS.size()
		hill_time_left += HP_HILL_SECS
		_hill_score_accum = 0.0
		hill_changed.emit(hill_index)
	var hill := hill_position()
	var present := {1: 0, 2: 0}
	for p_id in _order:
		var rec: Dictionary = _players[p_id]
		if not bool(rec["alive"]) or not bool(rec["position_valid"]):
			continue
		var team := int(rec["team"])
		if team < 1 or team > 2:
			continue
		var pos: Vector3 = rec["position"]
		if absf(pos.y - hill.y) > HP_HILL_HEIGHT_TOL:
			continue
		if Vector2(pos.x - hill.x, pos.z - hill.z).length() <= HP_HILL_RADIUS:
			present[team] += 1
			rec["objective_time"] = float(rec["objective_time"]) + delta
	hill_contested = int(present[1]) > 0 and int(present[2]) > 0
	hill_holder = 0
	if not hill_contested:
		if int(present[1]) > 0:
			hill_holder = 1
		elif int(present[2]) > 0:
			hill_holder = 2
	if hill_holder == 0:
		_hill_score_accum = 0.0
		return
	_hill_score_accum += delta
	while _hill_score_accum >= 1.0:
		_hill_score_accum -= 1.0
		team_scores[hill_holder] += 1
		team_score_changed.emit(hill_holder, team_scores[hill_holder])
		if team_scores[hill_holder] >= HP_SCORE_TO_WIN:
			_end_match("team%d" % hill_holder, "score_limit")
			return

func _pick_hardpoint_time_winner() -> String:
	if team_scores[1] != team_scores[2]:
		return "team1" if team_scores[1] > team_scores[2] else "team2"
	var kills := {1: 0, 2: 0}
	for p_id in _players:
		var team := int(_players[p_id]["team"])
		if team >= 1 and team <= 2:
			kills[team] += int(_players[p_id]["kills"])
	if int(kills[1]) == int(kills[2]):
		return "" # exact tie: draw.
	return "team1" if int(kills[1]) > int(kills[2]) else "team2"

static func team_display_name(team: int) -> String:
	return "TEAM %d" % team if team >= 1 and team <= 2 else ""

# --- Damage / death / kills ------------------------------------------
##
## Attribution chain (see header): the damage path reports each hit
## here (record_damage), deaths report here (record_death, or the
## authoritative record_kill when the killer is known at the call
## site). The controller is the ONLY writer of kills/deaths.

func record_damage(victim_id: String, attacker_id: String, damage: float, _weapon_kind: int = WeaponDefs.WeaponKind.AK) -> void:
	if not _players.has(victim_id) or state != MatchState.PLAYING:
		return
	if is_spawn_protected(victim_id):
		return # a protected spawn takes no damage — and no attribution.
	var rec: Dictionary = _players[victim_id]
	rec["last_attacker_id"] = attacker_id
	rec["last_damage_at"] = _elapsed
	set_health(victim_id, float(rec["health"]) - damage)

## Authoritative kill: killer +1 kill, victim +1 death and dead until
## the respawn delay elapses. Returns false when the kill does not
## count (not PLAYING, unknown ids, victim already dead, self-kill
## handled by record_death instead — see below).
func record_kill(killer_id: String, victim_id: String, weapon_kind: int = WeaponDefs.WeaponKind.AK) -> bool:
	if state != MatchState.PLAYING:
		return false
	if not _players.has(victim_id) or not bool(_players[victim_id]["alive"]):
		return false # victim unknown, or already dead: no double-count.
	if killer_id != "" and killer_id != victim_id and not _players.has(killer_id):
		return false
	# Hardpoint friendly fire is OFF: a teammate kill never counts
	# (the damage paths block it first; this is the rules backstop).
	if is_hardpoint() and killer_id != "" and killer_id != victim_id \
			and get_team(killer_id) != 0 and get_team(killer_id) == get_team(victim_id):
		return false
	var victim: Dictionary = _players[victim_id]
	victim["deaths"] = int(victim["deaths"]) + 1
	victim["alive"] = false
	victim["health"] = 0.0
	victim["respawn_at"] = _elapsed + RESPAWN_DELAY_SECS
	victim["protection_until"] = -1.0
	var killer_name := "WORLD"
	var killer_is_bot := false
	if killer_id != "" and killer_id != victim_id:
		var killer: Dictionary = _players[killer_id]
		killer["kills"] = int(killer["kills"]) + 1
		killer["last_kill_at"] = _elapsed
		killer_name = String(killer["name"])
		killer_is_bot = bool(killer["is_bot"])
		score_changed.emit(killer_id, int(killer["kills"]), int(killer["deaths"]))
	elif killer_id == victim_id:
		killer_name = String(victim["name"]) # suicide: feed shows victim -> victim.
		killer_is_bot = bool(victim["is_bot"])
	_push_kill_feed(killer_name, String(victim["name"]),
		String(WeaponDefs.for_kind(weapon_kind).get("name", "?")),
		killer_is_bot, bool(victim["is_bot"]))
	score_changed.emit(victim_id, int(victim["kills"]), int(victim["deaths"]))
	player_died.emit(victim_id)
	if not is_hardpoint() and killer_id != "" and killer_id != victim_id and int(_players[killer_id]["kills"]) >= KILLS_TO_WIN:
		_end_match(killer_id, "kill_limit")
	return true

## Death reported from the victim side (PlayerCombat.died /
## BotController.died). The killer is the last attacker recorded by
## record_damage within the attribution window; an explicit killer_id
## overrides it; "" with no recent attacker = environment ("WORLD").
func record_death(victim_id: String, weapon_kind: int = WeaponDefs.WeaponKind.AK, killer_id: String = "") -> bool:
	if state != MatchState.PLAYING:
		return false
	if not _players.has(victim_id) or not bool(_players[victim_id]["alive"]):
		return false
	if killer_id == "":
		var rec: Dictionary = _players[victim_id]
		var last_attacker: String = String(rec["last_attacker_id"])
		var last_at: float = float(rec["last_damage_at"])
		if last_attacker != "" and last_at >= 0.0 and _elapsed - last_at <= DAMAGE_ATTRIBUTION_WINDOW_SECS:
			killer_id = last_attacker
	return record_kill(killer_id, victim_id, weapon_kind)

func _do_respawn(p_id: String) -> void:
	var rec: Dictionary = _players[p_id]
	rec["alive"] = true
	rec["health"] = GameConfig.MAX_HEALTH
	rec["respawn_at"] = -1.0
	rec["protection_until"] = _elapsed + SPAWN_PROTECTION_SECS
	rec["last_attacker_id"] = ""
	rec["last_damage_at"] = -1.0
	var spawn := pick_spawn_point(_live_enemy_positions(p_id), get_team(p_id))
	respawn_ready.emit(p_id, spawn)
	player_respawned.emit(p_id)

func _live_enemy_positions(except_id: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var my_team := get_team(except_id)
	for p_id in _order:
		if p_id == except_id:
			continue
		var rec: Dictionary = _players[p_id]
		# Hardpoint: only enemies push the respawn away; teammates
		# near the base are cover, not a threat.
		if is_hardpoint() and my_team != 0 and int(rec["team"]) == my_team:
			continue
		if bool(rec["alive"]) and bool(rec["position_valid"]):
			out.append(rec["position"])
	return out

# --- Spawn points ----------------------------------------------------

## The spread-out respawn: the spawn point FARTHEST from every live
## enemy (random among the points tied within 1 m of the best, so
## respawns are not predictable). Falls back to ArenaBuilder.SPAWNS
## when the Map stream has not set spawn_points.
## Team-side respawn (Hardpoint): team 1 spawns at the east base
## (x > 0), team 2 at the west base (x < 0) — CODM spawn logic,
## never behind the enemy. FFA (team 0) keeps the spread-out pick.
func pick_spawn_point(avoid_positions: Array[Vector3] = [], team: int = 0) -> Vector3:
	var candidates: Array[Vector3] = []
	if not spawn_points.is_empty():
		candidates = spawn_points.duplicate()
	else:
		for s in ArenaBuilder.SPAWNS:
			candidates.append(s)
	if is_hardpoint() and team >= 1 and team <= 2:
		var side: Array[Vector3] = []
		for c in candidates:
			if (team == 1 and c.x > 0.0) or (team == 2 and c.x < 0.0):
				side.append(c)
		if not side.is_empty():
			candidates = side
	if candidates.is_empty():
		return Vector3(0.0, 1.2, 27.0) # south spawn, the menu spawn.
	var best_dist := -1.0
	for c in candidates:
		var d := INF
		for a in avoid_positions:
			d = minf(d, c.distance_to(a))
		if avoid_positions.is_empty():
			d = INF
		if d > best_dist:
			best_dist = d
	var best: Array[Vector3] = []
	for c in candidates:
		var d := INF
		for a in avoid_positions:
			d = minf(d, c.distance_to(a))
		if avoid_positions.is_empty():
			d = INF
		if d >= best_dist - 1.0:
			best.append(c)
	return best[randi_range(0, best.size() - 1)]

# --- Win / standings --------------------------------------------------

func _pick_time_winner() -> String:
	# Most kills wins; tie -> fewest deaths; tie -> whoever got their
	# last kill earliest; tie -> insertion order (host first). A 0-0
	# tie names the first-listed player (the host).
	var best := ""
	for p_id in _order:
		if best == "":
			best = p_id
			continue
		var a: Dictionary = _players[p_id]
		var b: Dictionary = _players[best]
		if int(a["kills"]) > int(b["kills"]):
			best = p_id
		elif int(a["kills"]) == int(b["kills"]) and int(a["deaths"]) < int(b["deaths"]):
			best = p_id
		elif int(a["kills"]) == int(b["kills"]) and int(a["deaths"]) == int(b["deaths"]) \
				and float(a["last_kill_at"]) >= 0.0 and float(b["last_kill_at"]) >= 0.0 \
				and float(a["last_kill_at"]) < float(b["last_kill_at"]):
			best = p_id
	return best

func _end_match(p_winner_id: String, reason: String, p_winner_name: String = "") -> void:
	state = MatchState.ENDED
	winner_id = p_winner_id
	winner_name = p_winner_name
	if winner_name == "":
		winner_name = team_display_name(1) if p_winner_id == "team1" \
			else team_display_name(2) if p_winner_id == "team2" \
			else get_player_name(p_winner_id)
	end_reason = reason
	match_ended.emit(winner_id, winner_name, reason)

## Final standings, best first: kills desc, deaths asc, then
## insertion order. Each entry: { id, name, is_bot, kills, deaths }.
func get_standings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p_id in _order:
		var rec: Dictionary = _players[p_id]
		out.append({"id": p_id, "name": String(rec["name"]), "is_bot": bool(rec["is_bot"]),
			"kills": int(rec["kills"]), "deaths": int(rec["deaths"]),
			"team": int(rec["team"]),
			"objective_time": float(rec["objective_time"])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["kills"]) != int(b["kills"]):
			return int(a["kills"]) > int(b["kills"])
		return int(a["deaths"]) < int(b["deaths"]))
	return out

# --- Kill feed ---------------------------------------------------------

func _push_kill_feed(killer_name: String, victim_name: String, weapon_name: String, killer_is_bot: bool, victim_is_bot: bool) -> void:
	var entry := {"killer_name": killer_name, "victim_name": victim_name,
		"weapon_name": weapon_name, "killer_is_bot": killer_is_bot,
		"victim_is_bot": victim_is_bot}
	_kill_feed.append(entry)
	while _kill_feed.size() > KILL_FEED_MAX:
		_kill_feed.pop_front()
	kill_feed.emit(killer_name, victim_name, weapon_name, killer_is_bot, victim_is_bot)

func get_kill_feed() -> Array[Dictionary]:
	return _kill_feed.duplicate()

# --- Bot filler ---------------------------------------------------------

## One human joining removes one bot; one leaving refills one bot.
## Bots are roster entries "bot-1".."bot-20" named "BOT-1".."BOT-20".
func on_human_joined(peer_id: String, display_name: String) -> void:
	if add_player(peer_id, display_name, false):
		_sync_bot_filler()
		if is_hardpoint() and state == MatchState.PLAYING:
			# Mid-match joiner: smaller team, nobody flips.
			_players[peer_id]["team"] = 1 if team_count(1) <= team_count(2) else 2

func on_human_left(peer_id: String) -> void:
	if remove_player(peer_id):
		_sync_bot_filler()

## Pin the bot count (Training Ground stepper, 0..20), or pass -1
## to restore the LAN filler rule. Takes
## effect at the next _sync_bot_filler (start_match / join / leave).
func set_bot_count_override(n: int) -> void:
	bot_count_override = -1 if n < 0 else clampi(n, 0, MAX_BOTS)

func desired_bot_count() -> int:
	if bot_count_override >= 0:
		return bot_count_override
	if is_hardpoint():
		return maxi(0, HP_TEAM_SIZE * 2 - human_count())
	return maxi(0, TOTAL_COMBATANTS_TARGET - human_count())

func _sync_bot_filler() -> void:
	var want := desired_bot_count()
	var have := bot_count()
	# NO early return on want == have: the emit below must fire on
	# EVERY start_match, not just when the roster changes. PLAY AGAIN
	# keeps the roster (BOT-1..4 records survive _end_match — only
	# quit_to_home clears _players), so want == have == 4 and the old
	# early return skipped the emit — while _end_match had already
	# reset the spawner to target 0. The rematch then ran with ZERO
	# live bots (verified on the emulator: matches 3+4 after PLAY
	# AGAIN never engaged, HEALTH stayed 100; a fresh PLAY from the
	# menu filled 4 and took fire). Re-emitting the same count is a
	# no-op for the spawner when it is already at target, so this is
	# safe on join/leave too.
	if want > have:
		for i in range(have + 1, want + 1):
			var bot_id := "bot-%d" % i
			if not _players.has(bot_id):
				add_player(bot_id, "BOT-%d" % i, true)
	else:
		# Remove highest-numbered bots first, so BOT-1 survives longest.
		for i in range(have, want, -1):
			remove_player("bot-%d" % i)
	bots_needed_changed.emit(want)

# --- Net snapshot -------------------------------------------------------

func get_snapshot() -> Dictionary:
	var players: Array[Dictionary] = []
	for p_id in _order:
		var rec: Dictionary = _players[p_id]
		players.append({"id": p_id, "name": String(rec["name"]), "is_bot": bool(rec["is_bot"]),
			"kills": int(rec["kills"]), "deaths": int(rec["deaths"]),
			"alive": bool(rec["alive"]), "health": float(rec["health"]),
			"team": int(rec["team"]),
			"objective_time": float(rec["objective_time"])})
	return {"state": state, "time_left": time_left, "winner_id": winner_id,
		"winner_name": winner_name, "end_reason": end_reason, "players": players,
		"game_mode": game_mode, "team1_score": team_scores[1],
		"team2_score": team_scores[2], "hill_index": hill_index,
		"hill_time_left": hill_time_left, "hill_holder": hill_holder,
		"hill_contested": hill_contested}

## Apply a host snapshot (Net replication). The snapshot is the whole
## match state — players, scores, timer, winner. State transitions
## emit the same signals as the local flow, so a client applying a
## PLAYING snapshot starts its match (a mid-match joiner who missed
## the start broadcast) and a client applying an ENDED snapshot ends
## its match and shows the host's standings. Re-applying the same
## state emits nothing.
func apply_snapshot(d: Dictionary) -> void:
	var prev_state := state
	state = int(d.get("state", MatchState.LOBBY))
	time_left = float(d.get("time_left", MATCH_LENGTH_SECS))
	winner_id = String(d.get("winner_id", ""))
	winner_name = String(d.get("winner_name", ""))
	end_reason = String(d.get("end_reason", ""))
	game_mode = int(d.get("game_mode", game_mode))
	team_scores = [0, int(d.get("team1_score", 0)), int(d.get("team2_score", 0))]
	hill_index = int(d.get("hill_index", 0))
	hill_time_left = float(d.get("hill_time_left", HP_HILL_SECS))
	hill_holder = int(d.get("hill_holder", 0))
	hill_contested = bool(d.get("hill_contested", false))
	_players.clear()
	_order.clear()
	for p in d.get("players", []):
		var pd: Dictionary = p
		var rec := _new_record(String(pd.get("id", "")), String(pd.get("name", "")),
			bool(pd.get("is_bot", false)))
		rec["kills"] = int(pd.get("kills", 0))
		rec["deaths"] = int(pd.get("deaths", 0))
		rec["alive"] = bool(pd.get("alive", true))
		rec["health"] = float(pd.get("health", GameConfig.MAX_HEALTH))
		rec["team"] = int(pd.get("team", 0))
		rec["objective_time"] = float(pd.get("objective_time", 0.0))
		_players[rec["id"]] = rec
		_order.append(String(rec["id"]))
	if prev_state != MatchState.PLAYING and state == MatchState.PLAYING:
		match_started.emit()
	elif prev_state != MatchState.ENDED and state == MatchState.ENDED:
		match_ended.emit(winner_id, winner_name, end_reason)

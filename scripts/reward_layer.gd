## RewardLayer — medals, killstreaks, UAV streak, announcer text
## (Wave 3, 2026-12-21). Pure match-reward logic for the LOCAL player:
## main feeds it confirmed local kills/deaths (and every match kill for
## First Blood), it emits medals / announcer lines / streak state for
## RewardHud + Minimap to render. No nodes, no textures, no yellow.
##
## Timing is driven by advance_time(delta) so GUT tests fast-forward it
## deterministically; _process calls it every frame in the game.
##
## Medal set (BO6-flavoured, honest to what the game can detect):
##   FIRST BLOOD    first kill of the match (anyone; medal only if local)
##   HEADSHOT       killing blow was a headshot
##   DOUBLE/TRIPLE/QUAD/FURY KILL   2/3/4/5 kills inside RAPID_WINDOW
##   BLOODTHIRSTY/MERCILESS/RUTHLESS/RELENTLESS/BRUTAL/NUCLEAR
##                  5/10/15/20/25/30 kills without dying
##   LONG SHOT      kill at >= LONG_SHOT_M metres
##   POINT BLANK    kill at <= POINT_BLANK_M metres
##   REVENGE        kill the player who last killed you
##   COMEBACK       kill after COMEBACK_DEATHS deaths without a kill
##   BUZZKILL       kill an enemy who was on a 4+ kill streak of their
##                  own (main passes victim_streak when it knows it)
##
## Scorestreaks (banked on earn, survive death like BO6, tap to call):
##   UAV            3 kills without dying — 30 s minimap sweep reveal
##   ADVANCED UAV   8 kills without dying — 30 s always-on + facing
## Earning is streak-based (kills since last death); once banked a
## streak stays banked until called. Calling one while a UAV is live
## refreshes/extends it (advanced upgrades a plain UAV).
class_name RewardLayer
extends Node

signal medal_earned(medal_id: String, title: String, subtitle: String, points: int, tier: int)
signal announcer(text: String, subtitle: String)
signal score_popup(points: int, label: String)
signal streak_ready(kind: String) # "UAV" / "ADVANCED_UAV" banked, awaiting call-in
signal uav_changed(active: bool, advanced: bool, secs_left: float)
signal streak_changed(streak: int, next_kind: String, kills_to_next: int)

const RAPID_WINDOW_SECS := 4.0 # multi-kill chain window (BO6 ~4 s)
const LONG_SHOT_M := 35.0
const POINT_BLANK_M := 3.0
const COMEBACK_DEATHS := 3
const BUZZKILL_VICTIM_STREAK := 4
const UAV_KILLS := 3
const ADV_UAV_KILLS := 8
const UAV_SECS := 30.0
const KILL_POINTS := 100
const HEADSHOT_BONUS := 25

# tier: 0 cyan (standard) / 1 orange (rare) / 2 white-hot (elite)
const MEDALS := {
	"first_blood": {"title": "FIRST BLOOD", "sub": "First kill of the match", "points": 50, "tier": 1},
	"headshot": {"title": "HEADSHOT", "sub": "Killing blow to the head", "points": 25, "tier": 0},
	"double_kill": {"title": "DOUBLE KILL", "sub": "2 rapid kills", "points": 50, "tier": 0},
	"triple_kill": {"title": "TRIPLE KILL", "sub": "3 rapid kills", "points": 75, "tier": 1},
	"quad_kill": {"title": "QUAD KILL", "sub": "4 rapid kills", "points": 100, "tier": 1},
	"fury_kill": {"title": "FURY KILL", "sub": "5 rapid kills", "points": 150, "tier": 2},
	"bloodthirsty": {"title": "BLOODTHIRSTY", "sub": "5 kills without dying", "points": 100, "tier": 1},
	"merciless": {"title": "MERCILESS", "sub": "10 kills without dying", "points": 200, "tier": 1},
	"ruthless": {"title": "RUTHLESS", "sub": "15 kills without dying", "points": 300, "tier": 2},
	"relentless": {"title": "RELENTLESS", "sub": "20 kills without dying", "points": 400, "tier": 2},
	"brutal": {"title": "BRUTAL", "sub": "25 kills without dying", "points": 500, "tier": 2},
	"nuclear": {"title": "NUCLEAR", "sub": "30 kills without dying", "points": 1000, "tier": 2},
	"long_shot": {"title": "LONG SHOT", "sub": "Kill from 35 m+", "points": 50, "tier": 0},
	"point_blank": {"title": "POINT BLANK", "sub": "Kill from under 3 m", "points": 25, "tier": 0},
	"revenge": {"title": "REVENGE", "sub": "Killed your killer", "points": 50, "tier": 0},
	"comeback": {"title": "COMEBACK", "sub": "Kill after 3 deaths", "points": 50, "tier": 0},
	"buzzkill": {"title": "BUZZKILL", "sub": "Ended an enemy streak", "points": 50, "tier": 1},
	"kill_confirmed": {"title": "CONFIRMED", "sub": "Enemy tag collected", "points": 50, "tier": 0},
	"tag_denied": {"title": "DENIED", "sub": "Friendly tag recovered", "points": 25, "tier": 0},
}
const STREAK_MEDALS := {5: "bloodthirsty", 10: "merciless", 15: "ruthless",
	20: "relentless", 25: "brutal", 30: "nuclear"}
const RAPID_MEDALS := {2: "double_kill", 3: "triple_kill", 4: "quad_kill", 5: "fury_kill"}

var streak := 0 # kills since last death
var best_streak := 0
var total_points := 0
var medals_earned: Array[String] = []

var _time := 0.0
var _first_blood_done := false
var _first_blood_mine := false
var _rapid_count := 0
var _rapid_until := -1.0
var _deaths_since_kill := 0
var _last_killer_id := ""
var _banked: Array[String] = [] # streak kinds ready to call, FIFO
var _uav_until := -1.0
var _uav_advanced := false
var _announced_uav_expiring := false

func reset_match() -> void:
	streak = 0
	best_streak = 0
	total_points = 0
	medals_earned.clear()
	_first_blood_done = false
	_first_blood_mine = false
	_kills_seen = 0
	_rapid_count = 0
	_rapid_until = -1.0
	_deaths_since_kill = 0
	_last_killer_id = ""
	_banked.clear()
	_uav_until = -1.0
	_uav_advanced = false
	_announced_uav_expiring = false
	uav_changed.emit(false, false, 0.0)
	_emit_streak()
	announcer.emit("ELIMINATE HOSTILES", "First to the kill limit wins")

## Every kill in the match (killer_id "local" = us). Only First Blood
## cares about non-local kills; the rest is on_local_kill's job.
func on_any_kill(killer_id: String) -> void:
	if _first_blood_done:
		return
	_first_blood_done = true
	_first_blood_mine = killer_id == "local"
	if killer_id != "local":
		announcer.emit("FIRST BLOOD", "Enemy drew first blood")

## Confirmed local kill. ctx keys (all optional):
##   victim_id String, headshot bool, distance_m float (-1 unknown),
##   victim_streak int (victim's own streak, for Buzzkill)
func on_local_kill(ctx: Dictionary = {}) -> void:
	on_any_kill("local")
	streak += 1
	best_streak = maxi(best_streak, streak)
	# Rapid chain: each kill inside the window extends it.
	if _time <= _rapid_until:
		_rapid_count += 1
	else:
		_rapid_count = 1
	_rapid_until = _time + RAPID_WINDOW_SECS

	var points := KILL_POINTS
	var earned: Array[String] = []
	if _first_blood_mine and not _had_any_kill_before():
		earned.append("first_blood")
	if bool(ctx.get("headshot", false)):
		earned.append("headshot")
		points += HEADSHOT_BONUS
	if RAPID_MEDALS.has(_rapid_count):
		earned.append(String(RAPID_MEDALS[_rapid_count]))
	if STREAK_MEDALS.has(streak):
		earned.append(String(STREAK_MEDALS[streak]))
	var dist := float(ctx.get("distance_m", -1.0))
	if dist >= LONG_SHOT_M:
		earned.append("long_shot")
	elif dist >= 0.0 and dist <= POINT_BLANK_M:
		earned.append("point_blank")
	var victim_id := String(ctx.get("victim_id", ""))
	if victim_id != "" and victim_id == _last_killer_id:
		earned.append("revenge")
		_last_killer_id = ""
	if _deaths_since_kill >= COMEBACK_DEATHS:
		earned.append("comeback")
	if int(ctx.get("victim_streak", 0)) >= BUZZKILL_VICTIM_STREAK:
		earned.append("buzzkill")
	_deaths_since_kill = 0
	_mark_kill_seen()

	score_popup.emit(points, "ELIMINATION")
	total_points += points
	for id in earned:
		_award(id)
	_check_streak_rewards()
	_emit_streak()

var _kills_seen := 0
func _had_any_kill_before() -> bool:
	return _kills_seen > 0
func _mark_kill_seen() -> void:
	_kills_seen += 1

## Kill Confirmed local pickup: medal + score popup (XP rides the
## match-result medal count, same as every other medal).
func on_tag_collected(confirmed: bool) -> void:
	score_popup.emit(100 if confirmed else 50,
		"KILL CONFIRMED" if confirmed else "TAG DENIED")
	total_points += 100 if confirmed else 50
	_award("kill_confirmed" if confirmed else "tag_denied")

## Gun Game local rung change: announcer banner (level up carries
## the new gun's name; demotion is the humiliation call).
func on_gg_level_changed(level: int, ladder_size: int, weapon_name: String, demoted: bool) -> void:
	if demoted:
		announcer.emit("DEMOTED", "Back to %s" % weapon_name)
	else:
		announcer.emit("LEVEL UP %d/%d" % [level + 1, ladder_size],
			weapon_name)
		score_popup.emit(100, "LEVEL UP")
		total_points += 100

func on_local_death(killer_id: String = "") -> void:
	if streak >= 5:
		announcer.emit("STREAK ENDED", "%d-kill streak stopped" % streak)
	streak = 0
	_rapid_count = 0
	_rapid_until = -1.0
	_deaths_since_kill += 1
	if killer_id != "":
		_last_killer_id = killer_id
	_emit_streak()

func _award(medal_id: String) -> void:
	var def: Dictionary = MEDALS[medal_id]
	medals_earned.append(medal_id)
	total_points += int(def["points"])
	medal_earned.emit(medal_id, String(def["title"]), String(def["sub"]),
		int(def["points"]), int(def["tier"]))
	# Announcer calls the big ones; routine medals stay banner-only so
	# the voice line never spams over gunfire.
	if int(def["tier"]) >= 1 or medal_id in ["double_kill", "revenge"]:
		announcer.emit(String(def["title"]), String(def["sub"]))

func _check_streak_rewards() -> void:
	if streak == UAV_KILLS:
		_bank("UAV")
	elif streak == ADV_UAV_KILLS:
		_bank("ADVANCED_UAV")

func _bank(kind: String) -> void:
	_banked.append(kind)
	streak_ready.emit(kind)
	announcer.emit(kind.replace("_", " ") + " READY", "Tap the streak pill to call it in")

func banked_streaks() -> Array[String]:
	var out: Array[String] = []
	out.assign(_banked)
	return out

func next_banked() -> String:
	return _banked[0] if not _banked.is_empty() else ""

## Call in the oldest banked streak. Returns the kind called, "" if none.
func call_in_streak() -> String:
	if _banked.is_empty():
		return ""
	var kind: String = _banked.pop_front()
	var advanced := kind == "ADVANCED_UAV"
	_uav_advanced = _uav_advanced or advanced
	_uav_until = maxf(_uav_until, _time) + UAV_SECS
	_announced_uav_expiring = false
	announcer.emit(kind.replace("_", " ") + " INBOUND",
		"Enemy positions revealed" if not advanced else "Live tracking online")
	uav_changed.emit(true, _uav_advanced, uav_secs_left())
	return kind

func uav_active() -> bool:
	return _time < _uav_until

func uav_advanced() -> bool:
	return uav_active() and _uav_advanced

func uav_secs_left() -> float:
	return maxf(0.0, _uav_until - _time)

func advance_time(delta: float) -> void:
	_time += delta
	if uav_active():
		if not _announced_uav_expiring and uav_secs_left() <= 5.0:
			_announced_uav_expiring = true
			announcer.emit("UAV LEAVING", "Recon ends in 5 seconds")
		uav_changed.emit(true, _uav_advanced, uav_secs_left())
	elif _uav_until > 0.0:
		_uav_until = -1.0
		_uav_advanced = false
		announcer.emit("UAV OFFLINE", "Recon sweep ended")
		uav_changed.emit(false, false, 0.0)

func _process(delta: float) -> void:
	advance_time(delta)

func _emit_streak() -> void:
	var next_kind := ""
	var to_next := 0
	if streak < UAV_KILLS:
		next_kind = "UAV"
		to_next = UAV_KILLS - streak
	elif streak < ADV_UAV_KILLS:
		next_kind = "ADVANCED_UAV"
		to_next = ADV_UAV_KILLS - streak
	streak_changed.emit(streak, next_kind, to_next)

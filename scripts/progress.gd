## TryHardsProgress — persistent player progression (meta slice,
## 2026-12-21): player XP + level + rank title, lifetime stats,
## medals, per-weapon XP/level and three rotating daily missions,
## saved to user://progress.cfg so they survive restarts.
##
## Before this slice the file held only best_kills + matches_played
## and the lobby showed a hardcoded "LEVEL 1". That save format still
## loads (missing keys default), so an existing player's best/matches
## carry over and their XP starts at 0 — nothing is wiped.
##
## Design notes (CODM-shaped, Try Hards numbers — no CODM values
## copied): XP is earned for finishing a match, kills, winning,
## accuracy, medals and daily missions; it is never bought and there
## is no currency. Level-ups grant rank titles (shown in the lobby,
## loadout and match-end screens). Guns/attachments/perks are NOT
## level-gated here: they are all usable today, and locking content
## the player already has would be a regression, not progression —
## weapon XP/level is the per-gun track instead (see
## docs/progression-meta.md for the full audit and next steps).
##
## record_match(kills) is the legacy entry point (best/matches);
## record_match_result(stats) is the full one and returns the report
## Dictionary the match-end screen renders.
class_name TryHardsProgress
extends RefCounted

const PATH := "user://progress.cfg"

const MAX_LEVEL := 50
const MAX_WEAPON_LEVEL := 20
# XP to go from level L to L+1: 400, 550, 700, ... (+150 per level).
const LEVEL_XP_BASE := 400
const LEVEL_XP_STEP := 150
# Weapon XP to go from weapon level L to L+1: 300, 400, 500, ...
const WEAPON_XP_BASE := 300
const WEAPON_XP_STEP := 100

const XP_MATCH_COMPLETE := 100
const XP_PER_KILL := 25
const XP_WIN := 150
const XP_MEDAL := 50
const XP_MISSION := 200
const WEAPON_XP_COMPLETE := 30
const WEAPON_XP_PER_KILL := 20
const WEAPON_XP_WIN := 50

## Rank titles by the level that grants them (the level-up unlocks).
const RANK_TITLES := {
	1: "RECRUIT", 2: "PRIVATE", 5: "CORPORAL", 10: "SERGEANT",
	15: "LIEUTENANT", 20: "CAPTAIN", 25: "MAJOR", 30: "COLONEL",
	35: "BRIGADIER", 40: "GENERAL", 45: "MARSHAL", 50: "TRY HARD",
}

## Medals: id -> {name, desc}. Earned from real match stats in
## record_match_result; counts persist. Repeatable medals pay XP
## every time; the two lifetime medals can only cross once.
const MEDALS := {
	"victor": {"name": "VICTOR", "desc": "Win a match"},
	"mvp": {"name": "MVP", "desc": "Win with the most kills"},
	"rampage": {"name": "RAMPAGE", "desc": "10 kills in one match"},
	"dominator": {"name": "DOMINATOR", "desc": "20 kills in one match"},
	"flawless": {"name": "FLAWLESS", "desc": "5+ kills, no deaths"},
	"sharpshooter": {"name": "SHARPSHOOTER", "desc": "60%+ accuracy, 20+ shots"},
	"veteran": {"name": "VETERAN", "desc": "Play 10 matches"},
	"centurion": {"name": "CENTURION", "desc": "100 lifetime kills"},
}

## Daily mission pool. Three are dealt per day (deterministic from
## the date, so every player sees the same three and tests can pin a
## day). metric keys are computed in _mission_delta().
const MISSIONS := [
	{"id": "kills_15", "name": "Eliminate 15 enemies", "target": 15, "metric": "kills"},
	{"id": "matches_3", "name": "Finish 3 matches", "target": 3, "metric": "matches"},
	{"id": "win_1", "name": "Win a match", "target": 1, "metric": "wins"},
	{"id": "kills_match_8", "name": "Get 8 kills in one match", "target": 8, "metric": "best_kills_match"},
	{"id": "flawless_1", "name": "5+ kills with no deaths", "target": 1, "metric": "flawless"},
	{"id": "accuracy_60", "name": "60% accuracy in a match (20+ shots)", "target": 1, "metric": "sharpshooter"},
]

var best_kills := 0
var matches_played := 0
var total_xp := 0
var lifetime_kills := 0
var lifetime_deaths := 0
var lifetime_wins := 0
## medal id (String) -> times earned (int)
var medals: Dictionary = {}
## weapon kind (String of int, JSON-safe) -> weapon XP (int)
var weapon_xp: Dictionary = {}
## Daily missions for mission_day: id -> progress, plus completed ids.
var mission_day := ""
var mission_progress: Dictionary = {}
var missions_done: Array = []
## Where save() writes; load_progress(path) repoints it (tests).
var save_path := PATH

# --- Level math (pure, static) -------------------------------------

static func xp_for_level(level: int) -> int:
	var l := clampi(level, 1, MAX_LEVEL)
	var total := 0
	for i in range(1, l):
		total += LEVEL_XP_BASE + LEVEL_XP_STEP * (i - 1)
	return total

static func level_for_xp(xp: int) -> int:
	var level := 1
	while level < MAX_LEVEL and xp >= xp_for_level(level + 1):
		level += 1
	return level

static func weapon_xp_for_level(level: int) -> int:
	var l := clampi(level, 1, MAX_WEAPON_LEVEL)
	var total := 0
	for i in range(1, l):
		total += WEAPON_XP_BASE + WEAPON_XP_STEP * (i - 1)
	return total

static func weapon_level_for_xp(xp: int) -> int:
	var level := 1
	while level < MAX_WEAPON_LEVEL and xp >= weapon_xp_for_level(level + 1):
		level += 1
	return level

static func rank_title(level: int) -> String:
	var title := "RECRUIT"
	for lvl in RANK_TITLES:
		if level >= int(lvl):
			title = String(RANK_TITLES[lvl])
	return title

## The next rank-title unlock after `level`: {"level": int,
## "name": String} or {} at max level.
static func next_unlock(p_level: int) -> Dictionary:
	var best := {}
	for lvl in RANK_TITLES:
		if int(lvl) > p_level and (best.is_empty() or int(lvl) < int(best["level"])):
			best = {"level": int(lvl), "name": String(RANK_TITLES[lvl])}
	return best

## The three missions dealt on a day ("YYYY-MM-DD"). Deterministic:
## same day, same three, for everyone.
static func missions_for_day(day: String) -> Array:
	var day_seed := absi(day.hash())
	var out: Array = []
	for i in 3:
		out.append(MISSIONS[(day_seed + i * 2) % MISSIONS.size()])
	return out

static func today() -> String:
	return Time.get_date_string_from_system()

# --- Instance views -------------------------------------------------

func level() -> int:
	return level_for_xp(total_xp)

func title() -> String:
	return rank_title(level())

## XP earned inside the current level / XP the level spans.
func level_progress() -> Vector2i:
	var l := level()
	if l >= MAX_LEVEL:
		return Vector2i(1, 1)
	return Vector2i(total_xp - xp_for_level(l),
		xp_for_level(l + 1) - xp_for_level(l))

func weapon_xp_for(kind: int) -> int:
	return int(weapon_xp.get(str(kind), 0))

func weapon_level(kind: int) -> int:
	return weapon_level_for_xp(weapon_xp_for(kind))

func medal_count(medal_id: String) -> int:
	return int(medals.get(medal_id, 0))

func total_medals() -> int:
	var n := 0
	for id in medals:
		n += int(medals[id])
	return n

## Today's missions with live progress, for display:
## [{id, name, target, progress, done}]. Rolls the day over (and
## saves) when the stored day is stale.
func daily_missions(day: String = "") -> Array:
	_roll_mission_day(today() if day == "" else day)
	var out: Array = []
	for m in missions_for_day(mission_day):
		var id := String(m["id"])
		out.append({
			"id": id, "name": String(m["name"]),
			"target": int(m["target"]),
			"progress": mini(int(mission_progress.get(id, 0)), int(m["target"])),
			"done": missions_done.has(id),
		})
	return out

# --- Recording ------------------------------------------------------

## Legacy entry point: best/matches only, kept for old callers/tests.
## New code calls record_match_result with the full stat line.
func record_match(kills: int) -> bool:
	return bool(record_match_result({"kills": kills})["is_best"])

## Record one finished match. stats keys (all optional):
##   kills, deaths, shots, hits (int), won, mvp (bool),
##   weapon_kind (int, -1 = none), day (String override for tests).
## Returns the report the match-end screen renders:
##   {is_best, xp_gained, breakdown: {label: xp}, level_before,
##    level_after, unlocks: [String], medals_earned: [id],
##    missions_completed: [id], weapon_xp_gained,
##    weapon_level_before, weapon_level_after}
func record_match_result(stats: Dictionary) -> Dictionary:
	var kills := maxi(0, int(stats.get("kills", 0)))
	var deaths := maxi(0, int(stats.get("deaths", 0)))
	var shots := maxi(0, int(stats.get("shots", 0)))
	var hits := clampi(int(stats.get("hits", 0)), 0, maxi(shots, 0))
	var won := bool(stats.get("won", false))
	var mvp := bool(stats.get("mvp", false)) and won
	var weapon_kind := int(stats.get("weapon_kind", -1))
	var day := String(stats.get("day", ""))
	if day == "":
		day = today()
	var accuracy := float(hits) / float(shots) if shots > 0 else 0.0
	var flawless := kills >= 5 and deaths == 0
	var sharpshooter := shots >= 20 and accuracy >= 0.60

	var level_before := level()
	var weapon_level_before := weapon_level(weapon_kind) if weapon_kind >= 0 else 0

	matches_played += 1
	lifetime_kills += kills
	lifetime_deaths += deaths
	if won:
		lifetime_wins += 1
	var is_best := kills > best_kills
	if is_best:
		best_kills = kills

	# Medals from this match's real numbers.
	var earned: Array = []
	if won:
		earned.append("victor")
	if mvp:
		earned.append("mvp")
	if kills >= 10:
		earned.append("rampage")
	if kills >= 20:
		earned.append("dominator")
	if flawless:
		earned.append("flawless")
	if sharpshooter:
		earned.append("sharpshooter")
	if matches_played == 10:
		earned.append("veteran")
	if lifetime_kills >= 100 and lifetime_kills - kills < 100:
		earned.append("centurion")
	for id in earned:
		medals[id] = medal_count(id) + 1

	# Daily missions.
	_roll_mission_day(day)
	var deltas := {
		"kills": kills, "matches": 1, "wins": 1 if won else 0,
		"flawless": 1 if flawless else 0,
		"sharpshooter": 1 if sharpshooter else 0,
	}
	var missions_completed: Array = []
	for m in missions_for_day(mission_day):
		var id := String(m["id"])
		if missions_done.has(id):
			continue
		var metric := String(m["metric"])
		var cur := int(mission_progress.get(id, 0))
		# best_kills_match tracks the best single match, not a sum.
		var next := maxi(cur, kills) if metric == "best_kills_match" \
			else cur + int(deltas.get(metric, 0))
		mission_progress[id] = next
		if next >= int(m["target"]):
			missions_done.append(id)
			missions_completed.append(id)

	# XP breakdown — every line is a real, named source.
	var breakdown := {}
	breakdown["MATCH"] = XP_MATCH_COMPLETE
	if kills > 0:
		breakdown["KILLS x%d" % kills] = XP_PER_KILL * kills
	if won:
		breakdown["WIN"] = XP_WIN
	if sharpshooter:
		breakdown["ACCURACY"] = 50
	elif shots >= 20 and accuracy >= 0.40:
		breakdown["ACCURACY"] = 25
	if not earned.is_empty():
		breakdown["MEDALS x%d" % earned.size()] = XP_MEDAL * earned.size()
	if not missions_completed.is_empty():
		breakdown["MISSIONS x%d" % missions_completed.size()] = \
			XP_MISSION * missions_completed.size()
	var xp_gained := 0
	for label in breakdown:
		xp_gained += int(breakdown[label])
	total_xp += xp_gained

	# Weapon XP for the gun in hand at match end.
	var weapon_xp_gained := 0
	if weapon_kind >= 0:
		weapon_xp_gained = WEAPON_XP_COMPLETE \
			+ WEAPON_XP_PER_KILL * kills \
			+ (WEAPON_XP_WIN if won else 0)
		weapon_xp[str(weapon_kind)] = weapon_xp_for(weapon_kind) + weapon_xp_gained

	var level_after := level()
	var unlocks: Array = []
	for lvl in range(level_before + 1, level_after + 1):
		if RANK_TITLES.has(lvl):
			unlocks.append("LV %d — %s" % [lvl, String(RANK_TITLES[lvl])])
	# Weapon camos unlock on weapon level (BO6 wave 3): announce the
	# crossing in the same unlock list the match-end screen renders.
	var camos_unlocked: Array = []
	if weapon_kind >= 0:
		for camo_id in WeaponCamo.newly_unlocked(
				weapon_level_before, weapon_level(weapon_kind)):
			camos_unlocked.append(camo_id)
			unlocks.append("CAMO LV %d — %s" % [
				WeaponCamo.unlock_level(camo_id),
				String(WeaponCamo.by_id(camo_id)["name"])])

	save()
	return {
		"is_best": is_best,
		"xp_gained": xp_gained,
		"breakdown": breakdown,
		"level_before": level_before,
		"level_after": level_after,
		"unlocks": unlocks,
		"medals_earned": earned,
		"missions_completed": missions_completed,
		"weapon_xp_gained": weapon_xp_gained,
		"weapon_level_before": weapon_level_before,
		"weapon_level_after": weapon_level(weapon_kind) if weapon_kind >= 0 else 0,
		"camos_unlocked": camos_unlocked,
	}

func _roll_mission_day(day: String) -> void:
	if mission_day == day:
		return
	mission_day = day
	mission_progress = {}
	missions_done = []

# --- Persistence ----------------------------------------------------

static func load_progress(path: String = PATH) -> TryHardsProgress:
	var p := TryHardsProgress.new()
	p.save_path = path
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return p # first run: no history
	p.best_kills = maxi(0, int(cfg.get_value("progress", "best_kills", 0)))
	p.matches_played = maxi(0, int(cfg.get_value("progress", "matches_played", 0)))
	p.total_xp = maxi(0, int(cfg.get_value("progress", "total_xp", 0)))
	p.lifetime_kills = maxi(0, int(cfg.get_value("progress", "lifetime_kills", 0)))
	p.lifetime_deaths = maxi(0, int(cfg.get_value("progress", "lifetime_deaths", 0)))
	p.lifetime_wins = maxi(0, int(cfg.get_value("progress", "lifetime_wins", 0)))
	p.medals = _int_dict(_parse_json(String(cfg.get_value("progress", "medals", "{}"))))
	p.weapon_xp = _int_dict(_parse_json(String(cfg.get_value("progress", "weapon_xp", "{}"))))
	p.mission_day = String(cfg.get_value("progress", "mission_day", ""))
	p.mission_progress = _int_dict(_parse_json(String(cfg.get_value("progress", "mission_progress", "{}"))))
	var done: Variant = _parse_json(String(cfg.get_value("progress", "missions_done", "[]")))
	if done is Array:
		for id in done:
			if id is String:
				p.missions_done.append(id)
	return p

func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "best_kills", best_kills)
	cfg.set_value("progress", "matches_played", matches_played)
	cfg.set_value("progress", "total_xp", total_xp)
	cfg.set_value("progress", "lifetime_kills", lifetime_kills)
	cfg.set_value("progress", "lifetime_deaths", lifetime_deaths)
	cfg.set_value("progress", "lifetime_wins", lifetime_wins)
	cfg.set_value("progress", "medals", JSON.stringify(medals))
	cfg.set_value("progress", "weapon_xp", JSON.stringify(weapon_xp))
	cfg.set_value("progress", "mission_day", mission_day)
	cfg.set_value("progress", "mission_progress", JSON.stringify(mission_progress))
	cfg.set_value("progress", "missions_done", JSON.stringify(missions_done))
	cfg.save(save_path)

## Silent JSON parse (corrupt save loads quietly, no engine error).
static func _parse_json(text: String) -> Variant:
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data

## {String: int} from parsed JSON; anything else is dropped.
static func _int_dict(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for key in v:
			out[String(key)] = maxi(0, int(v[key]))
	return out

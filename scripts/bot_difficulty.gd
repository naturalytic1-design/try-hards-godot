## BotDifficulty — ENGINE-SPEC §7 difficulty levers as DATA.
##
## One dictionary per tier; BotController reads levers, never
## hardcodes them, so a new tier (or a per-bot override from the
## spawner / a test) is data, not code. Levers:
## - reaction_secs: recognition-delay base. The effective delay
##   shrinks at close range and against a moving target
##   (recognition_delay() below), with a high floor.
## - aim_error_deg: 1-sigma angular aim error, resampled per burst.
##   Sized against the real §6 hitboxes (chest ~0.42 m wide): at
##   15 m, EASY's 2.6 deg sigma throws the burst centre ~0.68 m off
##   the chest centre, so most EASY bursts miss outright.
## - burst_rounds / burst_pause_secs: burst discipline. The gun's
##   own rpm still governs inside the burst (same pipeline).
## - turn_rate_deg: human-like look speed cap.
## - cover_use: 0 = never seeks cover, 1 = cover to reload,
##   2 = cover to reload AND when low HP (slides to it if close).
## - hearing_error_deg: 1-sigma direction error on a heard sound.
## - fire_range_m: farthest the bot will open fire (vision is the
##   spec 120 m for every tier; trigger discipline is the lever).
## - strafe_mag / seek_mag / patrol_mag: movement pressure while
##   engaged / closing / patrolling (stick magnitude 0-1). Low
##   values = the bot is slower to close and easier to track.
## - Maneuver levers (Patrick 2026-12-19 "add them"): slide /
##   dive / drop-shot prone / YY swap-cancel chains, lean peek,
##   knife, grenade, patrol inspect. Chances are per decision
##   (cooldown-gated), NOT per tick. EASY stays de-toxed: rare,
##   telegraphed, long cooldowns, no aim bonus while maneuvering;
##   HARD chains like a tryhard. Bots ride the same InputFrame
##   buttons as the player — no bot-only movement path.
##
## Patrick 2026-12-17: "make the bot very less toxic cuz I can't
## even shoot them reduce it drastically" — every tier was cut
## hard (reaction roughly doubled, aim error roughly doubled,
## bursts 2 rounds with long pauses, no cover play below HARD,
## shorter fire range, slower pressure), and the spawner fields
## EASY only. Bot damage also falls with the gun rebalance
## (body ~10 / head ~20 at 100 HP), since bots fire the same guns.
class_name BotDifficulty
extends RefCounted

enum Tier { EASY, NORMAL, HARD }

const TIERS := {
	Tier.EASY: {
		"name": "easy",
		"reaction_secs": 1.8,
		"aim_error_deg": 2.6,
		"burst_rounds": 2,
		"burst_pause_secs": 2.4,
		"turn_rate_deg": 90.0,
		"cover_use": 0,
		"hearing_error_deg": 50.0,
		"fire_range_m": 25.0,
		"lead_factor": 0.0,
		"strafe_mag": 0.35,
		"seek_mag": 0.55,
		"patrol_mag": 0.5,
		"maneuver_cooldown_secs": 9.0,
		"slide_chance": 0.25,
		"dive_chance": 0.12,
		"dropshot_chance": 0.20,
		"yy_chance": 0.20,
		"shoot_chain_chance": 0.20,
		"lean_chance": 0.35,
		"knife_cooldown_secs": 10.0,
		"grenade_chance": 0.25,
		"inspect_chance": 0.05,
	},
	Tier.NORMAL: {
		"name": "normal",
		"reaction_secs": 1.4,
		"aim_error_deg": 2.0,
		"burst_rounds": 2,
		"burst_pause_secs": 1.9,
		"turn_rate_deg": 120.0,
		"cover_use": 0,
		"hearing_error_deg": 40.0,
		"fire_range_m": 32.0,
		"lead_factor": 0.1,
		"strafe_mag": 0.45,
		"seek_mag": 0.7,
		"patrol_mag": 0.6,
		"maneuver_cooldown_secs": 6.0,
		"slide_chance": 0.45,
		"dive_chance": 0.25,
		"dropshot_chance": 0.35,
		"yy_chance": 0.45,
		"shoot_chain_chance": 0.45,
		"lean_chance": 0.6,
		"knife_cooldown_secs": 7.0,
		"grenade_chance": 0.45,
		"inspect_chance": 0.08,
	},
	Tier.HARD: {
		"name": "hard",
		"reaction_secs": 0.9,
		"aim_error_deg": 1.2,
		"burst_rounds": 3,
		"burst_pause_secs": 1.2,
		"turn_rate_deg": 180.0,
		"cover_use": 1,
		"hearing_error_deg": 28.0,
		"fire_range_m": 40.0,
		"lead_factor": 0.3,
		"strafe_mag": 0.55,
		"seek_mag": 0.85,
		"patrol_mag": 0.75,
		"maneuver_cooldown_secs": 3.5,
		"slide_chance": 0.7,
		"dive_chance": 0.45,
		"dropshot_chance": 0.55,
		"yy_chance": 0.75,
		"shoot_chain_chance": 0.70,
		"lean_chance": 0.85,
		"knife_cooldown_secs": 4.0,
		"grenade_chance": 0.65,
		"inspect_chance": 0.1,
	},
}

static func tier_data(tier: int) -> Dictionary:
	return (TIERS.get(tier, TIERS[Tier.NORMAL]) as Dictionary).duplicate()

## Effective recognition delay for a target at `dist_m` moving at
## `target_speed` m/s. Shrinks with closeness and with target
## movement speed (a sprinting target is spotted sooner than a
## still one), but only gently, and never below the 0.65 s floor —
## Patrick 2026-12-17 drastic de-tox: even point-blank against a
## sprinter an EASY bot needs ~0.76 s before it can engage. Pure
## function — the perception tests measure it through the bot and
## against this table.
static func recognition_delay(base_secs: float, dist_m: float,
		target_speed: float) -> float:
	var dist_factor := 0.65 + 0.35 * clampf(dist_m / 60.0, 0.0, 1.0)
	var move_factor := 1.0 / (1.0 + maxf(target_speed, 0.0) * 0.08)
	return clampf(base_secs * dist_factor * move_factor, 0.65, base_secs)

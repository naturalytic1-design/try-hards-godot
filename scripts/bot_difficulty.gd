## BotDifficulty — ENGINE-SPEC §7 difficulty levers as DATA.
##
## One dictionary per tier; BotController reads levers, never
## hardcodes them, so a new tier (or a per-bot override from the
## spawner / a test) is data, not code. Levers:
## - reaction_secs: recognition-delay base (spec 0.3-0.8 s). The
##   effective delay shrinks at close range and against a moving
##   target (recognition_delay() below).
## - aim_error_deg: 1-sigma angular aim error, resampled per burst.
##   Sized against the real §6 hitboxes (chest ~0.42 m wide): at
##   15 m, 0.5 deg sigma throws the burst centre ~0.13 m off the
##   chest centre, so a NORMAL burst lands roughly a third of its
##   rounds — measured in test_bot_step5, not assumed.
## - burst_rounds / burst_pause_secs: burst discipline. The gun's
##   own rpm still governs inside the burst (same pipeline).
## - turn_rate_deg: human-like look speed cap.
## - cover_use: 0 = never seeks cover, 1 = cover to reload,
##   2 = cover to reload AND when low HP (slides to it if close).
## - hearing_error_deg: 1-sigma direction error on a heard sound.
## - fire_range_m: farthest the bot will open fire (vision is the
##   spec 120 m for every tier; trigger discipline is the lever).
class_name BotDifficulty
extends RefCounted

enum Tier { EASY, NORMAL, HARD }

const TIERS := {
	Tier.EASY: {
		"name": "easy",
		"reaction_secs": 1.0,
		"aim_error_deg": 1.3,
		"burst_rounds": 3,
		"burst_pause_secs": 1.3,
		"turn_rate_deg": 140.0,
		"cover_use": 0,
		"hearing_error_deg": 35.0,
		"fire_range_m": 40.0,
		"lead_factor": 0.0,
	},
	Tier.NORMAL: {
		"name": "normal",
		"reaction_secs": 0.75,
		"aim_error_deg": 0.85,
		"burst_rounds": 3,
		"burst_pause_secs": 1.0,
		"turn_rate_deg": 220.0,
		"cover_use": 1,
		"hearing_error_deg": 22.0,
		"fire_range_m": 55.0,
		"lead_factor": 0.35,
	},
	Tier.HARD: {
		"name": "hard",
		"reaction_secs": 0.3,
		"aim_error_deg": 0.3,
		"burst_rounds": 6,
		"burst_pause_secs": 0.45,
		"turn_rate_deg": 320.0,
		"cover_use": 2,
		"hearing_error_deg": 12.0,
		"fire_range_m": 70.0,
		"lead_factor": 0.7,
	},
}

static func tier_data(tier: int) -> Dictionary:
	return (TIERS.get(tier, TIERS[Tier.NORMAL]) as Dictionary).duplicate()

## Effective recognition delay for a target at `dist_m` moving at
## `target_speed` m/s. Spec §7: 0.3-0.8 s by difficulty, shrinking
## with distance (closer = recognised faster) and with target
## movement speed (a sprinting target is spotted sooner than a
## still one). Pure function — the perception tests measure it
## through the bot and against this table.
static func recognition_delay(base_secs: float, dist_m: float,
		target_speed: float) -> float:
	var dist_factor := 0.45 + 0.55 * clampf(dist_m / 60.0, 0.0, 1.0)
	var move_factor := 1.0 / (1.0 + maxf(target_speed, 0.0) * 0.16)
	return clampf(base_secs * dist_factor * move_factor, 0.35, base_secs) # floor 0.1->0.35: Patrick playtest bots too toxic

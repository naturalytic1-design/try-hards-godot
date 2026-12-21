## BO6 swarm merge coherence (2026-12-21): cross-branch seams the
## individual workers could not see — medal naming single-source,
## scoreboard header per mode.
extends GutTest

func test_banner_medal_names_match_reward_layer() -> void:
	for count in [2, 3, 4, 5]:
		var id := String(RewardLayer.RAPID_MEDALS[count])
		assert_eq(EffectsManager.medal_for_streak(count),
			String(RewardLayer.MEDALS[id]["title"]),
			"chain %d banner = RewardLayer title" % count)
	assert_eq(EffectsManager.medal_for_streak(1), "")
	assert_eq(EffectsManager.medal_for_streak(9), "FURY KILL",
		"6+ chain keeps highest rapid medal")
	assert_almost_eq(EffectsManager.KILL_STREAK_WINDOW_SECS,
		RewardLayer.RAPID_WINDOW_SECS, 0.001,
		"banner chain window = reward rapid window")

func test_scoreboard_header_carries_mode_and_target() -> void:
	var board := Scoreboard.new()
	add_child_autofree(board)
	board.set_header("HARDPOINT", "4:37",
		MatchController.HP_SCORE_TO_WIN, 3)
	assert_eq(board._mode_label, "HARDPOINT")
	assert_eq(board._target_kills, 150,
		"Hardpoint first-to is team points, not 10 kills")

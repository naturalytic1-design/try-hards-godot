## Regression test — PLAY AGAIN must refill the bots (BUILD 11, Stream E2).
## _end_match resets the spawner (target 0) but keeps the MatchController
## roster, so on the rematch _sync_bot_filler saw want == have == 4 and
## its early return skipped the bots_needed_changed emit — the rematch
## ran with ZERO live bots (emulator: matches after PLAY AGAIN never
## engaged, HEALTH stayed 100; a fresh PLAY from the menu filled 4 and
## took fire). The fix removes the early return so the emit fires on
## every start_match. This test drives the real controller + spawner
## (wired as main.gd wires them) through PLAY -> reset -> PLAY AGAIN
## with no Main scene, so it runs in seconds headless.
extends GutTest

func test_play_again_refills_bots_after_spawner_reset() -> void:
	var controller := MatchController.new()
	add_child_autofree(controller)
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
	controller.bots_needed_changed.connect(spawner.set_target_count)
	controller.add_local_player("YOU")
	# First PLAY: empty roster -> 4 bots wanted, spawner armed.
	controller.start_match(300.0)
	assert_eq(controller.bot_count(), 4, "first PLAY rosters 4 bots")
	assert_eq(spawner.target_count, 4, "first PLAY arms the spawner with 4 bots")
	# _end_match resets the spawner (target 0) but keeps the roster.
	spawner.reset()
	assert_eq(spawner.target_count, 0, "reset disarms the spawner")
	assert_eq(controller.bot_count(), 4, "setup: roster still holds 4 bots, so want == have")
	# PLAY AGAIN: the same start_match must re-arm the spawner even
	# though the roster did not change.
	controller.start_match(300.0)
	assert_eq(spawner.target_count, 4, "PLAY AGAIN re-arms the spawner with 4 bots")
	assert_eq(controller.bot_count(), 4, "PLAY AGAIN keeps the 4-bot roster")

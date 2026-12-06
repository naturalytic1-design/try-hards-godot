## Integration test — the lead's main.gd wiring (ArenaPvP + MatchController
## + EffectsManager + AudioManager + kill attribution + HUD feed).
## Instantiates the real Main scene headless and drives one full PvP flow:
## PLAY starts the controller, bots fill to 4, a kill lands in the
## controller + feed + HUD, a death is attributed to the last attacker,
## the timer drives the HUD, and a short match ends on the standings screen.
##
## ONE test, ONE Main instantiation, SYNCHRONOUS by design: Main._ready
## runs on add_child, and the spawner / controller are driven by calling
## their _process(delta) directly. Six separate tests (one Main each)
## took 20+ min in this sandbox — the headless render loop under llvmpipe
## is ~5-10 s/frame with the full arena + rigs, and GUT awaits frames
## between tests — while the same flow in one instantiation runs in
## seconds. The wiring proven here is identical either way.
extends GutTest

var _main: Node = null

func before_each() -> void:
	var scene: PackedScene = load("res://main.tscn")
	_main = scene.instantiate()
	add_child_autofree(_main)
	# _ready runs synchronously on add_child — no frame wait needed.

func _menu() -> MenuController:
	return _main.get_node("MenuController") as MenuController

func _controller() -> MatchController:
	return _main.get_node("MatchController") as MatchController

func _combat() -> PlayerCombat:
	return _main.get_node("Player/PlayerCombat") as PlayerCombat

func _touch_ui() -> TouchUI:
	return _main.get_node("TouchUI") as TouchUI

func _spawner() -> BotSpawner:
	return _main.get_node("BotSpawner") as BotSpawner

# Drive the spawner N logic steps (it tops up one bot per step).
func _drive_spawner(steps: int) -> void:
	for i in range(steps):
		_spawner()._process(0.016)

# Drive the match clock forward by `seconds` of game time.
func _drive_controller(seconds: float) -> void:
	var steps := int(ceil(seconds / 0.016))
	for i in range(steps):
		_controller()._process(0.016)

func test_full_pvp_flow() -> void:
	# 1. The wiring exists: PvP arena (not the old courtyard),
	# MatchController, EffectsManager, menu hands the timer to the controller.
	assert_not_null(_main.get_node_or_null("ArenaPvP"), "the PvP arena is built, not the old courtyard")
	assert_null(_main.get_node_or_null("ArenaBuilder"), "the old arena is gone")
	assert_not_null(_controller(), "the MatchController exists")
	assert_not_null(_main.get_node_or_null("EffectsManager"), "the EffectsManager exists")
	assert_true(_menu().match_controller_owns_match, "the menu hands the timer + match end to the controller")
	assert_eq(_controller().spawn_points.size(), 8, "the controller uses the PvP spawn points")
	assert_true(_controller().has_player("local"), "the local player is on the roster")

	# 2. PLAY starts the match and four bots fill it.
	_menu().match_length_secs = 2.0
	_menu().on_play_pressed()
	_drive_spawner(8)
	assert_eq(_controller().state, MatchController.MatchState.PLAYING, "PLAY starts the match")
	assert_eq(_spawner().alive_count(), 4, "four bots fill the match")
	assert_eq(_controller().bot_count(), 4, "the controller rosters four bots")

	# 3. The controller timer drives the HUD (the menu's own countdown
	# is off — the label only moves on the controller's time_changed).
	_drive_controller(0.05)
	assert_eq(_touch_ui()._timer_label.text, "0:02", "the HUD timer shows the match length from the controller")

	# 4. A kill is attributed to the controller, the feed and the HUD.
	_combat().kill_attributed.emit("bot-1", WeaponDefs.WeaponKind.AK)
	assert_eq(_controller().get_kills("local"), 1, "the controller credits the kill")
	assert_eq(_touch_ui().kill_feed.entry_count(), 1, "the kill lands on the feed")
	assert_eq(_touch_ui().kill_feed.entry_texts()[0], "YOU  >  BOT-1", "the feed names killer and victim")
	assert_eq(_combat().kills, 0, "the HUD score is not double-counted by the wiring (combat.kills moves only on a real shot)")

	# 5. A death is attributed to the last attacker.
	_controller().record_damage("local", "bot-2", 5.0, WeaponDefs.WeaponKind.AK)
	_combat().apply_damage(1000.0, false, Vector3.ZERO)
	assert_true(_combat().is_dead, "the lethal hit kills the player")
	assert_eq(_controller().get_deaths("local"), 1, "the controller records the death")
	assert_eq(_controller().get_kills("bot-2"), 1, "the kill is credited to the last attacker")
	assert_eq(_touch_ui().kill_feed.entry_count(), 2, "the death lands on the feed")
	# The feed is newest-first: [0] is the death just recorded.
	assert_eq(_touch_ui().kill_feed.entry_texts()[0], "BOT-2  >  YOU", "the feed names the killer bot")

	# 6. At time-up the match ends on the standings screen. One more
	# kill first, so YOU (2 kills) clearly beats BOT-2 (1) — no tie.
	_combat().kill_attributed.emit("bot-3", WeaponDefs.WeaponKind.AK)
	_drive_controller(3.0)
	assert_true(_menu().match_end_ui != null and _menu().match_end_ui.visible, "the match-end screen shows at time-up")
	assert_eq(_menu().match_end_ui.winner_name(), "YOU", "the winner is the player with the kill")
	assert_true(_menu().match_end_ui.table_text().contains("BOT-1"), "the standings name the bot")
	assert_eq(_controller().state, MatchController.MatchState.ENDED, "the controller is ENDED")

## Break-it tests — fill round 2, lens 2.
## Stress the paths a player mashes: reload halfway, rapid taps,
## empty mags, dead mid-reload, keyboard-only play.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
extends GutTest

var _floor: StaticBody3D

func before_each() -> void:
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	_floor.add_child(shape)
	add_child_autofree(_floor)

func after_each() -> void:
	_floor = null

func _make_movement() -> PlayerMovement:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	add_child_autofree(m)
	return m

func _make_combat(movement: PlayerMovement) -> PlayerCombat:
	var c := PlayerCombat.new()
	c.movement = movement
	add_child_autofree(c)
	return c

func _make_menu() -> MenuController:
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
	var touch := TouchUI.new()
	add_child_autofree(touch)
	var menu := MenuController.new()
	menu.setup(spawner, touch)
	add_child_autofree(menu)
	menu.progress = TryHardsProgress.new()
	# Rebuild 3: the menu opens straight onto MENU — no warm-up to drive.
	return menu

# --- Reload halfway: swap mid-reload must NOT refill the new weapon ---
func test_reload_then_swap_does_not_refill_swapped_weapon() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.previous_weapon = WeaponDefs.WeaponKind.GLOCK
	c.ammo_in_mag = 5
	c.start_reload() # AK reload: 2.3 s
	assert_true(c.is_reloading, "the AK reload started")
	# The Glock holds 10 rounds (a half-spent mag, stored by an
	# earlier swap) — swapping to it must keep those 10.
	c.ammo_by_weapon[WeaponDefs.WeaponKind.GLOCK] = 10
	c._draw_timer = 0.0 # a plain swap, not a YY double-tap
	c.swap_weapon()
	assert_eq(c.current_weapon, WeaponDefs.WeaponKind.GLOCK, "swapped to the Glock mid-reload")
	assert_eq(c.ammo_in_mag, 10, "the Glock keeps its 10 rounds on arrival")
	# Let the abandoned reload timer run out.
	c._process(3.0)
	assert_eq(c.ammo_in_mag, 10, "the finished AK reload must not refill the Glock — a swap cancels the reload")
	assert_eq(int(c.ammo_by_weapon[WeaponDefs.WeaponKind.AK]), 5, "the AK still holds its 5 rounds")
	assert_false(c.is_reloading, "no reload is in flight after the swap")

func test_reload_then_swap_back_gets_no_free_refill() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.previous_weapon = WeaponDefs.WeaponKind.GLOCK
	c.ammo_in_mag = 5
	c.start_reload()
	c._draw_timer = 0.0
	c.swap_weapon() # to the Glock
	c._draw_timer = 0.0
	c.swap_weapon() # back to the AK before the timer ends
	assert_eq(c.current_weapon, WeaponDefs.WeaponKind.AK, "back on the AK")
	c._process(3.0)
	assert_eq(c.ammo_in_mag, 5, "the AK is NOT refilled — the swap cancelled the reload, progress lost")

# --- Rapid taps: 20 swaps keep every mag exact ---
func test_rapid_swap_spam_keeps_mags_exact() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.previous_weapon = WeaponDefs.WeaponKind.GLOCK
	c._fire_timer = 0.0
	c.try_fire(true, true)
	assert_eq(c.ammo_in_mag, 29, "one AK round fired")
	c._draw_timer = 0.0
	c.swap_weapon()
	c._draw_timer = 0.0 # the swap sets a draw timer; firing needs it clear
	c._fire_timer = 0.0
	c.try_fire(true, true)
	assert_eq(c.ammo_in_mag, 19, "one Glock round fired")
	for i in 20:
		c._draw_timer = 0.0 # a plain swap each time, never a YY
		c.swap_weapon()
	assert_eq(c.current_weapon, WeaponDefs.WeaponKind.GLOCK, "20 swaps from the Glock lands back on the Glock")
	assert_eq(c.ammo_in_mag, 19, "the Glock still holds its 19 rounds after the spam")
	assert_eq(int(c.ammo_by_weapon[WeaponDefs.WeaponKind.AK]), 29, "the AK still holds its 29 rounds after the spam")
	assert_true(c.ammo_in_mag >= 0, "ammo never negative after the spam")

# --- Reload halfway: die mid-reload, respawn clean ---
func test_die_mid_reload_respawns_with_no_reload_in_flight() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.ammo_in_mag = 5
	c.start_reload()
	assert_true(c.is_reloading, "the reload started")
	c.apply_damage(999.0, false) # lethal, mid-reload
	assert_true(c.is_dead, "the player died mid-reload")
	c._process(0.016) # instant respawn (RESPAWN_DELAY_SECS = 0)
	assert_false(c.is_dead, "respawned")
	assert_false(c.is_reloading, "no reload is in flight after respawn — a fresh life starts with full mags")
	assert_eq(c.ammo_in_mag, 30, "respawn refills the mag")
	c._process(3.0) # the abandoned timer must not fire later
	assert_eq(c.ammo_in_mag, 30, "the abandoned reload never refills anything later")
	assert_true(c.can_fire(), "the respawned player can fire")

# --- Rapid taps: a second reload press does not restart the timer ---
func test_double_reload_press_does_not_restart_timer() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.ammo_in_mag = 5
	c.start_reload()
	var def: Dictionary = WeaponDefs.for_kind(WeaponDefs.WeaponKind.AK)
	assert_almost_eq(c._reload_timer, def["reload_secs"], 0.01, "the timer starts at the full reload time")
	c._process(1.0)
	var mid: float = c._reload_timer
	assert_lt(mid, def["reload_secs"], "one second of reload has ticked")
	c.start_reload() # the RLD button mashed again
	assert_almost_eq(c._reload_timer, mid, 0.001, "the second press does not restart the timer")
	c._process(3.0)
	assert_eq(c.ammo_in_mag, 30, "the reload still finishes with a full mag")

# --- Empty: a reload on a full mag is a no-op ---
func test_reload_on_full_mag_is_noop() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	assert_eq(c.ammo_in_mag, 30, "the mag starts full")
	c.start_reload()
	assert_false(c.is_reloading, "reloading a full mag does nothing")

# --- Empty: throwing with no grenades left is a no-op ---
func test_grenade_throw_with_zero_grenades_is_noop() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.fps_camera = Camera3D.new()
	add_child_autofree(c.fps_camera)
	c.grenades = 0
	var children_before: int = get_child_count()
	c.throw_grenade(0.5)
	assert_eq(c.grenades, 0, "still zero grenades — never negative")
	assert_eq(get_child_count(), children_before, "no grenade node spawned")

# --- Rapid taps: PLAY spammed starts exactly one match ---
func test_play_spam_starts_one_match() -> void:
	var menu := _make_menu()
	assert_eq(menu.state, MenuController.GameState.MENU, "the menu is up")
	for i in 5:
		menu.on_play_pressed()
	assert_eq(menu.state, MenuController.GameState.PLAYING, "PLAY starts the match")
	assert_eq(menu.match_time_left, GameConfig.MATCH_LENGTH_SECS, "the timer is the full match length, not reset five times over")
	# The menu no longer drives spawning directly (the MatchController
	# sets the spawner target via bots_needed_changed) — PLAY spam must
	# not touch the spawner at all. The real "four bots, once" proof is
	# test_integration_main.gd::test_play_starts_match_and_fills_four_bots.
	assert_eq(menu._spawner.target_count, 0, "the menu does not drive the spawner")

# --- Rapid taps: PLAY AGAIN spammed restarts exactly one match ---
func test_play_again_spam_restarts_one_match() -> void:
	var menu := _make_menu()
	menu.on_play_pressed()
	menu._end_match()
	assert_true(menu._results_layer.visible, "the results screen is up")
	for i in 5:
		menu._on_play_again_pressed()
	assert_eq(menu.state, MenuController.GameState.PLAYING, "PLAY AGAIN restarts the match")
	assert_false(menu._results_layer.visible, "the results screen is hidden")
	assert_eq(menu.match_time_left, GameConfig.MATCH_LENGTH_SECS, "the timer is the full match length")

# --- Rapid taps: pause / resume / quit spammed ends clean ---
func test_pause_resume_quit_spam_ends_clean() -> void:
	var menu := _make_menu()
	menu.on_play_pressed()
	var progress: TryHardsProgress = menu.progress
	var played_before: int = progress.matches_played
	for i in 10:
		menu.pause_game()
		menu.resume_game()
	assert_eq(menu.state, MenuController.GameState.PLAYING, "ten pause/resume cycles still leave the match playing")
	assert_false(get_tree().paused, "the tree is running after the spam")
	for i in 3:
		menu.pause_game()
		menu.quit_to_menu()
	assert_eq(menu.state, MenuController.GameState.MENU, "quit lands on the menu")
	assert_false(get_tree().paused, "the tree is running after quit")
	assert_eq(progress.matches_played, played_before, "the abandoned match is not recorded")
	get_tree().paused = false

# --- Round 2 judge answers (M1 / m1 / n1 / n2) ---

func _make_bot_in_knife_range() -> BotController:
	var bot := BotController.new()
	var bshape := CollisionShape3D.new()
	var bcap := CapsuleShape3D.new()
	bcap.radius = 0.4
	bcap.height = 1.8
	bshape.shape = bcap
	bshape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(bshape)
	add_child_autofree(bot)
	# The shape sits 0.9 m above the bot origin, so the bot origin goes
	# at y 0 to centre the capsule on the camera ray (y 0.9). Facing
	# the player (rotation PI), so the slash is a plain 50, not a
	# backstab x2 — the bot's default facing points away from the
	# player, and a hit from behind doubles the damage.
	bot.global_position = Vector3(0.0, 0.0, -1.0) # 1 m ahead, inside the 1.8 m knife reach
	bot.rotation.y = PI
	return bot

func _free_thrown_grenades() -> void:
	# throw_grenade parents the grenade to the test (no current scene
	# in the harness) — free it, or it lingers as an unfreed child of
	# the test script (GUT warning, round-2 judge m2).
	for child in get_children():
		if child is Grenade:
			child.free()

# --- M1: the knife is rate-limited — mashing KNIFE cannot beat 0.4 s ---
func test_knife_mash_is_rate_limited() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.fps_camera = Camera3D.new()
	c.fps_camera.position = Vector3(0.0, 0.9, 0.0)
	add_child_autofree(c.fps_camera)
	var bot := _make_bot_in_knife_range()
	bot.combat.can_be_downed = false # this test counts the kill, not a down
	# Two physics frames: one is a race — the bot's body is sometimes
	# not in the physics space yet when the ray runs (the mash test
	# failed red on a single frame while the stab test passed). Two
	# frames guarantees a full step with the body registered (the bot
	# walks 0.16 m in that time, still inside the 1.8 m reach).
	await get_tree().physics_frame
	await get_tree().physics_frame
	c.knife_slash()
	c._tick_pending_melee(PlayerCombat.melee_contact_delay(GameConfig.KNIFE_SLASH_SECS))
	assert_eq(bot.health, 50.0, "one slash deals 50 damage at contact")
	c.knife_slash() # mashed immediately — inside the 0.4 s cadence
	assert_eq(bot.health, 50.0, "a second slash inside the cadence deals nothing")
	c.knife_slash()
	assert_eq(bot.health, 50.0, "a third mashed slash deals nothing either")
	c._process(0.5) # past the 0.4 s cadence
	c.knife_slash()
	c._tick_pending_melee(PlayerCombat.melee_contact_delay(GameConfig.KNIFE_SLASH_SECS))
	assert_eq(bot.health, 0.0, "after the cadence the slash lands and kills the bot")
	assert_eq(c.kills, 1, "the knife kill counts")

# --- M1: a stab cannot bypass a slash's cooldown (one shared timer) ---
func test_knife_stab_shares_the_melee_cooldown() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.fps_camera = Camera3D.new()
	c.fps_camera.position = Vector3(0.0, 0.9, 0.0)
	add_child_autofree(c.fps_camera)
	var bot := _make_bot_in_knife_range()
	bot.combat.can_be_downed = false # this test counts the kill, not a down
	# Two physics frames, same race as the mash test above: one frame
	# sometimes leaves the bot's body out of the physics space.
	await get_tree().physics_frame
	await get_tree().physics_frame
	c.knife_slash()
	c._tick_pending_melee(PlayerCombat.melee_contact_delay(GameConfig.KNIFE_SLASH_SECS))
	assert_eq(bot.health, 50.0, "one slash deals 50 damage at contact")
	c.knife_stab() # stab inside the slash's 0.4 s — refused
	assert_eq(bot.health, 50.0, "a stab inside the shared cooldown deals nothing")
	c._process(0.5)
	c.knife_stab()
	c._tick_pending_melee(PlayerCombat.melee_contact_delay(GameConfig.KNIFE_STAB_SECS))
	assert_eq(bot.health, 0.0, "after the cadence the 65-damage stab kills the 50-health bot")
	assert_eq(c.kills, 1, "the stab kill counts")

# --- m1: throwing the last grenade mid-reload keeps the reload ---
func test_last_grenade_throw_mid_reload_keeps_reload() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.fps_camera = Camera3D.new()
	add_child_autofree(c.fps_camera)
	c.previous_weapon = WeaponDefs.WeaponKind.MP5
	c.ammo_in_mag = 5
	c.start_reload()
	assert_true(c.is_reloading, "the reload started")
	c.throw_grenade(0.5)
	_free_thrown_grenades()
	assert_eq(c.grenades, 0, "the grenade was thrown")
	assert_true(c.is_reloading, "the throw did not cancel the reload")
	assert_eq(c.current_weapon, WeaponDefs.WeaponKind.AK, "no auto-swap mid-reload — the rifle stays")
	c._process(3.0)
	assert_eq(c.ammo_in_mag, 30, "the reload finishes with a full mag")
	assert_false(c.is_reloading, "the reload clears")

# --- m1: the auto-swap still happens when NOT reloading (preserved) ---
func test_last_grenade_throw_swaps_when_not_reloading() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.fps_camera = Camera3D.new()
	add_child_autofree(c.fps_camera)
	c.previous_weapon = WeaponDefs.WeaponKind.MP5
	assert_eq(c.current_weapon, WeaponDefs.WeaponKind.AK, "starting on the AK")
	c.throw_grenade(0.5)
	_free_thrown_grenades()
	assert_eq(c.grenades, 0, "the grenade was thrown")
	assert_eq(c.current_weapon, WeaponDefs.WeaponKind.MP5, "the last grenade still auto-switches back when not reloading")

# --- n1: ADS does not survive death ---
func test_ads_clears_on_respawn() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.toggle_ads(true)
	assert_true(c.is_ads, "ADS is on")
	c.apply_damage(999.0, false)
	assert_true(c.is_dead, "the player died while aiming")
	c._process(0.016) # instant respawn
	assert_false(c.is_dead, "respawned")
	assert_false(c.is_ads, "respawn clears ADS — no aimed-down-sights spawn")

# --- n2: dying clears the reload — no refill on the corpse ---
func test_die_clears_reload_no_corpse_refill() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.ammo_in_mag = 5
	c.start_reload()
	assert_true(c.is_reloading, "the reload started")
	c.apply_damage(999.0, false)
	assert_true(c.is_dead, "the player died mid-reload")
	assert_false(c.is_reloading, "death clears the reload immediately")
	c._respawn_timer = 10.0 # hold the corpse down past the reload time
	c._process(3.0)
	assert_eq(c.ammo_in_mag, 5, "no phantom refill fires on the corpse")
	assert_false(c.is_reloading, "still no reload in flight on the corpse")
	c._process(10.0) # the respawn finally lands
	assert_false(c.is_dead, "respawned")
	assert_eq(c.ammo_in_mag, 30, "the respawn refills the mag, not the abandoned reload")

# --- Keyboard only: holding W drives the stick forward ---
func test_keyboard_w_drives_movement() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.wire_player(m, c, null)
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.physical_keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events() # parse alone buffers the event in the GUT tree — flush so the state lands now
	# The key state only lands after the input flush (two frames in
	# the probe) — an immediate read still sees the key up.
	await get_tree().physics_frame
	await get_tree().physics_frame
	ui._physics_process(1.0 / 60.0)
	assert_true(m.move_input.y > 0.0, "W moves the player forward with no touch input at all")
	var release := InputEventKey.new()
	release.keycode = KEY_W
	release.physical_keycode = KEY_W
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	await get_tree().physics_frame
	await get_tree().physics_frame
	ui._physics_process(1.0 / 60.0)
	assert_almost_eq(m.move_input.y, 0.0, 0.001, "releasing W stops the movement")

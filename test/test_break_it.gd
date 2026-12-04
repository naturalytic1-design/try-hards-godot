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
	# Drive LOADING -> MENU (the warm-up frame budget).
	menu._deadline_set = true
	menu._preload_frames_left = 0
	menu._process(0.016)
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
	assert_true(menu._spawning_bots, "bots are spawning once")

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

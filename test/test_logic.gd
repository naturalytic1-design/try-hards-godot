## Logic tests — the 6 Properties from .100x/project.md.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
## Postconditions: firing lowers ammo by exactly 1; a bot hit lowers that
## bot's health by the weapon damage; a dead bot stops moving.
## Invariants: health and ammo never go negative; the player never leaves
## the arena bounds; the match timer never goes below 0.
## Liveness: from the menu the player can reach the arena within one tap.
extends GutTest

var _floor: StaticBody3D

func before_each() -> void:
	# A floor so is_on_floor() is true for the movement tests.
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

func _step_movement(m: PlayerMovement, frames: int = 120) -> void:
	for i in range(frames):
		m._physics_process(1.0 / 60.0)

# --- Postcondition: firing lowers ammo by exactly 1 ---
func test_fire_lowers_ammo_by_exactly_one() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	assert_eq(c.ammo_in_mag, 30, "AK starts with a full 30-round mag")
	c.try_fire(true)
	assert_eq(c.ammo_in_mag, 29, "one shot = exactly one round less")
	c._fire_timer = 0.0
	c.try_fire(true)
	assert_eq(c.ammo_in_mag, 28, "second shot = exactly one more round less")

func test_fire_with_no_ammo_does_not_go_negative() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.ammo_in_mag = 1
	c._fire_timer = 0.0
	c.try_fire(true)
	assert_eq(c.ammo_in_mag, 0, "last round fires to exactly 0")
	c._fire_timer = 0.0
	c.try_fire(true)
	assert_eq(c.ammo_in_mag, 0, "firing on empty never goes negative")
	# The two fires above end with a reload in flight (the last round
	# auto-starts one), which would mask a missing empty-mag guard —
	# so fire once more from a bare empty mag with no reload running.
	c.ammo_in_mag = 0
	c.is_reloading = false
	c._reload_timer = 0.0
	c._fire_timer = 0.0
	c.try_fire(true)
	assert_eq(c.ammo_in_mag, 0, "firing a bare empty mag never goes negative")

func test_reload_refills_mag() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.ammo_in_mag = 1
	c._fire_timer = 0.0
	c.try_fire(true)
	assert_true(c.is_reloading, "empty mag auto-starts a reload")
	c._process(3.0)
	assert_eq(c.ammo_in_mag, 30, "reload finishes with a full mag")
	assert_false(c.is_reloading, "reload flag clears")

# --- Postcondition: a bot hit lowers health by the weapon damage ---
func test_bot_hit_lowers_health_by_weapon_damage() -> void:
	var bot := BotController.new()
	# A capsule, like the bot template in main.gd builds — without
	# it the grenade's shape query finds no body to damage.
	var bshape := CollisionShape3D.new()
	var bcap := CapsuleShape3D.new()
	bcap.radius = 0.4
	bcap.height = 1.8
	bshape.shape = bcap
	bshape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(bshape)
	add_child_autofree(bot)
	var def: Dictionary = WeaponDefs.for_kind(WeaponDefs.WeaponKind.AK)
	var dmg: float = WeaponDefs.damage_at(def, 0.0) # point blank: full 34
	assert_eq(dmg, 34.0, "AK does 34 damage at point blank")
	var killed: bool = bot.apply_damage(dmg, false, Vector3.ZERO)
	assert_false(killed, "34 damage does not kill a 100-health bot")
	assert_eq(bot.health, 66.0, "bot health drops by exactly the weapon damage")

func test_bot_health_never_negative() -> void:
	var bot := BotController.new()
	add_child_autofree(bot)
	bot.apply_damage(250.0, false, Vector3.ZERO)
	assert_eq(bot.health, 0.0, "overkill stops at exactly 0, never negative")
	bot.apply_damage(50.0, false, Vector3.ZERO)
	assert_eq(bot.health, 0.0, "hitting a dead bot keeps health at 0")

func test_dead_bot_stops_moving() -> void:
	var bot := BotController.new()
	add_child_autofree(bot)
	bot.apply_damage(100.0, false, Vector3.ZERO)
	bot._physics_process(0.016)
	assert_eq(bot.velocity, Vector3.ZERO, "a dead bot stops moving")

# --- Invariant: health never goes negative (player) ---
func test_player_health_never_negative() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	var killed: bool = c.apply_damage(999.0, false)
	assert_true(killed, "999 damage kills")
	assert_eq(c.health, 0.0, "health stops at exactly 0")
	c.apply_damage(50.0, false)
	assert_eq(c.health, 0.0, "further damage keeps health at 0")

# --- Invariant: the player never leaves the arena bounds ---
func test_player_stays_in_arena_bounds() -> void:
	var m := _make_movement()
	m.global_position = Vector3(100.0, 0.0, -100.0)
	m._physics_process(0.016)
	assert_eq(m.global_position.x, GameConfig.ARENA_HALF, "x clamps to +36")
	assert_eq(m.global_position.z, -GameConfig.ARENA_HALF, "z clamps to -36")
	m.global_position = Vector3(-100.0, 0.0, 100.0)
	m._physics_process(0.016)
	assert_eq(m.global_position.x, -GameConfig.ARENA_HALF, "x clamps to -36")
	assert_eq(m.global_position.z, GameConfig.ARENA_HALF, "z clamps to +36")

# --- Invariant: the match timer never goes below 0 ---
func test_match_timer_never_below_zero() -> void:
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
	var menu := MenuController.new()
	menu.setup(spawner, null)
	add_child_autofree(menu)
	menu.state = MenuController.GameState.PLAYING
	menu.match_time_left = 0.5
	menu._process(0.4)
	assert_almost_eq(menu.match_time_left, 0.1, 0.001, "timer counts down toward 0, never below")
	# The final tick hits 0, ends the match and REFILLS the timer for the
	# next match — the clamp (never below 0) is what this property checks.
	menu._process(0.4)
	assert_eq(menu.state, MenuController.GameState.MENU, "match over returns to the menu")
	assert_eq(menu.match_time_left, GameConfig.MATCH_LENGTH_SECS, "timer refills for the next match")
	assert_true(menu.match_time_left >= 0.0, "timer never goes below 0")

# --- Speeds: walk 4.8 / sprint 5.5 / tac sprint 7.0 ---
func test_movement_walk_speed() -> void:
	var m := _make_movement()
	m.move_input = Vector2(0.0, 0.87) # ~87% stick = walk
	_step_movement(m)
	assert_almost_eq(m.speed, GameConfig.WALK_SPEED, 0.3, "87% stick walks at 4.8 m/s")

func test_movement_sprint_speed() -> void:
	var m := _make_movement()
	m.move_input = Vector2(0.0, 1.0) # full deflection = sprint
	_step_movement(m)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "full stick sprints at 5.5 m/s")

func test_movement_tac_sprint_speed() -> void:
	var m := _make_movement()
	m.move_input = Vector2(0.0, 1.0)
	m.sprint_held = true # stick past the edge / Shift = tac sprint
	_step_movement(m)
	assert_true(m.is_tac_sprinting, "tac sprint engages")
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED, 0.3, "tac sprint runs at 7.0 m/s")

# --- Liveness: from the menu the player reaches the arena in one tap ---
func test_menu_play_reaches_arena_in_one_tap() -> void:
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
	var touch := TouchUI.new()
	add_child_autofree(touch)
	var menu := MenuController.new()
	menu.setup(spawner, touch)
	add_child_autofree(menu)
	menu.state = MenuController.GameState.MENU
	menu.on_play_pressed()
	assert_eq(menu.state, MenuController.GameState.PLAYING, "one PLAY tap starts the match")
	assert_false(menu._menu_layer.visible, "menu hides on PLAY")
	assert_true(touch.visible, "HUD shows on PLAY")

# --- Grenade: fuse explodes once, at 2.5 s ---
func test_grenade_fuse_explodes_once() -> void:
	var g := Grenade.new()
	add_child_autofree(g)
	g.init(Vector3(0.0, 0.0, 10.0), null)
	g._physics_process(3.0)
	assert_true(g._exploded, "grenade explodes after its 2.5 s fuse")
	g._physics_process(3.0)
	assert_true(g._exploded, "a spent grenade does not explode twice")

# --- Score: a kill increments the score by exactly 1 (Ask 5) ---
func test_kill_increments_score() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	assert_eq(c.kills, 0, "score starts at 0")
	c._on_kill()
	assert_eq(c.kills, 1, "one kill = score 1")
	c._on_kill()
	assert_eq(c.kills, 2, "two kills = score 2")

# --- Bots: no target, no shot (Build-stage return fire guard) ---
func test_bot_without_target_never_shoots_player() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	var bot := BotController.new()
	add_child_autofree(bot)
	bot.global_position = Vector3(0.0, 0.0, 2.0)
	# No target assigned: 5 s of sim must never touch the player.
	for i in 300:
		bot._physics_process(1.0 / 60.0)
	assert_eq(c.health, 100.0, "a target-less bot never hurts the player")

# --- Bots (Step 5): a bot that sees the player damages them through
# the shared ShotPipeline — GunData damage, not a fixed constant ---
func test_bot_with_target_damages_player() -> void:
	var m := _make_movement()
	m.collision_layer = 2
	m.collision_mask = 1
	var c := _make_combat(m)
	# §6 chest hitbox: shots resolve on hitboxes, not the capsule.
	var hb := Hitbox.new()
	hb.setup("chest", "spine_03", m, c)
	var hs := CollisionShape3D.new()
	var hcap := CapsuleShape3D.new()
	hcap.radius = 0.21
	hcap.height = 0.7
	hs.shape = hcap
	hs.position = Vector3(0.0, 1.25, 0.0)
	hb.add_child(hs)
	m.add_child(hb)
	var bot := BotController.new()
	bot.collision_layer = 2
	bot.collision_mask = 1
	var bshape := CollisionShape3D.new()
	var bcap := CapsuleShape3D.new()
	bcap.radius = 0.4
	bcap.height = 1.8
	bshape.shape = bcap
	bshape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(bshape)
	bot.position = Vector3(0.0, 0.0, 6.0)
	add_child_autofree(bot)
	bot.target_player = m
	bot.target_combat = c
	await get_tree().physics_frame # register the bodies before the raycast
	var hp_before: float = c.health
	for i in 600:
		bot._physics_process(1.0 / 60.0)
		if c.health < hp_before:
			break
	assert_lt(c.health, hp_before, "a bot that sees the player hits them")
	assert_ne(hp_before - c.health, 5.0, "damage is GunData pipeline damage, not fixed 5")

# --- Settings: save/load round-trip (Depth 2) ---
func test_settings_save_load_round_trip() -> void:
	var s := TryHardsSettings.new()
	s.look_sensitivity = 1.5
	s.volume = 0.4
	s.hip_fov = 85.0
	s.graphics = TryHardsSettings.GRAPHICS_LOW
	s.frame_rate = 30
	s.save()
	var loaded := TryHardsSettings.load_settings()
	assert_eq(loaded.look_sensitivity, 1.5, "sensitivity survives save/load")
	assert_eq(loaded.volume, 0.4, "volume survives save/load")
	assert_eq(loaded.hip_fov, 85.0, "FOV survives save/load")
	assert_eq(loaded.graphics, TryHardsSettings.GRAPHICS_LOW, "graphics level survives save/load")
	assert_eq(loaded.frame_rate, 30, "frame rate survives save/load")
	# Restore the defaults so the test does not leak into the game run.
	var d := TryHardsSettings.new()
	d.save()

# --- Progress: save/load round-trip + best tracking (Depth 3) ---
func test_progress_save_load_and_best() -> void:
	var p := TryHardsProgress.new()
	assert_true(p.record_match(2), "first match (2 kills) is the best")
	assert_eq(p.best_kills, 2, "best is 2 after the first match")
	assert_false(p.record_match(1), "1 kill does not beat 2")
	assert_true(p.record_match(5), "5 kills sets a new best")
	assert_eq(p.best_kills, 5, "best is 5 after the record match")
	assert_eq(p.matches_played, 3, "three matches counted")
	var loaded := TryHardsProgress.load_progress()
	assert_eq(loaded.best_kills, 5, "best survives save/load")
	assert_eq(loaded.matches_played, 3, "match count survives save/load")
	# Restore a clean file so the test does not leak into the game run.
	TryHardsProgress.new().save()

# --- Match end: results screen shows, best recorded, PLAY AGAIN restarts ---
func test_match_end_shows_results_and_records_best() -> void:
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
	var touch := TouchUI.new()
	add_child_autofree(touch)
	var m := _make_movement()
	var c := _make_combat(m)
	c.kills = 3
	touch.combat = c
	var menu := MenuController.new()
	menu.setup(spawner, touch)
	add_child_autofree(menu)
	menu.progress = TryHardsProgress.new()
	menu.state = MenuController.GameState.PLAYING
	menu._end_match()
	assert_true(menu._results_layer.visible, "match end shows the results screen")
	assert_true(menu.match_end_ui.table_text().contains("YOU"), "results show the local player")
	assert_true(menu.match_end_ui.table_text().contains("3"), "results show this match's 3 kills")
	assert_eq(menu.match_end_ui.winner_name(), "YOU", "the winner is the local player with kills")
	assert_eq(menu.progress.best_kills, 3, "best kills recorded")
	assert_eq(menu.progress.matches_played, 1, "match counted")
	menu._on_play_again_pressed()
	assert_false(menu._results_layer.visible, "PLAY AGAIN hides the results")
	assert_eq(menu.state, MenuController.GameState.PLAYING, "PLAY AGAIN starts a new match")
	assert_eq(c.kills, 0, "a new match starts at 0 kills")
	TryHardsProgress.new().save()

# --- Pass 3 (moment): damage flash fires on a hit, kill pops the hitmarker ---
func test_damage_flash_and_kill_pop() -> void:
	var touch := TouchUI.new()
	add_child_autofree(touch)
	touch._on_health_changed(100.0)
	assert_eq(touch._damage_flash.color.a, 0.0, "full health: no flash")
	touch._on_health_changed(95.0)
	assert_gt(touch._damage_flash.color.a, 0.0, "a 5-damage hit flashes red")
	touch._on_health_changed(100.0) # respawn refill: an increase, no flash
	assert_almost_eq(touch._damage_flash.color.a, 0.28, 0.001, "a refill does not re-flash (stays at the fading value)")
	touch._on_hit_confirmed(10.0, false, true)
	assert_true(touch._hitmarker.visible, "kill shows the hitmarker")
	assert_eq(touch._hitmarker.scale, Vector2(1.5, 1.5), "kill pops the hitmarker 1.5x")
	touch._on_hit_confirmed(10.0, false, false)
	assert_eq(touch._hitmarker.scale, Vector2.ONE, "a non-kill hit does not pop")

# --- Pass 3 answer: deaths/shots/hits + accuracy, shown on the results screen ---
func test_combat_stats_and_results_row() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	assert_eq(c.accuracy(), 0.0, "no shots fired: accuracy 0")
	c.shots = 4
	c.hits = 3
	assert_almost_eq(c.accuracy(), 0.75, 0.001, "3 of 4 shots hit: 75%")
	c._die()
	assert_eq(c.deaths, 1, "a death is counted")
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
	var touch := TouchUI.new()
	add_child_autofree(touch)
	touch.combat = c
	var menu := MenuController.new()
	menu.setup(spawner, touch)
	add_child_autofree(menu)
	menu.progress = TryHardsProgress.new()
	menu.state = MenuController.GameState.PLAYING
	menu._end_match()
	assert_eq(menu.match_end_ui.stats_text(), "DEATHS 1  •  ACCURACY 75%", "results show the stats row")
	TryHardsProgress.new().save()

# --- State: the initial state is inside its allowed range ---
func test_match_initial_state_in_range() -> void:
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
	var menu := MenuController.new()
	menu.setup(spawner, null)
	add_child_autofree(menu)
	assert_eq(menu.state, MenuController.GameState.MENU, "a fresh menu is MENU — rebuild 3 loads nothing up front, no LOADING state")
	assert_eq(menu.match_time_left, GameConfig.MATCH_LENGTH_SECS, "the timer starts at the match length")
	assert_true(menu.match_time_left >= 0.0 and menu.match_time_left <= GameConfig.MATCH_LENGTH_SECS, "the timer starts inside [0, match_length]")
	var m := _make_movement()
	var c := _make_combat(m)
	assert_eq(c.health, GameConfig.MAX_HEALTH, "health starts at max")
	assert_eq(c.ammo_in_mag, 30, "ammo starts full")
	assert_eq(c.kills, 0, "kills start at 0")
	assert_eq(c.deaths, 0, "deaths start at 0")
	assert_eq(c.shots, 0, "shots start at 0")
	assert_eq(c.hits, 0, "hits start at 0")

# --- Rebuild 3 (phone test): the home screen has exactly ONE button ---
# --- UI stream: the home screen has PLAY + HOST MATCH + JOIN MATCH + SETTINGS ---
# --- Gunsmith stream (BUILD 10): LOADOUT joins them, so five buttons ---
func test_home_screen_has_five_buttons() -> void:
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
	var touch := TouchUI.new()
	add_child_autofree(touch)
	var menu := MenuController.new()
	menu.setup(spawner, touch)
	add_child_autofree(menu)
	assert_eq(menu.state, MenuController.GameState.MENU, "the home screen opens straight onto the menu, no loading")
	var buttons: Array[Node] = menu._menu_layer.find_children("*", "Button", true, false)
	assert_eq(buttons.size(), 5, "the home screen has PLAY, LOADOUT, HOST MATCH, JOIN MATCH and SETTINGS")
	var texts: Array[String] = []
	for b in buttons:
		texts.append((b as Button).text)
	assert_true(texts.has("PLAY"), "PLAY is on the home screen")
	assert_true(texts.has("LOADOUT"), "LOADOUT is on the home screen")
	assert_true(texts.has("HOST MATCH"), "HOST MATCH is on the home screen")
	assert_true(texts.has("JOIN MATCH"), "JOIN MATCH is on the home screen")
	assert_true(texts.has("SETTINGS"), "SETTINGS is on the home screen")
	menu.on_play_pressed()
	assert_eq(menu.state, MenuController.GameState.PLAYING, "tapping PLAY takes the player to the training ground")

# --- Precondition: can_fire refuses an empty mag directly, not via the reload path ---
func test_can_fire_refuses_empty_mag() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.ammo_in_mag = 0
	assert_false(c.is_reloading, "not reloading — the ammo guard is the only thing refusing")
	assert_false(c.can_fire(), "an empty mag cannot fire")
	c.ammo_in_mag = 1
	assert_true(c.can_fire(), "one round left can fire")

# --- Review F1: a bottom-left thumb moves, it does not aim ---
func test_left_half_touch_routes_to_stick() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	var touch := TouchUI.new()
	touch.combat = c
	touch.movement = m
	add_child_autofree(touch)
	# The rest position is bottom-left, not under the KILLS label.
	assert_eq(touch._stick_base_pos, Vector2(-780.0, 360.0), "the stick rests bottom-left")
	# A press at the bottom-left (200, 900) arrives on the AimArea
	# (the base is a 280 px control at the rest position, not here).
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.pressed = true
	press.position = Vector2(200.0, 900.0)
	touch._on_aim_gui_input(press)
	assert_eq(touch._stick_touch, 0, "a left-half touch grabs the stick, not aim")
	assert_eq(touch._aim_touch, -1, "aim did not grab the left-half touch")
	# A drag toward the top of the screen moves the player forward.
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = Vector2(200.0, 800.0)
	touch._on_aim_gui_input(drag)
	assert_true(touch._stick.y > 0.0, "dragging up from the thumb origin moves forward")
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.pressed = false
	release.position = Vector2(200.0, 800.0)
	touch._on_aim_gui_input(release)
	assert_eq(touch._stick_touch, -1, "releasing the thumb frees the stick")
	# A press on the right half still aims.
	var aim_press := InputEventScreenTouch.new()
	aim_press.index = 1
	aim_press.pressed = true
	aim_press.position = Vector2(1500.0, 500.0)
	touch._on_aim_gui_input(aim_press)
	assert_eq(touch._aim_touch, 1, "a right-half touch aims")
	assert_eq(touch._stick_touch, -1, "a right-half touch does not grab the stick")

# --- Review F5: swapping keeps each weapon's mag; the Glock is semi-auto ---
func test_swap_keeps_each_weapons_mag() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.previous_weapon = WeaponDefs.WeaponKind.GLOCK # the default previous is the MP5; this test swaps AK <-> Glock.
	assert_eq(c.ammo_in_mag, 30, "AK starts full")
	c._fire_timer = 0.0
	c.try_fire(true, true)
	assert_eq(c.ammo_in_mag, 29, "one AK round fired")
	c._draw_timer = 0.0
	c.swap_weapon() # to the Glock
	assert_eq(c.current_weapon, WeaponDefs.WeaponKind.GLOCK, "swapped to the Glock")
	assert_eq(c.ammo_in_mag, 20, "the Glock starts full")
	c._draw_timer = 0.0
	c._fire_timer = 0.0
	c.try_fire(true, true)
	assert_eq(c.ammo_in_mag, 19, "one Glock round fired")
	c._draw_timer = 0.0
	c.swap_weapon() # back to the AK
	assert_eq(c.current_weapon, WeaponDefs.WeaponKind.AK, "swapped back to the AK")
	assert_eq(c.ammo_in_mag, 29, "the AK kept its 29 rounds — swapping does not refill")

func test_glock_fires_only_on_press_edge() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.current_weapon = WeaponDefs.WeaponKind.GLOCK
	c.previous_weapon = WeaponDefs.WeaponKind.AK
	c.ammo_in_mag = 20
	c._fire_timer = 0.0
	c.try_fire(true, false) # held, no press edge
	assert_eq(c.ammo_in_mag, 20, "holding FIRE does not fire the semi-auto Glock")
	c._fire_timer = 0.0
	c.try_fire(true, true) # the press edge
	assert_eq(c.ammo_in_mag, 19, "one press fires one round")
	c._fire_timer = 0.0
	c.try_fire(true, false) # still held, no new press
	assert_eq(c.ammo_in_mag, 19, "holding FIRE after the press fires nothing more")

# --- Review F9: a grenade kill counts ---
func test_grenade_kill_counts() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	var bot := BotController.new()
	# A capsule, like the bot template in main.gd builds — without
	# it the grenade's shape query finds no body to damage.
	var bshape := CollisionShape3D.new()
	var bcap := CapsuleShape3D.new()
	bcap.radius = 0.4
	bcap.height = 1.8
	bshape.shape = bcap
	bshape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(bshape)
	add_child_autofree(bot)
	bot.global_position = Vector3(0.0, 0.9, 5.0)
	bot.apply_damage(50.0, false, Vector3.ZERO) # 50 health left; a centre grenade does 98
	var g := Grenade.new()
	add_child_autofree(g)
	g.global_position = Vector3(0.0, 0.9, 5.0)
	g.init(Vector3.ZERO, c)
	await get_tree().physics_frame # let the bodies register before the shape query
	g._explode()
	assert_eq(bot.health, 0.0, "the grenade killed the bot")
	assert_eq(c.kills, 1, "the grenade kill counts on the score")
	assert_eq(c.hits, 1, "the grenade hit credits accuracy")

# --- Round 3: pause / resume / quit (F2) ---
func test_pause_resume_quit() -> void:
	var spawner := BotSpawner.new()
	add_child_autofree(spawner)
	var menu := MenuController.new()
	menu.setup(spawner, null)
	add_child_autofree(menu)
	assert_eq(menu.state, MenuController.GameState.MENU, "the menu starts in MENU (no loading)")
	menu.on_play_pressed()
	assert_eq(menu.state, MenuController.GameState.PLAYING, "PLAY starts the match")
	var progress := TryHardsProgress.new()
	menu.progress = progress
	var played_before: int = progress.matches_played
	# Pause: the state flips and the tree freezes.
	menu.pause_game()
	assert_eq(menu.state, MenuController.GameState.PAUSED, "pause flips the state to PAUSED")
	assert_true(get_tree().paused, "pause freezes the tree")
	# Resume: back to PLAYING, tree running again.
	menu.resume_game()
	assert_eq(menu.state, MenuController.GameState.PLAYING, "resume returns to PLAYING")
	assert_false(get_tree().paused, "resume unfreezes the tree")
	# Quit: back to MENU, tree running, and the abandoned match is
	# NOT recorded (matches_played does not move).
	menu.pause_game()
	menu.quit_to_menu()
	assert_eq(menu.state, MenuController.GameState.MENU, "quit returns to MENU")
	assert_false(get_tree().paused, "quit unfreezes the tree")
	assert_eq(progress.matches_played, played_before, "an abandoned match is not recorded as played")
	# Safety: never leave the tree paused for the next test.
	get_tree().paused = false

# --- Round 3: NADES count + spent state (F5), weapon name (F6), ammo count (F11) ---
func _make_touch_ui(combat: PlayerCombat, movement: PlayerMovement) -> TouchUI:
	var ui := TouchUI.new()
	add_child_autofree(ui) # _ready builds the HUD (labels + buttons)
	ui.wire_player(movement, combat, null)
	return ui

func test_nades_button_shows_count_and_dims_when_spent() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.fps_camera = Camera3D.new()
	add_child_autofree(c.fps_camera)
	var ui := _make_touch_ui(c, m)
	assert_eq(ui._nades_button.text, "", "the NADES button is an icon now (BUILD 13 Stream I), not text")
	assert_eq(ui._nades_count_label.text, "x1", "one grenade per life, so the badge starts at x1")
	assert_almost_eq(ui._nades_button.modulate.a, 1.0, 0.01, "the button is fully live with a grenade left")
	# Throw it the way the button does (hold + release). ENGINE-SPEC
	# Step 1: the hold/release ride InputFrame edges and the sim
	# times the hold, so step producer + movement + combat.
	ui._grenade_held = true
	ui._physics_process(1.0 / 60.0)
	m._physics_process(1.0 / 60.0)
	c._physics_process(1.0 / 60.0)
	ui._grenade_held = false
	ui._physics_process(1.0 / 60.0)
	m._physics_process(1.0 / 60.0)
	c._physics_process(1.0 / 60.0)
	# The throw parents the grenade to the test (no current scene in
	# the harness) — free it here, or it lingers as an unfreed child
	# of the test script (GUT warning) and its fuse ticks through
	# later tests. The throw itself is what this test checks, not the
	# grenade node.
	for child in get_children():
		if child is Grenade:
			child.free()
	assert_eq(c.grenades, 0, "the throw spends the one grenade")
	assert_eq(ui._nades_count_label.text, "x0", "the badge shows x0 after the throw")
	assert_almost_eq(ui._nades_button.modulate.a, 0.4, 0.01, "the button dims when spent")
	# Respawn refills the grenade — the button comes back live.
	c._respawn()
	assert_eq(ui._nades_count_label.text, "x1", "respawn refills the grenade, so the badge shows x1 again")
	assert_almost_eq(ui._nades_button.modulate.a, 1.0, 0.01, "the button is live again after respawn")

func test_weapon_label_names_the_weapon() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	var ui := _make_touch_ui(c, m)
	assert_eq(ui._weapon_label.text, "AK • AUTO", "the HUD names the starting weapon")
	c.swap_weapon() # previous_weapon defaults to MP5
	assert_eq(ui._weapon_label.text, "MP5 • AUTO", "after SWAP the HUD names the MP5")
	c.swap_weapon()
	assert_eq(ui._weapon_label.text, "AK • AUTO", "swapping back names the AK again")

func test_ammo_label_shows_mag_count_only() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	var ui := _make_touch_ui(c, m)
	assert_eq(ui._ammo_label.text, "30", "the ammo label is just the mag count, not mag/reserve")
	c.try_fire(true)
	assert_eq(ui._ammo_label.text, "29", "one shot drops the count to 29, with no redundant second number")
	assert_false(ui._ammo_label.text.contains("/"), "no '/' — there is no reserve ammo system to display")

# --- Round 5: mantle clip lookup (F2, UAL BUILD 11) ---
func test_mantle_clip_resolves_from_extra_library() -> void:
	# The mantle clip lives in the merged UAL library (ual_library.tres,
	# attached as "extra") as "ClimbUp_1m" (UAL2) — NOT in the rig GLB's
	# default library, and NOT as bare "mantle" (the Cinevva name). The
	# driver must resolve "extra/ClimbUp_1m", or play_mantle() is a
	# no-op and the player teleports onto ledges with no climb animation.
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	assert_not_null(rig_scene, "the rig GLB loads")
	var extra: AnimationLibrary = load("res://assets/characters/ual_library.tres") as AnimationLibrary
	assert_not_null(extra, "the extra library loads")
	assert_true(extra.has_animation("ClimbUp_1m"), "the UAL library holds the ClimbUp_1m mantle clip")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	assert_true(anim._has_mantle, "after setup the driver knows the mantle clip (extra/ClimbUp_1m)")
	# The Mantle OneShot node is wired into the Alive BlendTree (the
	# root is the Life StateMachine; Alive holds the locomotion chain).
	assert_not_null(anim.anim_tree, "the animation tree exists")
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	assert_not_null(life, "the tree root is the Life state machine")
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	assert_not_null(alive, "the Alive state holds the locomotion BlendTree")
	assert_true(alive.has_node("MantleShot"), "the Mantle OneShot is in the BlendTree")
	# Firing it does not error (the request is consumed on the next frame).
	anim.play_mantle(false)

# --- Round-6 F7: a dummy hit shows the hitmarker, no damage, no score ---
func test_dummy_hit_shows_hitmarker_no_damage_no_score() -> void:
	var builder := ArenaBuilder.new()
	add_child_autofree(builder)
	var root := Node3D.new()
	add_child_autofree(root)
	var dummy: Node = builder._add_dummy(root, Vector3(30.0, 0.0, 0.0))
	assert_true(dummy.is_in_group("dummy"), "a built dummy is in group dummy")
	assert_not_null(dummy.get_node_or_null("TargetDisc"), "the dummy has a named red target disc")
	var m := _make_movement()
	var c := _make_combat(m)
	var seen: Array = []
	c.hit_confirmed.connect(func(dmg: float, head: bool, killed: bool) -> void: seen.append([dmg, head, killed]))
	c._register_dummy_hit(dummy)
	assert_eq(c.hits, 1, "a dummy hit counts toward accuracy")
	assert_eq(c.kills, 0, "a dummy hit gives no score")
	assert_eq(seen.size(), 1, "the hitmarker signal fired once")
	assert_eq(seen[0][0], 0.0, "a dummy hit deals 0 damage")
	assert_false(seen[0][2], "a dummy hit is never a kill")

# --- Stream E (BUILD 12): the Round-6 F2 hold is GONE. The hold kept
# bots frozen until the player crossed z = 20 — a stopgap until the
# hunting-bot AI arrived. Stream E IS that AI, so a bot now hunts a
# stationary player from the first frame instead of waiting in silence
# (Stream F: a player who stood still at the south spawn took NO
# damage for a full 5-minute match under the hold). This test replaces
# test_bots_hold_until_player_advances: the bot must move toward a
# stationary player south of the old hold line, not stand still.
func test_bots_hunt_stationary_player() -> void:
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	floor_shape.shape = box
	floor_shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_shape)
	add_child_autofree(floor_body)
	var bot := BotController.new()
	var bshape := CollisionShape3D.new()
	var bcap := CapsuleShape3D.new()
	bcap.radius = 0.4
	bcap.height = 1.8
	bshape.shape = bcap
	bshape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(bshape)
	add_child_autofree(bot)
	bot.init_bot(BotController.BotPattern.WALK, Vector3(0.0, 0.9, 2.0), 180.0)
	var player := Node3D.new()
	player.position = Vector3(0.0, 0.0, 27.0)
	add_child_autofree(player)
	bot.target_player = player
	var start: Vector3 = bot.global_position
	for i in range(120):
		bot._physics_process(1.0 / 60.0)
	# XZ only: a direct _physics_process call sinks the bot ~0.5 m
	# vertically before the floor registers — the hunt is about
	# horizontal movement, not settling.
	var moved_xz: float = Vector2(bot.global_position.x, bot.global_position.z).distance_to(Vector2(start.x, start.z))
	assert_true(moved_xz > 1.0, "a bot hunts a stationary player south of z = 20 instead of holding still")

# --- Phone test, 2026-12-04: the player walks north past the old ramp foot ---
# The shipped ramp was built backwards (high end at the south, z = 12),
# so walking straight north from spawn wedged the player at z = 12.02
# and the view juddered against the slab. The ramp is gone; the centre
# lane from spawn to the keep wall must be walkable. This test drives
# the real arena + player north and asserts he gets past z = 10.
func test_player_walks_past_ramp_foot_to_keep() -> void:
	var builder := ArenaBuilder.new()
	add_child_autofree(builder)
	builder.build()
	var m := _make_movement()
	m.global_position = Vector3(0.0, 1.2, 27.0)
	await get_tree().physics_frame # register the bodies before move_and_slide
	m.move_input = Vector2(0.0, 1.0) # full stick forward, straight north
	var min_z := 27.0
	for i in range(600): # 10 s at 60 Hz; 27 m at 4.8 m/s takes ~4.5 s
		m._physics_process(1.0 / 60.0)
		min_z = minf(min_z, m.global_position.z)
	assert_true(min_z < 10.0, "the player walks past the old ramp foot (z = 12) — reached z = %.2f" % min_z)
	assert_true(m.global_position.z < 10.0, "the player ends north of the old wedge, at the keep wall (z = %.2f)" % m.global_position.z)
	assert_true(m.global_position.y > -1.0, "the player never falls through the floor (y = %.2f)" % m.global_position.y)

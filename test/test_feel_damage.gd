## Feel damage-numbers tests — FeelDamageNumbers (gap #8a).
## Covers: spawn shows the right value, kill/headshot styling, the
## 8-number pool cap (oldest reused), fade-out after the lifetime,
## and the crosshair pulse (scales up, returns to 1.0).
extends GutTest

const STEP := 1.0 / 60.0

var _dn: FeelDamageNumbers


func before_each() -> void:
	_dn = FeelDamageNumbers.new()
	add_child_autofree(_dn)


func after_each() -> void:
	_dn = null


func _step(frames: int) -> void:
	for i in range(frames):
		_dn._process(STEP)


func test_spawn_shows_damage_value() -> void:
	var l: Label = _dn.show_damage_number(Vector2(960, 540), 34.0)
	assert_eq(_dn.active_count(), 1, "one number live after one hit")
	assert_eq(l.text, "34", "number shows the damage dealt")
	assert_true(l.visible, "number is visible")
	assert_eq(_dn.total_spawned(), 1)


func test_zero_damage_dummy_hit_still_shows() -> void:
	var l: Label = _dn.show_damage_number(Vector2(100, 100), 0.0)
	assert_eq(l.text, "0", "a dummy hit shows 0, like its hitmarker")
	assert_true(l.visible)


func test_kill_is_red_and_bigger() -> void:
	var l: Label = _dn.show_damage_number(Vector2(960, 540), 98.0, true)
	assert_eq(l.get_theme_color("font_color"), FeelDamageNumbers.COL_KILL, "kill number is red")
	assert_eq(l.get_theme_font_size("font_size"), FeelDamageNumbers.KILL_SIZE, "kill number is bigger")


func test_headshot_is_orange_red() -> void:
	var l: Label = _dn.show_damage_number(Vector2(960, 540), 68.0, false, true)
	assert_eq(l.get_theme_color("font_color"), FeelDamageNumbers.COL_HEADSHOT, "headshot number is orange-red, not gold")


func test_numbers_fade_and_free_after_lifetime() -> void:
	_dn.show_damage_number(Vector2(960, 540), 25.0)
	_step(30) # 0.5 s: still alive (fade starts at 0.5 s)
	assert_eq(_dn.active_count(), 1, "number alive at the fade start")
	_step(40) # 1.16 s total > 0.9 s lifetime
	assert_eq(_dn.active_count(), 0, "number freed after its lifetime")


func test_numbers_rise_while_alive() -> void:
	var l: Label = _dn.show_damage_number(Vector2(960, 540), 25.0)
	var y0: float = l.position.y
	_step(30)
	assert_true(l.position.y < y0, "number floats upward while alive")


func test_pool_caps_at_eight_and_reuses_oldest() -> void:
	var first: Label = _dn.show_damage_number(Vector2(100, 100), 10.0)
	for i in range(9):
		_dn.show_damage_number(Vector2(200 + i * 10, 200), 10.0)
	assert_eq(_dn.active_count(), FeelDamageNumbers.POOL_SIZE, "never more than 8 live numbers")
	assert_eq(_dn.total_spawned(), 10, "all 10 spawns counted")
	assert_eq(first.text, "10", "oldest slot was reused for the 9th spawn")
	# The reused slot is the FIRST label: it was respawned, so it is
	# still visible (its age restarted) — the cap is about slots, not
	# about dropping hits.
	assert_true(first.visible)


func test_pulse_crosshair_scales_and_returns() -> void:
	var cross := Label.new()
	cross.size = Vector2(24, 24)
	add_child_autofree(cross)
	_dn.pulse_crosshair(cross)
	assert_true(cross.scale.x > 1.0, "pulse starts above 1.0")
	_step(4) # ~0.07 s: near the peak, still above 1.0
	assert_true(cross.scale.x > 1.0, "pulse still up mid-way")
	_step(10) # past 0.12 s
	assert_eq(cross.scale, Vector2.ONE, "crosshair back to 1.0 after the pulse")


func test_pulse_null_target_never_crashes() -> void:
	_dn.pulse_crosshair(null)
	_step(10)
	assert_eq(_dn.active_count(), 0, "null pulse is a no-op, nothing breaks")

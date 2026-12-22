## Feel HUD-layout tests — FeelHudLayout (gap #8e).
## Covers: defaults match TouchUI.BTN_LAYOUT, overrides win, reset
## (per-button and all), unknown buttons refused, and the
## to_dict/from_dict round-trip used by settings persistence.
extends GutTest


func test_defaults_match_touch_ui() -> void:
	var layout := FeelHudLayout.new()
	var fire: Dictionary = layout.button_rect("FIRE")
	assert_eq(fire["pos"], Vector2(812.0, 163.0), "FIRE default pos is TouchUI's twin spot")
	assert_eq(fire["size"], Vector2(170.0, 170.0), "FIRE default size is TouchUI's")
	assert_eq(fire["opacity"], 1.0)
	var stick: Dictionary = layout.button_rect("JOYSTICK")
	assert_eq(stick["pos"], FeelHudLayout.DEFAULT_JOYSTICK_POS)
	assert_eq(stick["size"], Vector2(248, 248))
	for name in FeelHudLayout.KNOWN_BUTTONS:
		assert_true((layout.button_rect(name)["size"] as Vector2).length() > 0.0, "%s has a default size" % name)


func test_set_button_override_wins() -> void:
	var layout := FeelHudLayout.new()
	assert_true(layout.set_button("FIRE", Vector2(100, -100), 1.5, 0.8))
	var fire: Dictionary = layout.button_rect("FIRE")
	assert_eq(fire["pos"], Vector2(100, -100))
	assert_eq(fire["size"], Vector2(255, 255), "1.5x scales the 170 px twin FIRE button")
	assert_eq(fire["opacity"], 0.8)
	assert_true(layout.has_override("FIRE"))
	assert_false(layout.has_override("JUMP"), "untouched buttons have no override")


func test_set_button_clamps() -> void:
	var layout := FeelHudLayout.new()
	layout.set_button("ADS", Vector2(5000, -5000), 9.0, 0.0)
	var ads: Dictionary = layout.button_rect("ADS")
	assert_eq(ads["pos"], Vector2(960, -540), "position clamps to the reference screen")
	assert_eq(ads["size"], Vector2(264, 264), "scale clamps to 2.0x of the 132 px twin ADS button")
	assert_eq(ads["opacity"], 0.2, "opacity clamps to the 0.2 floor")


func test_unknown_button_refused() -> void:
	var layout := FeelHudLayout.new()
	assert_false(layout.set_button("ROCKET", Vector2.ZERO), "unknown buttons are refused")
	assert_false(layout.has_override("ROCKET"))
	assert_eq((layout.button_rect("ROCKET")["size"] as Vector2), Vector2.ZERO, "unknown button has no rect")


func test_reset_button_and_reset_all() -> void:
	var layout := FeelHudLayout.new()
	layout.set_button("FIRE", Vector2(100, -100))
	layout.set_button("JUMP", Vector2(200, -200))
	layout.reset_button("FIRE")
	assert_false(layout.has_override("FIRE"), "reset_button clears one")
	assert_true(layout.has_override("JUMP"), "reset_button leaves the others")
	assert_eq((layout.button_rect("FIRE")["pos"] as Vector2), Vector2(812.0, 163.0), "FIRE is back to default")
	layout.reset_all()
	assert_false(layout.has_override("JUMP"), "reset_all clears everything")


func test_to_dict_from_dict_round_trip() -> void:
	var layout := FeelHudLayout.new()
	layout.set_button("FIRE", Vector2(100, -100), 1.5, 0.8)
	layout.set_button("JOYSTICK", Vector2(-600, 300), 1.2)
	var back := FeelHudLayout.from_dict(layout.to_dict())
	assert_eq((back.button_rect("FIRE")["pos"] as Vector2), Vector2(100, -100))
	assert_eq((back.button_rect("FIRE")["size"] as Vector2), Vector2(255, 255))
	assert_eq(back.button_rect("FIRE")["opacity"], 0.8)
	assert_eq((back.button_rect("JOYSTICK")["pos"] as Vector2), Vector2(-600, 300))
	assert_false(back.has_override("JUMP"), "round-trip keeps only the overrides")


func test_from_dict_drops_garbage() -> void:
	var back := FeelHudLayout.from_dict({
		"ROCKET": {"pos": [0, 0], "scale": 1.0, "opacity": 1.0},
		"FIRE": "not a dict",
		"JUMP": {"scale": 1.0}, # no position at all
		"ADS": {"pos": [50.0, -50.0], "scale": 1.0, "opacity": 1.0},
	})
	assert_false(back.has_override("ROCKET"), "unknown button dropped")
	assert_false(back.has_override("FIRE"), "non-dict entry dropped")
	assert_false(back.has_override("JUMP"), "entry without a position dropped")
	assert_true(back.has_override("ADS"), "the good entry survives")
	assert_eq((back.button_rect("ADS")["pos"] as Vector2), Vector2(50, -50))


func test_from_dict_empty_is_defaults() -> void:
	var back := FeelHudLayout.from_dict({})
	assert_true(back.overrides.is_empty())
	assert_eq((back.button_rect("FIRE")["pos"] as Vector2), Vector2(812.0, 163.0))

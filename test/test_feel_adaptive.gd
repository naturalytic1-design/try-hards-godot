## Feel adaptive-quality tests — FeelAdaptiveQuality (gap #8f).
## Covers: step-down below 45 fps, no change in the good band,
## step-up only after 3 consecutive good windows (one good window
## never bounces it back), clamps at Low/High, and the per-level
## shadow-distance / animation-rate maps.
extends GutTest


func test_step_down_below_45() -> void:
	var aq := FeelAdaptiveQuality.new()
	assert_eq(aq.evaluate(40.0, 2, 60), 1, "40 fps at High steps down to Medium")
	assert_eq(aq.evaluate(40.0, 1, 60), 0, "40 fps at Medium steps down to Low")
	assert_eq(aq.evaluate(10.0, 0, 60), 0, "never below Low")


func test_no_change_in_the_good_band() -> void:
	var aq := FeelAdaptiveQuality.new()
	assert_eq(aq.evaluate(50.0, 1, 60), 1, "50 fps holds Medium (above the step-down line)")
	assert_eq(aq.evaluate(55.0, 2, 60), 2, "55 fps holds High")
	assert_eq(aq.evaluate(45.0, 1, 60), 1, "exactly 45 holds — the line is strictly below")


func test_step_up_needs_three_good_windows() -> void:
	var aq := FeelAdaptiveQuality.new()
	assert_eq(aq.evaluate(59.0, 0, 60), 0, "one good window: no step up")
	assert_eq(aq.evaluate(59.0, 0, 60), 0, "two good windows: still no step up")
	assert_eq(aq.evaluate(59.0, 0, 60), 1, "three consecutive good windows: step up")
	assert_eq(aq.evaluate(59.0, 1, 60), 1, "the counter resets after the step")
	assert_eq(aq.evaluate(59.0, 2, 60), 2, "never above High")


func test_a_bad_window_resets_the_good_counter() -> void:
	var aq := FeelAdaptiveQuality.new()
	aq.evaluate(59.0, 0, 60)
	aq.evaluate(59.0, 0, 60)
	assert_eq(aq.evaluate(40.0, 0, 60), 0, "a bad window at Low stays Low...")
	aq.evaluate(59.0, 0, 60)
	aq.evaluate(59.0, 0, 60)
	assert_eq(aq.evaluate(59.0, 0, 60), 1, "...but the counter restarted, so three fresh good windows still step up")
	# Now prove a bad window in the middle breaks the streak:
	var aq2 := FeelAdaptiveQuality.new()
	aq2.evaluate(59.0, 0, 60)
	aq2.evaluate(59.0, 0, 60)
	aq2.evaluate(50.0, 0, 60) # good enough to hold, not good enough to count
	assert_eq(aq2.evaluate(59.0, 0, 60), 0, "the streak broke: only one good window since")


func test_step_up_threshold_is_95_percent_of_target() -> void:
	var aq := FeelAdaptiveQuality.new()
	assert_eq(aq.evaluate(56.0, 0, 60), 0, "56 fps is below 95% of 60 — does not count")
	assert_eq(aq.evaluate(57.0, 0, 60), 0, "first good window: no step up yet")
	assert_eq(aq.evaluate(57.0, 0, 60), 0, "second good window: still no step up")
	assert_eq(aq.evaluate(57.0, 0, 60), 1, "third good window at 57 fps (95% of 60): steps up")


func test_shadow_distance_map() -> void:
	assert_eq(FeelAdaptiveQuality.shadow_distance_for(0), 40.0, "Low: 40 m capped")
	assert_eq(FeelAdaptiveQuality.shadow_distance_for(1), 50.0, "Medium: 50 m capped")
	assert_eq(FeelAdaptiveQuality.shadow_distance_for(2), 60.0, "High: 60 m capped")
	assert_eq(FeelAdaptiveQuality.shadow_distance_for(99), 60.0, "out of range clamps to High")
	assert_eq(FeelAdaptiveQuality.shadow_distance_for(-1), 40.0, "out of range clamps to Low")


func test_animation_rate_map() -> void:
	assert_eq(FeelAdaptiveQuality.animation_rate_for(0), 2, "Low: quarter rate")
	assert_eq(FeelAdaptiveQuality.animation_rate_for(1), 1, "Medium: half rate")
	assert_eq(FeelAdaptiveQuality.animation_rate_for(2), 0, "High: full rate")


func test_holds_target() -> void:
	assert_true(FeelAdaptiveQuality.holds_target(45.0))
	assert_false(FeelAdaptiveQuality.holds_target(44.9))

## Perf emergency 2026-12-23: flagship ran 8 FPS on v0.5.2 because
## auto-select started High (native render + SSAO/glow + 2K textures
## + occlusion + native viewmodel), adaptive feeding was PLAYING-only
## with 2 s windows needing 2 bad windows, and the FPS cap ignored
## panel refresh. Safe default now: Medium max start on every
## device, occlusion off, VM scale tiers, 1 s adaptive windows
## (down on first bad, up slow), refresh-clamped cap, one-time
## migration capping pre-fix saves. Pure logic + settings only —
## phone FPS is Patrick's playtest, never faked from llvmpipe.
extends GutTest

const TEST_PATH := "user://test_perf_graphics_dec23.cfg"

func _feed(aq: FeelAdaptiveQuality, frame_ms: float, seconds: float,
		level: int, target_fps: int = 60) -> int:
	var frames := int(seconds * 1000.0 / frame_ms)
	for i in frames:
		level = aq.feed_frame(frame_ms, level, target_fps)
	return level

func test_flagship_auto_starts_medium_max() -> void:
	# The exact v0.5.2 failure: 12 GB flagship, QHD panel.
	assert_eq(FeelAdaptiveQuality.auto_level_for(12.0, 8, "Adreno 750", 4.5), 1,
		"flagship auto-starts Medium, never High")
	assert_eq(FeelAdaptiveQuality.auto_level_for(16.0, 8, "Mali-G720"), 1)
	assert_eq(FeelAdaptiveQuality.auto_level_for(8.0, 8, "Adreno 650"), 1)
	# Weak devices still drop to Low.
	assert_eq(FeelAdaptiveQuality.auto_level_for(4.0, 8, "Adreno 650"), 0)
	assert_eq(FeelAdaptiveQuality.auto_level_for(6.0, 8, "Mali-G52"), 0)

func test_safe_default_profile() -> void:
	var med := FeelAdaptiveQuality.profile_for(1) # the default start
	assert_eq(float(med["render_scale"]), 0.70, "default render scale 0.70")
	assert_eq(float(med["vm_render_scale"]), 0.75, "viewmodel viewport scaled")
	assert_false(bool(med["ssao"]), "SSAO off by default")
	assert_false(bool(med["glow"]), "glow off by default")
	assert_false(bool(med["occlusion"]), "occlusion off")
	assert_false(bool(med["shadows"]), "dynamic sun shadows off (baked)")
	assert_lte(float(med["shadow_distance"]), 50.0, "shadow distance capped")
	assert_lte(int(med["shadow_atlas"]), 256, "shadow atlas capped")
	assert_lte(int(med["particle_total"]), 210, "particles capped at default")
	var high := FeelAdaptiveQuality.profile_for(2) # opt-in only
	assert_eq(float(high["render_scale"]), 0.85, "High capped below native")
	assert_false(bool(high["occlusion"]), "occlusion off even on High")
	assert_lte(float(high["shadow_distance"]), 60.0)

func test_texture_tier_medium_max_by_default() -> void:
	# Default/current level is Medium: 1K variants, never the 2K set.
	assert_eq(FeelAdaptiveQuality.current_level, 1, "boot level Medium")
	var p := TextureTiers.path("res://assets/textures/meshy_container_diff", 1)
	assert_true(p.ends_with("_1k.jpg"), "Medium texture tier is 1K: %s" % p)
	var low := TextureTiers.path("res://assets/textures/meshy_container_diff", 0)
	assert_true(low.ends_with("_512.jpg"), "Low texture tier is 512: %s" % low)

func test_adaptive_rescues_8fps_fast() -> void:
	# 125 ms frames = 8 FPS vs a 60 target, default grace.
	var aq := FeelAdaptiveQuality.new()
	aq.reset_adaptive(1) # Medium ceiling (safe default start)
	assert_eq(_feed(aq, 125.0, 2.0, 1), 0,
		"8 FPS: Medium -> Low inside ~2 s (grace + one 1 s window)")

func test_adaptive_steps_down_under_45fps_in_one_window() -> void:
	var aq := FeelAdaptiveQuality.new()
	aq.reset_adaptive(2, 0.0)
	# 25 ms = 40 FPS < 45: first bad window steps down.
	assert_eq(_feed(aq, 25.0, 1.1, 2), 1, "40 FPS steps down in ~1 s")
	# Still bad past the short cooldown: keeps falling to Low.
	assert_eq(_feed(aq, 25.0, 4.0, 1), 0, "sustained 40 FPS reaches Low")

func test_adaptive_step_up_is_slow() -> void:
	var aq := FeelAdaptiveQuality.new()
	aq.reset_adaptive(2, 0.0)
	var level := _feed(aq, 25.0, 1.1, 2) # step down to Medium
	assert_eq(level, 1)
	# Perfect 10 ms frames: 10 s of headroom must NOT bounce back
	# (needs 6 good windows AND 30 s since the change).
	assert_eq(_feed(aq, 10.0, 10.0, level), 1, "no fast bounce up")
	# After ~30 s of sustained headroom it recovers one step.
	assert_eq(_feed(aq, 10.0, 25.0, level), 2, "slow recovery to ceiling")

func test_fps_cap_clamped_to_refresh() -> void:
	assert_eq(FeelAdaptiveQuality.fps_cap_for(120, 60.0), 60,
		"120 setting on 60 Hz panel caps at 60")
	assert_eq(FeelAdaptiveQuality.fps_cap_for(90, 120.0), 90)
	assert_eq(FeelAdaptiveQuality.fps_cap_for(60, 60.0), 60)
	assert_eq(FeelAdaptiveQuality.fps_cap_for(30, 120.0), 30)

func test_old_save_migrated_to_safe_default() -> void:
	# Pre-fix save: auto-High, 120 FPS, native override, High fx.
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "level", 2)
	cfg.set_value("graphics", "frame_rate", 120)
	cfg.set_value("graphics", "render_scale_override", 1.0)
	cfg.set_value("graphics", "effects_quality", 2)
	cfg.set_value("graphics", "shadow_distance", 80.0)
	assert_eq(cfg.save(TEST_PATH), OK)
	var s := TryHardsSettings.load_settings(TEST_PATH)
	assert_eq(s.graphics, TryHardsSettings.GRAPHICS_MEDIUM,
		"old High save capped to Medium once")
	assert_eq(s.frame_rate, 60, "old 120 FPS capped to 60 once")
	assert_almost_eq(s.render_scale_override, 0.85, 0.001)
	assert_eq(s.effects_quality, TryHardsSettings.GRAPHICS_MEDIUM)
	assert_eq(s.shadow_distance, 50.0)
	# Player deliberately re-raises High and saves: it sticks.
	s.graphics = TryHardsSettings.GRAPHICS_HIGH
	s.graphics_persist = TryHardsSettings.GRAPHICS_HIGH
	s.frame_rate = 120
	s.save(TEST_PATH)
	var back := TryHardsSettings.load_settings(TEST_PATH)
	assert_eq(back.graphics, TryHardsSettings.GRAPHICS_HIGH,
		"explicit High after migration persists")
	assert_eq(back.frame_rate, 120, "explicit 120 after migration persists")

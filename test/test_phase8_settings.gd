## Phase 8 settings-depth tests (Patrick 2026-12-20): audio split
## buses + footstep boost, 90/120 FPS caps, render-res override,
## effects quality, crosshair customisation, hitmarker styles,
## damage-number styles + size. Defaults preserve old behaviour.
extends GutTest

func after_each() -> void:
	# Restore neutral bus gains for other tests.
	var s := TryHardsSettings.new()
	s.apply_volume()

func test_defaults_preserve_behaviour() -> void:
	var s := TryHardsSettings.new()
	assert_eq(s.music_volume, 1.0)
	assert_eq(s.sfx_volume, 1.0)
	assert_eq(s.voice_volume, 1.0)
	assert_eq(s.footstep_boost, 0.0, "boost off = old step levels")
	assert_eq(s.frame_rate, 60)
	assert_eq(s.render_scale_override, 0.0, "AUTO = tier scale")
	assert_eq(s.effects_quality, TryHardsSettings.EFFECTS_AUTO)
	assert_eq(s.crosshair_color(), Color(1, 1, 1), "white default")
	assert_eq(s.crosshair_size, 1.0)
	assert_eq(s.crosshair_gap, 0.0)
	assert_true(s.crosshair_dot)
	assert_true(s.crosshair_outline)
	assert_eq(s.hitmarker_style, TryHardsSettings.HITMARKER_CLASSIC)
	assert_eq(s.damage_number_style, TryHardsSettings.DMG_ACCUMULATED)
	assert_true(s.damage_numbers and s.damage_accumulated)
	assert_eq(s.damage_number_size, 1.0)
	for c in TryHardsSettings.CROSSHAIR_COLORS:
		assert_false(c.r > 0.9 and c.g > 0.9 and c.b < 0.3,
			"no yellow in the crosshair palette")

func test_audio_buses_routed_and_volumes_apply() -> void:
	TryHardsAudioManager.ensure_buses()
	for bus_name in ["Music", "SFX", "Voice", "Footsteps"]:
		assert_gte(AudioServer.get_bus_index(bus_name), 0, bus_name + " bus exists")
	var foot := AudioServer.get_bus_index("Footsteps")
	assert_eq(AudioServer.get_bus_send(foot), &"SFX",
		"footsteps send to SFX")
	var s := TryHardsSettings.new()
	s.music_volume = 0.5
	s.sfx_volume = 0.25
	s.voice_volume = 0.0
	s.footstep_boost = 1.0
	s.apply_volume()
	assert_almost_eq(AudioServer.get_bus_volume_db(
		AudioServer.get_bus_index("Music")), linear_to_db(0.5), 0.01)
	assert_almost_eq(AudioServer.get_bus_volume_db(
		AudioServer.get_bus_index("SFX")), linear_to_db(0.25), 0.01)
	assert_lt(AudioServer.get_bus_volume_db(
		AudioServer.get_bus_index("Voice")), -60.0, "voice muted at 0")
	assert_almost_eq(AudioServer.get_bus_volume_db(foot), 12.0, 0.01,
		"full boost = +12 dB on enemy steps")
	# Players are routed: ambient->Music, UI/stingers->Voice,
	# shots->SFX, enemy steps->Footsteps.
	assert_eq(AudioManager._ambient_player.bus, &"Music")
	assert_eq(AudioManager._ui_click_player.bus, &"Voice")
	assert_eq(AudioManager._match_start_player.bus, &"Voice")
	assert_eq(AudioManager._shot_players[0].bus, &"SFX")
	assert_eq(AudioManager._footstep_players[0].bus, &"Footsteps")
	assert_eq(AudioManager._local_step_player.bus, &"Footsteps")

func test_footstep_boost_range() -> void:
	AudioManager.set_footstep_boost(1.0)
	assert_eq(AudioManager.footstep_boost, 1.0)
	AudioManager.set_footstep_boost(0.0)
	assert_eq(AudioManager.footstep_boost, 0.0)
	var bus := AudioServer.get_bus_index("Footsteps")
	assert_almost_eq(AudioServer.get_bus_volume_db(bus), 0.0, 0.01)

func test_frame_rates_and_render_override() -> void:
	var s := TryHardsSettings.new()
	s.frame_rate = 120
	s.render_scale_override = 0.55
	s.effects_quality = 0
	var path := "user://test_phase8_settings.cfg"
	s.save(path)
	var loaded := TryHardsSettings.load_settings(path)
	assert_eq(loaded.frame_rate, 120, "120 FPS cap persists")
	assert_almost_eq(loaded.render_scale_override, 0.55, 0.001)
	assert_eq(loaded.effects_quality, 0)
	# Override beats every tier; AUTO follows the tier.
	assert_almost_eq(FeelAdaptiveQuality.render_scale_for(2, 0.55), 0.55, 0.001)
	assert_almost_eq(FeelAdaptiveQuality.render_scale_for(0, 0.0),
		FeelAdaptiveQuality.RENDER_SCALES[0], 0.001)
	assert_almost_eq(FeelAdaptiveQuality.render_scale_for(1, 2.0), 1.0, 0.001,
		"override clamped to 1.0")
	# apply_level writes the override to the viewport.
	var vp := SubViewport.new()
	add_child_autofree(vp)
	FeelAdaptiveQuality.apply_level(2, null, vp, -1.0, null, null, 0.45)
	assert_almost_eq(vp.scaling_3d_scale, 0.45, 0.001,
		"custom render res on High tier")
	FeelAdaptiveQuality.apply_level(2, null, vp)
	assert_almost_eq(vp.scaling_3d_scale, 0.85, 0.001, "AUTO restores High tier scale (capped 0.85)")

func test_effects_quality_particle_counts() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	fx.set_graphics_level(2)
	assert_eq(fx.particle_level(), 2, "AUTO follows tier")
	assert_eq(fx._spark_pool[0].amount,
		int(FeelAdaptiveQuality.profile_for(2)["particle_spark"]))
	fx.set_effects_quality(0)
	assert_eq(fx.particle_level(), 0, "LOW effects on High tier")
	assert_eq(fx._spark_pool[0].amount,
		int(FeelAdaptiveQuality.profile_for(0)["particle_spark"]))
	assert_lt(fx.max_total_particles(), 216, "fewer live particles")
	fx.set_graphics_level(1) # adaptive tier step must not override
	assert_eq(fx.particle_level(), 0, "effects choice survives tier step")
	fx.set_effects_quality(-1)
	assert_eq(fx.particle_level(), 1, "AUTO follows tier again")

func test_crosshair_customisation_and_hitmarker_styles() -> void:
	var h := Hitmarker.new()
	add_child_autofree(h)
	h.apply_customisation(Color(0, 0.9, 1), 1.6, 6.0, false, false,
		TryHardsSettings.HITMARKER_X)
	assert_eq(h.idle_color, Color(0, 0.9, 1))
	assert_almost_eq(h.size_scale, 1.6, 0.001)
	assert_almost_eq(h.gap_extra, 6.0, 0.001)
	assert_false(h.dot_enabled)
	assert_false(h.outline_enabled)
	h.set_variant(false, false)
	h.hit_pulse(true)
	assert_true(h.is_morphed(), "X style still morphs")
	h.clear_hit()
	# OFF style: hits do not mark.
	h.apply_customisation(Color.WHITE, 1.0, 0.0, true, true,
		TryHardsSettings.HITMARKER_OFF)
	h.hit_pulse(true)
	assert_false(h.is_morphed(), "OFF style never morphs")
	# PLUS style: colour flash, no morph.
	h.apply_customisation(Color.WHITE, 1.0, 0.0, true, true,
		TryHardsSettings.HITMARKER_PLUS)
	h.set_variant(true, false)
	h.hit_pulse()
	assert_false(h.is_morphed(), "PLUS stays a crosshair")

func test_damage_number_styles_and_size() -> void:
	var s := TryHardsSettings.new()
	s.set_damage_number_style(TryHardsSettings.DMG_CLASSIC)
	assert_true(s.damage_numbers)
	assert_false(s.damage_accumulated)
	s.set_damage_number_style(TryHardsSettings.DMG_OFF)
	assert_false(s.damage_numbers)
	s.set_damage_number_style(TryHardsSettings.DMG_ACCUMULATED)
	assert_true(s.damage_numbers and s.damage_accumulated)
	# Size scale reaches the label font.
	var dn := FeelDamageNumbers.new()
	add_child_autofree(dn)
	dn.size_scale = 1.5
	var label := dn.show_damage_number(Vector2(100, 100), 25.0)
	assert_eq(label.get_theme_font_size("font_size"),
		int(round(FeelDamageNumbers.NORMAL_SIZE * 1.5)))
	dn.size_scale = 1.0
	label = dn.show_damage_number(Vector2(100, 100), 25.0)
	assert_eq(label.get_theme_font_size("font_size"),
		FeelDamageNumbers.NORMAL_SIZE, "size 1 = old font")

func test_hud_settings_persist_and_share_device_excluded() -> void:
	var s := TryHardsSettings.new()
	s.crosshair_color_idx = 1
	s.crosshair_size = 1.4
	s.crosshair_gap = 5.0
	s.crosshair_dot = false
	s.hitmarker_style = TryHardsSettings.HITMARKER_X
	s.set_damage_number_style(TryHardsSettings.DMG_CLASSIC)
	s.damage_number_size = 1.3
	s.music_volume = 0.3
	s.render_scale_override = 0.5
	s.effects_quality = 0
	s.frame_rate = 90
	var path := "user://test_phase8_hud.cfg"
	s.save(path)
	var loaded := TryHardsSettings.load_settings(path)
	assert_eq(loaded.crosshair_color_idx, 1)
	assert_almost_eq(loaded.crosshair_size, 1.4, 0.001)
	assert_false(loaded.crosshair_dot)
	assert_eq(loaded.hitmarker_style, TryHardsSettings.HITMARKER_X)
	assert_eq(loaded.damage_number_style, TryHardsSettings.DMG_CLASSIC)
	assert_false(loaded.damage_accumulated, "style syncs legacy bool")
	assert_eq(loaded.frame_rate, 90)
	# Share code: HUD travels, device choices do not.
	var other := TryHardsSettings.new()
	assert_true(other.import_share_code(s.export_share_code()))
	assert_eq(other.crosshair_color_idx, 1, "crosshair in share code")
	assert_eq(other.damage_number_style, TryHardsSettings.DMG_CLASSIC)
	assert_eq(other.music_volume, 1.0, "audio excluded from share code")
	assert_eq(other.render_scale_override, 0.0, "render res excluded")
	assert_eq(other.effects_quality, TryHardsSettings.EFFECTS_AUTO,
		"effects quality excluded")

func test_settings_panel_pages_build() -> void:
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	var s := TryHardsSettings.new()
	panel.setup(s, Callable())
	for page in [SettingsPanel.PAGE_MAIN, SettingsPanel.PAGE_GFX,
			SettingsPanel.PAGE_HUD, SettingsPanel.PAGE_AUDIO,
			SettingsPanel.PAGE_CTRL]:
		panel._set_page(page)
		assert_not_null(panel._root, "page %d builds" % page)
	panel._set_page(SettingsPanel.PAGE_MAIN)
	assert_eq(panel._fps_buttons.size(), 5, "30/45/60/90/120 buttons")
	panel._set_page(SettingsPanel.PAGE_HUD)
	assert_not_null(panel._hud_preview, "live crosshair preview")
	panel._on_hud_cycle("crosshair_color_idx")
	assert_eq(s.crosshair_color_idx, 1, "colour cycles")
	panel._set_page(SettingsPanel.PAGE_AUDIO)
	panel._on_audio_changed("music_volume", 0.4)
	assert_almost_eq(s.music_volume, 0.4, 0.001)
	panel._set_page(SettingsPanel.PAGE_GFX)
	panel._on_effects_pressed(0)
	assert_eq(s.effects_quality, 0)
	panel._on_render_mode_pressed()
	assert_gt(s.render_scale_override, 0.0, "CUSTOM render res")
	panel._on_render_mode_pressed()
	assert_eq(s.render_scale_override, 0.0, "back to AUTO")

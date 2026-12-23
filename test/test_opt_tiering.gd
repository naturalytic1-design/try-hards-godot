## Dynamic quality tiering (Worker B3, 2026-12-21): startup device
## tier caps, texture mipmap-bias tier, bilinear-only scaling,
## sustained (2 bad windows) runtime step-down, refresh-capped
## adaptive target, session step-down never persisting, effects
## quality governing decal/casing cuts, and the project-wide
## GPUParticles ban under the Compatibility renderer.
extends GutTest

const TEST_PATH := "user://test_opt_tiering_settings.cfg"

func _feed(aq: FeelAdaptiveQuality, frame_ms: float, seconds: float,
		level: int, target_fps: int = 60) -> int:
	var frames := int(seconds * 1000.0 / frame_ms)
	for i in frames:
		level = aq.feed_frame(frame_ms, level, target_fps)
	return level

func _visible_count(pool: Array) -> int:
	var n := 0
	for node in pool:
		if (node as Node3D).visible:
			n += 1
	return n

# --- Startup device tier -------------------------------------------

func test_auto_level_ram_cores_and_ancient_gpu() -> void:
	assert_eq(FeelAdaptiveQuality.auto_level_for(2.0, 8, "Mali-G52"), 0, "2GB -> Low")
	assert_eq(FeelAdaptiveQuality.auto_level_for(4.0, 8, "Mali-G72"), 0, "4GB -> Low")
	assert_eq(FeelAdaptiveQuality.auto_level_for(6.0, 8, "Adreno 640"), 1, "6GB strong GPU -> Medium")
	assert_eq(FeelAdaptiveQuality.auto_level_for(12.0, 8, "Adreno 650"), 2, "12GB -> High")
	assert_eq(FeelAdaptiveQuality.auto_level_for(8.0, 4, "Mali-G72"), 0, "4 cores -> Low")
	assert_eq(FeelAdaptiveQuality.auto_level_for(16.0, 8, "Mali-400 MP"), 0, "ancient GPU -> Low at any RAM")
	assert_eq(FeelAdaptiveQuality.auto_level_for(16.0, 8, "llvmpipe"), 0, "software renderer -> Low")

func test_auto_level_weak_gpu_caps_regardless_of_ram() -> void:
	# The old rule: 8GB + weak tile GPU started High (native + SSAO).
	assert_eq(FeelAdaptiveQuality.auto_level_for(8.0, 8, "Mali-G52"), 1, "8GB Mali-G52 caps Medium")
	assert_eq(FeelAdaptiveQuality.auto_level_for(12.0, 8, "Adreno (TM) 612"), 1, "12GB Adreno 612 caps Medium")
	assert_eq(FeelAdaptiveQuality.auto_level_for(6.0, 8, "Mali-G52"), 0, "6GB weak GPU -> Low")
	assert_eq(FeelAdaptiveQuality.auto_level_for(8.0, 8, "Mali-G76"), 2, "8GB Mali-G76 may start High")

func test_auto_level_unknown_device_and_big_panel_cap_medium() -> void:
	assert_eq(FeelAdaptiveQuality.auto_level_for(0.0, 8, ""), 1, "probe failed -> Medium, never High")
	assert_eq(FeelAdaptiveQuality.auto_level_for(0.0, 8, "Adreno 650"), 1, "unknown RAM caps Medium")
	assert_eq(FeelAdaptiveQuality.auto_level_for(12.0, 8, ""), 1, "unknown GPU caps Medium")
	assert_eq(FeelAdaptiveQuality.auto_level_for(6.0, 8, "Adreno 640", 3.7), 1, "1440p panel 6GB -> Medium")
	assert_eq(FeelAdaptiveQuality.auto_level_for(12.0, 8, "Adreno 650", 3.7), 2, "1440p panel 12GB -> High")

# --- Profile: bilinear scaling + texture tier -----------------------

func test_profile_bilinear_and_texture_bias_tiers() -> void:
	var scales := [0.50, 0.70, 1.0]
	var biases := [0.5, 0.0, -0.25] # lod-sharpen-dec23 close-sharp
	for level in 3:
		var p := FeelAdaptiveQuality.profile_for(level)
		assert_eq(float(p["render_scale"]), scales[level], "render scale tier %d" % level)
		assert_eq(int(p["scaling_3d_mode"]), Viewport.SCALING_3D_MODE_BILINEAR,
			"bilinear only tier %d (no fake FSR knob)" % level)
		assert_eq(float(p["texture_mipmap_bias"]), biases[level], "texture bias tier %d" % level)
		assert_eq(int(p["screen_aa"]), Viewport.SCREEN_SPACE_AA_DISABLED,
			"no fake AA tier %d" % level)
		assert_false(bool(p["shadows"]), "baked sun: no shadow map tier %d" % level)
		assert_eq(int(p["shadow_atlas"]), 256, "shadow atlas capped tier %d" % level)
		assert_eq(int(p["positional_atlas"]), 256, "positional atlas capped tier %d" % level)

func test_apply_level_drives_world_bias_and_keeps_vm_sharp() -> void:
	var sun := DirectionalLight3D.new()
	add_child_autofree(sun)
	var world_vp := SubViewport.new()
	add_child_autofree(world_vp)
	var vm_vp := SubViewport.new()
	add_child_autofree(vm_vp)
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	await get_tree().process_frame
	FeelAdaptiveQuality.apply_level(0, sun, world_vp, -1.0, vm_vp, fx)
	assert_almost_eq(world_vp.scaling_3d_scale, 0.50, 0.001, "Low world scale")
	assert_eq(world_vp.scaling_3d_mode, Viewport.SCALING_3D_MODE_BILINEAR)
	assert_almost_eq(world_vp.texture_mipmap_bias, 0.5, 0.001, "Low texture bias")
	assert_almost_eq(vm_vp.texture_mipmap_bias, 0.0, 0.001, "VM textures stay sharp")
	assert_almost_eq(vm_vp.scaling_3d_scale, 1.0, 0.001, "VM native (black-screen path)")
	assert_eq(fx.max_total_particles(), 180, "Low particle budget (all pools)")
	FeelAdaptiveQuality.apply_level(2, sun, world_vp, -1.0, vm_vp, fx)
	assert_almost_eq(world_vp.scaling_3d_scale, 1.0, 0.001, "High world scale")
	assert_almost_eq(world_vp.texture_mipmap_bias, -0.25, 0.001, "High texture bias sharpen")
	assert_eq(fx.max_total_particles(), 372, "High particle budget (all pools)")
	FeelAdaptiveQuality.apply_level(1, sun) # restore Medium default

# --- Runtime sustained step-down ------------------------------------

func test_one_bad_window_holds_two_step_down() -> void:
	var aq := FeelAdaptiveQuality.new()
	aq.reset_adaptive(2, 0.0)
	# ~2.1 s of 25 ms frames = one judged bad window: hold.
	assert_eq(_feed(aq, 25.0, 2.1, 2), 2, "one bad window is a hitch, not a verdict")
	assert_eq(aq.bad_streak, 1)
	# Second consecutive bad window: sustained -> step down.
	assert_eq(_feed(aq, 25.0, 2.1, 2), 1, "two bad windows step High -> Medium")
	assert_eq(aq.bad_streak, 0, "streak resets after the step")

func test_bad_good_bad_does_not_accumulate() -> void:
	var aq := FeelAdaptiveQuality.new()
	aq.reset_adaptive(2, 0.0)
	var level := _feed(aq, 25.0, 2.1, 2) # bad window 1
	level = _feed(aq, 12.0, 2.1, level) # good window breaks streak
	level = _feed(aq, 25.0, 2.1, level) # bad window 1 again
	assert_eq(level, 2, "non-consecutive bad windows never step down")

func test_catastrophic_still_drops_straight_to_low() -> void:
	var aq := FeelAdaptiveQuality.new()
	aq.reset_adaptive(2, 0.0)
	assert_eq(_feed(aq, 75.0, 2.1, 2), 0, "75 ms frames: one window to Low")

func test_effective_target_fps_caps_at_refresh() -> void:
	assert_eq(FeelAdaptiveQuality.effective_target_fps(120, 60.0), 60, "120 cap on 60Hz judges at 60")
	assert_eq(FeelAdaptiveQuality.effective_target_fps(60, 90.0), 60, "cap under refresh unchanged")
	assert_eq(FeelAdaptiveQuality.effective_target_fps(90, 90.0), 90)
	assert_eq(FeelAdaptiveQuality.effective_target_fps(60, 0.0), 60, "refresh probe failed: cap as-is")
	assert_eq(FeelAdaptiveQuality.effective_target_fps(30, 60.0), 30)

# --- Session step-down never persists -------------------------------

func test_adaptive_step_down_does_not_leak_into_saved_level() -> void:
	var s := TryHardsSettings.new()
	s.graphics = TryHardsSettings.GRAPHICS_HIGH
	s.graphics_persist = TryHardsSettings.GRAPHICS_HIGH
	s.graphics = TryHardsSettings.GRAPHICS_LOW # adaptive session step
	s.volume = 0.5 # any other slider change saves everything
	s.save(TEST_PATH)
	var back := TryHardsSettings.load_settings(TEST_PATH)
	assert_eq(back.graphics, TryHardsSettings.GRAPHICS_HIGH,
		"saved level survives a session step-down + unrelated save")
	assert_almost_eq(back.volume, 0.5, 0.001, "the unrelated change still saved")
	DirAccess.remove_absolute(TEST_PATH)

# --- Effects quality governs decal/casing cuts ----------------------

func test_decals_and_casings_follow_effects_quality() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	await get_tree().process_frame
	fx.set_graphics_level(2)
	fx.set_effects_quality(0) # player chose Low effects on High tier
	fx.impact_decal(Vector3.ZERO, Vector3.UP)
	fx.eject_casing(Vector3.ZERO, Vector3.RIGHT, Vector3.UP)
	assert_eq(_visible_count(fx._decal_pool), 0, "Low effects: decals cut even on High graphics")
	assert_eq(_visible_count(fx._casing_pool), 0, "Low effects: casings cut even on High graphics")
	fx.set_effects_quality(2)
	fx.impact_decal(Vector3.ZERO, Vector3.UP)
	assert_gt(_visible_count(fx._decal_pool), 0, "High effects: decals back")
	fx.set_graphics_level(0)
	fx.set_effects_quality(-1) # AUTO follows graphics tier (old behaviour)
	fx.impact_decal(Vector3(1, 0, 0), Vector3.UP)
	assert_eq(_visible_count(fx._decal_pool), 1, "AUTO + Low graphics: no new decal")

# --- GPUParticles ban (Compatibility renderer) ----------------------

func test_renderer_is_compatibility() -> void:
	assert_eq(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
		"gl_compatibility", "Compatibility renderer (GPUParticles render nothing here)")

func test_no_gpu_particles_anywhere_in_scripts_or_scenes() -> void:
	var offenders: Array[String] = []
	for dir_path in ["res://scripts", "res://"]:
		var dir := DirAccess.open(dir_path)
		assert_not_null(dir, "open " + dir_path)
		for name in dir.get_files():
			if not (name.ends_with(".gd") or name.ends_with(".tscn")):
				continue
			var src := FileAccess.get_file_as_string(dir_path + "/" + name)
			if "GPUParticles3D.new" in src or "GPUParticles2D.new" in src \
					or ("[node" in src and "type=\"GPUParticles" in src):
				offenders.append(dir_path + "/" + name)
	assert_eq(offenders, [], "no GPUParticles instantiated anywhere: %s" % str(offenders))

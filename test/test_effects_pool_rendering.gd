## Pooled-effects inactive cost + rendering scalability tests.
## Inactive pooled nodes must cost ~nothing on a 2019 phone: hidden,
## process_mode DISABLED (no _process/_physics_process/internal CPU
## particle update), never shadow casters, and the pool managers
## themselves must not _process-scan their slots while idle.
## Graphics levels (Low/Med/High) must scale MSAA, render scale,
## shadow on/off, cascade splits, shadow distance and atlas size —
## applied live by FeelAdaptiveQuality.apply_level (main._apply_settings).
extends GutTest

const STEP := 1.0 / 60.0


func _step_fx(fx: EffectsManager, frames: int) -> void:
	for i in range(frames):
		fx._process(STEP)


func _assert_subtree_inert(root: Node, label: String) -> void:
	for k in root.find_children("*", "", true, false):
		assert_eq(k.process_mode, Node.PROCESS_MODE_DISABLED,
			"%s: %s is process-disabled while pooled" % [label, k.name])
		if k is GeometryInstance3D:
			assert_eq((k as GeometryInstance3D).cast_shadow,
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"%s: %s never casts a shadow" % [label, k.name])
		if k is CPUParticles3D:
			assert_false((k as CPUParticles3D).emitting,
				"%s: %s is not emitting while pooled" % [label, k.name])


# --- EffectsManager: idle pool is inert, manager sleeps ---

func test_effects_pool_inert_at_startup() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	_assert_subtree_inert(fx, "EffectsManager")
	assert_false(fx.is_processing(), "manager does not _process while idle")
	assert_eq(fx.active_effect_count(), 0)


func test_effects_pool_returns_to_inert_after_effects_expire() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	fx.muzzle_flash(Vector3(0, 1.5, -1), Vector3.FORWARD)
	fx.hit_spark(Vector3(2, 1, -3), Vector3.UP)
	fx.tracer(Vector3.ZERO, Vector3(0, 1, -20))
	fx.death_burst(Vector3(3, 0, -5))
	fx.smoke_puff(Vector3(1, 0.5, -2))
	fx.impact_decal(Vector3(0, 1, -4), Vector3.BACK)
	fx.eject_casing(Vector3.ZERO, Vector3.RIGHT, Vector3.UP)
	fx.kill_confirm()
	assert_true(fx.is_processing(), "manager wakes while effects are live")
	assert_true(fx.active_effect_count() > 0, "effects are live")
	_step_fx(fx, 60 * 8) # 8 s > longest life (6 s decal)
	assert_eq(fx.active_effect_count(), 0, "all effects expired")
	_assert_subtree_inert(fx, "EffectsManager after expiry")
	assert_false(fx.is_processing(), "manager sleeps again once idle")


func test_effects_reuse_after_sleep_still_fires() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	for round_i in 3:
		fx.hit_spark(Vector3(2, 1, -3), Vector3.UP)
		fx.muzzle_flash(Vector3.ZERO, Vector3.FORWARD)
		assert_true(fx.active_effect_count() >= 2,
			"round %d: pooled nodes re-enable and fire" % round_i)
		var emitting := 0
		for s in fx.find_children("HitSpark*", "CPUParticles3D", true, false):
			if (s as CPUParticles3D).emitting and (s as CPUParticles3D).visible:
				emitting += 1
		assert_eq(emitting, 1, "round %d: exactly one spark emitting" % round_i)
		_step_fx(fx, 60)
		assert_eq(fx.active_effect_count(), 0)
		assert_false(fx.is_processing(), "round %d: back to sleep" % round_i)


# --- TracerPool: same contract ---

func test_tracer_pool_inert_idle_and_sleeps() -> void:
	var tp := TracerPool.new()
	add_child_autofree(tp)
	_assert_subtree_inert(tp, "TracerPool")
	assert_false(tp.is_processing(), "tracer pool does not _process while idle")
	tp.fire(Vector3.ZERO, Vector3(0, 1, -20))
	assert_true(tp.is_processing(), "tracer pool wakes on fire")
	var shown := 0
	for t in tp.find_children("*", "MeshInstance3D", true, false):
		if (t as MeshInstance3D).visible:
			shown += 1
			assert_ne(t.process_mode, Node.PROCESS_MODE_DISABLED,
				"live tracer is process-enabled")
	assert_eq(shown, 1, "one tracer shown")
	for i in 30: # 0.5 s > 0.1 s life
		tp._process(STEP)
	_assert_subtree_inert(tp, "TracerPool after expiry")
	assert_false(tp.is_processing(), "tracer pool sleeps again")


# --- Damage numbers: pooled labels inert, manager sleeps ---

func test_damage_numbers_inert_idle_and_sleeps() -> void:
	var dn := FeelDamageNumbers.new()
	add_child_autofree(dn)
	_assert_subtree_inert(dn, "DamageNumbers")
	assert_false(dn.is_processing(), "damage numbers do not _process while idle")
	dn.show_damage_number(Vector2(400, 300), 25.0)
	assert_true(dn.is_processing(), "wakes on a hit")
	assert_eq(dn.active_count(), 1)
	for i in 90: # 1.5 s > 0.9 s life
		dn._process(STEP)
	assert_eq(dn.active_count(), 0)
	_assert_subtree_inert(dn, "DamageNumbers after expiry")
	assert_false(dn.is_processing(), "sleeps again once idle")


# --- Rendering scalability: one profile per graphics level ---

func test_graphics_profiles_scale_monotonically() -> void:
	var low := FeelAdaptiveQuality.profile_for(0)
	var med := FeelAdaptiveQuality.profile_for(1)
	var high := FeelAdaptiveQuality.profile_for(2)
	# MSAA banned at every tier (Dec 17 Mali black-screen lesson);
	# FXAA/SMAA are Compatibility no-ops (render-verified
	# 2026-12-21), so screen-AA pins off instead of placebo-on.
	assert_eq(low["msaa"], Viewport.MSAA_DISABLED, "Low: MSAA off")
	assert_eq(med["msaa"], Viewport.MSAA_DISABLED, "Medium: MSAA off (Mali lesson)")
	assert_eq(high["msaa"], Viewport.MSAA_DISABLED, "High: MSAA off (Mali lesson)")
	assert_eq(low["screen_aa"], Viewport.SCREEN_SPACE_AA_DISABLED, "Low: screen-AA off (FXAA no-op in Compatibility)")
	assert_eq(med["screen_aa"], Viewport.SCREEN_SPACE_AA_DISABLED, "Medium: screen-AA off")
	assert_eq(high["screen_aa"], Viewport.SCREEN_SPACE_AA_DISABLED, "High: screen-AA off")
	assert_true(high["positional_atlas"] <= 256,
		"no positional shadow lights: atlas capped tiny")
	# Baked sun (Patrick 2026-12-20): no dynamic shadows any tier.
	assert_false(low["shadows"], "Low: shadows baked/off")
	assert_false(med["shadows"], "Medium: shadows baked/off")
	assert_false(high["shadows"], "High: shadows baked/off")
	assert_true(low["render_scale"] < med["render_scale"],
		"Low renders 3D below native resolution (fill-rate lever)")
	assert_eq(med["render_scale"], 0.70, "Medium renders 3D at 0.70 (CODM scaling)")
	assert_eq(high["render_scale"], 1.0, "High stays native res")
	assert_true(med["shadow_atlas"] <= 256,
		"baked sun: directional atlas kept tiny/unused")
	assert_eq(med["shadow_mode"], DirectionalLight3D.SHADOW_ORTHOGONAL,
		"baked sun: no cascades")
	assert_eq(high["shadow_mode"], DirectionalLight3D.SHADOW_ORTHOGONAL,
		"baked sun: no cascades on High either")
	assert_true(low["shadow_distance"] < med["shadow_distance"])
	assert_true(med["shadow_distance"] < high["shadow_distance"])
	assert_eq(FeelAdaptiveQuality.profile_for(99), high, "level clamps to High")
	assert_eq(FeelAdaptiveQuality.profile_for(-1), low, "level clamps to Low")


func test_apply_level_drives_sun_and_viewport() -> void:
	var sun := DirectionalLight3D.new()
	add_child_autofree(sun)
	var vp := SubViewport.new()
	add_child_autofree(vp)
	FeelAdaptiveQuality.apply_level(1, sun, vp)
	assert_false(sun.shadow_enabled, "Medium: sun baked, shadows off")
	assert_eq(sun.directional_shadow_mode,
		DirectionalLight3D.SHADOW_ORTHOGONAL, "Medium: no cascades")
	assert_eq(sun.directional_shadow_max_distance, 50.0,
		"Medium: 50 m shadow distance (unused, baked sun)")
	assert_eq(vp.msaa_3d, Viewport.MSAA_DISABLED)
	assert_eq(vp.screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED,
		"Medium: world screen-AA pinned off")
	assert_almost_eq(vp.scaling_3d_scale, 0.70, 0.001)
	FeelAdaptiveQuality.apply_level(0, sun, vp)
	assert_false(sun.shadow_enabled, "Low: sun shadows off")
	assert_eq(vp.msaa_3d, Viewport.MSAA_DISABLED)
	assert_true(vp.scaling_3d_scale < 1.0, "Low: sub-native 3D scale")
	FeelAdaptiveQuality.apply_level(2, sun, vp)
	assert_false(sun.shadow_enabled, "High: sun baked, shadows off")
	assert_eq(sun.directional_shadow_max_distance, 80.0)
	assert_eq(vp.msaa_3d, Viewport.MSAA_DISABLED)
	assert_eq(vp.screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED,
		"High: world screen-AA pinned off")
	assert_eq(vp.scaling_3d_scale, 1.0)


func test_apply_level_shadow_distance_override_is_the_slider() -> void:
	# settings.shadow_distance (the GFX slider) must actually reach the
	# sun when adaptive quality is off; adaptive-on passes -1 (level rules).
	var sun := DirectionalLight3D.new()
	add_child_autofree(sun)
	FeelAdaptiveQuality.apply_level(1, sun, null, 42.0)
	assert_eq(sun.directional_shadow_max_distance, 42.0,
		"manual slider value wins over the level default")
	FeelAdaptiveQuality.apply_level(1, sun, null, -1.0)
	assert_eq(sun.directional_shadow_max_distance, 50.0,
		"no override: level distance rules")


func test_project_shadow_defaults_fit_low_end_phone() -> void:
	# The dead `directional_shadow/mode` key (not a real 4.7 setting,
	# so the sun silently ran PSSM-4) must stay gone; the mobile
	# shadow atlas stays at 1024.
	var src := FileAccess.get_file_as_string("res://project.godot")
	assert_false("lights_and_shadows/directional_shadow/mode" in src,
		"no dead directional_shadow/mode key in project.godot")
	assert_eq(int(ProjectSettings.get_setting(
		"rendering/lights_and_shadows/directional_shadow/size.mobile")), 1024,
		"mobile directional shadow atlas is 1024")
	assert_true(int(ProjectSettings.get_setting(
		"rendering/lights_and_shadows/positional_shadow/atlas_size.mobile")) <= 1024,
		"mobile positional shadow atlas is capped for low-end")

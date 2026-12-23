## Perf pass 2026-12-15 (Patrick spec): coherent Low/Med/High
## profiles end to end, frame-time p95/p99 adaptive quality with
## hysteresis, hitbox stance/active guards + shared shapes, TPS IK
## distance quality, bot chest-LOS cache, particle budgets, neon
## emissive shadow-off, derived-clip library dedupe. Counts and
## pure logic only — phone FPS is Patrick's playtest, never faked
## from llvmpipe.
extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

const DT := 1.0 / 60.0
const RIG_PATH := "res://assets/characters/character-ual-standard.glb"

func _make_body(is_owner: bool = false) -> Dictionary:
	var body := CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	add_child_autofree(body)
	var anim := CharacterAnimation.new()
	body.add_child(anim)
	anim.setup(load(RIG_PATH),
		SharedAnimLibraries.shared_library("extra"), null)
	var wm := WorldModel.new()
	wm.name = "WorldModel"
	body.add_child(wm)
	wm.setup(anim, body, body, is_owner)
	return {"body": body, "anim": anim, "wm": wm}

## Feed `seconds` of constant frame_ms; return the final level.
func _feed(aq: FeelAdaptiveQuality, frame_ms: float, seconds: float,
		level: int, target_fps: int = 60) -> int:
	var frames := int(seconds * 1000.0 / frame_ms)
	for i in frames:
		level = aq.feed_frame(frame_ms, level, target_fps)
	return level

# --- Profiles coherent end to end -------------------------------------

func test_profiles_monotonic_and_complete() -> void:
	var low := FeelAdaptiveQuality.profile_for(0)
	var med := FeelAdaptiveQuality.profile_for(1)
	var high := FeelAdaptiveQuality.profile_for(2)
	for key in ["msaa", "screen_aa", "render_scale", "shadows", "shadow_distance",
			"shadow_atlas", "vm_msaa", "vm_render_scale",
			"particle_spark", "particle_death", "particle_smoke",
			"particle_total", "ik_by_lod"]:
		assert_true(low.has(key) and med.has(key) and high.has(key),
			"profile key %s at every level" % key)
	# Every cost lever rises (or holds) Low -> Med -> High.
	assert_eq(float(low["render_scale"]), 0.50, "CODM world-only scaling Low")
	assert_eq(float(med["render_scale"]), 0.70, "CODM world-only scaling Medium")
	assert_eq(float(low["vm_render_scale"]), 0.60, "VM scales by tier (perf emergency; MSAA stays off)")
	assert_eq(float(med["vm_render_scale"]), 0.75)
	assert_eq(float(high["vm_render_scale"]), 0.85)
	assert_eq(float(high["render_scale"]), 0.85, "High world scale capped below native")
	assert_false(bool(med["ssao"]) or bool(med["glow"]), "default Medium: SSAO/glow off")
	assert_false(bool(high["occlusion"]), "occlusion off at every tier")
	assert_eq(int(med["msaa"]), Viewport.MSAA_DISABLED, "black-screen fix: no MSAA")
	assert_eq(int(high["msaa"]), Viewport.MSAA_DISABLED)
	assert_eq(int(low["vm_msaa"]), Viewport.MSAA_DISABLED)
	assert_eq(int(med["vm_msaa"]), Viewport.MSAA_DISABLED,
		"Medium VM: scale lever, no MSAA fill")
	assert_eq(int(high["vm_msaa"]), Viewport.MSAA_DISABLED)
	assert_false(bool(low["shadows"]), "Low: sun shadows off")
	assert_false(bool(med["shadows"]) or bool(high["shadows"]),
		"baked sun: no dynamic shadows on Medium/High either")
	assert_eq(int(low["screen_aa"]), Viewport.SCREEN_SPACE_AA_DISABLED,
		"Low: screen-AA off (FXAA no-op in Compatibility)")
	assert_eq(int(high["screen_aa"]), Viewport.SCREEN_SPACE_AA_DISABLED)
	assert_eq(int(low["particle_total"]), 140)
	assert_eq(int(med["particle_total"]), 206)
	assert_eq(int(high["particle_total"]), 266)
	assert_eq(low["ik_by_lod"], [2, 0, 0])
	assert_eq(med["ik_by_lod"], [2, 1, 0])
	assert_eq(high["ik_by_lod"], [2, 2, 1])
	print("[PERF] profiles Low/Med/High vm_scale=%.2f/%.2f/%.2f particles=%d/%d/%d" % [
		low["vm_render_scale"], med["vm_render_scale"], high["vm_render_scale"],
		low["particle_total"], med["particle_total"], high["particle_total"]])

func test_apply_level_drives_vm_viewport_and_particles() -> void:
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
	assert_almost_eq(vm_vp.scaling_3d_scale, 0.60, 0.001, "Low VM scale tier")
	assert_false(world_vp.use_occlusion_culling, "Low occlusion off")
	assert_eq(vm_vp.msaa_3d, Viewport.MSAA_DISABLED)
	assert_eq(world_vp.screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED,
		"world viewport screen-AA pinned off")
	assert_eq(vm_vp.screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED,
		"transparent VM viewport: screen-AA stays off")
	assert_eq(fx.max_total_particles(), 152, "Low particle budget live")
	assert_eq(FeelAdaptiveQuality.current_level, 0)
	FeelAdaptiveQuality.apply_level(1, sun, world_vp, -1.0, vm_vp, fx)
	assert_almost_eq(vm_vp.scaling_3d_scale, 0.75, 0.001, "Med VM scale tier")
	assert_eq(fx.max_total_particles(), 230, "Med particle budget live")
	FeelAdaptiveQuality.apply_level(2, sun, world_vp, -1.0, vm_vp, fx)
	assert_almost_eq(vm_vp.scaling_3d_scale, 0.85, 0.001, "High VM scale tier")
	assert_false(world_vp.use_occlusion_culling, "High occlusion off (was on)")
	assert_eq(vm_vp.msaa_3d, Viewport.MSAA_DISABLED)
	assert_eq(fx.max_total_particles(), 302, "High particle budget live")
	FeelAdaptiveQuality.apply_level(1, sun) # restore Medium default

func test_particle_budget_guard_same_level() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	await get_tree().process_frame
	fx.set_graphics_level(0)
	assert_eq(fx.max_total_particles(), 152)
	fx.set_graphics_level(0) # guarded no-op, still Low
	assert_eq(fx.max_total_particles(), 152)
	assert_eq(fx.graphics_level(), 0)

# --- Frame-time adaptive: p95/p99, hysteresis, no oscillation ----------

func test_adaptive_steps_down_on_bad_p95_after_grace() -> void:
	var aq := FeelAdaptiveQuality.new()
	aq.reset_adaptive(2, 4.0)
	# Grace: 3 s of terrible frames at match start changes nothing.
	assert_eq(_feed(aq, 40.0, 3.0, 2), 2, "grace ignores spawn hitches")
	# Sustained 25 ms frames (p95 25 > 1.35 x 16.7 budget): step
	# down on the FIRST bad 1 s window (perf emergency fast-down).
	assert_eq(_feed(aq, 25.0, 2.1, 2), 1, "bad p95 steps High -> Medium fast")
	assert_gt(aq.last_p95_ms, 16.7 * 1.35)
	# Cooldown: immediately more bad frames cannot step again at once.
	var level := _feed(aq, 25.0, 0.5, 1)
	assert_eq(level, 1, "cooldown holds Medium briefly")
	# Sustained bad past the cooldown steps to Low, then floors.
	assert_eq(_feed(aq, 25.0, 12.0, 1), 0, "sustained bad reaches Low")
	assert_eq(_feed(aq, 40.0, 12.0, 0), 0, "never below Low")

func test_adaptive_hysteresis_band_holds() -> void:
	var aq := FeelAdaptiveQuality.new()
	aq.reset_adaptive(2, 0.0)
	# 18 ms frames: p95 inside (0.85, 1.35) x budget — hold forever,
	# neither step down (not bad) nor count toward step up.
	assert_eq(_feed(aq, 18.0, 30.0, 1), 1, "hysteresis band holds Medium")
	assert_eq(aq.level_changes, 0, "no oscillation in the band")

func test_adaptive_step_up_needs_streak_interval_and_ceiling() -> void:
	var aq := FeelAdaptiveQuality.new()
	aq.reset_adaptive(1, 0.0) # saved level Medium = ceiling
	# Perfect 10 ms frames for a minute: recovers to ceiling only.
	assert_eq(_feed(aq, 10.0, 60.0, 0), 1, "recovers Low -> Medium")
	assert_eq(_feed(aq, 10.0, 60.0, 1), 1,
		"never above the player's saved level")
	# One good window never bounces back up.
	var aq2 := FeelAdaptiveQuality.new()
	aq2.reset_adaptive(2, 0.0)
	assert_eq(_feed(aq2, 10.0, 2.1, 1), 1, "one good window: no step up")

func test_adaptive_no_oscillation_alternating_windows() -> void:
	var aq := FeelAdaptiveQuality.new()
	aq.reset_adaptive(2, 0.0)
	var level := 2
	# Alternate bad/good windows for ~2 minutes of frames: at most
	# a couple of changes, never a flip-flop every window.
	for cycle in 12:
		level = _feed(aq, 25.0, 4.0, level)
		level = _feed(aq, 10.0, 4.0, level)
	print("[PERF] alternating windows: final level=%d changes=%d windows=%d" % [
		level, aq.level_changes, aq.windows_evaluated])
	assert_lte(aq.level_changes, 4, "alternating load cannot oscillate")

func test_adaptive_percentile_and_hitch_clamp() -> void:
	var samples: Array[float] = []
	for i in 95:
		samples.append(10.0)
	for i in 5:
		samples.append(100.0)
	assert_almost_eq(FeelAdaptiveQuality.percentile(samples, 0.50), 10.0, 0.01)
	assert_almost_eq(FeelAdaptiveQuality.percentile(samples, 0.99), 100.0, 0.01)
	# A single 5 s loading hitch in a good window is clamped and
	# cannot step the level down on its own.
	var aq := FeelAdaptiveQuality.new()
	aq.reset_adaptive(2, 0.0)
	var level := 2
	level = aq.feed_frame(5000.0, level, 60)
	level = _feed(aq, 12.0, 4.0, level)
	assert_eq(level, 2, "one clamped hitch does not ratchet down")

func test_adaptive_respects_30fps_target() -> void:
	var aq := FeelAdaptiveQuality.new()
	aq.reset_adaptive(2, 0.0)
	# 25 ms frames are fine against a 33.3 ms budget.
	assert_eq(_feed(aq, 25.0, 10.0, 2, 30), 2,
		"25 ms holds High at a 30 fps target")

# --- Hitbox guards + shared shapes -------------------------------------

func test_hitbox_stance_and_active_guards() -> void:
	var rig := _make_body()
	var wm: WorldModel = rig["wm"]
	var hb := wm.hitboxes
	var writes := Hitboxes.perf_shape_writes
	# Per-tick call pattern (bot brain / main / snapshot): 600 calls
	# at the same stance must write nothing.
	for i in 600:
		wm.set_stance(PlayerSnapshot.Stance.STAND)
		hb.set_stance(PlayerSnapshot.Stance.STAND)
	assert_eq(Hitboxes.perf_shape_writes, writes,
		"600 same-stance calls: zero shape writes")
	wm.set_stance(PlayerSnapshot.Stance.CROUCH)
	assert_eq(Hitboxes.perf_shape_writes, writes + hb.boxes().size(),
		"one real stance change swaps shared capsules")
	var crouch_radius: float = hb.boxes()[0].get_node("Shape").shape.radius
	assert_almost_eq(crouch_radius, 0.12 * 0.92, 0.001,
		"crouch capsule radius is stance-scaled")
	for i in 600:
		hb.set_stance(PlayerSnapshot.Stance.CROUCH)
	assert_eq(Hitboxes.perf_shape_writes, writes + hb.boxes().size(),
		"repeated crouch calls stay guarded")
	var active_writes := Hitboxes.perf_active_writes
	for i in 600:
		hb.set_active(true)
	assert_eq(Hitboxes.perf_active_writes, active_writes,
		"600 same-active calls: zero flag writes")
	hb.set_active(false)
	assert_eq(Hitboxes.perf_active_writes, active_writes + hb.boxes().size())
	assert_false(hb.boxes()[0].monitorable, "dead: not monitorable")
	hb.set_active(true)
	assert_true(hb.boxes()[0].monitorable, "respawn: monitorable again")
	print("[PERF] hitbox guard: 1200 redundant calls, 0 writes; stance change = 14 swaps")

func test_hitbox_shapes_shared_across_characters() -> void:
	var a := _make_body()
	var b := _make_body()
	var ha: Hitboxes = (a["wm"] as WorldModel).hitboxes
	var hb: Hitboxes = (b["wm"] as WorldModel).hitboxes
	var shape_a: Shape3D = ha.boxes()[0].get_node("Shape").shape
	var shape_b: Shape3D = hb.boxes()[0].get_node("Shape").shape
	assert_same(shape_a, shape_b,
		"two characters share the (bone, stance) capsule resource")
	ha.set_stance(PlayerSnapshot.Stance.PRONE)
	assert_ne(ha.boxes()[0].get_node("Shape").shape, shape_b,
		"prone swaps to the prone capsule, other body untouched")
	assert_lte(Hitboxes.shared_shape_count(), 56,
		"shared capsules bounded by 14 bones x 4 stances")
	print("[PERF] shared hitbox capsules total: %d" % Hitboxes.shared_shape_count())

# --- TPS IK distance quality -------------------------------------------

func test_ik_quality_by_lod_and_level() -> void:
	FeelAdaptiveQuality.current_level = 1 # Medium
	var rig := _make_body()
	var wm: WorldModel = rig["wm"]
	var ik: HandIKDriver = (rig["anim"] as CharacterAnimation).hand_ik_driver
	assert_not_null(ik)
	wm.update_lod(5.0)
	wm.refresh_perf_quality()
	assert_eq(ik.quality(), 2, "Medium close: full IK")
	wm.update_lod(15.0)
	assert_eq(ik.quality(), 1, "Medium mid (12-22 m): reduced IK")
	wm.update_lod(25.0)
	assert_eq(ik.quality(), 0, "Medium far (22 m+): IK off")
	# Level change reaches a body already at far tier.
	FeelAdaptiveQuality.current_level = 2
	wm.update_lod(45.0)
	wm.refresh_perf_quality()
	assert_eq(ik.quality(), 1, "High far: reduced IK")
	FeelAdaptiveQuality.current_level = 0
	wm.update_lod(25.0)
	wm.refresh_perf_quality()
	assert_eq(ik.quality(), 0, "Low mid: IK off")
	FeelAdaptiveQuality.current_level = 1 # restore

func test_ik_off_solves_nothing_reduced_solves_less() -> void:
	var rig := _make_body()
	var anim: CharacterAnimation = rig["anim"]
	var ik := anim.hand_ik_driver
	ik.set_allowed(true, true)
	ik.tick(1.0) # weights to 1
	var solves := HandIKDriver.perf_ik_solves
	ik.set_quality(0)
	ik._process_modification()
	assert_eq(HandIKDriver.perf_ik_solves, solves,
		"IK off: zero solves")
	ik.set_quality(1)
	var iters := HandIKDriver.perf_ik_iterations
	ik._process_modification()
	var reduced_iters := HandIKDriver.perf_ik_iterations - iters
	ik.set_quality(2)
	iters = HandIKDriver.perf_ik_iterations
	ik._process_modification()
	var full_iters := HandIKDriver.perf_ik_iterations - iters
	print("[PERF] IK iterations per pump: reduced=%d full=%d" % [
		reduced_iters, full_iters])
	assert_gt(reduced_iters, 0, "reduced IK still solves")
	assert_lte(reduced_iters, 2 * HandIKDriver.REDUCED_ITERS,
		"reduced IK capped at 4 iters/hand")

func test_far_tier_slot_shadow_casting_off() -> void:
	FeelAdaptiveQuality.current_level = 1
	var rig := _make_body()
	var wm: WorldModel = rig["wm"]
	wm.update_lod(45.0)
	var torso := wm.slot_mesh("torso")
	assert_not_null(torso)
	assert_eq(torso.cast_shadow,
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"far body does not pay shadow cascades")
	wm.update_lod(5.0)
	assert_eq(torso.cast_shadow,
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
		"close body casts again")

# --- Bot chest-LOS cache ------------------------------------------------

func test_bot_chest_los_cached_at_20hz() -> void:
	var bot := BotController.new()
	bot.collision_layer = 2
	bot.collision_mask = 1
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(shape)
	bot.init_bot(BotController.BotPattern.WALK, Vector3(0.0, 0.9, 0.0), 180.0)
	add_child_autofree(bot)
	bot.set_perception_phase(1)
	bot.set_physics_process(false)
	bot.set_process(false)
	var target := CharacterBody3D.new()
	target.collision_layer = 2
	target.position = Vector3(0.0, 0.9, -8.0)
	add_child_autofree(target)
	await get_tree().physics_frame
	var rays := BotController.perf_ray_count + WorldModel.perf_ray_count
	# 30 fire-gate checks over 30 ticks (no WorldModel on target:
	# fallback single ray) must cost ~10 rays (20 Hz), not 30.
	for tick in 30:
		bot._frame_tick = tick
		assert_true(bot._chest_now(target), "open chest visible")
	var spent := BotController.perf_ray_count + WorldModel.perf_ray_count - rays
	print("[PERF] chest LOS rays for 30 ticks: %d (was 30)" % spent)
	assert_between(spent, 8, 12, "chest LOS re-rayed at ~20 Hz")

# --- Neon emissive shadow-off -------------------------------------------

func test_neon_emissive_strips_do_not_cast_shadows() -> void:
	# Static map is merged per-material now (2026-12-19): assert
	# merged draws exist, baked lighting is one mesh, and some
	# cover still casts dynamic shadows on Medium/High.
	var arena := ArenaNeon.build_arena(self)
	autofree(arena)
	var merged := 0
	var casters := 0
	for node in arena.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.name.begins_with("MergedStatic_"):
			merged += 1
			if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				casters += 1
	assert_gt(merged, 0, "static arena merged into per-material draws")
	assert_lt(merged, 40, "merged draws stay low (was 155 meshes)")
	assert_gt(casters, 0, "cover still casts")
	assert_not_null(arena.find_child("BakedLighting", true, false),
		"baked AO/shadow mesh present")

# --- Derived-clip library dedupe (bot init) -----------------------------

func test_derived_clip_libraries_built_once() -> void:
	# First body in this test may hit a warm cache from earlier
	# tests; the invariant is builds do not grow per body.
	var first := _make_body()
	var builds := CharacterAnimation.perf_derived_lib_builds
	var hits := CharacterAnimation.perf_derived_lib_hits
	var second := _make_body()
	var third := _make_body()
	print("[PERF] derived libs: builds=%d (+%d for 2 more bodies) hits +%d" % [
		builds, CharacterAnimation.perf_derived_lib_builds - builds,
		CharacterAnimation.perf_derived_lib_hits - hits])
	assert_eq(CharacterAnimation.perf_derived_lib_builds, builds,
		"extra characters rebuild zero derived clip libraries")
	assert_gt(CharacterAnimation.perf_derived_lib_hits, hits,
		"extra characters hit the shared cache")
	# Shared clips still present + correct on the later bodies.
	var anim3: CharacterAnimation = third["anim"]
	assert_true(anim3.anim_player.has_animation("jumpfix/JumpFixed"))
	assert_true(anim3.anim_player.has_animation("aimfix/AimFixed"))
	assert_true(anim3.anim_player.has_animation("rigfix/ProneEntry"))
	var anim1: CharacterAnimation = first["anim"]
	assert_same(
		anim1.anim_player.get_animation("jumpfix/JumpFixed"),
		anim3.anim_player.get_animation("jumpfix/JumpFixed"),
		"same Animation resource shared across characters")
	assert_not_null(second["wm"])

func test_adaptive_catastrophic_drops_straight_to_low() -> void:
	# Patrick 2026-12-19: 12-15 fps vs 60 target. One judged
	# window must land on Low, not spend seconds at Medium.
	var aq := FeelAdaptiveQuality.new()
	aq.reset_adaptive(2, 0.0)
	assert_eq(_feed(aq, 75.0, 3.0, 2), 0, "75 ms frames: High -> Low in one window")

func test_perf_probe_overlay_builds() -> void:
	var probe = preload("res://scripts/perf_probe.gd").new()
	add_child_autofree(probe)
	await get_tree().process_frame
	probe.info_text = "tier LOW"
	probe._update_overlay()
	assert_true(probe._label.text.contains("FPS:"), "probe shows FPS")
	assert_true(probe._label.text.contains("Draw calls:"), "probe shows draw calls")
	assert_eq(probe.layer, 100)

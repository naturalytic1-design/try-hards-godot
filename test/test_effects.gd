## Effects tests — EffectsManager (Effects stream).
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
## Covers: every effect spawns + frees itself (no effect emits forever),
## particle counts stay under the caps, nothing uses GPUParticles3D
## (Compatibility renderer rule), tracers forward to the shared pool
## when one is injected and fall back to the internal pool otherwise,
## and the kill confirm is distinct from the hitmarker (gold ELIMINATED
## banner, 1.0 s — not the white 0.12 s X).
extends GutTest

const STEP := 1.0 / 60.0

var _fx: EffectsManager


func before_each() -> void:
	_fx = EffectsManager.new()
	add_child_autofree(_fx)


func after_each() -> void:
	_fx = null


func _step(frames: int) -> void:
	for i in range(frames):
		_fx._process(STEP)


# --- No GPUParticles3D, ever (Compatibility renderer renders nothing) ---

func test_no_gpu_particles_in_tree() -> void:
	assert_eq(_fx.gpu_particles_count(), 0, "manager subtree has no GPUParticles3D")
	for child in _fx.find_children("*", "CPUParticles3D", true, false):
		assert_true(child is CPUParticles3D, "every particle node is CPU-simulated")


## Probe catch: a spark burst rotated to face the impact normal put
## its quads' front faces away from the camera, and back-face culling
## made the burst invisible. Every particle quad must be double-sided.
func test_particle_quads_render_from_both_sides() -> void:
	for p in _fx.find_children("*", "CPUParticles3D", true, false):
		var cpu := p as CPUParticles3D
		assert_not_null(cpu.mesh, "%s has a mesh (draw_pass_1 does not exist on CPUParticles3D)" % cpu.name)
		var mat := (cpu.mesh as PrimitiveMesh).material as StandardMaterial3D
		assert_not_null(mat, "%s mesh has a material" % cpu.name)
		assert_eq(mat.cull_mode, BaseMaterial3D.CULL_DISABLED,
			"%s particle material is double-sided so the burst reads from any angle" % cpu.name)


func test_no_gpu_particles_in_source() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/effects_manager.gd")
	assert_false("GPUParticles3D.new" in src,
		"effects_manager.gd must never instantiate GPUParticles3D")
	assert_false("GPUParticles3D." in src.replace("\"GPUParticles3D\"", ""),
		"effects_manager.gd must never call GPUParticles3D APIs (the one string use is the find_children type filter in gpu_particles_count)")


# --- Particle caps ---

func test_particle_counts_under_cap() -> void:
	assert_true(_fx.max_total_particles() <= EffectsManager.MAX_TOTAL_PARTICLES,
		"worst-case live particles (%d) under the %d cap" % [_fx.max_total_particles(), EffectsManager.MAX_TOTAL_PARTICLES])
	for p in _fx.find_children("*", "CPUParticles3D", true, false):
		var cpu := p as CPUParticles3D
		assert_true(cpu.amount <= 24, "%s amount %d under the per-burst cap" % [cpu.name, cpu.amount])
		assert_true(cpu.one_shot, "%s is one-shot (never emits forever)" % cpu.name)


# --- Muzzle flash: shows, then hides itself ---

func test_muzzle_flash_shows_and_hides() -> void:
	_fx.muzzle_flash(Vector3(0, 1.5, -1), Vector3.FORWARD)
	assert_eq(_fx.active_effect_count(), 1, "flash is live right after the shot")
	_step(10) # 0.16 s > 0.06 s flash life
	assert_eq(_fx.active_effect_count(), 0, "flash hides itself after its lifetime")


func test_muzzle_flash_survives_vertical_direction() -> void:
	_fx.muzzle_flash(Vector3.ZERO, Vector3.UP)
	assert_eq(_fx.active_effect_count(), 1, "straight-up flash still spawns (no looking_at degenerate)")


func test_muzzle_flash_pool_round_robins() -> void:
	for i in range(EffectsManager.FLASH_POOL_SIZE + 2):
		_fx.muzzle_flash(Vector3(i, 1.5, 0), Vector3.FORWARD)
	assert_true(_fx.active_effect_count() <= EffectsManager.FLASH_POOL_SIZE,
		"rapid fire reuses the pool instead of allocating")


# --- Hit spark: bursts at the impact point, then stops ---

func test_hit_spark_bursts_and_stops() -> void:
	_fx.hit_spark(Vector3(2, 1, -3), Vector3.UP)
	assert_eq(_fx.active_effect_count(), 1, "spark is live at the hit point")
	var sparks: Array = _fx.find_children("HitSpark*", "CPUParticles3D", true, false)
	var live := 0
	for s in sparks:
		if (s as CPUParticles3D).emitting:
			live += 1
	assert_eq(live, 1, "exactly one spark burst is emitting")
	_step(40) # 0.66 s > 0.25 s life + margin
	assert_eq(_fx.active_effect_count(), 0, "spark hides itself after its lifetime")


func test_flesh_hit_is_red_burst_not_wall_spark() -> void:
	_fx.hit_spark(Vector3(0, 1, -3), Vector3.BACK, true, false)
	var sparks: Array = _fx.find_children("HitSpark*", "CPUParticles3D", true, false)
	var live: CPUParticles3D = null
	for s in sparks:
		if (s as CPUParticles3D).emitting:
			live = s
	assert_not_null(live, "flesh burst emitting")
	var mat := (live.mesh as QuadMesh).material as StandardMaterial3D
	assert_true(mat.albedo_color.r > 0.4 and mat.albedo_color.g < 0.15,
		"flesh burst is dark red, distinct from white wall sparks")
	assert_true(live.scale_amount_max > 1.5, "flesh particles bigger than sparks")
	# Next wall hit on the same pool slot restores spark look.
	for i in EffectsManager.SPARK_POOL_SIZE:
		_fx.hit_spark(Vector3(i, 1, -3), Vector3.BACK, false, false)
	assert_true(mat.albedo_color.g > 0.8, "wall spark look restored after flesh burst")


func test_hit_spark_survives_floor_normal() -> void:
	_fx.hit_spark(Vector3.ZERO, Vector3.UP)
	assert_eq(_fx.active_effect_count(), 1, "floor hit (normal = up) still sparks")


# --- Tracer: forwards to the shared pool, else internal pool ---

func test_tracer_uses_internal_pool_without_shared_pool() -> void:
	_fx.tracer(Vector3.ZERO, Vector3(0, 0, -20))
	assert_eq(_fx.active_effect_count(), 1, "tracer shows from the internal pool")
	_step(10)
	assert_eq(_fx.active_effect_count(), 0, "tracer hides itself after 0.1 s")


func test_tracer_forwards_to_shared_pool() -> void:
	var shared := TracerPool.new()
	add_child_autofree(shared)
	_fx.tracer_pool = shared
	_fx.tracer(Vector3.ZERO, Vector3(0, 0, -20))
	assert_eq(_fx.active_effect_count(), 0, "manager shows nothing itself when forwarding")
	var shown := 0
	for t in shared.find_children("*", "MeshInstance3D", true, false):
		if (t as MeshInstance3D).visible:
			shown += 1
	assert_eq(shown, 1, "the shared pool fired exactly one tracer")


func test_tracer_ignores_point_blank_shot() -> void:
	_fx.tracer(Vector3.ZERO, Vector3(0, 0, -0.2))
	assert_eq(_fx.active_effect_count(), 0, "a <0.5 m tracer is skipped")


# --- Death burst: burst + ring + smoke, then all gone ---

func test_death_burst_shows_burst_ring_and_smoke() -> void:
	_fx.death_burst(Vector3(3, 0, -5))
	# Burst + ring count as one pool slot each in active_effect_count,
	# plus the smoke puff death_burst() fires internally.
	assert_true(_fx.active_effect_count() >= 2, "death leaves a burst and a smoke puff")
	_step(120) # 2 s > 0.7 s burst + 1.4 s smoke
	assert_eq(_fx.active_effect_count(), 0, "death burst, ring and smoke all clean up")


# --- Kill confirm: distinct from the hitmarker, self-hiding ---

func test_kill_confirm_shows_banner_and_hides() -> void:
	_fx.kill_confirm()
	assert_true(_fx.is_kill_confirm_visible(), "kill confirm shows")
	var label: Label = _fx.get_node("KillConfirmLayer/KillConfirmRoot/KillRow/KillConfirm") as Label
	assert_eq(label.text, "ELIMINATED", "kill confirm text is ELIMINATED, not the hitmarker X")
	assert_true(label.get_theme_color("font_color").g > 0.5 and label.get_theme_color("font_color").r > 0.9,
		"kill confirm is white, no gold/yellow")
	_step(70) # 1.16 s > 1.0 s confirm life
	assert_false(_fx.is_kill_confirm_visible(), "kill confirm hides itself")


func test_kill_confirm_restarts_on_second_kill() -> void:
	_fx.kill_confirm()
	_step(40)
	_fx.kill_confirm() # second kill mid-banner restarts the timer
	_step(40)
	assert_true(_fx.is_kill_confirm_visible(), "second kill restarts the banner")
	_step(40)
	assert_false(_fx.is_kill_confirm_visible(), "banner still hides after the restarted lifetime")


# --- Smoke: rises, then stops ---

func test_smoke_puff_shows_and_stops() -> void:
	_fx.smoke_puff(Vector3(1, 0.5, -2))
	assert_eq(_fx.active_effect_count(), 1, "smoke puff is live")
	var smokes: Array = _fx.find_children("SmokePuff*", "CPUParticles3D", true, false)
	for s in smokes:
		if (s as CPUParticles3D).visible:
			assert_true((s as CPUParticles3D).gravity.y > 0.0, "smoke rises, it does not fall")
	_step(120) # 2 s > 1.4 s life
	assert_eq(_fx.active_effect_count(), 0, "smoke hides itself after its lifetime")


# --- Rapid fire: nothing leaks, nothing sticks on ---

func test_rapid_fire_all_effects_clean_up() -> void:
	for i in 20:
		_fx.muzzle_flash(Vector3(i, 1.5, 0), Vector3.FORWARD)
		_fx.hit_spark(Vector3(i, 1, -5), Vector3.BACK)
		_fx.tracer(Vector3(i, 1.5, 0), Vector3(i, 1, -20))
		_fx.smoke_puff(Vector3(i, 0.5, -5))
	_fx.death_burst(Vector3.ZERO)
	_fx.kill_confirm()
	assert_true(_fx.active_effect_count() > 0, "the barrage is live")
	_step(180) # 3 s: every lifetime has expired
	assert_eq(_fx.active_effect_count(), 0, "every effect from the barrage cleaned itself up")

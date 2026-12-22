## Sound/hit/body feel (Patrick 2026-12-17): per-gun real recordings,
## per-action/surface sounds, hit variants, directional damage,
## gait bob + lean. Headless: streams load, play_* stay silent but
## record last_action/last_hit_variant.
extends GutTest

var _am: TryHardsAudioManager

func before_each() -> void:
	_am = TryHardsAudioManager.new()
	add_child_autofree(_am)

func test_per_gun_sounds_distinct_and_loaded() -> void:
	assert_true(_am.streams_loaded())
	var seen := {}
	for gun_id in TryHardsAudioManager.GUN_IDS:
		for kind in ["fire_", "fire_%s_far", "reload_"]:
			var key: String = (kind % gun_id) if "%s" in kind else kind + gun_id
			var path := "res://audio/%s.ogg" % key
			assert_true(ResourceLoader.exists(path), "missing " + path)
			var res: Resource = ResourceLoader.load(path)
			assert_true(res is AudioStream, "not audio " + path)
			assert_false(seen.has(res), "gun sound reused: " + key)
			seen[res] = true
	# GunData resources point at their own gun's sounds.
	for gun_id in TryHardsAudioManager.GUN_IDS:
		var gun: GunData = ResourceLoader.load("res://resources/guns/%s.tres" % gun_id)
		assert_not_null(gun.fire_near)
		assert_not_null(gun.fire_far)
		assert_ne(gun.fire_near, gun.fire_far, gun_id + " far must differ from near")
		assert_eq(gun.reload_steps.size(), 1)
		assert_not_null(gun.dry_fire)

func test_action_and_surface_sounds_loaded() -> void:
	for kind in TryHardsAudioManager.ACTION_PATHS:
		assert_true(ResourceLoader.exists(TryHardsAudioManager.ACTION_PATHS[kind]), kind)
	for surf in TryHardsAudioManager.SURFACES:
		for side in ["a", "b"]:
			assert_true(ResourceLoader.exists("res://audio/step_%s_%s.ogg" % [surf, side]))

func test_hit_variants_and_actions_record() -> void:
	_am.play_hit_variant(false, false)
	assert_eq(_am.last_hit_variant, "body")
	_am.play_hit_variant(true, false)
	assert_eq(_am.last_hit_variant, "head")
	_am.play_hit_variant(true, true)
	assert_eq(_am.last_hit_variant, "kill")
	_am.play_hit_variant(false, false, "chest", true)
	assert_eq(_am.last_hit_variant, "armour")
	_am.play_hit_variant(false, false, "chest", true, true)
	assert_eq(_am.last_hit_variant, "armour_break")
	_am.play_action("slide")
	assert_eq(_am.last_action, "slide")
	_am.play_reload_gun("ak47")
	assert_eq(_am.last_action, "reload_ak47")
	_am.play_damage_taken(Vector3(3, 0, 0), 10.0)
	assert_eq(_am.last_action, "damage_taken")

func test_world_kind_radii() -> void:
	assert_eq(TryHardsAudioManager.radius_for("gunshot_ak47"), 120.0)
	assert_eq(TryHardsAudioManager.radius_for("reload_glock"), 15.0)
	assert_gt(TryHardsAudioManager.radius_for("slide"), 0.0)
	assert_gt(TryHardsAudioManager.radius_for("land_hard"),
		TryHardsAudioManager.radius_for("land_soft"))

func test_gait_bob_and_lean_present() -> void:
	var m := PlayerMovement.new()
	add_child_autofree(m)
	m.velocity = Vector3(0, 0, -5.5)
	m.speed = 5.5
	# Simulate grounded sprint ticks; bob must move off zero and the
	# camera offset must carry it (ADS off).
	m.set_physics_process(false)
	for i in 30:
		m._step_accum = fmod(m._step_accum + 5.5 / 60.0, 2.0)
		m._update_fov_and_roll(1.0 / 60.0)
	assert_ne(m.gait_bob, Vector3.ZERO, "gait bob never moved")
	assert_true(absf(m.gait_bob.y) <= 0.031, "bob too big: %s" % m.gait_bob)

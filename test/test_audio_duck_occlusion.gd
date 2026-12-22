## Ducking + graded occlusion tests (mech-audio-duck).
## Covers: bus split/routing, duck envelope (attack/hold/release),
## duck gain stage composing with settings bus volume (not fighting
## it), trigger strength by kind/distance, graded multi-wall
## occlusion cutoffs with real physics walls, impact folding.
extends GutTest

var _am: TryHardsAudioManager


func before_each() -> void:
	_am = TryHardsAudioManager.new()
	add_child_autofree(_am)


func after_each() -> void:
	# Leave buses at unity for other suites sharing AudioServer.
	_am.trigger_duck(0.0)
	for i in 40:
		_am.advance_duck(0.1)
	_am = null


func test_buses_exist_and_route() -> void:
	TryHardsAudioManager.ensure_buses()
	for bus_name in ["Music", "SFX", "Voice", "Footsteps"]:
		assert_true(AudioServer.get_bus_index(bus_name) >= 0,
			"bus exists: " + bus_name)
	var foot := AudioServer.get_bus_index("Footsteps")
	assert_eq(AudioServer.get_bus_send(foot), "SFX",
		"Footsteps sends to SFX (boost + duck stack there)")
	for bus_name in ["Music", "Voice"]:
		assert_eq(AudioServer.get_bus_send(
			AudioServer.get_bus_index(bus_name)), "Master",
			bus_name + " sends to Master")
	# SFX routes through the shared interior reverb bus (Dec 22).
	assert_eq(AudioServer.get_bus_send(
		AudioServer.get_bus_index("SFX")), "ReverbInterior",
		"SFX sends to ReverbInterior")


func test_duck_depths_voice_and_sfx_never_duck() -> void:
	assert_almost_eq(TryHardsAudioManager.duck_depth_db("Music", 1.0),
		-12.0, 0.01)
	assert_almost_eq(TryHardsAudioManager.duck_depth_db("Footsteps", 1.0),
		-5.0, 0.01, "footsteps duck less than music: intel stays readable")
	assert_almost_eq(TryHardsAudioManager.duck_depth_db("Voice", 1.0),
		0.0, 0.01)
	assert_almost_eq(TryHardsAudioManager.duck_depth_db("SFX", 1.0),
		0.0, 0.01)
	assert_almost_eq(TryHardsAudioManager.duck_depth_db("Music", 0.5),
		-6.0, 0.01)


func test_duck_strength_by_kind_and_distance() -> void:
	assert_almost_eq(TryHardsAudioManager.duck_strength_for("gunshot", 0.0),
		0.9, 0.01, "own gunfire ducks near-full")
	assert_true(TryHardsAudioManager.duck_strength_for("gunshot_ak47", 10.0)
		> TryHardsAudioManager.duck_strength_for("gunshot_ak47", 60.0),
		"far gunfire ducks less")
	assert_almost_eq(TryHardsAudioManager.duck_strength_for("gunshot", 90.0),
		0.0, 0.01, "very far gunfire does not duck")
	assert_true(TryHardsAudioManager.duck_strength_for(
		"gunshot_suppressed", 0.0)
		< TryHardsAudioManager.duck_strength_for("gunshot", 0.0),
		"suppressed ducks less")
	assert_almost_eq(TryHardsAudioManager.duck_strength_for("equipment", 0.0),
		1.0, 0.01, "close explosion ducks full")
	assert_almost_eq(TryHardsAudioManager.duck_strength_for(
		"footstep_sprint", 2.0), 0.0, 0.01, "footsteps never duck music")
	assert_almost_eq(TryHardsAudioManager.duck_strength_for("reload_ak47", 2.0),
		0.0, 0.01)


func test_duck_envelope_attack_hold_release() -> void:
	_am.trigger_duck(0.9, 0.12)
	_am.advance_duck(0.02) # 20 ms in: fast attack, not instant click
	assert_true(_am.duck_amount() > 0.3 and _am.duck_amount() < 0.9,
		"attack ramps: %.2f" % _am.duck_amount())
	_am.advance_duck(0.05)
	assert_almost_eq(_am.duck_amount(), 0.9, 0.01, "full duck reached")
	_am.advance_duck(0.1) # inside hold
	assert_almost_eq(_am.duck_amount(), 0.9, 0.01, "hold keeps duck down")
	for i in 20:
		_am.advance_duck(0.1)
	assert_almost_eq(_am.duck_amount(), 0.0, 0.01,
		"release returns to unity")


func test_duck_burst_refreshes_hold() -> void:
	_am.trigger_duck(0.9, 0.12)
	_am.advance_duck(0.05)
	for i in 10: # full-auto: re-trigger every 90 ms for ~0.9 s
		_am.advance_duck(0.09)
		_am.trigger_duck(0.9, 0.12)
	assert_almost_eq(_am.duck_amount(), 0.9, 0.01,
		"music stays ducked through a burst")


func test_duck_composes_with_settings_volume() -> void:
	# Settings writes bus volume_db; duck must live in the Amplify
	# stage so a slider change mid-duck is not stomped (and the
	# duck does not stomp the slider).
	var music := AudioServer.get_bus_index("Music")
	AudioServer.set_bus_volume_db(music, linear_to_db(0.5))
	_am.trigger_duck(1.0, 0.5)
	_am.advance_duck(0.1)
	assert_almost_eq(AudioServer.get_bus_volume_db(music),
		linear_to_db(0.5), 0.01, "duck leaves bus volume alone")
	# The gunfire stage is the unnamed Amplify; the announcer
	# duck is a second, named stage that composes with it.
	var amp: AudioEffectAmplify = null
	for i in AudioServer.get_bus_effect_count(music):
		var fx := AudioServer.get_bus_effect(music, i)
		if fx is AudioEffectAmplify and fx.resource_name != "announcer_duck":
			amp = fx
	assert_not_null(amp, "duck gain stage exists on Music")
	assert_almost_eq(amp.volume_db, -12.0, 0.01,
		"full duck = -12 dB in the gain stage")
	AudioServer.set_bus_volume_db(music, 0.0)


func test_shot_and_detonation_trigger_duck_headless() -> void:
	_am.play_shot() # silent headless, envelope still testable
	_am.advance_duck(0.05)
	assert_true(_am.duck_amount() > 0.5, "own shot ducks")
	for i in 30:
		_am.advance_duck(0.1)
	_am.play_equipment_detonation(Grenade.Kind.FRAG, Vector3.ZERO)
	_am.advance_duck(0.05)
	assert_true(_am.duck_amount() > 0.8, "frag detonation ducks hardest")


func test_occlusion_table_graded() -> void:
	var expected := [[20500.0, 0.0], [800.0, -3.0], [500.0, -6.0],
		[320.0, -9.0]]
	for walls in 4:
		var occ := TryHardsAudioManager.occlusion_for_walls(walls)
		assert_almost_eq(float(occ["cutoff_hz"]), expected[walls][0], 0.1)
		assert_almost_eq(float(occ["trim_db"]), expected[walls][1], 0.1)
	assert_eq(int(TryHardsAudioManager.occlusion_for_walls(9)["walls"]), 3,
		"wall count caps at 3")
	# audibility back-compat: bool-only call = 1 wall when occluded.
	var a := TryHardsAudioManager.audibility("gunshot", 10.0, true)
	assert_almost_eq(float(a["cutoff_hz"]),
		TryHardsAudioManager.OCCLUDED_CUTOFF_HZ, 0.1)
	var b := TryHardsAudioManager.audibility("gunshot", 10.0, true, 2)
	assert_almost_eq(float(b["cutoff_hz"]), 500.0, 0.1,
		"two walls muffle more than one")


func _make_wall(pos: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 3.0, 6.0)
	shape.shape = box
	wall.add_child(shape)
	wall.position = pos
	add_child_autofree(wall)
	return wall


func test_occlusion_raycast_counts_walls() -> void:
	var listener := Node3D.new()
	listener.position = Vector3(6.0, 1.0, 0.0)
	add_child_autofree(listener)
	_am.listener_node = listener
	_make_wall(Vector3(3.0, 1.0, 0.0))
	_make_wall(Vector3(0.0, 1.0, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var two := _am.occlusion_profile(listener.position, Vector3(-4.0, 1.0, 0.0))
	assert_eq(int(two["walls"]), 2, "two container walls counted")
	assert_almost_eq(float(two["cutoff_hz"]), 500.0, 0.1)
	var one := _am.occlusion_profile(listener.position, Vector3(1.5, 1.0, 0.0))
	assert_eq(int(one["walls"]), 1, "one wall counted")
	var clear := _am.occlusion_profile(listener.position, Vector3(6.0, 1.0, -5.0))
	assert_eq(int(clear["walls"]), 0, "open line is clear")
	assert_true(_am.is_occluded(listener.position, Vector3(-4.0, 1.0, 0.0)))
	assert_false(_am.is_occluded(listener.position, Vector3(6.0, 1.0, -5.0)))
	# World event through both walls carries the graded cutoff.
	var ev := _am.play_world_event("footstep_sprint", Vector3(-4.0, 1.0, 0.0))
	assert_eq(int(ev["walls"]), 2)
	assert_almost_eq(float(ev["cutoff_hz"]), 500.0, 0.1)
	assert_almost_eq(float(ev["trim_db"]), -6.0, 0.1)
	_am.listener_node = null


func test_impact_profile_folds_occlusion() -> void:
	var listener := Node3D.new()
	listener.position = Vector3(6.0, 1.0, 0.0)
	add_child_autofree(listener)
	_am.listener_node = listener
	_make_wall(Vector3(3.0, 1.0, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Impact on the far side of the wall from the listener.
	var prof := _am.play_bullet_impact("metal", Vector3(0.0, 1.0, 0.0),
		Vector3.RIGHT, Vector3.LEFT)
	assert_eq(int(prof["walls"]), 1, "impact behind wall is occluded")
	assert_true(float(prof["cutoff_hz"]) <= 800.0,
		"occlusion cutoff wins over distance cutoff")
	_am.listener_node = null

## Announcer / world-distance / UI / suppressed tests (bo6-audio).
## Covers: announcer priority queue + duck stages composing with
## gunfire duck, kill-chain/streak/first-blood tracker, countdown
## dedupe, distant-gunfire delay + air absorption + suppressed
## profile, world voice priority stealing, deterministic UI pool,
## own footsteps off the boosted Footsteps bus.
extends GutTest

var _am: TryHardsAudioManager


func before_each() -> void:
	_am = TryHardsAudioManager.new()
	add_child_autofree(_am)
	_am.reset_announcer_match()


func after_each() -> void:
	for i in 40:
		_am.advance_duck(0.1)
	_am = null


func test_announcer_priority_queue() -> void:
	assert_true(_am.play_announcer("double_kill", 1000))
	assert_false(_am.play_announcer("countdown_tick", 1050),
		"lower call dropped while announcer busy")
	assert_false(_am.play_announcer("triple_kill", 1050) == false,
		"higher call preempts")
	assert_false(_am.play_announcer("bogus", 99999), "unknown dropped")
	assert_true(_am.play_announcer("victory", 99999))


func test_announcer_duck_composes_with_gunfire_duck() -> void:
	_am.play_announcer("first_blood", 1000)
	_am.trigger_duck(1.0, 0.5)
	_am.advance_duck(0.1)
	assert_almost_eq(_am.announcer_duck_amount(), 1.0, 0.01)
	var music := AudioServer.get_bus_index("Music")
	var stages: Array[float] = []
	for i in AudioServer.get_bus_effect_count(music):
		var fx := AudioServer.get_bus_effect(music, i)
		if fx is AudioEffectAmplify:
			stages.append(fx.volume_db)
	assert_eq(stages.size(), 2, "gunfire + announcer stages both exist")
	assert_true(-12.0 in stages, "gunfire stage -12 dB: %s" % [stages])
	assert_true(-10.0 in stages, "announcer stage -10 dB: %s" % [stages])
	assert_almost_eq(
		TryHardsAudioManager.announcer_duck_depth_db("Voice", 1.0),
		0.0, 0.01, "announcer never ducks its own Voice bus")


func test_kill_chain_first_blood_and_streak() -> void:
	assert_eq(_am.register_local_kill(0.0), "first_blood")
	assert_eq(_am.register_local_kill(2.0), "double_kill")
	assert_eq(_am.register_local_kill(4.0), "triple_kill")
	assert_eq(_am.register_local_kill(6.0), "quad_kill")
	_am.register_local_death()
	assert_eq(_am.register_local_kill(20.0), "",
		"chain/streak reset on death, first blood spent")
	for i in 3:
		_am.register_local_kill(30.0 + i * 10.0)
	assert_eq(_am.register_local_kill(70.0), "rampage",
		"5-kill streak (1 + 3 + this) calls rampage")


func test_countdown_ticks_dedupe() -> void:
	assert_false(_am.play_countdown_tick(30.0), "no tick at 30 s")
	assert_true(_am.play_countdown_tick(4.6, 1000))
	assert_false(_am.play_countdown_tick(4.2, 2000), "same second deduped")
	assert_true(_am.play_countdown_tick(3.9, 3000))


func test_world_gunfire_delay_and_air_absorption() -> void:
	var near := TryHardsAudioManager.world_sound_profile(
		"gunshot_ak47", 3.0, 0)
	var far := TryHardsAudioManager.world_sound_profile(
		"gunshot_ak47", 68.6, 0)
	assert_almost_eq(float(far["delay_s"]), 0.2, 0.01,
		"68.6 m at 343 m/s arrives 200 ms late")
	assert_lt(float(far["cutoff_hz"]), float(near["cutoff_hz"]),
		"air absorption dulls distant gunfire")
	var walled := TryHardsAudioManager.world_sound_profile(
		"gunshot_ak47", 10.0, 2)
	assert_almost_eq(float(walled["cutoff_hz"]), 500.0, 0.01,
		"occlusion cutoff still wins when lower")
	var step := TryHardsAudioManager.world_sound_profile(
		"footstep_sprint", 20.0, 0)
	assert_almost_eq(float(step["delay_s"]), 0.0, 0.001,
		"footsteps keep zero delay (cadence intel)")


func test_suppressed_profile_and_stream() -> void:
	var prof := TryHardsAudioManager.world_sound_profile(
		"gunshot_suppressed", 5.0, 0)
	assert_lte(float(prof["cutoff_hz"]), 2500.0)
	assert_almost_eq(float(prof["trim_db"]), -6.0, 0.01)
	assert_not_null(_am.suppressed_stream())
	assert_ne(_am.suppressed_stream(), _am._shot_stream,
		"suppressed is its own synth, not the generic shot")
	_am.play_shot_gun(null, 1.0, true)
	assert_eq(_am.last_action, "shot_suppressed")


func test_world_voice_priority_stealing() -> void:
	# Free voice first.
	assert_eq(TryHardsAudioManager.pick_voice_index(
		[true, false, true], [3, 1, 1], [10.0, 5.0, 30.0], 1), 1)
	# All busy: gunfire steals the farthest footstep voice.
	assert_eq(TryHardsAudioManager.pick_voice_index(
		[true, true, true], [3, 1, 1], [10.0, 5.0, 30.0], 3), 2)
	# A footstep never steals from gunfire-only pool.
	assert_eq(TryHardsAudioManager.pick_voice_index(
		[true, true], [3, 3], [10.0, 40.0], 1), -1)
	assert_eq(TryHardsAudioManager.world_voice_priority(
		"gunshot_mp5"), 3)
	assert_eq(TryHardsAudioManager.world_voice_priority(
		"footstep_walk"), 1)


func test_ui_pool_deterministic_and_error() -> void:
	for kind in ["select", "confirm", "back", "error", "click"]:
		assert_true(_am.play_ui(kind), "ui kind plays: " + kind)
		assert_eq(_am.last_ui, kind)
	for p in _am._ui_players:
		assert_eq(p.bus, "Voice", "UI on never-ducked Voice bus")
		assert_almost_eq(p.pitch_scale, 1.0, 0.001,
			"UI pitch deterministic")


func test_own_footsteps_not_on_boosted_bus() -> void:
	assert_eq(_am._local_step_player.bus, "SFX",
		"own steps stay put under footstep boost/duck")
	for p in _am._footstep_players:
		assert_eq(p.bus, "Footsteps", "enemy steps keep boost bus")


func test_every_surface_has_own_step_pair() -> void:
	assert_true(_am.streams_loaded(), "all streams incl. new pairs load")
	for surf in ["metal", "dirt", "sand"]:
		_am.play_footstep_local("footstep_walk", surf, true)
		assert_eq(String(_am.last_footstep["sample"]), surf)

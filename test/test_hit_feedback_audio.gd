## Hit-feedback audio tests (body thud / head ding / kill confirm).
## Covers: deterministic pitch/volume identity from the existing
## streams, zero-delay same-call voice allocation, rapid hits
## overlapping in a dedicated pool instead of cutting off, and the
## hit sidechain dipping SFX (gunfire) briefly while the tick
## itself plays on the never-ducked Voice bus. Headless: playback
## stays silent (silence rule) but allocation, routing and both
## duck envelopes are fully observable.
extends GutTest

const FASTEST_HIT_INTERVAL_S := 60.0 / 800.0 # MP5, 800 rpm

var _am: TryHardsAudioManager


func before_each() -> void:
	_am = TryHardsAudioManager.new()
	add_child_autofree(_am)


func after_each() -> void:
	# Leave every bus at unity for other suites sharing AudioServer.
	for i in 40:
		_am.advance_duck(0.1)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), 0.0)
	_am = null


func _amplify_on(bus_name: String) -> AudioEffectAmplify:
	var bus := AudioServer.get_bus_index(bus_name)
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectAmplify:
			return AudioServer.get_bus_effect(bus, i)
	return null


func test_head_ding_and_body_thud_are_distinct() -> void:
	var body := TryHardsAudioManager.hit_feedback_profile(false, false)
	var head := TryHardsAudioManager.hit_feedback_profile(true, false)
	assert_eq(String(body["kind"]), "hit_body")
	assert_eq(String(head["kind"]), "hit_head")
	# Pitch identity: body pitched down into a thud, head up into
	# a ding, far enough apart to read instantly mid-spray.
	assert_true(float(body["pitch"]) < 0.9, "body pitch is a thud")
	assert_true(float(head["pitch"]) > 1.3, "head pitch is a ding")
	assert_true(float(head["pitch"]) / float(body["pitch"]) >= 1.5,
		"head/body pitch ratio is unmistakable")
	# The head sample is the quieter recording, so it is lifted
	# above the body voice instead of hiding under gunfire.
	assert_true(float(head["volume_db"]) > float(body["volume_db"]),
		"head voice sits above body voice")
	# Existing streams only, and they are different recordings.
	var body_stream: AudioStream = _am._action_streams["hit_body"]
	var head_stream: AudioStream = _am._action_streams["hit_head"]
	assert_not_null(body_stream)
	assert_not_null(head_stream)
	assert_ne(body_stream, head_stream)


func test_hit_voice_allocated_same_call_zero_delay() -> void:
	# No await, no frame: the voice must already exist, fully
	# configured, the moment play_hit_variant returns.
	_am.play_hit_variant(true, false)
	assert_eq(_am.last_hit_variant, "head")
	assert_eq(_am.hit_feedback_count, 1)
	assert_eq(int(_am.last_hit_feedback["voices"]), 1)
	var idx: int = _am.last_hit_feedback["player_indices"][0]
	var p := _am._hit_players[idx]
	assert_eq(p.stream, _am._action_streams["hit_head"])
	assert_almost_eq(p.pitch_scale,
		TryHardsAudioManager.HIT_HEAD_PITCH, 0.001)
	assert_almost_eq(p.volume_db,
		TryHardsAudioManager.HIT_HEAD_VOLUME_DB, 0.001)
	assert_eq(String(p.bus), "Voice", "tick rides the never-ducked bus")
	assert_false(p.playing, "silence rule: nothing plays headless")


func test_kill_layers_confirm_over_hit_voice_same_call() -> void:
	_am.play_hit_variant(false, true)
	assert_eq(_am.last_hit_variant, "kill")
	assert_eq(int(_am.last_hit_feedback["voices"]), 2,
		"kill confirm + hit voice, both in the same call")
	var indices: Array = _am.last_hit_feedback["player_indices"]
	assert_ne(indices[0], indices[1], "layers take distinct players")
	var confirm := _am._hit_players[indices[0]]
	var hit := _am._hit_players[indices[1]]
	assert_eq(confirm.stream, _am._action_streams["kill_confirm"])
	assert_almost_eq(confirm.pitch_scale,
		TryHardsAudioManager.HIT_KILL_PITCH, 0.001)
	assert_eq(hit.stream, _am._action_streams["hit_body"])
	assert_true(hit.volume_db
		< TryHardsAudioManager.HIT_BODY_VOLUME_DB,
		"hit voice trimmed under the confirm so the stack clips not")


func test_rapid_hits_overlap_never_cut_off() -> void:
	# A full pool of alternating hits: every tick keeps its own
	# player, stream and pitch — none is overwritten by the next.
	var seen := {}
	for i in TryHardsAudioManager.HIT_POOL_SIZE:
		_am.play_hit_variant(i % 2 == 1, false)
		var idx: int = _am.last_hit_feedback["player_indices"][0]
		assert_false(seen.has(idx), "hit %d reused a live player" % i)
		seen[idx] = true
	for i in TryHardsAudioManager.HIT_POOL_SIZE:
		var p := _am._hit_players[i]
		var head := i % 2 == 1
		assert_eq(p.stream,
			_am._action_streams["hit_head" if head else "hit_body"])
		assert_almost_eq(p.pitch_scale,
			TryHardsAudioManager.HIT_HEAD_PITCH if head
			else TryHardsAudioManager.HIT_BODY_PITCH, 0.001)
	# Pool depth vs the fastest gun: the pool only wraps after
	# HIT_POOL_SIZE intervals, longer than any pitched voice, so
	# the reused (oldest) voice has already finished.
	for kind in ["hit_body", "hit_head", "kill_confirm"]:
		var profile := TryHardsAudioManager.hit_feedback_profile(
			kind == "hit_head", kind == "kill_confirm")
		var pitch := float(profile["kill_pitch"]) \
			if kind == "kill_confirm" else float(profile["pitch"])
		var voice_s: float = _am._action_streams[kind].get_length() / pitch
		assert_true(TryHardsAudioManager.HIT_POOL_SIZE
			* FASTEST_HIT_INTERVAL_S > voice_s,
			"%s voice (%.3fs) ends before pool wraps" % [kind, voice_s])


func test_hit_ducks_gunfire_briefly_not_itself() -> void:
	# Settings slider position on SFX must survive the duck: the
	# dip lives in the Amplify stage, not bus volume_db.
	var sfx := AudioServer.get_bus_index("SFX")
	AudioServer.set_bus_volume_db(sfx, linear_to_db(0.5))
	_am.play_hit_variant(false, false)
	_am.advance_duck(0.02) # 20 ms: fast attack has landed
	assert_almost_eq(_am.hit_duck_amount(), 1.0, 0.01)
	var stage := _amplify_on("SFX")
	assert_not_null(stage, "hit-duck gain stage exists on SFX")
	assert_almost_eq(stage.volume_db,
		TryHardsAudioManager.HIT_DUCK_DEPTH_DB, 0.01,
		"gunfire bus dips under the tick")
	assert_almost_eq(AudioServer.get_bus_volume_db(sfx),
		linear_to_db(0.5), 0.01, "duck leaves the SFX slider alone")
	# The tick itself cannot be ducked: it is on Voice, Voice has
	# no duck stage, and neither envelope touches Voice depth.
	var idx: int = _am.last_hit_feedback["player_indices"][0]
	assert_eq(String(_am._hit_players[idx].bus), "Voice")
	assert_null(_amplify_on("Voice"), "no duck stage on Voice")
	assert_almost_eq(TryHardsAudioManager.duck_depth_db("Voice", 1.0),
		0.0, 0.01)
	assert_almost_eq(TryHardsAudioManager.duck_depth_db("SFX", 1.0),
		0.0, 0.01, "gunfire envelope still never ducks SFX itself")
	# Brief: hold + release returns SFX to unity well under a
	# second, and the hit never triggered the music duck.
	assert_almost_eq(_am.duck_amount(), 0.0, 0.01,
		"a hit does not duck Music/Footsteps")
	for i in 10:
		_am.advance_duck(0.1)
	assert_almost_eq(_am.hit_duck_amount(), 0.0, 0.01)
	assert_almost_eq(stage.volume_db, 0.0, 0.01, "SFX back to unity")


func test_gunfire_duck_does_not_dip_hit_bus() -> void:
	_am.play_shot() # silent headless, envelope still testable
	_am.advance_duck(0.05)
	assert_true(_am.duck_amount() > 0.5, "own shot ducks Music")
	assert_almost_eq(_am.hit_duck_amount(), 0.0, 0.01,
		"gunfire alone does not dip SFX")
	assert_almost_eq(_amplify_on("SFX").volume_db, 0.0, 0.01)
	assert_true(_amplify_on("Music").volume_db < 0.0)
	# Shot players stay on SFX (the bus a hit dips); hit players
	# stay on Voice. Buses and routing are otherwise untouched.
	for p in _am._shot_players:
		assert_eq(String(p.bus), "SFX")
	for p in _am._hit_players:
		assert_eq(String(p.bus), "Voice")
	assert_eq(AudioServer.get_bus_send(
		AudioServer.get_bus_index("Footsteps")), "SFX")
	for bus_name in ["Music", "Voice"]:
		assert_eq(AudioServer.get_bus_send(
			AudioServer.get_bus_index(bus_name)), "Master")
	# Dec 22 reverb: SFX routes through the shared interior
	# reverb bus (wet near-zero outdoors), then to Master.
	assert_eq(AudioServer.get_bus_send(
		AudioServer.get_bus_index("SFX")), "ReverbInterior")

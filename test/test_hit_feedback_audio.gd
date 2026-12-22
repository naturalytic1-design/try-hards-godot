## Hit-feedback audio tests (tick + flesh/head/armour impact / kill / plate break).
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


func test_flesh_head_armour_are_distinct_recordings() -> void:
	var body := TryHardsAudioManager.hit_feedback_profile(false, false, "chest", false)
	var head := TryHardsAudioManager.hit_feedback_profile(true, false, "head", true)
	var armour := TryHardsAudioManager.hit_feedback_profile(false, false, "chest", true)
	var limb := TryHardsAudioManager.hit_feedback_profile(false, false, "thigh", false)
	assert_eq(String(body["kind"]), "hit_body")
	assert_eq(String(head["kind"]), "hit_head", "head crack wins over armour")
	assert_eq(String(armour["kind"]), "hit_armour", "plate wins over flesh")
	assert_eq(String(limb["kind"]), "hit_body")
	assert_true(float(head["tick_pitch"]) > float(body["tick_pitch"]))
	assert_true(float(armour["tick_pitch"]) < float(body["tick_pitch"]))
	# Two takes per kind, all distinct loaded recordings.
	var seen := {}
	for kind in ["hit_body_a", "hit_body_b", "hit_head_a", "hit_head_b",
			"hit_armour_a", "hit_armour_b", "hit_tick", "kill_confirm",
			"armour_plate_break"]:
		var stream: AudioStream = _am._action_streams[kind]
		assert_not_null(stream, kind)
		assert_false(seen.has(stream), "reused recording: " + kind)
		seen[stream] = true


func test_hit_voice_allocated_same_call_zero_delay() -> void:
	# No await, no frame: the voice must already exist, fully
	# configured, the moment play_hit_variant returns.
	_am.play_hit_variant(true, false)
	assert_eq(_am.last_hit_variant, "head")
	assert_eq(_am.hit_feedback_count, 1)
	assert_eq(int(_am.last_hit_feedback["voices"]), 2, "tick + head impact")
	var tick := _am._hit_players[_am.last_hit_feedback["player_indices"][0]]
	assert_eq(tick.stream, _am._action_streams["hit_tick"])
	var idx: int = _am.last_hit_feedback["player_indices"][1]
	var p := _am._hit_players[idx]
	assert_eq(p.stream, _am._action_streams["hit_head_a"])
	assert_almost_eq(p.pitch_scale,
		TryHardsAudioManager.HIT_HEAD_PITCH, 0.001)
	assert_almost_eq(p.volume_db,
		TryHardsAudioManager.HIT_HEAD_VOLUME_DB, 0.001)
	assert_eq(String(p.bus), "Voice", "tick rides the never-ducked bus")
	assert_false(p.playing, "silence rule: nothing plays headless")


func test_kill_and_plate_break_layer_same_call() -> void:
	_am.play_hit_variant(false, true, "chest", true, true)
	assert_eq(_am.last_hit_variant, "kill")
	assert_eq(int(_am.last_hit_feedback["voices"]), 4,
		"tick + armour impact + plate break + kill confirm")
	var indices: Array = _am.last_hit_feedback["player_indices"]
	var streams: Array = []
	for idx in indices:
		streams.append(_am._hit_players[idx].stream)
	assert_eq(streams[0], _am._action_streams["hit_tick"])
	assert_eq(streams[1], _am._action_streams["hit_armour_a"])
	assert_eq(streams[2], _am._action_streams["armour_plate_break"])
	assert_eq(streams[3], _am._action_streams["kill_confirm"])
	assert_true(_am._hit_players[indices[1]].volume_db
		< TryHardsAudioManager.HIT_ARMOUR_VOLUME_DB,
		"impact trimmed under kill stack")


func test_rapid_hits_overlap_never_cut_off() -> void:
	# Alternating body/head: tick+impact per hit, takes alternate,
	# no live player reused within the pool.
	var seen := {}
	for i in 8:
		_am.play_hit_variant(i % 2 == 1, false,
			"head" if i % 2 == 1 else "chest", false)
		for idx in _am.last_hit_feedback["player_indices"]:
			assert_false(seen.has(idx), "hit %d reused a live player" % i)
			seen[idx] = true
	# Pool depth vs fastest gun: longest voice ends before wrap.
	for kind in ["hit_body_a", "hit_head_a", "hit_armour_a",
			"kill_confirm", "armour_plate_break", "hit_tick"]:
		var voice_s: float = _am._action_streams[kind].get_length()
		assert_true(TryHardsAudioManager.HIT_POOL_SIZE
			* FASTEST_HIT_INTERVAL_S / 2.0 > voice_s,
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


func test_wz_remix_voice_lengths_stay_short_and_dry() -> void:
	# WZ remix + Patrick correction (2026-12-22): hit is wet
	# flesh 'possh', NOT a tick click — tap is a short possh,
	# head/armour end inside ~0.25 s; body is wetter
	# 'kposhhhh' (Patrick 2026-12-22) with a quiet splat tail
	# to ~0.38 s — pool voices overlap it in a spray string;
	# plate break crackle < 0.42 s.
	# Lengths include Vorbis padding, hence the headroom.
	var tick_s: float = _am._action_streams["hit_tick"].get_length()
	assert_true(tick_s < 0.09, "possh tap short: %.3fs" % tick_s)
	var body_s: float = _am._action_streams["hit_body_a"].get_length()
	var head_s: float = _am._action_streams["hit_head_a"].get_length()
	var armour_s: float = _am._action_streams["hit_armour_a"].get_length()
	assert_true(body_s < 0.42, "wet kposhhhh tail bounded: %.3fs" % body_s)
	assert_true(head_s < body_s, "head snap shorter than flesh")
	assert_true(armour_s < 0.26, "armour crack ends fast: %.3fs" % armour_s)
	var break_s: float = _am._action_streams["armour_plate_break"].get_length()
	assert_true(break_s < 0.42, "plate break crackle: %.3fs" % break_s)
	# Click layer downplayed; wet possh impact leads.
	assert_true(TryHardsAudioManager.HIT_TICK_VOLUME_DB <= -16.0,
		"tick click downplayed, possh foreground")
	assert_true(TryHardsAudioManager.HIT_ARMOUR_VOLUME_DB
		> TryHardsAudioManager.HIT_BODY_VOLUME_DB,
		"crack RMS under flesh, so armour plays louder")

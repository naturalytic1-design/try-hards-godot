## Reverb zones + adaptive combat music (Patrick 2026-12-22).
## Both confirmed absent before building: no AudioEffectReverb
## anywhere, music was one ambient drone + stingers only.
extends GutTest

var _am: TryHardsAudioManager


func before_each() -> void:
	_am = TryHardsAudioManager.new()
	add_child_autofree(_am)


func after_each() -> void:
	_am.stop_combat_music()
	_am.clear_reverb_zones()
	_am = null


func test_reverb_bus_chain_and_wet() -> void:
	TryHardsAudioManager.ensure_buses()
	var sfx := AudioServer.get_bus_index("SFX")
	var rev := AudioServer.get_bus_index(
		TryHardsAudioManager.BUS_REVERB)
	assert_true(rev >= 0, "shared interior reverb bus exists")
	assert_eq(AudioServer.get_bus_send(sfx),
		TryHardsAudioManager.BUS_REVERB,
		"SFX (and Footsteps via SFX) route through reverb")
	assert_eq(AudioServer.get_bus_send(
		AudioServer.get_bus_index("Voice")), "Master",
		"Voice stays dry")
	_am._ensure_reverb()
	var found := false
	for i in AudioServer.get_bus_effect_count(rev):
		if AudioServer.get_bus_effect(rev, i) is AudioEffectReverb:
			found = true
	assert_true(found, "AudioEffectReverb on the bus")


func test_listener_zone_drives_wet() -> void:
	var listener := Node3D.new()
	add_child_autofree(listener)
	_am.listener_node = listener
	var area := Area3D.new()
	add_child_autofree(area)
	_am.register_reverb_zone(area, Vector3(0, 2.2, -13.25),
		Vector3(20.8, 2.2, 4.75))
	assert_eq(_am.reverb_zone_count(), 1)
	listener.global_position = Vector3(0, 1.6, 0) # open yard
	for i in 30:
		_am.advance_feel(0.1)
	assert_false(_am.reverb_interior)
	assert_almost_eq(_am.reverb_wet(),
		TryHardsAudioManager.REVERB_WET_EXTERIOR, 0.01,
		"exterior near-zero wet")
	listener.global_position = Vector3(0, 1.6, -13.0) # in hall
	for i in 30:
		_am.advance_feel(0.1)
	assert_true(_am.reverb_interior)
	assert_almost_eq(_am.reverb_wet(),
		TryHardsAudioManager.REVERB_WET_INTERIOR, 0.01,
		"interior boxy wet")
	assert_true(TryHardsAudioManager.point_in_zones(
		Vector3(20.0, 1.0, -17.0),
		[{"centre": Vector3(0, 2.2, -13.25),
			"half": Vector3(20.8, 2.2, 4.75)}]))
	assert_false(TryHardsAudioManager.point_in_zones(
		Vector3(0, 6.0, -13.0),
		[{"centre": Vector3(0, 2.2, -13.25),
			"half": Vector3(20.8, 2.2, 4.75)}]),
		"hall roof is exterior")


func test_music_layer_weights() -> void:
	var calm := TryHardsAudioManager.music_layer_weights(0.0)
	assert_almost_eq(calm.x, 1.0, 0.001)
	assert_almost_eq(calm.z, 0.0, 0.001)
	var mid := TryHardsAudioManager.music_layer_weights(0.5)
	assert_almost_eq(mid.y, 1.0, 0.001, "tense peaks at mid heat")
	var hot := TryHardsAudioManager.music_layer_weights(1.0)
	assert_almost_eq(hot.z, 1.0, 0.001)
	assert_almost_eq(hot.x, 0.0, 0.001)
	for h in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var w := TryHardsAudioManager.music_layer_weights(h)
		assert_almost_eq(w.x + w.y + w.z, 1.0, 0.001,
			"weights sum to 1 at heat %s" % h)
	assert_eq(TryHardsAudioManager.music_layer_db(0.0, 2), -60.0,
		"intense silent when calm")


func test_heat_attack_and_decay_timing() -> void:
	_am.add_combat_heat(1.0)
	_am.advance_feel(0.5)
	assert_true(_am.combat_heat < 0.4,
		"no snap: 0.5 s in, heat %s" % _am.combat_heat)
	for i in 5:
		_am.advance_feel(0.5)
	assert_true(_am.combat_heat > 0.85,
		"full intensity after ~3 s engagement")
	for i in 12:
		_am.advance_feel(0.5)
	assert_true(_am.combat_heat < 0.15,
		"decayed to calm ~6 s after combat, heat %s"
			% _am.combat_heat)


func test_music_layers_synced_loops() -> void:
	_am.start_combat_music()
	assert_true(_am.music_running())
	assert_eq(_am._music_players.size(), 3)
	for p in _am._music_players:
		assert_eq(p.bus, "Music")
		var stream := p.stream as AudioStreamWAV
		assert_not_null(stream)
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD)
		assert_almost_eq(stream.get_length(),
			TryHardsAudioManager.MUSIC_LOOP_S, 0.05,
			"all layers same loop length = synced")
	_am.stop_combat_music()
	assert_false(_am.music_running())


func test_map_defs_carry_reverb_zones() -> void:
	var dock := MapCatalog.def(MapCatalog.MapId.DRY_DOCK)
	assert_true(dock.has("reverb_zones"), "Dry Dock hall zone")
	var zone: Array = dock["reverb_zones"][0]
	assert_true(TryHardsAudioManager.point_in_zones(
		Vector3(0, 1.6, -13.0),
		[{"centre": zone[0], "half": zone[1] * 0.5}]),
		"hall centre inside zone")

## Audio tests — Sound stream (BUILD 8).
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
## Covers: every sound file loads, no audio plays in headless/editor
## (the silence rule), volume/mute setters write the Master bus, the
## ambient stream loops, and every sound file is small (< 500 KB).
extends GutTest

const MAX_FILE_BYTES := 500 * 1024

var _am: TryHardsAudioManager


func before_each() -> void:
	_am = TryHardsAudioManager.new()
	add_child_autofree(_am)


func after_each() -> void:
	_am = null


func test_every_sound_file_exists_and_loads() -> void:
	for path in TryHardsAudioManager.ALL_PATHS:
		assert_true(ResourceLoader.exists(path), "sound missing: " + path)
		var res: Resource = ResourceLoader.load(path)
		assert_not_null(res, "sound failed to load: " + path)
		assert_true(res is AudioStream, "not an audio stream: " + path)
	assert_true(_am.streams_loaded(), "manager reports a missing stream")


func test_every_sound_file_is_small() -> void:
	for path in TryHardsAudioManager.ALL_PATHS:
		var f := FileAccess.open(path, FileAccess.READ)
		assert_not_null(f, "cannot open sound file: " + path)
		if f == null:
			continue
		var n := f.get_length()
		f.close()
		assert_true(n > 0, "empty sound file: " + path)
		assert_true(n < MAX_FILE_BYTES, "sound over 500 KB: %s (%d bytes)" % [path, n])


func test_no_audio_in_headless_or_editor() -> void:
	# GUT runs headless (CI) or in the editor: the silence rule says
	# nothing may play there, so the manager must report disabled.
	assert_true(_am.is_audio_disabled(), "audio must be disabled headless/in-editor")


func test_play_functions_are_noops_when_disabled() -> void:
	_am.play_shot()
	_am.play_footstep(Vector3(1.0, 0.0, 2.0))
	_am.play_footstep_local()
	_am.play_reload()
	_am.play_hit()
	_am.play_hit(true)
	_am.play_ui_click()
	_am.play_match_start()
	_am.play_match_end()
	_am.start_ambient()
	_am.stop_ambient()
	for child in _am.get_children():
		if child is AudioStreamPlayer:
			assert_false((child as AudioStreamPlayer).playing, "a player played while disabled")
		elif child is AudioStreamPlayer3D:
			assert_false((child as AudioStreamPlayer3D).playing, "a 3D player played while disabled")


func test_volume_setter_writes_master_bus() -> void:
	var bus := AudioServer.get_bus_index("Master")
	_am.set_master_volume(0.5)
	assert_almost_eq(_am.get_master_volume(), 0.5, 0.001)
	assert_almost_eq(AudioServer.get_bus_volume_db(bus), linear_to_db(0.5), 0.01)
	_am.set_master_volume(0.0)
	assert_almost_eq(AudioServer.get_bus_volume_db(bus), -80.0, 0.01)
	_am.set_master_volume(2.0) # clamps to 1.0
	assert_almost_eq(_am.get_master_volume(), 1.0, 0.001)
	_am.set_master_volume(1.0)


func test_mute_setter_writes_master_bus() -> void:
	var bus := AudioServer.get_bus_index("Master")
	_am.set_muted(true)
	assert_true(_am.is_muted())
	assert_true(AudioServer.is_bus_mute(bus))
	_am.set_muted(false)
	assert_false(_am.is_muted())
	assert_false(AudioServer.is_bus_mute(bus))


func test_ambient_stream_loops() -> void:
	var res: Resource = ResourceLoader.load(TryHardsAudioManager.AMBIENT_PATH)
	assert_true(res is AudioStreamOggVorbis, "ambient must be OGG Vorbis for loop flag")
	assert_true((res as AudioStreamOggVorbis).loop, "ambient stream must loop")


func test_shot_and_footstep_pools_exist() -> void:
	var players_2d := 0
	var players_3d := 0
	var footstep_players := 0
	for child in _am.get_children():
		if child is AudioStreamPlayer3D:
			players_3d += 1
			# Footstep pool caps at 30 m; the Step 4 world-event pool
			# sets max_distance per §6 radius at play time (0 = unset).
			if (child as AudioStreamPlayer3D).max_distance == 30.0:
				footstep_players += 1
		elif child is AudioStreamPlayer:
			players_2d += 1
	assert_eq(footstep_players, 4, "footstep pool must be 4x AudioStreamPlayer3D")
	assert_eq(players_3d, 5 + TryHardsAudioManager.WORLD_POOL_SIZE + TryHardsAudioManager.IMPACT_POOL_SIZE, # +1 damage, +impact pool
		"world-event pool exists beside the footstep pool (§6)")
	assert_true(players_2d >= 8, "expected 4 shot + reload + hit + click + 2 stingers + ambient + local step players")

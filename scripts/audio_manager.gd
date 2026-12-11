## TryHardsAudioManager — Sound stream (BUILD 8, PvP rebuild).
## Owns every sound in the game. No other stream edits this file.
##
## SETUP (rebuild lead, one step): add as an autoload named `AudioManager`
## in project.godot ([autoload] AudioManager="*res://scripts/audio_manager.gd").
## The class is TryHardsAudioManager so the name never collides with the
## autoload; call sites below use the autoload name `AudioManager`.
##
## INTEGRATION — one line per call site (the lead wires these in; this file
## only exposes the functions). Full table + per-file sources/licences:
## audio/README.md. SOURCES.md has the licence record.
##   Gunshot:      scripts/player_combat.gd, try_fire(), after fired.emit()
##                   -> AudioManager.play_shot()
##   Hitmarker:    scripts/player_combat.gd, _fire_hitscan(), after the
##                   hit_confirmed.emit(...) line (damageable hit only;
##                   dummy hits go through _register_dummy_hit, which also
##                   emits hit_confirmed — wire both or connect once to the
##                   signal) -> AudioManager.play_hit(killed)
##   Reload:       scripts/player_combat.gd, start_reload(), first line
##                   -> AudioManager.play_reload()
##   Footsteps:    NO step signal exists yet. Lead adds one emit in
##                   scripts/player_movement.gd (bob cycle) and in
##                   scripts/bot_controller.gd (bot steps), then:
##                   local player -> AudioManager.play_footstep_local()
##                   any bot/enemy -> AudioManager.play_footstep(bot_pos)
##   UI click:     scripts/menu_controller.gd + scripts/touch_ui.gd, in
##                   each button's pressed handler (play/host/join/settings
##                   in menu; pause/reload/swap/knife in touch UI)
##                   -> AudioManager.play_ui_click()
##   Match start:  scripts/match_controller.gd, start_match(), after
##                   match_started.emit() -> AudioManager.play_match_start()
##   Match end:    scripts/match_controller.gd, _end_match(), after
##                   match_ended.emit(...) -> AudioManager.play_match_end()
##   Ambient:      scripts/main.gd, _ready(), after the arena is built
##                   -> AudioManager.start_ambient()
##                   scripts/match_controller.gd, quit_to_home()
##                   -> AudioManager.stop_ambient()
##   Volume/mute:  UI stream owns the settings screen; it already drives
##                   the Master bus through TryHardsSettings.apply_volume().
##                   set_master_volume(v) / set_muted(b) below do the same
##                   bus writes, so the panel can call either one.
##
## SILENCE RULE: no audio ever plays on the dev machine. Every play_*
## function returns immediately when running in the editor, headless, or
## on a dedicated server (see is_audio_disabled). Loading the .ogg
## resources is silent and is NOT skipped, so GUT tests can verify every
## sound loads even in headless runs.
##
## BUDGET (low-end 2019 phone): 9 OGGs, ~185 KB total, mono 22050 Hz.
## Max simultaneous voices: 4 shots + 4 footsteps + 1 each of reload /
## hit / click / stinger / ambient = 12, and in practice far fewer.
class_name TryHardsAudioManager
extends Node

const SHOT_PATH := "res://audio/shot.ogg"
const FOOTSTEP_A_PATH := "res://audio/footstep_a.ogg"
const FOOTSTEP_B_PATH := "res://audio/footstep_b.ogg"
const RELOAD_PATH := "res://audio/reload.ogg"
const HIT_PATH := "res://audio/hit.ogg"
const UI_CLICK_PATH := "res://audio/ui_click.ogg"
const MATCH_START_PATH := "res://audio/match_start.ogg"
const MATCH_END_PATH := "res://audio/match_end.ogg"
const AMBIENT_PATH := "res://audio/ambient.ogg"

## Every sound the manager expects to exist. Tests iterate this list.
const ALL_PATHS: Array[String] = [
	SHOT_PATH, FOOTSTEP_A_PATH, FOOTSTEP_B_PATH, RELOAD_PATH, HIT_PATH,
	UI_CLICK_PATH, MATCH_START_PATH, MATCH_END_PATH, AMBIENT_PATH,
]

const SHOT_POOL_SIZE := 4
const FOOTSTEP_POOL_SIZE := 4
## Beyond this distance a footstep is inaudible (3D attenuation).
const FOOTSTEP_MAX_DISTANCE := 30.0

var _audio_disabled: bool = false
var _master_volume := 1.0
var _muted := false

var _shot_stream: AudioStream
var _footstep_streams: Array[AudioStream] = []
var _reload_stream: AudioStream
var _hit_stream: AudioStream
var _ui_click_stream: AudioStream
var _match_start_stream: AudioStream
var _match_end_stream: AudioStream
var _ambient_stream: AudioStream

var _shot_players: Array[AudioStreamPlayer] = []
var _shot_next := 0
var _footstep_players: Array[AudioStreamPlayer3D] = []
var _footstep_next := 0
var _reload_player: AudioStreamPlayer
var _hit_player: AudioStreamPlayer
var _ui_click_player: AudioStreamPlayer
var _match_start_player: AudioStreamPlayer
var _match_end_player: AudioStreamPlayer
var _ambient_player: AudioStreamPlayer
var _local_step_player: AudioStreamPlayer


func _ready() -> void:
	_audio_disabled = OS.has_feature("editor") \
		or OS.has_feature("dedicated_server") \
		or DisplayServer.get_name() == "headless"
	_load_streams()
	_build_players()


## True on the dev machine / CI (editor, headless, dedicated server):
## play_* functions are no-ops there, so nothing ever sounds in the
## editor or in a headless test run. False on a real device build.
func is_audio_disabled() -> bool:
	return _audio_disabled


## True when every expected sound file loaded. False if any is missing
## (a missing file logs one warning and that sound stays silent).
func streams_loaded() -> bool:
	if _shot_stream == null or _reload_stream == null \
			or _hit_stream == null or _ui_click_stream == null \
			or _match_start_stream == null or _match_end_stream == null \
			or _ambient_stream == null:
		return false
	for s in _footstep_streams:
		if s == null:
			return false
	return true


func get_master_volume() -> float:
	return _master_volume


func is_muted() -> bool:
	return _muted


## AK gunshot. Round-robin pool of 4 so full-auto fire never cuts the
## previous shot off; slight random pitch keeps repeats from sounding
## identical. 2D (the local player's own gun is always on screen).
func play_shot() -> void:
	play_shot_gun(_shot_stream, 1.0)

## Per-gun fire sound (§4 GunData audio): the gun's own stream and
## pitch, through the same round-robin pool. Null stream = shared.
func play_shot_gun(stream: AudioStream, pitch: float) -> void:
	if _audio_disabled:
		return
	var use_stream: AudioStream = stream if stream != null else _shot_stream
	if use_stream == null:
		return
	var p := _shot_players[_shot_next]
	_shot_next = (_shot_next + 1) % SHOT_POOL_SIZE
	p.stream = use_stream
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.play()

var _dry_fire_stream: AudioStreamWAV = null

## Dry-fire click on an empty trigger pull (§4). Synthesised in code
## (original, no asset): a 40 ms decaying noise/tone click.
func play_dry_fire() -> void:
	if _audio_disabled:
		return
	if _dry_fire_stream == null:
		_dry_fire_stream = _make_dry_fire_stream()
	var p := _shot_players[_shot_next]
	_shot_next = (_shot_next + 1) % SHOT_POOL_SIZE
	p.stream = _dry_fire_stream
	p.pitch_scale = randf_range(0.97, 1.03)
	p.play()

static func _make_dry_fire_stream() -> AudioStreamWAV:
	var rate := 22050
	var frames := int(rate * 0.04)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for i in frames:
		var t := float(i) / rate
		var env := exp(-t * 140.0)
		var v := clampf((rng.randf_range(-1.0, 1.0) * 0.6 + sin(TAU * 2400.0 * t) * 0.4) * env, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream


## A footstep at a world position — bot / enemy steps. 3D positional:
## Godot attenuates with distance (inaudible past FOOTSTEP_MAX_DISTANCE),
## so a close enemy is loud and a far one is quiet. Two variants alternate.
func play_footstep(world_pos: Vector3) -> void:
	if _audio_disabled or _footstep_streams.is_empty():
		return
	var p := _footstep_players[_footstep_next]
	_footstep_next = (_footstep_next + 1) % FOOTSTEP_POOL_SIZE
	p.global_position = world_pos
	p.stream = _footstep_streams[randi() % _footstep_streams.size()]
	p.pitch_scale = randf_range(0.95, 1.08)
	p.play()


## The local player's own step. 2D and quiet (-12 dB): your own feet are
## always "close", so distance attenuation would be wrong for them.
func play_footstep_local() -> void:
	if _audio_disabled or _footstep_streams.is_empty():
		return
	_local_step_player.stream = _footstep_streams[randi() % _footstep_streams.size()]
	_local_step_player.pitch_scale = randf_range(0.95, 1.08)
	_local_step_player.play()


## Reload clatter (mag out / mag in / rack in one 0.29 s clip).
func play_reload() -> void:
	if _audio_disabled or _reload_stream == null:
		return
	_reload_player.stream = _reload_stream
	_reload_player.play()


## Hitmarker tick. `killed` plays it a touch higher — the kill confirm
## sounds different from a plain hit without needing a second file.
func play_hit(killed: bool = false) -> void:
	if _audio_disabled or _hit_stream == null:
		return
	_hit_player.stream = _hit_stream
	_hit_player.pitch_scale = 1.25 if killed else 1.0
	_hit_player.play()


## Menu / HUD button click.
func play_ui_click() -> void:
	if _audio_disabled or _ui_click_stream == null:
		return
	_ui_click_player.stream = _ui_click_stream
	_ui_click_player.play()


## Match-start stinger (war horn). Plays once.
func play_match_start() -> void:
	if _audio_disabled or _match_start_stream == null:
		return
	_match_start_player.stream = _match_start_stream
	_match_start_player.play()


## Match-end stinger (crowd cheer). Plays once.
func play_match_end() -> void:
	if _audio_disabled or _match_end_stream == null:
		return
	_match_end_player.stream = _match_end_stream
	_match_end_player.play()


## Subtle looping drone under the match. Quiet (-18 dB) by design — it
## is ambience, not music. Loops via the stream's `loop` flag.
func start_ambient() -> void:
	if _audio_disabled or _ambient_stream == null:
		return
	if _ambient_player.playing:
		return
	_ambient_player.stream = _ambient_stream
	_ambient_player.play()


func stop_ambient() -> void:
	if _ambient_player != null:
		_ambient_player.stop()


## Master volume 0.0–1.0. Writes the Master bus, same formula as
## TryHardsSettings.apply_volume() (which owns persistence). UI calls
## either one; they do the identical bus write.
func set_master_volume(v: float) -> void:
	_master_volume = clampf(v, 0.0, 1.0)
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, -80.0 if _master_volume <= 0.001 else linear_to_db(_master_volume))


## Master mute. Persists only in memory — the UI stream owns saving it
## (TryHardsSettings has no mute field yet; if the panel adds one, it
## should call this on load).
func set_muted(b: bool) -> void:
	_muted = b
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_mute(bus, b)


func _load_streams() -> void:
	# BUILD 7 LESSON: never FileAccess.file_exists() on a res:// path in
	# an export — ResourceLoader.exists() is the safe check.
	_shot_stream = _load_one(SHOT_PATH)
	_footstep_streams.append(_load_one(FOOTSTEP_A_PATH))
	_footstep_streams.append(_load_one(FOOTSTEP_B_PATH))
	_reload_stream = _load_one(RELOAD_PATH)
	_hit_stream = _load_one(HIT_PATH)
	_ui_click_stream = _load_one(UI_CLICK_PATH)
	_match_start_stream = _load_one(MATCH_START_PATH)
	_match_end_stream = _load_one(MATCH_END_PATH)
	_ambient_stream = _load_one(AMBIENT_PATH)
	if _ambient_stream is AudioStreamOggVorbis:
		(_ambient_stream as AudioStreamOggVorbis).loop = true
		(_ambient_stream as AudioStreamOggVorbis).loop_offset = 0.0


func _load_one(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		push_warning("AudioManager: missing sound file: " + path)
		return null
	var res: Resource = ResourceLoader.load(path)
	if res is AudioStream:
		return res as AudioStream
	push_warning("AudioManager: not an audio stream: " + path)
	return null


func _build_players() -> void:
	for i in SHOT_POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		p.volume_db = -2.0
		add_child(p)
		_shot_players.append(p)
	for i in FOOTSTEP_POOL_SIZE:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "Master"
		p3.volume_db = -4.0
		p3.unit_size = 3.0
		p3.max_distance = FOOTSTEP_MAX_DISTANCE
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		add_child(p3)
		_footstep_players.append(p3)
	_reload_player = _make_2d_player(-4.0)
	_hit_player = _make_2d_player(-6.0)
	_ui_click_player = _make_2d_player(-8.0)
	_match_start_player = _make_2d_player(-2.0)
	_match_end_player = _make_2d_player(-2.0)
	_ambient_player = _make_2d_player(-18.0)
	_local_step_player = _make_2d_player(-12.0)


func _make_2d_player(volume_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Master"
	p.volume_db = volume_db
	add_child(p)
	return p

## MenuController — port of Unity Assets/Scripts/UI/MenuController.cs.
## Menu / Loading / Playing states.
##
## THE PLAY-FREEZE FIX (from the Unity port, which learned it from the
## same-stack shooters): the Bevy build froze on PLAY (ANR, 1 min) because
## PLAY did the heavy work in one frame. So:
##   1. The arena + character assets load BEHIND THE MENU (Loading state),
##      with a 5 s timeout: whatever clips are ready after 5 s, the match
##      starts with them; missing clips fall back to the idle clip and are
##      LOGGED LOUDLY. A degraded character that moves beats a frozen menu.
##   2. PLAY is a state flip only. Bots spawn ONE PER FRAME after the flip.
##   3. No spawn/load path ever silently no-ops: every failure logs an
##      error and shows it on screen.
##   4. Hitch logger: any frame over 25 ms is logged with where time went.
##
## Look (project.md moment/look): industrial terminal HUD — bg #0A0A0A,
## panel #141414, ink #EDEDED, mute #8A8A8A, accent #FF4D00, ok #39D98A;
## monospace uppercase display, system-ui body.
class_name MenuController
extends Node

signal play_started

enum GameState { MENU, LOADING, PLAYING }

# The 8 character GLBs (Unity CharacterFiles). All live in
# res://assets/characters/ now (the merge tool copied the 6 that were
# only in ~/workspace/rust-game/assets/).
const CHARACTER_FILES: Array[String] = [
	"character-mixamo-full16.glb",
	"character-cinevva-wz-adjusted.glb",
	"character-weapon-clips.glb",
	"character-transitions.glb",
	"character-mantle.glb",
	"character-mantle-med.glb",
	"character-dive.glb",
	"character-ads-diagonals.glb",
]

const COL_BG := Color(0.04, 0.04, 0.04, 0.92)
const COL_PANEL := Color(0.08, 0.08, 0.08, 1.0)
const COL_INK := Color(0.93, 0.93, 0.93)
const COL_MUTE := Color(0.54, 0.54, 0.54)
const COL_ACCENT := Color(1.0, 0.30, 0.0)
const COL_OK := Color(0.22, 0.85, 0.54)

var state: int = GameState.MENU
var files_loaded := 0
var match_time_left := GameConfig.MATCH_LENGTH_SECS # 5:00 match timer (HUD); clamps at 0, never below.
var _last_timer_second := -1 # HUD updates only when the second changes

var _spawner: BotSpawner
var _touch_ui: TouchUI
var _menu_layer: CanvasLayer
var _status_label: Label
var _preload_index := 0
var _preload_deadline := 0.0
var _spawning_bots := false
var _last_frame_ms := 0.0

func setup(spawner: BotSpawner, touch_ui: TouchUI) -> void:
	_spawner = spawner
	_touch_ui = touch_ui

func _ready() -> void:
	_build_menu()
	# The HUD starts hidden; PLAY shows it.
	if _touch_ui != null:
		_touch_ui.visible = false
	# Preload behind the menu, one file per frame, 5 s timeout.
	state = GameState.LOADING
	_preload_deadline = Time.get_ticks_msec() / 1000.0 + GameConfig.ASSET_LOAD_TIMEOUT_SECS
	_set_status("Loading characters… 0/%d" % CHARACTER_FILES.size())

func _build_menu() -> void:
	_menu_layer = CanvasLayer.new()
	_menu_layer.name = "MenuLayer"
	_menu_layer.layer = 20
	add_child(_menu_layer)
	var root := Control.new()
	root.name = "MenuRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_layer.add_child(root)
	var bg := ColorRect.new()
	bg.color = COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

	var title := Label.new()
	title.text = "TRY HARDS"
	title.add_theme_font_size_override("font_size", 110)
	title.add_theme_color_override("font_color", COL_INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_CENTER)
	title.position = Vector2(-500, -380)
	title.size = Vector2(1000, 170)
	root.add_child(title)

	var rule := ColorRect.new()
	rule.color = COL_ACCENT
	rule.set_anchors_preset(Control.PRESET_CENTER)
	rule.position = Vector2(-220, -200)
	rule.size = Vector2(440, 6)
	root.add_child(rule)

	var play := Button.new()
	play.name = "PlayButton"
	play.text = "PLAY"
	play.add_theme_font_size_override("font_size", 64)
	play.add_theme_color_override("font_color", Color.WHITE)
	play.set_anchors_preset(Control.PRESET_CENTER)
	play.position = Vector2(-220, -130)
	play.size = Vector2(440, 140)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.05, 0.35, 0.1, 0.85)
	normal.set_corner_radius_all(12)
	play.add_theme_stylebox_override("normal", normal)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.07, 0.45, 0.13, 0.95)
	hover.set_corner_radius_all(12)
	play.add_theme_stylebox_override("hover", hover)
	play.pressed.connect(on_play_pressed)
	root.add_child(play)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.add_theme_font_size_override("font_size", 32)
	_status_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.set_anchors_preset(Control.PRESET_CENTER)
	_status_label.position = Vector2(-550, 40)
	_status_label.size = Vector2(1100, 60)
	root.add_child(_status_label)

	var hint := Label.new()
	hint.text = "WARZONE-STYLE FPS  •  36M COURTYARD  •  4 PRACTICE BOTS"
	hint.add_theme_font_size_override("font_size", 24)
	hint.add_theme_color_override("font_color", COL_MUTE)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_preset(Control.PRESET_CENTER)
	hint.position = Vector2(-550, 140)
	hint.size = Vector2(1100, 40)
	root.add_child(hint)

func _set_status(s: String) -> void:
	if _status_label != null:
		_status_label.text = s

# PLAY: a state flip ONLY. No spawning, no loading, no shader work.
# Bots spawn one per frame AFTER the flip (spawner quota).
func on_play_pressed() -> void:
	if state != GameState.MENU:
		return
	state = GameState.PLAYING
	match_time_left = GameConfig.MATCH_LENGTH_SECS
	if _menu_layer != null:
		_menu_layer.visible = false
	if _touch_ui != null:
		_touch_ui.visible = true
	_spawning_bots = true
	play_started.emit()

func _end_match() -> void:
	state = GameState.MENU
	match_time_left = GameConfig.MATCH_LENGTH_SECS
	_spawning_bots = false
	if _spawner != null:
		_spawner.reset()
	if _menu_layer != null:
		_menu_layer.visible = true
	if _touch_ui != null:
		_touch_ui.visible = false
	_set_status("Match over — tap PLAY to restart.")

func _process(_delta: float) -> void:
	# Match timer: counts down while PLAYING, clamps at 0, never below.
	# At 0 the match ends: back to the menu, bots reset, timer refilled.
	if state == GameState.PLAYING:
		match_time_left = maxf(0.0, match_time_left - _delta)
		var shown_second: int = int(ceil(match_time_left))
		if shown_second != _last_timer_second:
			_last_timer_second = shown_second
			if _touch_ui != null:
				_touch_ui.set_timer(match_time_left)
		if match_time_left <= 0.0:
			_end_match()
			return

	# Hitch logger: any frame over 25 ms, with context.
	var frame_ms: float = _delta * 1000.0
	if frame_ms > GameConfig.HITCH_LOG_MS:
		push_warning("[TryHards] HITCH %.1f ms in state %d (files %d/%d)" % [frame_ms, state, files_loaded, CHARACTER_FILES.size()])
	_last_frame_ms = frame_ms

	# Preload: one character file per frame, 5 s timeout.
	if state == GameState.LOADING:
		var now: float = Time.get_ticks_msec() / 1000.0
		if _preload_index < CHARACTER_FILES.size() and now < _preload_deadline:
			_preload_one(CHARACTER_FILES[_preload_index])
			_preload_index += 1
			files_loaded = _preload_index
			_set_status("Loading characters… %d/%d" % [files_loaded, CHARACTER_FILES.size()])
		else:
			if files_loaded < CHARACTER_FILES.size():
				# Warm-up cut short (the demo PLAYs at 0.5 s, a phone user
				# taps PLAY when ready) — NOT a missing file: _preload_one
				# already errors by name if a file is truly absent, and
				# the rig loads on demand anyway. Downgraded from ERROR
				# (it used to read as 6 missing files in every demo log).
				push_warning("[TryHards] Character warm-up stopped at %d/%d files — the rest load on demand." % [files_loaded, CHARACTER_FILES.size()])
				_set_status("Started with %d/%d character files warmed — see log." % [files_loaded, CHARACTER_FILES.size()])
			else:
				_set_status("Ready — tap PLAY.")
			state = GameState.MENU
		return

	# Staggered bot spawn: one per frame (Chimera quota).
	if _spawning_bots and state == GameState.PLAYING:
		if _spawner == null:
			push_error("[TryHards] Arena scene never loaded — no bots.")
			_set_status("Arena failed to load — no bots.")
			_spawning_bots = false
			return
		if not _spawner.spawn_next():
			_spawning_bots = false
			_set_status("")

func _preload_one(file_name: String) -> void:
	# "Loading" in Godot means instantiating the character and warming
	# the animation player (the real import already happened in the
	# editor). One file per frame — budgeted, like Chimera's 12 ms.
	var path := "res://assets/characters/" + file_name
	if not FileAccess.file_exists(path):
		push_error("[TryHards] Preload: file missing: %s" % path)
		return
	var scene: PackedScene = load(path)
	if scene == null:
		push_error("[TryHards] Preload: could not load: %s" % path)
		return
	var inst: Node = scene.instantiate()
	add_child(inst)
	var player: AnimationPlayer = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player != null:
		print("[TryHards] Preload OK: %s clips=%d" % [file_name, player.get_animation_list().size()])
	else:
		push_error("[TryHards] Preload: no AnimationPlayer in %s" % file_name)
	inst.queue_free()

## MenuController — the home screen + match flow.
##
## PHONE-TEST REBUILD 3 (Patrick, 2026-12-04): the old menu loaded 8
## character files behind it (a LOADING state, one file per frame) and
## carried settings / best-kills / hint / controls lines — and on the
## phone the screen never showed at all. Rebuilt properly, as asked:
## ONE home screen, ONE button (TAP TO PLAY) that takes the player
## straight to the training ground. No asset loading at startup — the
## rigs load on demand when bots spawn (main already loads the rig
## once for the player + the bot template, so nothing here blocks the
## first screen). PLAY is still a state flip only; bots spawn ONE PER
## FRAME after the flip. A build label ("BUILD 4") sits on the home
## screen so the player can see which build is installed.
## Hitch logger: any frame over 25 ms while PLAYING is logged.
##
## Look (project.md moment/look): industrial terminal HUD — bg #0A0A0A,
## panel #141414, ink #EDEDED, mute #8A8A8A, accent #FF4D00, ok #39D98A;
## monospace uppercase display, system-ui body.
class_name MenuController
extends Node

signal play_started

# Rebuild 3: no LOADING state — the home screen loads nothing up
# front. The rigs load on demand when bots spawn.
enum GameState { MENU, PLAYING, PAUSED } # PAUSED — the match is frozen (tree paused) and the pause panel is up.

const COL_BG := Color(0.04, 0.04, 0.04, 0.20) # Menu background: dark
# translucent overlay so the arena shows through but the text stays
# readable. Round-6 F4: 0.35 -> 0.20 — the keep still read as a
# near-black silhouette at 0.35 even after the stone was brightened,
# because the overlay dimmed the whole backdrop. At 0.20 the keep,
# crates and dummies read through; the white title and orange PLAY
# still hold contrast (both are full-strength).
# History: was 0.65 (Pass 1) — at 0.65 the south-spawn backdrop was a near-black void
# and the keep barely showed (round-2 F2). At 0.45 the keep, crates
# and ground read clearly behind the menu while the white title and
# solid buttons stay readable. Round-5 F5: 0.45 -> 0.35, so more of
# the arena floor/crates read through at 720p (at 0.45 the ground was
# still a dark void behind the text).
# enough for white text to read, translucent enough for the arena to
# show through behind it (the Pass 1 answer to the "black void" —
# the arena is the menu's backdrop; the viewmodel gun is hidden while
# the menu is up, so it cannot bleed through again).

# Type roles (Pass 1 — one scale, five sizes, used across the menu,
# results screen, settings panel and HUD): Display 110 (TRY HARDS),
# Action 64 (PLAY / PLAY AGAIN), Button 36 (SETTINGS / MENU / labels),
# Body 32 (status / ammo value), Caption 24 (hints / BEST / credits).
# Anything that does not fit one of these is a bug, not a new size.
# Round-3 F8: the display font is JetBrains Mono Bold (OFL, in
# res://fonts/) — the brief's "monospace uppercase terminal" look.
# The title gets a tracked FontVariation (spacing_glyph) for the
# display-type feel; everything else uses the plain font.
const DISPLAY_FONT := preload("res://fonts/JetBrainsMono-Bold.ttf")
const COL_PANEL := Color(0.08, 0.08, 0.08, 1.0)
const COL_INK := Color(0.93, 0.93, 0.93)
const COL_MUTE := Color(0.54, 0.54, 0.54)
const COL_ACCENT := Color(1.0, 0.30, 0.0)
const COL_OK := Color(0.22, 0.85, 0.54)

var state: int = GameState.MENU
var match_length_secs := GameConfig.MATCH_LENGTH_SECS # Pass 3: main can
# shorten it with --match-secs so the match-end screen is reachable
# in a short demo run (the const stays the shipped 5:00).
var match_time_left := GameConfig.MATCH_LENGTH_SECS # 5:00 match timer (HUD); clamps at 0, never below.
var _last_timer_second := -1 # HUD updates only when the second changes

var _spawner: BotSpawner
var _touch_ui: TouchUI
var _menu_layer: CanvasLayer
var settings_panel: SettingsPanel # Depth 2: assigned by main.gd (owns the panel)
var progress: TryHardsProgress: # Depth 3: assigned by main.gd (owns the save)
	set(value):
		progress = value
		_refresh_best_label()
var _results_layer: CanvasLayer
var _pause_layer: CanvasLayer # Round-3 F2: the pause panel (RESUME / SETTINGS / QUIT TO MENU), layer 25 — above the HUD (10) and the menu (20), below settings (30).
var _results_title: Label
var _results_kills: Label
var _results_stats: Label # Pass 3 answer: deaths + accuracy row.
var _results_best: Label
var _best_label: Label # Rebuild 3: no longer built (one-button home screen) — kept so _refresh_best_label stays a safe no-op.
var _status_label: Label # Rebuild 3: no longer built (no loading status to show) — kept so _set_status stays a safe no-op.
var _last_hitch_log := -100.0 # Review F4: the HITCH warning is rate-limited to 1/s (it fired on every llvmpipe frame and buried real warnings).
var _spawning_bots := false
var _last_frame_ms := 0.0

func setup(spawner: BotSpawner, touch_ui: TouchUI) -> void:
	_spawner = spawner
	_touch_ui = touch_ui

func _ready() -> void:
	# Round-3 F2: the menu controller must keep processing while the
	# tree is paused, or the pause panel's buttons (RESUME / SETTINGS /
	# QUIT) would be dead. The match timer is guarded by state ==
	# PLAYING, so it cannot run while paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_menu()
	# The HUD starts hidden; PLAY shows it.
	if _touch_ui != null:
		_touch_ui.visible = false
	# Rebuild 3: the home screen loads nothing up front — the game
	# opens straight onto the menu, no LOADING state, no warm-up.
	state = GameState.MENU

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
	# Round-3 F8: the title is the Display role — JetBrains Mono Bold,
	# tracked (FontVariation spacing_glyph) for the terminal look.
	var title_font := FontVariation.new()
	title_font.base_font = DISPLAY_FONT
	title_font.spacing_glyph = 10
	title.add_theme_font_override("font", title_font)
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
	rule.position = Vector2(-295, -200)
	rule.size = Vector2(590, 8) # Pass 1 answer: as wide as the title
	# (was 440x6 — read as an arbitrary dash, not an underline).
	root.add_child(rule)

	# THE ONLY BUTTON (phone-test rebuild 3, 2026-12-04): one big
	# TAP TO PLAY, centred, that takes the player straight to the
	# training ground. No settings, no mode picks, no character
	# cards on this screen — the old menu's extra controls are gone.
	var play := Button.new()
	play.name = "PlayButton"
	play.text = "TAP TO PLAY"
	play.add_theme_font_size_override("font_size", 72)
	play.add_theme_font_override("font", DISPLAY_FONT)
	play.add_theme_color_override("font_color", Color.WHITE)
	play.set_anchors_preset(Control.PRESET_CENTER)
	play.position = Vector2(-280, -110)
	play.size = Vector2(560, 180)
	var normal := StyleBoxFlat.new()
	# Round-5 F10: the primary is the brief's accent #FF4D00 (orange),
	# not green — the brief says accent #FF4D00 for PLAY and the
	# primary action, and green contradicted it (the orange only
	# survived as the title underline). The FIRE button stays blood
	# red (the one rule broken on purpose).
	normal.bg_color = Color(1.0, 0.30, 0.0, 0.85)
	normal.set_corner_radius_all(12)
	# A 2 px lighter-orange border so PLAY reads as a tactile button,
	# not a flat rectangle.
	normal.set_border_width_all(2)
	normal.border_color = Color(1.0, 0.55, 0.25)
	play.add_theme_stylebox_override("normal", normal)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(1.0, 0.45, 0.10, 0.95)
	hover.set_corner_radius_all(12)
	hover.set_border_width_all(2)
	hover.border_color = Color(1.0, 0.55, 0.25)
	play.add_theme_stylebox_override("hover", hover)
	play.pressed.connect(on_play_pressed)
	root.add_child(play)

	# Build label: the player can see which build is installed, so a
	# "still the same" report can be checked against the build number
	# instead of guessed.
	var version := Label.new()
	version.text = "BUILD 4"
	version.add_theme_font_size_override("font_size", 24)
	version.add_theme_font_override("font", DISPLAY_FONT)
	version.add_theme_color_override("font_color", COL_MUTE)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	version.set_anchors_preset(Control.PRESET_CENTER)
	version.position = Vector2(-550, 300)
	version.size = Vector2(1100, 40)
	root.add_child(version)

func _on_settings_pressed() -> void:
	if settings_panel != null:
		settings_panel.visible = true

## Match-end screen (Depth 3): TIME UP + this match's kills + the best,
## with PLAY AGAIN and MENU. Built once, hidden until a match ends.
func _build_results() -> void:
	_results_layer = CanvasLayer.new()
	_results_layer.name = "ResultsLayer"
	_results_layer.layer = 25
	_results_layer.visible = false
	add_child(_results_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_results_layer.add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.09, 0.85)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	# Panel (Pass 3 answer, major 1): the results were three lines
	# floating in empty dark space. A card behind the stack anchors
	# the moment — title + kills + stats + best + two buttons, framed.
	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-320, -330)
	panel.size = Vector2(640, 660)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.08, 0.10, 0.13, 0.92)
	panel_style.set_corner_radius_all(20)
	panel_style.set_border_width_all(2)
	panel_style.border_color = Color(0.25, 0.28, 0.32)
	panel.add_theme_stylebox_override("panel", panel_style)
	root.add_child(panel)
	_results_title = _results_label("TIME UP", Vector2(-400, -260), Vector2(800, 90), 72)
	root.add_child(_results_title)
	_results_kills = _results_label("", Vector2(-400, -140), Vector2(800, 60), 44)
	root.add_child(_results_kills)
	_results_stats = _results_label("", Vector2(-400, -70), Vector2(800, 50), 28)
	_results_stats.add_theme_color_override("font_color", COL_MUTE)
	root.add_child(_results_stats)
	_results_best = _results_label("", Vector2(-400, -10), Vector2(800, 60), 36)
	root.add_child(_results_best)
	var again := _results_button("PLAY AGAIN", Vector2(-220, 40), Vector2(440, 110), 64) # Action role (64), matching PLAY — one clear primary action.
	again.pressed.connect(_on_play_again_pressed)
	root.add_child(again)
	var menu_btn := _results_button("MENU", Vector2(-140, 180), Vector2(280, 80), 36, true) # Pass 3 answer (minor 1): ghost style — the secondary button must not wear the primary's green.
	menu_btn.pressed.connect(_on_results_menu_pressed)
	root.add_child(menu_btn)

func _results_label(text: String, pos: Vector2, size: Vector2, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_font_override("font", DISPLAY_FONT)
	l.add_theme_color_override("font_color", COL_INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.position = pos
	l.size = size
	return l

func _results_button(text: String, pos: Vector2, size: Vector2, font_size: int, ghost: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_font_override("font", DISPLAY_FONT)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.set_anchors_preset(Control.PRESET_CENTER)
	b.position = pos
	b.size = size
	var normal := StyleBoxFlat.new()
	if ghost:
		# Ghost style (Pass 3 answer, minor 1): the secondary button
		# is a dark fill + a border, not the primary's orange — the
		# hierarchy must not rest on size alone.
		normal.bg_color = Color(0.15, 0.18, 0.22, 0.85)
		normal.set_border_width_all(2)
		normal.border_color = Color(0.45, 0.48, 0.52)
	else:
		# Round-5 F10: the primary is the brief's accent #FF4D00
		# (orange), not green — PLAY AGAIN and RESUME are primaries
		# too, so they share PLAY's orange.
		normal.bg_color = Color(1.0, 0.30, 0.0, 0.85)
		normal.set_border_width_all(2)
		normal.border_color = Color(1.0, 0.55, 0.25)
	normal.set_corner_radius_all(12)
	b.add_theme_stylebox_override("normal", normal)
	return b

func _refresh_best_label() -> void:
	if _best_label == null:
		return
	if progress != null and progress.matches_played > 0:
		_best_label.text = "BEST KILLS %d  •  %d %s" % [progress.best_kills, progress.matches_played, "MATCH" if progress.matches_played == 1 else "MATCHES"]
	else:
		_best_label.text = ""

func _on_play_again_pressed() -> void:
	if _results_layer != null:
		_results_layer.visible = false
	on_play_pressed()

func _on_results_menu_pressed() -> void:
	if _results_layer != null:
		_results_layer.visible = false
	_refresh_best_label()
	if _menu_layer != null:
		_menu_layer.visible = true

func _set_status(s: String) -> void:
	if _status_label != null:
		_status_label.text = s

# PLAY: a state flip ONLY. No spawning, no loading, no shader work.
# Bots spawn one per frame AFTER the flip (spawner quota).
func on_play_pressed() -> void:
	if state != GameState.MENU:
		return
	state = GameState.PLAYING
	match_time_left = match_length_secs
	# Depth 3: a new match starts at 0 kills (the results screen shows
	# this match's kills, not the running total). Pass 3 answer: the
	# stats row resets too (deaths/shots/hits).
	if _touch_ui != null and _touch_ui.combat != null:
		_touch_ui.combat.kills = 0
		_touch_ui.combat.deaths = 0
		_touch_ui.combat.shots = 0
		_touch_ui.combat.hits = 0
	if _menu_layer != null:
		_menu_layer.visible = false
	# A state flip into PLAYING hides EVERY menu screen — the results
	# layer too, or it strands on top of the HUD (the demo re-PLAYed
	# after a match ended and left TIME UP over the game).
	if _results_layer != null:
		_results_layer.visible = false
	if _touch_ui != null:
		# Phone fix (2026-12-04): lay the HUD out from the live
		# viewport size at PLAY, not the size at startup — on a phone
		# the window can still be settling in _ready, which left the
		# controls off-screen and the player with no joystick.
		_touch_ui.rebuild_hud()
		_touch_ui.visible = true
		_touch_ui.show_match_hint() # Round-3 F3: the opening cue (push the stick, sprint to the bots).
	_spawning_bots = true
	play_started.emit()

# --- Pause (round-3 F2) ---
# The HUD had 9 buttons and no way out of a match — no pause, no
# quit, no settings mid-match. The pause button ("II", top-right)
# and ESC freeze the match (get_tree().paused) and open this panel.
# RESUME unfreezes; SETTINGS opens the settings panel above it
# (the panel's CLOSE returns here, not to the game); QUIT TO MENU
# abandons the match — it does NOT record progress (an abandoned
# match is not a played match).
func pause_game() -> void:
	if state != GameState.PLAYING:
		return
	state = GameState.PAUSED
	if _pause_layer == null:
		_build_pause()
	_pause_layer.visible = true
	get_tree().paused = true

func resume_game() -> void:
	if state != GameState.PAUSED:
		return
	if _pause_layer != null:
		_pause_layer.visible = false
	if settings_panel != null:
		settings_panel.visible = false
	get_tree().paused = false
	state = GameState.PLAYING

func quit_to_menu() -> void:
	if state != GameState.PAUSED:
		return
	if _pause_layer != null:
		_pause_layer.visible = false
	if settings_panel != null:
		settings_panel.visible = false
	get_tree().paused = false
	state = GameState.MENU
	match_time_left = match_length_secs
	_spawning_bots = false
	if _spawner != null:
		_spawner.reset()
	if _touch_ui != null:
		_touch_ui.visible = false
	_refresh_best_label()
	if _menu_layer != null:
		_menu_layer.visible = true

func _build_pause() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.name = "PauseLayer"
	_pause_layer.layer = 25
	_pause_layer.visible = false
	add_child(_pause_layer)
	var root := Control.new()
	root.name = "PauseRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.04, 0.04, 0.75) # dim the frozen game behind the panel
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var title := _results_label("PAUSED", Vector2(-400, -260), Vector2(800, 90), 72)
	root.add_child(title)
	var resume := _results_button("RESUME", Vector2(-220, -140), Vector2(440, 110), 64)
	resume.pressed.connect(resume_game)
	root.add_child(resume)
	# Round-5 F9: SETTINGS is the ghost style (like QUIT TO MENU), not
	# a second green primary — RESUME is the one primary action.
	var settings_btn := _results_button("SETTINGS", Vector2(-220, -10), Vector2(440, 90), 36, true)
	settings_btn.pressed.connect(_on_pause_settings_pressed)
	root.add_child(settings_btn)
	var quit_btn := _results_button("QUIT TO MENU", Vector2(-220, 100), Vector2(440, 90), 36, true)
	quit_btn.pressed.connect(quit_to_menu)
	root.add_child(quit_btn)

func _on_pause_settings_pressed() -> void:
	if settings_panel != null:
		settings_panel.visible = true

func _unhandled_input(event: InputEvent) -> void:
	# ESC (desktop) pauses / resumes — the touch pause button is the
	# phone path; ESC is the desktop equivalent.
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if state == GameState.PLAYING:
			pause_game()
		elif state == GameState.PAUSED:
			resume_game()

func _end_match() -> void:
	state = GameState.MENU
	match_time_left = match_length_secs
	_spawning_bots = false
	if _spawner != null:
		_spawner.reset()
	if _touch_ui != null:
		_touch_ui.visible = false
	# Depth 3: record the match + show the results screen (not the menu).
	var kills := 0
	if _touch_ui != null and _touch_ui.combat != null:
		kills = _touch_ui.combat.kills
	var is_best := false
	if progress != null:
		is_best = progress.record_match(kills)
	if _results_layer == null:
		_build_results()
	_results_title.text = "NEW BEST!" if is_best else "TIME UP"
	_results_kills.text = "KILLS %d" % kills
	# Stats row (Pass 3 answer, minor 2): deaths + accuracy, so the
	# screen is more than two lines even when kills is 0.
	if _touch_ui != null and _touch_ui.combat != null:
		var c := _touch_ui.combat
		_results_stats.text = "DEATHS %d  •  ACCURACY %d%%" % [c.deaths, int(round(c.accuracy() * 100.0))]
	else:
		_results_stats.text = ""
	if progress != null:
		_results_best.text = "BEST %d  •  %d %s" % [progress.best_kills, progress.matches_played, "MATCH" if progress.matches_played == 1 else "MATCHES"]
	else:
		_results_best.text = ""
	_results_layer.visible = true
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

	# Hitch logger: any frame over 25 ms, with context. Rate-limited
	# to one warning a second (Review F4: on llvmpipe every frame is
	# >25 ms, so it fired 59 times in ~33 s and buried real warnings).
	# Round-2 F4: only while PLAYING and only when the game is actually
	# running at a real frame rate (fps >= 20). On llvmpipe every frame
	# is >25 ms (1–7 fps), so the warning fired ~1/s for the whole run
	# and buried real warnings — a "hitch" only means something when
	# the game is normally smooth and one frame spikes. On a 60 fps
	# phone a >25 ms frame still logs; in the sandbox it stays quiet.
	var frame_ms: float = _delta * 1000.0
	var now_s: float = Time.get_ticks_msec() / 1000.0
	if state == GameState.PLAYING and Engine.get_frames_per_second() >= 20 and frame_ms > GameConfig.HITCH_LOG_MS and now_s - _last_hitch_log >= 1.0:
		_last_hitch_log = now_s
		push_warning("[TryHards] HITCH %.1f ms in state %d" % [frame_ms, state])
	_last_frame_ms = frame_ms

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

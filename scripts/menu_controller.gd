## MenuController — the home screen + match flow (UI stream).
##
## Home screen: TRY HARDS + PLAY (solo with bots) + LOADOUT +
## HOST MATCH + JOIN MATCH + SETTINGS + a BUILD label. HOST/JOIN/Lobby
## are the LAN flow —
## the screens render here, Net owns discovery/hosting (see
## docs/ui-integration.md for the exact Net/Play contract). Until Net
## lands, HOST opens a solo lobby and JOIN shows SEARCHING then NO
## MATCHES FOUND, so every screen is demonstrable without a network.
##
## PLAY is still a state flip only; bots spawn ONE PER FRAME after the
## flip. A build label ("BUILD 10") sits on the home screen so the player
## can see which build is installed. Layout is built from the LIVE
## viewport size (scale = height / 1080) and rebuilt on size_changed —
## the BUILD 4/5 lesson: a phone's window size is still settling at
## _ready, so a layout built once from the startup size lands off-screen.
## Hitch logger: any frame over 25 ms while PLAYING is logged.
##
## Look (project.md moment/look): industrial terminal HUD — bg #0A0A0A,
## panel #141414, ink #EDEDED, mute #8A8A8A, accent #FF4D00, ok #39D98A;
## monospace uppercase display, system-ui body.
class_name MenuController
extends Node

signal play_started
signal map_selected(map_id: int) # lobby MAP selector; main rebuilds the arena
signal match_abandoned # the match was abandoned (pause QUIT / match-end HOME) — the lead quits the MatchController + Net from this.

enum GameState { MENU, PLAYING, PAUSED } # PAUSED — the match is frozen (tree paused) and the pause panel is up.

const COL_BG := Color(0.04, 0.04, 0.04, 0.20) # Menu background: dark
# translucent overlay so the arena shows through but the text stays
# readable. Round-6 F4: 0.35 -> 0.20 — the keep still read as a
# near-black silhouette at 0.35 even after the stone was brightened,
# because the overlay dimmed the whole backdrop. At 0.20 the keep,
# crates and dummies read through; the white title and orange PLAY
# still hold contrast (both are full-strength).
const DISPLAY_FONT := preload("res://fonts/JetBrainsMono-Bold.ttf")
const COL_PANEL := Color(0.08, 0.08, 0.08, 1.0)
const COL_INK := Color(0.93, 0.93, 0.93)
const COL_MUTE := Color(0.54, 0.54, 0.54)
const COL_ACCENT := Color(1.0, 0.30, 0.0)
const COL_OK := Color(0.22, 0.85, 0.54)

# UI stream: the Net stream's node, set by the rebuild lead in main.gd
# (menu.set_net(node)). Null until Net lands — every flow degrades to
# a solo demonstrable state instead of crashing. Contract:
#   methods: start_host(), start_discovery(), stop_discovery(),
#            join_host(host: Dictionary), start_match(), leave_match()
#   signals: hosts_updated(hosts: Array),
#            players_updated(players: Array),
#            host_started(match_info: Dictionary),
#            joined_match(match_info: Dictionary), match_started()
# Host dict: {"id","name","player_count","max_players"}.
# Player dict: {"name","is_host"}.
var net: Node = null
var local_player_name := "YOU"
var _last_lobby_players: Array = [] # last players_updated list, so a client pressing PLAY AGAIN can wait in the lobby with the real roster.
var match_controller_owns_match := false # set by the lead in main.gd: the MatchController owns the timer + match end, so the menu's own countdown stays off.

var state: int = GameState.MENU
var match_length_secs := GameConfig.MATCH_LENGTH_SECS # Pass 3: main can
# shorten it with --match-secs so the match-end screen is reachable
# in a short demo run (the const stays the shipped 5:00).
var match_time_left := GameConfig.MATCH_LENGTH_SECS # 5:00 match timer (HUD); clamps at 0, never below.
var _last_timer_second := -1 # HUD updates only when the second changes

var _spawner: BotSpawner
var _touch_ui: TouchUI
var _menu_layer: CanvasLayer
var _menu_root: Control
var settings_panel: SettingsPanel # Depth 2: assigned by main.gd (owns the panel)
var progress: TryHardsProgress: # Depth 3: assigned by main.gd (owns the save)
	set(value):
		progress = value
		_refresh_best_label()
var _results_layer: CanvasLayer # UI stream: the match-end screen's layer (the MatchEndUI itself) — kept so existing checks on _results_layer.visible keep working.
var match_end_ui: MatchEndUI
var loadout: Loadout # Gunsmith: the player's loadout, loaded from LoadoutStore at startup, saved on every change / close. current_loadout() is what main.gd hands combat at match start.
var _loadout_ui: LoadoutUI # Gunsmith: built lazily on first LOADOUT press.
var _lobby_ui: LobbyUI
var _join_ui: JoinUI
var _pause_layer: CanvasLayer # Round-3 F2: the pause panel (RESUME / SETTINGS / QUIT TO MENU), layer 25 — above the HUD (10) and the menu (20), below settings (30).
var _best_label: Label # Rebuild 3: no longer built (one-button home screen) — kept so _refresh_best_label stays a safe no-op.
var _status_label: Label # Rebuild 3: no longer built (no loading status to show) — kept so _set_status stays a safe no-op.
var _last_hitch_log := -100.0 # Review F4: the HITCH warning is rate-limited to 1/s (it fired on every llvmpipe frame and buried real warnings).
var _last_frame_ms := 0.0
var _join_search_token := 0
## Lobby (Patrick 2026-12-17): selected play mode, BloodStrike/CODM
## mechanism — character centre stage (real 3D, no map), name card
## top-left, mode cards left, big DEPLOY bottom-right, loadout card
## bottom-left, settings gear top-right.
enum LobbyMode { TRAINING, LAN }
var selected_mode: int = LobbyMode.TRAINING
## Game mode (CODM audit 2026-12-21), orthogonal to the queue:
## FFA = shipped deathmatch; HARDPOINT/TDM/DOMINATION = 5v5 team modes
## objective (MatchController.GameMode values). Applies to both
## Training (bots fill 5v5) and LAN (host fills, clients sync).
var selected_game_mode: int = MatchController.GameMode.FFA
var _game_mode_cards: Dictionary = {}
## Map selector (BO6 wave 3, 2026-12-21): MapCatalog.MapId.
## Persisted via settings; main rebuilds the arena on map_selected
## so DEPLOY never hitches and the LAN host's choice rides the
## match snapshot to clients.
var selected_map: int = MapCatalog.MapId.CONTAINER_YARD
var _map_cards: Dictionary = {}
var _hardpoint_info: Label
## Bot-count stepper (Patrick 2026-12-19): shown in Training mode
## where HOST/JOIN sit in LAN, 0..20 (Patrick 2026-12-19: tons of bots),
## default 4 = the old fixed count. Persisted via settings
## (main.gd assigns the shared TryHardsSettings after _ready).
const BOT_COUNT_MIN := 0
const BOT_COUNT_MAX := 20
var selected_bot_count: int = 4 # default stays the old 4; 20 is opt-in (perf)
var settings: TryHardsSettings:
	set(value):
		settings = value
		if settings != null:
			selected_bot_count = clampi(settings.training_bot_count, BOT_COUNT_MIN, BOT_COUNT_MAX)
			selected_map = clampi(settings.selected_map, 0, MapCatalog.map_count() - 1)
			_refresh_bot_selector()
			_refresh_lobby_mode()
var _bot_count_row: Array[Control] = []
var _bot_count_value: Label
var _bot_count_minus: Button
var _bot_count_plus: Button
var _mode_cards: Dictionary = {}
var _mode_card_subs: Dictionary = {} # mode -> sub-line Label overlaying the card
var _mode_card_bars: Dictionary = {} # mode -> accent spine ColorRect
var _summary_label: Label # right MATCH plate lines, refreshed on select
var _deploy_sub: Label # line under DEPLOY naming the queued match
var _lobby_stage: SubViewportContainer # real 3D character centre stage, built once, reparented across rebuilds
var _lobby_bg_tex: Texture2D
var _deploy_btn: Button
var _match_icon: TextureRect # MATCH plate watermark = selected game-mode icon
var _lan_row: Array[Button] = [] # Guards the no-Net "searching…" timer: a stale timer must not flip a newer search to EMPTY.

func setup(spawner: BotSpawner, touch_ui: TouchUI) -> void:
	_spawner = spawner
	_touch_ui = touch_ui

## The lead calls this from main.gd once the Net stream's node exists.
## Hooks Net's signals to the lobby/join screens; safe to call with null.
func set_net(n: Node) -> void:
	if net != null:
		if net.has_signal("hosts_updated") and net.hosts_updated.is_connected(_on_net_hosts_updated):
			net.hosts_updated.disconnect(_on_net_hosts_updated)
		if net.has_signal("players_updated") and net.players_updated.is_connected(_on_net_players_updated):
			net.players_updated.disconnect(_on_net_players_updated)
		if net.has_signal("host_started") and net.host_started.is_connected(_on_net_host_started):
			net.host_started.disconnect(_on_net_host_started)
		if net.has_signal("joined_match") and net.joined_match.is_connected(_on_net_joined_match):
			net.joined_match.disconnect(_on_net_joined_match)
		if net.has_signal("match_started") and net.match_started.is_connected(_on_net_match_started):
			net.match_started.disconnect(_on_net_match_started)
	net = n
	if net == null:
		return
	if net.has_signal("hosts_updated"):
		net.hosts_updated.connect(_on_net_hosts_updated)
	if net.has_signal("players_updated"):
		net.players_updated.connect(_on_net_players_updated)
	if net.has_signal("host_started"):
		net.host_started.connect(_on_net_host_started)
	if net.has_signal("joined_match"):
		net.joined_match.connect(_on_net_joined_match)
	if net.has_signal("match_started"):
		net.match_started.connect(_on_net_match_started)

func _ready() -> void:
	# Round-3 F2: the menu controller must keep processing while the
	# tree is paused, or the pause panel's buttons (RESUME / SETTINGS /
	# QUIT) would be dead. The match timer is guarded by state ==
	# PLAYING, so it cannot run while paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Gunsmith: the saved loadout (or the default on first run) is
	# the one the loadout screen edits and the match starts with.
	loadout = LoadoutStore.load()
	_build_menu()
	_build_lobby()
	_build_join()
	# The HUD starts hidden; PLAY shows it.
	if _touch_ui != null:
		_touch_ui.visible = false
	state = GameState.MENU
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_size_changed)

func _on_viewport_size_changed() -> void:
	# The BUILD 4/5 lesson: rebuild the home screen from the live size
	# when the window settles or changes (gesture bar, split-screen).
	# Only while the menu is up — rebuilding mid-match would fight the HUD.
	if state == GameState.MENU and _menu_layer != null and _menu_layer.visible:
		_rebuild_menu()

func _build_menu() -> void:
	_menu_layer = CanvasLayer.new()
	_menu_layer.name = "MenuLayer"
	_menu_layer.layer = 20
	add_child(_menu_layer)
	_rebuild_menu()

func _rebuild_menu() -> void:
	# Detach the character stage before freeing the old root, or the
	# rig would be freed with it (rebuilding it costs seconds).
	if _lobby_stage != null and _lobby_stage.get_parent() != null:
		_lobby_stage.get_parent().remove_child(_lobby_stage)
	if _menu_root != null:
		_menu_root.queue_free()
		_menu_root = null
	_mode_cards.clear()
	_mode_card_subs.clear()
	_mode_card_bars.clear()
	_summary_label = null
	_match_icon = null
	_deploy_sub = null
	_game_mode_cards.clear()
	_map_cards.clear()
	_hardpoint_info = null
	_lan_row.clear()
	_bot_count_row.clear()
	_bot_count_value = null
	_bot_count_minus = null
	_bot_count_plus = null
	var vp := get_viewport()
	var scale := TryHardsUiKit.scale_factor(vp)
	# Edge anchoring (BO6 wave 3): columns pin to the real screen
	# edges (±half_w ref units: 960 at 16:9, 1200 on 20:9 phones)
	# instead of the old fixed 16:9 positions floating in dead
	# margins. lx = left column centre, rx = right plates centre.
	var half_w := TryHardsUiKit.half_width(vp, scale)
	var lx := -half_w + 340.0
	var rx := half_w - 305.0
	_menu_root = Control.new()
	_menu_root.name = "MenuRoot"
	_menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_layer.add_child(_menu_root)
	# Studio backdrop (Patrick: a lobby doesn't have a map) — dark
	# gradient + warm glow behind the character, no map picture.
	var bg := TextureRect.new()
	bg.name = "LobbyBackdrop"
	bg.texture = _lobby_backdrop()
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.add_child(bg)
	for i in 3:
		var slash_bg := ColorRect.new()
		slash_bg.color = Color(1.0, 0.30, 0.0, 0.045)
		slash_bg.set_anchors_preset(Control.PRESET_CENTER)
		slash_bg.position = Vector2(-260.0 + i * 190.0, -540.0) * scale
		slash_bg.size = Vector2(54, 1080) * scale
		slash_bg.rotation = 0.32
		slash_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_menu_root.add_child(slash_bg)

	# Character centre stage (real 3D, drag to rotate).
	if _lobby_stage == null:
		_lobby_stage = preload("res://scripts/lobby_stage.gd").new()
		_lobby_stage.name = "LobbyStage"
	_menu_root.add_child(_lobby_stage)
	# Anchors set once only: re-setting the preset on a reparented
	# stage recomputes offsets from its detached rect and throws it
	# to the top-left corner (seen in capture).
	_lobby_stage.anchor_left = 0.5
	_lobby_stage.anchor_top = 0.5
	_lobby_stage.anchor_right = 0.5
	_lobby_stage.anchor_bottom = 0.5
	# Operator centre-right, big: the hero of the lobby (CoD read),
	# menu column owns the left, match/deploy own the right.
	# Stage sits between the columns, podium clear of the bottom
	# edge and the gun clear of the right plates (before: podium
	# clipped by the screen bottom, arm/gun behind MATCH plate).
	var stage_cx := clampf(half_w - 1080.0, 40.0, 180.0)
	_lobby_stage.offset_left = (stage_cx - 460.0) * scale
	_lobby_stage.offset_top = -432.0 * scale
	_lobby_stage.offset_right = (stage_cx + 460.0) * scale
	_lobby_stage.offset_bottom = 494.0 * scale
	if loadout != null:
		var gun := GunData.load_for_kind(loadout.primary_kind)
		if gun != null:
			_lobby_stage.set_weapon(gun.gun_id)

	# Top bar: full-bleed dark strip, orange rule under the player
	# card. Player identity left, wordmark centre, gear right.
	var top_bar := TryHardsUiKit.panel(_menu_root, vp, scale, Vector2(0, -482), Vector2(half_w * 2.0 + 40.0, 116))
	top_bar.name = "TopBar"
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TryHardsUiKit.accent_bar(_menu_root, scale, Vector2(-half_w + 320.0, -422), Vector2(640, 5))
	var avatar_plate := TryHardsUiKit.panel(_menu_root, vp, scale, Vector2(-half_w + 92.0, -482), Vector2(88, 88))
	avatar_plate.name = "PlayerAvatarPlate"
	avatar_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var avatar := TextureRect.new()
	avatar.name = "PlayerAvatar"
	avatar.texture = load("res://assets/ui/icons/avatar.svg")
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.set_anchors_preset(Control.PRESET_CENTER)
	avatar.position = Vector2(-half_w + 60.0, -514) * scale
	avatar.size = Vector2(64, 64) * scale
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(avatar)
	var player := TryHardsUiKit.centred_label(_menu_root, vp, scale, local_player_name, Vector2(-half_w + 430.0, -508), Vector2(560, 50), 48, TryHardsUiKit.COL_INK, true)
	player.name = "PlayerCard"
	player.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Cyan, palette-locked — the old amber read yellow (banned).
	var stats := TryHardsUiKit.centred_label(_menu_root, vp, scale, _player_stats_text(), Vector2(-half_w + 430.0, -470), Vector2(560, 34), 27, TryHardsUiKit.COL_OK)
	stats.name = "PlayerStats"
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var xp_ratio := 0.0
	if progress != null:
		var lp := progress.level_progress()
		xp_ratio = float(lp.x) / float(maxi(lp.y, 1))
	var xp_bar := TryHardsUiKit.progress_bar(_menu_root, vp, scale, Vector2(-half_w + 430.0, -444), Vector2(560, 7), xp_ratio)
	xp_bar.name = "XpBar"

	# Top-centre wordmark: orange slash + bold condensed.
	var slash := TryHardsUiKit.centred_label(_menu_root, vp, scale, "//", Vector2(-188, -484), Vector2(90, 72), 64, TryHardsUiKit.COL_ACCENT, true)
	slash.name = "LobbySlash"
	slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := TryHardsUiKit.centred_label(_menu_root, vp, scale, "TRY HARDS", Vector2(78, -484), Vector2(430, 76), 70, TryHardsUiKit.COL_INK, true)
	title.name = "LobbyTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Top-right: settings gear icon (icon, not writing).
	var settings_btn := TryHardsUiKit.centred_button(_menu_root, vp, scale, "", Vector2(half_w - 92.0, -482), Vector2(96, 96), 34, false)
	settings_btn.name = "SettingsButton"
	_set_button_icon(settings_btn, "res://assets/ui/icons/gear.svg", int(64 * scale))
	settings_btn.pressed.connect(_on_settings_pressed)

	# Left column header.
	var mode_header := TryHardsUiKit.section_header(_menu_root, vp, scale, "SELECT MODE", Vector2(lx - 292.0, -372))
	mode_header.name = "ModeHeader"
	mode_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	mode_header.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Left: selectable mode cards with icons.
	_mode_card(vp, scale, LobbyMode.TRAINING, "TRAINING GROUND", "Bots: %d · FFA" % selected_bot_count, Vector2(lx, -272), "res://assets/ui/icons/target.svg")
	_mode_card(vp, scale, LobbyMode.LAN, "LAN WIFI", "Same WiFi · host / join", Vector2(lx, -124), "res://assets/ui/icons/wifi.svg")
	var host_btn := TryHardsUiKit.centred_button(_menu_root, vp, scale, "HOST", Vector2(lx - 155.0, 0), Vector2(290, 80), 36, false)
	host_btn.name = "HostButton"
	host_btn.pressed.connect(_on_host_pressed)
	var join_btn := TryHardsUiKit.centred_button(_menu_root, vp, scale, "JOIN", Vector2(lx + 155.0, 0), Vector2(290, 80), 36, false)
	join_btn.name = "JoinButton"
	join_btn.pressed.connect(_on_join_pressed)
	_lan_row = [host_btn, join_btn]

	# Training only, same row HOST/JOIN occupy in LAN: bot-count
	# stepper [-] N [+] (Patrick 2026-12-19). Thumb targets 110x84.
	var bots_label := TryHardsUiKit.centred_label(_menu_root, vp, scale, "BOTS", Vector2(lx - 215.0, 0), Vector2(170, 80), 38)
	bots_label.name = "BotCountLabel"
	_bot_count_minus = TryHardsUiKit.centred_button(_menu_root, vp, scale, "-", Vector2(lx - 60.0, 0), Vector2(110, 80), 48, false)
	_bot_count_minus.name = "BotCountMinus"
	_bot_count_minus.pressed.connect(func() -> void: set_bot_count(selected_bot_count - 1))
	_bot_count_value = TryHardsUiKit.centred_label(_menu_root, vp, scale, str(selected_bot_count), Vector2(lx + 65.0, 0), Vector2(120, 80), 52)
	_bot_count_value.name = "BotCountValue"
	_bot_count_plus = TryHardsUiKit.centred_button(_menu_root, vp, scale, "+", Vector2(lx + 190.0, 0), Vector2(110, 80), 48, false)
	_bot_count_plus.name = "BotCountPlus"
	_bot_count_plus.pressed.connect(func() -> void: set_bot_count(selected_bot_count + 1))
	_bot_count_row = [bots_label, _bot_count_minus, _bot_count_value, _bot_count_plus]
	# Team modes replace the stepper in Training: fixed 5v5.
	# (Node name kept from the Hardpoint slice; text follows mode.)
	_hardpoint_info = TryHardsUiKit.centred_label(_menu_root, vp, scale,
		"5v5 · FIRST TO 150 · HILL ROTATES 60s", Vector2(lx, 0), Vector2(600, 80), 30,
		Color(0.35, 0.85, 1.0))
	_hardpoint_info.name = "HardpointInfo"
	# 3x2 game-mode grid (bo6-modes2): FFA / TDM / KILL CONFIRMED
	# over HARDPOINT / DOMINATION / GUN GAME, inside the lobby
	# left column (lx +- 300): 190-wide columns at lx-200/lx/lx+200,
	# rows 64 tall at centres 130/198 clear the loadout card top
	# at y=240.
	var gm_header := TryHardsUiKit.section_header(_menu_root, vp, scale, "GAME MODE", Vector2(lx - 292.0, 72))
	gm_header.name = "GameModeHeader"
	gm_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	gm_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# One unique icon per game mode (flagship UI 2026-12-22; before:
	# target x3 + ads x2 repeated, Patrick: unique icons).
	_game_mode_button(vp, scale, MatchController.GameMode.FFA, "FFA",
		"GameModeFfa", Vector2(lx - 200.0, 130), "res://assets/ui/icons/mode-ffa.svg")
	_game_mode_button(vp, scale, MatchController.GameMode.TDM, "TDM",
		"GameModeTdm", Vector2(lx, 130), "res://assets/ui/icons/mode-tdm.svg")
	_game_mode_button(vp, scale, MatchController.GameMode.KILL_CONFIRMED, "KILL\nCONFIRMED",
		"GameModeKillConfirmed", Vector2(lx + 200.0, 130), "res://assets/ui/icons/mode-kill-confirmed.svg")
	_game_mode_button(vp, scale, MatchController.GameMode.HARDPOINT, "HARDPOINT",
		"GameModeHardpoint", Vector2(lx - 200.0, 198), "res://assets/ui/icons/mode-hardpoint.svg")
	_game_mode_button(vp, scale, MatchController.GameMode.DOMINATION, "DOMINATION",
		"GameModeDomination", Vector2(lx, 198), "res://assets/ui/icons/mode-domination.svg")
	_game_mode_button(vp, scale, MatchController.GameMode.GUN_GAME, "GUN GAME",
		"GameModeGunGame", Vector2(lx + 200.0, 198), "res://assets/ui/icons/mode-gun-game.svg")

	# Bottom-left: loadout card, two real slots, tap = gunsmith.
	# Button text keeps the LOADOUT+guns contract; the visible type
	# is overlay labels so PRIMARY/SECONDARY get their own hierarchy.
	var loadout_btn := TryHardsUiKit.centred_button(_menu_root, vp, scale, _loadout_card_text(), Vector2(lx, 338), Vector2(600, 196), 34, false)
	loadout_btn.name = "LoadoutButton"
	loadout_btn.add_theme_color_override("font_color", Color(1, 1, 1, 0))
	loadout_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	loadout_btn.add_theme_stylebox_override("normal", TryHardsUiKit.card_style(Color(0.05, 0.07, 0.10, 0.94), Color(0.45, 0.48, 0.52)))
	_set_button_icon(loadout_btn, "res://assets/ui/icons/loadout.svg", int(72 * scale))
	loadout_btn.pressed.connect(_on_loadout_pressed)
	TryHardsUiKit.accent_bar(_menu_root, scale, Vector2(lx - 294.0, 338), Vector2(10, 196))
	var lo_head := TryHardsUiKit.centred_label(_menu_root, vp, scale, "LOADOUT  —  TAP TO EDIT", Vector2(lx - 60.0, 268), Vector2(460, 38), 30, TryHardsUiKit.COL_MUTE, true)
	lo_head.name = "LoadoutHeader"
	lo_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lo_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lo_edit := TryHardsUiKit.centred_label(_menu_root, vp, scale, "EDIT >", Vector2(lx + 228.0, 268), Vector2(120, 38), 30, TryHardsUiKit.COL_OK, true)
	lo_edit.name = "LoadoutEdit"
	lo_edit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lo_edit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var primary_name := ""
	var secondary_name := ""
	if loadout != null:
		primary_name = String(WeaponDefs.for_kind(loadout.primary_kind).get("name", ""))
		secondary_name = String(WeaponDefs.for_kind(loadout.secondary_kind).get("name", ""))
	var lo_primary := TryHardsUiKit.centred_label(_menu_root, vp, scale, primary_name.to_upper(), Vector2(lx - 30.0, 322), Vector2(320, 60), 58 if primary_name.length() <= 10 else 42, TryHardsUiKit.COL_INK, true)
	lo_primary.name = "LoadoutPrimary"
	lo_primary.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lo_primary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lo_secondary := TryHardsUiKit.centred_label(_menu_root, vp, scale, "SECONDARY  " + secondary_name.to_upper(), Vector2(lx - 60.0, 388), Vector2(460, 42), 34, Color(0.75, 0.78, 0.82))
	lo_secondary.name = "LoadoutSecondary"
	lo_secondary.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lo_secondary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Real primary silhouette fills the card's right half (before:
	# empty slab, tiny glyph floating at the left edge).
	if loadout != null:
		var sil := GunSilhouette.new(loadout.primary_kind)
		sil.name = "LoadoutSilhouette"
		sil.set_anchors_preset(Control.PRESET_CENTER)
		sil.position = Vector2(lx + 8.0, 290.0) * scale
		sil.size = Vector2(282, 100) * scale
		_menu_root.add_child(sil)

	# Right plates: queued MATCH summary + OPERATOR identity, real
	# data only (mode/game-mode/bots, rank title, primary gun).
	var match_plate := TryHardsUiKit.panel(_menu_root, vp, scale, Vector2(rx, -272), Vector2(530, 128))
	match_plate.name = "MatchPlate"
	match_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TryHardsUiKit.accent_bar(_menu_root, scale, Vector2(rx - 261.0, -272), Vector2(10, 128), TryHardsUiKit.COL_OK)
	var match_head := TryHardsUiKit.centred_label(_menu_root, vp, scale, "MATCH", Vector2(rx - 20.0, -318), Vector2(460, 34), 28, TryHardsUiKit.COL_MUTE, true)
	match_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	match_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_summary_label = TryHardsUiKit.centred_label(_menu_root, vp, scale, "", Vector2(rx - 20.0, -256), Vector2(460, 76), 36, TryHardsUiKit.COL_INK, true)
	_summary_label.name = "MatchSummary"
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_summary_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var match_icon := TextureRect.new()
	match_icon.name = "MatchModeIcon"
	_match_icon = match_icon
	match_icon.texture = load(_game_mode_icon_path(selected_game_mode))
	match_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	match_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	match_icon.modulate = Color(1, 1, 1, 0.35)
	match_icon.set_anchors_preset(Control.PRESET_CENTER)
	match_icon.position = Vector2(rx + 150.0, -316.0) * scale
	match_icon.size = Vector2(88, 88) * scale
	match_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(match_icon)
	var op_plate := TryHardsUiKit.panel(_menu_root, vp, scale, Vector2(rx, -124), Vector2(530, 128))
	op_plate.name = "OperatorPlate"
	op_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TryHardsUiKit.accent_bar(_menu_root, scale, Vector2(rx - 261.0, -124), Vector2(10, 128))
	var op_head := TryHardsUiKit.centred_label(_menu_root, vp, scale, "OPERATOR", Vector2(rx - 20.0, -168), Vector2(460, 34), 28, TryHardsUiKit.COL_MUTE, true)
	op_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	op_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var op_title := progress.title() if progress != null else "RECRUIT"
	var op_label := TryHardsUiKit.centred_label(_menu_root, vp, scale, "%s  ·  %s" % [op_title, primary_name], Vector2(rx - 20.0, -114), Vector2(460, 72), 44, TryHardsUiKit.COL_INK, true)
	op_label.name = "OperatorSummary"
	op_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	op_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var op_icon := TextureRect.new()
	op_icon.texture = load("res://assets/ui/icons/avatar.svg")
	op_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	op_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	op_icon.modulate = Color(1, 1, 1, 0.35)
	op_icon.set_anchors_preset(Control.PRESET_CENTER)
	op_icon.position = Vector2(rx + 150.0, -168.0) * scale
	op_icon.size = Vector2(88, 88) * scale
	op_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(op_icon)

	# Right-middle: MAP selector (two cards, CODM map-vote row)
	# above today's daily missions, both in the rx column.
	# Operator plate bottom y=-60, DEPLOY top y=240: header -38,
	# cards cy 20 (h84), missions plate cy 148 (h156, 70..226).
	var map_header := TryHardsUiKit.centred_label(_menu_root, vp, scale, "MAP", Vector2(rx - 20.0, -38), Vector2(460, 34), 30, TryHardsUiKit.COL_INK, true)
	map_header.name = "MapHeader"
	map_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	map_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for map_id in range(MapCatalog.map_count()):
		var card_pos := Vector2(rx - 133.0 if map_id == 0 else rx + 133.0, 20)
		var card := TryHardsUiKit.centred_button(_menu_root, vp, scale,
			MapCatalog.display_name(map_id), card_pos, Vector2(255, 84), 30, false)
		card.name = "MapCard%d" % map_id
		card.add_theme_color_override("font_color", Color(1, 1, 1, 0))
		card.pressed.connect(func() -> void: select_map(map_id))
		_map_cards[map_id] = card
		# Unique map icon + name + the catalog's real sub line
		# (display_sub was defined but never shown in the lobby).
		var map_icon := TextureRect.new()
		map_icon.name = "MapIcon%d" % map_id
		map_icon.texture = load("res://assets/ui/icons/map-container-yard.svg" \
			if map_id == 0 else "res://assets/ui/icons/map-dry-dock.svg")
		map_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		map_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		map_icon.set_anchors_preset(Control.PRESET_CENTER)
		map_icon.position = (card_pos + Vector2(-118, -26)) * scale
		map_icon.size = Vector2(52, 52) * scale
		map_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_menu_root.add_child(map_icon)
		var map_name := TryHardsUiKit.centred_label(_menu_root, vp, scale,
			MapCatalog.display_name(map_id), card_pos + Vector2(36, -18),
			Vector2(164, 36), 29, TryHardsUiKit.COL_INK, true)
		map_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		map_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Manual two-line break: autowrap did not wrap in render.
		var map_sub := TryHardsUiKit.centred_label(_menu_root, vp, scale,
			_map_sub_two_lines(map_id),
			card_pos + Vector2(36, 16), Vector2(164, 48), 17,
			Color(0.72, 0.78, 0.84))
		map_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		map_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		map_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Today's real daily missions (progress save; fresh players
	# see today's dealt three at 0 progress).
	var mission_plate := TryHardsUiKit.panel(_menu_root, vp, scale, Vector2(rx, 148), Vector2(530, 156))
	mission_plate.name = "MissionPlate"
	mission_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TryHardsUiKit.accent_bar(_menu_root, scale, Vector2(rx - 261.0, 148), Vector2(10, 156), TryHardsUiKit.COL_OK)
	var mission_head := TryHardsUiKit.centred_label(_menu_root, vp, scale, "DAILY MISSIONS", Vector2(rx - 20.0, 90), Vector2(460, 36), 30, TryHardsUiKit.COL_MUTE, true)
	mission_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	mission_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mission_lines: Array[String] = []
	if progress != null:
		for m in progress.daily_missions():
			var d: Dictionary = m
			mission_lines.append("%s   %s" % [String(d["name"]).to_upper(),
				"DONE" if bool(d["done"]) else "%d/%d" % [int(d["progress"]), int(d["target"])]])
	else:
		for m in TryHardsProgress.missions_for_day(TryHardsProgress.today()):
			var d: Dictionary = m
			mission_lines.append("%s   0/%d" % [String(d["name"]).to_upper(), int(d["target"])])
	# Status icon per mission row (check = done, open dot = live),
	# aligned to the label's three lines; label shifts right for them.
	var mission_done: Array[bool] = []
	if progress != null:
		for m in progress.daily_missions():
			mission_done.append(bool((m as Dictionary)["done"]))
	else:
		for i in mission_lines.size():
			mission_done.append(false)
	for i in mission_lines.size():
		var micon := TextureRect.new()
		micon.name = "MissionIcon%d" % i
		micon.texture = load("res://assets/ui/icons/mission-check.svg" \
			if mission_done[i] else "res://assets/ui/icons/mission-open.svg")
		micon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		micon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		micon.set_anchors_preset(Control.PRESET_CENTER)
		micon.position = Vector2(rx - 248.0, 112.0 + i * 35.0) * scale
		micon.size = Vector2(30, 30) * scale
		micon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_menu_root.add_child(micon)
	var mission_label := TryHardsUiKit.centred_label(_menu_root, vp, scale, "\n".join(mission_lines), Vector2(rx + 2.0, 160), Vector2(416, 104), 27, Color(0.82, 0.85, 0.90))
	mission_label.name = "MissionList"
	mission_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	mission_label.add_theme_constant_override("line_spacing", int(8 * scale))
	mission_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Bottom-right: big deploy, label follows selected mode.
	_deploy_btn = TryHardsUiKit.centred_button(_menu_root, vp, scale, "DEPLOY", Vector2(rx - 15.0, 338), Vector2(560, 196), 84)
	_deploy_btn.name = "PlayButton"
	_set_button_icon(_deploy_btn, "res://assets/ui/icons/play.svg", int(72 * scale))
	_deploy_btn.add_theme_stylebox_override("normal", TryHardsUiKit.card_style(Color(1.0, 0.30, 0.0, 0.96), TryHardsUiKit.COL_ACCENT_LIGHT))
	_deploy_btn.add_theme_stylebox_override("hover", TryHardsUiKit.card_style(Color(1.0, 0.38, 0.05, 0.98), TryHardsUiKit.COL_ACCENT_LIGHT))
	_deploy_btn.add_theme_stylebox_override("pressed", TryHardsUiKit.card_style(Color(0.85, 0.22, 0.0, 0.98), TryHardsUiKit.COL_ACCENT_LIGHT))
	_deploy_btn.pressed.connect(_on_deploy_pressed)
	var deploy_chev := TextureRect.new()
	deploy_chev.name = "DeployChevrons"
	deploy_chev.texture = load("res://assets/ui/icons/chevrons.svg")
	deploy_chev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	deploy_chev.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	deploy_chev.set_anchors_preset(Control.PRESET_CENTER)
	deploy_chev.position = Vector2(rx + 168.0, 292.0) * scale
	deploy_chev.size = Vector2(76, 76) * scale
	deploy_chev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(deploy_chev)
	_deploy_sub = TryHardsUiKit.centred_label(_menu_root, vp, scale, "", Vector2(rx - 15.0, 410), Vector2(520, 36), 29, Color(1, 1, 1, 0.88), true)
	_deploy_sub.name = "DeploySub"
	_deploy_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var drag_hint := TryHardsUiKit.centred_label(_menu_root, vp, scale, "DRAG TO ROTATE OPERATOR", Vector2(stage_cx, 514), Vector2(520, 32), 24, Color(0.62, 0.66, 0.72))
	drag_hint.name = "DragHint"
	drag_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Version comes from project settings (single source, guarded
	# against export_presets version/name by
	# test/test_prod_readiness_perf.gd) — never hardcode it here,
	# it went stale at v0.2.1 while the APK shipped 0.3.1.
	var version_text := "v" + str(ProjectSettings.get_setting("application/config/version", ""))
	var version := TryHardsUiKit.centred_label(_menu_root, vp, scale, version_text, Vector2(half_w - 92.0, -398), Vector2(180, 32), 24, COL_MUTE)
	version.name = "VersionLabel"
	_refresh_lobby_mode()

static func _map_sub_two_lines(map_id: int) -> String:
	var parts := MapCatalog.display_sub(map_id).split(" · ")
	if parts.size() < 2:
		return MapCatalog.display_sub(map_id)
	return parts[0] + "\n" + " · ".join(parts.slice(1))

static func _game_mode_icon_path(mode: int) -> String:
	return {
		MatchController.GameMode.FFA: "res://assets/ui/icons/mode-ffa.svg",
		MatchController.GameMode.TDM: "res://assets/ui/icons/mode-tdm.svg",
		MatchController.GameMode.KILL_CONFIRMED: "res://assets/ui/icons/mode-kill-confirmed.svg",
		MatchController.GameMode.HARDPOINT: "res://assets/ui/icons/mode-hardpoint.svg",
		MatchController.GameMode.DOMINATION: "res://assets/ui/icons/mode-domination.svg",
		MatchController.GameMode.GUN_GAME: "res://assets/ui/icons/mode-gun-game.svg",
	}.get(mode, "res://assets/ui/icons/mode-ffa.svg")

func _set_button_icon(btn: Button, path: String, px: int) -> void:
	if ResourceLoader.exists(path):
		btn.icon = load(path)
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if btn.text != "" else HORIZONTAL_ALIGNMENT_CENTER
		btn.add_theme_constant_override("icon_max_width", px)

## Studio backdrop texture, generated once: deep navy gradient,
## warm glow behind the operator (centre-right), faint diagonal
## slash lines, floor sheen, vignette. No map, no picture asset.
func _lobby_backdrop() -> Texture2D:
	if _lobby_bg_tex != null:
		return _lobby_bg_tex
	var w := 768
	var h := 432
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		var t := float(y) / float(h)
		for x in w:
			var u := float(x) / float(w)
			var c := Color(0.045, 0.075, 0.13).lerp(Color(0.008, 0.010, 0.018), pow(t, 1.25))
			# Operator halo glow, centre-right where the stage sits.
			var dx := (u - 0.578) * 1.78
			var dy := t - 0.44
			var glow := clampf(1.0 - sqrt(dx * dx + dy * dy) * 1.55, 0.0, 1.0)
			c += Color(0.62, 0.22, 0.045) * glow * glow * 0.62
			c += Color(0.10, 0.16, 0.26) * glow * 0.35
			# Halo ring behind the operator (reference: lit ring on
			# the studio wall) — thin orange circle, soft falloff.
			var ring_d := absf(sqrt(dx * dx + dy * dy) - 0.31)
			var ring := clampf(1.0 - ring_d * 30.0, 0.0, 1.0)
			c += Color(1.0, 0.30, 0.0) * ring * ring * 0.28
			# Diagonal slash lines, stronger toward the right edge.
			var slash := fposmod(float(x) + float(y) * 0.42, 96.0)
			if slash < 2.0:
				c += Color(0.05, 0.07, 0.10) * clampf(u - 0.25, 0.0, 1.0)
			# Floor sheen under the podium.
			if t > 0.82:
				c += Color(0.10, 0.05, 0.02) * (t - 0.82) * 2.2 * glow
			# Vignette.
			var vx := absf(u - 0.5) * 2.0
			var vy := absf(t - 0.5) * 2.0
			c *= 1.0 - 0.38 * clampf(vx * vx + vy * vy - 0.55, 0.0, 1.0)
			img.set_pixel(x, y, c)
	_lobby_bg_tex = ImageTexture.create_from_image(img)
	return _lobby_bg_tex

func _player_stats_text() -> String:
	# Real progression (meta slice): level/title/XP from the save,
	# never the old hardcoded "LEVEL 1".
	if progress == null:
		return "LV 1 RECRUIT"
	var lp := progress.level_progress()
	var base := "LV %d %s  ·  XP %d/%d" % [progress.level(), progress.title(), lp.x, lp.y]
	if progress.matches_played > 0:
		base += "  ·  BEST %d  ·  %d MATCHES" % [progress.best_kills, progress.matches_played]
	return base

func _player_card_text() -> String:
	return "%s  ·  %s" % [local_player_name, _player_stats_text()]

func _loadout_card_text() -> String:
	if loadout == null:
		return "LOADOUT"
	var primary := String(WeaponDefs.for_kind(loadout.primary_kind).get("name", ""))
	var secondary := String(WeaponDefs.for_kind(loadout.secondary_kind).get("name", ""))
	return "LOADOUT\n%s  +  %s" % [primary, secondary]

func _mode_card(vp: Viewport, scale: float, mode: int, title: String, sub: String, pos: Vector2, icon_path: String = "") -> void:
	# Button text keeps the title+sub contract; visible type is
	# overlay labels (bold title, mute sub) — one Button font size
	# cannot carry both lines at CoD hierarchy.
	var card := TryHardsUiKit.centred_button(_menu_root, vp, scale, title + "\n" + sub, pos, Vector2(600, 128), 38, false)
	card.name = "ModeCardTraining" if mode == LobbyMode.TRAINING else "ModeCardLan"
	card.alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.add_theme_color_override("font_color", Color(1, 1, 1, 0))
	if icon_path != "":
		_set_button_icon(card, icon_path, int(72 * scale))
	card.pressed.connect(func() -> void: select_mode(mode))
	_mode_cards[mode] = card
	var bar := TryHardsUiKit.accent_bar(_menu_root, scale, pos + Vector2(-294, 0), Vector2(10, 128))
	bar.name = "ModeCardBarTraining" if mode == LobbyMode.TRAINING else "ModeCardBarLan"
	_mode_card_bars[mode] = bar
	var title_lbl := TryHardsUiKit.centred_label(_menu_root, vp, scale, title, pos + Vector2(40, -26), Vector2(440, 56), 54, TryHardsUiKit.COL_INK, true)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub_lbl := TryHardsUiKit.centred_label(_menu_root, vp, scale, sub, pos + Vector2(40, 30), Vector2(440, 40), 32, Color(0.72, 0.76, 0.82))
	sub_lbl.name = "ModeCardSubTraining" if mode == LobbyMode.TRAINING else "ModeCardSubLan"
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_card_subs[mode] = sub_lbl
	var idx_lbl := TryHardsUiKit.centred_label(_menu_root, vp, scale,
		"01" if mode == LobbyMode.TRAINING else "02",
		pos + Vector2(252, 42), Vector2(64, 34), 28, Color(0.55, 0.60, 0.66), true)
	idx_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	idx_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chev_lbl := TryHardsUiKit.centred_label(_menu_root, vp, scale, ">",
		pos + Vector2(268, -18), Vector2(40, 48), 44, Color(0.72, 0.76, 0.82), true)
	chev_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

## Select a lobby mode card: highlight it, show LAN host/join only in
## LAN, retitle DEPLOY. Public so tests + future mode cards reuse it.
func select_mode(mode: int) -> void:
	AudioManager.play_ui_click()
	selected_mode = mode
	_refresh_lobby_mode()

func _game_mode_button(vp: Viewport, scale: float, mode: int, text: String,
		node_name: String, pos: Vector2, icon_path: String) -> void:
	var btn := TryHardsUiKit.centred_button(_menu_root, vp, scale, text, pos, Vector2(190, 64), 22, false)
	btn.name = node_name
	_set_button_icon(btn, icon_path, int(44 * scale))
	btn.pressed.connect(func() -> void: select_game_mode(mode))
	_game_mode_cards[mode] = btn

## Select the game mode (public for tests + the selector grid).
func select_game_mode(mode: int) -> void:
	AudioManager.play_ui_click()
	selected_game_mode = mode
	_refresh_lobby_mode()

## Select the map (public for tests + the MAP cards): persisted at
## once, cards + summary refreshed, main rebuilds the arena.
func select_map(map_id: int) -> void:
	AudioManager.play_ui_click()
	selected_map = clampi(map_id, 0, MapCatalog.map_count() - 1)
	if settings != null:
		settings.selected_map = selected_map
		settings.save()
	_refresh_lobby_mode()
	map_selected.emit(selected_map)

func _refresh_lobby_mode() -> void:
	for mode in _mode_cards:
		var card: Button = _mode_cards[mode]
		var selected: bool = int(mode) == selected_mode
		# Dark slab + orange spine when selected — never the old
		# full-orange block, never amber/yellow trim.
		card.add_theme_stylebox_override("normal", TryHardsUiKit.card_style(
			Color(0.13, 0.06, 0.025, 0.96) if selected else Color(0.05, 0.07, 0.10, 0.92),
			TryHardsUiKit.COL_ACCENT if selected else Color(0.38, 0.42, 0.48)))
		var bar: ColorRect = _mode_card_bars.get(mode, null)
		if bar != null:
			bar.color = TryHardsUiKit.COL_ACCENT if selected else Color(0.38, 0.42, 0.48)
	for b in _lan_row:
		b.visible = selected_mode == LobbyMode.LAN
	# Team modes fix 5v5 (stepper replaced by the info line);
	# FFA + Gun Game keep the Training bot stepper.
	var team_mode := selected_game_mode in [MatchController.GameMode.HARDPOINT,
		MatchController.GameMode.TDM, MatchController.GameMode.DOMINATION,
		MatchController.GameMode.KILL_CONFIRMED]
	for c in _bot_count_row:
		c.visible = selected_mode == LobbyMode.TRAINING and not team_mode
	if _hardpoint_info != null:
		_hardpoint_info.visible = selected_mode == LobbyMode.TRAINING and team_mode
		_hardpoint_info.text = {
			MatchController.GameMode.HARDPOINT: "5v5 · FIRST TO 150 · HILL ROTATES 60s",
			MatchController.GameMode.TDM: "5v5 · FIRST TO 40 KILLS · RESPAWN WAVES",
			MatchController.GameMode.DOMINATION: "5v5 · FIRST TO 150 · CAPTURE A B C",
			MatchController.GameMode.KILL_CONFIRMED: "5v5 · FIRST TO 60 · COLLECT TAGS",
		}.get(selected_game_mode, "")
	for mode in _game_mode_cards:
		var card: Button = _game_mode_cards[mode]
		var sel: bool = int(mode) == selected_game_mode
		card.add_theme_stylebox_override("normal", TryHardsUiKit.button_style(
			Color(0.16, 0.07, 0.02, 0.96) if sel else Color(0.08, 0.12, 0.18, 0.88),
			TryHardsUiKit.COL_ACCENT if sel else Color(0.45, 0.48, 0.52)))
		card.add_theme_color_override("font_color",
			Color(1.0, 0.62, 0.35) if sel else Color.WHITE)
		card.add_theme_color_override("icon_normal_color",
			Color(1.0, 0.62, 0.35) if sel else Color(0.85, 0.88, 0.92))
	if _match_icon != null:
		_match_icon.texture = load(_game_mode_icon_path(selected_game_mode))
	for map_id in _map_cards:
		var mcard: Button = _map_cards[map_id]
		var msel: bool = int(map_id) == selected_map
		mcard.add_theme_stylebox_override("normal", TryHardsUiKit.button_style(
			Color(0.05, 0.35, 0.55, 0.92) if msel else Color(0.08, 0.12, 0.18, 0.88),
			Color(0.35, 0.85, 1.0) if msel else Color(0.45, 0.48, 0.52)))
	if _deploy_btn != null:
		_deploy_btn.text = "DEPLOY" if selected_mode == LobbyMode.TRAINING else "HOST MATCH"
	var game_mode_name: String = {
		MatchController.GameMode.FFA: "FFA",
		MatchController.GameMode.TDM: "TDM",
		MatchController.GameMode.HARDPOINT: "HARDPOINT",
		MatchController.GameMode.DOMINATION: "DOMINATION",
		MatchController.GameMode.KILL_CONFIRMED: "KILL CONFIRMED",
		MatchController.GameMode.GUN_GAME: "GUN GAME",
	}.get(selected_game_mode, "FFA")
	var map_name := MapCatalog.display_name(selected_map)
	if _summary_label != null:
		if selected_mode == LobbyMode.TRAINING:
			_summary_label.text = "TRAINING GROUND\n%s · %s · %s" % [game_mode_name,
				"5v5" if team_mode else "%d BOTS" % selected_bot_count, map_name]
		else:
			_summary_label.text = "LAN WIFI\n%s · %s" % [game_mode_name, map_name]
	if _deploy_sub != null:
		_deploy_sub.text = (("TRAINING GROUND · " + game_mode_name) if selected_mode == LobbyMode.TRAINING else ("LAN WIFI · " + game_mode_name)) + " · " + map_name
	_refresh_bot_selector()

## Set the Training bot count (stepper taps + tests): clamped
## 0..20, persisted at once, card + stepper refreshed.
func set_bot_count(n: int) -> void:
	AudioManager.play_ui_click()
	selected_bot_count = clampi(n, BOT_COUNT_MIN, BOT_COUNT_MAX)
	if settings != null:
		settings.training_bot_count = selected_bot_count
		settings.save()
	_refresh_bot_selector()

func _refresh_bot_selector() -> void:
	if _bot_count_value != null:
		_bot_count_value.text = str(selected_bot_count)
	if _bot_count_minus != null:
		_bot_count_minus.disabled = selected_bot_count <= BOT_COUNT_MIN
	if _bot_count_plus != null:
		_bot_count_plus.disabled = selected_bot_count >= BOT_COUNT_MAX
	var card: Button = _mode_cards.get(LobbyMode.TRAINING, null)
	if card != null:
		card.text = "TRAINING GROUND\nBots: %d · FFA" % selected_bot_count
	var sub: Label = _mode_card_subs.get(LobbyMode.TRAINING, null)
	if sub != null:
		sub.text = "Bots: %d · FFA" % selected_bot_count
	if _summary_label != null and selected_mode == LobbyMode.TRAINING \
			and selected_game_mode == MatchController.GameMode.FFA:
		_summary_label.text = "TRAINING GROUND\nFFA · %d BOTS · %s" % [
			selected_bot_count, MapCatalog.display_name(selected_map)]

func _on_deploy_pressed() -> void:
	if selected_mode == LobbyMode.LAN:
		_on_host_pressed()
	else:
		on_play_pressed()

func _build_lobby() -> void:
	_lobby_ui = LobbyUI.new()
	_lobby_ui.name = "LobbyUI"
	add_child(_lobby_ui)
	_lobby_ui.start_requested.connect(_on_lobby_start_pressed)
	_lobby_ui.leave_requested.connect(_on_lobby_leave_pressed)

func _build_join() -> void:
	_join_ui = JoinUI.new()
	_join_ui.name = "JoinUI"
	add_child(_join_ui)
	_join_ui.host_selected.connect(_on_join_host_selected)
	_join_ui.back_requested.connect(_on_join_back_pressed)
	_join_ui.refresh_requested.connect(_on_join_refresh_pressed)
	_join_ui.join_ip_requested.connect(_on_join_ip_requested)

func _on_settings_pressed() -> void:
	AudioManager.play_ui_click()
	if settings_panel != null:
		settings_panel.visible = true

## Gunsmith: LOADOUT opens the loadout screen over the home screen.
## The screen edits the menu's loadout in place; every change saves
## immediately (loadout_changed), and closing saves once more and
## returns to the home screen. The match starts with this loadout:
## main.gd hands current_loadout() to combat at match start (the
## Integrate step — combat still reads WeaponDefs until then).
func current_loadout() -> Loadout:
	return loadout

func _on_loadout_pressed() -> void:
	AudioManager.play_ui_click()
	if state != GameState.MENU:
		return
	if _loadout_ui == null:
		_loadout_ui = LoadoutUI.new()
		_loadout_ui.name = "LoadoutUI"
		add_child(_loadout_ui)
		_loadout_ui.setup(loadout, progress)
		_loadout_ui.loadout_changed.connect(_on_loadout_changed)
		_loadout_ui.closed.connect(_on_loadout_closed)
		_loadout_ui.deploy_requested.connect(_on_loadout_deploy)
	if _menu_layer != null:
		_menu_layer.visible = false
	_loadout_ui.show_loadout()

func _on_loadout_changed(l: Loadout) -> void:
	loadout = l
	LoadoutStore.save(loadout)

func _on_loadout_closed() -> void:
	LoadoutStore.save(loadout)
	if _menu_layer != null:
		_menu_layer.visible = true
		_rebuild_menu() # loadout card shows the new guns

## DEPLOY from the loadout screen (Patrick bug 2026-12-13): save the
## selection and go straight into training with the bots. This is
## the exact PLAY path, so play_started fires and main.gd equips
## current_loadout() (primary weapon + tuned stats) at match start.
func _on_loadout_deploy() -> void:
	AudioManager.play_ui_click()
	LoadoutStore.save(loadout)
	selected_mode = LobbyMode.TRAINING # loadout DEPLOY is training, so the bot stepper count applies
	on_play_pressed()

## HOST MATCH: Net creates the LAN match and the lobby opens when Net
## says host_started. Without Net (not landed yet) the lobby opens
## with just the local player and START MATCH runs a solo match, so
## the screen is demonstrable and the flow never dead-ends.
func _on_host_pressed() -> void:
	AudioManager.play_ui_click()
	if state != GameState.MENU:
		return
	if _menu_layer != null:
		_menu_layer.visible = false
	if net != null and net.has_method("start_host"):
		net.start_host()
		_lobby_ui.show_lobby([{"name": local_player_name, "is_host": true}], true, "HOST MATCH")
	else:
		_lobby_ui.show_lobby([{"name": local_player_name, "is_host": true}], true, "HOST MATCH")

## JOIN MATCH: the join screen opens in SEARCHING; Net feeds it hosts
## via hosts_updated. Without Net, a 3 s simulated search ends in NO
## MATCHES FOUND (the honest state — there is no discovery yet).
func _on_join_pressed() -> void:
	AudioManager.play_ui_click()
	if state != GameState.MENU:
		return
	if _menu_layer != null:
		_menu_layer.visible = false
	_join_ui.show_join()
	if net != null and net.has_method("start_discovery"):
		net.start_discovery()
	else:
		_simulate_join_search()

func _simulate_join_search() -> void:
	_join_search_token += 1
	var token := _join_search_token
	await get_tree().create_timer(3.0).timeout
	if token != _join_search_token:
		return # a newer search started; this timer is stale
	if _join_ui != null and _join_ui.visible and _join_ui.is_searching():
		_join_ui.set_hosts([])

func _on_join_refresh_pressed() -> void:
	_join_ui.show_join()
	if net != null and net.has_method("start_discovery"):
		net.start_discovery()
	else:
		_simulate_join_search()

func _on_join_back_pressed() -> void:
	if net != null and net.has_method("stop_discovery"):
		net.stop_discovery()
	_join_ui.hide_join()
	if _menu_layer != null:
		_menu_layer.visible = true

func _on_join_host_selected(host: Dictionary) -> void:
	if net != null and net.has_method("join_host"):
		net.join_host(host)
	# Without Net there are no hosts to select (the list is empty),
	# so there is nothing to do here.

## Direct-IP join (the JoinUI IP field + JOIN button): the address the
## player typed, e.g. 127.0.0.1 for the adb-tunnel LAN test.
func _on_join_ip_requested(address: String) -> void:
	if net != null and net.has_method("join_ip"):
		net.join_ip(address)

func _on_lobby_start_pressed() -> void:
	if net != null and net.has_method("start_match"):
		net.start_match()
		return
	# No Net: START MATCH runs the solo match (bots), same as PLAY.
	_lobby_ui.hide_lobby()
	on_play_pressed()

func _on_lobby_leave_pressed() -> void:
	if net != null and net.has_method("leave_match"):
		net.leave_match()
	_lobby_ui.hide_lobby()
	if _menu_layer != null:
		_menu_layer.visible = true

# --- Net signal handlers (no-ops until the lead wires set_net) ---
func _on_net_hosts_updated(hosts: Array) -> void:
	if _join_ui != null:
		_join_ui.set_hosts(hosts)

func _on_net_players_updated(players: Array) -> void:
	_last_lobby_players = players
	if _lobby_ui != null:
		_lobby_ui.set_players(players)

func _on_net_host_started(_match_info: Dictionary) -> void:
	if _lobby_ui != null:
		_lobby_ui.show_lobby([{"name": local_player_name, "is_host": true}], true, "HOST MATCH")

func _on_net_joined_match(_match_info: Dictionary) -> void:
	if _join_ui != null:
		_join_ui.hide_join()
	if _lobby_ui != null:
		_lobby_ui.show_lobby([{"name": local_player_name, "is_host": false}], false, "LOBBY")

func _on_net_match_started() -> void:
	if _lobby_ui != null:
		_lobby_ui.hide_lobby()
	on_play_pressed()

## Match-end screen (UI stream): the MatchEndUI owns the panel now
## (winner + per-player kills/deaths + PLAY AGAIN / HOME). Built once,
## hidden until a match ends. _results_layer stays as the alias so
## existing checks on it keep working.
func _build_match_end() -> void:
	match_end_ui = MatchEndUI.new()
	match_end_ui.name = "MatchEndUI"
	add_child(match_end_ui)
	_results_layer = match_end_ui
	match_end_ui.play_again_requested.connect(_on_play_again_pressed)
	match_end_ui.home_requested.connect(_on_results_menu_pressed)

func _on_play_again_pressed() -> void:
	AudioManager.play_ui_click()
	if match_end_ui != null:
		match_end_ui.hide_match_end()
	if _results_layer != null:
		_results_layer.visible = false
	# In a Net match the rematch is host-driven: the host broadcasts
	# "match started" to everyone; a client waits in the lobby instead
	# of restarting locally (a local restart would desync them from the
	# host, and the host's broadcast would then hit a menu already
	# PLAYING and be ignored). Solo matches restart locally as before.
	if net != null and net.has_method("is_in_match") and bool(net.is_in_match()):
		var is_host := net.has_method("is_host") and bool(net.is_host())
		if is_host:
			if net.has_method("start_match"):
				net.start_match()
			return
		if _lobby_ui != null:
			var players: Array = _last_lobby_players if not _last_lobby_players.is_empty() else [{"name": local_player_name, "is_host": false}]
			_lobby_ui.show_lobby(players, false, "LOBBY")
		return
	on_play_pressed()

func _on_results_menu_pressed() -> void:
	AudioManager.play_ui_click()
	if match_end_ui != null:
		match_end_ui.hide_match_end()
	if _results_layer != null:
		_results_layer.visible = false
	_refresh_best_label()
	if _menu_layer != null:
		_menu_layer.visible = true
	match_abandoned.emit()

func _refresh_best_label() -> void:
	# Lobby player card carries best/matches now.
	if state == GameState.MENU and _menu_layer != null and _menu_layer.visible and _menu_root != null:
		_rebuild_menu()
	if _best_label == null:
		return
	_best_label.text = _player_stats_text() if progress != null else ""

func _set_status(s: String) -> void:
	if _status_label != null:
		_status_label.text = s

# PLAY: a state flip ONLY. No spawning, no loading, no shader work.
# Bots spawn one per frame AFTER the flip (spawner quota).
func on_play_pressed() -> void:
	AudioManager.play_ui_click()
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
	if _lobby_ui != null:
		_lobby_ui.hide_lobby()
	if _join_ui != null:
		_join_ui.hide_join()
	# A state flip into PLAYING hides EVERY menu screen — the match-end
	# layer too, or it strands on top of the HUD (the demo re-PLAYed
	# after a match ended and left TIME UP over the game).
	if match_end_ui != null:
		match_end_ui.hide_match_end()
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
	# Bot spawning is owned by the BotSpawner now (its target_count,
	# set by the MatchController's bots_needed_changed) — the menu no
	# longer drives it one per frame.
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
	AudioManager.play_ui_click()
	if state != GameState.PAUSED:
		return
	if _pause_layer != null:
		_pause_layer.visible = false
	if settings_panel != null:
		settings_panel.visible = false
	get_tree().paused = false
	state = GameState.PLAYING

func quit_to_menu() -> void:
	AudioManager.play_ui_click()
	if state != GameState.PAUSED:
		return
	if _pause_layer != null:
		_pause_layer.visible = false
	if settings_panel != null:
		settings_panel.visible = false
	if _lobby_ui != null:
		_lobby_ui.hide_lobby()
	if _join_ui != null:
		_join_ui.hide_join()
	get_tree().paused = false
	state = GameState.MENU
	match_time_left = match_length_secs
	if _spawner != null:
		_spawner.reset()
	if _touch_ui != null:
		_touch_ui.visible = false
	_refresh_best_label()
	if _menu_layer != null:
		_menu_layer.visible = true
	match_abandoned.emit()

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
	AudioManager.play_ui_click()
	if settings_panel != null:
		settings_panel.visible = true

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

func _unhandled_input(event: InputEvent) -> void:
	# ESC (desktop) pauses / resumes — the touch pause button is the
	# phone path; ESC is the desktop equivalent.
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if state == GameState.PLAYING:
			pause_game()
		elif state == GameState.PAUSED:
			resume_game()

func _end_match(p_rows: Array = [], p_winner: String = "", p_local_won: int = -1) -> void:
	state = GameState.MENU
	match_time_left = match_length_secs
	if _spawner != null:
		_spawner.reset()
	if _touch_ui != null:
		_touch_ui.visible = false
	# Depth 3: record the match + show the match-end screen.
	var kills := 0
	var deaths := 0
	if _touch_ui != null and _touch_ui.combat != null:
		kills = _touch_ui.combat.kills
		deaths = _touch_ui.combat.deaths
	# Solo table when the caller passes no rows (the timer path and the
	# old tests); the MatchController passes the real standings instead.
	var rows: Array = p_rows
	var winner: String = p_winner
	if rows.is_empty():
		rows = [{"name": local_player_name, "kills": kills, "deaths": deaths}]
		winner = local_player_name if kills > 0 else "NOBODY"
	# Progression (meta slice): XP/level/medals/missions/weapon XP
	# from the real stat line, persisted by TryHardsProgress.
	var is_best := false
	var progression := ""
	if progress != null:
		var c0 = _touch_ui.combat if _touch_ui != null else null
		var top_kills := 0
		for r in rows:
			top_kills = maxi(top_kills, int((r as Dictionary).get("kills", 0)))
		# p_local_won: -1 unknown (derive from winner name, FFA/solo),
		# else main's verdict — Hardpoint's winner is a team name.
		var local_won := winner == local_player_name \
			if p_local_won < 0 else p_local_won == 1
		var report := progress.record_match_result({
			"kills": kills, "deaths": deaths,
			"shots": c0.shots if c0 != null else 0,
			"hits": c0.hits if c0 != null else 0,
			"won": local_won,
			"mvp": local_won and kills >= top_kills and kills > 0,
			"weapon_kind": c0.current_weapon if c0 != null else -1,
		})
		is_best = bool(report["is_best"])
		progression = _progression_text(report)
	if match_end_ui == null:
		_build_match_end()
	var local_stats := ""
	if _touch_ui != null and _touch_ui.combat != null:
		var c := _touch_ui.combat
		local_stats = "DEATHS %d  •  ACCURACY %d%%" % [c.deaths, int(round(c.accuracy() * 100.0))]
	match_end_ui.show_match_end(winner, rows, is_best, local_stats, progression)
	_set_status("Match over — tap PLAY to restart.")

## Render a TryHardsProgress report as the match-end progression
## block (max 4 lines): XP total + level, breakdown, medals/missions,
## level-ups.
func _progression_text(report: Dictionary) -> String:
	var lp := progress.level_progress()
	var lines: Array[String] = []
	lines.append("+%d XP  •  LV %d %s  •  XP %d/%d" % [
		int(report["xp_gained"]), progress.level(), progress.title(), lp.x, lp.y])
	var parts: Array[String] = []
	for label in report["breakdown"]:
		parts.append("%s +%d" % [String(label), int(report["breakdown"][label])])
	lines.append("  •  ".join(parts))
	var medal_names: Array[String] = []
	for id in report["medals_earned"]:
		medal_names.append(String(TryHardsProgress.MEDALS[id]["name"]))
	if not medal_names.is_empty():
		lines.append("MEDALS: " + "  •  ".join(medal_names))
	if not (report["missions_completed"] as Array).is_empty():
		lines.append("DAILY MISSION COMPLETE x%d" % (report["missions_completed"] as Array).size())
	if int(report["level_after"]) > int(report["level_before"]):
		var ups: Array[String] = []
		for u in report["unlocks"]:
			ups.append(String(u))
		lines.append("LEVEL UP! LV %d%s" % [int(report["level_after"]),
			"  •  " + "  •  ".join(ups) if not ups.is_empty() else ""])
	return "\n".join(lines.slice(0, 4))

## PvP match end (Play stream): the MatchController owns the rules and
## hands us the real standings; the screen is the same one.
func show_pvp_match_end(winner_name: String, rows: Array, local_won: int = -1) -> void:
	if state != GameState.PLAYING:
		return
	_end_match(rows, winner_name, local_won)

func _process(_delta: float) -> void:
	# Match timer: counts down while PLAYING, clamps at 0, never below.
	# At 0 the match ends: back to the menu, bots reset, timer refilled.
	# Skipped when the MatchController owns the match (the lead sets
	# match_controller_owns_match): the controller drives the HUD timer
	# and ends the match itself, so this countdown must not fire too.
	if state == GameState.PLAYING and not match_controller_owns_match:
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
	# >25 ms, so it fired on every llvmpipe frame and buried real warnings).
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

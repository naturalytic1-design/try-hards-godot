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
var _lan_row: Array[Button] = []
var _twin_borders: Dictionary = {} # card id -> border Panel (twin lobby)
var _twin_ffa_sub: Label
var _private_plus: TextureRect
var _deploy_label: Label
var _mission_plate_ref: Panel # Guards the no-Net "searching…" timer: a stale timer must not flip a newer search to EMPTY.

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

## --- Lobby twin (Patrick 2026-12-22) ---------------------------------
## Home screen rebuilt element-for-element against the generated
## reference (2048x1152): profile+legend top-left, nav top-centre,
## currency chips + gear/mail/menu top-right, mode cards left,
## friends + daily missions right, bottom tiles, huge DEPLOY,
## squad/chat strip. Real-data mappings (no fake placeholders):
## Shipment card = Container Yard + Domination; Dry Dock = Dry Dock
## + TDM; FFA card = free-for-all bots (no battle royale exists);
## Private Match = LAN host/join; chips = total XP / medals / wins;
## friends = you + LAN roster; progress tile = level/XP (no battle
## pass); store/gunsmith/operator/progress open the loadout screen
## (attachments/perks/progression live there); mail/events pulse the
## real daily-missions plate; chat/mic open Private Match/settings.
const TWIN_GLASS := Color(0.035, 0.05, 0.07, 0.88)
const TWIN_GLASS2 := Color(0.05, 0.07, 0.10, 0.82)
const TWIN_ORANGE := Color(1.0, 0.42, 0.05)
const TWIN_BORDER := Color(0.45, 0.50, 0.56, 0.55)

func _twin_rect(scale: float, pos: Vector2, size: Vector2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.set_anchors_preset(Control.PRESET_CENTER)
	r.position = (pos - size / 2.0) * scale
	r.size = size * scale
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(r)
	return r

func _twin_panel(scale: float, pos: Vector2, size: Vector2,
		bg: Color = TWIN_GLASS, border: Color = TWIN_BORDER, bw: int = 2) -> Panel:
	var p := Panel.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.position = (pos - size / 2.0) * scale
	p.size = size * scale
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.set_corner_radius_all(2)
	st.set_border_width_all(bw)
	st.border_color = border
	p.add_theme_stylebox_override("panel", st)
	_menu_root.add_child(p)
	return p

func _twin_label(vp: Viewport, scale: float, text: String, pos: Vector2,
		size: Vector2, font_size: int, color: Color = Color.WHITE,
		bold: bool = true, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := TryHardsUiKit.centred_label(_menu_root, vp, scale, text, pos, size,
		font_size, color, bold)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", int(2 * scale))
	l.add_theme_constant_override("shadow_offset_y", int(2 * scale))
	return l

func _twin_icon(scale: float, path: String, pos: Vector2, size: Vector2,
		modulate: Color = Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.modulate = modulate
	t.set_anchors_preset(Control.PRESET_CENTER)
	t.position = (pos - size / 2.0) * scale
	t.size = size * scale
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(t)
	return t

func _twin_image(scale: float, path: String, pos: Vector2, size: Vector2,
		modulate: Color = Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.clip_contents = true
	t.modulate = modulate
	t.set_anchors_preset(Control.PRESET_CENTER)
	t.position = (pos - size / 2.0) * scale
	t.size = size * scale
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(t)
	return t

func _twin_poly(vp: Viewport, scale: float, pts: Array, color: Color) -> Polygon2D:
	var poly := Polygon2D.new()
	var arr := PackedVector2Array()
	for pt in pts:
		arr.append((pt as Vector2) * scale)
	poly.polygon = arr
	poly.color = color
	poly.position = vp.get_visible_rect().size / 2.0
	_menu_root.add_child(poly)
	return poly

func _twin_button(vp: Viewport, scale: float, text: String, pos: Vector2,
		size: Vector2, font_size: int = 30) -> Button:
	var b := TryHardsUiKit.centred_button(_menu_root, vp, scale, text, pos, size,
		font_size, false)
	var empty := StyleBoxEmpty.new()
	for state_name in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state_name, empty)
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1, 0))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 0))
	return b

func _fmt_num(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out

func _rebuild_menu() -> void:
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
	_deploy_label = null
	_game_mode_cards.clear()
	_map_cards.clear()
	_twin_borders.clear()
	_hardpoint_info = null
	_lan_row.clear()
	_bot_count_row.clear()
	_bot_count_value = null
	_bot_count_minus = null
	_bot_count_plus = null
	var vp := get_viewport()
	var scale := TryHardsUiKit.scale_factor(vp)
	var half_w := TryHardsUiKit.half_width(vp, scale)
	var L := -half_w
	var R := half_w
	_menu_root = Control.new()
	_menu_root.name = "MenuRoot"
	_menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_layer.add_child(_menu_root)

	# Cinematic dusk container-yard backdrop (real map render, graded).
	var bg := TextureRect.new()
	bg.name = "LobbyBackdrop"
	bg.texture = load("res://assets/ui/lobby/backdrop.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.clip_contents = true
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.add_child(bg)
	_twin_rect(scale, Vector2(0, -505), Vector2(half_w * 2 + 40, 90), Color(0, 0, 0, 0.45))
	_twin_rect(scale, Vector2(0, 512), Vector2(half_w * 2 + 40, 70), Color(0, 0, 0, 0.55))

	# Operator centre stage: large, head near top bar, cropped by
	# the bottom tiles like the reference.
	if _lobby_stage == null:
		_lobby_stage = preload("res://scripts/lobby_stage.gd").new()
		_lobby_stage.name = "LobbyStage"
	_menu_root.add_child(_lobby_stage)
	_lobby_stage.anchor_left = 0.5
	_lobby_stage.anchor_top = 0.5
	_lobby_stage.anchor_right = 0.5
	_lobby_stage.anchor_bottom = 0.5
	var stage_cx := clampf(half_w - 1400.0, -460.0, 60.0)
	_lobby_stage.offset_left = (stage_cx - 400.0) * scale
	_lobby_stage.offset_top = -515.0 * scale
	_lobby_stage.offset_right = (stage_cx + 400.0) * scale
	_lobby_stage.offset_bottom = 545.0 * scale
	if loadout != null:
		var gun := GunData.load_for_kind(loadout.primary_kind)
		if gun != null:
			_lobby_stage.set_weapon(gun.gun_id)

	var level := progress.level() if progress != null else 1
	var title := progress.title() if progress != null else "RECRUIT"
	var lp := progress.level_progress() if progress != null else Vector2i(0, 400)
	var xp_ratio := float(lp.x) / float(maxi(lp.y, 1))
	var primary_name := ""
	var secondary_name := ""
	if loadout != null:
		primary_name = String(WeaponDefs.for_kind(loadout.primary_kind).get("name", ""))
		secondary_name = String(WeaponDefs.for_kind(loadout.secondary_kind).get("name", ""))

	# --- Top-left profile card + diagonal legend panel ---
	var top_bar := _twin_rect(scale, Vector2(0, -492), Vector2(half_w * 2 + 40, 96),
		Color(0.01, 0.02, 0.03, 0.55))
	top_bar.name = "TopBar"
	var prof := _twin_panel(scale, Vector2(L + 296, -462), Vector2(560, 124))
	prof.name = "ProfileCard"
	_twin_poly(vp, scale, [Vector2(L + 576, -524), Vector2(L + 640, -400),
		Vector2(L + 576, -400)], TWIN_GLASS)
	_twin_panel(scale, Vector2(L + 82, -462), Vector2(104, 104),
		Color(0.10, 0.05, 0.02, 0.9), TWIN_ORANGE, 3)
	var avatar := _twin_image(scale, "res://assets/ui/lobby/thumb_operator.jpg",
		Vector2(L + 82, -462), Vector2(96, 96))
	avatar.name = "PlayerAvatar"
	var player := _twin_label(vp, scale, local_player_name, Vector2(L + 300, -492),
		Vector2(360, 56), 54)
	player.name = "PlayerCard"
	_twin_icon(scale, "res://assets/ui/icons/twin-rank-wings.svg",
		Vector2(L + 168, -448), Vector2(34, 34))
	_twin_label(vp, scale, "LVL %d" % level, Vector2(L + 225, -448),
		Vector2(110, 36), 32, TWIN_ORANGE)
	var xp_bar := TryHardsUiKit.progress_bar(_menu_root, vp, scale,
		Vector2(L + 262, -420), Vector2(215, 9), xp_ratio, TWIN_ORANGE)
	xp_bar.name = "XpBar"
	_twin_label(vp, scale, "%s / %s XP" % [_fmt_num(lp.x), _fmt_num(lp.y)],
		Vector2(L + 430, -420), Vector2(160, 32), 26, Color(0.88, 0.90, 0.94),
		false, HORIZONTAL_ALIGNMENT_RIGHT)
	var plus_btn := _twin_button(vp, scale, "+", Vector2(L + 500, -448), Vector2(44, 44), 34)
	plus_btn.name = "ProfilePlusButton"
	plus_btn.tooltip_text = "Progression"
	plus_btn.pressed.connect(_on_loadout_pressed)
	_twin_icon(scale, "res://assets/ui/icons/twin-plus.svg", Vector2(L + 500, -448), Vector2(26, 26))
	# Legend / season panel (real rank title, not a fake LEGEND).
	_twin_icon(scale, "res://assets/ui/icons/twin-rank-wings.svg",
		Vector2(L + 545, -498), Vector2(46, 46))
	_twin_label(vp, scale, title, Vector2(L + 545, -462), Vector2(110, 30), 24,
		Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	var stats := _twin_label(vp, scale, _player_stats_text(), Vector2(L + 285, -406),
		Vector2(280, 22), 17, TryHardsUiKit.COL_OK, false)
	stats.name = "PlayerStats"
	var edit_btn := _twin_button(vp, scale, "", Vector2(L + 545, -412), Vector2(44, 32), 24)
	edit_btn.name = "ProfileEditButton"
	edit_btn.tooltip_text = "Settings"
	edit_btn.pressed.connect(_on_settings_pressed)
	_twin_icon(scale, "res://assets/ui/icons/twin-edit.svg", Vector2(L + 545, -412), Vector2(26, 26))

	# --- Top-centre nav ---
	var nav_items := [["LOBBY", -282.0], ["STORE", -165.0], ["BATTLE PASS", -38.0],
		["EVENTS", 92.0], ["RANKED", 198.0]]
	for item in nav_items:
		var nav_name: String = item[0]
		var nav_x: float = item[1]
		var w := 150.0 if nav_name == "BATTLE PASS" else 105.0
		var nb := _twin_button(vp, scale, nav_name, Vector2(nav_x, -492), Vector2(w, 48), 30)
		nb.name = "Nav" + nav_name.replace(" ", "")
		nb.add_theme_color_override("font_color",
			Color.WHITE if nav_name == "LOBBY" else Color(0.78, 0.80, 0.84))
		nb.add_theme_color_override("font_hover_color", TWIN_ORANGE)
		match nav_name:
			"STORE", "BATTLE PASS":
				nb.pressed.connect(_on_loadout_pressed)
			"EVENTS":
				nb.pressed.connect(_pulse_missions)
			"RANKED":
				nb.pressed.connect(func() -> void:
					select_mode(LobbyMode.TRAINING)
					select_map(MapCatalog.MapId.CONTAINER_YARD)
					select_game_mode(MatchController.GameMode.DOMINATION))
		_twin_label(vp, scale, nav_name, Vector2(nav_x, -492), Vector2(w, 40), 30,
			Color.WHITE if nav_name == "LOBBY" else Color(0.80, 0.82, 0.86),
			true, HORIZONTAL_ALIGNMENT_CENTER)
	_twin_rect(scale, Vector2(-282, -464), Vector2(96, 4), TWIN_ORANGE)
	_twin_rect(scale, Vector2(-40, -464), Vector2(590, 2), Color(1, 1, 1, 0.18))

	# --- Top-right chips (XP / medals / wins) + gear/mail/menu ---
	var chips := [
		["res://assets/ui/icons/twin-coin.svg", _fmt_num(progress.total_xp if progress != null else 0), "Total XP", R - 603.0, 150.0],
		["res://assets/ui/icons/twin-gem.svg", _fmt_num(progress.total_medals() if progress != null else 0), "Medals earned", R - 449.0, 140.0],
		["res://assets/ui/icons/twin-ticket.svg", "%02d" % (progress.lifetime_wins if progress != null else 0), "Matches won", R - 320.0, 105.0],
	]
	for i in chips.size():
		var c: Array = chips[i]
		_twin_panel(scale, Vector2(c[3], -492), Vector2(c[4], 52), TWIN_GLASS2)
		_twin_icon(scale, c[0], Vector2(c[3] - c[4] / 2.0 + 28, -492), Vector2(36, 36))
		_twin_label(vp, scale, c[1], Vector2(c[3] + 6, -492), Vector2(c[4] - 62, 36), 30,
			Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
		var cb := _twin_button(vp, scale, "+", Vector2(c[3] + c[4] / 2.0 - 20, -492),
			Vector2(38, 48), 30)
		cb.name = "ChipPlus%d" % i
		cb.tooltip_text = c[2]
		cb.pressed.connect(_on_loadout_pressed if i == 0 else _pulse_missions)
		_twin_icon(scale, "res://assets/ui/icons/twin-plus.svg",
			Vector2(c[3] + c[4] / 2.0 - 20, -492), Vector2(22, 22))
	var settings_btn := TryHardsUiKit.centred_button(_menu_root, vp, scale, "",
		Vector2(R - 205, -492), Vector2(58, 58), 34, false)
	settings_btn.name = "SettingsButton"
	_set_button_icon(settings_btn, "res://assets/ui/icons/gear.svg", int(46 * scale))
	settings_btn.pressed.connect(_on_settings_pressed)
	var mail_btn := _twin_button(vp, scale, "", Vector2(R - 132, -492), Vector2(58, 58), 30)
	mail_btn.name = "MailButton"
	mail_btn.tooltip_text = "Daily missions"
	mail_btn.pressed.connect(_pulse_missions)
	_twin_icon(scale, "res://assets/ui/icons/twin-mail.svg", Vector2(R - 132, -492), Vector2(48, 48))
	var menu_btn := _twin_button(vp, scale, "", Vector2(R - 58, -492), Vector2(58, 58), 30)
	menu_btn.name = "MenuButton"
	menu_btn.tooltip_text = "Settings"
	menu_btn.pressed.connect(_on_settings_pressed)
	_twin_icon(scale, "res://assets/ui/icons/twin-menu.svg", Vector2(R - 58, -492), Vector2(44, 44))

	# --- Left mode cards ---
	var card_x := L + 228.0
	_twin_mode_card(vp, scale, "shipment", "Shipment", "5v5 • Domination",
		"res://assets/ui/lobby/thumb_shipment.jpg", Vector2(card_x, -273),
		Vector2(400, 206), "HOT", "ModeCardTraining",
		"res://assets/ui/icons/mode-domination.svg")
	_twin_icon(scale, "res://assets/ui/icons/map-container-yard.svg",
		Vector2(card_x + 168, -348), Vector2(40, 40)).name = "MapIcon0"
	_twin_mode_card(vp, scale, "drydock", "Dry Dock", "5v5 • Team Deathmatch",
		"res://assets/ui/lobby/thumb_drydock.jpg", Vector2(card_x, -68),
		Vector2(400, 183), "", "MapCard1",
		"res://assets/ui/icons/mode-tdm.svg")
	_twin_icon(scale, "res://assets/ui/icons/map-dry-dock.svg",
		Vector2(card_x + 168, -128), Vector2(40, 40)).name = "MapIcon1"
	_twin_mode_card(vp, scale, "ffa", "Free For All", "%d Bots • Container Yard" % selected_bot_count,
		"res://assets/ui/lobby/thumb_ffa.jpg", Vector2(card_x, 110),
		Vector2(400, 155), "", "ModeCardFfa",
		"res://assets/ui/icons/mode-ffa.svg")
	# MULTIPLAYER tab over the first card.
	_twin_poly(vp, scale, [Vector2(L + 28, -376), Vector2(L + 232, -376),
		Vector2(L + 196, -334), Vector2(L + 28, -334)], Color(0.02, 0.03, 0.04, 0.92))
	_twin_rect(scale, Vector2(L + 32, -355), Vector2(6, 42), TWIN_ORANGE)
	var mode_header := _twin_label(vp, scale, "MULTIPLAYER", Vector2(L + 140, -355),
		Vector2(190, 38), 32)
	mode_header.name = "ModeHeader"
	# Private Match (LAN) card.
	var priv_border := _twin_panel(scale, Vector2(card_x, 226), Vector2(400, 62),
		TWIN_GLASS, TWIN_BORDER)
	_twin_borders["private"] = priv_border
	_twin_label(vp, scale, "Private Match", Vector2(card_x - 92, 214), Vector2(200, 34), 32)
	_twin_label(vp, scale, "Create or Join", Vector2(card_x - 92, 242), Vector2(200, 28), 24,
		Color(0.75, 0.78, 0.82), false)
	var priv_btn := _twin_button(vp, scale, "Private Match\nCreate or Join",
		Vector2(card_x - 70, 226), Vector2(260, 62), 30)
	priv_btn.name = "ModeCardLan"
	_set_button_icon(priv_btn, "res://assets/ui/icons/wifi.svg", int(40 * scale))
	priv_btn.add_theme_color_override("icon_normal_color", Color(1, 1, 1, 0))
	priv_btn.pressed.connect(func() -> void: select_mode(LobbyMode.LAN))
	_mode_cards[LobbyMode.LAN] = priv_btn
	_private_plus = _twin_icon(scale, "res://assets/ui/icons/twin-plus.svg",
		Vector2(card_x + 162, 226), Vector2(34, 34))
	var host_btn := TryHardsUiKit.centred_button(_menu_root, vp, scale, "HOST",
		Vector2(card_x + 92, 226), Vector2(104, 52), 28, false)
	host_btn.name = "HostButton"
	host_btn.pressed.connect(_on_host_pressed)
	var join_btn := TryHardsUiKit.centred_button(_menu_root, vp, scale, "JOIN",
		Vector2(card_x + 172, 226), Vector2(52, 52), 24, false)
	join_btn.name = "JoinButton"
	join_btn.pressed.connect(_on_join_pressed)
	_lan_row = [host_btn, join_btn]

	# --- Right: friends (you + LAN roster) ---
	var fr_x := R - 210.0
	var fr_panel := _twin_panel(scale, Vector2(fr_x, -238), Vector2(372, 400))
	fr_panel.name = "MatchPlate"
	_twin_label(vp, scale, "FRIENDS", Vector2(fr_x - 110, -406), Vector2(150, 36), 32)
	var roster: Array = _last_lobby_players.duplicate()
	if roster.is_empty():
		roster = [{"name": local_player_name, "is_host": true}]
	_twin_label(vp, scale, "%d/%d ONLINE" % [roster.size(), LobbyUI.MAX_SLOTS],
		Vector2(fr_x - 110, -376), Vector2(150, 30), 25, TWIN_ORANGE)
	var squad_btn := _twin_button(vp, scale, "", Vector2(fr_x + 148, -392), Vector2(56, 56), 28)
	squad_btn.name = "FriendsSquadButton"
	squad_btn.tooltip_text = "Private Match"
	squad_btn.pressed.connect(func() -> void: select_mode(LobbyMode.LAN))
	_twin_icon(scale, "res://assets/ui/icons/squad.svg", Vector2(fr_x + 148, -392), Vector2(44, 44))
	for i in 4:
		var ry := -322.0 + i * 74.0
		if i > 0:
			_twin_rect(scale, Vector2(fr_x, ry - 37), Vector2(356, 1), Color(1, 1, 1, 0.10))
		if i < roster.size():
			var d: Dictionary = roster[i]
			_twin_panel(scale, Vector2(fr_x - 142, ry), Vector2(56, 56),
				Color(0.08, 0.06, 0.03, 0.9), TWIN_ORANGE if i == 0 else TWIN_BORDER, 2)
			_twin_image(scale, "res://assets/ui/lobby/thumb_operator.jpg",
				Vector2(fr_x - 142, ry), Vector2(50, 50))
			_twin_label(vp, scale, String(d.get("name", "?")), Vector2(fr_x - 18, ry - 14),
				Vector2(180, 32), 29)
			_twin_rect(scale, Vector2(fr_x - 104, ry + 16), Vector2(11, 11),
				Color(0.25, 0.95, 0.45))
			_twin_label(vp, scale, "In Lobby" + (" • Host" if bool(d.get("is_host", false)) else ""),
				Vector2(fr_x - 12, ry + 16), Vector2(190, 28), 23,
				Color(0.78, 0.81, 0.85), false)
		else:
			_twin_icon(scale, "res://assets/ui/icons/avatar.svg", Vector2(fr_x - 142, ry),
				Vector2(48, 48), Color(1, 1, 1, 0.25))
			_twin_label(vp, scale, "Open Slot", Vector2(fr_x - 18, ry - 14),
				Vector2(180, 32), 29, Color(0.55, 0.58, 0.62))
			_twin_label(vp, scale, "Invite via Private Match", Vector2(fr_x - 12, ry + 16),
				Vector2(210, 28), 23, Color(0.55, 0.58, 0.62), false)
		var chat_btn := _twin_button(vp, scale, "", Vector2(fr_x + 150, ry), Vector2(48, 52), 26)
		chat_btn.name = "FriendChat%d" % i
		chat_btn.tooltip_text = "Private Match"
		chat_btn.pressed.connect(func() -> void: select_mode(LobbyMode.LAN))
		_twin_icon(scale, "res://assets/ui/icons/twin-chat.svg", Vector2(fr_x + 150, ry),
			Vector2(34, 34), Color(1, 1, 1, 0.75))
	_twin_rect(scale, Vector2(fr_x, -72), Vector2(356, 1), Color(1, 1, 1, 0.12))
	var view_all := _twin_button(vp, scale, "VIEW ALL", Vector2(fr_x + 40, -52),
		Vector2(220, 38), 26)
	view_all.name = "FriendsViewAll"
	view_all.add_theme_color_override("font_color", Color(0.85, 0.87, 0.90))
	view_all.pressed.connect(func() -> void: select_mode(LobbyMode.LAN))

	_twin_icon(scale, "res://assets/ui/icons/twin-chevron.svg", Vector2(fr_x + 152, -52), Vector2(26, 26)).rotation = PI / 2.0

	# --- Right: daily missions (real dealt three) ---
	var mi_x := R - 272.0
	var mi_panel := _twin_panel(scale, Vector2(mi_x, 140), Vector2(496, 272))
	mi_panel.name = "MissionPlate"
	_mission_plate_ref = mi_panel
	_twin_icon(scale, "res://assets/ui/icons/twin-refresh.svg", Vector2(mi_x - 218, 30), Vector2(32, 32))
	_twin_label(vp, scale, "DAILY MISSIONS", Vector2(mi_x - 92, 30), Vector2(220, 36), 31)
	_twin_label(vp, scale, "03", Vector2(mi_x + 92, 30), Vector2(52, 36), 32,
		Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	_twin_panel(scale, Vector2(mi_x + 176, 30), Vector2(140, 42),
		Color(0.16, 0.07, 0.02, 0.9), TWIN_ORANGE, 2)
	_twin_label(vp, scale, "RESET " + _mission_reset_text(), Vector2(mi_x + 176, 30),
		Vector2(140, 34), 21, TWIN_ORANGE, true, HORIZONTAL_ALIGNMENT_CENTER)
	var missions: Array = progress.daily_missions() if progress != null else \
		TryHardsProgress.missions_for_day(TryHardsProgress.today())
	var mission_lines: Array[String] = []
	for i in mini(missions.size(), 3):
		var d: Dictionary = missions[i]
		var done := bool(d.get("done", false))
		var prog := int(d.get("progress", 0))
		var target := int(d.get("target", 1))
		mission_lines.append("%s   %s" % [String(d["name"]).to_upper(),
			"DONE" if done else "%d/%d" % [prog, target]])
		var ry := 92.0 + i * 72.0
		if i > 0:
			_twin_rect(scale, Vector2(mi_x, ry - 36), Vector2(472, 1), Color(1, 1, 1, 0.10))
		var micon := _twin_icon(scale,
			"res://assets/ui/icons/mission-check.svg" if done else
			("res://assets/ui/icons/twin-skull.svg" if i == 0 else "res://assets/ui/icons/target.svg"),
			Vector2(mi_x - 216, ry), Vector2(40, 40))
		micon.name = "MissionIcon%d" % i
		_twin_label(vp, scale, String(d["name"]), Vector2(mi_x + 6, ry - 16),
			Vector2(380, 32), 27, Color.WHITE, false)
		_twin_label(vp, scale, "%d / %d" % [prog, target], Vector2(mi_x + 196, ry - 16),
			Vector2(84, 32), 27, Color.WHITE, true, HORIZONTAL_ALIGNMENT_RIGHT)
		if done:
			_twin_label(vp, scale, "COMPLETED", Vector2(mi_x - 128, ry + 16),
				Vector2(150, 28), 24, TWIN_ORANGE)
			_twin_icon(scale, "res://assets/ui/icons/twin-check.svg",
				Vector2(mi_x + 92, ry + 16), Vector2(30, 30))
			_twin_panel(scale, Vector2(mi_x + 168, ry + 16), Vector2(104, 34),
				Color(0.20, 0.09, 0.02, 0.95), TWIN_ORANGE, 2)
			_twin_label(vp, scale, "COMPLETED", Vector2(mi_x + 168, ry + 16),
				Vector2(104, 30), 21, TWIN_ORANGE, true, HORIZONTAL_ALIGNMENT_CENTER)
			_twin_icon(scale, "res://assets/ui/icons/twin-crate.svg",
				Vector2(mi_x + 232, ry + 8), Vector2(34, 34))
		else:
			TryHardsUiKit.progress_bar(_menu_root, vp, scale, Vector2(mi_x + 24, ry + 18),
				Vector2(420, 7), float(prog) / float(maxi(target, 1)), TWIN_ORANGE)
	var mission_label := _twin_label(vp, scale, "\n".join(mission_lines),
		Vector2(mi_x, 140), Vector2(400, 90), 24)
	mission_label.name = "MissionList"
	mission_label.visible = false

	# --- Bottom tiles ---
	var tile_y := 390.0
	var tile_xs := [L + 172.0, L + 462.0, L + 752.0, L + 1042.0]
	# LOADOUT
	_twin_panel(scale, Vector2(tile_xs[0], tile_y), Vector2(272, 192), TWIN_GLASS)
	_twin_image(scale, "res://assets/ui/lobby/thumb_drydock.jpg", Vector2(tile_xs[0], tile_y - 32), Vector2(264, 124), Color(0.55, 0.55, 0.58))
	_twin_rect(scale, Vector2(tile_xs[0], tile_y + 64), Vector2(272, 64), Color(0.02, 0.03, 0.04, 0.92))
	if loadout != null:
		var sil := GunSilhouette.new(loadout.primary_kind)
		sil.name = "LoadoutSilhouette"
		sil.ink = Color(0.42, 0.45, 0.50)
		sil.set_anchors_preset(Control.PRESET_CENTER)
		sil.position = Vector2(tile_xs[0] - 126, tile_y - 84) * scale
		sil.size = Vector2(252, 104) * scale
		_menu_root.add_child(sil)
	var loadout_btn := _twin_button(vp, scale, _loadout_card_text(),
		Vector2(tile_xs[0], tile_y), Vector2(272, 192), 30)
	loadout_btn.name = "LoadoutButton"
	_set_button_icon(loadout_btn, "res://assets/ui/icons/loadout.svg", int(48 * scale))
	loadout_btn.add_theme_color_override("icon_normal_color", Color(1, 1, 1, 0))
	loadout_btn.pressed.connect(_on_loadout_pressed)
	_twin_label(vp, scale, "LOADOUT", Vector2(tile_xs[0] - 62, tile_y + 50),
		Vector2(150, 36), 32)
	var lo_primary := _twin_label(vp, scale, "Primary • " + primary_name,
		Vector2(tile_xs[0] - 42, tile_y + 80), Vector2(190, 30), 25,
		Color(0.82, 0.85, 0.89), false)
	lo_primary.name = "LoadoutPrimary"
	var lo_secondary := _twin_label(vp, scale, secondary_name,
		Vector2(tile_xs[0] + 92, tile_y + 80), Vector2(80, 30), 23,
		Color(0.65, 0.68, 0.72), false, HORIZONTAL_ALIGNMENT_RIGHT)
	lo_secondary.name = "LoadoutSecondary"
	# GUNSMITH
	_twin_panel(scale, Vector2(tile_xs[1], tile_y), Vector2(272, 192), TWIN_GLASS)
	_twin_image(scale, "res://assets/ui/lobby/thumb_shipment.jpg", Vector2(tile_xs[1], tile_y - 32), Vector2(264, 124), Color(0.55, 0.55, 0.58))
	_twin_rect(scale, Vector2(tile_xs[1], tile_y + 64), Vector2(272, 64), Color(0.02, 0.03, 0.04, 0.92))
	if loadout != null:
		var sil2 := GunSilhouette.new(loadout.primary_kind)
		sil2.name = "GunsmithSilhouette"
		sil2.ink = Color(0.42, 0.45, 0.50)
		sil2.set_anchors_preset(Control.PRESET_CENTER)
		sil2.position = Vector2(tile_xs[1] - 126, tile_y - 84) * scale
		sil2.size = Vector2(252, 104) * scale
		_menu_root.add_child(sil2)
	var gunsmith_btn := _twin_button(vp, scale, "GUNSMITH", Vector2(tile_xs[1], tile_y),
		Vector2(272, 192), 30)
	gunsmith_btn.name = "GunsmithButton"
	gunsmith_btn.pressed.connect(_on_loadout_pressed)
	_twin_label(vp, scale, "GUNSMITH", Vector2(tile_xs[1] - 62, tile_y + 50),
		Vector2(150, 36), 32)
	var weapon_level := progress.weapon_level(loadout.primary_kind) \
		if progress != null and loadout != null else 1
	_twin_label(vp, scale, "Attachments • Level %d" % weapon_level,
		Vector2(tile_xs[1] - 28, tile_y + 80), Vector2(220, 30), 25,
		Color(0.82, 0.85, 0.89), false)
	_twin_icon(scale, "res://assets/ui/icons/twin-wrench.svg",
		Vector2(tile_xs[1] + 104, tile_y + 64), Vector2(38, 38))
	# OPERATOR
	var op_panel := _twin_panel(scale, Vector2(tile_xs[2], tile_y), Vector2(272, 192), TWIN_GLASS)
	op_panel.name = "OperatorPlate"
	_twin_image(scale, "res://assets/ui/lobby/thumb_operator.jpg",
		Vector2(tile_xs[2], tile_y - 32), Vector2(264, 124))
	_twin_rect(scale, Vector2(tile_xs[2], tile_y + 64), Vector2(272, 64), Color(0.02, 0.03, 0.04, 0.94))
	var operator_btn := _twin_button(vp, scale, "OPERATOR", Vector2(tile_xs[2], tile_y),
		Vector2(272, 192), 30)
	operator_btn.name = "OperatorButton"
	operator_btn.pressed.connect(_on_loadout_pressed)
	_twin_label(vp, scale, "OPERATOR", Vector2(tile_xs[2] - 58, tile_y + 50),
		Vector2(160, 36), 32)
	var op_label := _twin_label(vp, scale, "%s • %s" % [title, primary_name],
		Vector2(tile_xs[2] - 38, tile_y + 80), Vector2(200, 30), 25,
		Color(0.82, 0.85, 0.89), false)
	op_label.name = "OperatorSummary"
	_twin_icon(scale, "res://assets/ui/icons/avatar.svg",
		Vector2(tile_xs[2] + 104, tile_y + 64), Vector2(40, 40))
	# PROGRESS (level/XP — no battle pass exists)
	_twin_panel(scale, Vector2(tile_xs[3], tile_y), Vector2(272, 192), TWIN_GLASS)
	_twin_image(scale, "res://assets/ui/lobby/thumb_progress.jpg",
		Vector2(tile_xs[3], tile_y - 32), Vector2(264, 124))
	_twin_rect(scale, Vector2(tile_xs[3], tile_y + 64), Vector2(272, 64), Color(0.02, 0.03, 0.04, 0.94))
	var progress_btn := _twin_button(vp, scale, "PROGRESS", Vector2(tile_xs[3], tile_y),
		Vector2(272, 192), 30)
	progress_btn.name = "ProgressButton"
	progress_btn.pressed.connect(_on_loadout_pressed)
	_twin_label(vp, scale, "PROGRESS", Vector2(tile_xs[3] - 58, tile_y + 50),
		Vector2(160, 36), 32, TWIN_ORANGE)
	_twin_label(vp, scale, "Level %d / %d" % [level, TryHardsProgress.MAX_LEVEL],
		Vector2(tile_xs[3] - 72, tile_y + 80), Vector2(130, 30), 25,
		Color(0.82, 0.85, 0.89), false)
	TryHardsUiKit.progress_bar(_menu_root, vp, scale, Vector2(tile_xs[3] + 42, tile_y + 80),
		Vector2(92, 8), xp_ratio, TWIN_ORANGE)
	_twin_panel(scale, Vector2(tile_xs[3] + 104, tile_y + 52), Vector2(52, 58),
		Color(0.16, 0.07, 0.02, 0.95), TWIN_ORANGE, 2)
	_twin_label(vp, scale, "LV\n%d" % level, Vector2(tile_xs[3] + 104, tile_y + 52),
		Vector2(52, 54), 24, TWIN_ORANGE, true, HORIZONTAL_ALIGNMENT_CENTER)

	# --- DEPLOY (cut-corner orange polygon) ---
	var dep_x := R - 272.0
	var dep_y := 378.0
	_twin_poly(vp, scale, [Vector2(dep_x - 248, dep_y - 58), Vector2(dep_x - 218, dep_y - 88),
		Vector2(dep_x + 248, dep_y - 88), Vector2(dep_x + 248, dep_y + 58),
		Vector2(dep_x + 218, dep_y + 88), Vector2(dep_x - 248, dep_y + 88)],
		Color(1.0, 0.42, 0.04, 0.98))
	for i in 3:
		_twin_poly(vp, scale, [Vector2(dep_x - 248 + i * 22, dep_y + 88),
			Vector2(dep_x - 196 + i * 22, dep_y - 88),
			Vector2(dep_x - 182 + i * 22, dep_y - 88),
			Vector2(dep_x - 234 + i * 22, dep_y + 88)], Color(0.55, 0.16, 0.0, 0.55))
		_twin_poly(vp, scale, [Vector2(dep_x + 182 - i * 22, dep_y + 88),
			Vector2(dep_x + 234 - i * 22, dep_y - 88),
			Vector2(dep_x + 248 - i * 22, dep_y - 88),
			Vector2(dep_x + 196 - i * 22, dep_y + 88)], Color(0.55, 0.16, 0.0, 0.55))
	_summary_label = _twin_label(vp, scale, "", Vector2(dep_x, dep_y - 56),
		Vector2(440, 34), 27, Color(0.16, 0.05, 0.0), true, HORIZONTAL_ALIGNMENT_CENTER)
	_summary_label.name = "MatchSummary"
	_deploy_label = _twin_label(vp, scale, "DEPLOY", Vector2(dep_x - 24, dep_y + 2),
		Vector2(380, 84), 92, Color(0.10, 0.03, 0.0), true, HORIZONTAL_ALIGNMENT_CENTER)
	_deploy_label.name = "DeployLabel"
	_deploy_sub = _twin_label(vp, scale, "", Vector2(dep_x - 24, dep_y + 60),
		Vector2(400, 34), 29, Color(0.16, 0.05, 0.0), true, HORIZONTAL_ALIGNMENT_CENTER)
	_deploy_sub.name = "DeploySub"
	var chev := _twin_icon(scale, "res://assets/ui/icons/chevrons.svg",
		Vector2(dep_x + 196, dep_y + 2), Vector2(64, 64), Color(0.12, 0.04, 0.0))
	chev.name = "DeployChevrons"
	_match_icon = _twin_icon(scale, _game_mode_icon_path(selected_game_mode),
		Vector2(dep_x + 196, dep_y + 60), Vector2(36, 36), Color(0.12, 0.04, 0.0, 0.8))
	_match_icon.name = "MatchModeIcon"
	_deploy_btn = _twin_button(vp, scale, "DEPLOY", Vector2(dep_x, dep_y),
		Vector2(496, 176), 84)
	_deploy_btn.name = "PlayButton"
	_set_button_icon(_deploy_btn, "res://assets/ui/icons/play.svg", int(64 * scale))
	_deploy_btn.add_theme_color_override("icon_normal_color", Color(1, 1, 1, 0))
	_deploy_btn.pressed.connect(_on_deploy_pressed)

	# --- Bottom strip: game-mode chips, squad, chat, version ---
	_twin_rect(scale, Vector2(0, 514), Vector2(half_w * 2 + 40, 54), Color(0.02, 0.03, 0.04, 0.88))
	var gm_items := [[MatchController.GameMode.FFA, "FFA", "GameModeFfa"],
		[MatchController.GameMode.TDM, "TDM", "GameModeTdm"],
		[MatchController.GameMode.KILL_CONFIRMED, "KILL CONF.", "GameModeKillConfirmed"],
		[MatchController.GameMode.HARDPOINT, "HARDPOINT", "GameModeHardpoint"],
		[MatchController.GameMode.DOMINATION, "DOMINATION", "GameModeDomination"],
		[MatchController.GameMode.GUN_GAME, "GUN GAME", "GameModeGunGame"]]
	for i in gm_items.size():
		var gm: Array = gm_items[i]
		_game_mode_button(vp, scale, gm[0], gm[1], gm[2],
			Vector2(L + 92.0 + i * 128.0, 514), _game_mode_icon_path(gm[0]))
	_hardpoint_info = _twin_label(vp, scale, "", Vector2(-80, -428),
		Vector2(560, 30), 23, TryHardsUiKit.COL_OK, true, HORIZONTAL_ALIGNMENT_CENTER)
	_hardpoint_info.name = "HardpointInfo"
	# Squad + bot stepper.
	_twin_label(vp, scale, "SQUAD", Vector2(R - 618, 504), Vector2(90, 30), 27)
	_twin_label(vp, scale, "%d/%d" % [roster.size(), LobbyUI.MAX_SLOTS],
		Vector2(R - 618, 528), Vector2(90, 26), 23, Color(0.78, 0.81, 0.85),
		false, HORIZONTAL_ALIGNMENT_CENTER)
	for i in 4:
		_twin_icon(scale, "res://assets/ui/icons/avatar.svg",
			Vector2(R - 540 + i * 34, 514), Vector2(32, 32),
			TWIN_ORANGE if i == 0 else Color(1, 1, 1, 0.45))
	var bots_label := _twin_label(vp, scale, "BOTS", Vector2(R - 372, 514),
		Vector2(64, 32), 25, Color(0.82, 0.85, 0.89), true, HORIZONTAL_ALIGNMENT_CENTER)
	bots_label.name = "BotCountLabel"
	_bot_count_minus = TryHardsUiKit.centred_button(_menu_root, vp, scale, "-",
		Vector2(R - 322, 514), Vector2(42, 44), 32, false)
	_bot_count_minus.name = "BotCountMinus"
	_bot_count_minus.pressed.connect(func() -> void: set_bot_count(selected_bot_count - 1))
	_bot_count_value = _twin_label(vp, scale, str(selected_bot_count),
		Vector2(R - 282, 514), Vector2(40, 36), 32, Color.WHITE, true,
		HORIZONTAL_ALIGNMENT_CENTER)
	_bot_count_value.name = "BotCountValue"
	_bot_count_plus = TryHardsUiKit.centred_button(_menu_root, vp, scale, "+",
		Vector2(R - 242, 514), Vector2(42, 44), 32, false)
	_bot_count_plus.name = "BotCountPlus"
	_bot_count_plus.pressed.connect(func() -> void: set_bot_count(selected_bot_count + 1))
	_bot_count_row = [bots_label, _bot_count_minus, _bot_count_value, _bot_count_plus]
	var mic_btn := _twin_button(vp, scale, "", Vector2(R - 248, 514), Vector2(44, 48), 26)
	mic_btn.name = "MicButton"
	mic_btn.tooltip_text = "Audio settings"
	mic_btn.pressed.connect(_on_settings_pressed)
	_twin_icon(scale, "res://assets/ui/icons/twin-mic.svg", Vector2(R - 248, 514), Vector2(34, 34))
	_twin_panel(scale, Vector2(R - 150, 514), Vector2(150, 46), TWIN_GLASS2)
	var chat_btn := _twin_button(vp, scale, "Tap to Chat", Vector2(R - 150, 514),
		Vector2(150, 46), 24)
	chat_btn.name = "ChatButton"
	chat_btn.tooltip_text = "Private Match lobby"
	chat_btn.pressed.connect(func() -> void: select_mode(LobbyMode.LAN))
	_twin_icon(scale, "res://assets/ui/icons/twin-chat.svg", Vector2(R - 202, 514), Vector2(28, 28))
	_twin_label(vp, scale, "Tap to Chat", Vector2(R - 132, 514), Vector2(110, 32), 24,
		Color(0.85, 0.87, 0.90), false)
	var spk_btn := _twin_button(vp, scale, "", Vector2(R - 38, 514), Vector2(48, 48), 26)
	spk_btn.name = "SpeakerButton"
	spk_btn.pressed.connect(_on_settings_pressed)
	_twin_icon(scale, "res://assets/ui/icons/twin-speaker.svg", Vector2(R - 38, 514), Vector2(36, 36))
	var version_text := "v" + str(ProjectSettings.get_setting("application/config/version", ""))
	var version := _twin_label(vp, scale, version_text, Vector2(R - 150, 476),
		Vector2(120, 26), 22, Color(0.70, 0.73, 0.77), false, HORIZONTAL_ALIGNMENT_RIGHT)
	version.name = "VersionLabel"
	_refresh_lobby_mode()

func _twin_mode_card(vp: Viewport, scale: float, card_id: String, title: String,
		sub: String, thumb: String, pos: Vector2, size: Vector2, badge: String,
		btn_name: String, icon_path: String) -> void:
	var border := _twin_panel(scale, pos, size, TWIN_GLASS, TWIN_BORDER)
	_twin_borders[card_id] = border
	_twin_image(scale, thumb, pos, size - Vector2(6, 6))
	_twin_rect(scale, pos + Vector2(0, size.y / 2.0 - 44), Vector2(size.x - 6, 88),
		Color(0.01, 0.02, 0.03, 0.72))
	_twin_rect(scale, pos + Vector2(-size.x / 2.0 + 3, 0), Vector2(6, size.y - 6), TWIN_ORANGE)
	_twin_label(vp, scale, title, pos + Vector2(-size.x / 2.0 + 134, size.y / 2.0 - 62),
		Vector2(220, 52), 50)
	var sub_lbl := _twin_label(vp, scale, sub, pos + Vector2(-size.x / 2.0 + 144, size.y / 2.0 - 24),
		Vector2(240, 34), 27, Color(0.86, 0.88, 0.91), false)
	if card_id == "ffa":
		_twin_ffa_sub = sub_lbl
	if badge != "":
		_twin_panel(scale, pos + Vector2(52, size.y / 2.0 - 24), Vector2(62, 34),
			Color(0.85, 0.32, 0.02, 0.98), TWIN_ORANGE, 1)
		_twin_label(vp, scale, badge, pos + Vector2(52, size.y / 2.0 - 24),
			Vector2(62, 32), 25, Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	_twin_icon(scale, "res://assets/ui/icons/twin-chevron.svg",
		pos + Vector2(size.x / 2.0 - 30, size.y / 2.0 - 42), Vector2(34, 34))
	var btn := _twin_button(vp, scale, title + "\n" + sub, pos, size, 34)
	btn.name = btn_name
	_set_button_icon(btn, icon_path, int(52 * scale))
	btn.add_theme_color_override("icon_normal_color", Color(1, 1, 1, 0))
	match card_id:
		"shipment":
			_mode_cards[LobbyMode.TRAINING] = btn
			_map_cards[MapCatalog.MapId.CONTAINER_YARD] = btn
			btn.pressed.connect(func() -> void:
				select_mode(LobbyMode.TRAINING)
				select_map(MapCatalog.MapId.CONTAINER_YARD)
				select_game_mode(MatchController.GameMode.DOMINATION))
		"drydock":
			_map_cards[MapCatalog.MapId.DRY_DOCK] = btn
			btn.pressed.connect(func() -> void:
				select_mode(LobbyMode.TRAINING)
				select_map(MapCatalog.MapId.DRY_DOCK)
				select_game_mode(MatchController.GameMode.TDM))
		"ffa":
			btn.pressed.connect(func() -> void:
				select_mode(LobbyMode.TRAINING)
				select_game_mode(MatchController.GameMode.FFA))

func _mission_reset_text() -> String:
	var now := Time.get_datetime_dict_from_system()
	var left := 86400 - (int(now.hour) * 3600 + int(now.minute) * 60 + int(now.second))
	return "%02d:%02d:%02d" % [left / 3600, (left % 3600) / 60, left % 60]

func _pulse_missions() -> void:
	AudioManager.play_ui_click()
	if _mission_plate_ref != null and is_instance_valid(_mission_plate_ref):
		var tw := create_tween()
		_mission_plate_ref.modulate = Color(1.6, 1.25, 1.0)
		tw.tween_property(_mission_plate_ref, "modulate", Color.WHITE, 0.7)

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
	var btn := TryHardsUiKit.centred_button(_menu_root, vp, scale, text, pos, Vector2(120, 44), 21, false)
	btn.name = node_name
	_set_button_icon(btn, icon_path, int(30 * scale))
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
	# Twin card selection: orange border on the card matching the
	# queued map+mode (Private Match when LAN).
	var sel_card := ""
	if selected_mode == LobbyMode.LAN:
		sel_card = "private"
	elif selected_game_mode == MatchController.GameMode.DOMINATION \
			and selected_map == MapCatalog.MapId.CONTAINER_YARD:
		sel_card = "shipment"
	elif selected_game_mode == MatchController.GameMode.TDM \
			and selected_map == MapCatalog.MapId.DRY_DOCK:
		sel_card = "drydock"
	elif selected_game_mode == MatchController.GameMode.FFA:
		sel_card = "ffa"
	for card_id in _twin_borders:
		var border: Panel = _twin_borders[card_id]
		if border == null or not is_instance_valid(border):
			continue
		var st := StyleBoxFlat.new()
		st.bg_color = TWIN_GLASS
		st.set_corner_radius_all(2)
		st.set_border_width_all(3 if card_id == sel_card else 2)
		st.border_color = TWIN_ORANGE if card_id == sel_card else TWIN_BORDER
		border.add_theme_stylebox_override("panel", st)
	if _private_plus != null and is_instance_valid(_private_plus):
		_private_plus.visible = selected_mode != LobbyMode.LAN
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
		_hardpoint_info.visible = false # twin: info rides DEPLOY sub, no extra line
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
	if _deploy_label != null and is_instance_valid(_deploy_label):
		_deploy_label.text = "DEPLOY" if selected_mode == LobbyMode.TRAINING else "HOST"
	var card_map_name := "SHIPMENT" if selected_map == MapCatalog.MapId.CONTAINER_YARD else map_name
	if _summary_label != null:
		_summary_label.text = "MULTIPLAYER — TRAINING" if selected_mode == LobbyMode.TRAINING else "PRIVATE MATCH — LAN"
	if _deploy_sub != null:
		_deploy_sub.text = "%s • %s %s" % [card_map_name,
			"5V5" if team_mode else "%d BOTS" % selected_bot_count, game_mode_name]
		if selected_mode == LobbyMode.LAN:
			_deploy_sub.text = "LAN • " + _deploy_sub.text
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
	if _bot_count_value != null and is_instance_valid(_bot_count_value):
		_bot_count_value.text = str(selected_bot_count)
	if _bot_count_minus != null and is_instance_valid(_bot_count_minus):
		_bot_count_minus.disabled = selected_bot_count <= BOT_COUNT_MIN
	if _bot_count_plus != null and is_instance_valid(_bot_count_plus):
		_bot_count_plus.disabled = selected_bot_count >= BOT_COUNT_MAX
	if _twin_ffa_sub != null and is_instance_valid(_twin_ffa_sub):
		_twin_ffa_sub.text = "%d Bots • Container Yard" % selected_bot_count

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

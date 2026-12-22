## SettingsPanel — Depth 2 + UI stream + Feel stream: the settings UI,
## built in code like the menu. A full-screen overlay (same industrial
## colours as the menu) with: look-sensitivity + hip-FOV + VOLUME
## sliders, Graphics LOW/MED/HIGH buttons, Frame Rate 30/60 buttons,
## and CLOSE (saves). The panel edits the TryHardsSettings object and
## calls `on_changed` after every edit, so main.gd can apply + save
## immediately — the player sees the change without leaving the menu.
## Volume applies itself (TryHardsSettings.apply_volume) and persists
## in user://settings.cfg, so it survives a restart. Layout is built
## from the LIVE viewport size (scale = height / 1080) and rebuilt on
## size_changed — the old fixed-pixel layout put CLOSE off-screen on
## a 720p phone.
## Feel stream (gap #8): tabbed pages. MAIN keeps the original
## controls plus feel toggles (damage numbers, aim assist, adaptive
## quality). SENS has the per-scope sensitivity sliders (Standard,
## Red Dot, ADS, Tactical, Sniper, 3x/4x/6x/8x) + camera/firing.
## GYRO has the gyro mode + global + per-scope gyro sensitivity.
## GFX has shadow distance + animation rate. The panel only edits
## data; the apply step in main/viewmodel/combat lands after the
## prototype is verified.
## CUT HINT: delete this file + scripts/settings.gd, the SETTINGS
## button in menu_controller._build_menu, main._apply_settings() +
## main._adaptive_quality(), and the look_sensitivity / hip_fov_override
## hooks (their defaults preserve the old behaviour exactly).
class_name SettingsPanel
extends CanvasLayer

const COL_BG := Color(0.05, 0.07, 0.09, 1.0) # Fully opaque — the menu ghosted through the panel and made it look like a translucent overlay, not a screen of its own.
const COL_INK := Color(0.92, 0.93, 0.90)
const COL_ACCENT := Color(0.0, 0.85, 1.0) # flagship cyan (2026-12-22 refs)
const DISPLAY_FONT := preload("res://fonts/JetBrainsMono-Bold.ttf") # share-code field only; UI type is Barlow via UiKit
const PAGE_TITLES := ["GENERAL", "SENSITIVITY", "GYROSCOPE", "GRAPHICS", "CONTROLS", "PROFILES", "HUD + CROSSHAIR", "AUDIO", "TELEMETRY LOG"]
const PAGE_SUBS := ["LOOK · VOLUME · QUALITY · FEEL", "PER-SCOPE AIM SPEED", "TILT AIM, PER SCOPE", "RENDER + EFFECTS DETAIL", "BUTTON MODES + ASSISTS", "SLOTS + SHARE CODES", "CROSSHAIR + HITMARKER", "MASTER + BUS LEVELS", "LOCAL ONLY · NO UPLOAD"]

const PAGE_MAIN := 0
const PAGE_SENS := 1
const PAGE_GYRO := 2
const PAGE_GFX := 3
const PAGE_CTRL := 4
const PAGE_PROFILE := 5
const PAGE_HUD := 6 # Phase 8 crosshair/hitmarker/damage numbers
const PAGE_AUDIO := 7 # Phase 8 music/SFX/voice/footstep split
const PAGE_LOG := 8 # Phase 9 local telemetry/crash log view + clear
const PAGE_NAMES := ["MAIN", "SENS", "GYRO", "GFX", "CTRL", "PROFILES", "HUD", "AUDIO", "LOG"]

var settings: TryHardsSettings
var on_changed: Callable

var _page := PAGE_MAIN
var _shell: Control # backdrop + rail chrome (freed with _root)
var _root: Control # page content, offset right of the tab rail
var _sens_slider: HSlider
var _sens_label: Label
var _fov_slider: HSlider
var _fov_label: Label
var _vol_slider: HSlider
var _vol_label: Label
var _gfx_buttons: Array[Button] = []
var _fps_buttons: Array[Button] = []
var _tab_buttons: Array[Button] = []
var _toggle_buttons: Dictionary = {} # key -> Button (damage_numbers, aim_assist, adaptive_quality)
var _scope_labels: Dictionary = {} # scope key -> Label
var _scope_sliders: Dictionary = {} # scope key -> HSlider
var _cam_label: Label
var _cam_slider: HSlider
var _fire_label: Label
var _fire_slider: HSlider
var _gyro_mode_buttons: Array[Button] = []
var _gyro_slider: HSlider
var _gyro_label: Label
var _gyro_scope_labels: Dictionary = {}
var _gyro_scope_sliders: Dictionary = {}
var _shadow_label: Label
var _anim_slider: HSlider
var _anim_label: Label
var _assist_labels: Dictionary = {} # key -> Label (magnet/slowdown/snap)
var _assist_sliders: Dictionary = {} # key -> HSlider
var _ctrl_buttons: Dictionary = {} # CTRL page key -> cycle Button
var _ctrl_sliders: Dictionary = {} # CTRL page key -> HSlider
var _ctrl_labels: Dictionary = {} # CTRL page key -> Label
var _audio_labels: Dictionary = {} # AUDIO page key -> Label
var _hud_labels: Dictionary = {} # HUD page key -> Label
var _hud_buttons: Dictionary = {} # HUD page key -> cycle Button
var _hud_preview: Hitmarker # live crosshair preview on the HUD page
var _render_label: Label
var _render_slider: HSlider
var _render_mode_button: Button
var _effects_buttons: Array[Button] = []
var _share_field: LineEdit
var _profile_status: Label
var _slot_labels: Array[Label] = []
var _curve_button: Button
var _curve_strength_label: Label
var _ads_sync_button: Button
var _gyro_dz_label: Label
var _calibrate_button: Button
var _log_label: Label # LOG page tail view
var _log_status: Label
var _vert_label: Label
var _invert_y_button: Button
var _gyro_invert_buttons: Array[Button] = []
var _brightness_label: Label
var _reset_button: Button
var _reset_armed := false # two-tap confirm for factory reset
var _weapon_fov_label: Label # BO6 wave 3 SENS page
var _preset_buttons: Array[Button] = [] # BO6 wave 3 PROFILES page

func setup(p_settings: TryHardsSettings, p_on_changed: Callable) -> void:
	settings = p_settings
	on_changed = p_on_changed
	# The panel must work while the tree is paused (it opens from the
	# pause menu mid-match), so it processes always.
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	visible = false
	_build()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_size_changed)

func _on_viewport_size_changed() -> void:
	if visible:
		_build()

func _build() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
		_gfx_buttons.clear()
		_fps_buttons.clear()
		_tab_buttons.clear()
		_toggle_buttons.clear()
		_scope_labels.clear()
		_scope_sliders.clear()
		_gyro_mode_buttons.clear()
		_gyro_scope_labels.clear()
		_gyro_scope_sliders.clear()
		_assist_labels.clear()
		_assist_sliders.clear()
		_ctrl_buttons.clear()
		_ctrl_sliders.clear()
		_ctrl_labels.clear()
		_audio_labels.clear()
		_hud_labels.clear()
		_hud_buttons.clear()
		_effects_buttons.clear()
		_hud_preview = null
		_slot_labels.clear()
		_share_field = null
		_profile_status = null
		_log_label = null
		_log_status = null
		_gyro_invert_buttons.clear()
		_reset_button = null
		_reset_armed = false
		_weapon_fov_label = null
		_preset_buttons.clear()
	var vp := get_viewport()
	var scale := TryHardsUiKit.scale_factor(vp)
	var half_w := TryHardsUiKit.half_width(vp, scale)
	if _shell != null:
		_shell.queue_free()
	_shell = Control.new()
	_shell.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_shell)
	# Flagship skin (2026-12-22, refs first): gunmetal-glass card
	# edge to edge, left tab rail, page content right of the rail.
	# Page builders keep their proven centre-relative layout; the
	# content root is shifted + scaled to sit inside the card.
	UiFlagship.backdrop(_shell, scale, 1.0)
	UiFlagship.glass(_shell, scale, Vector2(0, 0),
		Vector2(half_w * 2.0 - 72.0, 1008), false, true)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.position = Vector2(168, -8) * scale
	_root.pivot_offset = vp.get_visible_rect().size / 2.0
	_root.scale = Vector2.ONE * 0.92
	_shell.add_child(_root)
	_build_tabs(vp, scale, half_w)
	match _page:
		PAGE_MAIN:
			_build_main(vp, scale)
		PAGE_SENS:
			_build_sens(vp, scale)
		PAGE_GYRO:
			_build_gyro(vp, scale)
		PAGE_GFX:
			_build_gfx(vp, scale)
		PAGE_CTRL:
			_build_ctrl(vp, scale)
		PAGE_PROFILE:
			_build_profile(vp, scale)
		PAGE_HUD:
			_build_hud(vp, scale)
		PAGE_AUDIO:
			_build_audio(vp, scale)
		PAGE_LOG:
			_build_log(vp, scale)
	# Flagship re-skin of everything the page builder just made
	# (buttons/sliders/panels/labels); layout + logic untouched.
	UiFlagship.restyle(_root)

## Page tabs: flagship left rail (2026-12-22 refs) — SETTINGS
## header, one row per page with a two-letter code chip, selected
## row lit cyan with a spine. Always visible, any page.
func _build_tabs(vp: Viewport, scale: float, half_w: float) -> void:
	var rail_x := -half_w + 36.0 + 150.0 # rail centre (300 wide)
	UiFlagship.glass(_shell, scale, Vector2(rail_x, 0), Vector2(300, 1008), false)
	UiFlagship.header(_shell, vp, scale, Vector2(rail_x - 118, -418),
		"SETTINGS", "TRY HARDS // SYSTEM", 52)
	UiFlagship.hairline(_shell, scale, Vector2(rail_x, -348), 252)
	var codes := ["GN", "SN", "GY", "GX", "CT", "PR", "HD", "AU", "LG"]
	for i in PAGE_NAMES.size():
		var page := i
		var y := -296.0 + i * 76.0
		var b := TryHardsUiKit.centred_button(_shell, vp, scale,
			"   %s    %s" % [codes[i], PAGE_NAMES[i]],
			Vector2(rail_x, y), Vector2(268, 64), 27, false)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void: _set_page(page))
		_tab_buttons.append(b)
		_set_selected(b, _page == i)
		if _page == i:
			UiFlagship.accent_bar_cyan(_shell, scale, Vector2(rail_x - 137, y), Vector2(6, 64))
	# Rail footer: what page you are on, in full words.
	UiFlagship.hairline(_shell, scale, Vector2(rail_x, 396), 252)
	var foot := TryHardsUiKit.centred_label(_shell, vp, scale, PAGE_TITLES[_page],
		Vector2(rail_x, 428), Vector2(268, 36), 26, UiFlagship.CYAN, true)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub := TryHardsUiKit.centred_label(_shell, vp, scale, PAGE_SUBS[_page],
		Vector2(rail_x, 462), Vector2(284, 30), 18, UiFlagship.MUTE, false)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _set_page(page: int) -> void:
	_page = page
	_build()

## Compact slider row: label on the left, slider on the right, one
## line high (48 ref px). Used by the SENS / GYRO pages, which have
## too many sliders for the main page's label-above-slider layout.
func _compact_row(vp: Viewport, scale: float, label_text: String, y: float, min_v: float, max_v: float, step: float, value: float) -> Dictionary:
	var label := TryHardsUiKit.centred_label(_root, vp, scale, label_text, Vector2(-300, y), Vector2(380, 36), 28)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	UiFlagship.hairline(_root, scale, Vector2(0, y + 21), 980, Color(0.35, 0.55, 0.65, 0.16))
	var slider := TryHardsUiKit.slider(_root, vp, scale, Vector2(200, y), Vector2(560, 36), min_v, max_v, step, value)
	return {"label": label, "slider": slider}

func _build_main(vp: Viewport, scale: float) -> void:
	TryHardsUiKit.centred_label(_root, vp, scale, "GENERAL", Vector2(0, -330), Vector2(600, 56), 56)
	_sens_label = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(0, -262), Vector2(800, 40), 32)
	_sens_slider = TryHardsUiKit.slider(_root, vp, scale, Vector2(0, -216), Vector2(1020, 40), 0.5, 2.0, 0.01, settings.look_sensitivity) # fine step: CODM-grade precision
	_sens_slider.value_changed.connect(_on_sens_changed)
	_fov_label = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(0, -170), Vector2(800, 40), 32)
	_fov_slider = TryHardsUiKit.slider(_root, vp, scale, Vector2(0, -124), Vector2(1020, 40), TryHardsSettings.HIP_FOV_MIN, TryHardsSettings.HIP_FOV_MAX, 1.0, settings.hip_fov)
	_fov_slider.value_changed.connect(_on_fov_changed)
	_vol_label = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(0, -78), Vector2(800, 40), 32)
	_vol_slider = TryHardsUiKit.slider(_root, vp, scale, Vector2(0, -32), Vector2(1020, 40), 0.0, 1.0, 0.05, settings.volume)
	_vol_slider.value_changed.connect(_on_vol_changed)
	_refresh_labels()

	TryHardsUiKit.centred_label(_root, vp, scale, "GRAPHICS", Vector2(0, 14), Vector2(800, 40), 32)
	var gfx_names := ["LOW", "MED", "HIGH"]
	for i in 3:
		var b := TryHardsUiKit.centred_button(_root, vp, scale, gfx_names[i], Vector2(-340 + i * 340, 74), Vector2(310, 70), 32, false)
		var level := i
		b.pressed.connect(func() -> void: _on_graphics_pressed(level))
		_gfx_buttons.append(b)
	TryHardsUiKit.centred_label(_root, vp, scale, "FRAME RATE (90/120 NEED A 90/120Hz SCREEN)", Vector2(0, 134), Vector2(1000, 40), 28)
	for i in TryHardsSettings.FRAME_RATES.size():
		var fps: int = TryHardsSettings.FRAME_RATES[i]
		var b := TryHardsUiKit.centred_button(_root, vp, scale, "%d FPS" % fps, Vector2(-440 + i * 220, 194), Vector2(205, 70), 28, false)
		b.pressed.connect(func() -> void: _on_fps_pressed(fps))
		_fps_buttons.append(b)
	_refresh_buttons()

	# Feel toggles (gap #8): damage numbers, aim assist, adaptive
	# quality — one row of three toggle buttons. The apply step lands
	# after the prototype; the toggles only edit + persist the data.
	_add_toggle(vp, scale, "damage_numbers", "DMG NUMBERS", Vector2(-480, 264))
	_add_toggle(vp, scale, "aim_assist_tier", "ASSIST", Vector2(-160, 264))
	_add_toggle(vp, scale, "adaptive_quality", "ADAPTIVE Q", Vector2(160, 264))
	_add_toggle(vp, scale, "perf_overlay", "PERF OVERLAY", Vector2(480, 264))
	# Blood Strike hit-feel toggles (Patrick 2026-12-20).
	_add_toggle(vp, scale, "damage_accumulated", "DMG STACK", Vector2(-480, 328))
	_add_toggle(vp, scale, "haptics", "HAPTICS", Vector2(-160, 328))
	_add_toggle(vp, scale, "health_mode", "HEALTH", Vector2(160, 328))
	_add_toggle(vp, scale, "ads_fov_sync_main", "ADS FOV SYNC", Vector2(480, 328))
	_refresh_toggles()

	# Feel stream: HUD layout editing lives in TouchUI (drag to move,
	# wheel to resize, DONE saves). This button closes the panel and
	# hands the player to it; it does nothing in the menu, where the
	# HUD is hidden. CLOSE moves down to make room.
	var hud_btn := TryHardsUiKit.centred_button(_root, vp, scale, "EDIT HUD LAYOUT", Vector2(-230, 396), Vector2(400, 56), 26, false)
	hud_btn.pressed.connect(_on_edit_hud_pressed)

	var close := TryHardsUiKit.centred_button(_root, vp, scale, "CLOSE", Vector2(230, 396), Vector2(300, 80), 44)
	close.pressed.connect(_on_close_pressed)

func _add_toggle(vp: Viewport, scale: float, key: String, text: String, ref_pos: Vector2) -> void:
	var b := TryHardsUiKit.centred_button(_root, vp, scale, text, ref_pos, Vector2(290, 56), 24, false)
	b.pressed.connect(func() -> void: _on_toggle_pressed(key))
	_toggle_buttons[key] = b

func _on_toggle_pressed(key: String) -> void:
	match key:
		"damage_numbers":
			settings.set_damage_number_style(
				TryHardsSettings.DMG_OFF if settings.damage_numbers
				else TryHardsSettings.DMG_ACCUMULATED)
		"aim_assist_tier":
			# Cycle BEGINNER -> EXPERT -> OFF (preset values apply).
			settings.apply_assist_tier((settings.aim_assist_tier + 1) % 3)
			_refresh_assist_labels()
		"damage_accumulated":
			settings.set_damage_number_style(
				TryHardsSettings.DMG_CLASSIC if settings.damage_accumulated
				else TryHardsSettings.DMG_ACCUMULATED)
		"haptics":
			settings.haptics = not settings.haptics
		"adaptive_quality":
			settings.adaptive_quality = not settings.adaptive_quality
		"sprint_assist":
			settings.sprint_assist = not settings.sprint_assist
		"mantle_assist":
			settings.mantle_assist = not settings.mantle_assist
		"crouch_assist":
			settings.crouch_assist = not settings.crouch_assist
		"corner_slice":
			settings.corner_slice = not settings.corner_slice
		"perf_overlay":
			settings.perf_overlay = not settings.perf_overlay
		"health_mode":
			settings.health_mode = (settings.health_mode + 1) % 4
		"ads_fov_sync_main":
			settings.ads_fov_sync = not settings.ads_fov_sync
	_refresh_toggles()
	_emit_changed()

## HUD layout edit state to restore on DONE (fix-all 2026-12-15).
var _hud_edit_touch: TouchUI = null
var _hud_edit_touch_was_visible := false
var _hud_edit_layers: Array = [] # [CanvasLayer, was_visible]

## HUD layout edit: the HUD lives in main's TouchUI (named
## "TouchUI" there). Close the panel and hand the player to
## TouchUI's edit mode (drag to move, SIZE-/+ to resize, DONE
## saves). This must work from BOTH places settings opens:
## - Menu: the HUD is hidden there. The old code returned silently
##   (`not touch.visible`), so EDIT HUD LAYOUT was a dead button in
##   the menu — the natural place to customise. Now the HUD is
##   shown for editing and hidden again on DONE.
## - Pause: the pause layer (25) sat above the HUD (10) with a
##   full-screen dim that ate every tap, so DONE/SIZE were
##   unreachable and the layout could never save. The menu/pause
##   layers are hidden for the edit and restored on DONE (the tree
##   stays paused throughout, so the match cannot run underneath).
func _on_edit_hud_pressed() -> void:
	var touch := get_tree().root.find_child("TouchUI", true, false) as TouchUI
	if touch == null or touch.hud_edit_mode:
		return
	settings.save()
	visible = false
	_hud_edit_touch = touch
	_hud_edit_touch_was_visible = touch.visible
	_hud_edit_layers.clear()
	for layer_name in ["MenuLayer", "PauseLayer"]:
		var layer := get_tree().root.find_child(layer_name, true, false) as CanvasLayer
		if layer != null:
			_hud_edit_layers.append([layer, layer.visible])
			layer.visible = false
	# The editor saves through TouchUI.settings; make sure it is
	# THIS panel's settings object (apply also rebuilds the HUD
	# from the saved layout before editing starts).
	if touch.settings != settings:
		touch.apply_feel_settings(settings)
	touch.visible = true
	if not touch.hud_edit_finished.is_connected(_on_hud_edit_finished):
		touch.hud_edit_finished.connect(_on_hud_edit_finished)
	touch.set_hud_edit_mode(true)

## DONE in the HUD editor: put the menu/pause overlays and the HUD
## visibility back exactly as they were, and reopen settings where
## the player left it.
func _on_hud_edit_finished() -> void:
	if _hud_edit_touch != null and is_instance_valid(_hud_edit_touch):
		_hud_edit_touch.visible = _hud_edit_touch_was_visible
	_hud_edit_touch = null
	for entry in _hud_edit_layers:
		var layer: CanvasLayer = entry[0]
		if is_instance_valid(layer):
			layer.visible = bool(entry[1])
	_hud_edit_layers.clear()
	visible = true

func _refresh_toggles() -> void:
	for key in _toggle_buttons:
		var on := false
		match key:
			"damage_numbers":
				on = settings.damage_numbers
			"aim_assist_tier":
				on = settings.aim_assist_tier != TryHardsSettings.ASSIST_OFF
				var names := ["ASSIST: OFF", "ASSIST: EXPERT", "ASSIST: BEGINNER"]
				(_toggle_buttons[key] as Button).text = names[settings.aim_assist_tier]
			"damage_accumulated":
				on = settings.damage_accumulated
			"haptics":
				on = settings.haptics
			"adaptive_quality":
				on = settings.adaptive_quality
			"sprint_assist":
				on = settings.sprint_assist
			"mantle_assist":
				on = settings.mantle_assist
			"crouch_assist":
				on = settings.crouch_assist
			"corner_slice":
				on = settings.corner_slice
			"perf_overlay":
				on = settings.perf_overlay
			"health_mode":
				on = settings.health_mode != TryHardsSettings.HEALTH_OFF
				(_toggle_buttons[key] as Button).text = "HEALTH: " + ["REGEN", "PLATES", "BOTH", "OFF"][settings.health_mode]
			"ads_fov_sync_main":
				on = settings.ads_fov_sync
		_set_selected(_toggle_buttons[key], on)

## SENS page: per-scope sensitivity (9 scopes) + camera / firing.
## Compact rows, 48 ref px apart: 11 rows from -270 to +210.
func _build_sens(vp: Viewport, scale: float) -> void:
	TryHardsUiKit.centred_label(_root, vp, scale, "SCOPE SENSITIVITY", Vector2(0, -368), Vector2(800, 56), 44)
	var y := -312.0
	for key in TryHardsSettings.SCOPE_KEYS:
		var row := _compact_row(vp, scale, "", y, 0.1, 2.0, 0.05, FeelSensitivity.scope_value(settings, key))
		_scope_labels[key] = row["label"]
		_scope_sliders[key] = row["slider"]
		var k := key
		(row["slider"] as HSlider).value_changed.connect(func(v: float) -> void: _on_scope_sens_changed(k, v))
		y += 42.0
	var cam := _compact_row(vp, scale, "", y, 0.5, 2.0, 0.05, settings.camera_sensitivity)
	_cam_label = cam["label"]
	_cam_slider = cam["slider"]
	_cam_slider.value_changed.connect(_on_camera_sens_changed)
	y += 42.0
	var fir := _compact_row(vp, scale, "", y, 0.5, 2.0, 0.05, settings.firing_sensitivity)
	_fire_label = fir["label"]
	_fire_slider = fir["slider"]
	_fire_slider.value_changed.connect(_on_firing_sens_changed)
	y += 42.0
	var vert := _compact_row(vp, scale, "", y, 0.5, 2.0, 0.05, settings.vertical_sensitivity)
	_vert_label = vert["label"]
	(vert["slider"] as HSlider).value_changed.connect(_on_vertical_sens_changed)
	y += 52.0
	# Accel curve (Phase 3): cycle FIXED/SPEED/DISTANCE + strength.
	TryHardsUiKit.centred_label(_root, vp, scale, "ACCEL CURVE", Vector2(-300, y), Vector2(380, 36), 28)
	_curve_button = TryHardsUiKit.centred_button(_root, vp, scale, "", Vector2(200, y), Vector2(360, 52), 28, false)
	_curve_button.pressed.connect(_on_curve_pressed)
	y += 52.0
	var str_row := _compact_row(vp, scale, "", y, 0.0, 2.0, 0.05, settings.accel_strength)
	_curve_strength_label = str_row["label"]
	(str_row["slider"] as HSlider).value_changed.connect(_on_curve_strength_changed)
	y += 52.0
	TryHardsUiKit.centred_label(_root, vp, scale, "ADS FOV SYNC", Vector2(-560, y), Vector2(320, 36), 28)
	_ads_sync_button = TryHardsUiKit.centred_button(_root, vp, scale, "", Vector2(-260, y), Vector2(240, 52), 28, false)
	_ads_sync_button.pressed.connect(_on_ads_sync_pressed)
	TryHardsUiKit.centred_label(_root, vp, scale, "INVERT LOOK Y", Vector2(60, y), Vector2(320, 36), 28)
	_invert_y_button = TryHardsUiKit.centred_button(_root, vp, scale, "", Vector2(380, y), Vector2(240, 52), 28, false)
	_invert_y_button.pressed.connect(_on_invert_y_pressed)
	y += 52.0
	# Weapon FOV (BO6 wave 3, CODM parity): gun-only FOV, world FOV
	# untouched. 69 = shipped framing.
	var wfov := _compact_row(vp, scale, "", y,
		TryHardsSettings.WEAPON_FOV_MIN, TryHardsSettings.WEAPON_FOV_MAX,
		1.0, settings.weapon_fov)
	_weapon_fov_label = wfov["label"]
	(wfov["slider"] as HSlider).value_changed.connect(_on_weapon_fov_changed)
	_refresh_sens_labels()
	var close := TryHardsUiKit.centred_button(_root, vp, scale, "CLOSE", Vector2(0, 458), Vector2(300, 72), 44)
	close.pressed.connect(_on_close_pressed)

func _refresh_sens_labels() -> void:
	for key in _scope_labels:
		(_scope_labels[key] as Label).text = "%s  %.2fx" % [String(TryHardsSettings.SCOPE_LABELS.get(key, key)).to_upper(), FeelSensitivity.scope_value(settings, key)]
	if _cam_label != null:
		_cam_label.text = "CAMERA  %.2fx" % settings.camera_sensitivity
	if _fire_label != null:
		_fire_label.text = "FIRING  %.2fx" % settings.firing_sensitivity
	if _vert_label != null and is_instance_valid(_vert_label):
		_vert_label.text = "VERTICAL  %.2fx" % settings.vertical_sensitivity
	if _invert_y_button != null and is_instance_valid(_invert_y_button):
		_invert_y_button.text = "ON" if settings.invert_look_y else "OFF"
		_set_selected(_invert_y_button, settings.invert_look_y)
	if _curve_button != null and is_instance_valid(_curve_button):
		_curve_button.text = ["FIXED", "SPEED", "DISTANCE"][settings.accel_curve]
		_set_selected(_curve_button, settings.accel_curve != TryHardsSettings.ACCEL_FIXED)
	if _curve_strength_label != null and is_instance_valid(_curve_strength_label):
		_curve_strength_label.text = "CURVE STRENGTH  %.2f" % settings.accel_strength
	if _weapon_fov_label != null and is_instance_valid(_weapon_fov_label):
		_weapon_fov_label.text = "WEAPON FOV  %d" % int(round(settings.weapon_fov))
	if _ads_sync_button != null and is_instance_valid(_ads_sync_button):
		_ads_sync_button.text = "ON" if settings.ads_fov_sync else "OFF"
		_set_selected(_ads_sync_button, settings.ads_fov_sync)

func _on_scope_sens_changed(key: String, value: float) -> void:
	settings.scope_sens[key] = clampf(value, 0.1, 2.0)
	_refresh_sens_labels()
	_emit_changed()

func _on_camera_sens_changed(value: float) -> void:
	settings.camera_sensitivity = value
	_refresh_sens_labels()
	_emit_changed()

func _on_firing_sens_changed(value: float) -> void:
	settings.firing_sensitivity = value
	_refresh_sens_labels()
	_emit_changed()

func _on_curve_pressed() -> void:
	settings.accel_curve = (settings.accel_curve + 1) % 3
	_refresh_sens_labels()
	_emit_changed()

func _on_curve_strength_changed(value: float) -> void:
	settings.accel_strength = clampf(value, 0.0, 2.0)
	_refresh_sens_labels()
	_emit_changed()

func _on_vertical_sens_changed(value: float) -> void:
	settings.vertical_sensitivity = clampf(value, 0.5, 2.0)
	_refresh_sens_labels()
	_emit_changed()

func _on_invert_y_pressed() -> void:
	settings.invert_look_y = not settings.invert_look_y
	_refresh_sens_labels()
	_emit_changed()

func _on_weapon_fov_changed(value: float) -> void:
	settings.weapon_fov = clampf(value, TryHardsSettings.WEAPON_FOV_MIN,
		TryHardsSettings.WEAPON_FOV_MAX)
	_refresh_sens_labels()
	_emit_changed()

func _on_ads_sync_pressed() -> void:
	settings.ads_fov_sync = not settings.ads_fov_sync
	_refresh_sens_labels()
	_emit_changed()

## GYRO page: mode buttons (OFF / ADS ONLY / ALL) + global gyro
## sensitivity + per-scope gyro sensitivity (9 compact rows).
func _build_gyro(vp: Viewport, scale: float) -> void:
	TryHardsUiKit.centred_label(_root, vp, scale, "GYROSCOPE AIM", Vector2(0, -330), Vector2(800, 56), 44)
	var mode_names := ["OFF", "ADS ONLY", "ALL"]
	for i in 3:
		var b := TryHardsUiKit.centred_button(_root, vp, scale, mode_names[i], Vector2(-240 + i * 240, -262), Vector2(210, 64), 28, false)
		var m := i
		b.pressed.connect(func() -> void: _on_gyro_mode_pressed(m))
		_gyro_mode_buttons.append(b)
	_refresh_gyro_mode_buttons()
	var row := _compact_row(vp, scale, "", -192.0, 0.1, 3.0, 0.1, settings.gyro_sensitivity)
	_gyro_label = row["label"]
	_gyro_slider = row["slider"]
	_gyro_slider.value_changed.connect(_on_gyro_sens_changed)
	var y := -140.0
	for key in TryHardsSettings.SCOPE_KEYS:
		var r := _compact_row(vp, scale, "", y, 0.1, 2.0, 0.05, FeelSensitivity.gyro_scope_value(settings, key))
		_gyro_scope_labels[key] = r["label"]
		_gyro_scope_sliders[key] = r["slider"]
		var k := key
		(r["slider"] as HSlider).value_changed.connect(func(v: float) -> void: _on_gyro_scope_changed(k, v))
		y += 42.0
	# Deadzone slider + still-device calibration (Phase 3).
	var dz := _compact_row(vp, scale, "", y + 6.0, 0.0, 0.20, 0.01, settings.gyro_deadzone)
	_gyro_dz_label = dz["label"]
	(dz["slider"] as HSlider).value_changed.connect(_on_gyro_deadzone_changed)
	_calibrate_button = TryHardsUiKit.centred_button(_root, vp, scale, "CALIBRATE (HOLD STILL 1s)", Vector2(0, y + 58.0), Vector2(560, 56), 26, false)
	_calibrate_button.pressed.connect(_on_calibrate_pressed)
	# Reverse gyro axes (CODM parity): sign conventions vary by
	# device grip; these flip yaw/pitch independently.
	for i in 2:
		var axis := i
		var b := TryHardsUiKit.centred_button(_root, vp, scale, "",
			Vector2(-220 + i * 440, y + 112.0), Vector2(400, 48), 26, false)
		b.pressed.connect(func() -> void: _on_gyro_invert_pressed(axis))
		_gyro_invert_buttons.append(b)
	_refresh_gyro_labels()
	var close := TryHardsUiKit.centred_button(_root, vp, scale, "CLOSE", Vector2(0, 420), Vector2(300, 80), 44)
	close.pressed.connect(_on_close_pressed)

func _refresh_gyro_mode_buttons() -> void:
	for i in _gyro_mode_buttons.size():
		_set_selected(_gyro_mode_buttons[i], settings.gyro_mode == i)

func _refresh_gyro_labels() -> void:
	if _gyro_label != null:
		_gyro_label.text = "GYRO SENS  %.1fx" % settings.gyro_sensitivity
	for key in _gyro_scope_labels:
		(_gyro_scope_labels[key] as Label).text = "%s  %.2fx" % [String(TryHardsSettings.SCOPE_LABELS.get(key, key)).to_upper(), FeelSensitivity.gyro_scope_value(settings, key)]
	if _gyro_dz_label != null and is_instance_valid(_gyro_dz_label):
		_gyro_dz_label.text = "DEADZONE  %.2f" % settings.gyro_deadzone
	for i in _gyro_invert_buttons.size():
		var on: bool = settings.gyro_invert_x if i == 0 else settings.gyro_invert_y
		_gyro_invert_buttons[i].text = ("REVERSE GYRO X: " if i == 0 else "REVERSE GYRO Y: ") + ("ON" if on else "OFF")
		_set_selected(_gyro_invert_buttons[i], on)

func _on_gyro_mode_pressed(m: int) -> void:
	settings.gyro_mode = m
	_refresh_gyro_mode_buttons()
	_emit_changed()

func _on_gyro_sens_changed(value: float) -> void:
	settings.gyro_sensitivity = value
	_refresh_gyro_labels()
	_emit_changed()

func _on_gyro_scope_changed(key: String, value: float) -> void:
	settings.gyro_scope_sens[key] = clampf(value, 0.1, 2.0)
	_refresh_gyro_labels()
	_emit_changed()

func _on_gyro_invert_pressed(axis: int) -> void:
	if axis == 0:
		settings.gyro_invert_x = not settings.gyro_invert_x
	else:
		settings.gyro_invert_y = not settings.gyro_invert_y
	_refresh_gyro_labels()
	_emit_changed()

func _on_gyro_deadzone_changed(value: float) -> void:
	settings.gyro_deadzone = clampf(value, 0.0, 0.20)
	_refresh_gyro_labels()
	_emit_changed()

## Calibration: hand off to TouchUI's gyro node (it owns the
## sensor + writes the offset back into settings on finish).
func _on_calibrate_pressed() -> void:
	var touch := get_tree().root.find_child("TouchUI", true, false) as TouchUI
	if touch == null or touch.gyro_aim == null:
		if _calibrate_button != null:
			_calibrate_button.text = "NO GYRO FOUND"
		return
	if touch.settings != settings:
		touch.apply_feel_settings(settings)
	touch.gyro_aim.begin_calibration()
	if _calibrate_button != null:
		_calibrate_button.text = "CALIBRATING... HOLD STILL"
	if not touch.gyro_aim.calibration_finished.is_connected(_on_calibration_done):
		touch.gyro_aim.calibration_finished.connect(_on_calibration_done)

func _on_calibration_done(_offset: Vector3) -> void:
	if _calibrate_button != null and is_instance_valid(_calibrate_button):
		_calibrate_button.text = "CALIBRATED"
	_emit_changed()

## GFX page: baked-sun note + animation rate (the adaptive scalers).
## Graphics level / frame rate stay on MAIN (they are separate
## controls there already); this page holds the per-level tunables.
func _build_gfx(vp: Viewport, scale: float) -> void:
	TryHardsUiKit.centred_label(_root, vp, scale, "GRAPHICS DETAIL", Vector2(0, -405), Vector2(800, 56), 44)
	# Sun is baked (Patrick 2026-12-20): no dynamic shadow cost,
	# so no shadow-distance slider — a dead control would lie.
	_shadow_label = TryHardsUiKit.centred_label(_root, vp, scale, "SUN SHADOWS: BAKED", Vector2(0, -355), Vector2(800, 40), 30)
	_anim_label = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(0, -308), Vector2(800, 40), 30)
	_anim_slider = TryHardsUiKit.slider(_root, vp, scale, Vector2(0, -268), Vector2(800, 40), 0.0, 2.0, 1.0, float(settings.animation_rate))
	_anim_slider.value_changed.connect(_on_anim_changed)
	# Render-res override (Phase 8): AUTO follows the tier scale;
	# CUSTOM pins 40-100% world resolution over any tier/adaptive step.
	_render_label = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(0, -218), Vector2(900, 40), 30)
	var tier_scale: float = FeelAdaptiveQuality.RENDER_SCALES[clampi(settings.graphics, 0, 2)]
	_render_slider = TryHardsUiKit.slider(_root, vp, scale, Vector2(-130, -176), Vector2(600, 40), 0.4, 1.0, 0.05,
		settings.render_scale_override if settings.render_scale_override > 0.0 else tier_scale)
	_render_slider.value_changed.connect(_on_render_scale_changed)
	_render_mode_button = TryHardsUiKit.centred_button(_root, vp, scale, "", Vector2(330, -176), Vector2(210, 56), 26, false)
	_render_mode_button.pressed.connect(_on_render_mode_pressed)
	# Effects quality (Phase 8): particle budget, AUTO = tier.
	TryHardsUiKit.centred_label(_root, vp, scale, "EFFECTS QUALITY (PARTICLES)", Vector2(0, -122), Vector2(800, 40), 30)
	var fx_names := ["AUTO", "LOW", "MED", "HIGH"]
	for i in 4:
		var q := i - 1
		var b := TryHardsUiKit.centred_button(_root, vp, scale, fx_names[i], Vector2(-315 + i * 210, -72), Vector2(195, 60), 28, false)
		b.pressed.connect(func() -> void: _on_effects_pressed(q))
		_effects_buttons.append(b)
	TryHardsUiKit.centred_label(_root, vp, scale, "ADAPTIVE STEPS GRAPHICS DOWN WHEN FPS SAGS (SESSION ONLY)", Vector2(0, -18), Vector2(1100, 36), 24)
	_refresh_gfx_labels()
	# Feel stream: aim-assist tunables (our own values — CODM
	# publishes none). Magnet window + slowdown + snap window, all
	# ADS-only; the on/off toggle lives on MAIN.
	var mag := _compact_row(vp, scale, "", 28.0, 2.0, 20.0, 0.5, settings.aim_assist_magnet_deg)
	_assist_labels["magnet"] = mag["label"]
	_assist_sliders["magnet"] = mag["slider"]
	(mag["slider"] as HSlider).value_changed.connect(_on_assist_magnet_changed)
	var slow := _compact_row(vp, scale, "", 76.0, 0.1, 1.0, 0.05, settings.aim_assist_slowdown)
	_assist_labels["slowdown"] = slow["label"]
	_assist_sliders["slowdown"] = slow["slider"]
	(slow["slider"] as HSlider).value_changed.connect(_on_assist_slowdown_changed)
	var snap := _compact_row(vp, scale, "", 124.0, 0.0, 10.0, 0.5, settings.aim_assist_snap_deg)
	_assist_labels["snap"] = snap["label"]
	_assist_sliders["snap"] = snap["slider"]
	(snap["slider"] as HSlider).value_changed.connect(_on_assist_snap_changed)
	_refresh_assist_labels()
	# Intelligent Movement assists + corner slice (Patrick
	# 2026-12-19): one row of four toggles under the aim sliders.
	_add_toggle(vp, scale, "sprint_assist", "SPRINT AST", Vector2(-480, 188))
	_add_toggle(vp, scale, "mantle_assist", "MANTLE AST", Vector2(-160, 188))
	_add_toggle(vp, scale, "crouch_assist", "CROUCH AST", Vector2(160, 188))
	_add_toggle(vp, scale, "corner_slice", "CORNER SLICE", Vector2(480, 188))
	_refresh_toggles()
	var bright := _compact_row(vp, scale, "", 252.0, 0.7, 1.3, 0.01, settings.brightness)
	_brightness_label = bright["label"]
	(bright["slider"] as HSlider).value_changed.connect(_on_brightness_changed)
	_refresh_gfx_labels()
	TryHardsUiKit.centred_label(_root, vp, scale, "90/120 FPS ARE CAPS - THE SCREEN MUST REFRESH THAT FAST", Vector2(0, 306), Vector2(1100, 36), 24)
	var close := TryHardsUiKit.centred_button(_root, vp, scale, "CLOSE", Vector2(0, 392), Vector2(300, 80), 44)
	close.pressed.connect(_on_close_pressed)

func _refresh_gfx_labels() -> void:
	if _anim_label != null:
		var names := ["FULL", "HALF", "QUARTER"]
		_anim_label.text = "ANIMATION RATE  %s" % names[clampi(settings.animation_rate, 0, 2)]
	if _render_label != null:
		if settings.render_scale_override > 0.0:
			_render_label.text = "RENDER RES  %d%% (CUSTOM)" % int(round(settings.render_scale_override * 100.0))
		else:
			var tier_pct := int(round(FeelAdaptiveQuality.RENDER_SCALES[clampi(settings.graphics, 0, 2)] * 100.0))
			_render_label.text = "RENDER RES  AUTO (TIER %d%%)" % tier_pct
	if _render_mode_button != null:
		_render_mode_button.text = "CUSTOM" if settings.render_scale_override > 0.0 else "AUTO"
		_set_selected(_render_mode_button, settings.render_scale_override > 0.0)
	for i in _effects_buttons.size():
		_set_selected(_effects_buttons[i], settings.effects_quality == i - 1)
	if _brightness_label != null and is_instance_valid(_brightness_label):
		_brightness_label.text = "BRIGHTNESS  %d%%" % int(round(settings.brightness * 100.0))

func _on_brightness_changed(value: float) -> void:
	settings.brightness = clampf(value, 0.7, 1.3)
	settings.apply_brightness() # live, every tier (exposure)
	_refresh_gfx_labels()
	_emit_changed()

func _on_render_scale_changed(value: float) -> void:
	# Dragging the slider is choosing CUSTOM at that resolution.
	settings.render_scale_override = clampf(value, 0.4, 1.0)
	_refresh_gfx_labels()
	_emit_changed()

func _on_render_mode_pressed() -> void:
	if settings.render_scale_override > 0.0:
		settings.render_scale_override = 0.0 # back to AUTO/tier
	else:
		settings.render_scale_override = clampf(_render_slider.value, 0.4, 1.0)
	_refresh_gfx_labels()
	_emit_changed()

func _on_effects_pressed(quality: int) -> void:
	settings.effects_quality = clampi(quality, -1, 2)
	_refresh_gfx_labels()
	_emit_changed()

func _on_anim_changed(value: float) -> void:
	settings.animation_rate = int(round(value))
	_refresh_gfx_labels()
	_emit_changed()

func _refresh_assist_labels() -> void:
	if _assist_labels.has("magnet"):
		(_assist_labels["magnet"] as Label).text = "ASSIST MAGNET  %.1f°" % settings.aim_assist_magnet_deg
	if _assist_labels.has("slowdown"):
		(_assist_labels["slowdown"] as Label).text = "ASSIST SLOWDOWN  %.2fx" % settings.aim_assist_slowdown
	if _assist_labels.has("snap"):
		(_assist_labels["snap"] as Label).text = "ASSIST SNAP  %.1f°" % settings.aim_assist_snap_deg

func _on_assist_magnet_changed(value: float) -> void:
	settings.aim_assist_magnet_deg = value
	_refresh_assist_labels()
	_emit_changed()

func _on_assist_slowdown_changed(value: float) -> void:
	settings.aim_assist_slowdown = value
	_refresh_assist_labels()
	_emit_changed()

func _on_assist_snap_changed(value: float) -> void:
	settings.aim_assist_snap_deg = value
	_refresh_assist_labels()
	_emit_changed()


## CTRL page (Patrick 2026-12-20 Phases 1-2): button modes. Two
## columns of label + cycle-button rows (tap cycles the value);
## sliders for the two analogue values. Every control edits +
## persists immediately via _emit_changed, like the other pages.
## Defaults preserve the pre-Phase-1/2 behaviour exactly.
func _build_ctrl(vp: Viewport, scale: float) -> void:
	TryHardsUiKit.centred_label(_root, vp, scale, "BUTTON MODES", Vector2(0, -400), Vector2(800, 56), 44)
	var rows: Array = [
		["lean_mode", "LEAN"], ["peek_ads", "PEEK + ADS"],
		["fire_mode", "FIRE BTN"], ["left_fire", "LEFT FIRE"],
		["ads_mode", "ADS BTN"], ["joystick_mode", "JOYSTICK"],
		["stick_deadzone", "DEADZONE"], ["crouch_mode", "CROUCH"],
		["prone_mode", "PRONE"], ["hide_prone", "HIDE PRONE"],
		["auto_fire", "AUTO-FIRE"], ["quick_switch", "QUICK SWAP"],
		["fast_throw", "FAST THROW"], ["split_throw", "SPLIT THROW"],
		["sprint_sensitivity", "SPRINT SENS"], ["reload_interrupts_ads", "RLD CUTS ADS"],
		["shake_intensity", "SCREEN SHAKE"], ["suppression_intensity", "SUPPRESSION"],
		["equipment_type", "EQUIPMENT"], ["arc_preview", "ARC PREVIEW"],
		["killcam_enabled", "KILLCAM"],
	]
	var y := -340.0
	for i in rows.size():
		var col_x := -460.0 if i % 2 == 0 else 460.0
		if i % 2 == 0 and i > 0:
			y += 64.0
		if rows[i][0] == "stick_deadzone":
			_ctrl_slider_row(vp, scale, rows[i][0], rows[i][1], Vector2(col_x, y), 0.02, 0.35, 0.01, settings.stick_deadzone)
		elif rows[i][0] == "sprint_sensitivity":
			_ctrl_slider_row(vp, scale, rows[i][0], rows[i][1], Vector2(col_x, y), 0.5, 2.0, 0.05, settings.sprint_sensitivity)
		elif rows[i][0] in ["shake_intensity", "suppression_intensity"]:
			_ctrl_slider_row(vp, scale, rows[i][0], rows[i][1], Vector2(col_x, y), 0.0, 1.5, 0.05, float(settings.get(rows[i][0])))
		else:
			_ctrl_row(vp, scale, rows[i][0], rows[i][1], Vector2(col_x, y))
	_refresh_ctrl()
	var close := TryHardsUiKit.centred_button(_root, vp, scale, "CLOSE", Vector2(0, 420), Vector2(300, 80), 44)
	close.pressed.connect(_on_close_pressed)

func _ctrl_row(vp: Viewport, scale: float, key: String, text: String, pos: Vector2) -> void:
	var label := TryHardsUiKit.centred_label(_root, vp, scale, text, pos + Vector2(-190, 0), Vector2(340, 44), 26)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_ctrl_labels[key] = label
	var b := TryHardsUiKit.centred_button(_root, vp, scale, "", pos + Vector2(210, 0), Vector2(300, 56), 26, false)
	b.pressed.connect(func() -> void: _on_ctrl_cycle(key))
	_ctrl_buttons[key] = b

func _ctrl_slider_row(vp: Viewport, scale: float, key: String, text: String, pos: Vector2, min_v: float, max_v: float, step: float, value: float) -> void:
	var label := TryHardsUiKit.centred_label(_root, vp, scale, text, pos + Vector2(-190, 0), Vector2(340, 44), 26)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_ctrl_labels[key] = label
	var slider := TryHardsUiKit.slider(_root, vp, scale, pos + Vector2(210, 0), Vector2(300, 40), min_v, max_v, step, value)
	slider.value_changed.connect(func(v: float) -> void: _on_ctrl_slider(key, v))
	_ctrl_sliders[key] = slider

func _on_ctrl_cycle(key: String) -> void:
	match key:
		"lean_mode":
			settings.lean_mode = (settings.lean_mode + 1) % 2
		"peek_ads":
			settings.peek_ads = not settings.peek_ads
		"fire_mode":
			settings.fire_mode = (settings.fire_mode + 1) % 3
		"left_fire":
			settings.left_fire = not settings.left_fire
		"ads_mode":
			settings.ads_mode = (settings.ads_mode + 1) % 3
		"joystick_mode":
			settings.joystick_mode = (settings.joystick_mode + 1) % 3
		"crouch_mode":
			settings.crouch_mode = (settings.crouch_mode + 1) % 2
		"prone_mode":
			settings.prone_mode = (settings.prone_mode + 1) % 2
		"hide_prone":
			settings.hide_prone = not settings.hide_prone
		"auto_fire":
			settings.auto_fire = not settings.auto_fire
		"quick_switch":
			settings.quick_switch = not settings.quick_switch
		"fast_throw":
			settings.fast_throw = not settings.fast_throw
		"split_throw":
			settings.split_throw = not settings.split_throw
		"reload_interrupts_ads":
			settings.reload_interrupts_ads = not settings.reload_interrupts_ads
		"equipment_type":
			settings.equipment_type = (settings.equipment_type + 1) % 4
		"arc_preview":
			settings.arc_preview = not settings.arc_preview
		"killcam_enabled":
			settings.killcam_enabled = not settings.killcam_enabled
	_refresh_ctrl()
	_emit_changed()

func _on_ctrl_slider(key: String, value: float) -> void:
	match key:
		"stick_deadzone":
			settings.stick_deadzone = clampf(value, 0.02, 0.35)
		"sprint_sensitivity":
			settings.sprint_sensitivity = clampf(value, 0.5, 2.0)
		"shake_intensity":
			settings.shake_intensity = clampf(value, 0.0, 1.5)
		"suppression_intensity":
			settings.suppression_intensity = clampf(value, 0.0, 1.5)
	_refresh_ctrl()
	_emit_changed()

func _refresh_ctrl() -> void:
	for key in _ctrl_buttons:
		var b: Button = _ctrl_buttons[key]
		match key:
			"lean_mode":
				b.text = ["HOLD", "TAP"][settings.lean_mode]
			"peek_ads":
				b.text = "ON" if settings.peek_ads else "OFF"
			"fire_mode":
				b.text = ["HIP", "ADS", "HYBRID"][settings.fire_mode]
			"left_fire":
				b.text = "ON" if settings.left_fire else "OFF"
			"ads_mode":
				b.text = ["TAP", "HOLD", "HYBRID"][settings.ads_mode]
			"joystick_mode":
				b.text = ["FIXED", "FLOATING", "FOLLOW"][settings.joystick_mode]
			"crouch_mode":
				b.text = ["TAP", "HOLD"][settings.crouch_mode]
			"prone_mode":
				b.text = ["TAP", "HOLD"][settings.prone_mode]
			"hide_prone":
				b.text = "ON" if settings.hide_prone else "OFF"
			"auto_fire":
				b.text = "ON" if settings.auto_fire else "OFF"
			"quick_switch":
				b.text = "ON" if settings.quick_switch else "OFF"
			"fast_throw":
				b.text = "ON" if settings.fast_throw else "OFF"
			"split_throw":
				b.text = "ON" if settings.split_throw else "OFF"
			"reload_interrupts_ads":
				b.text = "ON" if settings.reload_interrupts_ads else "OFF"
			"equipment_type":
				b.text = Grenade.name_for_kind(settings.equipment_type)
			"arc_preview":
				b.text = "ON" if settings.arc_preview else "OFF"
			"killcam_enabled":
				b.text = "ON" if settings.killcam_enabled else "OFF"
		_set_selected(b, b.text in ["ON", "TAP", "ADS", "FOLLOW", "HYBRID"])
	if _ctrl_labels.has("stick_deadzone"):
		(_ctrl_labels["stick_deadzone"] as Label).text = "DEADZONE %.2f" % settings.stick_deadzone
	if _ctrl_labels.has("sprint_sensitivity"):
		(_ctrl_labels["sprint_sensitivity"] as Label).text = "SPRINT SENS %.2fx" % settings.sprint_sensitivity
	if _ctrl_labels.has("shake_intensity"):
		(_ctrl_labels["shake_intensity"] as Label).text = "SHAKE %s" % ("OFF" if settings.shake_intensity <= 0.0 else "%.2fx" % settings.shake_intensity)
	if _ctrl_labels.has("suppression_intensity"):
		(_ctrl_labels["suppression_intensity"] as Label).text = "SUPPRESS %s" % ("OFF" if settings.suppression_intensity <= 0.0 else "%.2fx" % settings.suppression_intensity)

## PROFILES page (Phase 3): 3 layout+sens save slots + share code
## export/import. COPY puts the code on the clipboard and in the
## field; IMPORT reads the field (PASTE fills it from clipboard).
## Import is validated all-or-nothing in TryHardsSettings — a bad
## code changes nothing and says so.
func _build_profile(vp: Viewport, scale: float) -> void:
	TryHardsUiKit.centred_label(_root, vp, scale, "LAYOUT + SENS PROFILES", Vector2(0, -368), Vector2(900, 56), 44)
	var y := -288.0
	for i in 3:
		var slot := i
		var label := TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(-420, y), Vector2(300, 44), 30)
		_slot_labels.append(label)
		var save_b := TryHardsUiKit.centred_button(_root, vp, scale, "SAVE", Vector2(-140, y), Vector2(220, 60), 28, false)
		save_b.pressed.connect(func() -> void: _on_slot_save(slot))
		var load_b := TryHardsUiKit.centred_button(_root, vp, scale, "LOAD", Vector2(120, y), Vector2(220, 60), 28, false)
		load_b.pressed.connect(func() -> void: _on_slot_load(slot))
		y += 84.0
	TryHardsUiKit.centred_label(_root, vp, scale, "SHARE CODE", Vector2(0, y - 8.0), Vector2(600, 44), 34)
	_share_field = LineEdit.new()
	_share_field.placeholder_text = "Paste a TH1. share code"
	_share_field.add_theme_font_override("font", DISPLAY_FONT)
	_share_field.add_theme_font_size_override("font_size", int(24 * scale))
	_share_field.size = Vector2(1100, 64) * scale
	_share_field.set_anchors_preset(Control.PRESET_CENTER)
	_share_field.position = (Vector2(0, y + 52.0) - Vector2(550, 32)) * scale
	_root.add_child(_share_field)
	var copy_b := TryHardsUiKit.centred_button(_root, vp, scale, "COPY MY CODE", Vector2(-390, y + 140.0), Vector2(340, 64), 26, false)
	copy_b.pressed.connect(_on_share_copy)
	var paste_b := TryHardsUiKit.centred_button(_root, vp, scale, "PASTE", Vector2(-40, y + 140.0), Vector2(300, 64), 26, false)
	paste_b.pressed.connect(_on_share_paste)
	var import_b := TryHardsUiKit.centred_button(_root, vp, scale, "IMPORT", Vector2(310, y + 140.0), Vector2(300, 64), 26, false)
	import_b.pressed.connect(_on_share_import)
	_profile_status = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(0, y + 212.0), Vector2(1100, 44), 28)
	_reset_button = TryHardsUiKit.centred_button(_root, vp, scale,
		"RESET ALL SETTINGS", Vector2(0, y + 292.0), Vector2(520, 64), 28, false)
	_reset_button.pressed.connect(_on_reset_pressed)
	# Layout presets (BO6 wave 3, CODM parity): finger-count
	# arrangements. Applying replaces the custom layout — save a
	# slot first to keep a hand-tuned one.
	TryHardsUiKit.centred_label(_root, vp, scale,
		"LAYOUT PRESET (REPLACES CUSTOM LAYOUT)", Vector2(0, y + 348.0),
		Vector2(1100, 36), 26)
	for i in FeelHudLayout.PRESET_NAMES.size():
		var preset := i
		var pb := TryHardsUiKit.centred_button(_root, vp, scale,
			FeelHudLayout.PRESET_NAMES[i], Vector2(-495 + i * 330, y + 384.0),
			Vector2(310, 48), 26, false)
		pb.pressed.connect(func() -> void: _on_preset_pressed(preset))
		_preset_buttons.append(pb)
	_refresh_profile()
	var close := TryHardsUiKit.centred_button(_root, vp, scale, "CLOSE", Vector2(0, 420), Vector2(300, 80), 44)
	close.pressed.connect(_on_close_pressed)

func _on_preset_pressed(preset: int) -> void:
	settings.apply_layout_preset(preset)
	_profile_say("LAYOUT: %s APPLIED" % FeelHudLayout.PRESET_NAMES[preset])
	_refresh_profile()
	_emit_changed()

func _refresh_profile() -> void:
	for i in _preset_buttons.size():
		_set_selected(_preset_buttons[i], settings.layout_preset == i)
	for i in _slot_labels.size():
		_slot_labels[i].text = "SLOT %d  %s" % [i + 1, "SAVED" if settings.slot_occupied(i) else "EMPTY"]

func _profile_say(text: String) -> void:
	if _profile_status != null and is_instance_valid(_profile_status):
		_profile_status.text = text

func _on_slot_save(i: int) -> void:
	if settings.save_slot(i):
		_profile_say("SAVED TO SLOT %d" % (i + 1))
		_refresh_profile()
		_emit_changed()

func _on_slot_load(i: int) -> void:
	if settings.load_slot(i):
		_profile_say("LOADED SLOT %d" % (i + 1))
		_emit_changed()
	else:
		_profile_say("SLOT %d IS EMPTY" % (i + 1))

## Factory reset, two-tap confirm (first tap arms, second resets).
## Profile slots survive — they are the recovery path.
func _on_reset_pressed() -> void:
	if not _reset_armed:
		_reset_armed = true
		if _reset_button != null:
			_reset_button.text = "TAP AGAIN TO RESET EVERYTHING"
			_set_selected(_reset_button, true)
		_profile_say("RESETS SENS / CONTROLS / GFX / AUDIO / HUD - SLOTS KEPT")
		return
	_reset_armed = false
	settings.reset_to_defaults()
	if _reset_button != null:
		_reset_button.text = "RESET ALL SETTINGS"
		_set_selected(_reset_button, false)
	_profile_say("ALL SETTINGS RESET TO DEFAULTS")
	_refresh_profile()
	_emit_changed()

func _on_share_copy() -> void:
	var code := settings.export_share_code()
	if _share_field != null:
		_share_field.text = code
	DisplayServer.clipboard_set(code)
	_profile_say("CODE COPIED - SEND IT TO YOUR OTHER PHONE")

func _on_share_paste() -> void:
	if _share_field != null:
		_share_field.text = DisplayServer.clipboard_get()
	_profile_say("PASTED - TAP IMPORT")

func _on_share_import() -> void:
	var code := _share_field.text if _share_field != null else ""
	if settings.import_share_code(code):
		_profile_say("IMPORTED - LAYOUT + SENS APPLIED")
		_emit_changed()
	else:
		_profile_say("INVALID CODE - NOTHING CHANGED")


## AUDIO page (Phase 8): master + music/SFX/voice split +
## footstep boost. Every slider applies to its bus immediately.
func _build_audio(vp: Viewport, scale: float) -> void:
	TryHardsUiKit.centred_label(_root, vp, scale, "AUDIO", Vector2(0, -405), Vector2(800, 56), 44)
	var rows: Array = [
		["volume", settings.volume],
		["music_volume", settings.music_volume],
		["sfx_volume", settings.sfx_volume],
		["voice_volume", settings.voice_volume],
		["footstep_boost", settings.footstep_boost],
	]
	var y := -320.0
	for row in rows:
		var key: String = row[0]
		var r := _compact_row(vp, scale, "", y, 0.0, 1.0, 0.05, float(row[1]))
		_audio_labels[key] = r["label"]
		(r["slider"] as HSlider).value_changed.connect(
			func(v: float) -> void: _on_audio_changed(key, v))
		y += 78.0
	TryHardsUiKit.centred_label(_root, vp, scale,
		"MUSIC = AMBIENT LOOP   SFX = GUNFIRE + WORLD", Vector2(0, 92), Vector2(1100, 36), 24)
	TryHardsUiKit.centred_label(_root, vp, scale,
		"VOICE = UI + MATCH ANNOUNCER   BOOST = ENEMY STEPS LOUDER + FARTHER",
		Vector2(0, 132), Vector2(1200, 36), 24)
	_refresh_audio_labels()
	var close := TryHardsUiKit.centred_button(_root, vp, scale, "CLOSE", Vector2(0, 240), Vector2(300, 80), 44)
	close.pressed.connect(_on_close_pressed)

func _on_audio_changed(key: String, value: float) -> void:
	settings.set(key, clampf(value, 0.0, 1.0))
	settings.apply_volume()
	_refresh_audio_labels()
	_emit_changed()

func _refresh_audio_labels() -> void:
	var names := {
		"volume": "MASTER", "music_volume": "MUSIC",
		"sfx_volume": "SFX", "voice_volume": "VOICE",
		"footstep_boost": "FOOTSTEP BOOST",
	}
	for key in _audio_labels:
		(_audio_labels[key] as Label).text = "%s  %d%%" % [
			names[key], int(round(float(settings.get(key)) * 100.0))]

## HUD page (Phase 8): crosshair colour/size/gap/dot/outline with
## a live preview, hitmarker style, damage-number style + size.
func _build_hud(vp: Viewport, scale: float) -> void:
	TryHardsUiKit.centred_label(_root, vp, scale, "CROSSHAIR + HIT FEEDBACK", Vector2(0, -405), Vector2(1000, 56), 40)
	# Live preview: the real Hitmarker control, customisation applied.
	_hud_preview = Hitmarker.new()
	_hud_preview.set_anchors_preset(Control.PRESET_CENTER)
	_hud_preview.size = Vector2(120, 120) * scale
	_hud_preview.position = Vector2(-60, -372) * scale
	_hud_preview.scale = Vector2.ONE * 3.6
	_hud_preview.pivot_offset = _hud_preview.size / 2.0
	_root.add_child(_hud_preview)
	var cycle_rows: Array = [
		["crosshair_color_idx", "COLOUR"], ["crosshair_dot", "CENTRE DOT"],
		["crosshair_outline", "OUTLINE"], ["hitmarker_style", "HITMARKER"],
		["damage_number_style", "DMG NUMBERS"],
		["minimap_rotate", "MINIMAP"],
	]
	var y := -262.0
	for row in cycle_rows:
		var key: String = row[0]
		var label := TryHardsUiKit.centred_label(_root, vp, scale, row[1],
			Vector2(-300, y), Vector2(380, 40), 28)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var b := TryHardsUiKit.centred_button(_root, vp, scale, "",
			Vector2(200, y), Vector2(360, 56), 26, false)
		b.pressed.connect(func() -> void: _on_hud_cycle(key))
		_hud_buttons[key] = b
		y += 60.0
	var slider_rows: Array = [
		["crosshair_size", 0.5, 2.0, 0.05, settings.crosshair_size],
		["crosshair_gap", 0.0, 12.0, 0.5, settings.crosshair_gap],
		["damage_number_size", 0.6, 1.6, 0.05, settings.damage_number_size],
		["crosshair_opacity", 0.2, 1.0, 0.05, settings.crosshair_opacity],
		["crosshair_thickness", 0.5, 2.0, 0.05, settings.crosshair_thickness],
	]
	for row in slider_rows:
		var key2: String = row[0]
		var r := _compact_row(vp, scale, "", y, float(row[1]),
			float(row[2]), float(row[3]), float(row[4]))
		_hud_labels[key2] = r["label"]
		(r["slider"] as HSlider).value_changed.connect(
			func(v: float) -> void: _on_hud_slider(key2, v))
		y += 52.0
	_refresh_hud()
	var close := TryHardsUiKit.centred_button(_root, vp, scale, "CLOSE", Vector2(0, y + 36.0), Vector2(300, 80), 44)
	close.pressed.connect(_on_close_pressed)

func _on_hud_cycle(key: String) -> void:
	match key:
		"crosshair_color_idx":
			settings.crosshair_color_idx = (settings.crosshair_color_idx + 1) \
				% TryHardsSettings.CROSSHAIR_COLORS.size()
		"crosshair_dot":
			settings.crosshair_dot = not settings.crosshair_dot
		"crosshair_outline":
			settings.crosshair_outline = not settings.crosshair_outline
		"hitmarker_style":
			settings.hitmarker_style = (settings.hitmarker_style + 1) % 4
		"damage_number_style":
			settings.set_damage_number_style(
				(settings.damage_number_style + 1) % 3)
		"minimap_rotate":
			settings.minimap_rotate = not settings.minimap_rotate
	_refresh_hud()
	_emit_changed()

func _on_hud_slider(key: String, value: float) -> void:
	settings.set(key, value)
	_refresh_hud()
	_emit_changed()

func _refresh_hud() -> void:
	for key in _hud_buttons:
		var b: Button = _hud_buttons[key]
		match key:
			"crosshair_color_idx":
				b.text = TryHardsSettings.CROSSHAIR_COLOR_NAMES[settings.crosshair_color_idx]
			"crosshair_dot":
				b.text = "ON" if settings.crosshair_dot else "OFF"
			"crosshair_outline":
				b.text = "ON" if settings.crosshair_outline else "OFF"
			"hitmarker_style":
				b.text = ["CLASSIC", "X ONLY", "PLUS", "OFF"][settings.hitmarker_style]
			"damage_number_style":
				b.text = ["ACCUMULATED", "CLASSIC", "OFF"][settings.damage_number_style]
			"minimap_rotate":
				b.text = "ROTATE" if settings.minimap_rotate else "NORTH-UP"
	if _hud_labels.has("crosshair_size"):
		(_hud_labels["crosshair_size"] as Label).text = "SIZE  %.2fx" % settings.crosshair_size
	if _hud_labels.has("crosshair_gap"):
		(_hud_labels["crosshair_gap"] as Label).text = "GAP  %dpx" % int(round(settings.crosshair_gap))
	if _hud_labels.has("damage_number_size"):
		(_hud_labels["damage_number_size"] as Label).text = "DMG SIZE  %.2fx" % settings.damage_number_size
	if _hud_labels.has("crosshair_opacity"):
		(_hud_labels["crosshair_opacity"] as Label).text = "OPACITY  %d%%" % int(round(settings.crosshair_opacity * 100.0))
	if _hud_labels.has("crosshair_thickness"):
		(_hud_labels["crosshair_thickness"] as Label).text = "THICKNESS  %.2fx" % settings.crosshair_thickness
	if _hud_preview != null:
		_hud_preview.apply_customisation(settings.crosshair_color(),
			settings.crosshair_size, settings.crosshair_gap,
			settings.crosshair_dot, settings.crosshair_outline,
			settings.hitmarker_style, settings.crosshair_opacity,
			settings.crosshair_thickness)


## LOG page (Phase 9): local telemetry/crash log — tail view,
## size, refresh + clear. The log never leaves the device (no
## upload anywhere in TelemetryLog); this page is how Patrick
## reads it after a bad session or a crash.
func _build_log(vp: Viewport, scale: float) -> void:
	TryHardsUiKit.centred_label(_root, vp, scale,
		"TELEMETRY LOG (LOCAL ONLY, NEVER UPLOADED)",
		Vector2(0, -405), Vector2(1200, 48), 36)
	_log_status = TryHardsUiKit.centred_label(_root, vp, scale, "",
		Vector2(0, -352), Vector2(1200, 36), 24)
	_log_label = TryHardsUiKit.centred_label(_root, vp, scale, "",
		Vector2(0, -40), Vector2(1560, 560), 20)
	_log_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_log_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_log_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_log_label.clip_text = true
	var refresh := TryHardsUiKit.centred_button(_root, vp, scale,
		"REFRESH", Vector2(-330, 320), Vector2(300, 72), 30, false)
	refresh.pressed.connect(_refresh_log)
	var clear := TryHardsUiKit.centred_button(_root, vp, scale,
		"CLEAR LOG", Vector2(0, 320), Vector2(300, 72), 30, false)
	clear.pressed.connect(_on_clear_log)
	var close := TryHardsUiKit.centred_button(_root, vp, scale,
		"CLOSE", Vector2(330, 320), Vector2(300, 80), 44)
	close.pressed.connect(_on_close_pressed)
	_refresh_log()

func _refresh_log() -> void:
	if _log_label != null:
		_log_label.text = TelemetryLog.read_tail(17)
	if _log_status != null:
		_log_status.text = "%s   %d KB   SESSION %s" % [
			TelemetryLog.log_path(),
			TelemetryLog.size_bytes() / 1024,
			"RUNNING" if TelemetryLog.session_active() else "OFF"]

func _on_clear_log() -> void:
	TelemetryLog.clear()
	_refresh_log()

func _refresh_labels() -> void:
	_sens_label.text = "LOOK SENSITIVITY  %.2fx" % settings.look_sensitivity
	_fov_label.text = "HIP FOV  %d" % int(settings.hip_fov)
	_vol_label.text = "VOLUME  %d%%" % int(round(settings.volume * 100.0))

func _refresh_buttons() -> void:
	for i in _gfx_buttons.size():
		_set_selected(_gfx_buttons[i], settings.graphics == i)
	for i in _fps_buttons.size():
		_set_selected(_fps_buttons[i],
			settings.frame_rate == TryHardsSettings.FRAME_RATES[i])

func _set_selected(b: Button, selected: bool) -> void:
	UiFlagship.style_button(b, "selected" if selected else "ghost")

func _on_sens_changed(value: float) -> void:
	settings.look_sensitivity = value
	_refresh_labels()
	_emit_changed()

func _on_fov_changed(value: float) -> void:
	settings.hip_fov = value
	_refresh_labels()
	_emit_changed()

func _on_vol_changed(value: float) -> void:
	settings.volume = value
	settings.apply_volume()
	_refresh_labels()
	_emit_changed()

func _on_graphics_pressed(level: int) -> void:
	settings.graphics = level
	settings.graphics_persist = level # player choice: this is what save() persists
	_refresh_buttons()
	_emit_changed()

func _on_fps_pressed(fps: int) -> void:
	settings.frame_rate = fps
	_refresh_buttons()
	_emit_changed()

func _on_close_pressed() -> void:
	settings.save()
	visible = false

func _emit_changed() -> void:
	# Persist on EVERY change, not only CLOSE — a slider drag then
	# app kill must not lose the value (Patrick 2026-12-13).
	if settings != null:
		settings.save()
	if on_changed.is_valid():
		on_changed.call()

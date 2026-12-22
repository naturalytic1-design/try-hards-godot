## TryHardsUiKit — shared look + layout helpers for the UI stream's screens.
## One place for the CoD-grade look (black plates, white ink, orange
## accent, cyan secondary — never yellow, never green) and the
## 1920x1080 landscape reference space every screen lays out in:
## scale = viewport height / 1080, positions centre-relative.
## Every screen rebuilds from the LIVE viewport size on size_changed
## (the BUILD 4/5 lesson: a phone's window size is still settling at
## _ready, so a layout built once from the startup size lands off-screen).
## No state here — only static builders, so GUT tests can use them too.
class_name TryHardsUiKit
extends RefCounted

# Display face: condensed grotesque (BO6/WZ/CODM language). The old
# JetBrains Mono everywhere read as a terminal — Patrick: "writing
# trash" (2026-12-21). Mono survives only for code-like text (IPs).
const DISPLAY_FONT: Font = preload("res://fonts/BarlowCondensed-SemiBold.ttf")
const DISPLAY_FONT_BOLD: Font = preload("res://fonts/BarlowCondensed-Bold.ttf")
const DISPLAY_FONT_MEDIUM: Font = preload("res://fonts/BarlowCondensed-Medium.ttf")
const MONO_FONT: Font = preload("res://fonts/JetBrainsMono-Bold.ttf")
const COL_BG := Color(0.04, 0.04, 0.04, 0.20) # translucent: the arena shows through the menu
const COL_PANEL := Color(0.03, 0.04, 0.05, 0.55) # CODM lobby: translucent tiles over scene, not solid boxes
const COL_INK := Color(0.93, 0.93, 0.93)
const COL_MUTE := Color(0.54, 0.54, 0.54)
const COL_ACCENT := Color(1.0, 0.30, 0.0)
const COL_ACCENT_LIGHT := Color(1.0, 0.55, 0.25)
const COL_OK := Color(0.0, 0.85, 1.0) # cyan, palette-locked
const COL_GHOST_BG := Color(0.05, 0.07, 0.09, 0.45)
const COL_BORDER := Color(0.55, 0.65, 0.72, 0.35)

# Reference-space height every screen is laid out in (touch_ui.gd's rule).
const REF_HEIGHT := 1080.0

static func scale_factor(vp: Viewport) -> float:
	if vp == null:
		return 1.0
	return maxf(vp.get_visible_rect().size.y / REF_HEIGHT, 0.25)

## Half the visible width in reference units (960 at 16:9, 1200 on a
## 20:9 phone). Screens anchor columns to ±half_width so a wide
## phone gets edge-to-edge plates instead of a 16:9 layout floating
## in dead margins (BO6 wave 3 lobby pass, 2026-12-21).
static func half_width(vp: Viewport, scale: float) -> float:
	if vp == null or scale <= 0.0:
		return 960.0
	return vp.get_visible_rect().size.x * 0.5 / scale

## Section header: orange tick + bold condensed label, left-aligned
## from ref_pos (the tick's centre). Returns the label.
static func section_header(parent: Control, vp: Viewport, scale: float, text: String, ref_pos: Vector2, font_size: int = 36) -> Label:
	accent_bar(parent, scale, ref_pos, Vector2(8, font_size))
	var l := centred_label(parent, vp, scale, text, ref_pos + Vector2(176, 0), Vector2(340, font_size + 8), font_size, COL_INK, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func to_screen(vp: Viewport, ref_pos: Vector2, scale: float) -> Vector2:
	var size: Vector2 = vp.get_visible_rect().size
	return Vector2(size.x / 2.0 + ref_pos.x * scale, size.y / 2.0 + ref_pos.y * scale)

static func label(text: String, font_size: int, color: Color = COL_INK, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_font_override("font", DISPLAY_FONT_BOLD if bold else DISPLAY_FONT)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

## A centred label in reference space: ref_pos is the CENTRE of the
## label (not its top-left), ref_size its size; both scaled by `scale`.
static func centred_label(parent: Control, vp: Viewport, scale: float, text: String, ref_pos: Vector2, ref_size: Vector2, font_size: int, color: Color = COL_INK, bold: bool = false) -> Label:
	var l := label(text, int(font_size * scale), color, bold)
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.position = (ref_pos - ref_size / 2.0) * scale
	l.size = ref_size * scale
	parent.add_child(l)
	return l

static func button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(2) # BO6 plates are sharp, not app-rounded
	s.set_border_width_all(2)
	s.border_color = border
	return s

## CoD card plate: dark slab, thick left accent bar (the selection
## read), slight forward skew so cards lean into the action instead
## of sitting like app tiles. Text/children stay unskewed.
static func card_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(2)
	s.set_border_width_all(2)
	s.border_color = border
	s.skew = Vector2(-0.045, 0.0)
	s.content_margin_left = 22.0 # icons inset from the spine, never clipped
	return s

## Thin progress track + fill (XP bar language): returns the fill
## rect so callers can set its width from a real ratio.
static func progress_bar(parent: Control, vp: Viewport, scale: float, ref_pos: Vector2, ref_size: Vector2, ratio: float, fill: Color = COL_OK) -> ColorRect:
	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.14)
	track.set_anchors_preset(Control.PRESET_CENTER)
	track.position = (ref_pos - ref_size / 2.0) * scale
	track.size = ref_size * scale
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(track)
	var bar := ColorRect.new()
	bar.color = fill
	bar.set_anchors_preset(Control.PRESET_CENTER)
	bar.position = (ref_pos - ref_size / 2.0) * scale
	bar.size = Vector2(ref_size.x * clampf(ratio, 0.0, 1.0), ref_size.y) * scale
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bar)
	return bar

## Solid accent bar in reference space (section ticks, card spines).
static func accent_bar(parent: Control, scale: float, ref_pos: Vector2, ref_size: Vector2, color: Color = COL_ACCENT) -> ColorRect:
	var bar := ColorRect.new()
	bar.color = color
	bar.set_anchors_preset(Control.PRESET_CENTER)
	bar.position = (ref_pos - ref_size / 2.0) * scale
	bar.size = ref_size * scale
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bar)
	return bar

## A thumb-friendly button in reference space: ref_pos is the CENTRE
## of the button, ref_size its size (min 80 ref px tall — ~50 screen
## px on a 720p phone, a real thumb target).
static func centred_button(parent: Control, vp: Viewport, scale: float, text: String, ref_pos: Vector2, ref_size: Vector2, font_size: int, primary: bool = true) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", int(font_size * scale))
	b.add_theme_font_override("font", DISPLAY_FONT_BOLD if primary else DISPLAY_FONT)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.set_anchors_preset(Control.PRESET_CENTER)
	b.position = (ref_pos - ref_size / 2.0) * scale
	b.size = ref_size * scale
	if primary:
		b.add_theme_stylebox_override("normal", button_style(Color(1.0, 0.30, 0.0, 0.85), COL_ACCENT_LIGHT))
		b.add_theme_stylebox_override("hover", button_style(Color(1.0, 0.45, 0.10, 0.95), COL_ACCENT_LIGHT))
		b.add_theme_stylebox_override("pressed", button_style(Color(0.85, 0.22, 0.0, 0.95), COL_ACCENT_LIGHT))
	else:
		b.add_theme_stylebox_override("normal", button_style(COL_GHOST_BG, Color(0.45, 0.48, 0.52)))
		b.add_theme_stylebox_override("hover", button_style(Color(0.22, 0.26, 0.32, 0.95), Color(0.45, 0.48, 0.52)))
		b.add_theme_stylebox_override("pressed", button_style(Color(0.10, 0.12, 0.15, 0.95), Color(0.45, 0.48, 0.52)))
	parent.add_child(b)
	return b

static func panel(parent: Control, vp: Viewport, scale: float, ref_pos: Vector2, ref_size: Vector2) -> Panel:
	var p := Panel.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.position = (ref_pos - ref_size / 2.0) * scale
	p.size = ref_size * scale
	var style := StyleBoxFlat.new()
	style.bg_color = COL_PANEL
	style.set_corner_radius_all(3)
	style.set_border_width_all(2)
	style.border_color = COL_BORDER
	p.add_theme_stylebox_override("panel", style)
	parent.add_child(p)
	return p

static func full_rect_dim(parent: Control, alpha: float = 0.85) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.09, alpha)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(bg)
	return bg

## A solid disc texture (slider grabbers, joystick circles).
static func circle_texture(color: Color, px: int) -> ImageTexture:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	for y in range(px):
		for x in range(px):
			var dx: float = (float(x) + 0.5) / px - 0.5
			var dy: float = (float(y) + 0.5) / px - 0.5
			var d: float = sqrt(dx * dx + dy * dy) * 2.0
			var a: float = 0.0 if d >= 1.0 else clampf((1.0 - d) * 8.0, 0.0, 1.0)
			var c := color
			c.a *= a
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

## A thumb-friendly HSlider in reference space: ref_pos is the CENTRE
## of the slider. Thick track + a large round grabber (the old 14 px
## grabber was unusable with a thumb).
static func slider(parent: Control, vp: Viewport, scale: float, ref_pos: Vector2, ref_size: Vector2, min_v: float, max_v: float, step: float, value: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.set_anchors_preset(Control.PRESET_CENTER)
	s.position = (ref_pos - ref_size / 2.0) * scale
	s.size = ref_size * scale
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.35, 0.38, 0.42)
	track.set_corner_radius_all(6)
	track.content_margin_top = 6.0
	track.content_margin_bottom = 6.0
	s.add_theme_stylebox_override("slider", track)
	var grabber := circle_texture(Color(1.0, 0.30, 0.0), 48)
	s.add_theme_icon_override("grabber", grabber)
	s.add_theme_icon_override("grabber_highlight", grabber)
	parent.add_child(s)
	# Patrick bug (2026-12-13): ALL settings sliders dead on phone.
	# Root cause proven headless: project has
	# emulate_mouse_from_touch=false (gameplay reads real touch), and
	# HSlider only handles mouse events — touch drags never move it.
	# Handle real touch here: tap/drag anywhere on the track sets the
	# value from the touch x (gui_input positions are slider-local).
	var touch_state := {"index": -1}
	s.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			var t := event as InputEventScreenTouch
			if t.pressed:
				touch_state["index"] = t.index
				_slider_touch_to(s, t.position.x)
				s.accept_event()
			elif t.index == int(touch_state["index"]):
				touch_state["index"] = -1
				s.accept_event()
		elif event is InputEventScreenDrag:
			var d := event as InputEventScreenDrag
			if d.index == int(touch_state["index"]):
				_slider_touch_to(s, d.position.x)
				s.accept_event()
	)
	return s

static func _slider_touch_to(s: HSlider, local_x: float) -> void:
	if s.size.x <= 0.0 or not s.editable:
		return
	var ratio := clampf(local_x / s.size.x, 0.0, 1.0)
	# Setting value emits value_changed (snapped to step), so the
	# panel handlers apply + persist exactly as a mouse drag does.
	s.value = s.min_value + ratio * (s.max_value - s.min_value)

# --- Cut-plate icon system (2026-12-22) -------------------------------
# 64 original SVG icons in assets/ui/icons/ (generator:
# tools/gen_ui_icons.py, reference sheet in the ui-icons-dec22 work
# folder). Language: white silhouette + one orange wedge, chamfered
# plates, 128x128 viewBox, readable at 40 px. Screens should ask
# here by NAME instead of hard-coding paths, so a rename is one edit.
# Tint via modulate: white stays the tint, the orange wedge darkens
# with it (use Color.WHITE for the full flagship look).
const ICON_DIR := "res://assets/ui/icons/"
const ICONS := {
	"ads": "ads.svg",
	"ammo": "ammo.svg",
	"armour": "armour.svg",
	"avatar": "avatar.svg",
	"class_ar": "class_ar.svg",
	"class_lmg": "class_lmg.svg",
	"class_marksman": "class_marksman.svg",
	"class_pistol": "class_pistol.svg",
	"class_shotgun": "class_shotgun.svg",
	"class_smg": "class_smg.svg",
	"class_sniper": "class_sniper.svg",
	"crouch": "crouch.svg",
	"fire": "fire.svg",
	"gear": "gear.svg",
	"health": "health.svg",
	"jump": "jump.svg",
	"knife": "knife.svg",
	"loadout": "loadout.svg",
	"medal_bloodthirsty": "medal_bloodthirsty.svg",
	"medal_brutal": "medal_brutal.svg",
	"medal_buzzkill": "medal_buzzkill.svg",
	"medal_comeback": "medal_comeback.svg",
	"medal_double_kill": "medal_double_kill.svg",
	"medal_first_blood": "medal_first_blood.svg",
	"medal_fury_kill": "medal_fury_kill.svg",
	"medal_headshot": "medal_headshot.svg",
	"medal_kill_confirmed": "medal_kill_confirmed.svg",
	"medal_long_shot": "medal_long_shot.svg",
	"medal_merciless": "medal_merciless.svg",
	"medal_nuclear": "medal_nuclear.svg",
	"medal_point_blank": "medal_point_blank.svg",
	"medal_quad_kill": "medal_quad_kill.svg",
	"medal_relentless": "medal_relentless.svg",
	"medal_revenge": "medal_revenge.svg",
	"medal_ruthless": "medal_ruthless.svg",
	"medal_tag_denied": "medal_tag_denied.svg",
	"medal_triple_kill": "medal_triple_kill.svg",
	"mode_domination": "mode_domination.svg",
	"mode_ffa": "mode_ffa.svg",
	"mode_gun_game": "mode_gun_game.svg",
	"mode_hardpoint": "mode_hardpoint.svg",
	"mode_kill_confirmed": "mode_kill_confirmed.svg",
	"mode_lan": "mode_lan.svg",
	"mode_tdm": "mode_tdm.svg",
	"mode_training": "mode_training.svg",
	"nades": "nades.svg",
	"play": "play.svg",
	"reload": "reload.svg",
	"set_audio": "set_audio.svg",
	"set_controls": "set_controls.svg",
	"set_gfx": "set_gfx.svg",
	"set_gyro": "set_gyro.svg",
	"set_hud": "set_hud.svg",
	"set_log": "set_log.svg",
	"set_profiles": "set_profiles.svg",
	"set_sens": "set_sens.svg",
	"slide": "slide.svg",
	"sprint": "sprint.svg",
	"swap": "swap.svg",
	"target": "target.svg",
	"uav": "uav.svg",
	"uav_advanced": "uav_advanced.svg",
	"wifi": "wifi.svg",
	"xp": "xp.svg",
}
static var _icon_cache: Dictionary = {}

static func icon_names() -> Array:
	var names := ICONS.keys()
	names.sort()
	return names

static func icon_path(icon_name: String) -> String:
	if not ICONS.has(icon_name):
		return ""
	return ICON_DIR + String(ICONS[icon_name])

static func icon_texture(icon_name: String) -> Texture2D:
	if _icon_cache.has(icon_name):
		return _icon_cache[icon_name]
	var path := icon_path(icon_name)
	if path == "":
		return null
	var tex: Texture2D = load(path)
	_icon_cache[icon_name] = tex
	return tex

## Centred icon in reference space (ref_pos = centre, like labels).
static func icon_rect(parent: Control, vp: Viewport, scale: float, icon_name: String, ref_pos: Vector2, ref_size: Vector2, tint: Color = Color.WHITE) -> TextureRect:
	var r := TextureRect.new()
	r.texture = icon_texture(icon_name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.modulate = tint
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_CENTER)
	r.position = (ref_pos - ref_size / 2.0) * scale
	r.size = ref_size * scale
	parent.add_child(r)
	return r

## Put an icon on an existing button (menu/HUD plates).
static func set_button_icon(button: Button, icon_name: String, tint: Color = Color.WHITE) -> void:
	button.icon = icon_texture(icon_name)
	button.expand_icon = true
	button.add_theme_color_override("icon_normal_color", tint)
	button.add_theme_color_override("icon_hover_color", tint)
	button.add_theme_color_override("icon_pressed_color", tint)

## MatchController.GameMode order: FFA, HARDPOINT, TDM, DOMINATION,
## KILL_CONFIRMED, GUN_GAME. String keys ("tdm", "hardpoint", ...)
## and lobby keys ("training", "lan") work too. "" = unknown.
static func mode_icon_name(mode: Variant) -> String:
	if mode is int:
		var by_index := ["mode_ffa", "mode_hardpoint", "mode_tdm",
			"mode_domination", "mode_kill_confirmed", "mode_gun_game"]
		return by_index[mode] if mode >= 0 and mode < by_index.size() else ""
	var key := String(mode).to_lower().replace(" ", "_").replace("-", "_")
	var aliases := {"ffa": "mode_ffa", "free_for_all": "mode_ffa",
		"tdm": "mode_tdm", "team_deathmatch": "mode_tdm",
		"hardpoint": "mode_hardpoint", "domination": "mode_domination",
		"kill_confirmed": "mode_kill_confirmed", "gun_game": "mode_gun_game",
		"training": "mode_training", "lan": "mode_lan", "wifi": "mode_lan"}
	return String(aliases.get(key, ""))

## Weapon class from a GunData class string / display name fragment
## ("ASSAULT RIFLE", "sniper", "LIGHT MACHINE GUN", ...). "" unknown.
static func weapon_class_icon_name(weapon_class: String) -> String:
	var key := weapon_class.to_lower()
	if key.contains("sniper"):
		return "class_sniper"
	if key.contains("marksman"):
		return "class_marksman"
	if key.contains("shotgun"):
		return "class_shotgun"
	if key.contains("submachine") or key.contains("smg"):
		return "class_smg"
	if key.contains("machine") or key.contains("lmg"):
		return "class_lmg"
	if key.contains("pistol"):
		return "class_pistol"
	if key.contains("knife") or key.contains("melee"):
		return "knife"
	if key.contains("grenade"):
		return "nades"
	if key.contains("assault") or key.contains("rifle") or key == "ar":
		return "class_ar"
	return ""

## RewardLayer medal id ("double_kill", "nuclear", ...) -> icon name.
static func medal_icon_name(medal_id: String) -> String:
	var icon_name := "medal_" + medal_id.to_lower()
	return icon_name if ICONS.has(icon_name) else ""

## SettingsPanel page index (MAIN SENS GYRO GFX CTRL PROFILES HUD
## AUDIO LOG) or page name -> icon name. "" = unknown.
static func settings_icon_name(page: Variant) -> String:
	var by_index := ["gear", "set_sens", "set_gyro", "set_gfx",
		"set_controls", "set_profiles", "set_hud", "set_audio", "set_log"]
	if page is int:
		return by_index[page] if page >= 0 and page < by_index.size() else ""
	var key := String(page).to_lower()
	var aliases := {"main": "gear", "sens": "set_sens", "gyro": "set_gyro",
		"gfx": "set_gfx", "graphics": "set_gfx", "ctrl": "set_controls",
		"controls": "set_controls", "profiles": "set_profiles",
		"hud": "set_hud", "audio": "set_audio", "log": "set_log"}
	return String(aliases.get(key, ""))

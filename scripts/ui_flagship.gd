## UiFlagship — flagship meta-screen skin (Patrick, 2026-12-22:
## reference-first, 8/10 bar). Design language from the generated
## refs in ~/workspace/ui-meta-dec22/refs/: dark gunmetal glass,
## cyan primary accent, condensed uppercase type, hairline rules,
## segmented pills, slider + value chip, ranked rows with a lit
## local row. No yellow, ever. Shared by settings_panel,
## match_end_ui, scoreboard and join_ui only — lobby/loadout/
## touch_ui keep their own skin and are not touched by this file.
## Layout stays in TryHardsUiKit's 1920x1080 centre-relative
## reference space; this file only paints.
class_name UiFlagship
extends RefCounted

const CYAN := Color(0.0, 0.85, 1.0)
const CYAN_BRIGHT := Color(0.45, 0.96, 1.0)
const CYAN_DEEP := Color(0.0, 0.45, 0.62)
const INK := Color(0.96, 0.98, 1.0)
const MUTE := Color(0.58, 0.66, 0.74)
const FAINT := Color(0.36, 0.44, 0.52)
const GLASS := Color(0.030, 0.055, 0.080, 0.94)
const GLASS_LIFT := Color(0.055, 0.095, 0.130, 0.96)
const EDGE := Color(0.14, 0.38, 0.48, 0.9)
const EDGE_SOFT := Color(0.16, 0.24, 0.32, 0.9)
const DARK_TEXT := Color(0.01, 0.07, 0.10)
const DANGER := Color(1.0, 0.32, 0.26)
const BG := Color(0.012, 0.028, 0.045)

## Full-screen flagship backdrop: deep blue-black base, a lighter
## horizon band, faint diagonal slashes leaning right, a vertical
## hairline grid and a bottom vignette. Replaces the flat dim.
static func backdrop(parent: Control, scale: float, alpha: float = 0.97) -> void:
	var base := ColorRect.new()
	base.color = Color(BG, alpha)
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(base)
	# Horizon glow band across the upper third.
	var band := ColorRect.new()
	band.color = Color(0.05, 0.16, 0.22, 0.55 * alpha)
	band.set_anchors_preset(Control.PRESET_CENTER)
	band.position = Vector2(-1400, -540) * scale
	band.size = Vector2(2800, 430) * scale
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(band)
	# Diagonal slashes (the refs' leaning light streaks).
	for i in 5:
		var slash := ColorRect.new()
		slash.color = Color(CYAN, (0.055 if i % 2 == 0 else 0.028) * alpha)
		slash.set_anchors_preset(Control.PRESET_CENTER)
		slash.position = Vector2(240.0 + i * 230.0, -620) * scale
		slash.size = Vector2(64 if i % 2 == 0 else 26, 1300) * scale
		slash.rotation = 0.42
		slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(slash)
	# Faint vertical grid hairlines.
	for i in range(-4, 5):
		var line := ColorRect.new()
		line.color = Color(CYAN, 0.045 * alpha)
		line.set_anchors_preset(Control.PRESET_CENTER)
		line.position = Vector2(i * 240.0, -540) * scale
		line.size = Vector2(1.5, 1080) * scale
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(line)
	# Bottom vignette so footer controls sit on near-black.
	var vig := ColorRect.new()
	vig.color = Color(0, 0, 0, 0.42 * alpha)
	vig.set_anchors_preset(Control.PRESET_CENTER)
	vig.position = Vector2(-1400, 300) * scale
	vig.size = Vector2(2800, 260) * scale
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(vig)
	# Cyan hairline along the very top edge.
	var top := ColorRect.new()
	top.color = Color(CYAN, 0.55 * alpha)
	top.anchor_right = 1.0
	top.offset_bottom = maxf(2.0, 3.0 * scale)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(top)

static func glass_style(lift: bool = false, edge: Color = EDGE_SOFT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = GLASS_LIFT if lift else GLASS
	s.set_corner_radius_all(6)
	s.set_border_width_all(2)
	s.border_color = edge
	s.shadow_color = Color(0, 0, 0, 0.55)
	s.shadow_size = 14
	s.shadow_offset = Vector2(0, 6)
	return s

## Glass panel in reference space (centre + size), optional cyan
## left spine — the selection read from the refs.
static func glass(parent: Control, scale: float, ref_pos: Vector2,
		ref_size: Vector2, spine: bool = false, lift: bool = false) -> Panel:
	var p := Panel.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.position = (ref_pos - ref_size / 2.0) * scale
	p.size = ref_size * scale
	p.add_theme_stylebox_override("panel", glass_style(lift, EDGE if spine else EDGE_SOFT))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	if spine:
		var bar := ColorRect.new()
		bar.color = CYAN
		bar.set_anchors_preset(Control.PRESET_CENTER)
		bar.position = (ref_pos - ref_size / 2.0) * scale
		bar.size = Vector2(6, ref_size.y) * scale
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(bar)
	return p

static func accent_bar_cyan(parent: Control, scale: float, ref_pos: Vector2, ref_size: Vector2) -> ColorRect:
	var bar := ColorRect.new()
	bar.color = CYAN
	bar.set_anchors_preset(Control.PRESET_CENTER)
	bar.position = (ref_pos - ref_size / 2.0) * scale
	bar.size = ref_size * scale
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bar)
	return bar

static func hairline(parent: Control, scale: float, ref_pos: Vector2,
		width: float, color: Color = Color(0.35, 0.55, 0.65, 0.35)) -> ColorRect:
	var l := ColorRect.new()
	l.color = color
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.position = (ref_pos - Vector2(width / 2.0, 1)) * scale
	l.size = Vector2(width, 2) * scale
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

## Eyebrow + title + cyan slash underline, left-aligned from
## ref_pos (the title's left edge, vertically centred on it).
static func header(parent: Control, vp: Viewport, scale: float, ref_pos: Vector2,
		title: String, eyebrow: String, title_px: int = 64) -> void:
	if eyebrow != "":
		var e := TryHardsUiKit.centred_label(parent, vp, scale, eyebrow,
			ref_pos + Vector2(320, -title_px * 0.72), Vector2(640, 34), 24, CYAN, true)
		e.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := TryHardsUiKit.centred_label(parent, vp, scale, title,
		ref_pos + Vector2(340, 0), Vector2(680, title_px + 16), title_px, INK, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var slash := ColorRect.new()
	slash.color = CYAN
	slash.set_anchors_preset(Control.PRESET_CENTER)
	slash.position = (ref_pos + Vector2(2, title_px * 0.62)) * scale
	slash.size = Vector2(150, 6) * scale
	slash.rotation = -0.06
	slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(slash)

static func _btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(5)
	s.set_border_width_all(2)
	s.border_color = border
	s.content_margin_left = 26.0
	s.content_margin_right = 26.0
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 8
	s.shadow_offset = Vector2(0, 4)
	return s

## kind: "primary" (cyan fill, dark text), "selected" (same read
## for segmented/toggle state), "ghost" (glass + soft edge),
## "danger" (dark red edge). Hover/pressed/focus included so no
## state falls back to the engine theme.
static func style_button(b: Button, kind: String) -> void:
	var normal: StyleBoxFlat
	var hover: StyleBoxFlat
	var pressed: StyleBoxFlat
	var font_col := INK
	match kind:
		"primary", "selected":
			normal = _btn_style(Color(0.0, 0.78, 0.95, 0.97), CYAN_BRIGHT)
			hover = _btn_style(Color(0.15, 0.88, 1.0, 1.0), CYAN_BRIGHT)
			pressed = _btn_style(Color(0.0, 0.62, 0.78, 1.0), CYAN)
			font_col = DARK_TEXT
		"danger":
			normal = _btn_style(Color(0.10, 0.04, 0.04, 0.92), Color(0.55, 0.20, 0.18))
			hover = _btn_style(Color(0.16, 0.05, 0.05, 0.96), DANGER)
			pressed = _btn_style(Color(0.08, 0.03, 0.03, 0.96), DANGER)
			font_col = Color(1.0, 0.72, 0.68)
		_:
			normal = _btn_style(Color(0.045, 0.075, 0.105, 0.92), EDGE_SOFT)
			hover = _btn_style(Color(0.07, 0.12, 0.16, 0.96), EDGE)
			pressed = _btn_style(Color(0.02, 0.10, 0.14, 0.97), CYAN_DEEP)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", _btn_style(Color(0, 0, 0, 0), CYAN))
	b.add_theme_stylebox_override("disabled", _btn_style(Color(0.04, 0.05, 0.06, 0.7), EDGE_SOFT))
	b.add_theme_color_override("font_color", font_col)
	b.add_theme_color_override("font_hover_color", font_col)
	b.add_theme_color_override("font_pressed_color", font_col)
	b.add_theme_color_override("font_focus_color", font_col)
	b.add_theme_color_override("font_disabled_color", FAINT)

## Ring grabber: cyan ring, dark core — the refs' slider knob.
static func ring_texture(px: int = 44) -> ImageTexture:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	for y in px:
		for x in px:
			var dx := (float(x) + 0.5) / px - 0.5
			var dy := (float(y) + 0.5) / px - 0.5
			var d := sqrt(dx * dx + dy * dy) * 2.0
			var c := Color(0, 0, 0, 0)
			if d < 0.98:
				if d > 0.62:
					c = Color(CYAN_BRIGHT, clampf((0.98 - d) * 10.0, 0.0, 1.0))
				elif d > 0.30:
					c = Color(0.02, 0.10, 0.14, 1.0)
				else:
					c = Color(CYAN, 1.0)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

## Thin dark track, cyan filled portion, ring grabber.
static func style_slider(s: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.16, 0.22, 0.28, 0.95)
	track.set_corner_radius_all(3)
	track.content_margin_top = 4.0
	track.content_margin_bottom = 4.0
	s.add_theme_stylebox_override("slider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = CYAN
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 4.0
	fill.content_margin_bottom = 4.0
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	var ring := ring_texture()
	s.add_theme_icon_override("grabber", ring)
	s.add_theme_icon_override("grabber_highlight", ring)
	s.add_theme_icon_override("grabber_disabled", ring)

static func style_line_edit(le: LineEdit, scale: float) -> void:
	var normal := _btn_style(Color(0.02, 0.04, 0.06, 0.96), EDGE_SOFT)
	var focus := _btn_style(Color(0.02, 0.06, 0.09, 0.98), CYAN)
	le.add_theme_stylebox_override("normal", normal)
	le.add_theme_stylebox_override("focus", focus)
	le.add_theme_color_override("font_color", INK)
	le.add_theme_color_override("font_placeholder_color", FAINT)
	le.add_theme_color_override("caret_color", CYAN)
	le.add_theme_color_override("selection_color", Color(CYAN_DEEP, 0.7))
	le.add_theme_constant_override("caret_width", maxi(2, int(3.0 * scale)))

## Value chip: bordered box with a centred number (refs' slider
## value readout). Returns the label so callers can update it.
static func value_chip(parent: Control, vp: Viewport, scale: float,
		ref_pos: Vector2, ref_size: Vector2, text: String, px: int = 30) -> Label:
	glass(parent, scale, ref_pos, ref_size, false, true)
	var l := TryHardsUiKit.centred_label(parent, vp, scale, text, ref_pos,
		ref_size, px, CYAN_BRIGHT, true)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## Re-skin an already-built screen tree in place: buttons (primary
## by name/text, selected detected from the old orange fill),
## sliders, line edits, panels and orange accent rects. Lets the
## dense settings pages keep their proven layout + logic and only
## change clothes. Call AFTER the page is built.
static func restyle(root: Node) -> void:
	for node in root.find_children("*", "", true, false):
		if node is Button:
			var b := node as Button
			var kind := "ghost"
			if b.name in ["PlayAgainButton", "JoinIpButton"] or \
					b.text in ["CLOSE", "JOIN", "PLAY AGAIN", "CONNECT"]:
				kind = "primary"
			elif b.text in ["RESET ALL SETTINGS", "CLEAR LOG"] or \
					b.text.begins_with("TAP AGAIN"):
				kind = "danger"
			else:
				var sb := b.get_theme_stylebox("normal") as StyleBoxFlat
				if sb != null and ((sb.bg_color.r > 0.9 and sb.bg_color.g < 0.5) or
						(sb.bg_color.b > 0.8 and sb.bg_color.g > 0.6 and sb.bg_color.r < 0.2)):
					kind = "selected" # old orange or flagship cyan fill
			style_button(b, kind)
		elif node is HSlider:
			style_slider(node as HSlider)
		elif node is LineEdit:
			style_line_edit(node as LineEdit, 1.0)
		elif node is Panel and not node.name.begins_with("KeepStyle"):
			(node as Panel).add_theme_stylebox_override("panel", glass_style())
		elif node is ColorRect:
			var r := node as ColorRect
			# Old orange accents become cyan, alpha preserved.
			if r.color.r > 0.9 and r.color.g > 0.15 and r.color.g < 0.5 and r.color.b < 0.15:
				r.color = Color(CYAN, r.color.a)
		elif node is Label:
			var l := node as Label
			l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
			l.add_theme_constant_override("shadow_offset_x", 0)
			l.add_theme_constant_override("shadow_offset_y", 2)

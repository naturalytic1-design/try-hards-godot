## LoadoutUI — the BO6 gunsmith / loadout screen (wave 3 rebuild,
## 2026-12-21; design: docs/bo6-gunsmith-design-dec21.md).
##
## CoD-grade read: Barlow Condensed, black cut-corner plates with a
## skewed spine, orange selection, cyan gains / orange losses, never
## yellow. Slot cards sit in gun order (optic/muzzle/barrel/grip/
## laser/ammo/stock); tapping cycles the slot. Stat bars show the
## effective build against a stock tick — the delta segment is the
## trade you are making, visible before you commit.
##
## API unchanged: setup(loadout[, progress]), show/hide_loadout(),
## signals loadout_changed / closed / deploy_requested. The screen
## never saves; the menu owns persistence (LoadoutStore).
class_name LoadoutUI
extends CanvasLayer

signal loadout_changed(loadout: Loadout)
signal closed
signal deploy_requested

const COL_BG := Color(0.027, 0.035, 0.043, 1.0)
const COL_PLATE := Color(0.075, 0.085, 0.10, 0.97)
const COL_PLATE_SEL := Color(1.0, 0.30, 0.0, 0.95)
const COL_CYAN := Color(0.0, 0.85, 1.0)
const COL_ORANGE := Color(1.0, 0.30, 0.0)
const COL_MUTE := Color(0.55, 0.58, 0.62)

const WEAPON_NAMES := {
	WeaponDefs.WeaponKind.AK: "AK",
	WeaponDefs.WeaponKind.MP5: "MP5",
	WeaponDefs.WeaponKind.GLOCK: "GLOCK",
	WeaponDefs.WeaponKind.COLT1911: "1911",
	WeaponDefs.WeaponKind.PUMP_SHOTGUN: "PUMP SG",
	WeaponDefs.WeaponKind.MAG_SHOTGUN: "MAG SG",
	WeaponDefs.WeaponKind.SEMI_SHOTGUN: "SEMI SG",
	WeaponDefs.WeaponKind.CHASSIS_SNIPER: "CHASSIS",
	WeaponDefs.WeaponKind.WOOD_SNIPER: "WOOD SNP",
	WeaponDefs.WeaponKind.BATTLE_MARKSMAN: "MARKSMAN",
	WeaponDefs.WeaponKind.GPMG: "GPMG",
	WeaponDefs.WeaponKind.BULLPUP_SMG: "BULLPUP",
	WeaponDefs.WeaponKind.CLASSIC_SMG: "CLASSIC",
	WeaponDefs.WeaponKind.FOLDING_SMG: "FOLDING",
	WeaponDefs.WeaponKind.MEGA_AR: "MEGA AR",
	WeaponDefs.WeaponKind.SHORT_CARBINE: "CARBINE",
	WeaponDefs.WeaponKind.SERVICE_PISTOL: "SERVICE",
}
const GUN_KINDS: Array[int] = [
	WeaponDefs.WeaponKind.AK, WeaponDefs.WeaponKind.MP5,
	WeaponDefs.WeaponKind.GLOCK, WeaponDefs.WeaponKind.COLT1911,
	WeaponDefs.WeaponKind.PUMP_SHOTGUN, WeaponDefs.WeaponKind.MAG_SHOTGUN,
	WeaponDefs.WeaponKind.SEMI_SHOTGUN,
	WeaponDefs.WeaponKind.CHASSIS_SNIPER, WeaponDefs.WeaponKind.WOOD_SNIPER,
	WeaponDefs.WeaponKind.BATTLE_MARKSMAN,
	WeaponDefs.WeaponKind.GPMG, WeaponDefs.WeaponKind.BULLPUP_SMG,
	WeaponDefs.WeaponKind.CLASSIC_SMG, WeaponDefs.WeaponKind.FOLDING_SMG,
	WeaponDefs.WeaponKind.MEGA_AR, WeaponDefs.WeaponKind.SHORT_CARBINE,
	WeaponDefs.WeaponKind.SERVICE_PISTOL,
]
const SLOT_TITLES := {
	"optic": "OPTIC", "muzzle": "MUZZLE", "barrel": "BARREL",
	"grip": "UNDERBARREL", "laser": "LASER", "ammo": "MAGAZINE",
	"stock": "STOCK",
}

## One stat bar: white fill = effective, tick = stock, segment
## between them cyan (gain) or orange (loss). Drawn, not textured.
class StatBar:
	extends Control
	var stock := 0.5
	var effective := 0.5
	func set_values(p_stock: float, p_eff: float) -> void:
		stock = clampf(p_stock, 0.0, 1.0)
		effective = clampf(p_eff, 0.0, 1.0)
		queue_redraw()
	func _draw() -> void:
		var w := size.x
		var h := size.y
		# Cut-corner track (clipped top-right, BO6 plate language).
		var cut := h * 0.9
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, 0), Vector2(w - cut, 0), Vector2(w, h),
			Vector2(0, h)]), Color(1, 1, 1, 0.13))
		var lo := minf(stock, effective) * w
		var hi := maxf(stock, effective) * w
		if lo > 1.0:
			draw_rect(Rect2(0, 0, lo, h), Color(0.92, 0.93, 0.95))
		if hi - lo > 1.0:
			draw_rect(Rect2(lo, 0, hi - lo, h),
				Color(0.0, 0.85, 1.0) if effective > stock
				else Color(1.0, 0.30, 0.0))
		# Stock tick.
		var tx := stock * w
		draw_rect(Rect2(tx - 1.5, -3.0, 3.0, h + 6.0), Color.WHITE)
		# Segment ticks every 10% (CoD bar read).
		for i in range(1, 10):
			var x := w * float(i) / 10.0
			draw_rect(Rect2(x, 0, 1.5, h), Color(0, 0, 0, 0.35))

var loadout: Loadout
var progress: TryHardsProgress

var _root: Control
var _primary_buttons: Dictionary = {}
var _secondary_buttons: Dictionary = {}
var _slot_buttons: Dictionary = {}
var _slot_name_labels: Dictionary = {}
var _slot_title_labels: Dictionary = {}
var _slot_desc_labels: Dictionary = {}
var _perk_buttons: Dictionary = {}
var _stat_bars: Dictionary = {}
var _stats_label: Label
var _weapon_title: Label
var _equipment_button: Button
var _progression_label: Label

func setup(p_loadout: Loadout, p_progress: TryHardsProgress = null) -> void:
	loadout = p_loadout
	progress = p_progress
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	visible = false
	_build()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_size_changed)

func show_loadout() -> void:
	_refresh_all()
	visible = true

func hide_loadout() -> void:
	if not visible:
		return
	visible = false
	closed.emit()

func _on_deploy_pressed() -> void:
	if not visible:
		return
	visible = false
	deploy_requested.emit()

func current_loadout() -> Loadout:
	return loadout

func _on_viewport_size_changed() -> void:
	if visible:
		_build()

func _plate_style(selected: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = COL_PLATE_SEL if selected else COL_PLATE
	s.set_corner_radius_all(2)
	s.border_width_left = 6
	s.border_width_top = 1
	s.border_width_right = 1
	s.border_width_bottom = 1
	s.border_color = COL_ORANGE if selected else Color(0.30, 0.34, 0.38)
	s.skew = Vector2(-0.045, 0.0) # cut-corner lean, text stays straight
	return s

func _section_label(parent: Control, vp: Viewport, scale: float,
		text: String, pos: Vector2) -> void:
	TryHardsUiKit.accent_bar(parent, scale, pos + Vector2(-14, 0),
		Vector2(6, 26), COL_ORANGE)
	var l := TryHardsUiKit.centred_label(parent, vp, scale, text,
		pos + Vector2(190, 0), Vector2(400, 32), 27, COL_CYAN, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

func _build() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
		_primary_buttons.clear()
		_secondary_buttons.clear()
		_slot_buttons.clear()
		_slot_name_labels.clear()
		_slot_title_labels.clear()
		_slot_desc_labels.clear()
		_perk_buttons.clear()
		_stat_bars.clear()
	var vp := get_viewport()
	var scale := TryHardsUiKit.scale_factor(vp)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	# Diagonal ghost stripes + header rules (flat colour, no texture).
	for i in 5:
		var stripe := Polygon2D.new()
		var x := -200.0 + i * 420.0
		stripe.polygon = PackedVector2Array([
			Vector2(x, 1080), Vector2(x + 900, 0),
			Vector2(x + 980, 0), Vector2(x + 80, 1080)])
		stripe.color = Color(1, 1, 1, 0.022)
		stripe.position = Vector2(vp.get_visible_rect().size.x / 2.0
			- 960.0 * scale, vp.get_visible_rect().size.y / 2.0
			- 540.0 * scale)
		stripe.scale = Vector2.ONE * scale
		_root.add_child(stripe)
	TryHardsUiKit.accent_bar(_root, scale, Vector2(0, -532),
		Vector2(1920, 5), COL_ORANGE)

	var title := TryHardsUiKit.centred_label(_root, vp, scale, "GUNSMITH",
		Vector2(-640, -488), Vector2(560, 66), 68, Color.WHITE, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var sub := TryHardsUiKit.centred_label(_root, vp, scale,
		"LOADOUT // BUILD YOUR PRIMARY", Vector2(-640, -446),
		Vector2(560, 30), 26, COL_CYAN, true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_weapon_title = TryHardsUiKit.centred_label(_root, vp, scale, "",
		Vector2(600, -488), Vector2(660, 66), 62, COL_ORANGE, true)
	_weapon_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var hint := TryHardsUiKit.centred_label(_root, vp, scale,
		"TAP A SLOT CARD TO CYCLE ATTACHMENTS", Vector2(600, -446),
		Vector2(660, 30), 24, COL_MUTE)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_section_label(_root, vp, scale, "PRIMARY", Vector2(-900, -404))
	for i in GUN_KINDS.size():
		var kind: int = GUN_KINDS[i]
		var b := TryHardsUiKit.centred_button(_root, vp, scale,
			WEAPON_NAMES[kind],
			Vector2(-820 + (i % 9) * 205, -362 + (i / 9) * 54),
			Vector2(192, 46), 25, false)
		b.name = "Primary_%s" % WEAPON_NAMES[kind]
		b.pressed.connect(_on_primary_pressed.bind(kind))
		_primary_buttons[kind] = b

	_section_label(_root, vp, scale, "SECONDARY", Vector2(-900, -242))
	for i in GUN_KINDS.size():
		var kind2: int = GUN_KINDS[i]
		var b2 := TryHardsUiKit.centred_button(_root, vp, scale,
			WEAPON_NAMES[kind2],
			Vector2(-820 + (i % 9) * 205, -200 + (i / 9) * 54),
			Vector2(192, 46), 25, false)
		b2.name = "Secondary_%s" % WEAPON_NAMES[kind2]
		b2.pressed.connect(_on_secondary_pressed.bind(kind2))
		_secondary_buttons[kind2] = b2

	_section_label(_root, vp, scale, "ATTACHMENTS — PRIMARY",
		Vector2(-900, -80))
	var slots := AttachmentDefs.SLOTS
	for i in slots.size():
		var slot: String = slots[i]
		var cx := -795.0 + i * 265.0
		var sb := TryHardsUiKit.centred_button(_root, vp, scale, "",
			Vector2(cx, -12), Vector2(250, 104), 24, false)
		sb.name = "Slot_%s" % slot
		sb.add_theme_color_override("font_color", Color(0, 0, 0, 0))
		sb.pressed.connect(_on_slot_pressed.bind(slot))
		_slot_buttons[slot] = sb
		var slot_l := TryHardsUiKit.centred_label(_root, vp, scale,
			String(SLOT_TITLES.get(slot, slot.to_upper())),
			Vector2(cx, -46), Vector2(236, 26), 22, COL_CYAN, true)
		slot_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_slot_title_labels[slot] = slot_l
		var name_l := TryHardsUiKit.centred_label(_root, vp, scale, "",
			Vector2(cx, -16), Vector2(236, 34), 30, Color.WHITE, true)
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_slot_name_labels[slot] = name_l
		var desc_l := TryHardsUiKit.centred_label(_root, vp, scale, "",
			Vector2(cx, 16), Vector2(232, 44), 18, COL_MUTE)
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_slot_desc_labels[slot] = desc_l

	_section_label(_root, vp, scale, "PERKS — PICK UP TO 2",
		Vector2(-900, 74))
	var perk_ids := PerkDefs.all_ids()
	for i in perk_ids.size():
		var pid: String = perk_ids[i]
		var perk: Dictionary = PerkDefs.by_id(pid)
		var pb := TryHardsUiKit.centred_button(_root, vp, scale,
			String(perk["name"]),
			Vector2(-745 + (i % 3) * 325, 118 + (i / 3) * 62),
			Vector2(305, 54), 26, false)
		pb.name = "Perk_%s" % pid
		pb.pressed.connect(_on_perk_pressed.bind(pid))
		_perk_buttons[pid] = pb

	_equipment_button = TryHardsUiKit.centred_button(_root, vp, scale, "",
		Vector2(-420, 262), Vector2(640, 62), 29, false)
	_equipment_button.name = "EquipmentButton"
	_equipment_button.pressed.connect(_on_equipment_pressed)

	_progression_label = TryHardsUiKit.centred_label(_root, vp, scale, "",
		Vector2(-420, 330), Vector2(960, 76), 24, COL_CYAN)
	_progression_label.name = "ProgressionLabel"

	# --- Stat bars panel (right) ---
	var panel := TryHardsUiKit.panel(_root, vp, scale,
		Vector2(575, 218), Vector2(690, 330))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_section_label(_root, vp, scale, "WEAPON STATS", Vector2(262, 74))
	var legend := TryHardsUiKit.centred_label(_root, vp, scale,
		"WHITE = BUILD   TICK = STOCK", Vector2(740, 74),
		Vector2(360, 28), 21, COL_MUTE)
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var stat_names := ["DAMAGE", "FIRE RATE", "RANGE", "ACCURACY",
		"CONTROL", "MOBILITY", "HANDLING"]
	for i in stat_names.size():
		var y := 112.0 + i * 38.0
		var l := TryHardsUiKit.centred_label(_root, vp, scale,
			stat_names[i], Vector2(345, y), Vector2(170, 30), 24,
			Color.WHITE, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var bar := StatBar.new()
		bar.name = "StatBar_%s" % stat_names[i].replace(" ", "_")
		bar.set_anchors_preset(Control.PRESET_CENTER)
		bar.position = (Vector2(448, y - 8)) * scale
		bar.size = Vector2(452, 16) * scale
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(bar)
		_stat_bars[stat_names[i]] = bar
	_stats_label = TryHardsUiKit.centred_label(_root, vp, scale, "",
		Vector2(575, 398), Vector2(700, 60), 23)
	_stats_label.name = "StatsLabel"
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var close := TryHardsUiKit.centred_button(_root, vp, scale, "CLOSE",
		Vector2(-720, 472), Vector2(330, 78), 42, false)
	close.name = "CloseButton"
	close.pressed.connect(hide_loadout)
	var deploy := TryHardsUiKit.centred_button(_root, vp, scale,
		"DEPLOY — TRAINING", Vector2(-190, 472), Vector2(620, 86), 44)
	deploy.name = "DeployButton"
	deploy.pressed.connect(_on_deploy_pressed)
	var foot := TryHardsUiKit.centred_label(_root, vp, scale,
		"CYAN = GAIN   ORANGE = LOSS", Vector2(640, 472),
		Vector2(560, 34), 24, COL_MUTE)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_refresh_all()

func _refresh_all() -> void:
	if _root == null or loadout == null:
		return
	for kind in _primary_buttons:
		_set_selected(_primary_buttons[kind], loadout.primary_kind == kind)
	for kind in _secondary_buttons:
		_set_selected(_secondary_buttons[kind],
			loadout.secondary_kind == kind)
	for slot in _slot_buttons:
		var att: Dictionary = AttachmentDefs.by_id(slot,
			loadout.attachment_for(loadout.primary_kind, slot))
		(_slot_buttons[slot] as Button).text = "%s: %s" % [
			slot.to_upper(), String(att["name"])]
		(_slot_name_labels[slot] as Label).text = String(att["name"])
		(_slot_desc_labels[slot] as Label).text = String(att["desc"])
		var fitted: bool = String(att["id"]) != "none"
		_set_selected(_slot_buttons[slot], fitted)
		# On the orange plate, cyan/grey text dies — go near-black.
		(_slot_title_labels[slot] as Label).add_theme_color_override(
			"font_color", Color(0.05, 0.05, 0.05) if fitted else COL_CYAN)
		(_slot_desc_labels[slot] as Label).add_theme_color_override(
			"font_color", Color(0.10, 0.05, 0.02) if fitted else COL_MUTE)
	for pid in _perk_buttons:
		_set_selected(_perk_buttons[pid], loadout.perks.has(pid))
	if _equipment_button != null:
		_equipment_button.text = "EQUIPMENT: %s x%d" % [
			Grenade.name_for_kind(loadout.equipment_kind),
			Grenade.SPAWN_COUNTS[loadout.equipment_kind]]
		_set_selected(_equipment_button,
			loadout.equipment_kind != Grenade.Kind.FRAG)
	if _weapon_title != null:
		_weapon_title.text = String(
			WEAPON_NAMES.get(loadout.primary_kind, "GUN"))
	_refresh_stats()
	_refresh_progression()

func _refresh_progression() -> void:
	if _progression_label == null:
		return
	if progress == null:
		_progression_label.text = ""
		return
	var lp := progress.level_progress()
	var filled := int(round(10.0 * float(lp.x) / float(maxi(lp.y, 1))))
	var bar := "#".repeat(filled) + "-".repeat(10 - filled)
	var nxt := TryHardsProgress.next_unlock(progress.level())
	var next_txt := "  ·  NEXT LV %d %s" % [int(nxt["level"]),
		String(nxt["name"])] if not nxt.is_empty() else "  ·  MAX LEVEL"
	var line1 := "LV %d %s  ·  XP %d/%d [%s]  ·  %s LV %d%s  ·  MEDALS %d" % [
		progress.level(), progress.title(), lp.x, lp.y, bar,
		String(WEAPON_NAMES.get(loadout.primary_kind, "GUN")),
		progress.weapon_level(loadout.primary_kind), next_txt,
		progress.total_medals()]
	var parts: Array[String] = []
	for m in progress.daily_missions():
		parts.append("%s %d/%d%s" % [String(m["name"]),
			int(m["progress"]), int(m["target"]),
			" DONE" if bool(m["done"]) else ""])
	_progression_label.text = line1 + "\nDAILY: " + "  ·  ".join(parts)

## Normalized 0-1 scores for the bars, from a tuning view. Shared
## scale across guns so swapping primary reads honestly.
static func stat_scores(t: WeaponTuning) -> Dictionary:
	return {
		"DAMAGE": clampf(t.damage_close / 45.0, 0.0, 1.0),
		"FIRE RATE": clampf(t.rpm() / 1100.0, 0.0, 1.0),
		"RANGE": clampf(t.range_far_m / 90.0, 0.0, 1.0),
		"ACCURACY": clampf(1.0 - t.ads_spread_deg / 0.25, 0.0, 1.0),
		"CONTROL": clampf(1.0 - (t.recoil_vertical
			+ t.recoil_horizontal) / 0.16, 0.0, 1.0),
		"MOBILITY": clampf((t.move_speed_mult - 0.80) / 0.35, 0.0, 1.0),
		"HANDLING": clampf(1.0 - t.ads_time_secs / 0.60, 0.0, 1.0),
	}

func _refresh_stats() -> void:
	if _stats_label == null:
		return
	var t := loadout.effective_primary_tuning()
	var gun := loadout.effective_gun_data(loadout.primary_kind)
	var stock_gun := GunData.load_for_kind(loadout.primary_kind)
	var stock_t := WeaponTuning.from_gun_data(stock_gun,
		loadout.primary_kind) if stock_gun != null else t
	var eff := stat_scores(t)
	var stock := stat_scores(stock_t)
	for stat_name in _stat_bars:
		(_stat_bars[stat_name] as StatBar).set_values(
			float(stock[stat_name]), float(eff[stat_name]))
	var pellet_txt := "  •  %d PELLETS" % gun.pellet_count \
		if gun != null and gun.pellet_count > 1 else ""
	var zoom := 1.0
	if gun != null and stock_gun != null and gun.ads_fov > 0.0:
		zoom = stock_gun.ads_fov / gun.ads_fov
	_stats_label.text = "%s  •  DMG %.0f / %.0f / %.0f%s  •  HEAD x%.1f  •  ADS %.2fs  •  MAG %d\nRECOIL %.3f / %.3f  •  HIP %.2f°  •  ADS %.2f°  •  RANGE %.0fm / %.0fm  •  RELOAD %.1fs  •  %d RPM  •  ZOOM x%.2f" % [
		t.weapon_name, t.damage_close, t.damage_mid, t.damage_far,
		pellet_txt, t.head_mult, t.ads_time_secs, t.mag_size,
		t.recoil_vertical, t.recoil_horizontal,
		t.hip_spread_deg, t.ads_spread_deg,
		t.range_close_m, t.range_far_m, t.reload_secs, int(t.rpm()), zoom,
	]

func _set_selected(b: Button, selected: bool) -> void:
	b.add_theme_stylebox_override("normal", _plate_style(selected))
	b.add_theme_stylebox_override("hover", _plate_style(selected))
	b.add_theme_stylebox_override("pressed", _plate_style(true))

func _on_primary_pressed(kind: int) -> void:
	if loadout.set_primary(kind):
		_refresh_all()
		loadout_changed.emit(loadout)

func _on_secondary_pressed(kind: int) -> void:
	if loadout.set_secondary(kind):
		_refresh_all()
		loadout_changed.emit(loadout)

## Cycle one slot on the primary: NONE -> first -> ... -> NONE.
func _on_slot_pressed(slot: String) -> void:
	var options := AttachmentDefs.for_slot(slot)
	if options.is_empty():
		return
	var current := loadout.attachment_for(loadout.primary_kind, slot)
	var idx := 0
	for i in options.size():
		if String((options[i] as Dictionary)["id"]) == current:
			idx = i
			break
	var next_att: Dictionary = options[(idx + 1) % options.size()]
	loadout.set_attachment(loadout.primary_kind, slot,
		String(next_att["id"]))
	_refresh_all()
	loadout_changed.emit(loadout)

func _on_equipment_pressed() -> void:
	if loadout.set_equipment((loadout.equipment_kind + 1) % 4):
		_refresh_all()
		loadout_changed.emit(loadout)

func _on_perk_pressed(perk_id: String) -> void:
	if loadout.toggle_perk(perk_id):
		_refresh_all()
		loadout_changed.emit(loadout)

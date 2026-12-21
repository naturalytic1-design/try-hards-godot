## LoadoutUI — the gunsmith / loadout screen (gap #4; BO6 wave 3
## visual pass 2026-12-21).
##
## Layout (BO6/CODM gunsmith language, edge-anchored for 20:9):
## left column = class slots (PRIMARY / SECONDARY cards with the
## equipped gun's silhouette, tap a slot to edit it), perks and
## equipment; centre = the 17-gun card grid (real silhouette, name,
## category/damage/RPM per card) assigning to the active slot;
## under the grid = the six attachment slots; bottom = live stats
## plate + big DEPLOY. The old screen was two duplicated 17-button
## text grids with section headers overlapped by the button rows.
##
## API for the menu:
##   setup(loadout, progress) -> show_loadout() / hide_loadout()
##   signal loadout_changed(loadout) — every selection change
##   signal closed — hide_loadout() after the screen was visible
##   signal deploy_requested — DEPLOY straight into training
## The screen never saves: the menu owns persistence (LoadoutStore).
class_name LoadoutUI
extends CanvasLayer

signal loadout_changed(loadout: Loadout)
signal closed
## DEPLOY hides this screen WITHOUT emitting closed (closed re-shows
## the home menu over the match) and asks the menu to start the
## solo bot match with this loadout equipped.
signal deploy_requested

const COL_BG := Color(0.03, 0.045, 0.07, 1.0)
const CATEGORY_NAMES := ["AR", "SMG", "LMG", "SNIPER", "SHOTGUN", "PISTOL"]
# Short perk reads derived from PerkDefs' real descriptions.
const PERK_SHORT := {
	"lightweight": "+6% move speed",
	"sleight_of_hand": "Reload 15% faster",
	"quickdraw": "ADS + sprint-fire 10% faster",
	"steady_aim": "Hipfire 15% tighter",
	"toughness": "40% less aim flinch",
	"scavenger": "Reserve ammo on kill",
}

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

var loadout: Loadout
## Meta slice: optional progression (menu passes its TryHardsProgress)
## for the level/XP/weapon-level/daily-missions plate. Null = hidden.
var progress: TryHardsProgress
## Which class slot the weapon grid assigns to: "primary"/"secondary".
var active_slot := "primary"

var _root: Control
var _gun_buttons: Dictionary = {} # kind -> Button (active slot's grid)
var _gun_sils: Dictionary = {} # kind -> GunSilhouette
var _gun_tags: Dictionary = {} # kind -> Label (EQUIPPED / other slot)
var _slot_buttons: Dictionary = {} # attachment slot -> Button
var _slot_value_labels: Dictionary = {} # attachment slot -> Label
var _perk_buttons: Dictionary = {} # perk id -> Button
var _perk_name_labels: Dictionary = {} # perk id -> Label
var _primary_card: Button
var _secondary_card: Button
var _stats_label: Label
var _equipment_button: Button
var _progression_label: Label
var _grid_header: Label
var _perk_header: Label
var _stat_bars: Array = [] # {fill: ColorRect, w: float} DMG/RPM/MAG/ADS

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

## Switch the slot the grid edits (class-slot card tap + tests).
func select_slot(slot: String) -> void:
	if slot == active_slot:
		return
	active_slot = slot
	_build()

func _on_viewport_size_changed() -> void:
	if visible:
		_build()

func _active_kind() -> int:
	return loadout.primary_kind if active_slot == "primary" else loadout.secondary_kind

func _other_kind() -> int:
	return loadout.secondary_kind if active_slot == "primary" else loadout.primary_kind

func _gun_sub(kind: int) -> String:
	var gun := GunData.load_for_kind(kind)
	if gun == null:
		return ""
	var pellets := "x%d " % gun.pellet_count if gun.pellet_count > 1 else ""
	return "%s · DMG %s%.0f · %d RPM" % [
		CATEGORY_NAMES[clampi(gun.category, 0, CATEGORY_NAMES.size() - 1)],
		pellets, gun.base_damage, int(gun.rpm)]

func _build() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
		_gun_buttons.clear()
		_gun_sils.clear()
		_gun_tags.clear()
		_slot_buttons.clear()
		_slot_value_labels.clear()
		_perk_buttons.clear()
		_perk_name_labels.clear()
	var vp := get_viewport()
	var scale := TryHardsUiKit.scale_factor(vp)
	var half_w := TryHardsUiKit.half_width(vp, scale)
	var left_x := -half_w + 40.0 # left edge of the class column
	var lcx := left_x + 260.0 # class column centre (520 wide)
	var grid_x0 := left_x + 560.0 # weapon grid left edge
	var grid_w := (half_w - 40.0) - grid_x0
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	# Faint diagonal slash accents, right side (lobby language).
	for i in 3:
		var slash := ColorRect.new()
		slash.color = Color(1.0, 0.30, 0.0, 0.05)
		slash.set_anchors_preset(Control.PRESET_CENTER)
		slash.position = Vector2(half_w - 420.0 + i * 150.0, -540.0) * scale
		slash.size = Vector2(46, 1080) * scale
		slash.rotation = 0.32
		slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(slash)

	# --- Top bar: wordmark left, CLOSE right ---
	var top_bar := TryHardsUiKit.panel(_root, vp, scale, Vector2(0, -488), Vector2(half_w * 2.0 + 40.0, 104))
	top_bar.name = "LoadoutTopBar"
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TryHardsUiKit.accent_bar(_root, scale, Vector2(left_x + 320.0, -434), Vector2(640, 5))
	var slash_lbl := TryHardsUiKit.centred_label(_root, vp, scale, "//", Vector2(left_x + 44.0, -488), Vector2(80, 64), 56, TryHardsUiKit.COL_ACCENT, true)
	slash_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := TryHardsUiKit.centred_label(_root, vp, scale, "LOADOUT", Vector2(left_x + 280.0, -488), Vector2(400, 68), 62, TryHardsUiKit.COL_INK, true)
	title.name = "LoadoutTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var close := TryHardsUiKit.centred_button(_root, vp, scale, "CLOSE", Vector2(half_w - 160.0, -488), Vector2(240, 76), 38, false)
	close.name = "CloseButton"
	close.pressed.connect(hide_loadout)

	# --- Class slots (left column) ---
	_primary_card = _slot_card(vp, scale, "primary", Vector2(lcx, -332))
	_secondary_card = _slot_card(vp, scale, "secondary", Vector2(lcx, -148))

	# --- Perks: 2x3 chips with the real effect read ---
	_perk_header = TryHardsUiKit.section_header(_root, vp, scale, "PERKS", Vector2(left_x + 8.0, -44), 34)
	var perk_ids := PerkDefs.all_ids()
	for i in perk_ids.size():
		var pid: String = perk_ids[i]
		var perk: Dictionary = PerkDefs.by_id(pid)
		var cx := left_x + 127.0 + (i % 2) * 266.0
		var cy := 12.0 + (i / 2) * 84.0
		var pb := TryHardsUiKit.centred_button(_root, vp, scale, String(perk["name"]), Vector2(cx, cy), Vector2(254, 76), 26, false)
		pb.name = "Perk_%s" % pid
		pb.add_theme_color_override("font_color", Color(1, 1, 1, 0))
		pb.pressed.connect(_on_perk_pressed.bind(pid))
		_perk_buttons[pid] = pb
		var name_lbl := TryHardsUiKit.centred_label(_root, vp, scale, String(perk["name"]), Vector2(cx, cy - 16.0), Vector2(240, 34), 29, TryHardsUiKit.COL_INK, true)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_perk_name_labels[pid] = name_lbl
		var desc_lbl := TryHardsUiKit.centred_label(_root, vp, scale, String(PERK_SHORT.get(pid, "")), Vector2(cx, cy + 18.0), Vector2(240, 28), 21, Color(0.66, 0.70, 0.76))
		desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# --- Equipment cycle ---
	_equipment_button = TryHardsUiKit.centred_button(_root, vp, scale, "", Vector2(lcx, 272), Vector2(520, 92), 34, false)
	_equipment_button.name = "EquipmentButton"
	_equipment_button.pressed.connect(_on_equipment_pressed)

	# --- Progression plate (level / weapon level / missions) ---
	var prog_plate := TryHardsUiKit.panel(_root, vp, scale, Vector2(lcx, 415), Vector2(520, 170))
	prog_plate.name = "ProgressionPlate"
	prog_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TryHardsUiKit.accent_bar(_root, scale, Vector2(left_x + 5.0, 415), Vector2(10, 170), TryHardsUiKit.COL_OK)
	_progression_label = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(lcx + 14.0, 415), Vector2(484, 158), 24, Color(0.82, 0.88, 0.94))
	_progression_label.name = "ProgressionLabel"
	_progression_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_progression_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# --- Weapon grid header ---
	_grid_header = TryHardsUiKit.section_header(_root, vp, scale,
		"WEAPONS — ASSIGN TO %s" % active_slot.to_upper(),
		Vector2(grid_x0 + 8.0, -392), 34)
	_grid_header.size = Vector2(700, 42) * scale

	# --- Weapon cards: 5 cols, silhouette + name + real stats ---
	var card_w := (grid_w - 4.0 * 16.0) / 5.0
	var card_h := 138.0
	for i in GUN_KINDS.size():
		var kind: int = GUN_KINDS[i]
		var cx := grid_x0 + card_w / 2.0 + (i % 5) * (card_w + 16.0)
		var cy := -298.0 + (i / 5) * (card_h + 16.0)
		var prefix := "Primary" if active_slot == "primary" else "Secondary"
		var b := TryHardsUiKit.centred_button(_root, vp, scale, WEAPON_NAMES[kind], Vector2(cx, cy), Vector2(card_w, card_h), 24, false)
		b.name = "%s_%s" % [prefix, WEAPON_NAMES[kind]]
		b.add_theme_color_override("font_color", Color(1, 1, 1, 0))
		b.pressed.connect(_on_gun_pressed.bind(kind))
		_gun_buttons[kind] = b
		var sil := GunSilhouette.new(kind)
		sil.name = "Silhouette_%s" % WEAPON_NAMES[kind]
		sil.set_anchors_preset(Control.PRESET_CENTER)
		sil.position = Vector2(cx - card_w / 2.0 + 18.0, cy - 66.0) * scale
		sil.size = Vector2(card_w - 36.0, 78) * scale
		_root.add_child(sil)
		_gun_sils[kind] = sil
		var name_lbl := TryHardsUiKit.centred_label(_root, vp, scale, WEAPON_NAMES[kind], Vector2(cx, cy + 30.0), Vector2(card_w - 16.0, 40), 38, TryHardsUiKit.COL_INK, true)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sub_lbl := TryHardsUiKit.centred_label(_root, vp, scale, _gun_sub(kind), Vector2(cx, cy + 58.0), Vector2(card_w - 16.0, 28), 23, Color(0.66, 0.70, 0.76))
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tag := TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(cx - card_w / 2.0 + 66.0, cy - 54.0), Vector2(124, 28), 21, TryHardsUiKit.COL_ACCENT, true)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_gun_tags[kind] = tag

	# Hero preview of the active slot's gun fills the grid's empty
	# bottom-row cells (17 guns in a 5x4 grid) instead of dead space.
	var preview_x0 := grid_x0 + 2.0 * (card_w + 16.0)
	var preview_w := (half_w - 40.0) - preview_x0
	var preview := TryHardsUiKit.panel(_root, vp, scale,
		Vector2(preview_x0 + preview_w / 2.0, 164), Vector2(preview_w, 138))
	preview.name = "GunPreviewPlate"
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TryHardsUiKit.accent_bar(_root, scale, Vector2(preview_x0 + 5.0, 164), Vector2(10, 138))
	var preview_sil := GunSilhouette.new(_active_kind())
	preview_sil.name = "GunPreviewSilhouette"
	preview_sil.ink = Color(1.0, 0.55, 0.25)
	preview_sil.set_anchors_preset(Control.PRESET_CENTER)
	preview_sil.position = Vector2(preview_x0 + 36.0, 104.0) * scale
	preview_sil.size = Vector2(preview_w - 330.0, 118) * scale
	_root.add_child(preview_sil)
	var preview_name := TryHardsUiKit.centred_label(_root, vp, scale,
		WEAPON_NAMES.get(_active_kind(), "?"),
		Vector2(half_w - 190.0, 138), Vector2(280, 54), 52, TryHardsUiKit.COL_INK, true)
	preview_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	preview_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var preview_sub := TryHardsUiKit.centred_label(_root, vp, scale,
		active_slot.to_upper() + " · " + _gun_sub(_active_kind()),
		Vector2(half_w - 190.0, 186), Vector2(280, 34), 25, TryHardsUiKit.COL_OK, true)
	preview_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	preview_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# --- Attachments (primary): six slot chips ---
	TryHardsUiKit.section_header(_root, vp, scale, "ATTACHMENTS — PRIMARY", Vector2(grid_x0 + 8.0, 252), 30)
	var chip_w := (grid_w - 5.0 * 14.0) / 6.0
	for i in AttachmentDefs.SLOTS.size():
		var slot: String = AttachmentDefs.SLOTS[i]
		var cx := grid_x0 + chip_w / 2.0 + i * (chip_w + 14.0)
		var sb := TryHardsUiKit.centred_button(_root, vp, scale, "", Vector2(cx, 322), Vector2(chip_w, 104), 26, false)
		sb.name = "Slot_%s" % slot
		sb.add_theme_color_override("font_color", Color(1, 1, 1, 0))
		sb.pressed.connect(_on_slot_pressed.bind(slot))
		_slot_buttons[slot] = sb
		var slot_lbl := TryHardsUiKit.centred_label(_root, vp, scale, slot.to_upper(), Vector2(cx, 304), Vector2(chip_w - 12.0, 30), 23, TryHardsUiKit.COL_MUTE, true)
		slot_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var val_lbl := TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(cx, 342), Vector2(chip_w - 12.0, 40), 31, TryHardsUiKit.COL_INK, true)
		val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_slot_value_labels[slot] = val_lbl

	# --- Bottom: live stats plate + DEPLOY ---
	var stats_plate := TryHardsUiKit.panel(_root, vp, scale, Vector2(grid_x0 + (grid_w - 520.0) / 2.0, 442), Vector2(grid_w - 520.0, 116))
	stats_plate.name = "StatsPlate"
	stats_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TryHardsUiKit.accent_bar(_root, scale, Vector2(grid_x0 + 5.0, 442), Vector2(10, 116))
	_stats_label = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(grid_x0 + (grid_w - 520.0) / 2.0 + 16.0, 426), Vector2(grid_w - 560.0, 72), 27, Color(0.88, 0.90, 0.94))
	_stats_label.name = "StatsLabel"
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Normalized stat bars (real tuning values, refreshed with the
	# text): DMG / RPM / MAG / ADS speed.
	_stat_bars.clear()
	var bar_w := (grid_w - 560.0) / 4.0
	for i in 4:
		var bx := grid_x0 + 28.0 + i * bar_w
		var bl := TryHardsUiKit.centred_label(_root, vp, scale,
			["DMG", "RPM", "MAG", "ADS"][i], Vector2(bx + 34.0, 472),
			Vector2(68, 28), 22, TryHardsUiKit.COL_MUTE, true)
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var track := ColorRect.new()
		track.color = Color(1, 1, 1, 0.14)
		track.set_anchors_preset(Control.PRESET_CENTER)
		track.position = Vector2(bx + 72.0, 468.0) * scale
		track.size = Vector2(bar_w - 92.0, 9) * scale
		track.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(track)
		var fill := ColorRect.new()
		fill.color = TryHardsUiKit.COL_ACCENT
		fill.set_anchors_preset(Control.PRESET_CENTER)
		fill.position = track.position
		fill.size = track.size
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(fill)
		_stat_bars.append({"fill": fill, "w": (bar_w - 92.0) * scale})
	var deploy := TryHardsUiKit.centred_button(_root, vp, scale, "DEPLOY", Vector2(half_w - 280.0, 442), Vector2(480, 116), 56)
	deploy.name = "DeployButton"
	deploy.add_theme_stylebox_override("normal", TryHardsUiKit.card_style(Color(1.0, 0.30, 0.0, 0.96), TryHardsUiKit.COL_ACCENT_LIGHT))
	deploy.pressed.connect(_on_deploy_pressed)
	var deploy_sub := TryHardsUiKit.centred_label(_root, vp, scale, "TRAINING GROUND", Vector2(half_w - 280.0, 482), Vector2(440, 30), 24, Color(1, 1, 1, 0.88), true)
	deploy_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_refresh_all()

## One class-slot card: slot label, gun name, silhouette, stat line.
## Tapping selects the slot the grid edits.
func _slot_card(vp: Viewport, scale: float, slot: String, centre: Vector2) -> Button:
	var kind := loadout.primary_kind if slot == "primary" else loadout.secondary_kind
	var gun := GunData.load_for_kind(kind)
	var b := TryHardsUiKit.centred_button(_root, vp, scale, slot.to_upper(), centre, Vector2(520, 168), 30, false)
	b.name = "PrimarySlotCard" if slot == "primary" else "SecondarySlotCard"
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0))
	b.pressed.connect(select_slot.bind(slot))
	var head := TryHardsUiKit.centred_label(_root, vp, scale,
		slot.to_upper() + ("  ● EDITING" if active_slot == slot else ""),
		centre + Vector2(-110, -62), Vector2(300, 34), 27,
		TryHardsUiKit.COL_ACCENT if active_slot == slot else TryHardsUiKit.COL_MUTE, true)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_lbl := TryHardsUiKit.centred_label(_root, vp, scale, WEAPON_NAMES.get(kind, "?"),
		centre + Vector2(-110, -22), Vector2(300, 52), 50, TryHardsUiKit.COL_INK, true)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub := TryHardsUiKit.centred_label(_root, vp, scale, _gun_sub(kind),
		centre + Vector2(-110, 20), Vector2(300, 30), 23, Color(0.66, 0.70, 0.76))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if gun != null:
		var mag_lbl := TryHardsUiKit.centred_label(_root, vp, scale,
			"MAG %d · ADS %.2fs" % [gun.mag_size, gun.ads_time_secs],
			centre + Vector2(-110, 52), Vector2(300, 30), 23, Color(0.66, 0.70, 0.76))
		mag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		mag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sil := GunSilhouette.new(kind)
	sil.name = "SlotSilhouette_%s" % slot
	sil.set_anchors_preset(Control.PRESET_CENTER)
	sil.position = (centre + Vector2(28, -52)) * scale
	sil.size = Vector2(222, 104) * scale
	_root.add_child(sil)
	return b

func _refresh_all() -> void:
	if _root == null or loadout == null:
		return
	for kind in _gun_buttons:
		var equipped: bool = kind == _active_kind()
		_set_selected(_gun_buttons[kind], equipped)
		(_gun_sils[kind] as GunSilhouette).ink = \
			Color(1.0, 0.55, 0.25) if equipped else Color(0.86, 0.89, 0.92)
		var tag: Label = _gun_tags[kind]
		if equipped:
			tag.text = "EQUIPPED"
			tag.add_theme_color_override("font_color", TryHardsUiKit.COL_ACCENT)
		elif kind == _other_kind():
			tag.text = "SECONDARY" if active_slot == "primary" else "PRIMARY"
			tag.add_theme_color_override("font_color", TryHardsUiKit.COL_OK)
		else:
			tag.text = ""
	if _primary_card != null:
		_set_selected(_primary_card, active_slot == "primary")
	if _secondary_card != null:
		_set_selected(_secondary_card, active_slot == "secondary")
	for slot in _slot_buttons:
		var att: Dictionary = AttachmentDefs.by_id(slot, loadout.attachment_for(loadout.primary_kind, slot))
		(_slot_buttons[slot] as Button).text = "%s: %s" % [slot.to_upper(), String(att["name"])]
		(_slot_value_labels[slot] as Label).text = String(att["name"])
		_set_selected(_slot_buttons[slot], String(att["id"]) != "none")
	for pid in _perk_buttons:
		var picked: bool = loadout.perks.has(pid)
		_set_selected(_perk_buttons[pid], picked)
		(_perk_name_labels[pid] as Label).add_theme_color_override("font_color",
			Color(1.0, 0.62, 0.35) if picked else TryHardsUiKit.COL_INK)
	if _perk_header != null:
		_perk_header.text = "PERKS  %d/%d" % [loadout.perks.size(), PerkDefs.MAX_PERKS]
	if _equipment_button != null:
		_equipment_button.text = "EQUIP: %s x%d" % [
			Grenade.name_for_kind(loadout.equipment_kind),
			Grenade.SPAWN_COUNTS[loadout.equipment_kind]]
		_set_selected(_equipment_button, loadout.equipment_kind != Grenade.Kind.FRAG)
	_refresh_stats()
	_refresh_progression()

## Meta plate: player level/title + XP, primary weapon level, next
## rank unlock, medals, and today's three daily missions.
func _refresh_progression() -> void:
	if _progression_label == null:
		return
	if progress == null:
		_progression_label.text = ""
		return
	var lp := progress.level_progress()
	var nxt := TryHardsProgress.next_unlock(progress.level())
	var next_txt := "NEXT LV %d %s" % [int(nxt["level"]), String(nxt["name"])] if not nxt.is_empty() else "MAX LEVEL"
	var line1 := "LV %d %s · XP %d/%d\n%s LV %d · %s · MEDALS %d" % [
		progress.level(), progress.title(), lp.x, lp.y,
		String(WEAPON_NAMES.get(loadout.primary_kind, "GUN")),
		progress.weapon_level(loadout.primary_kind), next_txt,
		progress.total_medals()]
	var parts: Array[String] = []
	for m in progress.daily_missions():
		parts.append("%s %d/%d%s" % [String(m["name"]).to_upper(), int(m["progress"]),
			int(m["target"]), " DONE" if bool(m["done"]) else ""])
	_progression_label.text = line1 + "\nDAILY: " + "  ·  ".join(parts)

func _refresh_stats() -> void:
	if _stats_label == null:
		return
	var t := loadout.effective_primary_tuning()
	var gun := loadout.effective_gun_data(loadout.primary_kind)
	var pellet_txt := "  •  %d PELLETS" % gun.pellet_count \
		if gun != null and gun.pellet_count > 1 else ""
	_stats_label.text = "%s  •  DMG %.0f / %.0f / %.0f%s  •  HEAD x%.1f  •  ADS %.2fs  •  MAG %d\nRECOIL %.3f / %.3f  •  HIP %.2f°  •  ADS %.2f°  •  RANGE %.0fm / %.0fm  •  RELOAD %.1fs  •  %d RPM" % [
		t.weapon_name, t.damage_close, t.damage_mid, t.damage_far, pellet_txt,
		t.head_mult, t.ads_time_secs, t.mag_size,
		t.recoil_vertical, t.recoil_horizontal,
		t.hip_spread_deg, t.ads_spread_deg,
		t.range_close_m, t.range_far_m, t.reload_secs, int(t.rpm()),
	]
	var ratios := [
		clampf(t.damage_close / 92.0, 0.03, 1.0),
		clampf(t.rpm() / 900.0, 0.03, 1.0),
		clampf(float(t.mag_size) / 100.0, 0.03, 1.0),
		clampf((0.48 - t.ads_time_secs) / 0.30, 0.03, 1.0),
	]
	for i in mini(_stat_bars.size(), ratios.size()):
		var bar: Dictionary = _stat_bars[i]
		(bar["fill"] as ColorRect).size.x = float(bar["w"]) * ratios[i]

## Selected = dark slab + orange border (lobby selection language),
## never the old full-orange fill that buried the card type.
func _set_selected(b: Button, selected: bool) -> void:
	b.add_theme_stylebox_override("normal", TryHardsUiKit.card_style(
		Color(0.16, 0.07, 0.02, 0.96) if selected else Color(0.07, 0.10, 0.14, 0.94),
		TryHardsUiKit.COL_ACCENT if selected else Color(0.38, 0.42, 0.48)))
	b.add_theme_stylebox_override("hover", TryHardsUiKit.card_style(
		Color(0.20, 0.09, 0.03, 0.96) if selected else Color(0.11, 0.15, 0.20, 0.96),
		TryHardsUiKit.COL_ACCENT if selected else Color(0.52, 0.56, 0.62)))
	b.add_theme_stylebox_override("pressed", TryHardsUiKit.card_style(
		Color(0.12, 0.05, 0.015, 0.98), TryHardsUiKit.COL_ACCENT))

func _on_gun_pressed(kind: int) -> void:
	if active_slot == "primary":
		_on_primary_pressed(kind)
	else:
		_on_secondary_pressed(kind)
	# Slot cards show the equipped gun: rebuild so name/silhouette
	# follow the pick (cheap, code-built screen).
	_build()

func _on_primary_pressed(kind: int) -> void:
	if loadout.set_primary(kind):
		loadout_changed.emit(loadout)

func _on_secondary_pressed(kind: int) -> void:
	if loadout.set_secondary(kind):
		loadout_changed.emit(loadout)

## Cycle one slot on the primary weapon: NONE -> first attachment ->
## ... -> last -> NONE. Emits loadout_changed.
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
	loadout.set_attachment(loadout.primary_kind, slot, String(next_att["id"]))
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

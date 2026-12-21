## LoadoutUI — the gunsmith / loadout screen (gap #4).
##
## Standalone screen built in code like the other UI screens
## (settings_panel.gd pattern): viewport-scaled from the live size,
## rebuilt on size_changed, industrial-terminal look via TryHardsUiKit.
## Pick primary / secondary (all 17 GunData guns, 9-col grid), cycle one attachment
## per slot (barrel / optic / stock / grip / ammo) on the primary, and
## toggle up to 2 perks. A live stats readout shows the primary's
## effective tuning (damage bands, ADS time, recoil, spread, range,
## mag) so the player sees what each attachment does.
##
## API for the menu (Integration Lead plugs it in after the prototype):
##   setup(loadout) -> show_loadout() / hide_loadout()
##   signal loadout_changed(loadout) — every selection change
##   signal closed — hide_loadout() after the screen was visible
## The screen never saves: the menu owns persistence (LoadoutStore)
## and saves on loadout_changed / closed. It runs standalone headless
## for tests (no network, no combat needed).
class_name LoadoutUI
extends CanvasLayer

signal loadout_changed(loadout: Loadout)
signal closed
## Patrick bug (2026-12-13): selecting a loadout gave no way into
## training with the bots — CLOSE only returned to the home screen.
## DEPLOY hides this screen WITHOUT emitting closed (closed re-shows
## the home menu over the match) and asks the menu to start the
## solo bot match with this loadout equipped.
signal deploy_requested

const COL_BG := Color(0.05, 0.07, 0.09, 1.0)
const DISPLAY_FONT := preload("res://fonts/JetBrainsMono-Bold.ttf")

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
## for the level/XP/weapon-level/daily-missions strip. Null = hidden.
var progress: TryHardsProgress

var _root: Control
var _primary_buttons: Dictionary = {} # kind -> Button
var _secondary_buttons: Dictionary = {} # kind -> Button
var _slot_buttons: Dictionary = {} # slot -> Button
var _perk_buttons: Dictionary = {} # perk id -> Button
var _stats_label: Label
var _equipment_button: Button # Phase 6 equipment cycle
var _progression_label: Label # meta strip: level/XP/weapon level/missions
var _camo_buttons: Dictionary = {} # camo id -> Button (primary weapon)
var _camo_label: Label
var _camo_target_secondary := false # camo row edits primary/secondary
var _camo_target_button: Button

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

## DEPLOY: straight into training with the bots, loadout equipped.
## Deliberately does NOT emit closed — the menu's closed handler
## re-shows the home screen, which would strand it over the match.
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

func _build() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
		_primary_buttons.clear()
		_secondary_buttons.clear()
		_slot_buttons.clear()
		_perk_buttons.clear()
		_camo_buttons.clear()
	var vp := get_viewport()
	var scale := TryHardsUiKit.scale_factor(vp)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)

	TryHardsUiKit.centred_label(_root, vp, scale, "LOADOUT", Vector2(0, -470), Vector2(600, 56), 56)

	TryHardsUiKit.centred_label(_root, vp, scale, "PRIMARY", Vector2(0, -428), Vector2(600, 36), 30)
	for i in GUN_KINDS.size():
		var kind: int = GUN_KINDS[i]
		var b := TryHardsUiKit.centred_button(_root, vp, scale, WEAPON_NAMES[kind], Vector2(-820 + (i % 9) * 205, -394 + (i / 9) * 58), Vector2(190, 50), 24, false)
		b.name = "Primary_%s" % WEAPON_NAMES[kind]
		b.pressed.connect(_on_primary_pressed.bind(kind))
		_primary_buttons[kind] = b

	TryHardsUiKit.centred_label(_root, vp, scale, "SECONDARY", Vector2(0, -258), Vector2(600, 36), 30)
	for i in GUN_KINDS.size():
		var kind2: int = GUN_KINDS[i]
		var b2 := TryHardsUiKit.centred_button(_root, vp, scale, WEAPON_NAMES[kind2], Vector2(-820 + (i % 9) * 205, -226 + (i / 9) * 58), Vector2(190, 50), 24, false)
		b2.name = "Secondary_%s" % WEAPON_NAMES[kind2]
		b2.pressed.connect(_on_secondary_pressed.bind(kind2))
		_secondary_buttons[kind2] = b2

	TryHardsUiKit.centred_label(_root, vp, scale, "ATTACHMENTS — PRIMARY", Vector2(0, -112), Vector2(900, 36), 30)
	for i in AttachmentDefs.SLOTS.size():
		var slot: String = AttachmentDefs.SLOTS[i]
		var sb := TryHardsUiKit.centred_button(_root, vp, scale, "", Vector2(-480 + i * 240, -76), Vector2(220, 64), 26, false)
		sb.name = "Slot_%s" % slot
		sb.pressed.connect(_on_slot_pressed.bind(slot))
		_slot_buttons[slot] = sb

	TryHardsUiKit.centred_label(_root, vp, scale, "PERKS — PICK UP TO 2", Vector2(0, -22), Vector2(900, 36), 30)
	var perk_ids := PerkDefs.all_ids()
	for i in perk_ids.size():
		var pid: String = perk_ids[i]
		var perk: Dictionary = PerkDefs.by_id(pid)
		var row: int = i / 3
		var col: int = i % 3
		var pb := TryHardsUiKit.centred_button(_root, vp, scale, String(perk["name"]), Vector2(-320 + col * 320, 22 + row * 68), Vector2(280, 58), 26, false)
		pb.name = "Perk_%s" % pid
		pb.pressed.connect(_on_perk_pressed.bind(pid))
		_perk_buttons[pid] = pb

	# Weapon camo (BO6 wave 3): finish row for the primary gun.
	# Locked finishes show their weapon-level requirement and refuse
	# selection; swatch colour is the finish itself (dark, no yellow).
	_camo_label = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(0, 140), Vector2(1200, 36), 28)
	_camo_label.name = "CamoLabel"
	_camo_target_button = TryHardsUiKit.centred_button(_root, vp, scale, "", Vector2(800, 132), Vector2(230, 40), 22, false)
	_camo_target_button.name = "CamoTargetButton"
	_camo_target_button.pressed.connect(_on_camo_target_pressed)
	for i in WeaponCamo.CAMOS.size():
		var camo: Dictionary = WeaponCamo.CAMOS[i]
		var camo_id := String(camo["id"])
		var cb := TryHardsUiKit.centred_button(_root, vp, scale, "", Vector2(-720 + i * 240, 182), Vector2(228, 56), 20, false)
		cb.name = "Camo_%s" % camo_id
		cb.pressed.connect(_on_camo_pressed.bind(camo_id))
		_camo_buttons[camo_id] = cb

	_stats_label = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(-190, 248), Vector2(900, 80), 24)
	_stats_label.name = "StatsLabel"
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# Equipment (Phase 6): cycle FRAG/FLASH/SMOKE/STUN with the
	# spawn count each carries.
	_equipment_button = TryHardsUiKit.centred_button(_root, vp, scale, "", Vector2(520, 248), Vector2(360, 72), 28, false)
	_equipment_button.name = "EquipmentButton"
	_equipment_button.pressed.connect(_on_equipment_pressed)

	_progression_label = TryHardsUiKit.centred_label(_root, vp, scale, "", Vector2(0, 318), Vector2(1700, 68), 25, TryHardsUiKit.COL_OK)
	_progression_label.name = "ProgressionLabel"

	var close := TryHardsUiKit.centred_button(_root, vp, scale, "CLOSE", Vector2(-260, 380), Vector2(300, 80), 44, false)
	close.name = "CloseButton"
	close.pressed.connect(hide_loadout)

	var deploy := TryHardsUiKit.centred_button(_root, vp, scale, "DEPLOY — TRAINING", Vector2(200, 424), Vector2(560, 90), 44)
	deploy.name = "DeployButton"
	deploy.pressed.connect(_on_deploy_pressed)

	_refresh_all()

func _refresh_all() -> void:
	if _root == null:
		return
	for kind in _primary_buttons:
		_set_selected(_primary_buttons[kind], loadout.primary_kind == kind)
	for kind in _secondary_buttons:
		_set_selected(_secondary_buttons[kind], loadout.secondary_kind == kind)
	for slot in _slot_buttons:
		var att: Dictionary = AttachmentDefs.by_id(slot, loadout.attachment_for(loadout.primary_kind, slot))
		(_slot_buttons[slot] as Button).text = "%s: %s" % [slot.to_upper(), String(att["name"])]
		_set_selected(_slot_buttons[slot], String(att["id"]) != "none")
	for pid in _perk_buttons:
		_set_selected(_perk_buttons[pid], loadout.perks.has(pid))
	if _equipment_button != null:
		_equipment_button.text = "EQUIP: %s x%d" % [
			Grenade.name_for_kind(loadout.equipment_kind),
			Grenade.SPAWN_COUNTS[loadout.equipment_kind]]
		_set_selected(_equipment_button, loadout.equipment_kind != Grenade.Kind.FRAG)
	_refresh_camos()
	_refresh_stats()
	_refresh_progression()

## Meta strip: player level/title + XP bar, primary weapon level,
## next rank unlock, and today's three daily missions with progress.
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
	var next_txt := "  ·  NEXT LV %d %s" % [int(nxt["level"]), String(nxt["name"])] if not nxt.is_empty() else "  ·  MAX LEVEL"
	var line1 := "LV %d %s  ·  XP %d/%d [%s]  ·  %s LV %d%s  ·  MEDALS %d" % [
		progress.level(), progress.title(), lp.x, lp.y, bar,
		String(WEAPON_NAMES.get(loadout.primary_kind, "GUN")),
		progress.weapon_level(loadout.primary_kind), next_txt,
		progress.total_medals()]
	var parts: Array[String] = []
	for m in progress.daily_missions():
		parts.append("%s %d/%d%s" % [String(m["name"]), int(m["progress"]),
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

func _set_selected(b: Button, selected: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(1.0, 0.30, 0.0, 0.95) if selected else Color(0.15, 0.18, 0.22, 0.9)
	normal.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", normal)

## Camo row state: swatch background = the finish, orange border =
## worn, dim + "LV n" = locked on this weapon. The label names the
## worn finish and the next unlock for the primary gun.
func _refresh_camos() -> void:
	if _camo_label == null:
		return
	var kind := loadout.secondary_kind if _camo_target_secondary \
		else loadout.primary_kind
	var lvl := progress.weapon_level(kind) if progress != null else 1
	var worn := loadout.camo_for(kind)
	if _camo_target_button != null:
		_camo_target_button.text = "FOR: %s" % (
			"SECONDARY" if _camo_target_secondary else "PRIMARY")
	for camo in WeaponCamo.CAMOS:
		var camo_id := String(camo["id"])
		var b: Button = _camo_buttons.get(camo_id)
		if b == null:
			continue
		var unlocked := WeaponCamo.is_unlocked_for_level(lvl, camo_id)
		b.text = String(camo["name"]) if unlocked \
			else "%s\nLV %d" % [String(camo["name"]), int(camo["unlock_level"])]
		var style := StyleBoxFlat.new()
		var swatch: Color = camo["swatch"]
		style.bg_color = swatch if unlocked else swatch.darkened(0.55)
		style.set_corner_radius_all(10)
		style.set_border_width_all(4 if camo_id == worn else 1)
		style.border_color = Color(1.0, 0.30, 0.0) if camo_id == worn \
			else Color(0.45, 0.50, 0.55, 0.8)
		b.add_theme_stylebox_override("normal", style)
		b.add_theme_stylebox_override("hover", style)
		b.add_theme_stylebox_override("pressed", style)
		b.modulate = Color(1, 1, 1, 1.0 if unlocked else 0.55)
	var next_camo := WeaponCamo.next_locked(lvl)
	var next_txt := "  ·  NEXT: %s AT %s LV %d" % [
		String(next_camo["name"]),
		String(WEAPON_NAMES.get(kind, "GUN")),
		int(next_camo["unlock_level"])] if not next_camo.is_empty() \
		else "  ·  ALL CAMOS UNLOCKED"
	_camo_label.text = "CAMO — %s%s" % [
		String(WeaponCamo.by_id(worn)["name"]), next_txt]

func _on_camo_target_pressed() -> void:
	_camo_target_secondary = not _camo_target_secondary
	_refresh_camos()

func _on_camo_pressed(camo_id: String) -> void:
	var kind := loadout.secondary_kind if _camo_target_secondary \
		else loadout.primary_kind
	var lvl := progress.weapon_level(kind) if progress != null else 1
	if not WeaponCamo.is_unlocked_for_level(lvl, camo_id):
		return # locked: requirement is on the button, no fake equip
	if loadout.set_camo(kind, camo_id):
		_refresh_all()
		loadout_changed.emit(loadout)

func _on_primary_pressed(kind: int) -> void:
	if loadout.set_primary(kind):
		_refresh_all()
		loadout_changed.emit(loadout)

func _on_secondary_pressed(kind: int) -> void:
	if loadout.set_secondary(kind):
		_refresh_all()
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

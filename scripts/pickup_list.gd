## PickupList — WZ-style nearby-loot menu (Patrick 2026-12-21).
## Lists every drop near the player (gun/ammo, armour plate,
## equipment), nearest first; tap a row to claim that exact item
## instead of whatever USE would pick. Claims reuse the existing
## paths (WeaponPickup.try_swap -> LAN report, plate/equipment
## try_pickup) and revalidate distance + availability at tap
## time, so a stale row can never claim a drop that moved,
## expired, or was taken by another phone.
class_name PickupList
extends PanelContainer

signal entry_claimed(entry: Dictionary)

const LIST_RANGE := 3.5 # show rows this close (WZ menu range)
const CLAIM_RANGE := 2.2 # tap only works this close (= USE range)
const MAX_ROWS := 5

var ui_scale := 1.0
var _rows_box: VBoxContainer
var _entries: Array[Dictionary] = []
var _combat: PlayerCombat
var _signature := ""

## All nearby drops sorted by distance, nearest first.
## Entry: {kind, node, title, detail, distance, in_range}
static func collect(tree: SceneTree, pos: Vector3,
		list_range: float = LIST_RANGE) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if tree == null:
		return out
	for node in tree.get_nodes_in_group("weapon_pickups"):
		var p := node as WeaponPickup
		if p == null or not p.is_available():
			continue
		var d := pos.distance_to(p.global_position)
		if d > list_range:
			continue
		var reserve := "∞" if p.reserve_ammo < 0 else str(p.reserve_ammo)
		out.append({
			"kind": "weapon", "node": p, "title": p.gun_name().to_upper(),
			"detail": "AMMO %d/%s" % [p.ammo_in_mag, reserve],
			"category": weapon_category(p.weapon_kind),
			"icon": weapon_icon(p.weapon_kind),
			"distance": d, "in_range": d <= CLAIM_RANGE,
		})
	for node in tree.get_nodes_in_group("armour_pickups"):
		var p := node as ArmourPlatePickup
		if p == null or not p.is_available():
			continue
		var d := pos.distance_to(p.global_position)
		if d > list_range:
			continue
		out.append({
			"kind": "armour", "node": p, "title": "ARMOUR PLATE",
			"detail": "+1 PLATE", "category": "DEFENSE",
			"icon": "plate", "distance": d,
			"in_range": d <= CLAIM_RANGE,
		})
	for node in tree.get_nodes_in_group("equipment_pickups"):
		var p := node as EquipmentPickup
		if p == null or not p.is_available():
			continue
		var d := pos.distance_to(p.global_position)
		if d > list_range:
			continue
		out.append({
			"kind": "equipment", "node": p,
			"title": Grenade.name_for_kind(p.kind).to_upper(),
			"detail": "+1", "category": "TACTICAL",
			"icon": "grenade", "distance": d,
			"in_range": d <= CLAIM_RANGE,
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["distance"]) < float(b["distance"]))
	if out.size() > MAX_ROWS:
		out.resize(MAX_ROWS)
	return out


static func weapon_category(kind: int) -> String:
	match kind:
		WeaponDefs.WeaponKind.PUMP_SHOTGUN, WeaponDefs.WeaponKind.MAG_SHOTGUN, WeaponDefs.WeaponKind.SEMI_SHOTGUN:
			return "SHOTGUN"
		WeaponDefs.WeaponKind.CHASSIS_SNIPER, WeaponDefs.WeaponKind.WOOD_SNIPER:
			return "SNIPER RIFLE"
		WeaponDefs.WeaponKind.BATTLE_MARKSMAN:
			return "MARKSMAN RIFLE"
		WeaponDefs.WeaponKind.GPMG:
			return "LIGHT MACHINE GUN"
		WeaponDefs.WeaponKind.MP5, WeaponDefs.WeaponKind.BULLPUP_SMG, WeaponDefs.WeaponKind.CLASSIC_SMG, WeaponDefs.WeaponKind.FOLDING_SMG:
			return "SUBMACHINE GUN"
		WeaponDefs.WeaponKind.GLOCK, WeaponDefs.WeaponKind.COLT1911, WeaponDefs.WeaponKind.SERVICE_PISTOL:
			return "PISTOL"
		_:
			return "ASSAULT RIFLE"

static func weapon_icon(kind: int) -> String:
	match weapon_category(kind):
		"SHOTGUN": return "shotgun"
		"SNIPER RIFLE", "MARKSMAN RIFLE": return "sniper"
		"LIGHT MACHINE GUN": return "lmg"
		"SUBMACHINE GUN": return "smg"
		"PISTOL": return "pistol"
		_: return "rifle"

## Claim one entry for a combat. Revalidates the node is still
## alive, available, and in claim range of the combat right now.
static func claim(entry: Dictionary, combat: PlayerCombat) -> bool:
	if combat == null or combat.is_dead or combat.is_downed:
		return false
	var node: Variant = entry.get("node")
	if node == null or not is_instance_valid(node):
		return false
	var drop := node as Node3D
	if drop == null or not drop.is_inside_tree():
		return false
	if combat.global_position.distance_to(drop.global_position) > CLAIM_RANGE:
		return false
	match String(entry.get("kind", "")):
		"weapon":
			var p := node as WeaponPickup
			return p != null and p.is_available() and p.try_swap(combat)
		"armour":
			var p := node as ArmourPlatePickup
			return p != null and p.is_available() and p.try_pickup(combat)
		"equipment":
			var p := node as EquipmentPickup
			return p != null and p.is_available() and p.try_pickup(combat)
	return false

## --- Design pass v2 (Patrick 2026-12-21: v1 "not good") ---
## WZ/CODM language: right-anchored list, no outer box, sharp dark
## plates, accent spine, big white silhouette, condensed bold name,
## muted category + white ammo, distance + chevron. One header line.
const PANEL_W := 540.0 # ref px; touch_ui anchors this to the right edge
const ROW_H := 68.0
const FONT_BOLD: Font = preload("res://fonts/BarlowCondensed-Bold.ttf")
const FONT_SEMI: Font = preload("res://fonts/BarlowCondensed-SemiBold.ttf")
const FONT_MED: Font = preload("res://fonts/BarlowCondensed-Medium.ttf")
const INK := Color(0.97, 0.98, 0.99)
const MUTED := Color(0.66, 0.71, 0.77)
const ORANGE := Color(1.0, 0.42, 0.04)
const CYAN := Color(0.0, 0.85, 1.0)
const PLATE := Color(0.02, 0.025, 0.03, 0.84)
const PLATE_DIM := Color(0.02, 0.025, 0.03, 0.55)
const HAIRLINE := Color(1, 1, 1, 0.14)

var _count_label: Label

static func accent_for(entry: Dictionary) -> Color:
	match String(entry.get("kind", "")):
		"weapon": return ORANGE
		_: return CYAN # armour + equipment; palette is black/orange/cyan

func _tracked(base: Font, spacing: int, slant: bool = false) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = base
	fv.spacing_glyph = spacing
	if slant: # BO6 plates/labels lean forward
		fv.variation_transform = Transform2D(Vector2(1, 0), Vector2(-0.10, 1), Vector2.ZERO)
	return fv

func _label(text: String, font: Font, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", maxi(10, int(size * ui_scale)))
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _plate(color: Color, border: Color = HAIRLINE, width: int = 1) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.border_color = border
	b.set_border_width_all(width)
	b.set_corner_radius_all(0) # sharp plates, never bubbly
	b.shadow_color = Color(0, 0, 0, 0.35)
	b.shadow_size = int(6 * ui_scale)
	b.shadow_offset = Vector2(0, 2 * ui_scale)
	return b

func _ready() -> void:
	name = "PickupList"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", StyleBoxEmpty.new()) # plates float, no outer box
	custom_minimum_size = Vector2(PANEL_W, 0) * ui_scale
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", int(6 * ui_scale))
	add_child(vbox)
	# One header line: orange tick, tracked title, count, muted prompt.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", int(10 * ui_scale))
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(head)
	# Header rule: orange-to-cyan segmented line under the title.
	var rule := HBoxContainer.new()
	rule.add_theme_constant_override("separation", int(4 * ui_scale))
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 14:
		var seg := ColorRect.new()
		seg.custom_minimum_size = Vector2(30, 4) * ui_scale
		seg.color = ORANGE if i < 4 else (CYAN if i < 9 else Color(1, 1, 1, 0.18))
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rule.add_child(seg)
	vbox.add_child(rule)
	var tick := ColorRect.new()
	tick.custom_minimum_size = Vector2(5, 26) * ui_scale
	tick.color = ORANGE
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(tick)
	var title := _label("NEARBY LOOT", _tracked(FONT_BOLD, 3), 30, INK)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	title.add_theme_constant_override("shadow_offset_x", 1)
	title.add_theme_constant_override("shadow_offset_y", 2)
	head.add_child(title)
	_count_label = _label("", FONT_SEMI, 24, CYAN)
	head.add_child(_count_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(spacer)
	var prompt := _label("TAP TO TAKE", _tracked(FONT_MED, 2), 21, MUTED)
	prompt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(prompt)
	_rows_box = VBoxContainer.new()
	_rows_box.name = "Rows"
	_rows_box.add_theme_constant_override("separation", int(6 * ui_scale))
	vbox.add_child(_rows_box)
	visible = false

## Refresh from live drops. Rebuilds rows only when the set or
## order changes, so buttons never churn under the player's thumb.
func refresh(combat: PlayerCombat) -> void:
	_combat = combat
	if combat == null or combat.is_dead or combat.is_downed \
			or not is_inside_tree():
		visible = false
		_signature = ""
		return
	_entries = collect(get_tree(), combat.global_position)
	visible = not _entries.is_empty()
	if not visible:
		_signature = ""
		return
	if _count_label != null:
		_count_label.text = str(_entries.size())
	var sig := ""
	for e in _entries:
		sig += "%s:%d:%s|%s|%.1f;" % [e["kind"],
			(e["node"] as Node).get_instance_id(), e["title"],
			"1" if e["in_range"] else "0", float(e["distance"])]
	if sig == _signature:
		return
	_signature = sig
	for child in _rows_box.get_children():
		child.queue_free()
	for i in _entries.size():
		_rows_box.add_child(_make_row(_entries[i], i))

func _make_row(entry: Dictionary, index: int) -> Button:
	var in_range := bool(entry["in_range"])
	var accent := accent_for(entry)
	var btn := Button.new()
	btn.name = "PickupRow%d" % index
	btn.text = ""
	btn.custom_minimum_size = Vector2(PANEL_W, ROW_H) * ui_scale
	btn.clip_contents = true
	var normal := _plate(PLATE if in_range else PLATE_DIM)
	normal.skew = Vector2(-0.03, 0.0)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("disabled", normal)
	var hover := _plate(Color(0.07, 0.08, 0.09, 0.92), Color(accent, 0.8),
		maxi(1, int(1.5 * ui_scale)))
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed",
		_plate(Color(accent, 0.32), accent, maxi(1, int(1.5 * ui_scale))))
	btn.disabled = not in_range
	btn.pressed.connect(_on_row_pressed.bind(entry))
	if not in_range:
		btn.modulate = Color(1, 1, 1, 0.55)
	# Spine | silhouette | name+category/ammo | distance + chevron
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", int(16 * ui_scale))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(row)
	var spine := ColorRect.new()
	spine.custom_minimum_size = Vector2(7, 0) * ui_scale
	spine.color = accent
	spine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spine)
	var icon := LootIcon.new()
	icon.kind = String(entry.get("icon", "rifle"))
	icon.accent = accent
	icon.ui_scale = ui_scale
	icon.custom_minimum_size = Vector2(124, ROW_H) * ui_scale
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid.add_theme_constant_override("separation", int(0 * ui_scale))
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := _label(String(entry["title"]), _tracked(FONT_BOLD, 1, true), 36, INK)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mid.add_child(title)
	var sub := HBoxContainer.new()
	sub.add_theme_constant_override("separation", int(8 * ui_scale))
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub.add_child(_label(String(entry.get("category", "")),
		_tracked(FONT_MED, 2), 20, MUTED))
	sub.add_child(_label("·", FONT_MED, 20, MUTED))
	sub.add_child(_label(String(entry["detail"]), FONT_SEMI, 21,
		accent if String(entry.get("kind", "")) != "weapon" else INK))
	mid.add_child(sub)
	row.add_child(mid)
	var right := HBoxContainer.new()
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.add_theme_constant_override("separation", int(6 * ui_scale))
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_label("%.1f m" % float(entry["distance"]),
		FONT_SEMI, 25, INK if in_range else MUTED))
	if in_range:
		right.add_child(_label("»", FONT_BOLD, 44, accent))
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(12, 0) * ui_scale
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(right)
	row.add_child(pad)
	return btn

func _on_row_pressed(entry: Dictionary) -> void:
	if claim(entry, _combat):
		entry_claimed.emit(entry)
	_signature = "" # force rebuild: drop changed/vanished
	refresh(_combat)

func entry_count() -> int:
	return _entries.size()

func entries() -> Array[Dictionary]:
	return _entries


## Code-drawn loot silhouettes: filled, large, white on the plate —
## class reads from proportions (scope = sniper, belt box = LMG,
## pump = shotgun, short = SMG/pistol). Accent only as a detail line.
class LootIcon:
	extends Control
	var kind := "rifle"
	var accent := Color(1.0, 0.42, 0.04)
	var ui_scale := 1.0
	func _draw() -> void:
		var w := size.x
		var h := size.y
		# Icon bay: cut-corner wash + accent corner tick.
		var cut := h * 0.22
		draw_colored_polygon(PackedVector2Array([
			Vector2(2 + cut, 4), Vector2(w - 2, 4), Vector2(w - 2, h - 4 - cut),
			Vector2(w - 2 - cut, h - 4), Vector2(2, h - 4), Vector2(2, 4 + cut)]),
			Color(1, 1, 1, 0.055))
		draw_polyline(PackedVector2Array([
			Vector2(2, 4 + cut), Vector2(2, 4), Vector2(2 + cut + 8, 4)]),
			accent, maxf(2.0, 3.0 * ui_scale), true)
		var ink := Color(0.94, 0.96, 0.98, 0.97)
		var dim := Color(0.58, 0.63, 0.69, 0.95)
		var t := maxf(2.0, 3.5 * ui_scale)
		match kind:
			"plate":
				var pts := PackedVector2Array([
					Vector2(w*0.38,h*0.10), Vector2(w*0.62,h*0.10),
					Vector2(w*0.71,h*0.32), Vector2(w*0.65,h*0.90),
					Vector2(w*0.35,h*0.90), Vector2(w*0.29,h*0.32)])
				draw_colored_polygon(pts, Color(accent, 0.28))
				draw_polyline(pts + PackedVector2Array([pts[0]]), ink, t, true)
				draw_line(Vector2(w*0.40,h*0.38), Vector2(w*0.60,h*0.38), accent, t*1.4, true)
				draw_line(Vector2(w*0.41,h*0.58), Vector2(w*0.59,h*0.58), ink, t, true)
			"grenade":
				draw_circle(Vector2(w*0.5,h*0.62), h*0.28, Color(accent, 0.30))
				draw_arc(Vector2(w*0.5,h*0.62), h*0.28, 0, TAU, 40, ink, t, true)
				draw_rect(Rect2(w*0.455,h*0.16,w*0.09,h*0.18), ink)
				draw_arc(Vector2(w*0.61,h*0.20), h*0.11, -1.2, 2.6, 20, accent, t, true)
				draw_line(Vector2(w*0.37,h*0.52), Vector2(w*0.63,h*0.52), dim, t, true)
				draw_line(Vector2(w*0.37,h*0.72), Vector2(w*0.63,h*0.72), dim, t, true)
			"pistol":
				var body := PackedVector2Array([
					Vector2(w*0.16,h*0.26), Vector2(w*0.82,h*0.26),
					Vector2(w*0.82,h*0.42), Vector2(w*0.56,h*0.42),
					Vector2(w*0.50,h*0.60), Vector2(w*0.44,h*0.60),
					Vector2(w*0.40,h*0.46), Vector2(w*0.34,h*0.84),
					Vector2(w*0.20,h*0.84), Vector2(w*0.26,h*0.42),
					Vector2(w*0.16,h*0.42)])
				draw_colored_polygon(body, ink)
				draw_line(Vector2(w*0.30,h*0.34), Vector2(w*0.76,h*0.34), accent, t*1.2, true)
			_:
				var bx := 0.94 if kind == "sniper" else (0.90 if kind == "shotgun" else (0.78 if kind == "smg" else 0.86))
				var y := h * 0.38
				var body := PackedVector2Array([
					Vector2(w*0.02,y+h*0.03), Vector2(w*0.16,y-h*0.05),
					Vector2(w*0.32,y-h*0.05), Vector2(w*0.36,y-h*0.12),
					Vector2(w*0.50,y-h*0.12), Vector2(w*0.54,y-h*0.04),
					Vector2(w*bx,y-h*0.04), Vector2(w*bx,y+h*0.05),
					Vector2(w*0.60,y+h*0.08), Vector2(w*0.57,y+h*0.40),
					Vector2(w*0.46,y+h*0.40), Vector2(w*0.43,y+h*0.11),
					Vector2(w*0.35,y+h*0.11), Vector2(w*0.32,y+h*0.34),
					Vector2(w*0.23,y+h*0.34), Vector2(w*0.21,y+h*0.09),
					Vector2(w*0.12,y+h*0.11), Vector2(w*0.05,y+h*0.26)])
				draw_colored_polygon(body, ink)
				draw_line(Vector2(w*0.58,y+h*0.17), Vector2(w*(bx-0.03),y+h*0.17), accent, t*1.4, true)
				if kind == "sniper":
					draw_rect(Rect2(w*0.34,y-h*0.24,w*0.28,h*0.09), accent)
				elif kind == "lmg":
					draw_rect(Rect2(w*0.40,y+h*0.08,w*0.22,h*0.34), Color(accent, 0.9))
				elif kind == "shotgun":
					draw_rect(Rect2(w*0.56,y+h*0.10,w*0.24,h*0.10), accent)
				elif kind == "smg":
					draw_line(Vector2(w*0.66,y+h*0.05), Vector2(w*0.70,y+h*0.36), dim, t*2.0, true)

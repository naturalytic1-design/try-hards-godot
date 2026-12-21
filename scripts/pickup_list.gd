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
			"detail": "+1 PLATE", "category": "ARMOUR",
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
			"detail": "EQUIPMENT +1", "category": "TACTICAL",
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

const FONT: Font = preload("res://fonts/JetBrainsMono-Bold.ttf")
const INK := Color(0.965, 0.975, 0.985)
const MUTED := Color(0.62, 0.68, 0.74)
const FAINT := Color(0.42, 0.47, 0.53)
const PANEL := Color(0.025, 0.035, 0.045, 0.94)
const ROW := Color(0.075, 0.09, 0.105, 0.96)
const ROW_DIM := Color(0.045, 0.055, 0.065, 0.88)
const LINE := Color(0.28, 0.34, 0.40, 0.55)

static func accent_for(entry: Dictionary) -> Color:
	match String(entry.get("kind", "")):
		"armour": return Color(0.20, 0.72, 1.0) # steel cyan
		"equipment": return Color(0.35, 0.95, 0.55) # tactical green
		_: return Color(1.0, 0.42, 0.04) # CoD orange, never yellow

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", maxi(10, int(size * ui_scale)))
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _box(color: Color, radius: int, border: Color = Color(0,0,0,0), width: int = 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.border_color = border
	b.set_border_width_all(width)
	# CoD panels are cut, not bubbly: near-square corners.
	b.corner_radius_top_left = int(2 * ui_scale)
	b.corner_radius_top_right = int(radius * ui_scale)
	b.corner_radius_bottom_left = int(radius * ui_scale)
	b.corner_radius_bottom_right = int(2 * ui_scale)
	b.shadow_color = Color(0, 0, 0, 0.45)
	b.shadow_size = int(10 * ui_scale)
	b.shadow_offset = Vector2(0, 4 * ui_scale)
	return b

func _ready() -> void:
	name = "PickupList"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(588, 0) * ui_scale
	var bg := _box(PANEL, 10, LINE, maxi(1, int(ui_scale)))
	bg.content_margin_left = 14 * ui_scale
	bg.content_margin_right = 14 * ui_scale
	bg.content_margin_top = 12 * ui_scale
	bg.content_margin_bottom = 12 * ui_scale
	add_theme_stylebox_override("panel", bg)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", int(8 * ui_scale))
	add_child(vbox)
	# Header: eyebrow + title left, action chip right, rule below.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", int(12 * ui_scale))
	vbox.add_child(head)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", int(1 * ui_scale))
	head.add_child(titles)
	var eyebrow := _label("GROUND LOOT", 15, Color(1.0, 0.42, 0.04))
	titles.add_child(eyebrow)
	titles.add_child(_label("NEARBY ITEMS", 30, INK))
	var chip := PanelContainer.new()
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var chip_box := _box(Color(1.0, 0.42, 0.04), 6)
	chip_box.content_margin_left = 12 * ui_scale
	chip_box.content_margin_right = 12 * ui_scale
	chip_box.content_margin_top = 7 * ui_scale
	chip_box.content_margin_bottom = 7 * ui_scale
	chip.add_theme_stylebox_override("panel", chip_box)
	chip.add_child(_label("TAP TO TAKE", 16, Color(0.03, 0.02, 0.01)))
	head.add_child(chip)
	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0, maxi(2, int(2 * ui_scale)))
	rule.color = Color(1.0, 0.42, 0.04, 0.85)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(rule)
	_rows_box = VBoxContainer.new()
	_rows_box.name = "Rows"
	_rows_box.add_theme_constant_override("separation", int(7 * ui_scale))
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
	if not in_range:
		accent = Color(accent, 0.38)
	var btn := Button.new()
	btn.name = "PickupRow%d" % index
	btn.text = ""
	btn.custom_minimum_size = Vector2(560, 82) * ui_scale
	btn.clip_contents = true
	var normal := _box(ROW if in_range else ROW_DIM, 8, LINE, maxi(1, int(ui_scale)))
	normal.content_margin_left = 0
	normal.content_margin_right = 14 * ui_scale
	normal.content_margin_top = 0
	normal.content_margin_bottom = 0
	btn.add_theme_stylebox_override("normal", normal)
	var hover := _box(Color(0.11, 0.13, 0.15, 0.98), 8, accent, maxi(1, int(2 * ui_scale)))
	hover.content_margin_left = 0
	hover.content_margin_right = 14 * ui_scale
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	var pressed := _box(Color(accent, 0.30), 8, accent, maxi(1, int(2 * ui_scale)))
	pressed.content_margin_left = 0
	pressed.content_margin_right = 14 * ui_scale
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", normal)
	btn.disabled = not in_range
	btn.pressed.connect(_on_row_pressed.bind(entry))
	# Row layout: rarity spine | icon tile | title/category | ammo+dist
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", int(14 * ui_scale))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(row)
	var spine := ColorRect.new()
	spine.custom_minimum_size = Vector2(6, 0) * ui_scale
	spine.color = accent
	spine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spine)
	var tile := PanelContainer.new()
	tile.custom_minimum_size = Vector2(92, 58) * ui_scale
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tile_box := _box(Color(0.02, 0.03, 0.04, 0.92), 6, Color(accent, 0.55), maxi(1, int(ui_scale)))
	tile.add_theme_stylebox_override("panel", tile_box)
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := LootIcon.new()
	icon.kind = String(entry.get("icon", "rifle"))
	icon.accent = accent
	icon.ui_scale = ui_scale
	icon.custom_minimum_size = Vector2(92, 58) * ui_scale
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(icon)
	row.add_child(tile)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid.add_theme_constant_override("separation", int(3 * ui_scale))
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := _label(String(entry["title"]), 27, INK if in_range else MUTED)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mid.add_child(title)
	var sub := _label("%s  ·  %s" % [entry.get("category", ""), entry["detail"]],
		16, accent if in_range else FAINT)
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mid.add_child(sub)
	row.add_child(mid)
	var right := VBoxContainer.new()
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.add_theme_constant_override("separation", int(2 * ui_scale))
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dist := _label("%.1f m" % float(entry["distance"]), 22, INK if in_range else MUTED)
	dist.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(dist)
	var action := _label("TAKE  ›" if in_range else "MOVE CLOSER", 14,
		accent if in_range else FAINT)
	action.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(action)
	row.add_child(right)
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


## Code-drawn loot glyphs: real silhouettes, no placeholder boxes.
class LootIcon:
	extends Control
	var kind := "rifle"
	var accent := Color(1.0, 0.42, 0.04)
	var ui_scale := 1.0
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var ink := Color(0.92, 0.95, 0.97, 0.96)
		var dim := Color(0.55, 0.60, 0.66, 0.9)
		var t := maxf(2.0, 3.0 * ui_scale)
		match kind:
			"plate":
				var pts := PackedVector2Array([
					Vector2(w*0.36,h*0.14), Vector2(w*0.64,h*0.14),
					Vector2(w*0.72,h*0.34), Vector2(w*0.66,h*0.86),
					Vector2(w*0.34,h*0.86), Vector2(w*0.28,h*0.34)])
				draw_colored_polygon(pts, Color(accent, 0.22))
				draw_polyline(pts + PackedVector2Array([pts[0]]), accent, t, true)
				draw_line(Vector2(w*0.38,h*0.42), Vector2(w*0.62,h*0.42), ink, t, true)
				draw_line(Vector2(w*0.40,h*0.60), Vector2(w*0.60,h*0.60), dim, t, true)
			"grenade":
				draw_circle(Vector2(w*0.5,h*0.60), h*0.27, Color(accent, 0.25))
				draw_arc(Vector2(w*0.5,h*0.60), h*0.27, 0, TAU, 32, accent, t, true)
				draw_line(Vector2(w*0.5,h*0.33), Vector2(w*0.5,h*0.18), ink, t, true)
				draw_arc(Vector2(w*0.60,h*0.20), h*0.10, -1.2, 2.4, 16, ink, t, true)
				draw_line(Vector2(w*0.38,h*0.52), Vector2(w*0.62,h*0.52), dim, t, true)
				draw_line(Vector2(w*0.38,h*0.68), Vector2(w*0.62,h*0.68), dim, t, true)
			"pistol":
				draw_line(Vector2(w*0.18,h*0.34), Vector2(w*0.78,h*0.34), ink, t*1.7, true)
				draw_line(Vector2(w*0.30,h*0.42), Vector2(w*0.40,h*0.78), ink, t*1.5, true)
				draw_line(Vector2(w*0.40,h*0.78), Vector2(w*0.52,h*0.78), accent, t, true)
				draw_line(Vector2(w*0.52,h*0.42), Vector2(w*0.58,h*0.58), dim, t, true)
			_:
				# Filled long-gun silhouette; proportions carry class.
				var bx := 0.88 if kind == "sniper" else (0.84 if kind == "shotgun" else 0.80)
				var y := h * 0.40
				var body := PackedVector2Array([
					Vector2(w*0.06,y+h*0.02), Vector2(w*0.20,y-h*0.04),
					Vector2(w*0.34,y-h*0.04), Vector2(w*0.38,y-h*0.10),
					Vector2(w*0.50,y-h*0.10), Vector2(w*0.54,y-h*0.03),
					Vector2(w*bx,y-h*0.03), Vector2(w*bx,y+h*0.05),
					Vector2(w*0.58,y+h*0.07), Vector2(w*0.56,y+h*0.34),
					Vector2(w*0.47,y+h*0.34), Vector2(w*0.44,y+h*0.10),
					Vector2(w*0.36,y+h*0.10), Vector2(w*0.34,y+h*0.30),
					Vector2(w*0.26,y+h*0.30), Vector2(w*0.24,y+h*0.08),
					Vector2(w*0.14,y+h*0.10), Vector2(w*0.08,y+h*0.22)])
				draw_colored_polygon(body, ink)
				draw_line(Vector2(w*0.58,y+h*0.16), Vector2(w*(bx-0.04),y+h*0.16), accent, t*1.3, true)
				if kind == "sniper":
					draw_line(Vector2(w*0.36,y-h*0.20), Vector2(w*0.60,y-h*0.20), accent, t*1.8, true)
				elif kind == "lmg":
					draw_rect(Rect2(w*0.42,y+h*0.10,w*0.20,h*0.30), Color(accent,0.85))
				elif kind == "shotgun":
					draw_line(Vector2(w*0.56,y+h*0.13), Vector2(w*0.76,y+h*0.13), accent, t*2.0, true)
				elif kind == "smg":
					draw_line(Vector2(w*0.66,y+h*0.05), Vector2(w*0.70,y+h*0.32), dim, t*1.6, true)

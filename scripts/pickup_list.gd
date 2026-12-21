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
			"kind": "weapon", "node": p, "title": p.gun_name(),
			"detail": "AMMO %d/%s" % [p.ammo_in_mag, reserve],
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
			"detail": "+1 PLATE", "distance": d,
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
			"title": Grenade.name_for_kind(p.kind),
			"detail": "EQUIPMENT +1", "distance": d,
			"in_range": d <= CLAIM_RANGE,
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["distance"]) < float(b["distance"]))
	if out.size() > MAX_ROWS:
		out.resize(MAX_ROWS)
	return out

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

func _ready() -> void:
	name = "PickupList"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.03, 0.04, 0.78)
	bg.border_color = Color(1.0, 0.45, 0.05, 0.9) # accent orange, no yellow
	bg.set_border_width_all(maxi(2, int(2.0 * ui_scale)))
	bg.set_corner_radius_all(int(14.0 * ui_scale))
	bg.set_content_margin_all(10.0 * ui_scale)
	add_theme_stylebox_override("panel", bg)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", int(6.0 * ui_scale))
	add_child(vbox)
	var header := Label.new()
	header.text = "NEARBY LOOT — TAP TO TAKE"
	header.add_theme_font_size_override("font_size", int(24.0 * ui_scale))
	header.add_theme_color_override("font_color", Color(1, 1, 1))
	vbox.add_child(header)
	_rows_box = VBoxContainer.new()
	_rows_box.name = "Rows"
	_rows_box.add_theme_constant_override("separation", int(6.0 * ui_scale))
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
		sig += "%s:%d:%s|%s;" % [e["kind"],
			(e["node"] as Node).get_instance_id(), e["title"],
			"1" if e["in_range"] else "0"]
	if sig == _signature:
		return
	_signature = sig
	for child in _rows_box.get_children():
		child.queue_free()
	for i in _entries.size():
		_rows_box.add_child(_make_row(_entries[i], i))

func _make_row(entry: Dictionary, index: int) -> Button:
	var btn := Button.new()
	btn.name = "PickupRow%d" % index
	var dist := "%.1fm" % float(entry["distance"])
	btn.text = "%s   %s   %s" % [entry["title"], entry["detail"], dist]
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(520.0, 56.0) * ui_scale
	btn.add_theme_font_size_override("font_size", int(28.0 * ui_scale))
	btn.add_theme_color_override("font_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_disabled_color",
		Color(0.75, 0.78, 0.82, 0.75))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.10, 0.12, 0.14, 0.92) \
		if entry["in_range"] else Color(0.06, 0.07, 0.08, 0.75)
	normal.set_corner_radius_all(int(10.0 * ui_scale))
	normal.set_content_margin_all(12.0 * ui_scale)
	btn.add_theme_stylebox_override("normal", normal)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.45, 0.18, 0.02, 0.95)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", normal)
	btn.disabled = not bool(entry["in_range"])
	btn.pressed.connect(_on_row_pressed.bind(entry))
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

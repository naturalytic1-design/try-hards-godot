## WeaponPickup — a dead player's/bot's gun on the ground
## (Patrick 2026-12-21). Real gun model (TPS profile GLB, black),
## name+ammo label, bobbing so it reads as loot. NOT walk-over:
## the player taps USE in range to swap (combat.pickup_weapon
## owns the rule; the swapped-out gun drops in its place).
## LAN: drop_id != 0 = server-tracked replica; claim goes
## through NetManager so every phone agrees.
class_name WeaponPickup
extends Area3D

const PICKUP_RADIUS := 2.2
const LIFETIME_SECS := 60.0

var weapon_kind: int = WeaponDefs.WeaponKind.AK
var ammo_in_mag := 0
var reserve_ammo := -1
var drop_id := 0 # 0 = offline/local only
var _available := true
var _life_left := LIFETIME_SECS
var _visual: Node3D
var _label: Label3D
var _t := 0.0

func setup(p_kind: int, p_mag: int, p_reserve: int, p_drop_id: int = 0) -> void:
	weapon_kind = p_kind
	ammo_in_mag = p_mag
	reserve_ammo = p_reserve
	drop_id = p_drop_id
	if is_inside_tree():
		_rebuild_visual()

func gun_name() -> String:
	var gun := GunData.load_for_kind(weapon_kind)
	return gun.display_name if gun != null else "WEAPON"

func prompt_text() -> String:
	var reserve := "∞" if reserve_ammo < 0 else str(reserve_ammo)
	return "TAP USE — %s  %d/%s" % [gun_name(), ammo_in_mag, reserve]

func is_available() -> bool:
	return _available

func _ready() -> void:
	add_to_group("weapon_pickups")
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = PICKUP_RADIUS
	shape.shape = sphere
	shape.position = Vector3.UP * 0.5
	add_child(shape)
	_rebuild_visual()

func _rebuild_visual() -> void:
	if _visual != null:
		_visual.queue_free()
	_visual = Node3D.new()
	_visual.name = "WeaponVisual"
	add_child(_visual)
	var gun := GunData.load_for_kind(weapon_kind)
	var prof: Dictionary = {}
	if gun != null:
		prof = TpsWeaponHold.profile_for(gun.gun_id)
	var path: String = prof.get("path", "")
	if path != "" and ResourceLoader.exists(path):
		var scene := ResourceLoader.load(path) as PackedScene
		if scene != null:
			var model: Node = scene.instantiate()
			_visual.add_child(model)
			if bool(prof.get("black", false)):
				TryHardsFpvBsRig.apply_black_materials(model)
			var hide_name: String = prof.get("hide_node", "")
			if hide_name != "":
				var dup := model.find_child(hide_name, true, false) as Node3D
				if dup != null:
					dup.visible = false
	# Lay the gun flat-ish, muzzle forward, floating at loot height.
	_visual.rotation_degrees = Vector3(0.0, 35.0, 0.0)
	_visual.position = Vector3.UP * 0.45
	_label = Label3D.new()
	_label.text = prompt_text()
	_label.font_size = 64
	_label.pixel_size = 0.0035
	_label.modulate = Color(1, 1, 1)
	_label.outline_size = 8
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3.UP * 0.55
	add_child(_label)

func _process(delta: float) -> void:
	if not _available:
		return
	_t += delta
	if _visual != null:
		_visual.rotation.y += delta * 0.9
		_visual.position.y = 0.45 + sin(_t * 2.4) * 0.05
	_life_left -= delta
	if _life_left <= 0.0:
		queue_free()

## Nearest available pickup to a world position, or null.
static func nearest(tree: SceneTree, pos: Vector3) -> WeaponPickup:
	var best: WeaponPickup = null
	var best_d := PICKUP_RADIUS
	for node in tree.get_nodes_in_group("weapon_pickups"):
		var p := node as WeaponPickup
		if p == null or not p.is_available():
			continue
		var d := pos.distance_to(p.global_position)
		if d <= best_d:
			best_d = d
			best = p
	return best

## Swap attempt by a combat (USE tap). On success this pickup
## becomes the swapped-out gun (same spot, its ammo), so two
## players can trade back and forth. LAN tracked drops route
## the claim through NetManager first.
func try_swap(combat: PlayerCombat) -> bool:
	if not _available or combat == null:
		return false
	var dropped := combat.pickup_weapon(weapon_kind, ammo_in_mag, reserve_ammo)
	if dropped.is_empty():
		return false
	var old_kind := weapon_kind
	var old_mag := ammo_in_mag
	var old_reserve := reserve_ammo
	weapon_kind = int(dropped["kind"])
	ammo_in_mag = int(dropped["mag"])
	reserve_ammo = int(dropped["reserve"])
	_life_left = LIFETIME_SECS
	_rebuild_visual()
	if drop_id != 0:
		var net := get_tree().get_first_node_in_group("tryhards_net_manager")
		if net != null and net.has_method("report_weapon_pickup"):
			net.report_weapon_pickup(drop_id, old_kind, old_mag, old_reserve,
				weapon_kind, ammo_in_mag, reserve_ammo, global_position)
	return true

## Server told us this drop changed hands elsewhere: become the
## gun they dropped, or vanish if they took it clean.
func apply_remote_swap(p_kind: int, p_mag: int, p_reserve: int) -> void:
	weapon_kind = p_kind
	ammo_in_mag = p_mag
	reserve_ammo = p_reserve
	_life_left = LIFETIME_SECS
	_rebuild_visual()

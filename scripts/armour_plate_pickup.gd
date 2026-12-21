## ArmourPlatePickup — BS-style armour plate on the ground
## (Patrick 2026-12-20 Phase 4). Code-built visual: a dark ceramic
## plate with an orange stripe, bobbing + spinning so it reads as
## loot, never a placeholder box. Walk over it to carry +1 plate
## (only in PLATES/BOTH health modes, capped inventory). Fixed
## spawns respawn after RESPAWN_SECS; a plate dropped on death is
## one_shot (gone once taken).
class_name ArmourPlatePickup
extends Area3D

const RESPAWN_SECS := 20.0
const PICKUP_RADIUS := 1.1

var one_shot := false
var _available := true
var _respawn_left := 0.0
var _visual: Node3D
var _t := 0.0

func _ready() -> void:
	add_to_group("armour_pickups")
	collision_layer = 0
	collision_mask = 2 # player/bot bodies
	monitoring = true
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = PICKUP_RADIUS
	shape.shape = sphere
	shape.position = Vector3.UP * 0.5
	add_child(shape)
	_visual = Node3D.new()
	_visual.name = "PlateVisual"
	add_child(_visual)
	var plate := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.34, 0.44, 0.05)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.18, 0.20) # dark ceramic, no yellow
	mat.metallic = 0.35
	mat.roughness = 0.45
	box.material = mat
	plate.mesh = box
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(plate)
	var stripe := MeshInstance3D.new()
	var stripe_box := BoxMesh.new()
	stripe_box.size = Vector3(0.34, 0.09, 0.056)
	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(1.0, 0.30, 0.0) # game accent orange
	stripe_mat.emission_enabled = true
	stripe_mat.emission = Color(1.0, 0.30, 0.0)
	stripe_mat.emission_energy_multiplier = 0.6
	stripe_box.material = stripe_mat
	stripe.mesh = stripe_box
	stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(stripe)
	_visual.position = Vector3.UP * 0.55
	body_entered.connect(_on_body_entered)

func is_available() -> bool:
	return _available

func _process(delta: float) -> void:
	_t += delta
	if _available and _visual != null:
		_visual.rotation.y += delta * 1.6
		_visual.position.y = 0.55 + sin(_t * 2.4) * 0.07
	elif not _available and not one_shot:
		_respawn_left -= delta
		if _respawn_left <= 0.0:
			_set_available(true)

func _set_available(on: bool) -> void:
	_available = on
	visible = on
	monitoring = on
	if not on:
		_respawn_left = RESPAWN_SECS

## The combat a body carries (bot = child PlayerCombat, local
## player body likewise), or null.
static func combat_for_body(body: Node) -> PlayerCombat:
	if body == null:
		return null
	if body is PlayerCombat:
		return body as PlayerCombat
	for child in body.get_children():
		if child is PlayerCombat:
			return child as PlayerCombat
	return null

func _on_body_entered(body: Node3D) -> void:
	try_pickup(body)

## Pickup attempt (also driven directly by tests/bots).
func try_pickup(body: Node) -> bool:
	if not _available:
		return false
	var combat := combat_for_body(body)
	if combat == null or not combat.pickup_plate():
		return false
	if one_shot:
		queue_free()
	else:
		_set_available(false)
	return true

## EquipmentPickup — thrown-equipment refill on the ground
## (Patrick 2026-12-20 Phase 6), reusing the plate-pickup
## pattern: code-built per-kind canister with a name label,
## bobbing + spinning so it reads as loot. Walk over it: same
## kind tops up, different kind only with empty hands (combat
## pickup_equipment owns the rule). Fixed spawns respawn;
## a death drop is one_shot.
class_name EquipmentPickup
extends Area3D

const RESPAWN_SECS := 25.0
const PICKUP_RADIUS := 1.1
const KIND_COLORS: Array[Color] = [
	Color(0.15, 0.30, 0.15), # frag olive
	Color(0.75, 0.78, 0.82), # flash silver
	Color(0.32, 0.38, 0.33), # smoke grey-green
	Color(0.16, 0.22, 0.34), # stun slate
]

var kind: int = Grenade.Kind.FRAG
var one_shot := false
var _available := true
var _respawn_left := 0.0
var _visual: Node3D
var _t := 0.0

func _ready() -> void:
	add_to_group("equipment_pickups")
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
	_visual.name = "EquipmentVisual"
	add_child(_visual)
	var body := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = KIND_COLORS[clampi(kind, 0, 3)]
	mat.metallic = 0.4
	mat.roughness = 0.45
	if kind == Grenade.Kind.FRAG:
		var ball := SphereMesh.new()
		ball.radius = 0.17
		ball.height = 0.34
		body.mesh = ball
	else:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.11
		cyl.bottom_radius = 0.11
		cyl.height = 0.34
		body.mesh = cyl
	body.material_override = mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(body)
	var stripe := MeshInstance3D.new()
	var band := BoxMesh.new()
	band.size = Vector3(0.26, 0.07, 0.26)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(1.0, 0.30, 0.0)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.30, 0.0)
	smat.emission_energy_multiplier = 0.6
	stripe.mesh = band
	stripe.material_override = smat
	stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(stripe)
	var label := Label3D.new()
	label.text = Grenade.name_for_kind(kind)
	label.font_size = 64
	label.pixel_size = 0.004
	label.modulate = Color(1, 1, 1)
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3.UP * 0.42
	_visual.add_child(label)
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

func _on_body_entered(body: Node3D) -> void:
	try_pickup(body)

## Pickup attempt (also driven directly by tests/bots).
func try_pickup(body: Node) -> bool:
	if not _available:
		return false
	var combat := ArmourPlatePickup.combat_for_body(body)
	if combat == null or not combat.pickup_equipment(kind):
		return false
	if one_shot:
		queue_free()
	else:
		_set_available(false)
	return true

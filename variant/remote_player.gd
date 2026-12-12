## RemotePlayer — LAN avatar for another peer (integration code,
## ours). Capsule body + head + CAR-15 silhouette + name label,
## group "Target" + Hit_Successful() so chafmere's hitscan contract
## damages it; the hit is forwarded to the host, which owns health.
class_name ChafmereRemotePlayer
extends StaticBody3D

signal hit(peer_id: int, damage: float)

var peer_id := 0
var display_name := "PLAYER"
var _target_pos := Vector3.ZERO
var _target_yaw := 0.0
var _has_target := false
var _body: MeshInstance3D
var _head: MeshInstance3D
var _label: Label3D

func _ready() -> void:
	add_to_group("Target")
	collision_layer = 1
	collision_mask = 0
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.35, 0.15) if peer_id != 1 \
		else Color(0.15, 0.55, 0.9)
	mat.roughness = 0.6
	_body = MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.35
	body_mesh.height = 1.8
	body_mesh.material = mat
	_body.mesh = body_mesh
	_body.position.y = 0.9
	add_child(_body)
	_head = MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.16
	head_mesh.height = 0.32
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.9, 0.72, 0.55)
	head_mesh.material = skin
	_head.mesh = head_mesh
	_head.position.y = 1.72
	add_child(_head)
	# Rifle silhouette in front of the chest, pointing with the body.
	var gun := MeshInstance3D.new()
	var gun_mesh := BoxMesh.new()
	gun_mesh.size = Vector3(0.07, 0.12, 0.75)
	var gun_mat := StandardMaterial3D.new()
	gun_mat.albedo_color = Color(0.08, 0.08, 0.1)
	gun_mesh.material = gun_mat
	gun.mesh = gun_mesh
	gun.position = Vector3(0.18, 1.35, -0.45)
	add_child(gun)
	_label = Label3D.new()
	_label.text = display_name
	_label.font_size = 96
	_label.pixel_size = 0.004
	_label.position.y = 2.15
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	add_child(_label)

func set_pose(pos: Vector3, yaw: float, _pitch: float) -> void:
	_target_pos = pos
	_target_yaw = yaw
	if not _has_target:
		_has_target = true
		global_position = pos
		rotation.y = yaw

func set_dead(dead: bool) -> void:
	visible = not dead
	set_deferred("collision_layer", 0 if dead else 1)

func Hit_Successful(damage: float, _direction: Vector3 = Vector3.ZERO,
		_position: Vector3 = Vector3.ZERO) -> void:
	hit.emit(peer_id, damage)

func _process(delta: float) -> void:
	if not _has_target:
		return
	var t := clampf(delta * 12.0, 0.0, 1.0)
	global_position = global_position.lerp(_target_pos, t)
	rotation.y = lerp_angle(rotation.y, _target_yaw, t)

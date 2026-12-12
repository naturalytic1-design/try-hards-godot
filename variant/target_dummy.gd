## TargetDummy — original Try Hards practice target for the chafmere
## variant (chafmere has no bots/match loop; these dummies are the
## shootable stand-in, named plainly — not bots). Group "Target" +
## Hit_Successful() is chafmere's hitscan contract.
class_name TargetDummy
extends StaticBody3D

var health := 100.0
var _mesh: MeshInstance3D
var _respawn := 0.0

func _ready() -> void:
	add_to_group("Target")
	_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 1.8, 0.4)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.2, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(0.5, 0.05, 0.08)
	box.material = mat
	_mesh.mesh = box
	_mesh.position.y = 0.9
	add_child(_mesh)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.6, 1.8, 0.4)
	col.shape = shape
	col.position.y = 0.9
	add_child(col)
	# Head block so headshots read visually.
	var head := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.32, 0.32, 0.32)
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.95, 0.8, 0.6)
	hb.material = hm
	head.mesh = hb
	head.position.y = 2.0
	add_child(head)

func Hit_Successful(damage: float, _direction: Vector3 = Vector3.ZERO,
		_position: Vector3 = Vector3.ZERO) -> void:
	if _respawn > 0.0:
		return
	health -= damage
	print("[TargetDummy] hit dmg=", damage, " hp=", health)
	if health <= 0.0:
		_respawn = 3.0
		visible = false
		set_deferred("collision_layer", 0)

func _process(delta: float) -> void:
	if _respawn > 0.0:
		_respawn -= delta
		if _respawn <= 0.0:
			health = 100.0
			visible = true
			collision_layer = 1

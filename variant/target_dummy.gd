## TargetDummy — original Try Hards training target for the chafmere
## variant (chafmere has no bots; these are the training-mode
## opponents, named plainly — not bots). They patrol-strafe, flash
## and stagger when hit, fall when killed, and respawn after 3 s.
## Group "Target" + Hit_Successful() is chafmere's hitscan contract.
class_name TargetDummy
extends StaticBody3D

signal killed(dummy: TargetDummy)
signal damaged(dummy: TargetDummy, hp: float)

var health := 100.0
var patrol_axis := Vector3.RIGHT
var patrol_range := 2.5
var patrol_speed := 1.1

var _mesh: MeshInstance3D
var _mat: StandardMaterial3D
var _respawn := 0.0
var _flash := 0.0
var _stagger := 0.0
var _home := Vector3.ZERO
var _phase := 0.0
var _dead := false

func _ready() -> void:
	add_to_group("Target")
	_home = position
	_phase = randf() * TAU
	_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 1.8, 0.4)
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.85, 0.2, 0.25)
	_mat.emission_enabled = true
	_mat.emission = Color(0.5, 0.05, 0.08)
	box.material = _mat
	_mesh.mesh = box
	_mesh.position.y = 0.9
	add_child(_mesh)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.6, 1.8, 0.4)
	col.shape = shape
	col.position.y = 0.9
	add_child(col)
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
	if _dead:
		return
	health -= damage
	_flash = 0.12
	_stagger = 0.25
	print("[TargetDummy] hit dmg=", damage, " hp=", health)
	damaged.emit(self, health)
	if health <= 0.0:
		_dead = true
		_respawn = 3.0
		rotation.x = -PI / 2.0
		set_deferred("collision_layer", 0)
		killed.emit(self)

func _process(delta: float) -> void:
	if _dead:
		_respawn -= delta
		if _respawn <= 0.0:
			_dead = false
			health = 100.0
			rotation.x = 0.0
			collision_layer = 1
			position = _home
		return
	if _flash > 0.0:
		_flash -= delta
		_mat.emission_energy_multiplier = 3.0 if _flash > 0.0 else 1.0
	if _stagger > 0.0:
		_stagger -= delta
	else:
		_phase += delta * patrol_speed
		position = _home + patrol_axis * sin(_phase) * patrol_range
		rotation.y = atan2(patrol_axis.x, patrol_axis.z) \
			+ (PI / 2.0 if cos(_phase) < 0.0 else -PI / 2.0)

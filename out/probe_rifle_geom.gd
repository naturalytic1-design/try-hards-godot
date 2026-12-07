extends SceneTree
const RIFLE_PATH := "res://assets/weapons/rifle-quaternius-zombie.glb"
func _init() -> void:
	var scene: PackedScene = load(RIFLE_PATH) as PackedScene
	var inst: Node = scene.instantiate()
	root.add_child(inst)
	_dump(inst, 0)
	quit(0)
func _dump(n: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	var extra := ""
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var aabb: AABB = mi.get_aabb()
		extra = " AABB pos=%s size=%s" % [_f(aabb.position), _f(aabb.size)]
		print("%s%s%s transform=%s" % [pad, n.name, extra, _f3((n as Node3D).transform)])
	elif n is Node3D:
		print("%s%s transform=%s" % [pad, n.name, _f3((n as Node3D).transform)])
	else:
		print("%s%s" % [pad, n.name])
	for c in n.get_children():
		_dump(c, depth + 1)
func _f(v: Vector3) -> String:
	return "(%.3f, %.3f, %.3f)" % [v.x, v.y, v.z]
func _f3(t: Transform3D) -> String:
	return "o=%s basisX=%s basisY=%s basisZ=%s" % [_f(t.origin), _f(t.basis.x), _f(t.basis.y), _f(t.basis.z)]

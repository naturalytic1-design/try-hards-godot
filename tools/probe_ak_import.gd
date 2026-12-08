extends SceneTree
# Headless probe: load the Mega AK GLB, print its Godot-space tree, transforms, and mesh AABBs.
func _init() -> void:
	var packed: PackedScene = load("res://assets/weapons/mega-ak-wood-stock-rifle.glb")
	if packed == null:
		print("PROBE_FAIL load returned null")
		quit(1)
		return
	var inst: Node = packed.instantiate()
	root.add_child(inst)
	_dump(inst, 0)
	quit(0)

func _dump(n: Node, depth: int) -> void:
	var pad: String = "  ".repeat(depth)
	var extra: String = ""
	if n is Node3D:
		var t: Transform3D = (n as Node3D).transform
		extra = " pos=%s rot_euler=%s scale=%s" % [t.origin, (n as Node3D).rotation, t.basis.get_scale()]
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n as MeshInstance3D
		var aabb: AABB = mi.get_aabb()
		extra += " mesh=%s tris=%d aabb_pos=%s aabb_size=%s" % [mi.mesh.resource_name, mi.mesh.get_surface_count(), aabb.position, aabb.size]
	print("%s%s (%s)%s" % [pad, n.name, n.get_class(), extra])
	for c in n.get_children():
		_dump(c, depth + 1)

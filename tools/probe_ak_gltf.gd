extends SceneTree
# Runtime probe via GLTFDocument (same conversion the editor importer applies).
func _init() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file("res://assets/weapons/mega-ak-wood-stock-rifle.glb", state)
	if err != OK:
		print("PROBE_FAIL append err=", err)
		quit(1)
		return
	var scene: Node = doc.generate_scene(state)
	root.add_child(scene)
	_dump(scene, 0)
	quit(0)

func _dump(n: Node, depth: int) -> void:
	var pad: String = "  ".repeat(depth)
	var extra: String = ""
	if n is Node3D:
		var t: Transform3D = (n as Node3D).transform
		extra = " pos=%s rot=%s scale=%s" % [t.origin, (n as Node3D).rotation, t.basis.get_scale()]
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n as MeshInstance3D
		var aabb: AABB = mi.get_aabb()
		extra += " surfaces=%d aabb_pos=%s aabb_size=%s" % [mi.mesh.get_surface_count(), aabb.position, aabb.size]
	print("%s%s (%s)%s" % [pad, n.name, n.get_class(), extra])
	for c in n.get_children():
		_dump(c, depth + 1)

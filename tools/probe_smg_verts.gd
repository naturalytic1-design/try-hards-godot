# Print first vertices of the SMG meshes in Godot import space.
extends SceneTree


func _init() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file("res://assets/viewmodel/smg-hands-base.glb", state)
	print("import err: ", err)
	var scene: Node = doc.generate_scene(state)
	var meshes: Array = []
	_collect(scene, "MeshInstance3D", meshes)
	for m in meshes:
		var mi: MeshInstance3D = m
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		var arrays: Array = mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var first3: Array = []
		for i in range(mini(3, verts.size())):
			first3.append(str(verts[i]))
		print("%s first3=%s node_scale=%s" % [mi.name, str(first3), str(mi.scale)])
	quit(0)


func _collect(n: Node, cls: String, out_arr: Array) -> void:
	if n.get_class() == cls:
		out_arr.append(n)
	for c in n.get_children():
		_collect(c, cls, out_arr)

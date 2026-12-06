extends Node
func _ready() -> void:
	var rig_scene: PackedScene = ResourceLoader.load("res://assets/characters/character-ual-standard.glb") as PackedScene
	var inst: Node = rig_scene.instantiate()
	add_child(inst)
	var skel: Skeleton3D = null
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			skel = n
		for ch in n.get_children():
			stack.append(ch)
	for b in ["spine_01", "spine_02", "spine_03", "pelvis", "neck_01"]:
		var idx := skel.find_bone(b)
		var basis: Basis = skel.get_bone_global_pose(idx).basis
		print("[UAL-AXES] %s rest global basis X=(%.2f,%.2f,%.2f) Y=(%.2f,%.2f,%.2f) Z=(%.2f,%.2f,%.2f)" % [b, basis.x.x, basis.x.y, basis.x.z, basis.y.x, basis.y.y, basis.y.z, basis.z.x, basis.z.y, basis.z.z])
	# Also the local rest (bone_rest) for spine_02.
	var idx2 := skel.find_bone("spine_02")
	var rest: Transform3D = skel.get_bone_rest(idx2)
	print("[UAL-AXES] spine_02 bone_rest basis X=(%.2f,%.2f,%.2f) Y=(%.2f,%.2f,%.2f) Z=(%.2f,%.2f,%.2f) origin=(%.2f,%.2f,%.2f)" % [rest.basis.x.x, rest.basis.x.y, rest.basis.x.z, rest.basis.y.x, rest.basis.y.y, rest.basis.y.z, rest.basis.z.x, rest.basis.z.y, rest.basis.z.z, rest.origin.x, rest.origin.y, rest.origin.z])
	print("[UAL-AXES] DONE")
	get_tree().quit()

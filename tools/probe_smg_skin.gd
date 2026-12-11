# Which bones drive the SMG gun meshes? Read the imported skin weights.
# Also print PBody/Rif orientation change rest->idle so the mesh barrel
# direction at idle can be computed from the correct driving bone.
extends SceneTree

const RIG := "res://assets/viewmodel/smg-fps-animations.glb"


func _init() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file(RIG, state)
	if err != OK:
		print("SKIN import err ", err)
		quit(1)
		return
	var scene: Node = doc.generate_scene(state)
	get_root().add_child(scene)
	await process_frame
	await process_frame
	var skel: Skeleton3D = _find_first(scene, "Skeleton3D") as Skeleton3D
	var player: AnimationPlayer = _find_first(scene, "AnimationPlayer") as AnimationPlayer
	var meshes: Array = []
	_collect(scene, "MeshInstance3D", meshes)
	for m in meshes:
		var mi: MeshInstance3D = m
		if mi.name == "Object_9":
			continue
		var skin: Skin = mi.skin
		print("MESH %s skin=%s skin_bones=%d" % [mi.name, str(skin), skin.get_bind_count() if skin != null else -1])
		if skin != null:
			for b in skin.get_bind_count():
				print("  bind %d bone=%s" % [b, skin.get_bind_name(b)])
		# Dominant bone per vertex (sample): count weights.
		var counts := {}
		for s in mi.mesh.get_surface_count():
			var arrs: Array = mi.mesh.surface_get_arrays(s)
			var bones: PackedInt32Array = arrs[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrs[Mesh.ARRAY_WEIGHTS]
			for vi in range(0, bones.size(), 4):
				var best_b: int = -1
				var best_w: float = 0.0
				for k in 4:
					if weights[vi + k] > best_w:
						best_w = weights[vi + k]
						best_b = bones[vi + k]
				if best_b >= 0:
					counts[best_b] = counts.get(best_b, 0) + 1
		print("  dominant-bone vertex counts: %s" % str(counts))
	# PBody / Rif orientation rest -> idle.
	var pb_rest: Transform3D = skel.get_bone_global_pose(skel.find_bone("PBody_058"))
	var rf_rest: Transform3D = skel.get_bone_global_pose(skel.find_bone("Rif_059"))
	var idle: Animation = player.get_animation("Rig|KDW_DPose_Idle")
	player.play("Rig|KDW_DPose_Idle")
	player.seek(idle.length * 0.5, true)
	await process_frame
	await process_frame
	player.speed_scale = 0.0
	var pb_idle: Transform3D = skel.get_bone_global_pose(skel.find_bone("PBody_058"))
	var rf_idle: Transform3D = skel.get_bone_global_pose(skel.find_bone("Rif_059"))
	var d_pb: Basis = pb_idle.basis * pb_rest.basis.inverse()
	var d_rf: Basis = rf_idle.basis * rf_rest.basis.inverse()
	print("PBODY delta * +Z = %s" % str((d_pb * Vector3(0, 0, 1)).normalized()))
	print("RIF delta * +Z = %s" % str((d_rf * Vector3(0, 0, 1)).normalized()))
	print("PBODY rest basis=%s" % str(pb_rest.basis))
	print("PBODY idle basis=%s" % str(pb_idle.basis))
	print("RIF rest basis=%s" % str(rf_rest.basis))
	print("RIF idle basis=%s" % str(rf_idle.basis))
	print("SKIN DONE")
	quit(0)


func _find_first(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var found: Node = _find_first(c, cls)
		if found != null:
			return found
	return null


func _collect(n: Node, cls: String, out_arr: Array) -> void:
	if n.get_class() == cls:
		out_arr.append(n)
	for c in n.get_children():
		_collect(c, cls, out_arr)

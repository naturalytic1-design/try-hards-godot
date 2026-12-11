# Probe: per mesh, how many vertices are Pmag_2-weighted and how strongly.
# Decides whether the spare mag can be hidden by bone scale/translate or
# shares vertices with the gun (partial weights -> distortion risk).
extends SceneTree


func _init() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file("res://assets/viewmodel/smg-fps-animations.glb", state)
	if err != OK:
		print("PMAGW import err ", err)
		quit(1)
		return
	var scene: Node = doc.generate_scene(state)
	var skel: Skeleton3D = _find_first(scene, "Skeleton3D") as Skeleton3D
	var pmag2_idx: int = skel.find_bone("Pmag_2_062")
	var pbody_idx: int = skel.find_bone("PBody_058")
	print("PMAGW Pmag_2 idx=%d PBody idx=%d" % [pmag2_idx, pbody_idx])
	print("PMAGW Pmag_2 rest global=%s" % str(skel.get_bone_global_pose(pmag2_idx)))
	_dump(scene, skel, pmag2_idx)
	quit(0)


func _dump(n: Node, skel: Skeleton3D, pmag2_idx: int) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.skin == null or mi.mesh == null:
			return
		# Map skin bind slot -> bone index.
		var bind_bone: Dictionary = {}
		for b in mi.skin.get_bind_count():
			bind_bone[b] = mi.skin.get_bind_bone(b)
		var total := 0
		var with_p2 := 0
		var full_p2 := 0
		var partial_p2 := 0
		var max_w := 0.0
		var min_v := Vector3(1e9, 1e9, 1e9)
		var max_v := Vector3(-1e9, -1e9, -1e9)
		for s in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			if bones.is_empty() or weights.is_empty():
				continue
			for vi in verts.size():
				total += 1
				var w := 0.0
				for k in 4:
					if bind_bone.get(bones[vi * 4 + k], -1) == pmag2_idx:
						w += weights[vi * 4 + k]
				if w > 0.0:
					with_p2 += 1
					max_w = maxf(max_w, w)
					if w >= 0.999:
						full_p2 += 1
					else:
						partial_p2 += 1
					min_v = min_v.min(verts[vi])
					max_v = max_v.max(verts[vi])
		if with_p2 > 0:
			print("PMAGW mesh %s verts=%d p2=%d full=%.0f partial=%d maxw=%.2f p2_AABB_min=%s max=%s" % [
				n.name, total, with_p2, float(full_p2), partial_p2, max_w, str(min_v), str(max_v)])
	for c in n.get_children():
		_dump(c, skel, pmag2_idx)


func _find_first(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var found: Node = _find_first(c, cls)
		if found != null:
			return found
	return null

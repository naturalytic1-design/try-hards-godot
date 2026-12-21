extends SceneTree
## Probe: UAL mannequin bind-pose geometry + bone rest transforms,
## so code-built operator gear seats on measured bounds, not guesses.
func _init() -> void:
	var scene := load("res://assets/characters/character-ual-standard.glb") as PackedScene
	var rig := scene.instantiate()
	root.add_child(rig)
	var skel: Skeleton3D = null
	for n in rig.find_children("*", "Skeleton3D", true, false):
		skel = n
	print("skeleton=", skel, " bones=", skel.get_bone_count() if skel else -1)
	for bname in ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head",
			"clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "thigh_l", "calf_l"]:
		var i := skel.find_bone(bname)
		if i >= 0:
			var rest := skel.get_bone_global_rest(i)
			print("BONE %s idx=%d rest_origin=%s basis=%s" % [bname, i, rest.origin, rest.basis])
	for n in rig.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		print("MESH %s skin=%s surfaces=%d aabb=%s parent=%s xform=%s" % [
			mi.name, mi.skin != null, mi.mesh.get_surface_count() if mi.mesh else -1,
			mi.get_aabb(), mi.get_parent().name, mi.transform])
		if mi.skin:
			print("  binds=", mi.skin.get_bind_count())
			for i in mi.skin.get_bind_count():
				print("  BIND %d %s" % [i, mi.skin.get_bind_name(i)])
			var mesh := mi.mesh as ArrayMesh
			for s in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(s)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				print("  surf %d verts=%d tris=%d color=%s uv=%s" % [s, verts.size(),
					idx.size() / 3, arrays[Mesh.ARRAY_COLOR] != null,
					arrays[Mesh.ARRAY_TEX_UV] != null])
				# Vertex bounds per dominant bind name (key bones).
				var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
				var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
				var bounds := {}
				for v in verts.size():
					var best := 0
					var bw := -1.0
					for k in 4:
						if weights[v * 4 + k] > bw:
							bw = weights[v * 4 + k]
							best = bones[v * 4 + k]
					var bn := mi.skin.get_bind_name(best)
					if not bounds.has(bn):
						bounds[bn] = AABB(verts[v], Vector3.ZERO)
					else:
						bounds[bn] = (bounds[bn] as AABB).expand(verts[v])
				for bn in bounds:
					print("  DOM %s aabb=%s" % [bn, bounds[bn]])
	quit()

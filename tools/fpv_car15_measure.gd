extends SceneTree
## Phase 1 measurement: actual CAR-15 geometry + DJMaesen arms skeleton.
## Dumps node tree, per-mesh AABBs in gun space, Z-slices of vertices,
## and arms bone rest positions in rig space. No rendering needed.

func _init() -> void:
	var gun: Node3D = TryHardsViewmodel.load_glb_scene("res://assets/weapons/car15-fpv.glb")
	get_root().add_child(gun)
	await process_frame
	print("=== GUN NODE TREE ===")
	_dump(gun, gun, 0)
	var meshes: Array = []
	_collect(gun, meshes)
	var all_verts: Array = [] # [Vector3 gun-space, mesh name]
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf: Transform3D = gun.global_transform.affine_inverse() * mi.global_transform
		var mn := Vector3(1e9, 1e9, 1e9)
		var mx := Vector3(-1e9, -1e9, -1e9)
		var nv := 0
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				var p: Vector3 = xf * v
				all_verts.append([p, String(mi.name)])
				mn = mn.min(p); mx = mx.max(p); nv += 1
		print("MESH ", mi.name, " verts=", nv, " aabb_min=", mn, " aabb_max=", mx,
			" size=", mx - mn, " centre=", (mn + mx) * 0.5)
	print("=== Z SLICES (gun space, muzzle -Z) ===")
	var z := -0.60
	while z <= 0.45:
		var mn := Vector3(1e9, 1e9, 1e9)
		var mx := Vector3(-1e9, -1e9, -1e9)
		var n := 0
		for e in all_verts:
			var p: Vector3 = e[0]
			if p.z >= z and p.z < z + 0.02:
				mn = mn.min(p); mx = mx.max(p); n += 1
		if n > 0:
			print("z=[%.2f,%.2f) n=%d x=[%.3f,%.3f] y=[%.3f,%.3f] w=%.3f h=%.3f" % [
				z, z + 0.02, n, mn.x, mx.x, mn.y, mx.y, mx.x - mn.x, mx.y - mn.y])
		z += 0.02
	print("=== TOP PROFILE (max y per z slice, sight line) ===")
	z = -0.60
	while z <= 0.45:
		var top := -1e9
		var top_x := 0.0
		for e in all_verts:
			var p: Vector3 = e[0]
			if p.z >= z and p.z < z + 0.02 and p.y > top:
				top = p.y; top_x = p.x
		if top > -1e8:
			print("z=[%.2f,%.2f) top_y=%.3f at_x=%.3f" % [z, z + 0.02, top, top_x])
		z += 0.02
	# Region queries: grip (below receiver near origin), trigger, mag,
	# handguard, muzzle, stock.
	_region(all_verts, "grip zone y<-0.02, z in [-0.06,0.10]",
		func(p: Vector3) -> bool: return p.y < -0.02 and p.z >= -0.06 and p.z <= 0.10)
	_region(all_verts, "below-receiver z in [-0.16,-0.04] (mag well/mag)",
		func(p: Vector3) -> bool: return p.y < 0.02 and p.z >= -0.16 and p.z <= -0.04)
	_region(all_verts, "handguard z in [-0.42,-0.16]",
		func(p: Vector3) -> bool: return p.z >= -0.42 and p.z <= -0.16)
	_region(all_verts, "muzzle z < -0.42",
		func(p: Vector3) -> bool: return p.z < -0.42)
	_region(all_verts, "stock z > 0.10",
		func(p: Vector3) -> bool: return p.z > 0.10)
	_region(all_verts, "above receiver y>0.13 (sights/carry handle)",
		func(p: Vector3) -> bool: return p.y > 0.13)

	print("=== ARMS SKELETON ===")
	var rig := TryHardsFpvBsRig.new()
	var holder := Node3D.new()
	get_root().add_child(holder)
	holder.add_child(rig)
	await process_frame
	await process_frame
	print("rig active=", rig.active)
	var sk := rig.skeleton
	print("bone_count=", sk.get_bone_count())
	for i in sk.get_bone_count():
		var parent := sk.get_bone_parent(i)
		print("BONE ", i, " ", sk.get_bone_name(i), " parent=",
			sk.get_bone_name(parent) if parent >= 0 else "-",
			" rest_rig=", rig._rest_pos(i))
	for side in ["L", "R"]:
		print(side, " l1=", rig._l1[side], " l2=", rig._l2[side])
	# Palm geometry: finger base bones relative to wrist, rest pose.
	for side in ["L", "R"]:
		var wri: int = rig._bones[side + ("_wrist_04" if side == "L" else "_wrist_027")]
		var wpos: Vector3 = rig._rest_pos(wri)
		for finger in ["point", "middle", "ring", "pink", "thumb"]:
			for j in range(1, 4):
				var idx := -1
				for i in sk.get_bone_count():
					if sk.get_bone_name(i).begins_with("%s_%s%d_" % [side, finger, j]):
						idx = i; break
				if idx >= 0:
					print(side, " ", finger, j, " ", sk.get_bone_name(idx),
						" rest_rig=", rig._rest_pos(idx),
						" rel_wrist=", rig._rest_pos(idx) - wpos)
	print("MEASURE DONE")
	quit(0)

func _region(verts: Array, label: String, pred: Callable) -> void:
	var mn := Vector3(1e9, 1e9, 1e9)
	var mx := Vector3(-1e9, -1e9, -1e9)
	var sum := Vector3.ZERO
	var n := 0
	for e in verts:
		var p: Vector3 = e[0]
		if pred.call(p):
			mn = mn.min(p); mx = mx.max(p); sum += p; n += 1
	if n > 0:
		print("REGION ", label, " n=", n, " min=", mn, " max=", mx,
			" centre=", (mn + mx) * 0.5, " centroid=", sum / n)

func _dump(n: Node, gun: Node3D, depth: int) -> void:
	var pad := "  ".repeat(depth)
	if n is Node3D:
		var n3 := n as Node3D
		var xf: Transform3D = gun.global_transform.affine_inverse() * n3.global_transform
		print(pad, n.name, " [", n.get_class(), "] pos=", xf.origin,
			" scale=", xf.basis.get_scale())
	else:
		print(pad, n.name, " [", n.get_class(), "]")
	for ch in n.get_children():
		_dump(ch, gun, depth + 1)

func _collect(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for ch in n.get_children():
		_collect(ch, out)

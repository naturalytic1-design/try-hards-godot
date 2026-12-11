# Direct SMG probe 2: gun-surface geometry at idle mid + reload mag excursion.
# Runs after the tree is live so global transforms are valid.
extends SceneTree

const RIG := "res://assets/viewmodel/smg-fps-animations.glb"


func _init() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file(RIG, state)
	if err != OK:
		print("PROBE2 import err ", err)
		quit(1)
		return
	var scene: Node = doc.generate_scene(state)
	get_root().add_child(scene)
	await process_frame
	await process_frame
	await process_frame
	var skel: Skeleton3D = _find_first(scene, "Skeleton3D") as Skeleton3D
	var player: AnimationPlayer = _find_first(scene, "AnimationPlayer") as AnimationPlayer
	var skel_xf: Transform3D = skel.global_transform
	# Gun meshes (not Object_9 arms): AABB in skeleton space.
	var meshes: Array = []
	_collect(scene, "MeshInstance3D", meshes)
	var gun_meshes: Array = []
	for m in meshes:
		var mi: MeshInstance3D = m
		if mi.name == "Object_9":
			continue
		gun_meshes.append(mi)
		var aabb: AABB = mi.mesh.get_aabb()
		var xf: Transform3D = skel_xf.affine_inverse() * mi.global_transform
		print("GUNMESH %s surfaces=%d skel_min=%s skel_max=%s" % [
			mi.name, mi.mesh.get_surface_count(), str(xf * aabb.position), str(xf * aabb.end)])
	# Idle mid: barrel dir, muzzle tip, nearest gun surface to each hand.
	var idle: Animation = player.get_animation("Rig|KDW_DPose_Idle")
	player.play("Rig|KDW_DPose_Idle")
	player.seek(idle.length * 0.5, true)
	await process_frame
	await process_frame
	player.speed_scale = 0.0
	var pb: Vector3 = skel.get_bone_global_pose(skel.find_bone("PBody_058")).origin
	var rf: Vector3 = skel.get_bone_global_pose(skel.find_bone("Rif_059")).origin
	var hl: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_L_016")).origin
	var hr: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_R_00")).origin
	var barrel: Vector3 = (rf - pb).normalized()
	print("IDLE barrel_dir=%s PBody=%s Rif=%s Hand_R=%s Hand_L=%s" % [str(barrel), str(pb), str(rf), str(hr), str(hl)])
	var muzzle: Vector3 = Vector3.ZERO
	var best: float = -1.0
	var near_r: float = 1e9
	var near_l: float = 1e9
	var near_r_p: Vector3 = Vector3.ZERO
	var near_l_p: Vector3 = Vector3.ZERO
	for mi in gun_meshes:
		var xf: Transform3D = skel_xf.affine_inverse() * (mi as MeshInstance3D).global_transform
		for s in (mi as MeshInstance3D).mesh.get_surface_count():
			var arrs: Array = (mi as MeshInstance3D).mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
			for v in verts:
				var p: Vector3 = xf * v
				var along: float = (p - pb).dot(barrel)
				if along > best:
					best = along
					muzzle = p
				var dr: float = p.distance_to(hr)
				if dr < near_r:
					near_r = dr
					near_r_p = p
				var dl: float = p.distance_to(hl)
				if dl < near_l:
					near_l = dl
					near_l_p = p
	print("MUZZLE tip=%s along_barrel=%.3f from PBody" % [str(muzzle), best])
	print("NEAREST gun surface to Hand_R=%.3f at %s" % [near_r, str(near_r_p)])
	print("NEAREST gun surface to Hand_L=%.3f at %s" % [near_l, str(near_l_p)])
	# Reload_fast: scan Pmag excursion from its rest pose.
	var rf_anim: Animation = player.get_animation("Rig|KDW_Reload_fast")
	var pmag_rest: Vector3 = skel.get_bone_global_pose(skel.find_bone("Pmag_061")).origin
	# Rest pose: stop first reads rest? No — use idle Pmag as reference instead.
	player.speed_scale = 1.0
	var max_d: float = 0.0
	var max_t: float = 0.0
	for i in 21:
		var t: float = rf_anim.length * float(i) / 20.0
		player.play("Rig|KDW_Reload_fast")
		player.seek(t, true)
		await process_frame
		await process_frame
		var pm: Vector3 = skel.get_bone_global_pose(skel.find_bone("Pmag_061")).origin
		var d: float = pm.distance_to(pmag_rest)
		var hld: float = pm.distance_to(skel.get_bone_global_pose(skel.find_bone("Hand_L_016")).origin)
		if d > max_d:
			max_d = d
			max_t = t
		print("RELOAD_FAST t=%.2f Pmag=%s dist_from_idle=%.3f Hand_L->Pmag=%.3f" % [t, str(pm), d, hld])
	print("RELOAD_FAST max Pmag excursion=%.3f at t=%.2f" % [max_d, max_t])
	# Reload_full same scan (shorter print).
	var rfull: Animation = player.get_animation("Rig|KDW_Reload_full")
	max_d = 0.0
	max_t = 0.0
	for i in 21:
		var t: float = rfull.length * float(i) / 20.0
		player.play("Rig|KDW_Reload_full")
		player.seek(t, true)
		await process_frame
		await process_frame
		var pm: Vector3 = skel.get_bone_global_pose(skel.find_bone("Pmag_061")).origin
		var d: float = pm.distance_to(pmag_rest)
		if d > max_d:
			max_d = d
			max_t = t
	print("RELOAD_FULL max Pmag excursion=%.3f at t=%.2f" % [max_d, max_t])
	player.stop()
	print("PROBE2 DONE")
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

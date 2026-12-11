# Does Godot's own skinning formula reproduce the RENDERED muzzle?
# The bone-rigid muzzle (PBody delta applied to the rest tip) lands at
# screen ~(0.31, 0.57) while the visible muzzle is ~(0.55, 0.32) — the
# file's IBMs are broken, so the skinned mesh sits ~30-40 deg off the
# bone math. Test: skinned = bone_global_PBody * IBM_PBody * v_mesh_tip
# (Godot's exact skinning formula, same IBMs the renderer uses). If the
# skinned point projects near (0.55, 0.32), the muzzle node must use
# skinning math, not bone math.
extends SceneTree

const RIG_PATH := "res://assets/viewmodel/smg-fps-animations.glb"


func _init() -> void:
	var root: Window = get_root()
	root.size = Vector2i(1280, 720)
	var cam := Camera3D.new()
	cam.fov = 80.0
	cam.near = 0.01
	cam.far = 20.0
	cam.current = true
	root.add_child(cam)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(RIG_PATH, state) != OK:
		print("SKINMZ import err")
		quit(1)
		return
	var rig: Node = doc.generate_scene(state)
	root.add_child(rig)
	await process_frame
	await process_frame
	var skel: Skeleton3D = _find_first(rig, "Skeleton3D") as Skeleton3D
	var player: AnimationPlayer = _find_first(rig, "AnimationPlayer") as AnimationPlayer
	var skel_xf: Transform3D = skel.global_transform
	# Muzzle-tip vertex: max-z Object_94 vertex in skeleton space, and
	# its raw mesh-space coords for the IBM formula.
	var mi94: MeshInstance3D = null
	var meshes: Array = []
	_collect(rig, "MeshInstance3D", meshes)
	for m in meshes:
		if (m as MeshInstance3D).name == "Object_94":
			mi94 = m as MeshInstance3D
	var tip_mesh := Vector3.ZERO
	var tip_skel := Vector3.ZERO
	var best_z: float = -1e9
	var xf94: Transform3D = skel_xf.affine_inverse() * mi94.global_transform
	for s in mi94.mesh.get_surface_count():
		var arrs: Array = mi94.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrs[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrs[Mesh.ARRAY_WEIGHTS]
		for vi in verts.size():
			var p: Vector3 = xf94 * verts[vi]
			if p.z > best_z:
				best_z = p.z
				tip_mesh = verts[vi]
				tip_skel = p
				# record dominant bone/weight of the tip vertex
				var bb: int = -1
				var bw: float = 0.0
				for k in 4:
					if weights[vi * 4 + k] > bw:
						bw = weights[vi * 4 + k]
						bb = bones[vi * 4 + k]
				print("SKINMZ tip vertex mesh=%s skel=%s bone=%d w=%.2f" % [str(tip_mesh), str(tip_skel), bb, bw])
	# IBM for PBody from Object_94's skin. Bind NAMES are empty in this
	# file — look it up by skeleton bone index (PBody_058 = bone 74).
	var skin: Skin = mi94.skin
	var ibm := Transform3D.IDENTITY
	var found := false
	var pb_idx: int = skel.find_bone("PBody_058")
	for b in skin.get_bind_count():
		if skin.get_bind_bone(b) == pb_idx:
			ibm = skin.get_bind_pose(b)
			found = true
			print("SKINMZ PBody bind %d IBM origin=%s basis_xlen=%.3f" % [b, str(ibm.origin), ibm.basis.x.length()])
	print("SKINMZ PBody bind found=%s (bone idx %d)" % [str(found), pb_idx])
	# Freeze at idle-mid (same as the render).
	var pbody_rest: Transform3D = skel.get_bone_global_pose(skel.find_bone("PBody_058"))
	var idle: Animation = player.get_animation("Rig|KDW_DPose_Idle")
	player.play("Rig|KDW_DPose_Idle")
	player.seek(idle.length * 0.5, true)
	await process_frame
	await process_frame
	player.speed_scale = 0.0
	var pbody_idle: Transform3D = skel.get_bone_global_pose(skel.find_bone("PBody_058"))
	var hr_s: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_R_00")).origin
	var hl_s: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_L_016")).origin
	var rf_s: Vector3 = skel.get_bone_global_pose(skel.find_bone("Rif_059")).origin
	var pb_s: Vector3 = pbody_idle.origin
	# Same rig transform as render_hip_direct.gd v3.
	var barrel_skel: Vector3 = (rf_s - pb_s).normalized()
	var barrel_tilt := deg_to_rad(7.7)
	var b_dir := Vector3(0, cos(barrel_tilt), -sin(barrel_tilt))
	var align := Quaternion(barrel_skel, b_dir)
	var m_basis := Basis(b_dir, deg_to_rad(15.0)) * Basis(align)
	var rig_basis: Basis = m_basis * Basis(Vector3(1, 0, 0), deg_to_rad(90.0))
	var rig_scale := 1.0 / 1.980106
	var rig_basis_scaled: Basis = rig_basis * Basis.from_scale(Vector3(rig_scale, rig_scale, rig_scale))
	var cluster_s: Vector3 = (hr_s + hl_s) * 0.5
	var cluster_pre: Vector3 = m_basis * cluster_s
	var target_w := Vector3(-0.005, -0.203, -0.55)
	var rig_pos: Vector3 = target_w - cluster_pre
	rig.transform = Transform3D(rig_basis_scaled, rig_pos)
	await process_frame
	await process_frame
	await process_frame
	var skel_w: Transform3D = skel.global_transform
	# Naive bone-rigid muzzle (render's marker).
	var t_pbody: Transform3D = pbody_idle * pbody_rest.affine_inverse()
	var muzzle_naive_w: Vector3 = skel_w * (t_pbody * tip_skel)
	# Skinned muzzle (Godot's formula).
	var muzzle_skinned_s: Vector3 = pbody_idle * ibm * tip_mesh
	var muzzle_skinned_w: Vector3 = skel_w * muzzle_skinned_s
	print("SKINMZ naive screen=%s skinned screen=%s (visible ~ (0.55, 0.32))" % [
		str(_screen(cam, muzzle_naive_w)), str(_screen(cam, muzzle_skinned_w))])
	print("SKINMZ skinned_skel=%s naive_skel=%s" % [str(muzzle_skinned_s), str(t_pbody * tip_skel)])
	print("SKINMZ DONE")
	quit(0)


func _find_first(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var found: Node = _find_first(c, cls)
		if found != null:
			return found
	return null


func _collect(n: Node, cls: String, out: Array) -> void:
	if n.get_class() == cls:
		out.append(n)
	for c in n.get_children():
		_collect(c, cls, out)


func _screen(cam: Camera3D, p: Vector3) -> Vector2:
	var view: Vector3 = cam.global_transform.affine_inverse() * p
	if view.z >= -0.001:
		return Vector2(-1, -1)
	var tan_half: float = tan(deg_to_rad(cam.fov * 0.5))
	var aspect: float = 1280.0 / 720.0
	var ndc_x: float = (view.x / -view.z) / (tan_half * aspect)
	var ndc_y: float = (view.y / -view.z) / tan_half
	return Vector2(0.5 + ndc_x * 0.5, 0.5 - ndc_y * 0.5)

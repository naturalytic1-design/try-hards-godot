# Probe ADS alignment via SKINNING: the marker render proved the
# PBody-delta bone math does NOT reproduce the rendered sights (the
# computed front sight floats in empty space). The renderer skins
# with the file's broken IBMs, so the sights must be computed the way
# the renderer does: skinned vertex = sum over skin binds of
# weight * bone_global_pose * IBM * vertex. Same for the muzzle (cross
# -check against the muzzle node). Then solve the ADS rotation +
# position from the SKINNED sight line.
# Run: xvfb-run -a godot --path . -s res://tools/probe_ads_skin.gd --rendering-driver opengl3
extends SceneTree

const RIG_PATH := "res://assets/viewmodel/smg-fps-animations.glb"
const VM_FOV := 77.0
const STEP := 1.0 / 60.0


func _init() -> void:
	var root: Window = get_root()
	root.size = Vector2i(1920, 1080)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.5, 0.5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.7
	var wenv := WorldEnvironment.new()
	wenv.environment = env
	root.add_child(wenv)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.2
	sun.shadow_enabled = false
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 90.0
	cam.near = 0.01
	cam.far = 20.0
	cam.current = true
	root.add_child(cam)
	var vm_script: Script = load("res://scripts/viewmodel.gd")
	var feel_script: Script = load("res://scripts/feel_preset.gd")
	var vm: Node = vm_script.new()
	cam.add_child(vm)
	var movement: Node = load("res://scripts/player_movement.gd").new()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	movement.add_child(shape)
	for i in 10:
		await process_frame
	vm.setup(null, movement, feel_script.new(), cam)
	for i in 10:
		await process_frame
	var skel: Skeleton3D = vm.get("_smg_skel")
	var pbody_idx: int = vm.get("_smg_pbody_idx")
	skel.reset_bone_poses()
	var pbody_rest: Transform3D = skel.get_bone_global_pose(pbody_idx)
	vm.set("_smg_clip", "")
	vm.get("_smg_player").play("Rig|KDW_DPose_Idle")
	vm.get("_smg_player").seek(0.82)
	vm.get("_smg_player").speed_scale = 0.0
	for i in 40:
		await process_frame
		vm._process(STEP)
	vm.set_ads(true)
	for i in 60:
		await process_frame
		vm._process(STEP)
	var gun_root: Node3D = vm.get("_gun_root")
	print("PROBESKIN ads_blend=%.3f gun_root_pos=%s gun_root_rot=%s" % [
		float(vm.get("_ads_blend")), str(gun_root.position), str(gun_root.rotation)])
	# Find the sight vertices on Object_93 (live rig) and skin them.
	var mi93 := _find_named(vm.get("_smg_rig"), "Object_93") as MeshInstance3D
	var rear := _skin_top_vertex(mi93, skel, 0.0, 0.30)
	var front := _skin_top_vertex(mi93, skel, 0.30, 0.62)
	var muzzle_node_w: Vector3 = (vm.get("muzzle") as Node3D).global_position
	var muzzle_skin_w: Vector3 = _skin_max_z_vertex(vm.get("_smg_rig"), skel, "Object_94")
	var hand_w: Vector3 = _bone_world(skel, "Hand_R_00")
	print("PROBESKIN skinned_world rear=%s front=%s muzzle_node=%s muzzle_skin=%s hand=%s" % [
		str(rear), str(front), str(muzzle_node_w), str(muzzle_skin_w), str(hand_w)])
	print("PROBESKIN screen rear=%s front=%s muzzle_node=%s muzzle_skin=%s hand=%s" % [
		str(vm.vm_screen_frac(cam, rear)), str(vm.vm_screen_frac(cam, front)),
		str(vm.vm_screen_frac(cam, muzzle_node_w)), str(vm.vm_screen_frac(cam, muzzle_skin_w)),
		str(vm.vm_screen_frac(cam, hand_w))])
	# Sight line + up in gun-root space, from the SKINNED sights.
	var r_gr: Vector3 = gun_root.to_local(rear)
	var f_gr: Vector3 = gun_root.to_local(front)
	var m_gr: Vector3 = gun_root.to_local(muzzle_node_w)
	var h_gr: Vector3 = gun_root.to_local(hand_w)
	var sight_dir: Vector3 = (f_gr - r_gr).normalized()
	var grip_vec: Vector3 = r_gr - h_gr
	var up_gr: Vector3 = (grip_vec - grip_vec.dot(sight_dir) * sight_dir).normalized()
	var sight_dir_cam: Vector3 = (gun_root.global_transform.basis * sight_dir).normalized()
	print("PROBESKIN gunroot rear=%s front=%s muzzle=%s hand=%s" % [str(r_gr), str(f_gr), str(m_gr), str(h_gr)])
	print("PROBESKIN sight_dir_gr=%s up_gr=%s barrel_off_axis_deg=%.2f sight_radius=%.3f" % [
		str(sight_dir), str(up_gr), rad_to_deg(sight_dir_cam.angle_to(Vector3(0, 0, -1))), r_gr.distance_to(f_gr)])
	var e1: Vector3 = up_gr.cross(sight_dir)
	var basis_s := Basis(e1, up_gr, sight_dir)
	var basis_t := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))
	var r_ads: Basis = basis_t * basis_s.transposed()
	var ads_euler: Vector3 = r_ads.get_euler()
	print("PROBESKIN ADS_ROT_EULER=%s (deg %s)" % [str(ads_euler), str(Vector3(rad_to_deg(ads_euler.x), rad_to_deg(ads_euler.y), rad_to_deg(ads_euler.z)))])
	var sight_rot: Vector3 = r_ads * r_gr
	var muzzle_rot: Vector3 = r_ads * m_gr
	var front_rot: Vector3 = r_ads * f_gr
	var hand_rot: Vector3 = r_ads * h_gr
	var new_ads_pos := Vector3(-sight_rot.x, -sight_rot.y, -0.50 - sight_rot.z)
	print("PROBESKIN sight_rot=%s muzzle_rot=%s front_rot=%s hand_rot=%s" % [
		str(sight_rot), str(muzzle_rot), str(front_rot), str(hand_rot)])
	print("PROBESKIN NEW_ADS_POS=%s" % str(new_ads_pos))
	var pred_r: Vector2 = _frac(new_ads_pos + sight_rot)
	var pred_f: Vector2 = _frac(new_ads_pos + front_rot)
	var pred_m: Vector2 = _frac(new_ads_pos + muzzle_rot)
	var pred_h: Vector2 = _frac(new_ads_pos + hand_rot)
	print("PROBESKIN predicted_screen rear=%s front=%s muzzle=%s hand=%s" % [str(pred_r), str(pred_f), str(pred_m), str(pred_h)])
	print("PROBESKIN DONE")
	quit(0)


func _frac(view: Vector3) -> Vector2:
	if view.z >= -0.001:
		return Vector2(-1, -1)
	var tan_half: float = tan(deg_to_rad(VM_FOV * 0.5))
	var aspect: float = 1920.0 / 1080.0
	var ndc_x: float = (view.x / -view.z) / (tan_half * aspect)
	var ndc_y: float = (view.y / -view.z) / tan_half
	return Vector2(0.5 + ndc_x * 0.5, 0.5 - ndc_y * 0.5)


# Highest vertex (by skeleton-space y) on the mesh within z range,
# skinned with the LIVE bone poses. Returns WORLD position.
func _skin_top_vertex(mi: MeshInstance3D, skel: Skeleton3D, z_min: float, z_max: float) -> Vector3:
	var skel_xf: Transform3D = skel.global_transform
	var best_y := -1.0e9
	var best: Vector3 = Vector3.ZERO
	for s in mi.mesh.get_surface_count():
		var arr: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for i in arr.size():
			var p: Vector3 = skel_xf.affine_inverse() * mi.global_transform * arr[i]
			if p.z >= z_min and p.z < z_max and absf(p.x) < 0.15 and p.y > best_y:
				best_y = p.y
				best = _skin_vertex(mi, skel, s, i)
	return best


# Max-z vertex of the named mesh, skinned with the LIVE bone poses.
# Returns WORLD position.
func _skin_max_z_vertex(rig: Node, skel: Skeleton3D, mesh_name: String) -> Vector3:
	var mi := _find_named(rig, mesh_name) as MeshInstance3D
	var skel_xf: Transform3D = skel.global_transform
	var best_z := -1.0e9
	var best: Vector3 = Vector3.ZERO
	for s in mi.mesh.get_surface_count():
		var arr: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for i in arr.size():
			var v: Vector3 = arr[i]
			if v.z > best_z:
				best_z = v.z
				best = _skin_vertex(mi, skel, s, i)
	return best


# Skin one vertex (mesh-local) with the live bone poses -> WORLD pos.
func _skin_vertex(mi: MeshInstance3D, skel: Skeleton3D, surf: int, idx: int) -> Vector3:
	var mesh: Mesh = mi.mesh
	var arr_v: PackedVector3Array = mesh.surface_get_arrays(surf)[Mesh.ARRAY_VERTEX]
	var arr_b: PackedInt32Array = mesh.surface_get_arrays(surf)[Mesh.ARRAY_BONES]
	var arr_w: PackedFloat32Array = mesh.surface_get_arrays(surf)[Mesh.ARRAY_WEIGHTS]
	var v: Vector3 = arr_v[idx]
	var skin: Skin = mi.skin
	var acc := Vector3.ZERO
	var wsum := 0.0
	if skin != null and arr_b.size() > idx * 4:
		for k in 4:
			var w: float = arr_w[idx * 4 + k]
			if w <= 0.0:
				continue
			var bind: int = arr_b[idx * 4 + k]
			if bind < 0 or bind >= skin.get_bind_count():
				continue
			var bone: int = skin.get_bind_bone(bind)
			if bone < 0:
				continue
			var ibm: Transform3D = skin.get_bind_pose(bind)
			acc += w * (skel.get_bone_global_pose(bone) * ibm * v)
			wsum += w
	if wsum <= 0.0:
		# Unskinned: mesh-local -> world via the mesh node.
		return mi.global_transform * v
	return skel.global_transform * (acc / wsum)


func _bone_world(skel: Skeleton3D, bone_name: String) -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(skel.find_bone(bone_name)).origin


func _find_named(n: Node, node_name: String) -> Node:
	if n.name == node_name:
		return n
	for c in n.get_children():
		var found: Node = _find_named(c, node_name)
		if found != null:
			return found
	return null

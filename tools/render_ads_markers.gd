# Render the ADS view with coloured marker spheres on the computed
# anchor points, so the numbers can be checked against the visible gun:
# red = rear sight top, green = front sight top, blue = muzzle NODE
# (skinned), magenta = rigid muzzle (PBody-delta on SMG_MUZZLE_REST),
# yellow = right hand bone. The viewmodel is frozen after ADS settles
# and the camera FOV is forced to 77 so the spheres share the rig's
# VM-shader projection (otherwise spheres render at the camera FOV
# and do not overlay the gun).
# Run: xvfb-run -a godot --path . -s res://tools/render_ads_markers.gd --rendering-driver opengl3
extends SceneTree

const SIGHT_SKEL := Vector3(-0.067369, 0.140009, 0.179157)
const FRONT_SKEL := Vector3(-0.067369, 0.140009, 0.429377)
const MUZZLE_REST := Vector3(-0.073556, 0.09811, 0.619737)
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
	print("MARKERS ads_blend=%.3f cam_fov=%.1f" % [float(vm.get("_ads_blend")), cam.fov])
	var pb: Transform3D = skel.get_bone_global_pose(pbody_idx)
	var t_pb: Transform3D = pb * pbody_rest.affine_inverse()
	var rear_w: Vector3 = skel.global_transform * (t_pb * SIGHT_SKEL)
	var front_w: Vector3 = skel.global_transform * (t_pb * FRONT_SKEL)
	var muzzle_w: Vector3 = (vm.get("muzzle") as Node3D).global_position
	var rigid_w: Vector3 = skel.global_transform * (t_pb * MUZZLE_REST)
	var hand_w: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hand_R_00")).origin
	# SKINNED sights (2026-12-11): the red/green dots above are the
	# PBody-delta bone math, which does NOT match the rendered gun on
	# this rig (broken IBMs). The cyan/orange dots are the sights as
	# the renderer skins them — these are the ones that must sit on
	# the visible sight.
	var mi93: MeshInstance3D = _find_named(vm.get("_smg_rig"), "Object_93") as MeshInstance3D
	var skin_rear_w: Vector3 = _skin_top(mi93, skel, -0.02, 0.30)
	var skin_front_w: Vector3 = _skin_top(mi93, skel, 0.30, 0.62)
	# Freeze the viewmodel so the pose cannot move under the markers.
	vm.set_process(false)
	_add_marker(root, rear_w, Color(1, 0, 0))
	_add_marker(root, front_w, Color(0, 1, 0))
	_add_marker(root, muzzle_w, Color(0, 0, 1))
	_add_marker(root, rigid_w, Color(1, 0, 1))
	_add_marker(root, hand_w, Color(1, 1, 0))
	_add_marker(root, skin_rear_w, Color(0, 1, 1))
	_add_marker(root, skin_front_w, Color(1, 0.5, 0))
	print("MARKERS rear=%s front=%s muzzle=%s rigid=%s hand=%s" % [
		str(rear_w), str(front_w), str(muzzle_w), str(rigid_w), str(hand_w)])
	print("MARKERS screen rear=%s front=%s muzzle=%s rigid=%s hand=%s" % [
		str(vm.vm_screen_frac(cam, rear_w)), str(vm.vm_screen_frac(cam, front_w)),
		str(vm.vm_screen_frac(cam, muzzle_w)), str(vm.vm_screen_frac(cam, rigid_w)),
		str(vm.vm_screen_frac(cam, hand_w))])
	print("MARKERS skinned rear=%s front=%s" % [str(skin_rear_w), str(skin_front_w)])
	print("MARKERS skinned screen rear=%s front=%s" % [
		str(vm.vm_screen_frac(cam, skin_rear_w)), str(vm.vm_screen_frac(cam, skin_front_w))])
	cam.fov = 77.0
	for i in 3:
		await process_frame
	var img: Image = root.get_texture().get_image()
	var err: Error = img.save_png("/home/hatch/workspace/try-hards-godot/out/smg-direct/ads_markers.png")
	print("MARKERS saved ads_markers.png err=%d" % err)
	print("MARKERS DONE")
	quit(0)


func _add_marker(root: Window, pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.015
	sm.height = 0.03
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mi.material_override = mat
	mi.position = pos
	root.add_child(mi)


func _find_named(n: Node, target: String) -> Node:
	if n == null:
		return null
	if str(n.name) == target:
		return n
	for c in n.get_children():
		var r: Node = _find_named(c, target)
		if r != null:
			return r
	return null


## Highest (max y, rest skeleton space) vertex of mi in z range
## [z0, z1), skinned with the LIVE bone poses, in world space.
## (Same skinning as tools/probe_ads_skin.gd.)
func _skin_top(mi: MeshInstance3D, skel: Skeleton3D, z0: float, z1: float) -> Vector3:
	if mi == null:
		return Vector3.ZERO
	var arr: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var skel_xf: Transform3D = skel.global_transform
	var skel_inv: Transform3D = skel_xf.affine_inverse()
	var best_idx: int = -1
	var best_y: float = -1e9
	for i in verts.size():
		var p: Vector3 = skel_inv * mi.global_transform * verts[i]
		if p.z >= z0 and p.z < z1 and p.y > best_y:
			best_y = p.y
			best_idx = i
	if best_idx < 0:
		return Vector3.ZERO
	var v: Vector3 = verts[best_idx]
	var skin: Skin = mi.skin
	var acc: Vector3 = Vector3.ZERO
	var wsum: float = 0.0
	if skin != null:
		for k in 4:
			var w: float = weights[best_idx * 4 + k]
			if w <= 0.0:
				continue
			var bind: int = bones[best_idx * 4 + k]
			if bind < 0 or bind >= skin.get_bind_count():
				continue
			var b: int = skin.get_bind_bone(bind)
			if b < 0:
				continue
			var ibm: Transform3D = skin.get_bind_pose(bind)
			acc += (skel.get_bone_global_pose(b) * ibm * v) * w
			wsum += w
	if wsum <= 0.0:
		return mi.global_transform * v
	return skel_xf * (acc / wsum)


func _bone_world(skel: Skeleton3D, bone_name: String) -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(skel.find_bone(bone_name)).origin

# Sweep the SMG hip pose for GUN WIDTH (Blood Strike gap #1) while
# keeping the muzzle in band. Varies SMG_POSE_EULER yaw/pitch and
# depth on top of the shipped rig transform, and measures with the
# viewmodel's own FOV (vm_screen_frac, 77) — NOT the camera FOV.
# Gun width = screen x-extent of the gun meshes (Object_93 + 94)
# projected via the PBody skinning formula (both are PBody-driven).
# Target: gun >= 0.30W wide, muzzle in (0.45-0.50W, 0.40-0.45H),
# hands near (0.50, 0.72), barrel closer to 90deg to camera forward
# (side profile) than the shipped ~132deg (end-on).
extends SceneTree

const SMG_RIG_BASIS := Basis(Vector3(0.334758, 0.054706, -0.374156), Vector3(-0.303872, 0.336326, -0.2227), Vector3(0.22505, 0.372747, 0.255852))
const SMG_RIG_POS := Vector3(-0.311696, -0.17637, 0.133)
const PIVOT := Vector3(-0.350371, -0.053766, 0.252743)
const SIGHT_SKEL := Vector3(-0.067369, 0.140009, 0.179157) # rear sight top, skeleton space (probe_smg_meshes)


func _init() -> void:
	var root: Window = get_root()
	root.size = Vector2i(1280, 720)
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
	for i in 10:
		await process_frame
	vm.setup(null, null, feel_script.new(), cam)
	for i in 10:
		await process_frame
	var skel: Skeleton3D = vm.get("_smg_skel")
	var pbody_idx: int = vm.get("_smg_pbody_idx")
	# Rest PBody pose BEFORE any clip plays (for the sight carry).
	var pbody_rest: Transform3D = skel.get_bone_global_pose(pbody_idx)
	vm.set("_smg_clip", "")
	vm.get("_smg_player").play("Rig|KDW_DPose_Idle")
	vm.get("_smg_player").seek(0.82)
	vm.get("_smg_player").speed_scale = 0.0
	for i in 40:
		await process_frame
		vm._process(1.0 / 60.0)
	var rig: Node3D = vm.get("_smg_rig")
	var base_xf: Transform3D = rig.transform
	# Shipped constants (for the record): euler (0.30, -0.60, 0), depth -0.20.
	print("SWEEPPROFILE shipped euler=(0.30, -0.60, 0.0) depth=-0.20")
	_measure(cam, vm, skel, pbody_idx, pbody_rest, "SHIPPED")
	# MUZZLE PIVOT (round 4): rotate about the muzzle's own gun-root
	# position (under the shipped pose), so the muzzle stays in band
	# while the gun swings around it and widens. Candidates are DELTAS
	# from the shipped euler. The muzzle's gun-root position is the
	# muzzle node's local position (child of _gun_root).
	var pivot_m: Vector3 = (vm.get("muzzle") as Node3D).position
	print("SWEEPPROFILE muzzle_pivot_gunroot=%s" % str(pivot_m))
	var combos: Array = [
		# [dyaw, dpitch, droll, dz] — round 5: closer rig (dz +0.05 /
		# +0.10 moves the rig TOWARD the camera, growing the gun
		# without more roll) around the best muzzle-pivot roll.
		[0.00, 0.00, 0.30, 0.05],
		[0.00, 0.00, 0.30, 0.10],
		[0.00, 0.00, 0.50, 0.05],
		[0.00, 0.00, 0.40, 0.05],
		[0.00, 0.00, 0.40, 0.00],
	]
	for c in combos:
		var dyaw: float = c[0]
		var dpitch: float = c[1]
		var droll: float = c[2]
		var dz: float = c[3]
		var extra := Basis.from_euler(Vector3(dpitch, dyaw, droll))
		var t := Transform3D(Basis.IDENTITY, Vector3(0, 0, dz)) * Transform3D(Basis.IDENTITY, pivot_m) * Transform3D(extra, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot_m) * base_xf
		rig.transform = t
		for i in 25:
			await process_frame
			vm._process(1.0 / 60.0)
		_measure(cam, vm, skel, pbody_idx, pbody_rest, "dyaw=%.2f dpitch=%.2f droll=%.2f dz=%.2f" % [dyaw, dpitch, droll, dz])
	rig.transform = base_xf
	print("SWEEPPROFILE DONE")
	quit(0)


func _measure(cam: Camera3D, vm: Node, skel: Skeleton3D, pbody_idx: int, pbody_rest: Transform3D, label: String) -> void:
	var muzzle: Node3D = vm.get("muzzle")
	var ms: Vector2 = vm.vm_screen_frac(cam, muzzle.global_position)
	var hc := _hand_centre(cam, vm, skel)
	var gw := _gun_width(cam, vm, skel, pbody_idx)
	var pb: Transform3D = skel.get_bone_global_pose(pbody_idx)
	var pb_w: Vector3 = skel.global_transform * pb.origin
	var barrel: Vector3 = (muzzle.global_position - pb_w).normalized()
	var cam_fwd: Vector3 = -cam.global_transform.basis.z
	var att := rad_to_deg(acos(clampf(barrel.dot(cam_fwd), -1.0, 1.0)))
	# Sight top carried by PBody.
	var t_pb: Transform3D = pb * pbody_rest.affine_inverse()
	var sight_w: Vector3 = skel.global_transform * (t_pb * SIGHT_SKEL)
	var sight: Vector2 = vm.vm_screen_frac(cam, sight_w)
	# Barrel line vs crosshair: project the muzzle and a second point
	# 0.3 m along the barrel; the perpendicular distance from screen
	# centre (0.5, 0.5) to that screen line, in px at 720p.
	var b2_w: Vector3 = muzzle.global_position + barrel * 0.3
	var p1: Vector2 = vm.vm_screen_frac(cam, muzzle.global_position)
	var p2: Vector2 = vm.vm_screen_frac(cam, b2_w)
	var px := -1.0
	if (p2 - p1).length() > 0.001:
		var d: Vector2 = p2 - p1
		var cc := Vector2(0.5, 0.5) - p1
		var tpar: float = clampf(cc.dot(d) / d.dot(d), 0.0, 1.0)
		var closest: Vector2 = p1 + d * tpar
		var diff: Vector2 = Vector2(0.5, 0.5) - closest
		px = Vector2(diff.x * 1280.0, diff.y * 720.0).length()
	print("SWEEPPROFILE %s: muzzle=(%.3f, %.3f) hands=(%.3f, %.3f) gun_w=%.3f barrel_to_cam=%.1fdeg sight=(%.3f, %.3f) barrel_off_cross=%.1fpx" % [
		label, ms.x, ms.y, hc.x, hc.y, gw, att, sight.x, sight.y, px])


func _hand_centre(cam: Camera3D, vm: Node, skel: Skeleton3D) -> Vector2:
	var hr: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hand_R_00")).origin
	var hl: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hand_L_016")).origin
	var a: Vector2 = vm.vm_screen_frac(cam, hr)
	var b: Vector2 = vm.vm_screen_frac(cam, hl)
	return Vector2((a.x + b.x) * 0.5, (a.y + b.y) * 0.5)


func _gun_width(cam: Camera3D, vm: Node, skel: Skeleton3D, pbody_idx: int) -> float:
	var rig: Node3D = vm.get("_smg_rig")
	var ibm: Transform3D = vm.get("_smg_muzzle_ibm")
	var pb: Transform3D = skel.get_bone_global_pose(pbody_idx)
	var min_x := 999.0
	var max_x := -999.0
	var meshes: Array = []
	_collect(rig, "MeshInstance3D", meshes)
	for m in meshes:
		var mi: MeshInstance3D = m
		if mi.name != "Object_93" and mi.name != "Object_94":
			continue
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var n := 0
			for v in verts:
				n += 1
				if n % 4 != 0:
					continue
				var w: Vector3 = skel.global_transform * (pb * ibm * v)
				var f: Vector2 = vm.vm_screen_frac(cam, w)
				if f.x < -0.5 or f.x > 1.5:
					continue
				min_x = minf(min_x, f.x)
				max_x = maxf(max_x, f.x)
	if max_x < min_x:
		return -1.0
	return max_x - min_x


func _collect(n: Node, cls: String, out_arr: Array) -> void:
	if n.get_class() == cls:
		out_arr.append(n)
	for c in n.get_children():
		_collect(c, cls, out_arr)

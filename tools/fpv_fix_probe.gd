extends SceneTree
## Diagnostic / tuning probe for the rejected FPV hold.
## Env:
##   POSE="x,y,z,pitch,yaw,roll" CLIP=walk T=0.25 OUT=name
##   ARMS="x,y,z,yaw,scale" POLE_L="x,y,z" POLE_R="x,y,z"
##   WRIST_L="pitch,yaw,roll" WRIST_R="pitch,yaw,roll"
##   OFFSET_L="x,y,z" OFFSET_R="x,y,z" REACH=0.42
## Renders 1280x720 and prints joint geometry + screen measurements.

const OUT_DIR := "/home/hatch/workspace/try-hards-godot/out/fpv-fix-diagnosis/renders"

func _init() -> void:
	var root: Window = get_root()
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.36, 0.42, 0.48)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.25
	sun.shadow_enabled = false
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	root.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 0.12, -0.45)
	fill.omni_range = 1.6
	fill.light_energy = 0.55
	root.add_child(fill)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.25, 0.28, 0.24)
	ground.material_override = gm
	ground.position = Vector3(0, -1.7, -8)
	root.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 77
	cam.near = 0.01
	cam.far = 80
	cam.current = true
	root.add_child(cam)
	var cam_env := OS.get_environment("CAM")
	if cam_env != "":
		var cp := cam_env.split(",")
		cam.look_at_from_position(Vector3(float(cp[0]), float(cp[1]), float(cp[2])),
			Vector3(float(cp[3]), float(cp[4]), float(cp[5])), Vector3.UP)
		if cp.size() > 6:
			cam.fov = float(cp[6])

	var gun_root := Node3D.new()
	root.add_child(gun_root)
	var pose := _vec_env("POSE", [0.0805, -0.1819, -0.4703, 0.39, 0.28, 0.24], 6)
	gun_root.position = Vector3(pose[0], pose[1], pose[2])
	gun_root.rotation = Vector3(pose[3], pose[4], pose[5])

	var rig := TryHardsFpvBsRig.new()
	var arms := _vec_env("ARMS", [rig.arms_pos.x, rig.arms_pos.y, rig.arms_pos.z, rig.arms_yaw, rig.arms_scale], 5)
	rig.arms_pos = Vector3(arms[0], arms[1], arms[2])
	rig.arms_yaw = arms[3]
	rig.arms_scale = arms[4]
	rig.pole_anchor_l = _vec3_env("POLE_L", rig.pole_anchor_l)
	rig.pole_anchor_r = _vec3_env("POLE_R", rig.pole_anchor_r)
	rig.left_wrist_euler = _vec3_env("WRIST_L", rig.left_wrist_euler)
	rig.right_wrist_euler = _vec3_env("WRIST_R", rig.right_wrist_euler)
	rig.left_wrist_offset = _vec3_env("OFFSET_L", rig.left_wrist_offset)
	rig.right_wrist_offset = _vec3_env("OFFSET_R", rig.right_wrist_offset)
	if OS.get_environment("REACH") != "":
		rig.shoulder_reach = float(OS.get_environment("REACH"))
		rig.shoulder_reach_l = rig.shoulder_reach
		rig.shoulder_reach_r = rig.shoulder_reach
	if OS.get_environment("REACH_L") != "":
		rig.shoulder_reach_l = float(OS.get_environment("REACH_L"))
	if OS.get_environment("REACH_R") != "":
		rig.shoulder_reach_r = float(OS.get_environment("REACH_R"))
	if OS.get_environment("CURL") != "":
		rig.finger_curl_scale = float(OS.get_environment("CURL"))
	if OS.get_environment("THUMB") != "":
		rig.thumb_curl_scale = float(OS.get_environment("THUMB"))
	if OS.get_environment("MAXSHIFT") != "":
		rig.shoulder_max_shift = float(OS.get_environment("MAXSHIFT"))
	gun_root.add_child(rig)
	await process_frame
	await process_frame
	var clip := OS.get_environment("CLIP")
	if clip == "":
		clip = "walk"
	rig.force_clip(clip)
	var t := 0.25
	if OS.get_environment("T") != "":
		t = float(OS.get_environment("T"))
	if rig.clip_length(clip) > 0.0:
		rig.player.seek(rig.clip_length(clip) * t, true)
	rig.player.pause()
	for i in 12:
		rig.advance(1.0 / 60.0)
		await process_frame

	print("active=", rig.active, " clip=", clip, " pose=", gun_root.position, gun_root.rotation)
	print("arms_pos=", rig.arms_pos, " yaw=", rig.arms_yaw, " scale=", rig.arms_scale,
		" poleL=", rig.pole_anchor_l, " poleR=", rig.pole_anchor_r)
	for side in ["L", "R"]:
		var names := ["L_arm_02", "L_elbow_03", "L_wrist_04"] if side == "L" else ["R_arm_025", "R_elbow_026", "R_wrist_027"]
		var pts: Array[Vector3] = []
		for bn in names:
			var bi := rig.skeleton.find_bone(bn)
			var xf: Transform3D = rig._bone_rig_xf(bi)
			pts.append(xf.origin)
			print(side, " ", bn, " rig=", xf.origin,
				" axes x=", xf.basis.x.normalized(), " y=", xf.basis.y.normalized(), " z=", xf.basis.z.normalized())
		var upper := pts[1] - pts[0]
		var fore := pts[2] - pts[1]
		print(side, " lengths upper=", upper.length(), " fore=", fore.length(),
			" shoulder_target=", pts[0].distance_to(pts[2]),
			" elbow_angle_deg=", rad_to_deg(upper.angle_to(fore)),
			" upper_dir=", upper.normalized(), " fore_dir=", fore.normalized())
	print("hand_dist=", rig.hand_distances(), " blend=", rig.left_blend())
	for hp in ["HP_tip", "HP_gun", "HP_Hand_Left_IK", "HP_sight", "HP_sight_front", "HP_mag", "HP_barrel_base"]:
		var wp: Vector3 = rig.hardpoints[hp].global_position
		print(hp, " world=", wp, " vm_frac=", _vm_frac(wp))
	var a := _vm_frac(rig.hardpoints["HP_barrel_base"].global_position) * Vector2(1280, 720)
	var b := _vm_frac(rig.hardpoints["HP_tip"].global_position) * Vector2(1280, 720)
	var c := Vector2(640, 360)
	print("barrel_line_px=", absf((b - a).cross(c - a)) / (b - a).length(),
		" base_px=", a, " tip_px=", b)
	# Visible gun silhouette from mesh vertices in front of camera. This is
	# deliberately vertex-based: AABB corners behind/near camera gave bogus
	# widths in the old probe.
	var minx := 9.0
	var maxx := -9.0
	var miny := 9.0
	var maxy := -9.0
	var meshes: Array = []
	_collect(rig.gun_parts, meshes)
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				var wp: Vector3 = mi.global_transform * v
				if wp.z > -0.08:
					continue
				var f := _vm_frac(wp)
				minx = minf(minx, f.x); maxx = maxf(maxx, f.x)
				miny = minf(miny, f.y); maxy = maxf(maxy, f.y)
	print("gun_vertex_frac x=", minx, "..", maxx, " width=", maxx - minx,
		" y=", miny, "..", maxy, " height=", maxy - miny)
	var out := OS.get_environment("OUT")
	if out == "":
		out = "probe"
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT_DIR, out])
	print("PROBE DONE ", out)
	quit(0)

func _vec_env(name: String, fallback: Array, count: int) -> Array:
	var s := OS.get_environment(name)
	if s == "":
		return fallback
	var parts := s.split(",")
	var out: Array = []
	for i in count:
		out.append(float(parts[i]) if i < parts.size() else float(fallback[i]))
	return out

func _vec3_env(name: String, fallback: Vector3) -> Vector3:
	var v := _vec_env(name, [fallback.x, fallback.y, fallback.z], 3)
	return Vector3(v[0], v[1], v[2])

func _vm_frac(wp: Vector3) -> Vector2:
	var th := tan(deg_to_rad(77.0 * 0.5))
	var asp := 1280.0 / 720.0
	return Vector2(0.5 + (wp.x / -wp.z) / (th * asp) * 0.5,
		0.5 - (wp.y / -wp.z) / th * 0.5)

func _collect(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for ch in n.get_children():
		_collect(ch, out)

extends SceneTree
## FPV Phase 4 capture: stills + gate preview video at the shipped
## hip/ADS pose and VM FOV, with gun screen-size measurements.
## Env: OUTDIR=path POSE="x,y,z,pitch,yaw,roll" VMFOV=deg VIDEO=1
##      ONLY=hip (single hip still, for pose candidates)
## Run: xvfb-run godot --path . --script tools/fpv_phase4_capture.gd

const FPS := 30.0
var _root: Window
var _cam: Camera3D
var _gun_root: Node3D
var _rig: TryHardsFpvBsRig
var _ground: MeshInstance3D
var _outdir := "/home/hatch/workspace/try-hards-godot/out/fpv-phase4/after"
var _vm_fov := TryHardsViewmodel.VM_FOV


func _init() -> void:
	_root = get_root()
	_root.size = Vector2i(1280, 720)
	if OS.get_environment("OUTDIR") != "":
		_outdir = OS.get_environment("OUTDIR")
	if OS.get_environment("VMFOV") != "":
		_vm_fov = float(OS.get_environment("VMFOV"))
	DirAccess.make_dir_recursive_absolute(_outdir)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.38, 0.45)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.85
	var we := WorldEnvironment.new()
	we.environment = env
	_root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.25
	sun.shadow_enabled = false
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	_root.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 0.12, -0.45)
	fill.omni_range = 1.6
	fill.light_energy = 0.55
	_root.add_child(fill)
	_ground = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	_ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.25, 0.28, 0.24)
	_ground.material_override = gm
	_ground.position = Vector3(0, -1.7, -8)
	_root.add_child(_ground)
	_cam = Camera3D.new()
	_cam.fov = _vm_fov
	_cam.near = 0.01
	_cam.far = 80
	_cam.current = true
	_root.add_child(_cam)
	_gun_root = Node3D.new()
	_root.add_child(_gun_root)
	_apply_pose("hip")
	_rig = TryHardsFpvBsRig.new()
	if OS.get_environment("POLEL") != "":
		var pp := OS.get_environment("POLEL").split(",")
		_rig.pole_anchor_l = Vector3(float(pp[0]), float(pp[1]), float(pp[2]))
	if OS.get_environment("POLER") != "":
		var pp2 := OS.get_environment("POLER").split(",")
		_rig.pole_anchor_r = Vector3(float(pp2[0]), float(pp2[1]), float(pp2[2]))
	if OS.get_environment("ARMSPOS") != "":
		var ap := OS.get_environment("ARMSPOS").split(",")
		_rig.arms_pos = Vector3(float(ap[0]), float(ap[1]), float(ap[2]))
		if ap.size() > 3:
			_rig.arms_scale = float(ap[3])
	_gun_root.add_child(_rig)
	if OS.get_environment("CUFF") == "1":
		for side in ["L", "R"]:
			var cap: MeshInstance3D = _rig._cuff_caps.get(side)
			if cap != null:
				cap.visible = true
		print("cuff_local=", _rig._cuff_local)
	await process_frame
	await process_frame
	print("rig active=", _rig.active, " vm_fov=", _vm_fov)
	if OS.get_environment("CUFF") == "1":
		for side in ["L", "R"]:
			var cap: MeshInstance3D = _rig._cuff_caps.get(side)
			if cap != null:
				cap.visible = true
		print("cuff_local=", _rig._cuff_local, " caps=", _rig._cuff_caps.keys())
		for side in ["L", "R"]:
			var cap2: MeshInstance3D = _rig._cuff_caps.get(side)
			print("cap ", side, " pos=", cap2.position if cap2 else null,
				" elbow=", _rig.elbow_rig_pos(side), " wrist=", _rig.wrist_rig_pos(side))
	if OS.get_environment("VIDEO") == "1":
		await _capture_video()
	elif OS.get_environment("ONLY") == "hip":
		_apply_pose("hip")
		await _settle("idle", 0.3)
		await _shot("hip-candidate")
	elif OS.get_environment("ONLY") == "ads":
		_apply_pose("ads")
		await _settle("idle", 0.3)
		await _shot("ads-candidate")
	else:
		await _capture_stills()
	print("CAPTURE DONE")
	quit(0)


func _pose_values() -> Array:
	var hip_pos: Vector3 = TryHardsViewmodel.HIP_POS
	var hip_rot: Vector3 = TryHardsViewmodel.HIP_ROT_EULER
	var s := OS.get_environment("POSE")
	if s != "":
		var p := s.split(",")
		hip_pos = Vector3(float(p[0]), float(p[1]), float(p[2]))
		hip_rot = Vector3(float(p[3]), float(p[4]), float(p[5]))
	return [hip_pos, hip_rot]


func _apply_pose(pose: String) -> void:
	var v := _pose_values()
	match pose:
		"ads":
			_gun_root.position = TryHardsViewmodel.ADS_POS
			_gun_root.rotation = TryHardsViewmodel.ADS_ROT_EULER
		"sprint":
			_gun_root.position = v[0] + Vector3(0, -0.9, 0)
			_gun_root.rotation = v[1] + Vector3(0.3, 0, 0)
		_:
			_gun_root.position = v[0]
			_gun_root.rotation = v[1]


func _settle(clip: String, frac: float, speed: float = 1.0) -> void:
	_rig.force_clip(clip, speed)
	_rig.player.pause()
	var len := _rig.clip_length(clip)
	if len > 0.0:
		_rig.player.seek(len * frac, true)
	for i in 20:
		_rig._solve(1.0 / 60.0)
		await process_frame


func _shot(name: String) -> void:
	await process_frame
	_root.get_texture().get_image().save_png("%s/%s.png" % [_outdir, name])
	_measure(name)


func _capture_stills() -> void:
	_apply_pose("hip")
	await _settle("idle", 0.3)
	await _shot("01-hip-idle")
	_cam.look_at_from_position(Vector3(0.55, -0.02, -0.10),
		Vector3(0.02, -0.20, -0.58), Vector3.UP)
	await _shot("02-hip-closeup-hands")
	_cam.position = Vector3.ZERO
	_cam.rotation = Vector3.ZERO
	_apply_pose("ads")
	await _settle("idle", 0.3)
	await _shot("03-ads")
	_apply_pose("hip")
	await _settle("walk", 0.25)
	await _shot("04-walking")
	_apply_pose("sprint")
	await _settle("run", 0.25)
	await _shot("05-sprinting")
	_apply_pose("hip")
	await _settle("shot", 0.15)
	await _shot("06-firing")
	await _settle("reload", 0.5)
	await _shot("07-tactical-reload")
	await _settle("reload_full", 0.92)
	await _shot("08-empty-reload")


func _capture_video() -> void:
	var dir := "/tmp/fpvframes4"
	DirAccess.make_dir_recursive_absolute(dir)
	var timeline := [
		[1.0, "idle", 1.0, "hip"],
		[6.0, "walk", 1.0, "hip"],
		[1.5, "run", 1.0, "hip"],
		[1.2, "idle", 1.0, "ads"],
		[1.0, "shot", 1.0, "hip"],
		[2.3, "reload", 1.0 / 2.3, "hip"],
		[2.8, "reload_full", 1.0 / 2.8, "hip"],
		[0.8, "run", 1.0, "sprint"],
	]
	var frame := 0
	var from_pos: Vector3 = _gun_root.position
	var from_rot: Vector3 = _gun_root.rotation
	for seg in timeline:
		var secs: float = seg[0]
		_rig.force_clip(seg[1], seg[2])
		_rig.player.pause()
		_apply_pose(seg[3])
		var target_pos: Vector3 = _gun_root.position
		var target_rot: Vector3 = _gun_root.rotation
		var frames := int(secs * FPS)
		for i in frames:
			var k := clampf(float(i) / (0.35 * FPS), 0.0, 1.0)
			k = k * k * (3.0 - 2.0 * k)
			_gun_root.position = from_pos.lerp(target_pos, k)
			_gun_root.rotation = from_rot.lerp(target_rot, k)
			if seg[1] == "walk":
				_ground.position.z = -8.0 + fmod(float(frame) / FPS * 2.2, 4.0)
			elif seg[1] == "run":
				_ground.position.z = -8.0 + fmod(float(frame) / FPS * 4.5, 4.0)
			var clip_t := float(i) / FPS * float(seg[2])
			var clip_len := _rig.clip_length(seg[1])
			if clip_len > 0.0:
				clip_t = fmod(clip_t, clip_len) if seg[1] in ["idle", "walk", "run"] else minf(clip_t, clip_len - 0.001)
			_rig.player.seek(clip_t, true)
			_rig.advance(1.0 / FPS)
			await process_frame
			_root.get_texture().get_image().save_jpg("%s/f%04d.jpg" % [dir, frame], 0.92)
			frame += 1
		from_pos = target_pos
		from_rot = target_rot
		_measure("video-" + String(seg[1]) + "-" + String(seg[3]))
	print("VIDEO FRAMES=", frame)


func _vm_frac(wp: Vector3) -> Vector2:
	var th := tan(deg_to_rad(_vm_fov * 0.5))
	var asp := 1280.0 / 720.0
	return Vector2(0.5 + (wp.x / -wp.z) / (th * asp) * 0.5,
		0.5 - (wp.y / -wp.z) / th * 0.5)


func _measure(label: String) -> void:
	var palm := _rig.palm_contact_errors()
	var tip_frac := _vm_frac(_rig.hardpoints["HP_tip"].global_position)
	var sight_frac := _vm_frac(_rig.hardpoints["HP_sight"].global_position)
	var a := _vm_frac(_rig.hardpoints["HP_barrel_base"].global_position) * Vector2(1280, 720)
	var b := tip_frac * Vector2(1280, 720)
	var barrel_px := 0.0
	if (b - a).length() > 0.001:
		barrel_px = absf((b - a).cross(Vector2(640, 360) - a)) / (b - a).length()
	print("MEASURE ", label,
		" palm_err R=%.4f L=%.4f" % [palm.x, palm.y],
		" muzzle_frac=", tip_frac, " sight_frac=", sight_frac,
		" barrel_px=%.1f" % barrel_px,
		" wristL_frac=", _vm_frac(_gun_root.global_transform * _rig.wrist_rig_pos("L")),
		" wristR_frac=", _vm_frac(_gun_root.global_transform * _rig.wrist_rig_pos("R")),
		" elbowL_frac=", _vm_frac(_gun_root.global_transform * _rig.elbow_rig_pos("L")),
		" elbowR_frac=", _vm_frac(_gun_root.global_transform * _rig.elbow_rig_pos("R")))
	var minx := 9.0
	var maxx := -9.0
	var miny := 9.0
	var maxy := -9.0
	var min_depth := 99.0
	var meshes: Array = []
	_collect(_rig.gun_parts, meshes)
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				var wp: Vector3 = mi.global_transform * v
				min_depth = minf(min_depth, -wp.z)
				if wp.z > -0.08:
					continue
				var f := _vm_frac(wp)
				minx = minf(minx, f.x); maxx = maxf(maxx, f.x)
				miny = minf(miny, f.y); maxy = maxf(maxy, f.y)
	print("MEASURE ", label,
		" gun_width=%.3f x=%.3f..%.3f gun_height=%.3f y=%.3f..%.3f min_depth=%.3f" % [
			maxx - minx, minx, maxx, maxy - miny, miny, maxy, min_depth])


func _collect(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for ch in n.get_children():
		_collect(ch, out)

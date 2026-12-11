# Hip + reload renders, SHIPPED POSE (audit #6, 2026-12-11).
# The old version built the rig straight from the GLB with its own
# hip-v3 framing and cam.fov=80 math, so it showed the AS-AUTHORED
# pose (muzzle ~0.55-0.59W) — NOT what the game ships. This version
# uses the INTEGRATED viewmodel (the same code path as the game:
# _build_smg_rig, SMG_POSE_* + delta stage, E19 clip shader at VM
# FOV 77, world FOV 90), so hip-direct.png / reload-direct.png show
# exactly what the game shows. All measurements go through
# vm_screen_frac (viewmodel FOV), never cam.unproject_position().
extends SceneTree

const OUT_DIR := "/home/hatch/workspace/try-hards-godot/out/smg-direct"
const STEP := 1.0 / 60.0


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
	cam.fov = 90.0 # shipped world hip FOV; the viewmodel renders at its own 77 via the E19 clip shader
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
	# Idle-mid, frozen (setup triggered the Draw clip).
	vm.set("_smg_clip", "")
	vm.get("_smg_player").play("Rig|KDW_DPose_Idle")
	vm.get("_smg_player").seek(0.82)
	vm.get("_smg_player").speed_scale = 0.0
	# Settle 40 frames: the spawn draw dip is still decaying at 10
	# frames and moves the muzzle by ~0.25 in screen y; the true hip
	# pose is the settled state.
	for i in 40:
		await process_frame
		vm._process(STEP)
	var skel: Skeleton3D = vm.get("_smg_skel")
	var muzzle: Node3D = vm.get("muzzle")
	print("HIPD smg_active=%s muzzle=%s hands=%s gun_w=%.3f barrel_off_cross=%.1fpx spare_mag_hidden=%s" % [
		str(vm.get("_smg_active")),
		str(vm.vm_screen_frac(cam, muzzle.global_position)),
		str(_hand_centre(vm, cam, skel)),
		_gun_width(vm, cam, skel),
		_barrel_off_cross(vm, cam, skel, muzzle),
		str(_is_spare_mag_hidden(vm))])
	_save(root, "hip-direct.png")
	# Reload mid-frame (t=0.5 of a 2.3 s reload): the mag staged, hand
	# on mag. No manual vm._process here — the engine already calls it
	# once per frame, and a manual call would advance _reload_t at 2x
	# while the AnimationPlayer advances 1x, desyncing the clip.
	# The hip section froze the player (speed_scale=0) — restore it
	# or the reload clip never advances and the skeleton stays at
	# rest while _reload_t runs on (same bug the verify tool had).
	vm.get("_smg_player").speed_scale = 1.0
	vm.play_reload(2.3)
	for i in 200:
		await process_frame
		if float(vm.get("_reload_t")) >= 1.15:
			break
	vm.get("_smg_player").speed_scale = 0.0
	for i in 3:
		await process_frame
	var pmag: Vector3 = _bone_world(skel, "Pmag_061")
	var hand_l: Vector3 = _bone_world(skel, "Hand_L_016")
	print("HIPD reload mag_screen=%s hand_L_to_Pmag=%.3f hands=%s" % [
		str(vm.vm_screen_frac(cam, pmag)),
		hand_l.distance_to(pmag),
		str(_hand_centre(vm, cam, skel))])
	_save(root, "reload-direct.png")
	print("HIPD DONE")
	quit(0)


func _hand_centre(vm: Node, cam: Camera3D, skel: Skeleton3D) -> Vector2:
	var hr: Vector3 = _bone_world(skel, "Hand_R_00")
	var hl: Vector3 = _bone_world(skel, "Hand_L_016")
	var a: Vector2 = vm.vm_screen_frac(cam, hr)
	var b: Vector2 = vm.vm_screen_frac(cam, hl)
	return Vector2((a.x + b.x) * 0.5, (a.y + b.y) * 0.5)


func _bone_world(skel: Skeleton3D, bone_name: String) -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(skel.find_bone(bone_name)).origin


func _is_spare_mag_hidden(vm: Node) -> bool:
	var rig: Node3D = vm.get("_smg_rig")
	var spare: Node = _find_named(rig, "Object_96")
	return spare == null or not spare.visible


func _gun_width(vm: Node, cam: Camera3D, skel: Skeleton3D) -> float:
	var rig: Node3D = vm.get("_smg_rig")
	var ibm: Transform3D = vm.get("_smg_muzzle_ibm")
	var pb: Transform3D = skel.get_bone_global_pose(vm.get("_smg_pbody_idx"))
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


func _barrel_off_cross(vm: Node, cam: Camera3D, skel: Skeleton3D, muzzle: Node3D) -> float:
	var pb: Transform3D = skel.get_bone_global_pose(vm.get("_smg_pbody_idx"))
	var pb_w: Vector3 = skel.global_transform * pb.origin
	var barrel: Vector3 = (muzzle.global_position - pb_w).normalized()
	var p1: Vector2 = vm.vm_screen_frac(cam, muzzle.global_position)
	var p2: Vector2 = vm.vm_screen_frac(cam, muzzle.global_position + barrel * 0.3)
	if (p2 - p1).length() < 0.001:
		return -1.0
	var d: Vector2 = p2 - p1
	var cc := Vector2(0.5, 0.5) - p1
	var tpar: float = clampf(cc.dot(d) / d.dot(d), 0.0, 1.0)
	var closest: Vector2 = p1 + d * tpar
	var diff: Vector2 = Vector2(0.5, 0.5) - closest
	return Vector2(diff.x * 1280.0, diff.y * 720.0).length()


func _find_named(n: Node, node_name: String) -> Node:
	if n.name == node_name:
		return n
	for c in n.get_children():
		var found: Node = _find_named(c, node_name)
		if found != null:
			return found
	return null


func _collect(n: Node, cls: String, out_arr: Array) -> void:
	if n.get_class() == cls:
		out_arr.append(n)
	for c in n.get_children():
		_collect(c, cls, out_arr)


func _save(root: Window, fname: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("HIPD ERR capture null for " + fname)
		return
	var err: Error = img.save_png(OUT_DIR + "/" + fname)
	print("HIPD saved " + fname + " err=%d" % err)

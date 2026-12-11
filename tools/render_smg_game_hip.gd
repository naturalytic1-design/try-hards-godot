# Render the INTEGRATED viewmodel in its real game context (child of
# the camera, gun-root pose, HIP_POS) at idle-mid, frozen — the proof
# that the in-game framing matches the standalone hip-direct render.
extends SceneTree

const OUT_DIR := "/home/hatch/workspace/try-hards-godot/out/smg-direct"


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
	cam.fov = 90.0 # shipped world hip FOV (raised 80 -> 90, 2026-12-11); the viewmodel renders at its own 77 via the E19 clip shader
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
	# Force idle-mid and freeze it (setup triggered the Draw clip).
	vm.set("_smg_clip", "")
	vm.get("_smg_player").play("Rig|KDW_DPose_Idle")
	vm.get("_smg_player").seek(0.82)
	vm.get("_smg_player").speed_scale = 0.0
	# Settle 40 frames: the spawn draw dip is still decaying at 10
	# frames and moves the muzzle by ~0.25 in screen y (diag_smg_
	# timeseries.gd); the true hip pose is the settled state.
	for i in 40:
		await process_frame
		vm._process(1.0 / 60.0)
	var muzzle: Node3D = vm.get("muzzle")
	var skel: Skeleton3D = vm.get("_smg_skel")
	print("GAMEHIP smg_active=%s clip=%s muzzle_gunroot=%s" % [
		str(vm.get("_smg_active")), str(vm.get("_smg_clip")), str(muzzle.position)])
	print("GAMEHIP muzzle_screen=%s hand_centre_screen=%s gun_w=%.3f barrel_off_cross=%.1fpx" % [
		str(_screen(vm, cam, muzzle.global_position)),
		str(_hand_centre_screen(vm, cam, skel)),
		_gun_width(vm, cam, skel),
		_barrel_off_cross(vm, cam, skel, muzzle)])
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("GAMEHIP ERR capture null (need xvfb opengl3)")
		quit(1)
		return
	var serr: Error = img.save_png(OUT_DIR + "/hip-game.png")
	print("GAMEHIP saved hip-game.png err=%d" % serr)
	print("GAMEHIP DONE")
	quit(0)


func _hand_centre_screen(vm: Node, cam: Camera3D, skel: Skeleton3D) -> Vector2:
	var hr: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hand_R_00")).origin
	var hl: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hand_L_016")).origin
	var a := _screen(vm, cam, hr)
	var b := _screen(vm, cam, hl)
	return Vector2((a.x + b.x) * 0.5, (a.y + b.y) * 0.5)


# Viewmodel points project with the viewmodel's own FOV (77, the E19
# clip shader) — NOT the camera FOV. cam.unproject_position() and the
# old cam.fov math read the wrong position once the shader is applied.
func _screen(vm: Node, cam: Camera3D, p: Vector3) -> Vector2:
	return vm.vm_screen_frac(cam, p)


# Gun screen width: x-extent of the gun meshes (Object_93 + 94)
# projected via the PBody skinning formula (both are PBody-driven).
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


# Barrel line vs crosshair: perpendicular distance from screen centre
# to the line through the muzzle and a second barrel point, in px.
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


func _collect(n: Node, cls: String, out_arr: Array) -> void:
	if n.get_class() == cls:
		out_arr.append(n)
	for c in n.get_children():
		_collect(c, cls, out_arr)

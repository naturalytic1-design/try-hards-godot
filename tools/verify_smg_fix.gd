# Final verification numbers: time-AVERAGED muzzle + hand centre over
# one full idle-breathing cycle (~3.7 s), after the draw dip settles.
# The muzzle sits ~0.18 m from the camera, so breathing swings its
# screen y by +/-0.02; a single-frame read is not the honest number.
# Also measures hand-to-marker distances and reload mag hand distance.
extends SceneTree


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
	cam.fov = 80.0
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
	var player: AnimationPlayer = vm.get("_smg_player")
	var skel: Skeleton3D = vm.get("_smg_skel")
	# --- Hip: idle at 0.82, settle, then average over a breathing cycle.
	vm.set("_smg_clip", "")
	player.play("Rig|KDW_DPose_Idle")
	player.seek(0.82)
	player.speed_scale = 0.0
	for i in 40:
		await process_frame
		vm._process(1.0 / 60.0)
	var n := 0
	var msum := Vector2.ZERO
	var hsum := Vector2.ZERO
	var tmin := 999.0
	var tmax := -999.0
	var mmin := Vector2(9, 9)
	var mmax := Vector2(-9, -9)
	for i in 220:
		await process_frame
		vm._process(1.0 / 60.0)
		var muzzle: Node3D = vm.get("muzzle")
		var ms := _screen(cam, muzzle.global_position)
		var hc := _hand_centre_screen(cam, skel)
		var hr := _screen(cam, skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hand_R_00")).origin)
		var tilt := rad_to_deg(atan2(ms.x - hr.x, hr.y - ms.y))
		msum += ms
		hsum += hc
		mmin = mmin.min(ms)
		mmax = mmax.max(ms)
		tmin = minf(tmin, tilt)
		tmax = maxf(tmax, tilt)
		n += 1
	var mmean := msum / n
	var hmean := hsum / n
	print("VERIFY hip idle-mean muzzle=(%.3f, %.3f) range x[%.3f, %.3f] y[%.3f, %.3f] hands=(%.3f, %.3f) tilt range [%.1f, %.1f] deg" % [
		mmean.x, mmean.y, mmin.x, mmax.x, mmin.y, mmax.y, hmean.x, hmean.y, tmin, tmax])
	# Hand-to-marker distances at idle (skeleton space, PBody frame).
	var pb: Transform3D = skel.get_bone_global_pose(skel.find_bone("PBody_058"))
	print("VERIFY Hand_R->PBody=%.3f Hand_L->PBody=%.3f (grip/foregrip anchor check)" % [
		skel.get_bone_global_pose(skel.find_bone("Hand_R_00")).origin.distance_to(pb.origin),
		skel.get_bone_global_pose(skel.find_bone("Hand_L_016")).origin.distance_to(pb.origin)])
	# Spare mag hidden?
	var spare: Node = _find_named(vm.get("_smg_rig"), "Object_96")
	print("VERIFY spare Object_96 visible=%s" % str(spare.visible if spare != null else "MISSING"))
	# --- Reload: reload_fast at max mag excursion, Hand_L->Pmag.
	vm.set("_smg_clip", "")
	player.speed_scale = 1.0
	player.play("Rig|KDW_Reload_fast")
	player.seek(1.38, true)
	for i in 10:
		await process_frame
		vm._process(1.0 / 60.0)
	player.speed_scale = 0.0
	var pm: Vector3 = skel.get_bone_global_pose(skel.find_bone("Pmag_061")).origin
	var hl: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_L_016")).origin
	var hr: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_R_00")).origin
	print("VERIFY reload_fast t=1.38 Hand_L->Pmag=%.3f Hand_R->PBody=%.3f" % [
		hl.distance_to(pm), hr.distance_to(pb.origin)])
	print("VERIFY DONE")
	quit(0)


func _hand_centre_screen(cam: Camera3D, skel: Skeleton3D) -> Vector2:
	var hr: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hand_R_00")).origin
	var hl: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hand_L_016")).origin
	var a := _screen(cam, hr)
	var b := _screen(cam, hl)
	return Vector2((a.x + b.x) * 0.5, (a.y + b.y) * 0.5)


func _screen(cam: Camera3D, p: Vector3) -> Vector2:
	var view: Vector3 = cam.global_transform.affine_inverse() * p
	if view.z >= -0.001:
		return Vector2(-1, -1)
	var tan_half: float = tan(deg_to_rad(cam.fov * 0.5))
	var aspect: float = 1280.0 / 720.0
	var ndc_x: float = (view.x / -view.z) / (tan_half * aspect)
	var ndc_y: float = (view.y / -view.z) / tan_half
	return Vector2(0.5 + ndc_x * 0.5, 0.5 - ndc_y * 0.5)


func _find_named(n: Node, node_name: String) -> Node:
	if n.name == node_name:
		return n
	for c in n.get_children():
		var found: Node = _find_named(c, node_name)
		if found != null:
			return found
	return null

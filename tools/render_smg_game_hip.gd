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
	print("GAMEHIP muzzle_screen=%s hand_centre_screen=%s" % [
		str(_screen(cam, muzzle.global_position)),
		str(_hand_centre_screen(cam, skel))])
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("GAMEHIP ERR capture null (need xvfb opengl3)")
		quit(1)
		return
	var serr: Error = img.save_png(OUT_DIR + "/hip-game.png")
	print("GAMEHIP saved hip-game.png err=%d" % serr)
	print("GAMEHIP DONE")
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

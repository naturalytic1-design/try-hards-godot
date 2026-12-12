extends SceneTree
## Per-weapon viewmodel capture (step 1): hip + ADS + mid-reload
## stills for every GunData gun's viewmodel (AK=Mega AK,
## MP5=CAR-15, Glock=Madson D9, 1911=Colt 1911) at the shipped
## hip/ADS pose and VM FOV, with palm-contact errors printed.
## Env: OUTDIR=path
## Run: xvfb-run godot --path . --script tools/fpv_weapon_capture.gd

var _root: Window
var _cam: Camera3D
var _gun_root: Node3D
var _rig: TryHardsFpvBsRig
var _outdir := "/home/hatch/workspace/try-hards-godot/out/step1-weapons"


func _init() -> void:
	_root = get_root()
	_root.size = Vector2i(1280, 720)
	if OS.get_environment("OUTDIR") != "":
		_outdir = OS.get_environment("OUTDIR")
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
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.25, 0.28, 0.24)
	ground.material_override = gm
	ground.position = Vector3(0, -1.7, -8)
	_root.add_child(ground)
	_cam = Camera3D.new()
	_cam.fov = TryHardsViewmodel.VM_FOV
	_cam.near = 0.01
	_cam.far = 80
	_cam.current = true
	_root.add_child(_cam)
	_gun_root = Node3D.new()
	_root.add_child(_gun_root)
	_rig = TryHardsFpvBsRig.new()
	_gun_root.add_child(_rig)
	await process_frame
	await process_frame
	print("rig active=", _rig.active)
	for vid in ["mega_ak", "car15", "madson_d9", "colt_1911"]:
		_rig.set_weapon_viewmodel(vid)
		_apply_pose("hip")
		await _settle("idle", 0.3)
		await _shot(vid + "-hip")
		_apply_pose("ads")
		await _settle("idle", 0.3)
		await _shot(vid + "-ads")
		_apply_pose("hip")
		await _settle("reload", 0.5)
		await _shot(vid + "-reload")
	print("CAPTURE DONE")
	quit(0)


func _apply_pose(pose: String) -> void:
	if pose == "ads":
		_gun_root.position = TryHardsViewmodel.ADS_POS
		_gun_root.rotation = TryHardsViewmodel.ADS_ROT_EULER
	else:
		_gun_root.position = TryHardsViewmodel.HIP_POS
		_gun_root.rotation = TryHardsViewmodel.HIP_ROT_EULER


func _settle(clip: String, frac: float) -> void:
	_rig.force_clip(clip, 1.0)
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
	var palm := _rig.palm_contact_errors()
	print("SHOT ", name, " palm_err R=%.4f L=%.4f" % [palm.x, palm.y],
		" tip=", _rig.hp_tip, " sight=", _rig.hp_sight)

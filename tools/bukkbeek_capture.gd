extends Node
## Bukkbeek arms preview capture (branch bukkbeek-arms).
## Drives the REAL TryHardsViewmodel (bukkbeek rig inside) through
## idle / walk-bob / ADS / fire / reload / weapon swaps at
## 1280x720, saving stills + a frame sequence for the preview
## video. Walk bob: this scene has no player controller, so the
## stride bob is applied to the viewmodel node at the same
## amplitude the in-game _update_bob uses (BOB_AMP_WALK); the
## in-game bob path itself is unchanged code.
## Env: OUTDIR=path, FRAMES=1 to also save the video frames.
## Run: xvfb-run godot --path . tools/bukkbeek_capture.tscn
## (a scene, not --script, so autoloads load and the run is
## script-error free). Deterministic: the viewmodel + rig
## animation are stepped manually at 30 fps, so stills/video
## timing does not depend on the render frame rate.

var _root: Node
var _cam: Camera3D
var _vm: TryHardsViewmodel
var _label: Label
var _outdir := "/home/hatch/workspace/try-hards-bukkbeek-arms/out/bukkbeek"
var _frames := false
var _frame_idx := 0
var _t := 0.0
var _bobbing := false


func _ready() -> void:
	_root = self
	get_window().size = Vector2i(1280, 720)
	Engine.max_fps = 30
	if OS.get_environment("OUTDIR") != "":
		_outdir = OS.get_environment("OUTDIR")
	_frames = OS.get_environment("FRAMES") == "1"
	DirAccess.make_dir_recursive_absolute(_outdir)
	if _frames:
		DirAccess.make_dir_recursive_absolute(_outdir + "/frames")
	_build_backdrop()
	_cam = Camera3D.new()
	_cam.fov = 90.0
	_cam.near = 0.05
	_cam.far = 80.0
	_cam.current = true
	_root.add_child(_cam)
	_vm = TryHardsViewmodel.new()
	_vm.name = "Viewmodel"
	_cam.add_child(_vm)
	_label = Label.new()
	_label.position = Vector2(24, 18)
	_label.add_theme_font_size_override("font_size", 34)
	_label.add_theme_color_override("font_color", Color.WHITE)
	_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	_label.add_theme_constant_override("shadow_offset_x", 2)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	_root.add_child(_label)
	await get_tree().process_frame
	await get_tree().process_frame
	_vm.setup(null, null, FeelPreset.new(), _cam)
	# Manual stepping (see header): freeze automatic processing,
	# _wait() drives vm._process + rig animation at 30 fps.
	_vm.set_process(false)
	_vm._bs_rig.player.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# CAR-15 slot first (MP5 GunData -> bukkbeek assault rifle).
	_vm.set_weapon(WeaponResource.load_for_kind(WeaponDefs.WeaponKind.MP5))
	print("rig active=", _vm._bs_active, " weapon=", _vm._bs_rig.weapon_viewmodel_id)
	await _wait(1.2, "BUKKBEK ARMS - idle (assault / CAR-15 slot)")
	await _shot("01-idle-hip")
	_bobbing = true
	await _wait(2.0, "Walk bob (procedural, no walk clip in file)")
	await _shot("02-walk-bob")
	_bobbing = false
	_vm.position = Vector3.ZERO
	_vm.set_ads(true)
	await _wait(1.2, "ADS")
	await _shot("03-ads")
	_vm.fire()
	await _wait(0.12, "Fire (ADS)")
	await _shot("04-fire-ads")
	await _wait(0.5, "Fire (ADS)")
	_vm.set_ads(false)
	await _wait(0.8, "Hip fire")
	_vm.fire()
	await _wait(0.10, "Hip fire")
	await _shot("05-fire-hip")
	await _wait(0.6, "Hip fire")
	_vm.play_reload(2.0)
	await _wait(1.0, "Reload (assualt_reload, mag in left hand)")
	await _shot("06-reload-mid")
	await _wait(1.4, "Reload")
	await _shot("07-reload-done")
	# Weapon swaps: AK (assault burst), Glock (pistol), back.
	_vm.set_weapon(WeaponResource.load_for_kind(WeaponDefs.WeaponKind.AK))
	await _wait(1.2, "AK slot - assault burst")
	await _shot("08-ak-hip")
	_vm.set_weapon(WeaponResource.load_for_kind(WeaponDefs.WeaponKind.GLOCK))
	await _wait(1.2, "Glock slot - pistol")
	await _shot("09-pistol-hip")
	_vm.set_ads(true)
	await _wait(1.0, "Pistol ADS")
	await _shot("10-pistol-ads")
	_vm.set_ads(false)
	_vm.set_weapon(WeaponResource.load_for_kind(WeaponDefs.WeaponKind.MP5))
	await _wait(1.2, "Back to assault / CAR-15 slot")
	await _shot("11-back-assault")
	print("CAPTURE DONE frames=", _frame_idx, " t=", _t)
	get_tree().quit(0)


func _wait(secs: float, caption: String) -> void:
	_label.text = caption
	var end := _t + secs
	while _t < end:
		var delta := 1.0 / 30.0
		_t += delta
		_vm._process(delta)
		_vm.advance_smg(delta)
		await get_tree().process_frame
		if _bobbing:
			var phase := _t * 9.0
			_vm.position = Vector3(cos(phase) * 0.011,
				sin(phase * 2.0) * TryHardsViewmodel.BOB_AMP_WALK, 0.0)
		if _frames:
			var img := get_viewport().get_texture().get_image()
			img.save_jpg("%s/frames/f%04d.jpg" % [_outdir, _frame_idx], 0.72)
			_frame_idx += 1


func _shot(shot_name: String) -> void:
	for i in 8:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_outdir, shot_name])
	print("SHOT ", shot_name, " clip=", _vm._bs_rig.current_clip(),
		" muzzle=", _vm.muzzle.position if _vm.muzzle else Vector3.ZERO)


func _build_backdrop() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.13, 0.20)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.82, 0.95)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	_root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.15
	sun.rotation = Vector3(deg_to_rad(-52), deg_to_rad(-28), 0)
	_root.add_child(sun)
	# Neon-arena-flavoured backdrop: dark slab + emissive blocks.
	_box(Vector3(60, 0.1, 60), Vector3(0, -1.75, -10), Color(0.13, 0.15, 0.19), 0.0)
	_box(Vector3(3, 2.2, 1), Vector3(-3.2, -0.6, -9), Color(0.16, 0.20, 0.28), 0.0)
	_box(Vector3(2.4, 3.2, 1), Vector3(3.4, -0.1, -11), Color(0.16, 0.20, 0.28), 0.0)
	_box(Vector3(6, 0.18, 0.18), Vector3(0, 1.15, -10), Color(0.1, 0.9, 1.0), 2.2)
	_box(Vector3(0.18, 2.6, 0.18), Vector3(-4.6, -0.4, -8), Color(1.0, 0.25, 0.75), 2.2)
	_box(Vector3(0.18, 2.6, 0.18), Vector3(4.8, -0.4, -8.5), Color(0.1, 0.9, 1.0), 2.2)


func _box(size: Vector3, pos: Vector3, color: Color, emission: float) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	mi.material_override = mat
	mi.position = pos
	_root.add_child(mi)

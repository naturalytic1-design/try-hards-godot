extends Node3D
## Mega shotgun FPV capture through the REAL CodVmVariant path
## (SubViewport + ViewmodelController pivot + modular rig), the
## same framing the game ships. Hip / ADS / pump-mid / shell-feed /
## mag-reload / inspect stills, palm errors + charge offset printed.
## Env: OUTDIR=path (default /tmp/mega-shotgun-capture)
## Run: xvfb-run godot --path . tools/mega_shotgun_capture.tscn

var _variant: CodVmVariant
var _pivot: ViewmodelController
var _outdir := "/tmp/mega-shotgun-capture"
const FPS := 60.0
const RENDER_EVERY := 3 # sim steps per rendered frame (IK convergence)


func _ready() -> void:
	get_window().size = Vector2i(960, 540)
	if OS.get_environment("OUTDIR") != "":
		_outdir = OS.get_environment("OUTDIR")
	DirAccess.make_dir_recursive_absolute(_outdir)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.15, 0.3, 0.55)
	mat.ground_bottom_color = Color(0.05, 0.05, 0.1)
	sky.sky_material = mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 90
	cam.near = 0.05
	add_child(cam)
	cam.current = true
	_variant = CodVmVariant.new()
	cam.add_child(_variant)
	_variant.setup(null, null, null, cam)
	_variant.set_process(false)
	_pivot = _variant._pivot
	_pivot.set_process(false)
	_variant._mod_rig.auto_advance = false
	_variant._mod_rig.set_process(false)
	for i in 8:
		await get_tree().process_frame
	print("rig active=", _variant._mod_rig.active)
	# Calibration reference: an existing shipped gun, same path.
	await _gun(WeaponDefs.WeaponKind.MP5, "ref_mp5", "")
	await _gun(WeaponDefs.WeaponKind.PUMP_SHOTGUN, "pump_shotgun", "pump")
	await _gun(WeaponDefs.WeaponKind.MAG_SHOTGUN, "mag_shotgun", "reload")
	await _gun(WeaponDefs.WeaponKind.SEMI_SHOTGUN, "semi_shotgun", "shell")
	print("CAPTURE DONE")
	get_tree().quit(0)


func _gun(kind: int, vid: String, action: String) -> void:
	_variant.set_weapon(GunData.load_for_kind(kind))
	await _run(0.8, false)
	_variant._mod_rig.force_clip("idle")
	await _shot(vid, "hip", 0.4, false)
	_variant.set_ads(true)
	await _shot(vid, "ads", 0.9, true)
	_variant.set_ads(false)
	await _run(0.5, false)
	if action == "pump":
		_variant.play_pump(0.55)
		await _shot(vid, "pump", 0.30, false)
		await _run(0.4, false)
		_variant.play_shell_reload(1.65, 0.55)
		await _shot(vid, "shell", 0.28, false)
	elif action == "shell":
		_variant.play_shell_reload(1.5, 0.5)
		await _shot(vid, "shell", 0.26, false)
	elif action == "reload":
		_variant.play_reload(2.4)
		await _shot(vid, "reload", 1.2, false)
	if action != "":
		await _run(0.6, false)
		_variant._mod_rig.force_clip("idle")
		_variant.play_inspect()
		await _shot(vid, "inspect", 1.2, false)


func _run(secs: float, ads: bool) -> void:
	for i in int(secs * FPS):
		_step(ads)
		if i % RENDER_EVERY == RENDER_EVERY - 1:
			await get_tree().process_frame


func _shot(vid: String, tag: String, secs: float, ads: bool) -> void:
	await _run(secs, ads)
	await get_tree().process_frame
	await get_tree().process_frame
	var rig := _variant._mod_rig
	print("SHOT ", vid, "-", tag, " palm_errors=",
		rig.palm_contact_errors(), " charge_offset=", rig.charge_offset,
		" weights=", rig.interaction_weights(),
		" mag_target=", rig._interaction_targets.get("left_magazine"),
		" palm_L=", rig.palm_rig_pos("L"))
	var img := get_viewport().get_texture().get_image()
	img.save_png(_outdir + "/" + vid + "-" + tag + ".png")


func _step(ads: bool) -> void:
	_pivot.update_viewmodel(1.0 / FPS, Vector2.ZERO, Vector2.ZERO,
		ads, true)
	_variant._mod_rig.advance(1.0 / FPS)
	_variant.advance_anim(1.0 / FPS)

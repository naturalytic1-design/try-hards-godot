extends Node3D
## Direct CodVmVariant capture (2026-12-22): real SubViewport
## viewmodel + modular rig, gun equipped through set_weapon with a
## code-built GunData (no .tres audio deps, so it runs in a fresh
## worktree where imported audio is absent). Hip / ADS / reload
## frames for mega_ak + car15 (optic glass), palm errors printed.
##   xvfb-run -a --server-args="-screen 0 1920x1080x24" $GODOT \
##     --path . --resolution 1920x1080 \
##     res://tools/weapon_rig_capture_dec22.tscn -- --outdir=/abs/dir
var _outdir := "res://out/weapon-visual-dec22/rig"
var _variant: CodVmVariant
var _pivot: ViewmodelController
var _aim := false

func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--outdir="):
			_outdir = arg.trim_prefix("--outdir=")
	get_window().size = Vector2i(1920, 1080)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(_outdir))
	# Backdrop: sky + ground + container-ish boxes (world cam only).
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.25, 0.42, 0.62)
	sm.sky_horizon_color = Color(0.78, 0.80, 0.82)
	sm.ground_bottom_color = Color(0.30, 0.26, 0.20)
	sm.ground_horizon_color = Color(0.62, 0.58, 0.50)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_energy = 1.2
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	ground.position = Vector3(0, -1.7, -10)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.38, 0.32)
	gm.roughness = 0.95
	ground.material_override = gm
	add_child(ground)
	for spec in [[Vector3(-4.5, -0.4, -11), Color(0.16, 0.18, 0.20)],
			[Vector3(4.5, -0.4, -12), Color(0.20, 0.22, 0.24)],
			[Vector3(0, -0.6, -16), Color(0.24, 0.25, 0.27)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(6, 2.6, 2)
		mi.mesh = bm
		mi.position = spec[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = spec[1]
		m.roughness = 0.85
		mi.material_override = m
		add_child(mi)
	var cam := Camera3D.new()
	cam.fov = 90
	cam.near = 0.05
	cam.current = true
	add_child(cam)
	_variant = CodVmVariant.new()
	cam.add_child(_variant)
	_variant.setup(null, null, null, cam)
	_variant.set_process(false)
	_pivot = _variant._pivot
	_pivot.set_process(false)
	var hud := CanvasLayer.new()
	hud.layer = 10
	add_child(hud)
	var cross := Label.new()
	cross.name = "Crosshair"
	cross.text = "+"
	cross.add_theme_font_size_override("font_size", 36)
	cross.add_theme_color_override("font_color", Color(1, 0.2, 0.2))
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.position = Vector2(-12, -24)
	hud.add_child(cross)
	_run()

func _equip(vid: String, category: int) -> void:
	var gun := GunData.new()
	gun.viewmodel_id = vid
	gun.category = category
	gun.ads_fov = 52.0
	gun.ads_time_secs = 0.28
	_variant.set_weapon(gun)
	print("[RIG_VIS] equip %s using_ak=%s hip=%s hip_rot=%s ads=%s" % [
		vid, str(_variant._using_ak), str(_pivot.hip_position),
		str(_pivot.hip_rotation_deg), str(_pivot.ads_position)])

func _drive(secs: float) -> void:
	var steps := int(secs * 15.0)
	for i in steps:
		_pivot.update_viewmodel(1.0 / 15.0, Vector2.ZERO,
			Vector2.ZERO, _aim, true)
		_variant.advance_anim(1.0 / 15.0)
		_variant.apply_swap_left_release()
		await get_tree().process_frame

func _shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _outdir.path_join(tag + ".png")
	var err := img.save_png(path)
	var rig: Variant = _variant._mod_rig
	var palm := Vector2(-1, -1)
	if rig != null and rig.has_method("palm_contact_errors"):
		palm = rig.palm_contact_errors()
	print("[RIG_VIS] shot %s err=%d pivot=%s rot=%s vm_fov=%.1f palm R=%.4f L=%.4f anim=%s" % [
		path, err, str(_pivot.position), str(_pivot.rotation_degrees),
		_pivot.current_vm_fov(), palm.x, palm.y,
		_variant.anim_state_name()])

## Deterministic reload frame: seek the normalized clip to a
## fraction and solve, instead of trusting wall-clock under xvfb.
func _seek_reload(frac: float) -> void:
	var rig: Variant = _variant._mod_rig
	rig.player.pause()
	rig.player.seek(frac, true)
	for i in 6:
		rig._solve(1.0 / 15.0)
		await get_tree().process_frame
	print("[RIG_VIS] reload seek %.2f mag_offset=%s left_mag=%.2f left_support=%.2f" % [
		frac, str(rig.mag_offset), rig.left_mag_blend_target,
		rig.left_blend_target])

func _run() -> void:
	for i in 10:
		await get_tree().process_frame
	_equip("mega_ak", 0)
	await _drive(1.0)
	await _shot("mega-ak-hip")
	_aim = true
	_variant.set_ads(true)
	await _drive(1.0)
	await _shot("mega-ak-ads")
	_aim = false
	_variant.set_ads(false)
	await _drive(0.7)
	_variant.play_reload(2.3)
	await _seek_reload(0.35)
	await _shot("mega-ak-reload-early")
	await _seek_reload(0.55)
	await _shot("mega-ak-reload-mid")
	await _seek_reload(0.72)
	await _shot("mega-ak-reload-late")
	_variant._mod_rig.player.play()
	await _drive(0.8)
	await _shot("mega-ak-hip-after")
	_equip("car15", 0)
	await _drive(1.0)
	await _shot("car15-hip")
	_aim = true
	_variant.set_ads(true)
	await _drive(1.0)
	await _shot("car15-ads")
	_aim = false
	_variant.set_ads(false)
	await _drive(0.7)
	_variant.play_reload(2.1)
	await _seek_reload(0.55)
	await _shot("car15-reload-mid")
	get_tree().quit()

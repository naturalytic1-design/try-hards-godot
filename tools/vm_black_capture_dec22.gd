extends Node3D
## Viewmodel black-silhouette proof (Patrick 2026-12-22: gun/hands
## almost completely black like a shadow baked in). Boots REAL main
## scene, deploys Container Yard, HUD ON, captures hip + ADS close,
## and dumps the SubViewport env/lights + every visible layer-2
## mesh material so the root cause is measured, not guessed.
##   xvfb-run -a --server-args="-screen 0 1280x720x24" $GODOT \
##     --path . --resolution 1280x720 \
##     res://tools/vm_black_capture_dec22.tscn -- --outdir=/abs/dir
var _main: Node = null
var _outdir := "res://out/vm-black-dec22"
var _keep_alive := false
var _gunvid := ""

func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--outdir="):
			_outdir = arg.trim_prefix("--outdir=")
		if arg.begins_with("--gunvid="):
			_gunvid = arg.trim_prefix("--gunvid=")
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(_outdir))
	_main = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(_main)
	Engine.max_fps = 0
	var settings: Variant = _main.get("_settings")
	if settings != null:
		settings.graphics = 0
		settings.adaptive_quality = false
		settings.perf_overlay = false
		_main.call("_apply_settings")
	_run()

func _process(_delta: float) -> void:
	if _keep_alive and _main != null:
		var combat: Variant = _main.get("_combat")
		if combat != null and not combat.is_dead:
			combat.health = GameConfig.MAX_HEALTH

func _wait_wall(secs: float) -> void:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame

func _shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _outdir.path_join(tag + ".png")
	print("[VM_BLACK] shot %s err=%d %dx%d" % [
		path, img.save_png(path), img.get_width(), img.get_height()])

func _dump() -> void:
	var vm: Variant = _main.get("_viewmodel")
	print("[VM_BLACK] gun=", vm.get("_weapon_id"),
		" using_ak=", vm.get("_using_ak"))
	var cont: Variant = vm.get("_container")
	var vp: Variant = cont.get_child(0)
	print("[VM_BLACK] subviewport own_world_3d=", vp.own_world_3d,
		" transparent_bg=", vp.transparent_bg, " size=", vp.size)
	var cam: Variant = vp.get_child(0)
	print("[VM_BLACK] vm_cam fov=", cam.fov, " cull_mask=", cam.cull_mask)
	var e: Environment = cam.environment
	if e != null:
		print("[VM_BLACK] env bg=", e.background_mode,
			" ambient_src=", e.ambient_light_source,
			" ambient_color=", e.ambient_light_color,
			" ambient_energy=", e.ambient_light_energy,
			" reflected_src=", e.reflected_light_source,
			" tonemap=", e.tonemap_mode,
			" adjust=", e.adjustment_enabled, "/",
			e.adjustment_brightness, "/", e.adjustment_contrast)
	for n in cam.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		print("[VM_BLACK] light ", l.name, " type=", l.get_class(),
			" energy=", l.light_energy, " color=", l.light_color,
			" cull_mask=", l.light_cull_mask,
			" shadow=", l.shadow_enabled, " pos=", l.position,
			" rot=", l.rotation)
	# Every light in the whole tree that can touch layer 2.
	for n in get_tree().root.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		if l.light_cull_mask & 2:
			print("[VM_BLACK] layer2-light ", l.get_path(),
				" energy=", l.light_energy, " shadow=", l.shadow_enabled)
	# Visible layer-2 meshes + their effective materials.
	var seen := {}
	for n in vm.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.is_visible_in_tree() or not (mi.layers & 2):
			continue
		if mi.mesh == null:
			continue
		for surf in mi.mesh.get_surface_count():
			var mat := mi.get_surface_override_material(surf)
			if mat == null:
				mat = mi.mesh.surface_get_material(surf)
			var sm := mat as StandardMaterial3D
			if sm == null:
				print("[VM_BLACK] mesh ", mi.name, " surf", surf,
					" non-std mat=", mat)
				continue
			var key := sm.resource_name + "|" + str(sm.albedo_color)
			if seen.has(key):
				continue
			seen[key] = true
			print("[VM_BLACK] mesh ", mi.name, " surf", surf,
				" mat='", sm.resource_name, "' albedo=", sm.albedo_color,
				" tex=", sm.albedo_texture != null,
				" metallic=", sm.metallic, " rough=", sm.roughness,
				" spec=", sm.metallic_specular,
				" ao_on=", sm.ao_enabled, " ao_tex=", sm.ao_texture != null,
				" ao_light_affect=", sm.ao_light_affect,
				" normal_tex=", sm.normal_texture != null,
				" rough_tex=", sm.roughness_texture != null,
				" metal_tex=", sm.metallic_texture != null,
				" vcol_albedo=", sm.vertex_color_use_as_albedo,
				" emission=", sm.emission_enabled, "/",
				sm.emission_energy_multiplier,
				" shading=", sm.shading_mode,
				" cast_shadow=", mi.cast_shadow)
	# Any baked AO/shadow mesh leaking onto layer 2 anywhere?
	for n in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if (mi.layers & 2) and ("ao" in mi.name.to_lower()
				or "shadow" in mi.name.to_lower()
				or "baked" in mi.name.to_lower()):
			print("[VM_BLACK] LAYER2 AO/SHADOW LEAK: ", mi.get_path())

func _run() -> void:
	await _wait_wall(2.0)
	_main.get("_menu").on_play_pressed()
	await _wait_wall(3.0)
	var movement: Variant = _main.get("_movement")
	var ui: Variant = _main.get("_touch_ui")
	movement.global_position = Vector3(25.5, 0.05, 0.0)
	movement.velocity = Vector3.ZERO
	if movement.view_rig != null:
		movement.view_rig.rotation = Vector3(0.0, PI / 2.0, 0.0)
		movement.snap_look()
	_keep_alive = true
	var spawner: Variant = _main.get("_spawner")
	if spawner != null:
		for b in spawner.spawned_bots:
			if b != null:
				b.set_physics_process(false)
				b.set_process(false)
	await _wait_wall(1.5)
	if _gunvid != "":
		var gd := GunData.new()
		gd.viewmodel_id = _gunvid
		_main.get("_viewmodel").set_weapon(gd)
		await _wait_wall(2.2) # draw clip settles to idle hip
	_dump()
	await _shot("hip")
	ui._set_ads(true)
	await _wait_wall(1.2)
	await _shot("ads")
	get_tree().quit()

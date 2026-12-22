extends Node3D
## Weapon visual proof (2026-12-22): boots REAL main scene, deploys
## into Container Yard, captures hip / ADS / reload early+mid+late
## at 1920x1080 with HUD hidden (crosshair kept). Prints pivot pose,
## VM FOV, SubViewport size and palm-contact errors so placement
## claims are measured, not eyeballed.
##   xvfb-run -a --server-args="-screen 0 1920x1080x24" $GODOT \
##     --path . --resolution 1920x1080 \
##     res://tools/weapon_visual_capture_dec22.tscn -- --outdir=/abs/dir
var _main: Node = null
var _outdir := "res://out/weapon-visual-dec22"
var _keep_alive := false

func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--outdir="):
			_outdir = arg.trim_prefix("--outdir=")
	get_window().size = Vector2i(1920, 1080)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(_outdir))
	var packed := load("res://main.tscn") as PackedScene
	_main = packed.instantiate()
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
	var err := img.save_png(path)
	var vm: Variant = _main.get("_viewmodel")
	var pivot: Variant = vm.get("_pivot") if vm != null else null
	var rig: Variant = vm.get("_mod_rig") if vm != null else null
	var palm := Vector2(-1, -1)
	if rig != null and rig.has_method("palm_contact_errors"):
		palm = rig.palm_contact_errors()
	print("[WEAPON_VIS] combat gun=%s ads=%s reloading=%s ammo=%d anim_state=%s" % [
		str(_main.get("_combat").current_gun().display_name) if _main.get("_combat").current_gun() != null else "NULL",
		str(_main.get("_combat").is_ads), str(_main.get("_combat").is_reloading),
		_main.get("_combat").ammo_in_mag,
		str(vm.get("_anim_state")) if vm != null else "?"])
	print("[WEAPON_VIS] shot %s err=%d %dx%d gun=%s using_ak=%s pivot_pos=%s pivot_rot=%s hip=%s hip_rot=%s ads=%s vm_fov=%.1f palm_err R=%.4f L=%.4f" % [
		path, err, img.get_width(), img.get_height(),
		String(vm.get("_weapon_id")) if vm != null else "?",
		str(vm.get("_using_ak")) if vm != null else "?",
		str(pivot.position) if pivot != null else "?",
		str(pivot.rotation_degrees) if pivot != null else "?",
		str(pivot.hip_position) if pivot != null else "?",
		str(pivot.hip_rotation_deg) if pivot != null else "?",
		str(pivot.ads_position) if pivot != null else "?",
		pivot.current_vm_fov() if pivot != null else -1.0,
		palm.x, palm.y])
	# SubViewport geometry: a square VP stretched to 16:9 is the
	# classic barrel-stretch bug; print it every shot.
	if vm != null:
		var cont: Variant = vm.get("_container")
		if cont != null and cont.get_child_count() > 0:
			var vp: Variant = cont.get_child(0)
			print("[WEAPON_VIS] subviewport size=%s container size=%s stretch=%s" % [
				str(vp.size), str(cont.size), str(cont.stretch)])

func _run() -> void:
	await _wait_wall(2.0)
	var menu: Variant = _main.get("_menu")
	menu.on_play_pressed()
	await _wait_wall(3.0)
	var movement: Variant = _main.get("_movement")
	var combat: Variant = _main.get("_combat")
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
	if ui != null:
		ui.visible = false
	await _shot("hip")
	ui._set_ads(true)
	await _wait_wall(1.2)
	await _shot("ads")
	ui._set_ads(false)
	await _wait_wall(0.8)
	combat.ammo_in_mag = 12
	combat.start_reload()
	await _wait_wall(0.45)
	await _shot("reload-early")
	await _wait_wall(0.65)
	await _shot("reload-mid")
	await _wait_wall(0.8)
	await _shot("reload-late")
	await _wait_wall(1.2)
	await _shot("hip-after-reload")
	get_tree().quit()

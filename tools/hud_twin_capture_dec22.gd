extends Node3D
## HUD twin proof (Patrick 2026-12-22): boots the REAL main scene,
## deploys into Container Yard facing west (compass 270), stages a
## live-match HUD state (kill notification + killfeed + hit star +
## vitals/ammo/counts) and captures at 2048x1152.
##   xvfb-run -a --server-args="-screen 0 2048x1152x24" $GODOT \
##     --path . --resolution 2048x1152 \
##     res://tools/hud_twin_capture_dec22.tscn -- --out=/abs/path.png
var _main: Node = null
var _out := "res://out/hud-twin/capture.png"
var _keep_alive := false

func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var res := Vector2i(2048, 1152)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		if arg.begins_with("--res="):
			var parts := arg.trim_prefix("--res=").split("x")
			res = Vector2i(int(parts[0]), int(parts[1]))
	get_window().size = res
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(_out.get_base_dir()))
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

func _run() -> void:
	await _wait_wall(2.0)
	var menu: Variant = _main.get("_menu")
	menu.on_play_pressed()
	await _wait_wall(3.0)
	var movement: Variant = _main.get("_movement")
	var combat: Variant = _main.get("_combat")
	var ui: Variant = _main.get("_touch_ui")
	var effects: Variant = _main.get("_effects")
	# Stand in the yard looking west down the lane (heading 270).
	# Centre-map staging, grounded, facing west (heading 270).
	movement.global_position = Vector3(25.5, 0.05, 0.0)
	movement.velocity = Vector3.ZERO
	if movement.view_rig != null:
		movement.view_rig.rotation = Vector3(0.0, PI / 2.0, 0.0)
		movement.snap_look()
	print("[HUD_TWIN] spawn pos=", movement.global_position,
		" yaw=", movement.view_rig.rotation.y if movement.view_rig != null else -99.0)
	_keep_alive = true
	await _wait_wall(1.0)
	ui._match_hint.visible = false
	ui.reward_clear()
	# Freeze bots for a deterministic staging shot (they still
	# populate the minimap; nobody shoots the camera).
	var spawner0: Variant = _main.get("_spawner")
	if spawner0 != null:
		for b in spawner0.spawned_bots:
			if b != null:
				b.set_physics_process(false)
				b.set_process(false)
	# Stage live-match HUD state through the real HUD APIs.
	combat.health = 100.0
	combat.armor = 68.0
	combat.plates_carried = 2
	combat.ammo_in_mag = 28
	combat.reserve_ammo = 120
	combat.kills = 12
	combat.grenades = 1
	ui._on_health_changed(100.0)
	ui._on_ammo_changed(28, 30)
	ui._update_weapon_label()
	ui._update_nades_button()
	ui.set_alive_count(2)
	ui.set_ping_ms(28)
	ui.set_compass_marker(330.0)
	ui.set_timer(247.0)
	ui.set_map_name("Container Yard")
	ui.kill_feed_add("Ghostline", "maniac_k", false, "KAR98")
	ui.kill_feed_add("NovaReeves", "K1ngFisher", false, "MP5")
	ui.kill_feed_add("VexShadow", "DrkSlayer", true, "AK")
	ui.reward_medal("double_kill", "DOUBLE KILL", "", 200, 1)
	if effects != null:
		effects.kill_confirm("DrkSlayer", false)
	ui.show_hitmarker(34.0, false, true)
	# Reveal one bot on the minimap as the orange dot.
	var spawner: Variant = _main.get("_spawner")
	if spawner != null and spawner.spawned_bots.size() > 0:
		var bot: Variant = spawner.spawned_bots[0]
		bot.global_position = Vector3(2.0, 1.2, 6.0)
		ui.minimap.reveal("bot_%d" % bot.get_instance_id(), 99.0)
	print("[HUD_TWIN] weapon_label=", ui._weapon_label.text,
		" gun=", combat.current_gun(), " state=", movement.state if "state" in movement else "?")
	await RenderingServer.frame_post_draw
	print("[HUD_TWIN] weapon_label=", ui._weapon_label.text,
		" gun=", combat.current_gun(), " state=", movement.state if "state" in movement else "?")
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(_out)
	print("[HUD_TWIN] shot %s err=%d %dx%d" % [_out, err, img.get_width(), img.get_height()])
	get_tree().quit()

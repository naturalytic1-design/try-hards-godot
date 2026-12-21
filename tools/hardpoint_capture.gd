## Hardpoint render proof (2026-12-21): boots the REAL main scene,
## selects HARDPOINT in the lobby, deploys 5v5 with bots, watches
## both teams converge on the centre hill and the score tick.
##   xvfb-run -a --server-args="-screen 0 1280x720x24" \
##     $GODOT --path . --resolution 1280x720 \
##     res://tools/hardpoint_capture.tscn
## Shots land in res://out/hardpoint/ + a state JSON beside them.
extends Node3D

var _main: Node = null
var _out := "res://out/hardpoint/"
var _keep_alive := false

func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_window().size = Vector2i(640, 360)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	var packed := load("res://main.tscn") as PackedScene
	_main = packed.instantiate()
	add_child(_main)
	Engine.max_fps = 0
	# llvmpipe is ~2 fps at MED: LOW + no perf overlay for capture.
	var settings: Variant = _main.get("_settings")
	if settings != null:
		settings.graphics = 0
		settings.adaptive_quality = false
		settings.perf_overlay = false
		_main.call("_apply_settings")
	_run()

func _process(_delta: float) -> void:
	# Capture only: keep the local player alive on the hill so the
	# scoring shot is deterministic (bots still fight each other).
	if _keep_alive and _main != null:
		var combat: Variant = _main.get("_combat")
		if combat != null and not combat.is_dead:
			combat.health = GameConfig.MAX_HEALTH

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(_out + name)
	print("[HARDPOINT_CAPTURE] shot %s err=%d %dx%d" % [name, err, img.get_width(), img.get_height()])

## Wall-clock wait (SceneTreeTimer crawls when llvmpipe frames
## take seconds; frame polling keeps the capture bounded).
func _wait_wall(secs: float) -> void:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame

func _run() -> void:
	await _wait_wall(2.0)
	var menu: Variant = _main.get("_menu")
	var mc: Variant = _main.get("_match_controller")
	menu.select_game_mode(MatchController.GameMode.HARDPOINT)
	await _wait_wall(0.5)
	await _shot("01-lobby-hardpoint.png")
	menu.on_play_pressed()
	# Bots spawn staggered (0.2 s apart); wait for the full 5v5.
	var waited := 0.0
	var spawner: Variant = _main.get("_spawner")
	while spawner.spawned_bots.size() < 9 and waited < 60.0:
		await _wait_wall(0.5)
		waited += 0.5
	print("[HARDPOINT_CAPTURE] bots=%d teams t1=%d t2=%d" % [
		spawner.spawned_bots.size(), mc.team_count(1), mc.team_count(2)])
	# Stand east of the centre hill looking west down the lane.
	var movement: Variant = _main.get("_movement")
	movement.global_position = Vector3(8.0, 1.2, 0.0)
	movement.velocity = Vector3.ZERO
	if movement.view_rig != null:
		movement.view_rig.rotation = Vector3(0.0, PI / 2.0, 0.0)
		movement.snap_look()
	_keep_alive = true
	# Stage both teams 13 m out: their objective brain drives the
	# last stretch onto the hill (full-map run is minutes at
	# llvmpipe frame rates; convergence itself is what we shoot).
	Engine.time_scale = 2.5
	var lanes := [Vector3(14, 1.2, 0), Vector3(14, 1.2, -14),
		Vector3(14, 1.2, 14), Vector3(10, 1.2, -14),
		Vector3(-14, 1.2, 0), Vector3(-14, 1.2, -14),
		Vector3(-14, 1.2, 14), Vector3(-10, 1.2, 14),
		Vector3(-10, 1.2, -14)]
	var ring_i := 0
	for b in spawner.spawned_bots:
		b.global_position = lanes[ring_i % lanes.size()]
		b.velocity = Vector3.ZERO
		ring_i += 1
	await _wait_wall(10.0)
	await _shot("02-hill-converge.png")
	# Step onto the hill edge: sole/contested scoring must tick.
	movement.global_position = Vector3(2.5, 1.2, 0.0)
	movement.velocity = Vector3.ZERO
	if movement.view_rig != null:
		movement.view_rig.rotation = Vector3(0.0, PI / 2.0, 0.0)
		movement.snap_look()
	waited = 0.0
	while mc.team_score(1) + mc.team_score(2) <= 0 and waited < 60.0:
		await _wait_wall(0.5)
		waited += 0.5
	await _wait_wall(2.0)
	await _shot("03-hill-scoring.png")
	var touch: Variant = _main.get("_touch_ui")
	var bots: Array = []
	for b in spawner.spawned_bots:
		bots.append({"id": b.roster_id, "team": b.team_id,
			"pos": [snappedf(b.global_position.x, 0.1),
				snappedf(b.global_position.y, 0.1),
				snappedf(b.global_position.z, 0.1)],
			"hp": snappedf(b.health, 1.0),
			"objective": b.objective_active})
	var state := {
		"mode": mc.game_mode, "team1_score": mc.team_score(1),
		"team2_score": mc.team_score(2), "hill_index": mc.hill_index,
		"hill_holder": mc.hill_holder, "hill_contested": mc.hill_contested,
		"hud": touch.objective_text(), "bots": bots,
		"standings": mc.get_standings(),
	}
	var f := FileAccess.open(_out + "state.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(state, "\t"))
	f.close()
	print("[HARDPOINT_CAPTURE] state ", JSON.stringify(state))
	get_tree().quit()

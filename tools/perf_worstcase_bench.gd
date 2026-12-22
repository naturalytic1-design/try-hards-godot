## Perf worst-case bench — HEADLESS xvfb/llvmpipe, NOT a device.
##
## Real main scene, actual Container Yard map, full 20-bot Training
## FFA lobby (MAX_BOTS), High graphics fixed (adaptive off), HUD +
## perf_probe overlay visible. Bots are clustered in a centre-lane
## grid facing map centre (respawns re-placed) so all 20 stay
## rendered/perceiving/firing instead of culled at far spawns;
## slide maneuvers are triggered through the bots' own maneuver
## pipeline on a stagger. The local player is driven through the
## InputFrame seam (TouchUI physics producer off, HUD _process
## still draws): sprint-strafe + slide taps + aimed fire bursts,
## so viewmodel, tracers, muzzle/spark particles, hitmarkers,
## damage numbers and the kill feed all run for real. Player
## health is refilled by the harness so the HUD/hitmarker path
## cannot die out of the sample. Every load claim is counted in
## the sample window and written to the JSON — no assumed load.
##
## llvmpipe is software GL on a shared VM CPU: frame times rank
## this scene on this box only. NEVER quote as phone FPS.
##
## Run:
##   xvfb-run -a --server-args="-screen 0 1280x720x24" \
##     $GODOT --path . --resolution 1280x720 \
##     res://tools/perf_worstcase_bench.tscn -- \
##     --label=worstcase --graphics=2 --bots=20 \
##     --warmup=12 --seconds=65 --width=1280 --height=720
extends Node3D

var _label := "worstcase"
var _graphics := 2
var _bots := 20
var _warmup := 12.0
var _warmup_sim := 8.0 # sim seconds; bots spawn 1/frame, so wall
# warmup alone can sample a half-empty lobby on a slow renderer
var _seconds := 65.0
var _width := 1280
var _height := 720
var _out := ""

var _main: Node = null
var _spawner: Variant = null
var _movement: Variant = null
var _combat: Variant = null
var _touch_ui: Variant = null
var _effects: Variant = null

var _wall_start := 0
var _last_usec := 0
var _sample_start_usec := 0
var _sampling := false
var _done := false
var _frames: Array[float] = []
var _proc_ms: Array[float] = []
var _phys_ms: Array[float] = []
var _draw_calls: Array[float] = []
var _prims: Array[float] = []
var _objects: Array[float] = []

# Load counters (sample window only).
var _bots_min := 999
var _bots_max := 0
var _bots_sum := 0
var _slide_bot_frames := 0
var _slide_max_simul := 0
var _sprint_bot_frames := 0
var _sprint_max_simul := 0
var _player_slide_frames := 0
var _bot_shots := 0
var _prev_bot_shots := {} # instance id -> last shots
var _maneuvers := {}
var _prev_maneuvers := {} # instance id -> {kind: count}
var _killfeed_entries := 0
var _hitmarkers := 0
var _player_shots0 := 0
var _player_hits0 := 0
var _player_kills0 := 0
var _particles_max := 0
var _particles_samples := 0
var _particles_sum := 0
var _tracers_max := 0
var _hud_visible_frames := 0
var _probe_visible_frames := 0
var _cluster_placements := 0
var _slide_triggers := 0

var _tick := 0
var _drive_t := 0.0
var _strafe_dir := 1.0
var _next_slide_tap := 2.0
var _next_bot_slide := 1.0
var _bot_slide_cursor := 0
var _next_cluster_check := 0.0
var _next_particle_sample := 0.0
var _placed_ids := {} # bot instance id -> slot index
var _prev_phase := -1.0
var _bot_speed_max := 0.0
var _engaged_bot_frames := 0
var _target_bot_frames := 0
var _player_speed_max := 0.0
var _bot_states := {}
var _bot_brains := {}
var _node_series: Array = [] # [sample_s, node_count] every ~5 s
var _next_node_sample := 0.0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--label="):
			_label = arg.trim_prefix("--label=")
		elif arg.begins_with("--graphics="):
			_graphics = clampi(int(arg.trim_prefix("--graphics=")), 0, 2)
		elif arg.begins_with("--bots="):
			_bots = clampi(int(arg.trim_prefix("--bots=")), 0, 20)
		elif arg.begins_with("--warmup="):
			_warmup = float(arg.trim_prefix("--warmup="))
		elif arg.begins_with("--warmup-sim="):
			_warmup_sim = float(arg.trim_prefix("--warmup-sim="))
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--width="):
			_width = int(arg.trim_prefix("--width="))
		elif arg.begins_with("--height="):
			_height = int(arg.trim_prefix("--height="))
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if _out == "":
		_out = "res://out/perf/worstcase-%s.json" % _label
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_window().size = Vector2i(_width, _height)
	get_window().content_scale_size = Vector2i(_width, _height)
	_main = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(_main)
	var settings: Variant = _main.get("_settings")
	if settings != null:
		settings.graphics = _graphics
		settings.adaptive_quality = false
		settings.training_bot_count = _bots
		settings.perf_overlay = true
		settings.selected_map = 0 # Container Yard, the shipped map
	_main.call("_apply_settings")
	Engine.max_fps = 0
	_spawner = _main.get("_spawner")
	_movement = _main.get("_movement")
	_combat = _main.get("_combat")
	_touch_ui = _main.get("_touch_ui")
	_effects = _main.get("_effects")
	var mc: Variant = _main.get("_match_controller")
	if mc != null:
		mc.set_bot_count_override(_bots)
		mc.kill_feed.connect(func(_a, _b, _c, _d, _e) -> void:
			if _sampling:
				_killfeed_entries += 1)
	if _combat != null:
		_combat.hit_confirmed.connect(func(_d, _h, _k) -> void:
			if _sampling:
				_hitmarkers += 1)
	var menu: Variant = _main.get("_menu")
	if menu != null:
		menu.selected_map = 0
		menu.match_length_secs = _warmup + _seconds + 120.0
		menu.set_bot_count(_bots)
		menu.on_play_pressed()
	# Harness becomes the local InputFrame producer; TouchUI HUD
	# still draws via _process (hitmarker timer lives there).
	if _touch_ui != null:
		_touch_ui.set_physics_process(false)
	_place_player()
	_last_usec = Time.get_ticks_usec()
	_wall_start = _last_usec
	print("[PERF_WORST] label=%s graphics=%d bots=%d warmup=%.0fs seconds=%.0fs %dx%d HEADLESS llvmpipe NOT device" % [
		_label, _graphics, _bots, _warmup, _seconds, _width, _height])


func _place_player() -> void:
	if _movement == null:
		return
	_movement.global_position = Vector3(10.5, 1.2, 5.2)
	_movement.rotation = Vector3.ZERO
	_movement.velocity = Vector3.ZERO
	if _movement.view_rig != null:
		_movement.view_rig.rotation = Vector3.ZERO # facing -z, into the lanes


func _slot_pos(slot: int) -> Vector3:
	# Centre-lane grid, clear of tunnel walls (x +/-3.75, z +/-1.35),
	# shoulder blocks (0, +/-4.6), tunnel barriers (x +/-5.5, z 0)
	# and divider bands (z +/-7). Two columns of 7 + two of 3,
	# 1.5-2 m spacing so FFA neighbours are inside perception FOV.
	if slot < 7:
		return Vector3(-8.0, 1.2, -4.5 + float(slot) * 1.5)
	if slot < 14:
		return Vector3(8.0, 1.2, -4.5 + float(slot - 7) * 1.5)
	if slot < 17:
		return Vector3(-6.3, 1.2, -3.0 + float(slot - 14) * 3.0)
	return Vector3(6.3, 1.2, -3.0 + float(slot - 17) * 3.0)


func _cluster_bots(force_all: bool) -> void:
	if _spawner == null:
		return
	var bots: Array = _spawner.spawned_bots
	for i in bots.size():
		var bot: Variant = bots[i]
		if bot == null or not is_instance_valid(bot):
			continue
		var id: int = bot.get_instance_id()
		var far: bool = bot.global_position.length() > 22.0
		if force_all or not _placed_ids.has(id) or far:
			# HARD tier: most slide/maneuver/firing pressure.
			bot.tier = BotDifficulty.Tier.HARD
			bot.difficulty = BotDifficulty.tier_data(BotDifficulty.Tier.HARD)
			bot.global_position = _slot_pos(i % 20)
			bot.velocity = Vector3.ZERO
			if bot.view_rig != null:
				# Face map centre so neighbours/enemies sit in FOV
				# (facing straight across put same-side bots at 90 deg,
				# outside perception, and dividers blocked cross fire).
				var sp := _slot_pos(i % 20)
				bot.view_rig.rotation = Vector3(0.0,
					atan2(sp.x, sp.z), 0.0)
			_placed_ids[id] = i
			_cluster_placements += 1


func _physics_process(delta: float) -> void:
	if _done or _movement == null:
		return
	_drive_t += delta
	_tick += 1
	# Keep the local HUD/hitmarker path alive for the whole sample.
	if _combat != null and _combat.health < 90.0:
		_combat.health = 100.0
	if _movement.global_position.distance_to(Vector3(10.5, 1.2, 5.2)) > 7.0:
		_place_player()
	# 4.4 s drive cycle. Sprint lowers the gun (ActionCancel:
	# sprint/tac block fire), so sprint/slide and fire are separate
	# phases like a real player: 0-2.0 sprint-strafe, slide tap at
	# 1.9, 2.0-3.8 walk-strafe + aimed fire (FIRE press edge at
	# phase start breaks sprint), 3.8-4.4 sprint again.
	var pressed := 0
	var phase := fmod(_drive_t, 4.4)
	if _prev_phase >= 0.0 and _prev_phase < 1.9 and phase >= 1.9:
		pressed |= InputFrame.Btn.CROUCH
	if _prev_phase >= 0.0 and _prev_phase < 2.0 and phase >= 2.0:
		pressed |= InputFrame.Btn.FIRE
	_prev_phase = phase
	if fmod(_drive_t, 5.2) < delta:
		_strafe_dir = -_strafe_dir
	var buttons := 0
	if phase < 2.0 or phase >= 3.8:
		buttons |= InputFrame.Btn.SPRINT_BTN | InputFrame.Btn.SPRINT
	elif phase < 3.8:
		buttons |= InputFrame.Btn.FIRE
	if _combat != null and _combat.ammo_in_mag <= 0:
		pressed |= InputFrame.Btn.RELOAD
	# Aim at the nearest live bot's chest.
	var look := Vector2.ZERO
	var target := _nearest_bot_pos()
	if target != Vector3.INF and _movement.view_rig != null:
		var eye: Vector3 = _movement.global_position + Vector3(0, 1.6, 0)
		var d: Vector3 = (target + Vector3(0, 1.25, 0)) - eye
		var desired_yaw := atan2(-d.x, -d.z)
		var desired_pitch := atan2(d.y, Vector2(d.x, d.z).length())
		var rig: Vector3 = _movement.view_rig.rotation
		# Sim: yaw -= look.x, pitch = clamp(pitch - look.y).
		look = Vector2(-wrapf(desired_yaw - rig.y, -PI, PI),
			-(desired_pitch - rig.x))
		look.x = clampf(look.x, -0.35, 0.35)
		look.y = clampf(look.y, -0.2, 0.2)
	var stick := Vector2(_strafe_dir, 0.35)
	if phase >= 2.0 and phase < 3.8:
		stick = Vector2(_strafe_dir * 0.55, 0.2) # mag 0.59 < 0.88 sprint gate
	_movement.enqueue_input(InputFrame.new(_tick,
		stick, look, buttons, pressed, 0, _tick))
	# Staggered bot slide maneuvers through their own pipeline.
	if _drive_t >= _next_bot_slide and _spawner != null:
		_next_bot_slide = _drive_t + 0.45
		var bots: Array = _spawner.spawned_bots
		if not bots.is_empty():
			for k in 3:
				var bot: Variant = bots[(_bot_slide_cursor + k) % bots.size()]
				if bot != null and is_instance_valid(bot) \
						and bot.has_method("_start_maneuver"):
					var dir := Vector3(1, 0, 0) if bot.global_position.x < 0.0 \
						else Vector3(-1, 0, 0)
					bot.call("_start_maneuver", "slide", dir)
					_slide_triggers += 1
			_bot_slide_cursor = (_bot_slide_cursor + 3) % maxi(1, bots.size())


func _nearest_bot_pos() -> Vector3:
	if _spawner == null or _movement == null:
		return Vector3.INF
	var best := Vector3.INF
	var best_d := 1e9
	for bot in _spawner.spawned_bots:
		if bot == null or not is_instance_valid(bot):
			continue
		var d: float = bot.global_position.distance_squared_to(
			_movement.global_position)
		if d < best_d:
			best_d = d
			best = bot.global_position
	return best


func _process(_delta: float) -> void:
	if _done:
		return
	var now := Time.get_ticks_usec()
	var frame_ms := float(now - _last_usec) / 1000.0
	_last_usec = now
	var t := float(now - _wall_start) / 1000000.0
	if not _sampling:
		if t >= _next_cluster_check:
			_next_cluster_check = t + 1.0
			_cluster_bots(t > _warmup - 1.5)
		if t < _warmup or _drive_t < _warmup_sim or _alive() < _bots:
			return
		# Sample window opens: reset load counters/snapshots.
		_sampling = true
		_sample_start_usec = now
		_cluster_placements = 0
		_slide_triggers = 0
		_prev_bot_shots.clear()
		_prev_maneuvers.clear()
		if _combat != null:
			_player_shots0 = _combat.shots
			_player_hits0 = _combat.hits
			_player_kills0 = _combat.kills
		print("[PERF_WORST] sampling start bots_alive=%d" % _alive())
		return
	_frames.append(frame_ms)
	_proc_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_phys_ms.append(Performance.get_monitor(
		Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_draw_calls.append(Performance.get_monitor(
		Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_prims.append(Performance.get_monitor(
		Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_objects.append(Performance.get_monitor(
		Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	_count_load(t)
	var sample_t := float(now - _sample_start_usec) / 1000000.0
	if sample_t >= _next_node_sample:
		_next_node_sample = sample_t + 5.0
		_node_series.append([snappedf(sample_t, 0.1),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	if float(now - _sample_start_usec) / 1000000.0 >= _seconds:
		_finish(now)


func _alive() -> int:
	return _spawner.spawned_bots.size() if _spawner != null else 0


func _count_load(t: float) -> void:
	var bots: Array = _spawner.spawned_bots if _spawner != null else []
	_bots_min = mini(_bots_min, bots.size())
	_bots_max = maxi(_bots_max, bots.size())
	_bots_sum += bots.size()
	var sliding := 0
	var sprinting := 0
	for bot in bots:
		if bot == null or not is_instance_valid(bot):
			continue
		if bot.is_sliding:
			sliding += 1
		if bot.speed > 4.8:
			sprinting += 1
		_bot_speed_max = maxf(_bot_speed_max, bot.speed)
		if bool(bot.get("_engaged")):
			_engaged_bot_frames += 1
		_bot_states[int(bot.state)] = int(_bot_states.get(int(bot.state), 0)) + 1
		_bot_brains[int(bot.brain_state)] = int(_bot_brains.get(int(bot.brain_state), 0)) + 1
		var tgt: Dictionary = bot.get("_target")
		if tgt != null and not tgt.is_empty():
			_target_bot_frames += 1
		var id: int = bot.get_instance_id()
		if bot.combat != null:
			var shots: int = bot.combat.shots
			var prev: int = int(_prev_bot_shots.get(id, shots))
			if shots > prev:
				_bot_shots += shots - prev
			_prev_bot_shots[id] = shots
		var prev_m: Dictionary = _prev_maneuvers.get(id, {})
		for kind in bot.maneuver_counts:
			var c: int = int(bot.maneuver_counts[kind])
			var p: int = int(prev_m.get(kind, c))
			if c > p:
				_maneuvers[kind] = int(_maneuvers.get(kind, 0)) + (c - p)
			prev_m[kind] = c
		_prev_maneuvers[id] = prev_m
	_slide_bot_frames += sliding
	_slide_max_simul = maxi(_slide_max_simul, sliding)
	_sprint_bot_frames += sprinting
	_sprint_max_simul = maxi(_sprint_max_simul, sprinting)
	if _movement != null and _movement.is_sliding:
		_player_slide_frames += 1
	if _movement != null:
		_player_speed_max = maxf(_player_speed_max, _movement.speed)
	if _touch_ui != null and _touch_ui.visible:
		_hud_visible_frames += 1
	var probe: Variant = _main.get("_perf_probe") if _main != null else null
	if probe != null and probe.visible:
		_probe_visible_frames += 1
	# Respawn re-placement + particle/tracer census at 1 Hz.
	if t >= _next_cluster_check:
		_next_cluster_check = t + 1.0
		_cluster_bots(false)
	if t >= _next_particle_sample:
		_next_particle_sample = t + 1.0
		var emitting := 0
		if _effects != null:
			for child in _effects.find_children("*", "CPUParticles3D", true, false):
				if child.emitting:
					emitting += 1
		_particles_max = maxi(_particles_max, emitting)
		_particles_sum += emitting
		_particles_samples += 1
		var tracers := 0
		var pool: Variant = _main.get("_tracer_pool") if _main != null else null
		if pool != null:
			for tr in pool.get("_tracers"):
				if tr.visible:
					tracers += 1
		_tracers_max = maxi(_tracers_max, tracers)


static func _stats(values: Array[float]) -> Dictionary:
	if values.is_empty():
		return {}
	var sorted := values.duplicate()
	sorted.sort()
	var sum := 0.0
	for v in sorted:
		sum += v
	var n := sorted.size()
	return {
		"mean": snappedf(sum / n, 0.01),
		"p50": snappedf(sorted[int(0.50 * (n - 1))], 0.01),
		"p95": snappedf(sorted[int(0.95 * (n - 1))], 0.01),
		"p99": snappedf(sorted[int(0.99 * (n - 1))], 0.01),
		"max": snappedf(sorted[n - 1], 0.01),
	}


func _probe_text() -> String:
	var probe: Variant = _main.get("_perf_probe") if _main != null else null
	if probe == null:
		return ""
	var label: Variant = probe.get("_label")
	return String(label.text) if label != null else ""


func _node_classes() -> Dictionary:
	var counts := {}
	var stack: Array = [get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		var key := node.get_class()
		var script: Script = node.get_script()
		if script != null and script.resource_path != "":
			key = script.resource_path.get_file()
		counts[key] = int(counts.get(key, 0)) + 1
		for child in node.get_children():
			stack.append(child)
	var keys := counts.keys()
	keys.sort_custom(func(a, b): return int(counts[a]) > int(counts[b]))
	var top := {}
	for i in mini(15, keys.size()):
		top[keys[i]] = counts[keys[i]]
	return top


func _finish(now: int) -> void:
	_done = true
	var sample_s := float(now - _sample_start_usec) / 1000000.0
	var sorted := _frames.duplicate()
	sorted.sort()
	var n := sorted.size()
	var mean_ms := 0.0
	for v in sorted:
		mean_ms += v
	mean_ms /= maxi(1, n)
	# 1% low: mean frame time of the slowest 1% of frames.
	var low_n := maxi(1, int(ceil(0.01 * n)))
	var low_sum := 0.0
	for i in range(n - low_n, n):
		low_sum += sorted[i]
	var low_ms := low_sum / low_n
	var result := {
		"label": _label,
		"note": "HEADLESS xvfb/llvmpipe software GL on shared VM CPU, NOT a device, NOT phone FPS",
		"scenario": "Container Yard, 20-bot Training FFA (MAX_BOTS), HARD bots clustered centre lanes + respawn re-place, staggered slide maneuvers, player sprint-strafe/slide/aimed fire, HUD+killfeed+hitmarkers+perf_probe visible, player health harness-refilled",
		"graphics_level": _graphics,
		"resolution": "%dx%d" % [_width, _height],
		"warmup_s": _warmup,
		"warmup_sim_s": _warmup_sim,
		"display_server": DisplayServer.get_name(),
		"rendering_method": RenderingServer.get_current_rendering_method(),
		"sample_s": snappedf(sample_s, 0.01),
		"frames": n,
		"avg_fps": snappedf(n / sample_s, 0.01),
		"frame_ms": _stats(_frames),
		"one_percent_low": {
			"frames_in_tail": low_n,
			"mean_ms": snappedf(low_ms, 0.01),
			"fps": snappedf(1000.0 / low_ms, 0.01),
			"p99_ms": snappedf(sorted[int(0.99 * (n - 1))], 0.01),
		},
		"process_ms": _stats(_proc_ms),
		"physics_ms": _stats(_phys_ms),
		"draw_calls": _stats(_draw_calls),
		"primitives": _stats(_prims),
		"render_objects": _stats(_objects),
		"node_count": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"perf_probe_text": _probe_text(),
		"node_series_5s": _node_series,
		"node_classes_top": _node_classes(),
		"video_mem_mb": snappedf(Performance.get_monitor(
			Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.01),
		"load_proof": {
			"bots_alive_min": _bots_min,
			"bots_alive_max": _bots_max,
			"bots_alive_mean": snappedf(float(_bots_sum) / maxi(1, n), 0.01),
			"bot_shots": _bot_shots,
			"player_shots": (_combat.shots - _player_shots0) if _combat != null else 0,
			"player_hits": (_combat.hits - _player_hits0) if _combat != null else 0,
			"player_kills": (_combat.kills - _player_kills0) if _combat != null else 0,
			"hitmarker_events": _hitmarkers,
			"killfeed_entries": _killfeed_entries,
			"slide_bot_frames": _slide_bot_frames,
			"slide_max_simultaneous": _slide_max_simul,
			"sprint_bot_frames_speed_gt_4p8": _sprint_bot_frames,
			"sprint_max_simultaneous": _sprint_max_simul,
			"player_slide_frames": _player_slide_frames,
			"maneuver_counts_delta": _maneuvers,
			"slide_maneuver_triggers": _slide_triggers,
			"cluster_placements_in_sample": _cluster_placements,
			"emitting_cpu_particle_nodes_max_1hz": _particles_max,
			"emitting_cpu_particle_nodes_mean_1hz": snappedf(
				float(_particles_sum) / maxi(1, _particles_samples), 0.01),
			"visible_tracers_max_1hz": _tracers_max,
			"hud_visible_frame_frac": snappedf(
				float(_hud_visible_frames) / maxi(1, n), 0.001),
			"perf_probe_visible_frame_frac": snappedf(
				float(_probe_visible_frames) / maxi(1, n), 0.001),
			"bot_speed_max": snappedf(_bot_speed_max, 0.01),
			"engaged_bot_frames": _engaged_bot_frames,
			"target_bot_frames": _target_bot_frames,
			"player_speed_max": snappedf(_player_speed_max, 0.01),
			"sim_drive_s": snappedf(_drive_t, 0.01),
			"bot_state_frames": _bot_states,
			"bot_brain_frames": _bot_brains,
			"player_state": int(_movement.state) if _movement != null else -1,
		},
	}
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(_out.get_base_dir()))
	var f := FileAccess.open(_out, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(result, "\t"))
		f.close()
	if _spawner != null:
		for bot in _spawner.spawned_bots:
			var tgt: Dictionary = bot.get("_target")
			print("[PERF_BOT] pos=%s state=%d brain=%d speed=%.2f hp=%.0f los=%s tgt=%s chest=%s dist=%s" % [
				bot.global_position, int(bot.state), int(bot.brain_state),
				bot.speed, bot.health, str(bot.get("_los_cached")),
				"y" if not tgt.is_empty() else "n",
				str(tgt.get("chest_visible", "-")) if not tgt.is_empty() else "-",
				str(tgt.get("dist", "-")) if not tgt.is_empty() else "-"])
	print("[PERF_PLAYER] pos=%s state=%d speed=%.2f shots=%d ammo=%d weapon_state=%s" % [
		_movement.global_position, int(_movement.state), _movement.speed,
		_combat.shots, _combat.ammo_in_mag, str(_combat.weapon_state)])
	print("[PERF_WORST] %s" % JSON.stringify(result))
	get_tree().quit()

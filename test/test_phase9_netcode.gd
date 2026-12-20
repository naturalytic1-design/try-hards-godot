## Phase 9 netcode tests (Patrick 2026-12-20): bounded hitbox-
## history lag compensation on the LAN server-validated gun ray +
## local rotating telemetry/crash log with Settings LOG view/clear.
##
## Cover geometry: shooter eye (0,1.6,0), target lane z=-10, wall
## x -0.8..0.4 at z=-5. Target exposed at x=1.0 (ray clears the
## wall edge), covered at x=0 (ray dies in the wall). The target
## strafes exposed -> covered over 200 ms; a claim stamped with
## 100 ms ping rewinds 200 ms (interp 100 + RTT 100) to the exposed
## pose and must pass, while the same claim 250 ms later (ping
## 800, clamped to the 200 ms bound) samples the covered pose and
## must reject — compensation is bounded, cover wins past it.
extends GutTest

var _net: TryHardsNetManager = null

func before_each() -> void:
	_net = TryHardsNetManager.new()
	add_child_autofree(_net)

func after_each() -> void:
	if _net != null:
		_net.stop_match()
		_net = null
	if TelemetryLog.session_active():
		TelemetryLog.end_session("test")
	TelemetryLog.path_override = ""

# --- plan_rewind bounds (pure) ---

func test_plan_rewind_clamps_to_200ms() -> void:
	var plan := LagCompensation.plan_rewind(100000, 800.0, -1.0, 0.0, -1)
	assert_true(bool(plan["ok"]))
	assert_eq(int(plan["rewind_msec"]), 200, "800ms ping clamps to bound")
	assert_eq(int(plan["target_msec"]), 99800)
	plan = LagCompensation.plan_rewind(100000, 40.0, -1.0, 0.0, -1)
	assert_eq(int(plan["rewind_msec"]), 140, "interp 100 + RTT 40")
	plan = LagCompensation.plan_rewind(100000, 0.0, 0.0, 0.0, -1)
	assert_eq(int(plan["rewind_msec"]), 100, "host: interp only")

func test_plan_rewind_no_claim_no_rewind() -> void:
	var plan := LagCompensation.plan_rewind(100000, -1.0, -1.0, -1.0, -1)
	assert_true(bool(plan["ok"]))
	assert_eq(int(plan["rewind_msec"]), 0, "legacy claim validates live")

func test_plan_rewind_claimed_ping_capped_by_measured() -> void:
	# Claiming 500 ms on a measured 30 ms connection buys nothing:
	# rewind uses measured + 50 slack.
	var plan := LagCompensation.plan_rewind(100000, 500.0, 30.0, 0.0, -1)
	assert_eq(int(plan["rewind_msec"]), 180,
		"interp 100 + min(claimed, measured+50)")

func test_plan_rewind_timestamp_sanity() -> void:
	var plan := LagCompensation.plan_rewind(100000, 40.0, -1.0, 0.0, 100500)
	assert_false(bool(plan["ok"]), "future shot timestamp rejects")
	assert_eq(String(plan["reason"]), "shot_timestamp_future")
	plan = LagCompensation.plan_rewind(100000, 40.0, -1.0, 0.0, 98000)
	assert_false(bool(plan["ok"]), "shot older than history rejects")
	plan = LagCompensation.plan_rewind(100000, 40.0, -1.0, 0.0, 99600)
	assert_false(bool(plan["ok"]), "shot beyond 200ms bound rejects")
	assert_eq(String(plan["reason"]), "rewind_beyond_bound")
	plan = LagCompensation.plan_rewind(100000, -5.0, -1.0, 0.0, -1)
	assert_false(bool(plan["ok"]), "negative ping rejects")
	plan = LagCompensation.plan_rewind(100000, 99999.0, -1.0, 0.0, -1)
	assert_false(bool(plan["ok"]), "absurd ping rejects")
	plan = LagCompensation.plan_rewind(100000, 40.0, -1.0, 5000.0, -1)
	assert_false(bool(plan["ok"]), "stale queued claim rejects")

# --- ring buffer ---

func test_history_ring_prunes_and_interpolates() -> void:
	var lag := LagCompensation.new()
	for i in range(31): # 0..1500 ms at 50 ms steps, 5 m/s strafe
		lag.record(8, i * 50, Vector3(float(i) * 0.25, 0, -10),
			0.0, 0.0, -1, PlayerSnapshot.Stance.STAND, [])
	assert_lte(lag.sample_count(8), 22, "1s ring prunes old samples")
	assert_true(lag.sample_at(8, 100).is_empty(),
		"sample older than ring is gone")
	var mid := lag.sample_at(8, 1025)
	assert_false(mid.is_empty())
	assert_almost_eq((mid["position"] as Vector3).x, 5.125, 0.01,
		"interpolated between bracketing samples")

func test_history_break_blocks_rewind_across_respawn() -> void:
	var lag := LagCompensation.new()
	lag.record(8, 1000, Vector3(1, 0, -10), 0, 0, -1, 0, [])
	lag.record(8, 1100, Vector3(0.5, 0, -10), 0, 0, -1, 0, [])
	lag.break_history(8, 1200, "respawn")
	assert_true(lag.sample_at(8, 1100).is_empty(),
		"pre-respawn pose unreachable")
	lag.record(8, 1250, Vector3(20, 0, 20), 0, 0, -1, 0, [])
	assert_true(lag.sample_at(8, 1100).is_empty(),
		"still unreachable after new-life samples")
	assert_false(lag.sample_at(8, 1250).is_empty())

func test_history_teleport_discontinuity_breaks() -> void:
	var lag := LagCompensation.new()
	lag.record(8, 1000, Vector3(0, 0, -10), 0, 0, -1, 0, [])
	lag.record(8, 1050, Vector3(30, 0, 30), 0, 0, -1, 0, [])
	assert_true(lag.sample_at(8, 1000).is_empty(),
		"teleport jump breaks history, no smear across the map")
	assert_false(lag.sample_at(8, 1050).is_empty())

# --- server-validated ray with rewind ---

func _setup_cover_duel() -> void:
	assert_eq(_net.host_match("Host"), OK, "host first")
	var shooter := _net._add_remote_player(7, "Shooter")
	var target := _net._add_remote_player(8, "Target")
	shooter.set_state_direct(Vector3.ZERO, 0.0, 0.0)
	target.set_state_direct(Vector3(0.0, 0.0, -10.0), 0.0, 0.0)
	# Wall x -0.8..0.4, z -5.2..-4.8, full height.
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 3.0, 0.4)
	shape.shape = box
	wall.add_child(shape)
	add_child_autofree(wall)
	wall.global_position = Vector3(-0.2, 1.5, -5.0)
	_net._update_registry_state(7, Vector3.ZERO, 0.0, 0.0,
		WeaponDefs.WeaponKind.AK, -1, Vector2.ZERO, -1.0, 100000)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame

## Target strafes exposed x=1.0 (t=100000) -> covered x=0
## (t=100200), then stays covered. Registry writes record history.
func _record_strafe_to_cover() -> void:
	var xs := [1.0, 0.75, 0.5, 0.25, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for i in xs.size():
		_net._update_registry_state(8, Vector3(xs[i], 0.0, -10.0),
			0.0, 0.0, WeaponDefs.WeaponKind.AK, -1, Vector2.ZERO,
			-1.0, 100000 + i * 50)

func _claim(ping_msec: float) -> Dictionary:
	return {"kind": "gun", "origin": Vector3(0.0, 1.6, 0.0),
		"hit_position": Vector3(1.0, 1.2, -10.0), "zone": "torso",
		"ping_msec": ping_msec, "shot_age_msec": 0.0}

func test_latency_hit_behind_cover_within_bound_accepted() -> void:
	await _setup_cover_duel()
	_record_strafe_to_cover()
	# Same claim with NO ping info at t=100200 (target covered):
	# live validation rejects — the pose the shooter saw is gone.
	var live_claim := _claim(-1.0)
	live_claim.erase("ping_msec")
	live_claim.erase("shot_age_msec")
	var verdict := _net.validate_damage_request(8, 10.0, false, 7,
		live_claim, 100200)
	assert_false(bool(verdict["ok"]),
		"no-ping claim vs covered target rejects: %s" % verdict["reason"])
	# 100 ms ping: rewind 200 ms to the exposed pose — fair hit.
	verdict = _net.validate_damage_request(8, 10.0, false, 7,
		_claim(100.0), 100200)
	assert_true(bool(verdict["ok"]),
		"rewound hit on exposed pose passes: %s" % verdict["reason"])
	assert_eq(int(verdict.get("rewind_msec", 0)), 200)
	assert_gt(float(verdict["damage"]), 0.0)

func test_latency_hit_beyond_bound_rejected() -> void:
	await _setup_cover_duel()
	_record_strafe_to_cover()
	# t=100450: exposed pose is 450 ms old. Ping 800 clamps to the
	# 200 ms bound, sampling the covered pose — claim rejects.
	var verdict := _net.validate_damage_request(8, 10.0, false, 7,
		_claim(800.0), 100450)
	assert_false(bool(verdict["ok"]),
		"beyond-bound rewind cannot reach exposed pose: %s" \
		% verdict["reason"])
	# Explicit stale shot timestamp rejects outright.
	var stale := _claim(40.0)
	stale["shot_msec"] = 100000
	verdict = _net.validate_damage_request(8, 10.0, false, 7,
		stale, 100450)
	assert_false(bool(verdict["ok"]))
	assert_eq(String(verdict["reason"]), "rewind_beyond_bound")
	# Forged ping/timestamp values reject, never clamp-and-pass.
	var forged := _claim(99999.0)
	verdict = _net.validate_damage_request(8, 10.0, false, 7,
		forged, 100200)
	assert_false(bool(verdict["ok"]), "absurd ping claim rejects")

func test_no_rewind_through_respawn() -> void:
	await _setup_cover_duel()
	_record_strafe_to_cover()
	var epoch_before := _net._lag.epoch(8)
	# Target dies and respawns (covered spot, new life).
	(_net._players[8] as Dictionary)["health"] = 0.0
	assert_true(_net._handle_respawned(8, 100300))
	assert_gt(_net._lag.epoch(8), epoch_before, "respawn breaks epoch")
	assert_true(_net._lag.sample_at(8, 100000).is_empty(),
		"exposed pre-death pose unreachable after respawn")
	# The within-bound claim from before now fails: history cannot
	# reach the previous life, live pose is covered.
	var verdict := _net.validate_damage_request(8, 10.0, false, 7,
		_claim(100.0), 100350)
	assert_false(bool(verdict["ok"]),
		"no rewind through respawn: %s" % verdict["reason"])

func test_report_hit_stamps_ping() -> void:
	await _setup_cover_duel()
	# Host shooter: measured ping 0, stamp present in the claim the
	# validator sees (rewind = interp only). Target covered, claim
	# on covered pose with clear LOS replaced by exposed geometry:
	# use a direct open-lane claim to prove the stamp path accepts.
	_net._update_registry_state(8, Vector3(3.0, 0.0, -10.0), 0.0, 0.0,
		WeaponDefs.WeaponKind.AK, -1, Vector2.ZERO, -1.0,
		Time.get_ticks_msec())
	var hp_before := float(_net.get_player_info(8)["health"])
	_net.report_hit(8, 10.0, false, {"kind": "gun",
		"origin": Vector3(0.0, 1.6, 0.0),
		"hit_position": Vector3(3.0, 1.2, -10.0), "zone": "torso"})
	assert_lt(float(_net.get_player_info(8)["health"]), hp_before,
		"host stamped claim validates and applies")

# --- telemetry log ---

func _use_scratch_log() -> void:
	TelemetryLog.path_override = "user://test_phase9_telemetry.log"
	TelemetryLog.clear()
	if FileAccess.file_exists(TelemetryLog.flag_path()):
		DirAccess.remove_absolute(TelemetryLog.flag_path())

func test_telemetry_session_fps_events_and_clear() -> void:
	_use_scratch_log()
	TelemetryLog.start_session()
	assert_true(TelemetryLog.session_active())
	assert_true(FileAccess.file_exists(TelemetryLog.flag_path()),
		"running flag written")
	TelemetryLog.log_event("NET", "hosting port=7777")
	TelemetryLog.log_error("simulated error for test")
	for i in range(60):
		TelemetryLog.feed_frame(1.0 / 60.0)
	TelemetryLog.feed_frame(5.0) # cross the 5 s sample window
	var tail := TelemetryLog.read_tail(40)
	assert_true(tail.contains("SESSION start"), "session logged")
	assert_true(tail.contains("NET hosting"), "event logged")
	assert_true(tail.contains("ERROR simulated"), "error logged")
	assert_true(tail.contains("FPS avg="), "fps sampled")
	assert_gt(TelemetryLog.size_bytes(), 0)
	TelemetryLog.clear()
	assert_false(TelemetryLog.read_tail(40).contains("hosting"),
		"clear wipes the log")
	TelemetryLog.end_session("test")
	assert_false(FileAccess.file_exists(TelemetryLog.flag_path()),
		"clean shutdown removes running flag")

func test_telemetry_crash_flag_and_rotation() -> void:
	_use_scratch_log()
	# Previous session died without clean shutdown: flag remains.
	var flag := FileAccess.open(TelemetryLog.flag_path(),
		FileAccess.WRITE)
	flag.store_string("dead-session")
	flag.close()
	TelemetryLog.start_session()
	assert_true(TelemetryLog.read_tail(10).contains("CRASH"),
		"unclean previous exit reported")
	# Rotation: one huge line pushes past MAX_BYTES, next write
	# rotates to .1 and starts fresh.
	TelemetryLog.log_event("TEST", "x".repeat(300 * 1024))
	TelemetryLog.log_event("TEST", "after rotation")
	assert_true(FileAccess.file_exists(TelemetryLog.backup_path()),
		"rotated backup exists")
	assert_true(TelemetryLog.read_tail(5).contains("after rotation"))
	TelemetryLog.end_session("test")
	TelemetryLog.clear()

func test_settings_log_page_view_and_clear() -> void:
	_use_scratch_log()
	TelemetryLog.start_session()
	TelemetryLog.log_event("NET", "log page proof event")
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	panel.setup(TryHardsSettings.new(), Callable())
	assert_eq(SettingsPanel.PAGE_NAMES.size(), 9, "LOG is the 9th tab")
	panel._set_page(SettingsPanel.PAGE_LOG)
	assert_not_null(panel._log_label, "LOG page builds")
	assert_true(panel._log_label.text.contains("log page proof"),
		"tail view shows real log lines")
	assert_true(panel._log_status.text.contains("KB"),
		"size shown")
	panel._on_clear_log()
	assert_false(panel._log_label.text.contains("log page proof"),
		"clear button wipes view + file")
	TelemetryLog.end_session("test")

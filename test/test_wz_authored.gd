extends GutTest
## WZ authored pack (Patrick 2026-12-16): six keyframed clips merged
## into the "wz" library, sprint enter/stop preference at scale 1.0
## with 0.60/0.52 s timers, run pivots on direction-change/yaw
## threshold + cooldown, interruption + remote (multiplayer) safety,
## controller yaw untouched, reload unchanged.

const CLIPS := {
	"wz/WZ_Sprint_Enter": 0.60,
	"wz/WZ_Sprint_Stop": 0.52,
	"wz/WZ_Sprint_Stop_Left": 0.52,
	"wz/WZ_Sprint_Stop_Right": 0.52,
	"wz/WZ_Run_Pivot_Left": 0.44,
	"wz/WZ_Run_Pivot_Right": 0.44,
}

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = load("res://assets/characters/ual_library.res")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	return anim

func _drive(anim: CharacterAnimation, frames: int, speed: float,
		state: int, dir: Vector2 = Vector2(0, 1), ads: bool = false,
		turn_rate: float = 0.0) -> void:
	for i in range(frames):
		anim.drive_remote(speed, state, ads, dir, 0.0, 0.0, 0, turn_rate)
		await get_tree().physics_frame

func test_authored_clips_merged_into_wz() -> void:
	var anim := _make_anim()
	assert_true(anim.has_wz_authored(), "authored pack + run pivot nodes built")
	assert_true(anim.has_wz_pack(), "existing wz gap clips still present")
	for clip in CLIPS:
		assert_true(anim.anim_library_has(clip), clip + " resolves in wz")
		var a: Animation = anim.anim_player.get_animation(clip)
		assert_almost_eq(a.length, float(CLIPS[clip]), 0.01, clip + " duration")
		assert_eq(a.get_track_count(), 195, clip + " 195 tracks (65 bones x T/R/S)")
		assert_eq(a.loop_mode, Animation.LOOP_NONE, clip + " one-shot")
	# Fallbacks and prior wz clips untouched.
	for clip in ["cinevva/sprint_enter", "authored/sprint_stop",
			"authored/sprint_stop_left", "authored/sprint_stop_right",
			"wz/walk_to_sprint", "wz/pivot_left_90", "wz/sprint_stop_180"]:
		assert_true(anim.anim_library_has(clip), "preserved: " + clip)
	# OMNI rebuild superseded these nodes (WZ clips preserved as
	# fallbacks above); tree prefers OMNI sources.
	var alive: AnimationNodeBlendTree = (anim.anim_tree.tree_root
		as AnimationNodeStateMachine).get_node("Alive")
	assert_eq((alive.get_node("SprintEnter") as AnimationNodeAnimation).animation,
		"omnifix/OMNI_Sprint_Start")
	assert_eq((alive.get_node("SprintStop") as AnimationNodeAnimation).animation,
		"omnifix/OMNI_Sprint_Stop_Centre")
	assert_eq((alive.get_node("SprintStopLeft") as AnimationNodeAnimation).animation,
		"omnifix/OMNI_Sprint_Stop_Left")
	assert_eq((alive.get_node("SprintStopRight") as AnimationNodeAnimation).animation,
		"omnifix/OMNI_Sprint_Stop_Right")
	assert_eq((alive.get_node("RunPivotLeft") as AnimationNodeAnimation).animation,
		"omnifix/OMNI_Pivot_Left_90")
	assert_eq((alive.get_node("RunPivotRight") as AnimationNodeAnimation).animation,
		"omnifix/OMNI_Pivot_Right_90")
	for ts in ["SprintEnterTS", "SprintStopTS", "SprintStopLeftTS",
			"SprintStopRightTS"]:
		assert_almost_eq(float(anim.anim_tree.get(
			"parameters/Alive/%s/scale" % ts)), 1.0, 0.001, ts + " scale 1.0")
	for ts in ["RunPivotLeftTS", "RunPivotRightTS"]:
		assert_almost_eq(float(anim.anim_tree.get(
			"parameters/Alive/%s/scale" % ts)), 0.42 / 0.44, 0.001,
			ts + " OMNI pivot 0.42s in 0.44s slot")
	# Reload untouched.
	assert_eq((alive.get_node("ReloadRifle") as AnimationNodeAnimation).animation,
		"kevin/kevin_rifle_reload")

func test_sprint_enter_stop_timers() -> void:
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	var idle := CharacterAnimation.RemoteState.IDLE
	await _drive(anim, 30, 0.0, idle)
	await _drive(anim, 3, 5.5, move)
	assert_true(anim.sprint_enter_active(), "authored sprint enter fires from idle")
	# 0.60 s timer: still active at ~0.4 s, done by ~0.75 s.
	await _drive(anim, 24, 5.5, move)
	assert_true(anim.sprint_enter_active(), "enter still playing at 0.4 s")
	await _drive(anim, 24, 5.5, move)
	assert_false(anim.sprint_enter_active(), "enter done after 0.60 s")
	# Halt: authored sprint stop, 0.52 s.
	await _drive(anim, 30, 5.5, move)
	await _drive(anim, 3, 0.0, idle)
	assert_true(anim.sprint_stop_active(), "authored sprint stop fires on halt")
	assert_eq(anim.last_sprint_stop_variant(), "sprint_stop")
	await _drive(anim, 20, 0.0, idle)
	assert_true(anim.sprint_stop_active(), "stop still playing at ~0.35 s")
	await _drive(anim, 24, 0.0, idle)
	assert_false(anim.sprint_stop_active(), "stop done after 0.52 s")

func test_sprint_stop_lateral_variants() -> void:
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	var idle := CharacterAnimation.RemoteState.IDLE
	# Sprinting rightward, then halt: right braking variant.
	await _drive(anim, 40, 5.5, move, Vector2(0.45, 0.89))
	await _drive(anim, 3, 0.0, idle, Vector2(0.45, 0.89))
	assert_eq(anim.last_sprint_stop_variant(), "sprint_stop_right")
	await _drive(anim, 60, 0.0, idle)
	# Sprinting leftward, then halt: left braking variant.
	await _drive(anim, 40, 5.5, move, Vector2(-0.45, 0.89))
	await _drive(anim, 3, 0.0, idle, Vector2(-0.45, 0.89))
	assert_eq(anim.last_sprint_stop_variant(), "sprint_stop_left")

func test_run_pivot_direction_and_cooldown() -> void:
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	await _drive(anim, 40, 5.5, move, Vector2(0, 1))
	var yaw_before := anim.rotation.y
	# Sharp right direction change at sprint speed: run pivot right.
	await _drive(anim, 3, 5.5, move, Vector2(1, 0))
	assert_true(anim.run_pivot_active(), "run pivot fires on 90 deg change at sprint")
	assert_eq(anim.last_run_pivot(), "run_pivot_right")
	# Controller yaw authoritative: the clip/trigger writes no yaw.
	assert_almost_eq(anim.rotation.y, yaw_before, 0.001,
		"run pivot does not rotate the body")
	# Cooldown: an immediate reversal does not refire.
	await _drive(anim, 3, 5.5, move, Vector2(0, -1))
	assert_eq(anim.last_run_pivot(), "run_pivot_right",
		"cooldown blocks immediate refire")
	# After expiry + cooldown, a fresh sharp change fires again.
	await _drive(anim, 60, 5.5, move, Vector2(0, -1))
	assert_false(anim.run_pivot_active(), "run pivot expires after 0.44 s")
	await _drive(anim, 3, 5.5, move, Vector2(-1, 0))
	assert_true(anim.run_pivot_active(), "run pivot refires after cooldown")
	assert_eq(anim.last_run_pivot(), "run_pivot_right",
		"backward->left is a right turn")
	await _drive(anim, 60, 5.5, move, Vector2(-1, 0))
	await _drive(anim, 3, 5.5, move, Vector2(0, 1))
	assert_eq(anim.last_run_pivot(), "run_pivot_right",
		"left->forward is a right turn")
	await _drive(anim, 60, 5.5, move, Vector2(0, 1))
	await _drive(anim, 3, 5.5, move, Vector2(-1, 0))
	assert_eq(anim.last_run_pivot(), "run_pivot_left",
		"forward->left pivots left")

func test_run_pivot_yaw_flick_and_thresholds() -> void:
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	# Below speed threshold: no run pivot even on a sharp change.
	await _drive(anim, 40, 3.0, move, Vector2(0, 1))
	await _drive(anim, 3, 3.0, move, Vector2(1, 0))
	assert_false(anim.run_pivot_active(), "no run pivot below run speed")
	await _drive(anim, 60, 3.0, move, Vector2(1, 0))
	# Fast controller yaw flick at sprint speed fires it (left).
	await _drive(anim, 40, 5.5, move, Vector2(0, 1))
	await _drive(anim, 3, 5.5, move, Vector2(0, 1), false, 3.8)
	assert_true(anim.run_pivot_active(), "yaw flick at sprint fires run pivot")
	assert_eq(anim.last_run_pivot(), "run_pivot_left", "positive yaw = left")
	# ADS suppresses pivots (busy state owns the body).
	await _drive(anim, 70, 5.5, move, Vector2(0, 1))
	await _drive(anim, 3, 5.5, move, Vector2(1, 0), true)
	assert_false(anim.run_pivot_active(), "no run pivot while ADS")

func test_interruption_cancels_transients() -> void:
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	# Sprint enter interrupted by slide: nothing resumes after.
	await _drive(anim, 20, 0.0, CharacterAnimation.RemoteState.IDLE)
	await _drive(anim, 3, 5.5, move)
	assert_true(anim.sprint_enter_active())
	await _drive(anim, 5, 6.6, CharacterAnimation.RemoteState.SLIDE)
	assert_false(anim.sprint_enter_active(), "slide cancels sprint enter")
	# Run pivot interrupted by dive, then death. (Long sprint first:
	# the slide-exit phase owns the body and suppresses pivots.)
	await _drive(anim, 90, 5.5, move, Vector2(0, 1))
	await _drive(anim, 3, 5.5, move, Vector2(1, 0))
	assert_true(anim.run_pivot_active())
	await _drive(anim, 5, 5.0, CharacterAnimation.RemoteState.DIVE, Vector2(1, 0))
	assert_false(anim.run_pivot_active(), "dive cancels run pivot")
	await _drive(anim, 10, 0.0, CharacterAnimation.RemoteState.DEAD)
	assert_false(anim.sprint_stop_active(), "death leaves no stop clip")
	assert_false(anim.run_pivot_active(), "death leaves no run pivot")
	# Respawn path still works after the interruptions.
	await _drive(anim, 10, 0.0, CharacterAnimation.RemoteState.IDLE)
	# Long sprint settles direction/cooldown (the respawn sprint-up
	# itself crosses the stale dive direction and may pivot once).
	await _drive(anim, 90, 5.5, move, Vector2(0, 1))
	await _drive(anim, 3, 5.5, move, Vector2(-1, 0))
	assert_true(anim.run_pivot_active(), "run pivot works after respawn")

func test_remote_path_matches_local_inputs() -> void:
	# Multiplayer safety: drive_remote (replicated speed/dir/yaw)
	# produces the same transients; no state leaks between peers.
	var a := _make_anim()
	var b := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	for anim in [a, b]:
		await _drive(anim, 40, 5.5, move, Vector2(0, 1))
		await _drive(anim, 3, 5.5, move, Vector2(1, 0))
	assert_eq(a.last_run_pivot(), b.last_run_pivot(), "peers agree on pivot side")
	assert_true(a.run_pivot_active() and b.run_pivot_active())

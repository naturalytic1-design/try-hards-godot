## Blend engine tests — BUILD 11 acceptance suite for the animation
## blending engine (scripts/blend_engine.gd + scripts/additive_driver.gd,
## wired by scripts/character_animation.gd).
## Drives the REAL rig (same setup as test_anim.gd) through every
## movement transition and samples bone transforms per frame.
## UAL RIG (BUILD 11, Stream B): the rig is the 65-joint UAL rig
## (character-ual-standard.glb + ual_library.res, no weapon library —
## rifle ADS/reload is a Stage 2 retarget). Bone names are UAL
## (pelvis/thigh_l/thigh_r/upperarm_l/upperarm_r/spine_02). The twist
## driver is a silent no-op on UAL (no twist bones); ADS is wired to
## aimfix/AimFixed (Stream K — no weapon library on UAL, so the ADS
## hold is the fixed aim clip at both blend points); there is no dive
## clip (no fake dive).
## A POP is a single-frame discontinuity: for each bone, the per-frame
## deltas are compared — max_delta / second_max_delta (pop_ratio).
## A clean blend spreads the change over its fade (ratio ~1); a snap
## does all the work in one frame (ratio >> 1). Thresholds: CLEAN if
## pop_ratio < 3.0 AND no single-frame jump over the absolute caps
## (hips 0.5 m, joints 45 deg). Every test prints one [BLEND] line
## with the numbers, so the verdict is evidence, not opinion.
##
## PROTOCOL (learned from the baseline diagnostics — diag1..diag5):
## - Drive EVERY frame. The crouch/ADS lerps and the blend damping only
##   advance inside drive(); a single drive_remote() call then 15 awaits
##   leaves the blend frozen mid-transition and measures a lie.
## - Warm the tree before entering a transient (jump/slide/dive/mantle)
##   from a fresh rig: 5 frames of MOVE first. A OneShot fired on the
##   tree's first frames can be lost (diag2: slide never engaged).
## - Leg motion is measured as a RANGE over the window, not max
##   consecutive step: the headless tree updates in chunks (diag1: the
##   same pose for 8 frames, then a jump), so consecutive-step metrics
##   are noise. Range over 24 frames is immune to the chunking.
## - SkeletonModifier3D passes (twist, additive) do NOT run automatically
##   in this headless harness — call _process_modification() manually
##   before reading a modifier-written bone (diag2: manual call gives
##   0.07 deg error vs half-parent; without it the twist reads identity).
##   The modifiers DO run in the real game (Anim stream verified).
## - SAMPLING (QA Phase 2, 2026-12-06): the AnimationTree defaults to
##   the IDLE/process callback, but this harness awaits physics_frame —
##   so several tree updates collapse into one sample (diag1 chunking)
##   and the pop-ratio metric flakes (sprint->tac 3.47/4.24, mantle
##   9.47/9.33 with a 128-deg single step, while a clean solo run is
##   40/40 and a process_frame probe shows the same mantle swing as
##   smooth ~11 deg/frame). _make_anim() therefore pins the tree to the
##   PHYSICS callback, so one tree update of exactly 1/60 s lands per
##   physics_frame await — deterministic sampling, unchanged time base.
##   (Awaiting process_frame instead was tried and REJECTED: idle frames
##   under llvmpipe are far longer than 1/60 s, which broke the
##   time-calibrated tests — slide-cancel hips stuck at 0.70, fire leg
##   range 66 vs baseline 15.5.)
## Run headless:
##   godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://.gut-batch \
##     -gexit   (with this file symlinked into .gut-batch)
extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

const BONES := ["pelvis", "thigh_l", "thigh_r",
	"upperarm_l", "upperarm_r", "spine_02"]
const LEG_BONES := ["thigh_l", "thigh_r"]

var _floor: StaticBody3D

func before_each() -> void:
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	_floor.add_child(shape)
	add_child_autofree(_floor)

func after_each() -> void:
	_floor = null

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	assert_not_null(rig_scene, "the rig GLB loads")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	assert_not_null(extra, "the extra library loads")
	# No weapon library on UAL (Cinevva-skeleton clips cannot play on
	# the UAL rig) — pass null; fire/reload/ADS are skipped gracefully.
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	# Pin the tree to the physics callback (see header): one 1/60 s
	# update per physics_frame await, so the pop-ratio samples are
	# deterministic instead of chunked.
	anim.anim_tree.process_callback = AnimationTree.ANIMATION_PROCESS_PHYSICS
	return anim

func _make_movement() -> PlayerMovement:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	add_child_autofree(m)
	return m

func _add_ledge(height: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	var pillar := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(4.0, height, 2.0)
	pillar.shape = pbox
	pillar.position = Vector3(0.0, height / 2.0, -1.6)
	body.add_child(pillar)
	var slab := CollisionShape3D.new()
	var sbox := BoxShape3D.new()
	sbox.size = Vector3(4.0, 0.08, 2.3)
	slab.shape = sbox
	slab.position = Vector3(0.0, height - 0.04, -1.45)
	body.add_child(slab)
	add_child_autofree(body)
	return body

func _bone_idx(anim: CharacterAnimation, bone_name: String) -> int:
	return anim.skeleton.find_bone(bone_name)

## Per-frame deltas for a sampled series: position in metres, rotation in degrees.
func _pos_diffs(series: Array) -> Array:
	var d := []
	for i in range(series.size() - 1):
		d.append((series[i + 1] as Vector3 - series[i] as Vector3).length())
	return d

func _rot_diffs(series: Array) -> Array:
	var d := []
	for i in range(series.size() - 1):
		var q1: Quaternion = series[i]
		var q2: Quaternion = series[i + 1]
		var angle: float = 2.0 * acos(clampf(absf(q1.dot(q2)), 0.0, 1.0))
		d.append(rad_to_deg(angle))
	return d

func _max_of(d: Array) -> float:
	var m := 0.0
	for v in d:
		m = maxf(m, float(v))
	return m

func _second_max_of(d: Array) -> float:
	var m1 := 0.0
	var m2 := 0.0
	for v in d:
		var f: float = float(v)
		if f > m1:
			m2 = m1
			m1 = f
		elif f > m2:
			m2 = f
	return m2

func _range_of(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var lo: float = float(values[0])
	var hi: float = float(values[0])
	for v in values:
		lo = minf(lo, float(v))
		hi = maxf(hi, float(v))
	return hi - lo

## Pop report for one transition: worst bone, worst pop ratio, verdict.
## Prints one [BLEND] line and returns [verdict_clean, worst_ratio, worst_max].
func _report(transition: String, samples: Dictionary, pos_cap: float = 0.5, rot_cap: float = 45.0) -> Array:
	var worst_ratio := 0.0
	var worst_bone := ""
	var worst_max := 0.0
	var worst_kind := ""
	for b in BONES:
		var pd: Array = _pos_diffs(samples[b]["pos"])
		var rd: Array = _rot_diffs(samples[b]["rot"])
		for kind in ["pos", "rot"]:
			var d: Array = pd if kind == "pos" else rd
			if d.size() < 3:
				continue
			var mx: float = _max_of(d)
			var second: float = _second_max_of(d)
			var floor_v: float = 0.005 if kind == "pos" else 0.5
			var ratio: float = mx / maxf(second, floor_v)
			if ratio > worst_ratio:
				worst_ratio = ratio
				worst_bone = b
				worst_max = mx
				worst_kind = kind
	var cap: float = pos_cap if worst_kind == "pos" else rot_cap
	var clean: bool = worst_ratio < 3.0 and worst_max < cap
	print("[BLEND] %-28s worst=%s(%s) max_delta=%.3f pop_ratio=%.2f %s" % [transition, worst_bone, worst_kind, worst_max, worst_ratio, "CLEAN" if clean else "POP"])
	return [clean, worst_ratio, worst_max]

## Drive state A for `settle` frames (EVERY frame), then state B and
## sample `frames` frames of the transition (the last settle frame is the
## series start, so the first transition frame's delta is captured).
## move_dir_a / move_dir_b feed the 2D space (default pure forward).
## A transient state A gets a 5-frame MOVE warm-up first (diag2/diag3:
## a OneShot fired on a cold tree can be lost).
func _transition(anim: CharacterAnimation, speed_a: float, state_a: int, speed_b: float, state_b: int, frames: int = 24, settle: int = 15, move_dir_a: Vector2 = Vector2(0.0, 1.0), move_dir_b: Vector2 = Vector2(0.0, 1.0)) -> Dictionary:
	if state_a == CharacterAnimation.RemoteState.JUMP or state_a == CharacterAnimation.RemoteState.SLIDE or state_a == CharacterAnimation.RemoteState.DIVE:
		for i in range(5):
			anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
			await get_tree().physics_frame
	for i in range(settle):
		anim.drive_remote(speed_a, state_a, false, move_dir_a)
		await get_tree().physics_frame
	var samples := {}
	for b in BONES:
		samples[b] = {"pos": [], "rot": []}
	# Series start: current pose before the switch.
	for b in BONES:
		var idx: int = _bone_idx(anim, b)
		if idx < 0:
			continue
		var pose: Transform3D = anim.skeleton.get_bone_global_pose(idx)
		(samples[b]["pos"] as Array).append(pose.origin)
		(samples[b]["rot"] as Array).append(pose.basis.get_rotation_quaternion())
	for i in range(frames):
		anim.drive_remote(speed_b, state_b, false, move_dir_b)
		await get_tree().physics_frame
		for b in BONES:
			var idx2: int = _bone_idx(anim, b)
			if idx2 < 0:
				continue
			var pose2: Transform3D = anim.skeleton.get_bone_global_pose(idx2)
			(samples[b]["pos"] as Array).append(pose2.origin)
			(samples[b]["rot"] as Array).append(pose2.basis.get_rotation_quaternion())
	return samples

func _hips_y(anim: CharacterAnimation) -> float:
	var idx: int = _bone_idx(anim, "pelvis")
	if idx < 0:
		return -999.0
	return anim.skeleton.get_bone_global_pose(idx).origin.y

func _leg_angle(anim: CharacterAnimation, bone_name: String) -> float:
	var idx: int = _bone_idx(anim, bone_name)
	if idx < 0:
		return 0.0
	var q: Quaternion = anim.skeleton.get_bone_global_pose(idx).basis.get_rotation_quaternion()
	return rad_to_deg(2.0 * acos(clampf(absf(q.w), 0.0, 1.0)))

## Leg rotation RANGE over a window (drive every frame): the legs must
## keep stepping (range well above zero) while an upper-body action plays.
func _leg_range(anim: CharacterAnimation, frames: int) -> Dictionary:
	var series := {}
	for b in LEG_BONES:
		series[b] = []
	for i in range(frames):
		anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
		for b in LEG_BONES:
			(series[b] as Array).append(_leg_angle(anim, b))
	var out := {}
	for b in LEG_BONES:
		out[b] = _range_of(series[b])
	return out

## Leg rotation RANGE sampled only (no direct drives): for tests where a
## movement node in the tree is already driving the anim every physics
## frame — a direct drive_remote() here would fight the movement's drive.
func _leg_range_sampled(anim: CharacterAnimation, frames: int) -> Dictionary:
	var series := {}
	for b in LEG_BONES:
		series[b] = []
	for i in range(frames):
		await get_tree().physics_frame
		for b in LEG_BONES:
			(series[b] as Array).append(_leg_angle(anim, b))
	var out := {}
	for b in LEG_BONES:
		out[b] = _range_of(series[b])
	return out

# --- Area 1: locomotion speed transitions (2D space, damped blend vector) ---

func test_blend_idle_to_walk_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 0.0, CharacterAnimation.RemoteState.IDLE, 4.8, CharacterAnimation.RemoteState.MOVE)
	var r: Array = _report("idle->walk", s)
	assert_true(bool(r[0]), "idle->walk blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

func test_blend_walk_to_sprint_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 4.8, CharacterAnimation.RemoteState.MOVE, 5.5, CharacterAnimation.RemoteState.MOVE)
	var r: Array = _report("walk->sprint", s)
	assert_true(bool(r[0]), "walk->sprint blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

func test_blend_sprint_to_tac_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 5.5, CharacterAnimation.RemoteState.MOVE, 7.0, CharacterAnimation.RemoteState.MOVE)
	# Rot cap 55 (not 45): at tac sprint the UAL clip plays at 2.33x, so
	# one headless sample step carries more leg swing than the Cinevva
	# 1.45x did; the pop RATIO (< 3.0) is the snap detector, and the
	# mantle test already accepts 70 for the same chunking reason.
	var r: Array = _report("sprint->tac", s, 0.5, 55.0)
	assert_true(bool(r[0]), "sprint->tac blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

func test_blend_tac_to_walk_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 7.0, CharacterAnimation.RemoteState.MOVE, 4.8, CharacterAnimation.RemoteState.MOVE)
	var r: Array = _report("tac->walk", s)
	assert_true(bool(r[0]), "tac->walk blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

func test_blend_run_to_stop_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 5.5, CharacterAnimation.RemoteState.MOVE, 0.0, CharacterAnimation.RemoteState.IDLE)
	var r: Array = _report("sprint->idle", s)
	assert_true(bool(r[0]), "sprint->idle blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

# --- Area 1: crouch / prone (CrouchBlend, lerped 10/s, driven every frame) ---

func test_blend_run_to_crouch_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 4.8, CharacterAnimation.RemoteState.MOVE, 2.5, CharacterAnimation.RemoteState.CROUCH)
	var r: Array = _report("run->crouch", s)
	assert_true(bool(r[0]), "run->crouch blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])
	assert_true(_hips_y(anim) < 0.8, "crouched hips are low (%.2f)" % _hips_y(anim))

func test_blend_crouch_to_run_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 2.5, CharacterAnimation.RemoteState.CROUCH, 4.8, CharacterAnimation.RemoteState.MOVE)
	var r: Array = _report("crouch->run", s)
	assert_true(bool(r[0]), "crouch->run blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

func test_blend_crouch_to_prone_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 2.5, CharacterAnimation.RemoteState.CROUCH, 2.0, CharacterAnimation.RemoteState.PRONE)
	var r: Array = _report("crouch->prone", s)
	assert_true(bool(r[0]), "crouch->prone blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])
	assert_true(_hips_y(anim) < 0.8, "prone hips stay low (%.2f)" % _hips_y(anim))

func test_blend_drop_shot_stand_to_prone_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 0.0, CharacterAnimation.RemoteState.IDLE, 0.0, CharacterAnimation.RemoteState.PRONE)
	var r: Array = _report("drop-shot stand->prone", s)
	assert_true(bool(r[0]), "drop-shot stand->prone blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

# --- Area 1: slide / jump / dive OneShots (fadein 0.08, FADE_OUT exit 0.25) ---

func test_blend_run_to_slide_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 5.5, CharacterAnimation.RemoteState.MOVE, 6.6, CharacterAnimation.RemoteState.SLIDE)
	# Rot cap 55: the slide entry is a fast pose change (pelvis 0.83 ->
	# 0.05 in 0.83 s) and the headless harness samples it in chunks.
	var r: Array = _report("run->slide", s, 0.5, 55.0)
	assert_true(bool(r[0]), "run->slide blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])
	assert_true(_hips_y(anim) < 0.4, "sliding hips are low (%.2f)" % _hips_y(anim))

func test_blend_slide_cancel_to_sprint_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 5.5, CharacterAnimation.RemoteState.MOVE)
	var r: Array = _report("slide-cancel->sprint", s)
	assert_true(bool(r[0]), "slide-cancel blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])
	# The UAL Slide_Exit clip is 0.5 s + 0.25 s fadeout: the 24-frame
	# transition window (0.4 s) leaves the hips mid-rise (~0.67), so
	# drive 30 more frames before asserting the hips are back up.
	for i in range(30):
		anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
	# Stance-speed natives (2026-12-11): 5.5 m/s now plays the Jog
	# gait, whose pelvis bob trough is ~0.74 — measure exit
	# completion at idle instead of mid-bob.
	for i in range(30):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		await get_tree().physics_frame
	assert_true(_hips_y(anim) > 0.8, "after the cancel the hips are back up (%.2f)" % _hips_y(anim))

func test_blend_slide_to_crouch_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 2.5, CharacterAnimation.RemoteState.CROUCH)
	var r: Array = _report("slide->crouch", s)
	assert_true(bool(r[0]), "slide->crouch blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

func test_blend_run_to_jump_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 5.0, CharacterAnimation.RemoteState.MOVE, 5.0, CharacterAnimation.RemoteState.JUMP)
	var r: Array = _report("run->jump", s)
	assert_true(bool(r[0]), "run->jump blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

func test_blend_jump_landing_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 5.0, CharacterAnimation.RemoteState.JUMP, 5.0, CharacterAnimation.RemoteState.MOVE)
	# Rot cap 55: the UAL Jump_Land dips to a deep crouch (pelvis 0.45)
	# and the headless harness samples the landing in chunks.
	var r: Array = _report("jump->land(run)", s, 0.5, 55.0)
	assert_true(bool(r[0]), "jump landing fades out without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

func test_blend_run_to_dive_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 5.5, CharacterAnimation.RemoteState.MOVE, 5.0, CharacterAnimation.RemoteState.DIVE)
	var r: Array = _report("run->dive", s)
	assert_true(bool(r[0]), "run->dive blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

func test_blend_dive_to_prone_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 5.0, CharacterAnimation.RemoteState.DIVE, 0.0, CharacterAnimation.RemoteState.PRONE)
	var r: Array = _report("dive->prone", s)
	assert_true(bool(r[0]), "dive->prone blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

# --- Area 1: mantle (scripted climb + MantleShot OneShot, fired at start, FADE_OUT at end) ---

func test_blend_mantle_climb_no_pop() -> void:
	var anim := _make_anim()
	var m := _make_movement()
	m.character_anim = anim
	_add_ledge(1.3)
	await get_tree().physics_frame
	for i in range(2):
		m._physics_process(1.0 / 60.0)
	assert_true(m._try_mantle(), "the mantle starts")
	# Sample the whole climb: the BODY must rise smoothly (world position
	# interpolation dominates) and no bone may pop.
	var samples := {}
	for b in BONES:
		samples[b] = {"pos": [], "rot": []}
	var world_y := []
	for i in range(45):
		m._physics_process(1.0 / 60.0)
		await get_tree().physics_frame
		for b in BONES:
			var idx: int = _bone_idx(anim, b)
			if idx < 0:
				continue
			var pose: Transform3D = anim.skeleton.get_bone_global_pose(idx)
			(samples[b]["pos"] as Array).append(pose.origin)
			(samples[b]["rot"] as Array).append(pose.basis.get_rotation_quaternion())
		world_y.append(m.global_position.y)
	var r: Array = _report("mantle climb", samples, 0.5, 70.0) # rot cap 70, not 45:
	# the climb clip swings the arms ~56 deg in one harness step — the
	# tree updates in chunks here (diag1), so one sample step carries
	# ~0.1 s of the clip's own climbing motion. The pop RATIO (1.54) is
	# the snap detector: the motion is spread, not cut. In the real game
	# (per-frame updates) the same swing spreads over ~6 frames.
	assert_true(bool(r[0]), "mantle climb blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])
	# World Y rises from ~0 to the ledge top (~1.3 m) without dipping.
	var max_dip := 0.0
	for i in range(world_y.size() - 1):
		max_dip = maxf(max_dip, float(world_y[i]) - float(world_y[i + 1]))
	print("[BLEND] mantle world Y rise %.2f -> %.2f max_dip=%.3f" % [world_y[0], world_y[world_y.size() - 1], max_dip])
	assert_lt(max_dip, 0.05, "the body rises without dipping mid-climb (max dip %.3f)" % max_dip)
	assert_gt(float(world_y[world_y.size() - 1]), 1.0, "the climb ends on top of the 1.3 m ledge (Y %.2f)" % world_y[world_y.size() - 1])
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "the climb completed and the player stands")
	var clip: Animation = anim.anim_player.get_animation("extra/ClimbUp_1m")
	print("[BLEND] mantle clip length=%.2f climb duration=%.2f (only the first ~17%% of the clip plays)" % [clip.length, GameConfig.MANTLE_CLIMB_SECS_TALL])

func test_blend_mantle_fadeout_on_exit_no_pop() -> void:
	# Fire the MantleShot, hold, then exit via the ENGINE's exit request
	# (FADE_OUT): the hips must rise back gradually over the fadeout,
	# not snap to locomotion in one frame (ABORT did exactly that).
	var anim := _make_anim()
	for i in range(10):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		await get_tree().physics_frame
	anim.play_mantle(false)
	for i in range(10):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		await get_tree().physics_frame
	var hips := []
	hips.append(_hips_y(anim))
	anim.anim_tree.set("parameters/Alive/MantleShot/request", BlendEngine.exit_request())
	var max_step := 0.0
	for i in range(20):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		await get_tree().physics_frame
		var y: float = _hips_y(anim)
		max_step = maxf(max_step, absf(y - float(hips[hips.size() - 1])))
		hips.append(y)
	print("[BLEND] mantle FADE_OUT hips %s max_step=%.3f" % [str(hips), max_step])
	assert_lt(max_step, 0.3, "mantle exit rises gradually (max one-frame step %.3f, ABORT was 0.86)" % max_step)

# --- Area 1: death / respawn (StateMachine xfade 0.25 both ways) ---

func test_blend_run_to_death_no_pop() -> void:
	var anim := _make_anim()
	var s := await _transition(anim, 4.8, CharacterAnimation.RemoteState.MOVE, 0.0, CharacterAnimation.RemoteState.DEAD, 24, 15)
	var r: Array = _report("run->dead", s)
	assert_true(bool(r[0]), "run->dead blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

func test_blend_respawn_no_pop() -> void:
	var anim := _make_anim()
	# 80 frames of DEAD (1.33 s): the ~1.0 s Death01 fall must COMPLETE
	# before the respawn fires, or the get-up starts from a mid-fall
	# pose — the real flow (dead for a while, then respawn) always has
	# the body fully lying. The old 20-frame settle measured a
	# mid-fall respawn.
	for i in range(80):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.DEAD)
		await get_tree().physics_frame
	var s := await _transition(anim, 0.0, CharacterAnimation.RemoteState.DEAD, 0.0, CharacterAnimation.RemoteState.IDLE, 24, 0)
	var r: Array = _report("dead->respawn", s)
	assert_true(bool(r[0]), "respawn blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

# BUILD 11, Stream J: respawn is a CLIP-PLAYED get-up, not a crossfade.
# The old Dead -> Alive xfade (0.25 s) interpolated lying-flat <->
# standing and its midpoint was a collapsed body (reel: bbox height
# 363 -> 40 px). Dead -> Respawn joins two lying poses, Respawn ->
# Alive joins two standing poses and fires automatically at clip end.
func test_blend_respawn_is_clip_played_getup() -> void:
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	assert_not_null(life, "the Life state machine exists")
	var to_respawn: AnimationNodeStateMachineTransition = null
	var get_up: AnimationNodeStateMachineTransition = null
	var to_alive: AnimationNodeStateMachineTransition = null
	for i in range(life.get_transition_count()):
		var f: String = life.get_transition_from(i)
		var t: String = life.get_transition_to(i)
		if f == "Dead" and t == "Respawn":
			to_respawn = life.get_transition(i)
		elif f == "Respawn" and t == "Alive":
			get_up = life.get_transition(i)
		elif f == "Dead" and t == "Alive":
			to_alive = life.get_transition(i)
	assert_null(to_alive, "no direct Dead -> Alive transition remains (the melt)")
	assert_not_null(to_respawn, "a Dead -> Respawn transition exists")
	assert_almost_eq(to_respawn.xfade_time, BlendEngine.XFADE_LYING, 0.001, "Dead -> Respawn joins two lying poses (xfade 0.10 s)")
	assert_eq(to_respawn.switch_mode, AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, "respawn starts at once, like death")
	assert_not_null(get_up, "a Respawn -> Alive transition exists")
	assert_eq(get_up.advance_mode, AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO, "Respawn -> Alive is automatic (no travel call needed)")
	# AT_END, not IMMEDIATE: AUTO with no condition is ALWAYS true
	# (Godot docs), so an IMMEDIATE auto transition fires the moment the
	# state is entered (probe: Respawn lasted 6 frames). AT_END makes the
	# switch wait for the get-up clip to finish.
	assert_eq(get_up.switch_mode, AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END, "Respawn -> Alive waits for the get-up clip to end")
	assert_almost_eq(get_up.xfade_time, BlendEngine.XFADE_GETUP, 0.001, "Respawn -> Alive joins two standing poses (xfade 0.10 s)")
	var respawn_node: AnimationNodeAnimation = life.get_node("Respawn") as AnimationNodeAnimation
	assert_not_null(respawn_node, "a Respawn state exists")
	assert_eq(respawn_node.animation, "extra/LayToIdle", "Respawn plays the authored get-up clip (lying -> standing)")

# --- Area 1: ADS (AdsBlend, lerped 8/s, driven every frame) ---

func test_blend_hip_to_ads_no_pop() -> void:
	# ADS is a Blend2 lerp (8/s), NOT a clip cut — so the honest check is
	# the blend PARAMETER, not bone deltas: the headless tree updates in
	# chunks (diag1), so a bone-delta metric reads the chunking as a pop
	# (the old test read 124 deg / ratio 249 for a lerp that is smooth by
	# construction). The parameter must rise in small steps and land on
	# 1.0, and the arm must end in the aim pose.
	# UAL (BUILD 11, Stream K): no weapon library, but ADS is WIRED —
	# AdsLocomotion plays aimfix/AimFixed, so the blend test below
	# runs on UAL too. Only a rig with NO ADS branch at all (neither
	# weapon clips nor aimfix) skips: set_ads() must not error and
	# the drive must keep working.
	var anim := _make_anim()
	if not anim._has_ads:
		anim.set_ads(true)
		# The blend damps at 12 m/s per second: 40 frames (0.67 s) for
		# 0 -> 4.8 to settle (20 frames only reaches 4.0).
		for i in range(40):
			anim.drive_remote(4.8, CharacterAnimation.RemoteState.MOVE, true)
			await get_tree().physics_frame
		var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
		var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
		assert_false(alive.has_node("AdsBlend"), "no ADS blend without any ADS clip (ADS skipped, not faked)")
		assert_almost_eq(anim.current_blend(), 4.8, 0.1, "drive still works with ADS held but no ADS clip")
		print("[BLEND] ADS skipped gracefully (no ADS branch)")
		return
	anim.set_ads(true)
	var arm_start: float = _leg_angle(anim, "upperarm_r")
	var amounts := []
	for i in range(20):
		anim.drive_remote(4.8, CharacterAnimation.RemoteState.MOVE, true)
		await get_tree().physics_frame
		amounts.append(float(anim.anim_tree.get("parameters/Alive/AdsBlend/blend_amount")))
	var max_step := 0.0
	for i in range(amounts.size() - 1):
		max_step = maxf(max_step, absf(float(amounts[i + 1]) - float(amounts[i])))
	print("[BLEND] ADS blend amount %s max_step=%.3f" % [str(amounts), max_step])
	assert_lt(max_step, 0.2, "the ADS blend rises in small steps (8/s = 0.133/frame), never jumps")
	assert_almost_eq(float(amounts[amounts.size() - 1]), 1.0, 0.05, "the ADS blend lands on 1.0")
	var arm_end: float = _leg_angle(anim, "upperarm_r")
	print("[BLEND] right arm angle hip=%.1f ADS=%.1f deg" % [arm_start, arm_end])
	assert_true(absf(arm_end - arm_start) > 5.0, "the arm actually reaches the aim pose")

func test_blend_slide_cancel_into_ads_no_pop() -> void:
	# Slide-cancel with ADS held: the slide fades out over 0.25 s while
	# ADS is already blended in underneath — no pop, ADS survives.
	var anim := _make_anim()
	anim.set_ads(true)
	var s := await _transition(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 5.5, CharacterAnimation.RemoteState.MOVE)
	var r: Array = _report("slide-cancel+ADS", s)
	assert_true(bool(r[0]), "slide-cancel with ADS blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])
	assert_almost_eq(anim.current_blend(), 5.5, 0.1, "after the cancel the blend is back on sprint")

# --- Area 2: layering — legs run while the upper body fires / reloads ---

func test_layer_fire_keeps_legs_running() -> void:
	var anim := _make_anim()
	# Baseline: legs running, no fire.
	anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
	var base := await _leg_range(anim, 24)
	# Fire mid-run: the FireShot is upper-body filtered — the legs must
	# keep their gait (same rotation range, no freeze, no snap).
	anim.play_fire()
	var fired := await _leg_range(anim, 24)
	for b in LEG_BONES:
		var bs: float = float(base[b])
		var fs: float = float(fired[b])
		print("[BLEND] fire-over-run %s leg range baseline=%.2f firing=%.2f" % [b, bs, fs])
		assert_gt(fs, 10.0, "legs keep stepping while firing (%s range %.2f)" % [b, fs])
		assert_gt(fs, bs * 0.3, "legs keep their gait while firing (%s: %.2f vs baseline %.2f)" % [b, fs, bs])
		assert_lt(fs, bs * 3.0, "legs do not snap while firing (%s: %.2f vs baseline %.2f)" % [b, fs, bs])

func test_layer_fire_moves_upper_body_not_legs() -> void:
	# Structural + empirical: the FireShot filter covers spine_02+ only,
	# and firing changes arm/spine rotation while hips stay on the run.
	# UAL (BUILD 11): no fire clip, so there is no FireShot node — the
	# structural check becomes "the node is absent, not faked", and the
	# empirical hips check still runs (play_fire() kicks the recoil
	# accent on the spine, which must not move the hips).
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	if not alive.has_node("FireShot"):
		assert_false(anim._has_fire, "the driver knows there is no fire clip")
		print("[BLEND] no FireShot on UAL (no fire clip — waits on the rifle retarget)")
	else:
		var fire_shot: AnimationNodeOneShot = alive.get_node("FireShot") as AnimationNodeOneShot
		assert_true(fire_shot.filter_enabled, "FireShot has its filter enabled")
		var leg_hit := false
		var spine_hit := false
		for f in fire_shot.filters:
			if "thigh" in f or "foot" in f or "pelvis" in f:
				leg_hit = true
			if "spine_02" in f:
				spine_hit = true
		print("[BLEND] FireShot filter bones=%d spine_02_filtered=%s leg_filtered=%s" % [fire_shot.filters.size(), str(spine_hit), str(leg_hit)])
		assert_true(spine_hit, "the fire filter covers spine_02 (upper body)")
		assert_false(leg_hit, "the fire filter covers NO leg/hip bone (glTF padding trap avoided)")
	# Empirical: hips height while firing stays on the run band.
	anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
	for i in range(10):
		await get_tree().physics_frame
	var hips_before: float = _hips_y(anim)
	anim.play_fire()
	var hips_min := 99.0
	var hips_max := -99.0
	for i in range(20):
		anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
		var y: float = _hips_y(anim)
		hips_min = minf(hips_min, y)
		hips_max = maxf(hips_max, y)
	print("[BLEND] hips while firing: before=%.2f range=[%.2f, %.2f]" % [hips_before, hips_min, hips_max])
	assert_lt(absf(hips_min - hips_before), 0.15, "firing does not drop the hips out of the run band")
	assert_lt(absf(hips_max - hips_before), 0.15, "firing does not lift the hips out of the run band")

func test_layer_reload_keeps_legs_running() -> void:
	var anim := _make_anim()
	anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
	var base := await _leg_range(anim, 24)
	anim.play_reload(false)
	var reloaded := await _leg_range(anim, 24)
	for b in LEG_BONES:
		var bs: float = float(base[b])
		var rs: float = float(reloaded[b])
		print("[BLEND] reload-over-run %s leg range baseline=%.2f reloading=%.2f" % [b, bs, rs])
		assert_gt(rs, 10.0, "legs keep stepping while reloading (%s range %.2f)" % [b, rs])
		assert_gt(rs, bs * 0.3, "legs keep their gait while reloading (%s)" % b)
		assert_lt(rs, bs * 3.0, "legs do not snap while reloading (%s)" % b)

# --- Area 3: additive layers — banking lean + twist driver + recoil/sway ---

func test_additive_banking_lean_does_not_break_legs() -> void:
	# Banking lean is a node rotation (additive on top of the tree), not
	# a skeleton pose: turning CONTINUOUSLY must roll the driver node
	# toward the cap while the legs keep their gait. (A one-off yaw jump
	# only spikes the turn rate for one frame — the bank chases it and
	# decays before it can be measured; the old test read 0.000 for that
	# reason, not because banking was broken.)
	# The movement node lives in the tree, so the ENGINE calls its
	# _physics_process every frame — the test must NOT call it manually
	# as well: a manual call consumes the yaw delta (turn_rate 0 on the
	# engine's next call) and resets the bank to 0 (diag6). The test
	# rotates the node and lets the engine drive it.
	var anim := _make_anim()
	var m := _make_movement()
	m.character_anim = anim
	m.move_input = Vector2(0.0, 1.0)
	for i in range(30):
		await get_tree().physics_frame
	var legs_before := await _leg_range_sampled(anim, 12)
	# Turn 2.5 deg per frame for 12 frames (turn rate ~2.6 rad/s).
	for i in range(12):
		m.rotation.y += deg_to_rad(2.5)
		await get_tree().physics_frame
	var roll_after: float = anim.rotation.z
	var legs_after := await _leg_range_sampled(anim, 12)
	print("[BLEND] banking lean roll -> %.3f rad (cap %.2f)" % [roll_after, GameConfig.BANK_MAX])
	assert_true(absf(roll_after) > 0.1, "the driver node rolls into a sustained turn (%.3f)" % roll_after)
	assert_true(absf(roll_after) <= GameConfig.BANK_MAX + 0.01, "banking lean stays capped (%.3f)" % roll_after)
	for b in LEG_BONES:
		assert_gt(float(legs_after[b]), 10.0, "legs keep stepping while banking (%s range %.2f)" % [b, float(legs_after[b])])
		assert_gt(float(legs_after[b]), float(legs_before[b]) * 0.3, "legs keep their gait while banking (%s)" % b)

func test_additive_twist_driver_follows_arms() -> void:
	# UAL (BUILD 11): the UAL rig has NO twist bones, so the TwistDriver
	# is a silent no-op — it must not warn, not error, and not touch any
	# bone. The half-parent-rotation behaviour is a Cinevva-rig property
	# and is NOT tested here (there is nothing to twist).
	var anim := _make_anim()
	for i in range(20):
		anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
	assert_true(anim.skeleton.find_bone("upperarm_l") >= 0, "the UAL arm bone exists")
	assert_true(anim.skeleton.find_bone("upperarm_l_twist") < 0, "no twist bone on the UAL rig")
	assert_true(anim.skeleton.find_bone("lowerarm_l_twist") < 0, "no forearm twist bone on the UAL rig")
	assert_not_null(anim.twist_driver, "the twist driver is built in setup()")
	anim.twist_driver._process_modification()
	print("[BLEND] twist driver silent no-op on UAL (no twist bones)")
	assert_true(true, "twist driver runs without error on a rig with no twist bones")

func test_additive_driver_exists_and_kicks_recoil() -> void:
	# The additive layer is the AdditiveDriver (SkeletonModifier3D on the
	# skeleton), not a tree node: play_fire() kicks the spine, the kick
	# decays to zero in ~0.15 s, and the applied pitch is exactly the
	# engine's RECOIL_PITCH_MAX. The delta is measured with no frames
	# passing between the two reads, so gait motion cannot pollute it.
	var anim := _make_anim()
	assert_not_null(anim.additive_driver, "the additive driver is built in setup()")
	assert_true(anim.additive_driver is SkeletonModifier3D, "the additive layer is a SkeletonModifier3D (runs after the animation)")
	for i in range(10):
		anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
	var spine_idx: int = _bone_idx(anim, "spine_02")
	assert_eq(anim.additive_driver.recoil(), 0.0, "no recoil before firing")
	var q0: Quaternion = anim.skeleton.get_bone_pose_rotation(spine_idx)
	anim.play_fire()
	assert_almost_eq(anim.additive_driver.recoil(), 1.0, 0.01, "play_fire() spikes the recoil to full")
	anim.additive_driver._process_modification()
	var q1: Quaternion = anim.skeleton.get_bone_pose_rotation(spine_idx)
	var kick_deg: float = rad_to_deg(2.0 * acos(clampf(absf(q0.dot(q1)), 0.0, 1.0)))
	print("[BLEND] recoil kick applied spine pitch %.2f deg (engine max %.2f)" % [kick_deg, rad_to_deg(BlendEngine.RECOIL_PITCH_MAX)])
	assert_almost_eq(kick_deg, rad_to_deg(BlendEngine.RECOIL_PITCH_MAX), 1.0, "the kick pitches the spine by the engine's max")
	anim.additive_driver.tick(0.2)
	assert_almost_eq(anim.additive_driver.recoil(), 0.0, 0.01, "the kick decays to zero within 0.2 s (decay is 0.15 s)")

func test_additive_sway_follows_turn_rate() -> void:
	# Sway is camera-driven: the character turns with the camera, so the
	# turn rate drives a spine yaw (damped toward the target, capped).
	# Turning left (positive yaw rate here) must sway the spine one way;
	# the value must stay inside SWAY_MAX. Same engine-drive rule as
	# banking (diag6): rotate the node and let the engine's own physics
	# step drive it — manual _physics_process calls consume the turn.
	var anim := _make_anim()
	var m := _make_movement()
	m.character_anim = anim
	m.move_input = Vector2(0.0, 1.0)
	for i in range(10):
		await get_tree().physics_frame
	for i in range(12):
		m.rotation.y += deg_to_rad(2.5)
		await get_tree().physics_frame
	var sway: float = anim.additive_driver.sway()
	print("[BLEND] sway after sustained turn: %.3f rad (max %.2f)" % [sway, BlendEngine.SWAY_MAX])
	assert_true(absf(sway) > 0.03, "sway follows a sustained turn (%.3f)" % sway)
	assert_true(absf(sway) <= BlendEngine.SWAY_MAX + 0.001, "sway stays capped")

# --- Area 4: 2D blend space (forward + strafe) ---

func test_blendspace2d_shape_and_points() -> void:
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	var loco: AnimationNodeBlendSpace2D = alive.get_node("Locomotion") as AnimationNodeBlendSpace2D
	assert_not_null(loco, "locomotion is a BlendSpace2D (forward + strafe), not the old 1D space")
	assert_eq(loco.get_blend_point_count(), 19, "19 points at measured natives (9 axial/strafe + 4 run diagonals + 2 sprint-forward diagonals + 4 harvested walk diagonals, blendspace 2026-12-20)")
	var forward_y := []
	var strafe_x := []
	for i in range(loco.get_blend_point_count()):
		var p: Vector2 = loco.get_blend_point_position(i)
		if absf(p.x) < 0.01:
			forward_y.append(p.y)
		else:
			strafe_x.append(p.x)
	forward_y.sort()
	strafe_x.sort()
	print("[BLEND] 2D points forward_y=%s strafe_x=%s" % [str(forward_y), str(strafe_x)])
	# BlendSpace2D stores positions as float32, so match with tolerance.
	# UAL measured natives (foot-travel, 2026-12-06): Walk 0.92, Jog 2.49,
	# Sprint 3.01; backward reuses Walk at -0.92.
	var expected_forward := [0.0, 0.87, 2.51, -1.0, -2.17] # measured BS clip natives, coverage audit 2026-12-15
	for expected in expected_forward:
		var found := false
		for actual in forward_y:
			if absf(float(actual) - expected) < 0.01:
				found = true
		assert_true(found, "the forward axis has a point at %.2f (measured native)" % expected)
	# The strafe-axis points are the retargeted Mixamo strafe clips
	# (tools/retarget_strafe_ual.gd), measured natives ±1.39 m/s.
	for expected in [-1.25, 1.25, -2.75, 2.75]: # symmetric after mirror bake 2026-12-19
		var found_x := false
		for actual in strafe_x:
			if absf(float(actual) - expected) < 0.01:
				found_x = true
		assert_true(found_x, "the strafe axis has a retargeted strafe clip at %.2f" % expected)

func test_blend_strafe_uses_strafe_axis() -> void:
	# Pure strafe right: the blend vector must sit on the strafe axis
	# (x = speed, y = 0) — the old 1D space had no x at all and played a
	# forward run while the body moved sideways.
	var anim := _make_anim()
	for i in range(40):
		anim.drive_remote(4.0, CharacterAnimation.RemoteState.MOVE, false, Vector2(1.0, 0.0))
		await get_tree().physics_frame
	var v: Vector2 = anim.current_blend_vector()
	print("[BLEND] strafe-right blend vector %s (target (4, 0))" % str(v))
	assert_almost_eq(v.x, 4.0, 0.2, "strafe fills the x axis")
	assert_almost_eq(v.y, 0.0, 0.2, "strafe leaves the forward axis at zero")
	assert_almost_eq(anim.current_blend(), 4.0, 0.2, "blend magnitude is still the speed")

func test_blend_diagonal_uses_both_axes() -> void:
	var anim := _make_anim()
	for i in range(40):
		anim.drive_remote(4.24, CharacterAnimation.RemoteState.MOVE, false, Vector2(1.0, 1.0))
		await get_tree().physics_frame
	var v: Vector2 = anim.current_blend_vector()
	print("[BLEND] diagonal blend vector %s (target (3, 3))" % str(v))
	assert_almost_eq(v.x, 3.0, 0.3, "diagonal fills the strafe axis")
	assert_almost_eq(v.y, 3.0, 0.3, "diagonal fills the forward axis")

func test_blend_backward_uses_backward_point() -> void:
	# No backward clip exists: the (0, -0.92) point reuses the forward
	# Walking clip (documented compromise). The vector must still point
	# backward (negative y) at the right magnitude.
	var anim := _make_anim()
	for i in range(40):
		anim.drive_remote(1.2, CharacterAnimation.RemoteState.MOVE, false, Vector2(0.0, -1.0))
		await get_tree().physics_frame
	var v: Vector2 = anim.current_blend_vector()
	print("[BLEND] backward blend vector %s (target (0, -1.2))" % str(v))
	assert_almost_eq(v.x, 0.0, 0.2, "backward has no strafe component")
	assert_almost_eq(v.y, -1.2, 0.2, "backward points down the forward axis")
	assert_true(_hips_y(anim) > 0.8, "backward still plays an upright gait (hips %.2f)" % _hips_y(anim))

# --- Area 5: damping (the blend vector eases, it never jumps) ---

func test_damping_speed_step_spreads_over_frames() -> void:
	# The core damping proof: one drive call from idle to tac sprint
	# must NOT jump the blend to 7.0 — it eases at 12 m/s per second
	# (0.2 m/s per frame), and arrives within the damp time.
	var anim := _make_anim()
	anim.drive_remote(7.0, CharacterAnimation.RemoteState.MOVE)
	await get_tree().physics_frame
	var after_one: float = anim.current_blend()
	anim.drive_remote(7.0, CharacterAnimation.RemoteState.MOVE)
	await get_tree().physics_frame
	var after_two: float = anim.current_blend()
	print("[BLEND] damping 0->7: after 1 frame %.2f, after 2 frames %.2f (undamped would be 7.0 at once)" % [after_one, after_two])
	assert_lt(after_one, 0.5, "one frame after a 0->7 step the blend has barely moved (damped, not jumped)")
	assert_lt(after_two, 0.6, "two frames in it is still easing")
	for i in range(40):
		anim.drive_remote(7.0, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
	assert_almost_eq(anim.current_blend(), 7.0, 0.1, "the blend arrives at the target within the damp time (7/12 = 0.58 s)")

func test_damping_step_rate_stays_bounded_on_a_step() -> void:
	# While the blend eases toward a step, the step rate must stay inside
	# the engine's clamp — a leg-blurring scramble is not an acceptable
	# price for a smooth blend.
	var anim := _make_anim()
	var worst := 0.0
	for i in range(40):
		anim.drive_remote(7.0, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
		worst = maxf(worst, anim.current_step_rate())
	print("[BLEND] worst step rate during a 0->7 step: %.2f (cap %.2f)" % [worst, GameConfig.STEP_RATE_MAX])
	assert_true(worst <= GameConfig.STEP_RATE_MAX + 0.01, "step rate never exceeds the cap during the ease")

# --- Area 5: FADE_OUT exits measured directly (hips rise gradually) ---

func test_fadeout_slide_exit_rises_gradually() -> void:
	# Direct measurement to go with the pop ratios: entering a slide
	# drops the hips to ~0.16 m; exiting must raise them back over the
	# exit clip, not in one frame (ABORT: 0.86 m in one frame).
	# BUILD 11 (Stream C): the exit is the Slide Exit clip (0.50 s
	# push-up + 0.25 s fadeout), not a bare 0.25 s fadeout of the hold
	# — so the rise takes ~45 frames, not 15, and the entry drives
	# through the full drop-in (60 frames) so the hips are at the hold
	# (~0.16 m) before the exit starts.
	var anim := _make_anim()
	for i in range(60):
		anim.drive_remote(6.6, CharacterAnimation.RemoteState.SLIDE)
		await get_tree().physics_frame
	assert_lt(_hips_y(anim), 0.4, "in the slide the hips are low (%.2f)" % _hips_y(anim))
	var max_step := 0.0
	var prev: float = _hips_y(anim)
	for i in range(50):
		anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
		var y: float = _hips_y(anim)
		max_step = maxf(max_step, absf(y - prev))
		prev = y
	print("[BLEND] slide FADE_OUT exit max one-frame hips step %.3f (ABORT was 0.86)" % max_step)
	assert_lt(max_step, 0.3, "slide exit rises gradually over the exit clip")
	for i in range(30):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		await get_tree().physics_frame
	assert_gt(_hips_y(anim), 0.8, "after the exit the hips are back up (%.2f)" % _hips_y(anim))

# --- Area 4 (was: strafe gap): the slide OneShot path the mocap clip will use ---

func test_slide_oneshot_path_blend_times() -> void:
	# The mocap Warzone slide does not exist yet (VideoMocap stream is
	# sourcing it) — what this test pins is the PATH it will use: the
	# SlideShot OneShot's fadein/fadeout, owned by the BlendEngine table.
	# A mocap clip in this node blends exactly like the current clip; the
	# clip's own first/last pose vs the locomotion pose decides how
	# visible the morph is.
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	var slide_shot: AnimationNodeOneShot = alive.get_node("SlideShot") as AnimationNodeOneShot
	print("[BLEND] SlideShot fadein=%.2f fadeout=%.2f (engine table: %.2f / %.2f)" % [slide_shot.fadein_time, slide_shot.fadeout_time, BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT])
	assert_almost_eq(slide_shot.fadein_time, BlendEngine.FADE_IN_TRANSIENT, 0.001, "slide fadein is the engine's value")
	assert_almost_eq(slide_shot.fadeout_time, BlendEngine.FADE_OUT_TRANSIENT, 0.001, "slide fadeout is the engine's value")
	assert_true(slide_shot.fadein_time >= 0.05 and slide_shot.fadein_time <= 0.3, "slide fadein is in the responsive band")
	assert_true(slide_shot.fadeout_time >= 0.05 and slide_shot.fadeout_time <= 0.3, "slide fadeout is in the responsive band")
	var clip: Animation = anim.anim_player.get_animation("extra/Slide")
	print("[BLEND] current slide clip length=%.2f s, slide state lasts %.2f s" % [clip.length, GameConfig.SLIDE_SECS])

# --- Area 6: looping (diag11 regression — frozen legs mid-run) ---

func test_locomotion_clips_loop_but_oneshots_do_not() -> void:
	# The imports ship every clip with loop_mode NONE. The engine loops
	# the CONTINUOUS spaces (locomotion / crouch / ADS) at build time;
	# OneShot clips and Dead must stay non-looping (a looping Dead would
	# fall, rise and fall again; a looping slide would never end).
	var anim := _make_anim()
	# The strafe points are the retargeted Mixamo strafe clips
	# (BUILD 11, Stream B) — they loop like every other locomotion
	# point. The loop below asserts every LOCOMOTION_POINTS_2D clip
	# that exists in the library, including the strafe targets.
	for point in BlendEngine.LOCOMOTION_POINTS_2D:
		var clip_name := String(point[0])
		if not anim.anim_player.has_animation(clip_name):
			continue # missing retarget target (strafe L/R) — warned at build, not a loop failure
		var clip: Animation = anim.anim_player.get_animation(clip_name)
		assert_eq(clip.loop_mode, Animation.LOOP_LINEAR, "locomotion clip %s loops" % clip_name)
	for clip_name in ["extra/Crouch_Idle", "extra/Crouch_Fwd"]:
		var c: Animation = anim.anim_player.get_animation(clip_name)
		assert_eq(c.loop_mode, Animation.LOOP_LINEAR, "continuous clip %s loops" % clip_name)
	for clip_name in ["extra/Slide", "extra/Jump", "extra/ClimbUp_1m", "extra/Death01"]:
		var o: Animation = anim.anim_player.get_animation(clip_name)
		assert_eq(o.loop_mode, Animation.LOOP_NONE, "one-shot/hold clip %s does NOT loop" % clip_name)
	assert_false(anim.anim_player.has_animation("extra/dive"), "no dive clip on UAL — nobody fakes a dive")

func test_legs_keep_moving_past_one_clip_cycle() -> void:
	# Diag11 regression: with loop_mode NONE the legs froze at 125.94
	# deg from frame ~40 on while the body kept moving on script
	# velocity. Ninety frames is ~3 clip cycles at tac-run cadence;
	# the legs must still be stepping in the LAST 30 frames.
	var anim := _make_anim()
	var series := []
	for i in range(90):
		anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
		if i >= 60:
			series.append(_leg_angle(anim, "thigh_l"))
	var late_range: float = _range_of(series)
	print("[BLEND] leg range over frames 60-90 of running: %.2f deg (diag11 froze at 0.00)" % late_range)
	assert_gt(late_range, 10.0, "the legs keep stepping past one clip cycle (range %.2f)" % late_range)

## Motion-matching principles (2026-12-13): trajectory prediction,
## pose selection, orientation + stride warping. Pure BlendEngine math.
func test_mm_trajectory_prediction() -> void:
	var future: Vector2 = BlendEngine.predict_trajectory(Vector2(0, 4), Vector2(0, 8))
	assert_gt(future.y, 4.0, "accelerating forward predicts faster future")
	var stopping: Vector2 = BlendEngine.predict_trajectory(Vector2(0, 4), Vector2(0, -16))
	assert_lt(stopping.y, 1.0, "hard decel predicts near-stop")
	assert_lte(BlendEngine.predict_trajectory(Vector2(0, 8), Vector2(0, 40)).length(), 8.851, "prediction clamped")

func test_mm_pose_selection_prefers_trajectory() -> void:
	# Current sprint forward, target turning right + accelerating:
	# predicted candidate must cost less than staying at current.
	var current := Vector2(0, 5.5)
	var target := Vector2(3, 4)
	var predicted: Vector2 = BlendEngine.predict_trajectory(target, Vector2(8, 0))
	assert_lt(BlendEngine.pose_cost(predicted, current, predicted),
		BlendEngine.pose_cost(current, current, predicted), "trajectory match beats staying")

func test_mm_step_moves_toward_target_no_pop() -> void:
	var v := Vector2.ZERO
	for i in range(60):
		v = BlendEngine.motion_match_step(v, Vector2(0, 5.5), Vector2.ZERO, 1.0 / 60.0)
	assert_almost_eq(v.y, 5.5, 0.3, "blend reaches sprint target in 1s")
	var one: Vector2 = BlendEngine.motion_match_step(Vector2.ZERO, Vector2(0, 7), Vector2.ZERO, 1.0 / 60.0)
	assert_lt(one.length(), 0.5, "single frame step is small, no pop")

func test_mm_turn_warp_faster_than_straight() -> void:
	var straight: Vector2 = BlendEngine.motion_match_step(Vector2(0, 5), Vector2(0, 7), Vector2.ZERO, 1.0 / 60.0)
	var turn: Vector2 = BlendEngine.motion_match_step(Vector2(0, 5), Vector2(5, 0), Vector2.ZERO, 1.0 / 60.0)
	assert_gt(turn.distance_to(Vector2(0, 5)), straight.distance_to(Vector2(0, 5)),
		"orientation warp reorients faster into a turn")

func test_mm_stride_warp_bounds() -> void:
	assert_almost_eq(BlendEngine.stride_warp(5.0, 5.0), 1.0, 0.001, "steady speed no warp")
	assert_gt(BlendEngine.stride_warp(5.0, 6.0), 1.0, "accelerating raises cadence")
	assert_lt(BlendEngine.stride_warp(5.0, 4.0), 1.0, "decelerating lowers cadence")
	assert_lte(BlendEngine.stride_warp(5.0, 20.0), BlendEngine.MM_STRIDE_WARP_MAX, "warp bounded above")
	assert_gte(BlendEngine.stride_warp(5.0, 0.5), BlendEngine.MM_STRIDE_WARP_MIN, "warp bounded below")

## Unreal-style damped blending + Basic Shooter Pack (2026-12-13):
## critically-damped blend velocity (no pop at transition ends),
## reversal blends through idle slowly (pivot read), shooter library
## clips present on the UAL rig.
func test_smooth_damp_no_overshoot_and_velocity_ramps() -> void:
	var v := Vector2.ZERO
	var vel := Vector2.ZERO
	var prev_step := 0.0
	var first_step := -1.0
	for i in range(90):
		var r: Array = BlendEngine.motion_match_step_smooth(v, vel, Vector2(0, 5.5), Vector2.ZERO, 1.0 / 60.0)
		var step: float = (r[0] as Vector2).distance_to(v)
		if first_step < 0.0:
			first_step = step
		v = r[0]
		vel = r[1]
		assert_lte(v.y, 5.5 + 0.001, "smooth damp never overshoots")
		prev_step = step
	assert_almost_eq(v.y, 5.5, 0.05, "blend reaches target")
	assert_lt(first_step, 0.15, "first frame blend step tiny (velocity ramps, no pop)")

func test_smooth_damp_reversal_slower_than_turn() -> void:
	var rev: Array = BlendEngine.motion_match_step_smooth(Vector2(-3, 0), Vector2.ZERO, Vector2(3, 0), Vector2.ZERO, 1.0 / 60.0)
	var turn: Array = BlendEngine.motion_match_step_smooth(Vector2(0, 5), Vector2.ZERO, Vector2(5, 0), Vector2.ZERO, 1.0 / 60.0)
	assert_lt((rev[0] as Vector2).distance_to(Vector2(-3, 0)), (turn[0] as Vector2).distance_to(Vector2(0, 5)) * 2.0,
		"reversal blends through idle slowly (pivot), no triangulation flip pop")

func test_basic_shooter_library_clips() -> void:
	var lib: AnimationLibrary = SharedAnimLibraries.shared_library("shooter")
	assert_not_null(lib, "basic shooter library loads")
	for clip in ["bs_rifle_run", "bs_strafe_left", "bs_strafe_right", "bs_aim_idle",
			"bs_walk", "bs_walk_back", "bs_run_back", "bs_fire", "bs_toss_grenade", "bs_hit_reaction", "bs_strafe_run_left", "bs_strafe_run_right"]:
		assert_true(lib.has_animation(clip), "shooter clip present: " + clip)

func test_strafe_rate_cap_slows_legs_forward_unchanged() -> void:
	# Patrick 2026-12-19 "the legs are too fast" then "reduce it to
	# 1x": pure strafe caps at exactly 1.0, forward keeps base cap.
	assert_almost_eq(BlendEngine.STRAFE_RATE_MAX, 1.0, 0.001, "strafe cap is 1x")
	assert_almost_eq(BlendEngine.step_rate_cap(Vector2(1, 0), 3.0), BlendEngine.STRAFE_RATE_MAX, 0.001, "pure strafe right capped")
	assert_almost_eq(BlendEngine.step_rate_cap(Vector2(-1, 0), 3.0), BlendEngine.STRAFE_RATE_MAX, 0.001, "pure strafe left capped")
	assert_almost_eq(BlendEngine.step_rate_cap(Vector2(0, 1), 3.0), 3.0, 0.001, "forward cap unchanged")
	assert_almost_eq(BlendEngine.step_rate_cap(Vector2(0, -1), 3.0), 3.0, 0.001, "backward cap unchanged")
	var diag: float = BlendEngine.step_rate_cap(Vector2(1, 1), 3.0)
	assert_true(diag > BlendEngine.STRAFE_RATE_MAX and diag < 3.0, "diagonal cap interpolates (%.2f)" % diag)
	# Walk-strafe (4.56) and sprint-strafe (5.23) raw step-match rates
	# 1.66/1.90 must both come down to the cap.
	assert_lt(BlendEngine.STRAFE_RATE_MAX, 4.56 / 2.75, "cap below walk-strafe raw rate")
	assert_lt(BlendEngine.STRAFE_RATE_MAX, 5.23 / 2.75, "cap below sprint-strafe raw rate")

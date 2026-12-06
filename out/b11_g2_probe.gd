## G2 probe (BUILD 11 Stream B): is the frozen look bad clips, or is the
## BUILD 10 BlendEngine not advancing gait phase at speed?
## Drives the REAL rig (CharacterAnimation + BlendEngine) at sprint speed
## two ways and samples thigh angles every step:
##   A: 60 Hz game-style drive — drive_remote() + advance(1/60) per step.
##   B: showcase-style drive — drive_remote() + advance(1/20) per step
##      (exactly what out/qa_showcase.gd does per rendered frame).
##   C: clip alone — AnimationPlayer seek() through extra/sprint, no drive.
## Metric: thigh-angle RANGE inside each 0.3 s window after warm-up.
## A drive that advances gait shows a large range every window (>15 deg);
## a frozen drive shows ~0. Run:
##   godot --headless --path . res://out/b11_g2_probe.tscn
extends Node

const RIG_PATH := "res://assets/characters/character-cinevva-wz-adjusted.glb"
const EXTRA_PATH := "res://assets/characters/extra_library.tres"
const WEAPON_PATH := "res://assets/characters/weapon_library.tres"

func _leg_angle(anim: CharacterAnimation, bone_name: String) -> float:
	var idx: int = anim.skeleton.find_bone(bone_name)
	if idx < 0:
		return 0.0
	var q: Quaternion = anim.skeleton.get_bone_global_pose(idx).basis.get_rotation_quaternion()
	return rad_to_deg(2.0 * acos(clampf(absf(q.w), 0.0, 1.0)))

func _range_of(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var lo: float = float(values[0])
	var hi: float = float(values[0])
	for v in values:
		lo = minf(lo, float(v))
		hi = maxf(hi, float(v))
	return hi - lo

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load(EXTRA_PATH) as AnimationLibrary
	var weapon: AnimationLibrary = ResourceLoader.load(WEAPON_PATH) as AnimationLibrary
	var anim := CharacterAnimation.new()
	add_child(anim)
	anim.setup(rig_scene, extra, weapon)
	anim.anim_tree.process_mode = Node.PROCESS_MODE_DISABLED
	return anim

func _drive_window(anim: CharacterAnimation, speed: float, steps: int, step_s: float, label: String) -> void:
	# Warm-up: 60 steps of drive so the damped blend reaches the target
	# (damping is 12 m/s per second of drive calls; the showcase ramps
	# through this live, the game does it in <0.6 s of play).
	for i in range(60):
		anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE)
		anim.anim_tree.advance(step_s)
	print("[G2] %s warm-up done: blend=%s step_rate=%.2f" % [label, str(anim.current_blend_vector()), anim.current_step_rate()])
	# Sample windows of 0.3 s each.
	var win_steps: int = int(round(0.3 / step_s))
	var n_windows: int = int(steps / win_steps)
	for w in range(n_windows):
		var series_l := []
		var series_r := []
		var samples_03 := []
		for i in range(win_steps):
			anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE)
			anim.anim_tree.advance(step_s)
			series_l.append(_leg_angle(anim, "mixamorig_LeftUpLeg"))
			series_r.append(_leg_angle(anim, "mixamorig_RightUpLeg"))
			if i == 0:
				samples_03.append(_leg_angle(anim, "mixamorig_LeftUpLeg"))
		var hips: int = anim.skeleton.find_bone("mixamorig_Hips")
		var hy: float = anim.skeleton.get_bone_global_pose(hips).origin.y
		print("[G2] %s win%d (0.3s): thighL range=%.1f deg thighR range=%.1f deg hips_y=%.2f blend=%s rate=%.2f" % [label, w, _range_of(series_l), _range_of(series_r), hy, str(anim.current_blend_vector()), anim.current_step_rate()])
	# 0.3 s-apart spot samples (the showcase comparison): thigh angle now
	# vs 0.3 s ago, over 6 consecutive pairs.
	var prev := -1.0
	for k in range(6):
		for i in range(win_steps):
			anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE)
			anim.anim_tree.advance(step_s)
		var cur: float = _leg_angle(anim, "mixamorig_LeftUpLeg")
		if prev >= 0.0:
			print("[G2] %s 0.3s-apart delta %d: |%.1f - %.1f| = %.1f deg" % [label, k, cur, prev, absf(cur - prev)])
		prev = cur

func _clip_alone() -> void:
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load(EXTRA_PATH) as AnimationLibrary
	var inst: Node = rig_scene.instantiate()
	add_child(inst)
	var skel: Skeleton3D = null
	var player: AnimationPlayer = null
	for c in inst.get_children():
		if c is Skeleton3D:
			skel = c
		if c is AnimationPlayer:
			player = c
	# Skeleton3D/AnimationPlayer may be nested deeper; search recursively.
	if skel == null or player == null:
		var stack: Array = [inst]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if skel == null and n is Skeleton3D:
				skel = n
			if player == null and n is AnimationPlayer:
				player = n
			for ch in n.get_children():
				stack.append(ch)
	player.add_animation_library("extra", extra)
	var anim: Animation = player.get_animation("extra/sprint")
	print("[G2] clip-alone extra/sprint len=%.3f loop=%d" % [anim.length, anim.loop_mode])
	var series := []
	var t := 0.0
	while t <= anim.length + 0.001:
		player.play("extra/sprint")
		player.seek(t, true)
		var idx: int = skel.find_bone("mixamorig_LeftUpLeg")
		var q: Quaternion = skel.get_bone_global_pose(idx).basis.get_rotation_quaternion()
		series.append(rad_to_deg(2.0 * acos(clampf(absf(q.w), 0.0, 1.0))))
		t += 0.05
	print("[G2] clip-alone thighL range over one cycle (0.05s steps): %.1f deg values=%s" % [_range_of(series), str(series)])
	# 0.3 s-apart deltas inside the clip (cycle is 0.367 s, so 0.3 s is
	# ~0.82 of a cycle — near the same phase again).
	player.play("extra/sprint")
	player.seek(0.05, true)
	var idx: int = skel.find_bone("mixamorig_LeftUpLeg")
	var q1: Quaternion = skel.get_bone_global_pose(idx).basis.get_rotation_quaternion()
	var a1: float = rad_to_deg(2.0 * acos(clampf(absf(q1.w), 0.0, 1.0)))
	player.seek(0.35, true)
	var q2: Quaternion = skel.get_bone_global_pose(idx).basis.get_rotation_quaternion()
	var a2: float = rad_to_deg(2.0 * acos(clampf(absf(q2.w), 0.0, 1.0)))
	print("[G2] clip-alone thighL at t=0.05: %.1f deg, t=0.35 (0.3s later): %.1f deg, delta=%.1f deg" % [a1, a2, absf(a2 - a1)])

func _ready() -> void:
	_clip_alone()
	var anim_a := _make_anim()
	_drive_window(anim_a, 7.0, 108, 1.0 / 60.0, "A-60Hz-tac7.0")
	anim_a.queue_free()
	var anim_b := _make_anim()
	_drive_window(anim_b, 7.0, 36, 1.0 / 20.0, "B-showcase20Hz-tac7.0")
	anim_b.queue_free()
	var anim_c := _make_anim()
	_drive_window(anim_c, 5.5, 108, 1.0 / 60.0, "A-60Hz-sprint5.5")
	anim_c.queue_free()
	print("[G2] DONE")
	get_tree().quit()

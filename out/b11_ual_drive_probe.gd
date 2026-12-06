## UAL tree drive probe v2 (BUILD 11 Stream B, Stage 1) — G2 drive half,
## done the PROVEN way (out/b11_g2_probe.gd pattern): synchronous drive
## in _ready, tree process_mode DISABLED, drive_remote() + advance(1/60)
## per step, quaternion-angle metric for the thigh (not euler X — the
## UAL thigh's swing axis makes euler X a blind metric).
extends Node

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const EXTRA_PATH := "res://assets/characters/ual_library.tres"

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

func _drive_window(anim: CharacterAnimation, speed: float, label: String) -> void:
	var step_s := 1.0 / 60.0
	for i in range(60):
		anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE)
		anim.anim_tree.advance(step_s)
	print("[UAL-DRIVE] %s warm-up done: blend=%s rate=%.2f" % [label, str(anim.current_blend_vector()), anim.current_step_rate()])
	for w in range(6):
		var series_l := []
		var series_r := []
		for i in range(18):
			anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE)
			anim.anim_tree.advance(step_s)
			series_l.append(_leg_angle(anim, "thigh_l"))
			series_r.append(_leg_angle(anim, "thigh_r"))
		print("[UAL-DRIVE] %s win%d (0.3s): thighL range=%.1f deg thighR range=%.1f deg blend=%s" % [label, w, _range_of(series_l), _range_of(series_r), str(anim.current_blend_vector())])
	var prev := -1.0
	for k in range(5):
		for i in range(18):
			anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE)
			anim.anim_tree.advance(step_s)
		var cur: float = _leg_angle(anim, "thigh_l")
		if prev >= 0.0:
			print("[UAL-DRIVE] %s 0.3s-apart delta %d: %.1f deg" % [label, k, absf(cur - prev)])
		prev = cur

func _ready() -> void:
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load(EXTRA_PATH) as AnimationLibrary
	var anim := CharacterAnimation.new()
	add_child(anim)
	anim.setup(rig_scene, extra, null)
	anim.anim_tree.process_mode = Node.PROCESS_MODE_DISABLED
	print("[UAL-DRIVE] rig_profile=%d tree_state=%s" % [anim.rig_profile(), anim.current_tree_state()])
	_drive_window(anim, 7.0, "tac7.0")
	_drive_window(anim, 5.5, "sprint5.5")
	_drive_window(anim, 1.2, "walk1.2")
	print("[UAL-DRIVE] DONE")
	get_tree().quit()

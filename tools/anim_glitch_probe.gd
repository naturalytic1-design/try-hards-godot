extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Glitch probe: drive CharacterAnimation through abrupt transitions at
## 60 Hz, measure per-frame max joint angular step (deg) + pelvis jump.
## Spikes = pops/glitches Patrick feels in game.
## Usage: godot --headless --path . -s tools/anim_glitch_probe.gd
const STEP := 1.0 / 60.0
var anim: CharacterAnimation
var prev_q := {}
var prev_pelvis := Vector3.ZERO
var stats := {}

func _measure(seg: String) -> void:
	var skel: Skeleton3D = anim.skeleton
	var max_step := 0.0
	var max_bone := ""
	for i in range(skel.get_bone_count()):
		var bn: String = skel.get_bone_name(i)
		if bn.contains("index") or bn.contains("middle") or bn.contains("ring") or bn.contains("pinky") or bn.contains("thumb") or bn.contains("leaf"):
			continue # fingers: invisible at TPS distance, spike noise
		var q: Quaternion = skel.get_bone_global_pose(i).basis.get_rotation_quaternion()
		if prev_q.has(i):
			var d: float = rad_to_deg(2.0 * acos(clampf(absf((prev_q[i] as Quaternion).dot(q)), 0.0, 1.0)))
			if d > max_step:
				max_step = d
				max_bone = skel.get_bone_name(i)
		prev_q[i] = q
	var pelvis: Vector3 = skel.get_bone_global_pose(skel.find_bone("pelvis")).origin
	var pj: float = pelvis.distance_to(prev_pelvis) if prev_pelvis != Vector3.ZERO else 0.0
	prev_pelvis = pelvis
	if not stats.has(seg):
		stats[seg] = {"max": 0.0, "spikes15": 0, "spikes25": 0, "pelvis_max": 0.0, "sum": 0.0, "n": 0, "bone": ""}
	var s: Dictionary = stats[seg]
	if max_step > s["max"]:
		s["max"] = max_step
		s["bone"] = max_bone
	if max_step > 15.0: s["spikes15"] += 1
	if max_step > 25.0: s["spikes25"] += 1
	s["pelvis_max"] = maxf(s["pelvis_max"], pj)
	s["sum"] += max_step
	s["n"] += 1

func _run_seg(seg: String, secs: float, fn: Callable) -> void:
	var steps := int(secs / STEP)
	for i in steps:
		fn.call(float(i) * STEP)
		anim.anim_tree.advance(STEP)
		anim.pump_modifiers()
		_measure(seg)

func _ready() -> void:
	var body := Node3D.new()
	add_child(body)
	anim = CharacterAnimation.new()
	body.add_child(anim)
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	anim.setup(rig_scene, extra, null)
	anim.set_manual_advance_step(STEP)
	anim.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var RS = CharacterAnimation.RemoteState
	_run_seg("idle", 1.0, func(_t): anim.drive_remote(0.0, RS.IDLE))
	_run_seg("idle->walk4.8", 1.5, func(_t): anim.drive_remote(4.8, RS.MOVE))
	_run_seg("walk->sprint5.5", 1.5, func(_t): anim.drive_remote(5.5, RS.MOVE))
	_run_seg("sprint->strafeL3", 1.5, func(_t): anim.drive_remote(3.0, RS.MOVE, false, Vector2(-1, 0)))
	_run_seg("strafeL->strafeR", 1.5, func(_t): anim.drive_remote(3.0, RS.MOVE, false, Vector2(1, 0)))
	_run_seg("strafe->back3", 1.5, func(_t): anim.drive_remote(3.0, RS.MOVE, false, Vector2(0, -1)))
	_run_seg("back->idle", 1.5, func(_t): anim.drive_remote(0.0, RS.IDLE))
	_run_seg("idle->ads", 1.5, func(_t): anim.drive_remote(0.0, RS.IDLE, true))
	_run_seg("ads_walk2", 1.5, func(_t): anim.drive_remote(2.0, RS.MOVE, true))
	_run_seg("ads->reload", 3.0, func(t):
		anim.drive_remote(0.0, RS.IDLE, true)
		if t < STEP: anim.play_reload(true))
	_run_seg("reload->idle", 1.5, func(_t): anim.drive_remote(0.0, RS.IDLE))
	_run_seg("idle->tac7", 1.5, func(_t): anim.drive_remote(7.0, RS.MOVE))
	_run_seg("tac->stop", 1.5, func(_t): anim.drive_remote(0.0, RS.IDLE))
	for seg in stats:
		var s: Dictionary = stats[seg]
		print("[GLITCH] %-18s max_joint_step=%5.1fdeg/frame mean=%4.1f spikes>15=%d spikes>25=%d pelvis_jump_max=%.3fm" % [
			seg, s["max"], s["sum"] / maxi(s["n"], 1), s["spikes15"], s["spikes25"], s["pelvis_max"]])
		print("[GLITCH-BONE] ", seg, " worst=", s["bone"])
	get_tree().quit()

## BUILD 11 Stream B pose probe: sample bone metrics for candidate clips so
## each of the 5 worst states is fixed from MEASURED poses, not eyeballing.
## Metrics per sample (rig faces +Z at rot 0):
##   hips_y, spine pitch (Spine1 global euler X, deg; negative = lean fwd),
##   hands: lateral spread (|Lx-Rx|) and forward offset vs chest,
##   feet: forward offset vs hips (Z) and height (Y),
##   thigh flexion: UpLeg global angle (deg, same metric as GUT tests).
## Run: godot --headless --path . res://out/b11_pose_probe.tscn
extends Node

const RIG_PATH := "res://assets/characters/character-cinevva-wz-adjusted.glb"
const EXTRA_PATH := "res://assets/characters/extra_library.tres"

var _skel: Skeleton3D
var _player: AnimationPlayer

func _bone(name: String) -> int:
	return _skel.find_bone(name)

func _pos(name: String) -> Vector3:
	var i := _bone(name)
	if i < 0:
		return Vector3.ZERO
	return _skel.get_bone_global_pose(i).origin

func _ang(name: String) -> float:
	var i := _bone(name)
	if i < 0:
		return 0.0
	var q: Quaternion = _skel.get_bone_global_pose(i).basis.get_rotation_quaternion()
	return rad_to_deg(2.0 * acos(clampf(absf(q.w), 0.0, 1.0)))

func _pitch(name: String) -> float:
	var i := _bone(name)
	if i < 0:
		return 0.0
	return rad_to_deg(_skel.get_bone_global_pose(i).basis.get_euler().x)

func _sample(clip: String, t: float) -> void:
	_player.play(clip)
	_player.seek(t, true)
	var hips: Vector3 = _pos("mixamorig_Hips")
	var lh: Vector3 = _pos("mixamorig_LeftHand")
	var rh: Vector3 = _pos("mixamorig_RightHand")
	var lf: Vector3 = _pos("mixamorig_LeftFoot")
	var rf: Vector3 = _pos("mixamorig_RightFoot")
	var chest: Vector3 = _pos("mixamorig_Spine2")
	print("[POSE] %-22s t=%4.2f hips_y=%.2f spine_pitch=%+6.1f hands_spread=%.2f hands_fwd=%.2f/%.2f feet_fwd=%+.2f/%+.2f feet_y=%.2f/%.2f thighL=%.0f thighR=%.0f" % [
		clip, t, hips.y, _pitch("mixamorig_Spine1"),
		absf(lh.x - rh.x), lh.z - chest.z, rh.z - chest.z,
		lf.z - hips.z, rf.z - hips.z, lf.y, rf.y,
		_ang("mixamorig_LeftUpLeg"), _ang("mixamorig_RightUpLeg")])

func _clip_times(clip: String, fracs: Array) -> void:
	var anim: Animation = _player.get_animation(clip)
	if anim == null:
		print("[POSE] %s: MISSING" % clip)
		return
	print("[POSE] == %s len=%.2f loop=%d ==" % [clip, anim.length, anim.loop_mode])
	for f in fracs:
		_sample(clip, anim.length * float(f))

func _ready() -> void:
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load(EXTRA_PATH) as AnimationLibrary
	var inst: Node = rig_scene.instantiate()
	add_child(inst)
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			_skel = n
		if n is AnimationPlayer:
			_player = n
		for ch in n.get_children():
			stack.append(ch)
	_player.add_animation_library("extra", extra)
	# PRONE candidates: end pose must be flat (hips ~0.2, spine ~ -80deg)
	_clip_times("extra/stand_to_prone", [0.0, 0.5, 1.0])
	_clip_times("extra/crouch_to_prone", [0.0, 0.5, 1.0])
	_clip_times("extra/dive", [0.0, 0.5, 1.0])
	_clip_times("Slide", [0.0, 0.5, 1.0])
	# JUMP: arms at apex (t~0.45-0.5 of 1.93s) — wide = hands_spread large
	_clip_times("extra/jump", [0.0, 0.25, 0.45, 0.6, 0.85, 1.0])
	# MANTLE candidates: hips must rise ~1.3m and hands must reach over
	_clip_times("extra/mantle", [0.0, 0.25, 0.5, 0.75, 1.0])
	_clip_times("extra/mantle_med", [0.0, 0.25, 0.5, 0.75, 1.0])
	_clip_times("extra/mantle__mantle", [0.0, 0.25, 0.5, 0.75, 1.0])
	_clip_times("Climb Ledge", [0.0, 0.5, 1.0])
	# SPRINT / RUN lean comparison
	_clip_times("extra/sprint", [0.0, 0.25, 0.5, 0.75])
	_clip_times("Sprint", [0.0, 0.25, 0.5, 0.75])
	_clip_times("RunFast", [0.0, 0.25, 0.5, 0.75])
	_clip_times("Running", [0.0, 0.25, 0.5, 0.75])
	# CROUCH WALK candidates: true gait = both feet alternate, hips ~0.55
	_clip_times("Crouch Forward", [0.0, 0.25, 0.5, 0.75])
	_clip_times("extra/crouch_walk", [0.0, 0.25, 0.5, 0.75])
	_clip_times("Crouch Idle", [0.0, 0.5, 1.0])
	print("[POSE] DONE")
	get_tree().quit()

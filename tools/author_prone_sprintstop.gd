## author_prone_sprintstop.gd — TASK B: original prone-crawl + sprint-stop
## clips on the UAL 65-bone skeleton, authored as Godot keyframes.
##
## Run (headless):
##   Godot --headless --path . -s tools/author_prone_sprintstop.gd
##   Godot --headless --path . -s tools/author_prone_sprintstop.gd -- --verify
## Output: assets/characters/authored_library_ual.res with exactly:
##   prone_crawl_forward / _backward / _left / _right  (loops, in-place)
##   sprint_stop / sprint_stop_left / sprint_stop_right (one-shots)
## sprint_stop_left/right = braking stop with a lateral step-out to that
## side (strafe-stop), chest yawed toward the step, then settle to aim.
##
## METHOD (original keyframe authoring, no copied motion):
## - Base poses inspected first (FK sampled from the libraries):
##   * extra/LayToIdle t=0 is SUPINE, head toward -Z, pelvis y=0.04,
##     hands by the hips, legs straight (the current ProneHold). The
##     crawl seed is that pose rotated 180 deg about X at the pelvis:
##     true prone, belly down, head toward +Z — the same facing as
##     extra/Sprint and rifle/tac_sprint (hands/feet strike toward +Z).
##     NOTE for integration: ProneHold still faces -Z supine, so blending
##     hold -> crawl will flip the body until the hold is fixed the same
##     way. The crawl clips themselves face +Z like every other gait.
##   * rifle/tac_sprint t=0 (pelvis y=0.67, left foot planted forward,
##     right leg trailing) seeds the sprint stop; extra/Pistol_Aim_Neutral
##     supplies the two-hand grip (hand + finger local rotations) and the
##     staggered aim stance the stop settles into.
## - Every keyframe is solved, not hand-typed quaternions: pelvis/spine
##   get world-axis delta rotations (roll/yaw/pitch), arms and legs are
##   two-bone IK to world-space hand/foot targets with analytic
##   elbow/knee pole hints (elbows out-down, knees out-up in prone;
##   knees forward standing). Targets are parametric in cycle phase
##   (crawl) or in authored keyframe tables (sprint stop), sampled at
##   24 keys/cycle and 30 Hz respectively. All 65 bones get a rotation
##   track plus a pelvis position track, so blends are deterministic.
## - Weapon grip: finger curl is the Pistol_Aim grip throughout. In the
##   crawl the right hand keeps a short drag stroke near the chest
##   (rifle cradled/dragged in the right hand + forearms); the left arm
##   does the long reach. A real low crawl cannot keep both hands welded
##   to the rifle and still alternate arms — that is the honest limit.
##   In the sprint stop both hands stay on grip targets ~0.30 m apart.
## - Ground contact: hand/foot/ball bone origins are kept >= ~0.03 m.
##   Bone origins are not mesh surfaces; fingers/toes/mesh can still
##   kiss the floor visually. Verify mode prints the measured minima.
extends SceneTree

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

const OUT_PATH := "res://assets/characters/authored_library_ual.res"
const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const SKEL_PATH := "Armature/Skeleton3D"
const CLIP_NAMES := [
	"prone_crawl_forward", "prone_crawl_backward",
	"prone_crawl_left", "prone_crawl_right",
	"sprint_stop", "sprint_stop_left", "sprint_stop_right",
]
const FINGERS := ["index", "middle", "ring", "pinky", "thumb"]

var skel: Skeleton3D
var bone_names: Array[String] = []
var bone_parent: Array[int] = []
var rest_rot := {} # bone -> Quaternion
var rest_pos := {} # bone -> Vector3
var _failures: Array[String] = []
var _ik_worst := 0.0

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	if not _setup_rig():
		quit(1)
		return
	if "--verify" in args:
		await _verify()
	else:
		_author()
		await _verify()
	if _failures.is_empty():
		print("[author] OK")
		quit(0)
	else:
		for f in _failures:
			push_error("[author] FAIL: " + f)
		quit(1)

func _setup_rig() -> bool:
	var packed: PackedScene = load(RIG_PATH)
	if packed == null:
		push_error("cannot load rig " + RIG_PATH)
		return false
	var rig: Node = packed.instantiate()
	root.add_child(rig)
	var stack: Array = [rig]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			skel = n
		for c in n.get_children():
			stack.append(c)
	if skel == null or skel.get_bone_count() != 65:
		push_error("expected UAL 65-bone skeleton, got %s" % (skel.get_bone_count() if skel else -1))
		return false
	for i in skel.get_bone_count():
		var bn := skel.get_bone_name(i)
		bone_names.append(bn)
		bone_parent.append(skel.get_bone_parent(i))
		rest_rot[bn] = skel.get_bone_rest(i).basis.get_rotation_quaternion()
		rest_pos[bn] = skel.get_bone_rest(i).origin
	return true

# ---------------------------------------------------------------- pose FK
# A pose is {"rot": {bone: Quaternion local}, "pelvis_pos": Vector3}.

func _fk(pose: Dictionary) -> Dictionary:
	var globals := {}
	for i in bone_names.size():
		var bn := bone_names[i]
		var origin: Vector3 = pose["pelvis_pos"] if bn == "pelvis" else rest_pos[bn]
		var local := Transform3D(Basis(pose["rot"][bn]), origin)
		var p := bone_parent[i]
		globals[bn] = (globals[bone_names[p]] * local) if p >= 0 else local
	return globals

func _global_rot(globals: Dictionary, bn: String) -> Quaternion:
	return (globals[bn] as Transform3D).basis.get_rotation_quaternion()

func _set_global_rot(pose: Dictionary, bn: String, q_global: Quaternion) -> void:
	var globals := _fk(pose)
	var idx := bone_names.find(bn)
	var p := bone_parent[idx]
	var parent_q := Quaternion.IDENTITY if p < 0 else _global_rot(globals, bone_names[p])
	pose["rot"][bn] = parent_q.inverse() * q_global

## Rotate a bone by a world-axis delta (applied on its current global rot).
func _delta(pose: Dictionary, bn: String, axis: Vector3, deg: float) -> void:
	if absf(deg) < 0.001:
		return
	var globals := _fk(pose)
	var q := Quaternion(axis.normalized(), deg_to_rad(deg)) * _global_rot(globals, bn)
	_set_global_rot(pose, bn, q)

## Rotate `bn` so its child joint points at `target` (world/skeleton space).
func _aim(pose: Dictionary, bn: String, child: String, target: Vector3) -> void:
	var globals := _fk(pose)
	var origin: Vector3 = (globals[bn] as Transform3D).origin
	var cur: Vector3 = (globals[child] as Transform3D).origin - origin
	var want: Vector3 = target - origin
	if cur.length() < 0.0001 or want.length() < 0.0001:
		return
	var arc := Quaternion(cur.normalized(), want.normalized())
	_set_global_rot(pose, bn, arc * _global_rot(globals, bn))

## Analytic elbow/knee position for a two-bone chain.
func _pole_joint(root_pos: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var to := target - root_pos
	var d := clampf(to.length(), 0.05, (l1 + l2) * 0.999)
	var dir := to.normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var perp := pole - dir * pole.dot(dir)
	if perp.length() < 0.001:
		perp = Vector3.UP - dir * dir.y
	perp = perp.normalized()
	return root_pos + dir * a + perp * h

## Two-bone IK: upper -> lower -> end lands on target, joint toward pole.
func _ik(pose: Dictionary, upper: String, lower: String, end: String, target: Vector3, pole: Vector3) -> void:
	var l1: float = (rest_pos[lower] as Vector3).length()
	var l2: float = (rest_pos[end] as Vector3).length()
	var globals := _fk(pose)
	var root_pos: Vector3 = (globals[upper] as Transform3D).origin
	# Clamp unreachable targets onto the reachable sphere (and remember it).
	var to := target - root_pos
	if to.length() > (l1 + l2) * 0.995:
		if to.length() - (l1 + l2) * 0.995 > 0.01:
			print("[author] IK clamp %s->%s target %s root %s over by %.3f" % [upper, end, str(target), str(root_pos), to.length() - (l1 + l2) * 0.995])
		_ik_worst = maxf(_ik_worst, to.length() - (l1 + l2) * 0.995)
		target = root_pos + to.normalized() * (l1 + l2) * 0.995
	var joint := _pole_joint(root_pos, target, l1, l2, pole)
	for _i in 3:
		_aim(pose, upper, lower, joint)
		_aim(pose, lower, end, target)
	var end_pos: Vector3 = (_fk(pose)[end] as Transform3D).origin
	_ik_worst = maxf(_ik_worst, end_pos.distance_to(target))

# ---------------------------------------------------------------- seeds

func _seed_from(anim: Animation, t: float) -> Dictionary:
	var rot := {}
	for bn in bone_names:
		rot[bn] = rest_rot[bn]
	var pelvis_pos: Vector3 = rest_pos["pelvis"]
	for tr in anim.get_track_count():
		var path := anim.track_get_path(tr)
		if path.get_subname_count() == 0:
			continue
		var bn := str(path.get_subname(0))
		if not rot.has(bn):
			continue
		if anim.track_get_type(tr) == Animation.TYPE_ROTATION_3D:
			rot[bn] = anim.rotation_track_interpolate(tr, t)
		elif anim.track_get_type(tr) == Animation.TYPE_POSITION_3D and bn == "pelvis":
			pelvis_pos = anim.position_track_interpolate(tr, t)
	return {"rot": rot, "pelvis_pos": pelvis_pos}

func _copy_pose(pose: Dictionary) -> Dictionary:
	return {"rot": (pose["rot"] as Dictionary).duplicate(), "pelvis_pos": pose["pelvis_pos"]}

## Pelvis position keys live in root-bone space (the UAL root bone
## carries the glTF Y/Z axis conversion), while every target in this
## script is skeleton-global. Convert desired global -> key value.
func _pelvis_local(desired_global: Vector3) -> Vector3:
	var root_global := Transform3D(Basis(rest_rot["root"]), rest_pos["root"])
	return root_global.affine_inverse() * desired_global

## Overlay hand + finger local rotations (the grip) from a donor pose.
func _overlay_grip(pose: Dictionary, donor: Dictionary) -> void:
	for bn in bone_names:
		if bn.begins_with("hand_"):
			pose["rot"][bn] = donor["rot"][bn]
			continue
		for f in FINGERS:
			if bn.begins_with(f + "_"):
				pose["rot"][bn] = donor["rot"][bn]

# ---------------------------------------------------------------- crawl
# Parametric low crawl. `kind`: forward / backward / left / right.
# Left is +X on this rig (hand_l x>0, facing +Z).

func _crawl_pose(seed: Dictionary, kind: String, phase: float) -> Dictionary:
	var pose := _copy_pose(seed)
	var w := phase * TAU
	var s := sin(w)
	var c := cos(w)
	var lateral := kind == "left" or kind == "right"
	var side := 1.0 if kind == "left" else -1.0 # lead side sign for lateral
	var dir := -1.0 if kind == "backward" else 1.0

	# Pelvis: low, surging and rolling with the cycle. In-place: the
	# oscillation is centred, there is no net travel over a loop.
	var pelvis_y := 0.145 if not lateral else 0.14
	if kind == "backward":
		pelvis_y = 0.135
	pose["pelvis_pos"] = _pelvis_local(Vector3(
		0.035 * s * (side if lateral else 1.0),
		pelvis_y + 0.010 * sin(2.0 * w + 0.6),
		0.020 * s * dir))
	_delta(pose, "pelvis", Vector3.BACK, 7.0 * s * (1.0 if not lateral else side)) # roll (fwd axis)
	_delta(pose, "pelvis", Vector3.UP, 5.0 * s * dir) # yaw
	# Chest pitched up out of the flat prone seed (head up, looking fwd),
	# counter-rolling against the pelvis; neck/head finish the look-up.
	var chest_up := -16.0 if kind == "backward" else -22.0
	_delta(pose, "spine_02", Vector3.RIGHT, chest_up * 0.35)
	_delta(pose, "spine_03", Vector3.RIGHT, chest_up * 0.4)
	_delta(pose, "spine_03", Vector3.BACK, -8.0 * s)
	_delta(pose, "spine_03", Vector3.UP, -6.0 * s * dir)
	_delta(pose, "neck_01", Vector3.RIGHT, -9.0)
	_delta(pose, "Head", Vector3.RIGHT, -7.0)
	_delta(pose, "Head", Vector3.BACK, 4.0 * s)

	# Arm targets. Left = long reach, right = short rifle-drag stroke,
	# exactly antiphase. Hands slide on the ground with a small lift
	# while swinging forward (forward crawl) / stay planted to push
	# (backward crawl).
	var reach_l := s * dir
	var reach_r := -s * dir
	var hand_l: Vector3
	var hand_r: Vector3
	if lateral:
		# Lead arm reaches out to the travel side, trail arm pushes
		# under the chest; roles swap with `side`.
		var lead_reach := 0.5 + 0.5 * s
		var trail_push := 0.5 - 0.5 * s
		var lead := Vector3(side * (0.30 + 0.24 * lead_reach), 0.045 + 0.035 * clampf(c, 0.0, 1.0), 0.46)
		var trail := Vector3(-side * (0.20 + 0.10 * trail_push), 0.045, 0.40 - 0.08 * trail_push)
		hand_l = lead if side > 0.0 else trail
		hand_r = trail if side > 0.0 else lead
	else:
		hand_l = Vector3(0.25 - 0.04 * reach_l,
			0.045 + 0.035 * clampf(c * dir, 0.0, 1.0), 0.48 + 0.26 * reach_l)
		hand_r = Vector3(-0.23 + 0.02 * reach_r,
			0.05 + 0.015 * clampf(-c * dir, 0.0, 1.0), 0.42 + 0.13 * reach_r)
		if kind == "backward": # wider planted push, hands never lift
			hand_l.x = 0.30
			hand_l.y = 0.045
			hand_r.x = -0.27
			hand_r.y = 0.05

	# Leg targets: contralateral frog drive (knee up/out, foot planted
	# beside the pelvis) alternating with a straight toe-drag push leg.
	var drive_l := 0.5 - 0.5 * s * dir # drives while right arm reaches
	var drive_r := 0.5 + 0.5 * s * dir
	var foot_l: Vector3
	var foot_r: Vector3
	if lateral:
		var lead_d := 0.5 + 0.5 * s
		var trail_d := 0.5 - 0.5 * s
		var lead_f := Vector3(side * (0.26 + 0.26 * lead_d), 0.065, -0.52 + 0.10 * lead_d)
		var trail_f := Vector3(-side * (0.14 + 0.16 * trail_d), 0.055, -0.72 + 0.18 * trail_d)
		foot_l = lead_f if side > 0.0 else trail_f
		foot_r = trail_f if side > 0.0 else lead_f
	else:
		var frog := 0.34 if kind == "forward" else 0.27
		foot_l = Vector3(0.16 + (frog - 0.16) * drive_l, 0.055 + 0.02 * drive_l, -0.78 + 0.40 * drive_l)
		foot_r = Vector3(-0.16 - (frog - 0.16) * drive_r, 0.055 + 0.02 * drive_r, -0.78 + 0.40 * drive_r)

	# Clavicle protraction toward the reaching arm.
	_delta(pose, "clavicle_l", Vector3.UP, 6.0 * reach_l)
	_delta(pose, "clavicle_r", Vector3.UP, -6.0 * reach_r)

	_ik(pose, "thigh_l", "calf_l", "foot_l", foot_l, Vector3(1.0, 0.12, 0.35))
	_ik(pose, "thigh_r", "calf_r", "foot_r", foot_r, Vector3(-1.0, 0.12, 0.35))
	# Toes drag behind/down (push-off surface), never through the floor.
	_aim(pose, "foot_l", "ball_l", foot_l + Vector3(0.05, -0.025, -0.16))
	_aim(pose, "foot_r", "ball_r", foot_r + Vector3(-0.05, -0.025, -0.16))
	_ik(pose, "upperarm_l", "lowerarm_l", "hand_l", hand_l, Vector3(0.95, -0.38, -0.3))
	_ik(pose, "upperarm_r", "lowerarm_r", "hand_r", hand_r, Vector3(-0.95, -0.38, -0.3))
	return pose

# ---------------------------------------------------------------- sprint stop
# Authored keyframe table, sampled at 30 Hz with smoothstep between keys.
# Columns: t, pelvis_pos, foot_l (ankle), foot_r, toe_l pitch deg,
# toe_r pitch deg, extra chest pitch deg (+ = lean fwd, on top of tac_sprint lean),
# roll deg, yaw deg, hand brace (0..1 pushes grip fwd/down).
# Foot z is relative to the world origin; planted feet step backward
# relative to the pelvis across keys = the body surging over them.

func _stop_keys(kind: String) -> Array:
	var side := 0.0
	if kind == "left":
		side = 1.0
	elif kind == "right":
		side = -1.0
	# Final staggered aim stance (from Pistol_Aim_Neutral feet).
	var fin_l := Vector3(0.20 + 0.08 * absf(side), 0.10, 0.16)
	var fin_r := Vector3(-0.16 - 0.07 * absf(side), 0.10, -0.22)
	if side < 0.0: # right step-out: right foot ends forward/out
		fin_l = Vector3(0.16, 0.10, -0.24)
		fin_r = Vector3(-0.30, 0.10, 0.16)
	# Toe pitch in degrees from forward-horizontal, rotating down and
	# back: plant -> roll over the ball -> toe-off. Lerping an offset
	# vector instead flips its horizontal sign mid-roll and spears the
	# toe through the floor (measured ball y=-0.028).
	var plant := 18.0
	var roll := 75.0
	var toeoff := 135.0
	var swing := 80.0 # toe pointing down mid-swing
	return [
		# tac_sprint contact: left planted fwd, right trailing toe-off.
		[0.00, Vector3(0, 0.69, -0.03), Vector3(0.10, 0.10, 0.44), Vector3(-0.10, 0.30, -0.52), plant, toeoff, 2.0, 0.0, 0.0, 0.3],
		# Braking dip: body surges over the plant, right knee drives thru.
		[0.16, Vector3(0.01 * side, 0.65, 0.01), Vector3(0.11, 0.10, 0.36), Vector3(-0.08 + 0.10 * side, 0.38, -0.06), plant, swing, 9.0, 3.0 * side, 4.0 * side, 1.0],
		# Right foot plants ahead (step-out side plants wide), left toe-off.
		# Toe-roll: left heel lifts, ball stays planted while the body
		# surges over it (without this key the toe dips under the floor
		# between solved keys); right leg swings through.
		[0.24, Vector3(0.02 * side, 0.66, 0.02), Vector3(0.12, 0.22, 0.02), Vector3(-0.09 + 0.06 * side, 0.42, 0.22), roll, swing, 8.5, 4.5 * side, 6.5 * side, 0.95],
		# Right variant plants the right foot wide right here; left
		# variant plants it near centre and steps out with the left
		# foot on the gather (below) — no crossover either way.
		[0.32, Vector3(0.03 * side, 0.67, 0.02), Vector3(0.13, 0.20, -0.40), Vector3(-0.12 + (0.10 if side > 0.0 else 0.0) - (0.22 if side < 0.0 else 0.0), 0.10, 0.46), toeoff, plant, 7.0, 6.0 * side, 9.0 * side, 0.9],
		# Left leg gathers through (stepping out wide for the left
		# variant), chest starts rising.
		[0.48, Vector3(0.05 * side, 0.72, 0.0), Vector3(0.16 + (0.20 if side > 0.0 else 0.0), 0.30, 0.02), Vector3(-0.12 + (0.08 if side > 0.0 else 0.0) - (0.20 if side < 0.0 else 0.0), 0.10, 0.34), swing, plant, 1.0, 5.0 * side, 8.0 * side, 0.5],
		# Both feet down in the staggered stance, slight overshoot upright.
		[0.64, Vector3(0.05 * side, 0.79, -0.02), fin_l + Vector3(0, 0, 0.05), fin_r + Vector3(0, 0, 0.10), plant, plant, -14.0, 3.0 * side, 5.0 * side, 0.2],
		# Settle into the aim stance.
		[0.80, Vector3(0.03 * side, 0.85, -0.03), fin_l, fin_r, plant, plant, -20.0, 1.0 * side, 3.0 * side, 0.0],
		[0.92, Vector3(0.02 * side, 0.86, -0.03), fin_l, fin_r, plant, plant, -21.0, 0.0, 2.0 * side, 0.0],
	]

## Ball (toe) target from toe pitch degrees (0 = forward horizontal,
## 90 = straight down, 135 = back-down toe-off) at true ball length.
func _toe_target(foot: Vector3, pitch_deg: float) -> Vector3:
	var r := deg_to_rad(pitch_deg)
	return foot + Vector3(0, -sin(r), cos(r)) * 0.173

func _stop_pose(seed: Dictionary, keys: Array, t: float) -> Dictionary:
	var a: Array = keys[0]
	var b: Array = keys[keys.size() - 1]
	for i in keys.size() - 1:
		if t >= float(keys[i][0]) and t <= float(keys[i + 1][0]):
			a = keys[i]
			b = keys[i + 1]
			break
	var span := maxf(float(b[0]) - float(a[0]), 0.0001)
	var u := clampf((t - float(a[0])) / span, 0.0, 1.0)
	u = u * u * (3.0 - 2.0 * u) # smoothstep
	var pose := _copy_pose(seed)
	pose["pelvis_pos"] = _pelvis_local((a[1] as Vector3).lerp(b[1], u))
	var foot_l: Vector3 = (a[2] as Vector3).lerp(b[2], u)
	var foot_r: Vector3 = (a[3] as Vector3).lerp(b[3], u)
	var toe_l := lerpf(float(a[4]), float(b[4]), u)
	var toe_r := lerpf(float(a[5]), float(b[5]), u)
	var pitch := lerpf(float(a[6]), float(b[6]), u)
	var roll := lerpf(float(a[7]), float(b[7]), u)
	var yaw := lerpf(float(a[8]), float(b[8]), u)
	var brace := lerpf(float(a[9]), float(b[9]), u)

	# Chest: tac_sprint lean + authored pitch (brake lean -> upright),
	# roll/yaw toward the step-out side, head counter-pitches to look fwd.
	_delta(pose, "pelvis", Vector3.RIGHT, pitch * 0.30)
	_delta(pose, "pelvis", Vector3.BACK, -roll * 0.5)
	_delta(pose, "spine_02", Vector3.RIGHT, pitch * 0.35)
	_delta(pose, "spine_03", Vector3.RIGHT, pitch * 0.35)
	_delta(pose, "spine_03", Vector3.BACK, -roll)
	_delta(pose, "spine_03", Vector3.UP, yaw)
	_delta(pose, "neck_01", Vector3.RIGHT, -pitch * 0.45)
	_delta(pose, "Head", Vector3.RIGHT, -pitch * 0.30)

	_ik(pose, "thigh_l", "calf_l", "foot_l", foot_l, Vector3(0.15, 0.1, 1.0))
	_ik(pose, "thigh_r", "calf_r", "foot_r", foot_r, Vector3(-0.15, 0.1, 1.0))
	# Toe targets clamped above the floor: lerping plant->toe-off
	# offsets otherwise rotates the toe through straight-down while
	# the ankle is still low (measured ball y=-0.017 before this).
	_aim(pose, "foot_l", "ball_l", _toe_target(foot_l, toe_l))
	_aim(pose, "foot_r", "ball_r", _toe_target(foot_r, toe_r))

	# Both hands stay on the rifle: grip targets hang off the chest,
	# braced forward/down at the braking dip.
	var chest: Vector3 = (_fk(pose)["spine_03"] as Transform3D).origin
	var brace_off := Vector3(0, -0.035, 0.045) * brace
	var hand_r := chest + Vector3(-0.14, -0.01, 0.15) + brace_off
	var hand_l := chest + Vector3(0.0, 0.03, 0.40) + brace_off
	_ik(pose, "upperarm_r", "lowerarm_r", "hand_r", hand_r, Vector3(-0.7, -1.0, -0.2))
	_ik(pose, "upperarm_l", "lowerarm_l", "hand_l", hand_l, Vector3(0.4, -1.0, -0.2))
	return pose

# ---------------------------------------------------------------- build

func _make_anim(samples: Array, length: float, loop: bool) -> Animation:
	# samples: Array of [time, pose]
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	anim.step = 1.0 / 60.0
	var pos_track := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(pos_track, NodePath(SKEL_PATH + ":pelvis"))
	anim.track_set_interpolation_type(pos_track, Animation.INTERPOLATION_LINEAR)
	var rot_tracks := {}
	for bn in bone_names:
		var tr := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tr, NodePath(SKEL_PATH + ":" + bn))
		anim.track_set_interpolation_type(tr, Animation.INTERPOLATION_LINEAR)
		rot_tracks[bn] = tr
	var prev := {}
	for sample in samples:
		var t: float = sample[0]
		var pose: Dictionary = sample[1]
		anim.track_insert_key(pos_track, t, pose["pelvis_pos"])
		for bn in bone_names:
			var q: Quaternion = pose["rot"][bn]
			if prev.has(bn) and (prev[bn] as Quaternion).dot(q) < 0.0:
				q = Quaternion(-q.x, -q.y, -q.z, -q.w)
			prev[bn] = q
			anim.track_insert_key(rot_tracks[bn], t, q)
	return anim

func _author() -> void:
	var ual: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	var rifle: AnimationLibrary = SharedAnimLibraries.shared_library("rifle")
	if ual == null or rifle == null:
		_failures.append("source libraries failed to load")
		return
	var grip := _seed_from(ual.get_animation("Pistol_Aim_Neutral"), 0.0)

	# Prone seed: LayToIdle lying pose flipped to true prone (+Z facing).
	var prone_seed := _seed_from(ual.get_animation("LayToIdle"), 0.0)
	prone_seed["rot"]["pelvis"] = Quaternion(Vector3.RIGHT, PI) * (prone_seed["rot"]["pelvis"] as Quaternion)
	prone_seed["pelvis_pos"] = _pelvis_local(Vector3(0, 0.145, 0))
	_overlay_grip(prone_seed, grip)

	# Sprint seed: tac_sprint contact frame + two-hand grip overlay.
	var sprint_seed := _seed_from(rifle.get_animation("tac_sprint"), 0.0)
	_overlay_grip(sprint_seed, grip)

	var lib := AnimationLibrary.new()
	var crawl_specs := {
		"prone_crawl_forward": ["forward", 1.6],
		"prone_crawl_backward": ["backward", 1.7],
		"prone_crawl_left": ["left", 1.8],
		"prone_crawl_right": ["right", 1.8],
	}
	for clip in crawl_specs:
		var kind: String = crawl_specs[clip][0]
		var length: float = crawl_specs[clip][1]
		var keys := 24
		var samples: Array = []
		for i in keys:
			var phase := float(i) / float(keys)
			samples.append([phase * length, _crawl_pose(prone_seed, kind, phase)])
		# Loop closure: final key is the first pose, bit for bit.
		samples.append([length, samples[0][1]])
		lib.add_animation(clip, _make_anim(samples, length, true))
		print("[author] %s len=%.2f loop keys=%d" % [clip, length, samples.size()])

	var stop_specs := {
		"sprint_stop": "forward",
		"sprint_stop_left": "left",
		"sprint_stop_right": "right",
	}
	for clip in stop_specs:
		var keys := _stop_keys(stop_specs[clip])
		var length: float = keys[keys.size() - 1][0]
		var samples: Array = []
		var steps := int(round(length * 60.0))
		for i in steps + 1:
			var t := length * float(i) / float(steps)
			samples.append([t, _stop_pose(sprint_seed, keys, t)])
		lib.add_animation(clip, _make_anim(samples, length, false))
		print("[author] %s len=%.2f keys=%d" % [clip, length, samples.size()])

	print("[author] worst IK target error/clamp: %.4f m" % _ik_worst)
	if _ik_worst > 0.02:
		_failures.append("IK target unreachable by %.3f m" % _ik_worst)
	var err := ResourceSaver.save(lib, OUT_PATH)
	if err != OK:
		_failures.append("ResourceSaver.save failed (%d)" % err)
	else:
		print("[author] saved ", OUT_PATH)

# ---------------------------------------------------------------- verify

func _pose_from_anim(anim: Animation, t: float) -> Dictionary:
	return _seed_from(anim, t) # same track-interpolation read

func _verify() -> void:
	var lib: AnimationLibrary = ResourceLoader.load(OUT_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	if lib == null:
		_failures.append("authored library missing/unloadable: " + OUT_PATH)
		return
	var names: Array = []
	for n in lib.get_animation_list():
		names.append(str(n))
	names.sort()
	var want := CLIP_NAMES.duplicate()
	want.sort()
	if names != want:
		_failures.append("clip set %s != expected %s" % [str(names), str(want)])
	print("[verify] clips: ", ", ".join(names))

	for clip in CLIP_NAMES:
		if not lib.has_animation(clip):
			continue
		var anim := lib.get_animation(clip)
		# Every track must resolve to a real bone on the UAL skeleton.
		var tracked := {}
		for tr in anim.get_track_count():
			var path := anim.track_get_path(tr)
			var bn := str(path.get_subname(0)) if path.get_subname_count() > 0 else ""
			if str(path.get_concatenated_names()) != SKEL_PATH or not bone_names.has(bn):
				_failures.append("%s track %d path %s does not resolve" % [clip, tr, str(path)])
			tracked[bn] = true
		if tracked.size() != 65:
			_failures.append("%s tracks %d bones, expected 65" % [clip, tracked.size()])

		var is_crawl: bool = clip.begins_with("prone_")
		var pelvis_y := Vector2(99, -99)
		var pelvis_xz := Vector2.ZERO # max |x|,|z| excursion (in-place check)
		var min_y := {"hand_l": 99.0, "hand_r": 99.0, "foot_l": 99.0, "foot_r": 99.0, "ball_l": 99.0, "ball_r": 99.0, "Head": 99.0, "lowerarm_l": 99.0, "lowerarm_r": 99.0, "calf_l": 99.0, "calf_r": 99.0}
		var range_z := {"hand_l": Vector2(99, -99), "hand_r": Vector2(99, -99), "foot_l": Vector2(99, -99), "foot_r": Vector2(99, -99)}
		var range_x := {"hand_l": Vector2(99, -99), "hand_r": Vector2(99, -99), "foot_l": Vector2(99, -99), "foot_r": Vector2(99, -99)}
		var grip_sep := Vector2(99, -99)
		var ball_l_min_t := 0.0
		var steps := 240
		for i in steps + 1:
			var t := anim.length * float(i) / float(steps)
			var g := _fk(_pose_from_anim(anim, t))
			var pelvis: Vector3 = (g["pelvis"] as Transform3D).origin
			pelvis_y.x = minf(pelvis_y.x, pelvis.y)
			pelvis_y.y = maxf(pelvis_y.y, pelvis.y)
			pelvis_xz.x = maxf(pelvis_xz.x, absf(pelvis.x))
			pelvis_xz.y = maxf(pelvis_xz.y, absf(pelvis.z))
			for bn in min_y:
				if (g[bn] as Transform3D).origin.y < min_y[bn]:
					min_y[bn] = (g[bn] as Transform3D).origin.y
					if bn == "ball_l":
						ball_l_min_t = t
			for bn in range_z:
				var p: Vector3 = (g[bn] as Transform3D).origin
				range_z[bn] = Vector2(minf(range_z[bn].x, p.z), maxf(range_z[bn].y, p.z))
				range_x[bn] = Vector2(minf(range_x[bn].x, p.x), maxf(range_x[bn].y, p.x))
			var sep: float = ((g["hand_l"] as Transform3D).origin - (g["hand_r"] as Transform3D).origin).length()
			grip_sep = Vector2(minf(grip_sep.x, sep), maxf(grip_sep.y, sep))

		# Loop continuity: first vs last key pose, every bone.
		var first := _pose_from_anim(anim, 0.0)
		var last := _pose_from_anim(anim, anim.length)
		# Loop closure from the stored keys themselves (interpolating at
		# t=length wraps on a looping clip, which would mask the keys).
		var max_gap := 0.0
		var pelvis_gap := 0.0
		for tr in anim.get_track_count():
			var kc := anim.track_get_key_count(tr)
			if kc < 2:
				continue
			if anim.track_get_type(tr) == Animation.TYPE_ROTATION_3D:
				var q0: Quaternion = anim.track_get_key_value(tr, 0)
				var q1: Quaternion = anim.track_get_key_value(tr, kc - 1)
				var d := clampf(absf(q0.dot(q1)), 0.0, 1.0)
				max_gap = maxf(max_gap, rad_to_deg(2.0 * acos(d)))
			elif anim.track_get_type(tr) == Animation.TYPE_POSITION_3D:
				pelvis_gap = (anim.track_get_key_value(tr, 0) as Vector3).distance_to(anim.track_get_key_value(tr, kc - 1))

		print("[verify] %-22s len=%.2f loop=%d tracks=%d pelvis_y=%.3f..%.3f |x|<=%.3f |z|<=%.3f min_y hand=%.3f/%.3f foot=%.3f/%.3f ball=%.3f/%.3f head=%.3f hand_sep=%.2f..%.2f loop_gap=%.4fdeg/%.4fm" % [
			clip, anim.length, anim.loop_mode, anim.get_track_count(),
			pelvis_y.x, pelvis_y.y, pelvis_xz.x, pelvis_xz.y,
			min_y["hand_l"], min_y["hand_r"], min_y["foot_l"], min_y["foot_r"],
			min_y["ball_l"], min_y["ball_r"], min_y["Head"],
			grip_sep.x, grip_sep.y, max_gap, pelvis_gap])
		print("[verify]   ball_l min at t=%.3f" % ball_l_min_t)
		print("[verify]   travel z: hand_l %.2f hand_r %.2f foot_l %.2f foot_r %.2f | travel x: hand_l %.2f hand_r %.2f foot_l %.2f foot_r %.2f" % [
			range_z["hand_l"].y - range_z["hand_l"].x, range_z["hand_r"].y - range_z["hand_r"].x,
			range_z["foot_l"].y - range_z["foot_l"].x, range_z["foot_r"].y - range_z["foot_r"].x,
			range_x["hand_l"].y - range_x["hand_l"].x, range_x["hand_r"].y - range_x["hand_r"].x,
			range_x["foot_l"].y - range_x["foot_l"].x, range_x["foot_r"].y - range_x["foot_r"].x])

		print("[verify]   min_y elbow=%.3f/%.3f knee=%.3f/%.3f" % [min_y["lowerarm_l"], min_y["lowerarm_r"], min_y["calf_l"], min_y["calf_r"]])
		for bn in ["hand_l", "hand_r", "foot_l", "foot_r", "ball_l", "ball_r", "lowerarm_l", "lowerarm_r", "calf_l", "calf_r"]:
			if min_y[bn] < -0.005:
				_failures.append("%s %s bone origin penetrates floor: y=%.3f" % [clip, bn, min_y[bn]])
		if is_crawl:
			if anim.loop_mode != Animation.LOOP_LINEAR:
				_failures.append(clip + " is not LOOP_LINEAR")
			if max_gap > 0.1 or pelvis_gap > 0.0001: # 0.04deg is .res key quantization
				_failures.append("%s loop not closed: %.3f deg / %.4f m" % [clip, max_gap, pelvis_gap])
			if pelvis_y.x < 0.10 or pelvis_y.y > 0.20:
				_failures.append("%s pelvis height %.3f..%.3f outside prone band" % [clip, pelvis_y.x, pelvis_y.y])
			if pelvis_xz.x > 0.06 or pelvis_xz.y > 0.04:
				_failures.append("%s not in-place: pelvis |x| %.3f |z| %.3f" % [clip, pelvis_xz.x, pelvis_xz.y])
			# Alternation must be measurable in the travel axis.
			var axis := range_x if (clip.ends_with("_left") or clip.ends_with("_right")) else range_z
			var lead_hand := "hand_l" if clip != "prone_crawl_right" else "hand_r"
			if axis[lead_hand].y - axis[lead_hand].x < 0.20:
				_failures.append("%s lead hand travel too small" % clip)
			if axis["foot_l"].y - axis["foot_l"].x < 0.15 or axis["foot_r"].y - axis["foot_r"].x < 0.15:
				_failures.append("%s feet do not alternate measurably" % clip)
		else:
			if anim.loop_mode != Animation.LOOP_NONE:
				_failures.append(clip + " should not loop")
			var start_y: float = (_fk(first)["pelvis"] as Transform3D).origin.y
			var end_y: float = (_fk(last)["pelvis"] as Transform3D).origin.y
			if start_y > 0.75 or end_y < 0.82:
				_failures.append("%s pelvis %.2f -> %.2f, expected sprint-low to standing" % [clip, start_y, end_y])
			if grip_sep.y > 0.45:
				_failures.append("%s hands leave the rifle: sep up to %.2f m" % [clip, grip_sep.y])

	# Playback smoke test through a real AnimationPlayer on the rig.
	var rig: Node = (load(RIG_PATH) as PackedScene).instantiate()
	root.add_child(rig)
	var player: AnimationPlayer = rig.get_node("AnimationPlayer")
	player.add_animation_library("authored", lib)
	for clip in CLIP_NAMES:
		var full: String = "authored/" + str(clip)
		if not player.has_animation(full):
			_failures.append("AnimationPlayer cannot resolve " + full)
			continue
		player.play(full)
		player.seek(lib.get_animation(clip).length * 0.5, true)
		player.pause()
		await process_frame
		await process_frame
		var pelvis_idx := skel.find_bone("pelvis")
		# `skel` belongs to the setup rig; find this rig's skeleton.
		var stack: Array = [rig]
		var rig_skel: Skeleton3D = null
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is Skeleton3D:
				rig_skel = n
			for c in n.get_children():
				stack.append(c)
		var played: Vector3 = rig_skel.get_bone_global_pose(pelvis_idx).origin
		var fk_pose := _fk(_pose_from_anim(lib.get_animation(clip), lib.get_animation(clip).length * 0.5))
		var expected: Vector3 = (fk_pose["pelvis"] as Transform3D).origin
		print("[verify] play %-22s pelvis played=%s fk=%s diff=%.4f" % [clip, str(played), str(expected), played.distance_to(expected)])
		if played.distance_to(expected) > 0.02:
			_failures.append("%s AnimationPlayer pose disagrees with FK by %.3f m" % [clip, played.distance_to(expected)])

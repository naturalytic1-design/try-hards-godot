## author_wz_clips.gd — WZ pack gap clips on the UAL 65-bone skeleton.
##
## Run (headless):
##   Godot --headless --path . -s tools/author_wz_clips.gd </dev/null
##   Godot --headless --path . -s tools/author_wz_clips.gd -- --probe
##   Godot --headless --path . -s tools/author_wz_clips.gd -- --verify
## Output: assets/characters/wz_library_ual.res (loaded as "wz"):
##   walk_to_sprint, sprint_stop_180,
##   pivot_left_90 / pivot_right_90 / pivot_left_180 / pivot_right_180,
##   ads_diagonal_forward_left/right, ads_diagonal_back_left/right (loops),
##   dive_recover, jump_land_light, jump_land_heavy,
##   tactical_sprint_loop (loop)
##
## METHOD (original keyframe/derivation authoring, no copied motion,
## no fake aliasing): same FK + two-bone-IK machinery as
## tools/author_prone_sprintstop.gd. Gait-transition/diagonal clips are
## phase-aligned pose blends of two real directional gaits (the blended
## footwork genuinely travels the diagonal / accelerates the stride);
## pivot/stop/dive-recover clips are IK keyframe tables with the pelvis
## yawing toward the new travel direction and re-squaring to the
## threat-facing stance the controller owns (body yaw is camera-owned,
## so a clip that ended facing backward would double-rotate in game).
## Every clip: 65 rotation tracks + pelvis position, in-place, UAL65.
extends SceneTree

const OUT_PATH := "res://assets/characters/wz_library_ual.res"
const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const SKEL_PATH := "Armature/Skeleton3D"
const CLIP_NAMES := [
	"walk_to_sprint", "sprint_stop_180",
	"pivot_left_90", "pivot_right_90", "pivot_left_180", "pivot_right_180",
	"ads_diagonal_forward_left", "ads_diagonal_forward_right",
	"ads_diagonal_back_left", "ads_diagonal_back_right",
	"dive_recover", "jump_land_light", "jump_land_heavy",
	"tactical_sprint_loop",
]
const FINGERS := ["index", "middle", "ring", "pinky", "thumb"]

var skel: Skeleton3D
var bone_names: Array[String] = []
var bone_parent: Array[int] = []
var rest_rot := {}
var rest_pos := {}
var _failures: Array[String] = []
var _ik_worst := 0.0
var libs := {}
var _ctx := ""

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	if not _setup_rig():
		quit(1)
		return
	for spec in [["ual", "ual_library"], ["rifle", "rifle_library_ual"],
			["shooter", "basic_shooter_library_ual"],
			["cinevva", "cinevva_library_ual"],
			["authored", "authored_library_ual"],
			["kevin", "kevin_library_ual"]]:
		libs[spec[0]] = load("res://assets/characters/%s.res" % spec[1])
	if "--probe" in args:
		_probe()
		quit(0)
		return
	if "--verify" in args:
		await _verify()
	else:
		_author()
		await _verify()
	if _failures.is_empty():
		print("[wz-author] OK")
		quit(0)
	else:
		for f in _failures:
			push_error("[wz-author] FAIL: " + f)
		quit(1)

func _setup_rig() -> bool:
	var packed: PackedScene = load(RIG_PATH)
	if packed == null:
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
		push_error("expected UAL 65-bone skeleton")
		return false
	for i in skel.get_bone_count():
		var bn := skel.get_bone_name(i)
		bone_names.append(bn)
		bone_parent.append(skel.get_bone_parent(i))
		rest_rot[bn] = skel.get_bone_rest(i).basis.get_rotation_quaternion()
		rest_pos[bn] = skel.get_bone_rest(i).origin
	return true

# ---------------------------------------------------------------- pose FK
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

func _delta(pose: Dictionary, bn: String, axis: Vector3, deg: float) -> void:
	if absf(deg) < 0.001:
		return
	var globals := _fk(pose)
	var q := Quaternion(axis.normalized(), deg_to_rad(deg)) * _global_rot(globals, bn)
	_set_global_rot(pose, bn, q)

func _aim(pose: Dictionary, bn: String, child: String, target: Vector3) -> void:
	var globals := _fk(pose)
	var origin: Vector3 = (globals[bn] as Transform3D).origin
	var cur: Vector3 = (globals[child] as Transform3D).origin - origin
	var want: Vector3 = target - origin
	if cur.length() < 0.0001 or want.length() < 0.0001:
		return
	var arc := Quaternion(cur.normalized(), want.normalized())
	_set_global_rot(pose, bn, arc * _global_rot(globals, bn))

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

func _ik(pose: Dictionary, upper: String, lower: String, end: String, target: Vector3, pole: Vector3) -> void:
	var l1: float = (rest_pos[lower] as Vector3).length()
	var l2: float = (rest_pos[end] as Vector3).length()
	var globals := _fk(pose)
	var root_pos: Vector3 = (globals[upper] as Transform3D).origin
	var to := target - root_pos
	if to.length() > (l1 + l2) * 0.995:
		if to.length() - (l1 + l2) * 0.995 > 0.02:
			print("[wz-author] IK clamp %s %s->%s over by %.3f" % [_ctx, upper, end, to.length() - (l1 + l2) * 0.995])
		_ik_worst = maxf(_ik_worst, to.length() - (l1 + l2) * 0.995)
		target = root_pos + to.normalized() * (l1 + l2) * 0.995
	var joint := _pole_joint(root_pos, target, l1, l2, pole)
	for _i in 3:
		_aim(pose, upper, lower, joint)
		_aim(pose, lower, end, target)
	var end_pos: Vector3 = (_fk(pose)[end] as Transform3D).origin
	_ik_worst = maxf(_ik_worst, end_pos.distance_to(target))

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

func _pelvis_local(desired_global: Vector3) -> Vector3:
	var root_global := Transform3D(Basis(rest_rot["root"]), rest_pos["root"])
	return root_global.affine_inverse() * desired_global

func _pelvis_global(pose: Dictionary) -> Vector3:
	var root_global := Transform3D(Basis(rest_rot["root"]), rest_pos["root"])
	return root_global * (pose["pelvis_pos"] as Vector3)

func _overlay_grip(pose: Dictionary, donor: Dictionary) -> void:
	for bn in bone_names:
		if bn.begins_with("hand_"):
			pose["rot"][bn] = donor["rot"][bn]
			continue
		for f in FINGERS:
			if bn.begins_with(f + "_"):
				pose["rot"][bn] = donor["rot"][bn]

func _pose_lerp(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	var rot := {}
	for bn in bone_names:
		rot[bn] = (a["rot"][bn] as Quaternion).slerp(b["rot"][bn], u)
	return {"rot": rot,
		"pelvis_pos": (a["pelvis_pos"] as Vector3).lerp(b["pelvis_pos"], u)}

func _smooth(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)

## Recenter pelvis XZ on the sample mean (gait surge oscillation
## stays, net offset goes — in-place loops must not drift the body).
func _recenter(samples: Array) -> Array:
	var mean := Vector2.ZERO
	for sample in samples:
		var g := _pelvis_global(sample[1])
		mean += Vector2(g.x, g.z)
	mean /= float(samples.size())
	for sample in samples:
		var g := _pelvis_global(sample[1])
		sample[1]["pelvis_pos"] = _pelvis_local(Vector3(g.x - mean.x, g.y, g.z - mean.y))
	return samples

func _clip(lib_name: String, clip: String) -> Animation:
	return (libs[lib_name] as AnimationLibrary).get_animation(clip)

## Phase (0..1) offset aligning clip B's foot_l height cycle to clip A's.
func _phase_align(a: Animation, b: Animation) -> float:
	var best := 0.0
	var best_err := 1e9
	for k in 64:
		var off := float(k) / 64.0
		var err := 0.0
		for i in 32:
			var p := float(i) / 32.0
			var ya: float = (_fk(_seed_from(a, p * a.length))["foot_l"] as Transform3D).origin.y
			var yb: float = (_fk(_seed_from(b, fmod(p + off, 1.0) * b.length))["foot_l"] as Transform3D).origin.y
			err += absf(ya - yb)
		if err < best_err:
			best_err = err
			best = off
	return best

# ---------------------------------------------------------------- probe
func _probe() -> void:
	for spec in [["shooter", "bs_walk"], ["shooter", "bs_rifle_run"],
			["shooter", "bs_walk_back"], ["shooter", "bs_strafe_left"],
			["shooter", "bs_strafe_right"], ["shooter", "bs_aim_idle"],
			["cinevva", "sprint_enter"], ["cinevva", "jump_land"],
			["cinevva", "jump_start"], ["rifle", "dive"],
			["rifle", "tac_sprint"], ["authored", "prone_crawl_forward"]]:
		var anim := _clip(spec[0], spec[1])
		var pel := Vector2(99, -99)
		var fl := Vector3(99, 99, 99)
		var fh := Vector3(-99, -99, -99)
		var sep := Vector2(99, -99)
		var min_y := 99.0
		for i in 61:
			var t := anim.length * float(i) / 60.0
			var g := _fk(_seed_from(anim, t))
			var p: Vector3 = (g["pelvis"] as Transform3D).origin
			pel = Vector2(minf(pel.x, p.y), maxf(pel.y, p.y))
			for bn in ["foot_l", "foot_r"]:
				var fp: Vector3 = (g[bn] as Transform3D).origin
				fl = Vector3(minf(fl.x, fp.x), minf(fl.y, fp.y), minf(fl.z, fp.z))
				fh = Vector3(maxf(fh.x, fp.x), maxf(fh.y, fp.y), maxf(fh.z, fp.z))
				min_y = minf(min_y, fp.y)
				min_y = minf(min_y, (g["ball_" + bn.substr(5)] as Transform3D).origin.y)
			var s: float = ((g["hand_l"] as Transform3D).origin - (g["hand_r"] as Transform3D).origin).length()
			sep = Vector2(minf(sep.x, s), maxf(sep.y, s))
		print("[probe] %s/%s len=%.3f pelvis_y=%.3f..%.3f foot_range=(%.2f,%.2f,%.2f) min_foot_y=%.3f hand_sep=%.2f..%.2f" % [
			spec[0], spec[1], anim.length, pel.x, pel.y,
			fh.x - fl.x, fh.y - fl.y, fh.z - fl.z, min_y, sep.x, sep.y])
		# pelvis-y profile (dip timing) for one-shots
		if spec[1] in ["jump_land", "dive", "sprint_enter"]:
			var prof := ""
			for i in 11:
				var t := anim.length * float(i) / 10.0
				var g := _fk(_seed_from(anim, t))
				prof += " %.2f" % (g["pelvis"] as Transform3D).origin.y
			print("[probe]   pelvis_y profile:%s" % prof)
	print("[probe] phase align walk->run %.3f walk->strafeL %.3f walk->strafeR %.3f back->strafeL %.3f" % [
		_phase_align(_clip("shooter", "bs_walk"), _clip("shooter", "bs_rifle_run")),
		_phase_align(_clip("shooter", "bs_walk"), _clip("shooter", "bs_strafe_left")),
		_phase_align(_clip("shooter", "bs_walk"), _clip("shooter", "bs_strafe_right")),
		_phase_align(_clip("shooter", "bs_walk_back"), _clip("shooter", "bs_strafe_left"))])

# ---------------------------------------------------------------- clips
func _make_anim(samples: Array, length: float, loop: bool) -> Animation:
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

## Rifle hands on chest-relative grip targets (stop-pose pattern).
func _grip_hands(pose: Dictionary, brace: float, lift: float = 0.0) -> void:
	# Chest-frame targets: the rifle follows the chest through yaw
	# (pivot clips yaw the pelvis >100 deg; world-axis targets would
	# out-reach the arms, measured 0.20 m clamp).
	var chest_xf: Transform3D = _fk(pose)["spine_03"]
	var chest: Vector3 = chest_xf.origin
	# Yaw-only chest frame (bone-local axes are not world axes).
	var fwd := Vector3(chest_xf.basis.z.x, 0, chest_xf.basis.z.z)
	if fwd.length() < 0.01:
		fwd = Vector3.BACK
	fwd = fwd.normalized()
	var left := Vector3.UP.cross(fwd)
	var off := Vector3(0, -0.035, 0.045) * brace + Vector3(0, lift, 0)
	var to_world := func(v: Vector3) -> Vector3:
		return chest + left * v.x + Vector3.UP * v.y + fwd * v.z
	_ik(pose, "upperarm_r", "lowerarm_r", "hand_r",
		to_world.call(Vector3(-0.14, -0.01, 0.15) + off), Vector3(-0.7, -1.0, -0.2))
	_ik(pose, "upperarm_l", "lowerarm_l", "hand_l",
		to_world.call(Vector3(0.0, 0.03, 0.40) + off), Vector3(0.4, -1.0, -0.2))

func _toe_target(foot: Vector3, pitch_deg: float) -> Vector3:
	var r := deg_to_rad(pitch_deg)
	return foot + Vector3(0, -sin(r), cos(r)) * 0.173

## walk_to_sprint: phase-aligned gait blend, cadence ramps walk->run.
func _walk_to_sprint() -> Animation:
	var walk := _clip("shooter", "bs_walk")
	var run := _clip("shooter", "bs_rifle_run")
	var off := _phase_align(walk, run)
	var length := 0.46
	var samples: Array = []
	var steps := 28
	# Common phase advances with cadence lerping 1/1.4 -> 1/0.733 cyc/s.
	var phase := 0.0
	for i in steps + 1:
		var t := length * float(i) / float(steps)
		var u := _smooth(t / length)
		if i > 0:
			var dt := length / float(steps)
			var cad := lerpf(1.0 / walk.length, 1.0 / run.length, u)
			phase += cad * dt
		var pw := _seed_from(walk, fmod(phase, 1.0) * walk.length)
		var pr := _seed_from(run, fmod(phase + off, 1.0) * run.length)
		var pose := _pose_lerp(pw, pr, u)
		# Source run ball dips 0.033 m under floor at plant; lift
		# the blend as the run gait takes over.
		pose["pelvis_pos"] = _pelvis_local(_pelvis_global(pose) + Vector3(0, 0.035 + 0.03 * u, 0))
		# Progressive forward lean + pelvis drive as sprint establishes.
		_delta(pose, "pelvis", Vector3.RIGHT, 6.0 * u)
		_delta(pose, "spine_02", Vector3.RIGHT, 4.0 * u)
		_delta(pose, "Head", Vector3.RIGHT, -5.0 * u)
		samples.append([t, pose])
	return _make_anim(_recenter(samples), length, false)

## ADS diagonal loop: 50/50 phase-aligned blend of the forward/back
## aim gait with the true strafe gait — feet travel diagonally.
func _ads_diagonal(forward: bool, left: bool) -> Animation:
	var axial := _clip("shooter", "bs_walk" if forward else "bs_walk_back")
	var strafe := _clip("shooter", "bs_strafe_left" if left else "bs_strafe_right")
	var off := _phase_align(axial, strafe)
	var length := 1.20
	var samples: Array = []
	var keys := 36
	for i in keys:
		var phase := float(i) / float(keys)
		var pa := _seed_from(axial, phase * axial.length)
		var ps := _seed_from(strafe, fmod(phase + off, 1.0) * strafe.length)
		var pose := _pose_lerp(pa, ps, 0.5)
		# Blended toe roll dips under floor; lift the loop.
		pose["pelvis_pos"] = _pelvis_local(_pelvis_global(pose) + Vector3(0, 0.04, 0))
		samples.append([phase * length, pose])
	samples.append([length, samples[0][1]])
	return _make_anim(_recenter(samples), length, true)

## Tactical sprint loop: run gait with deeper drive lean, lower pelvis,
## rifle carried higher/closer (chest-relative grip IK), stride swing
## exaggerated by thigh pitch proportional to foot offset.
func _tactical_loop(grip: Dictionary) -> Animation:
	var run := _clip("shooter", "bs_rifle_run")
	var length := run.length
	var samples: Array = []
	var keys := 44
	for i in keys:
		var phase := float(i) / float(keys)
		var pose := _seed_from(run, phase * length)
		var g := _fk(pose)
		var pelvis: Vector3 = (g["pelvis"] as Transform3D).origin
		pose["pelvis_pos"] = _pelvis_local(pelvis + Vector3(0, 0.08, 0.02))
		_delta(pose, "pelvis", Vector3.RIGHT, 8.0)
		_delta(pose, "spine_02", Vector3.RIGHT, 5.0)
		_delta(pose, "spine_03", Vector3.RIGHT, 3.0)
		_delta(pose, "Head", Vector3.RIGHT, -8.0)
		# Stride exaggeration: swing each thigh further along its
		# current fore/aft offset (periodic, seam preserved).
		for side in ["l", "r"]:
			var foot: Vector3 = (g["foot_" + side] as Transform3D).origin
			if foot.y > 0.12: # swing leg only; planted foot stays planted
				_delta(pose, "thigh_" + side, Vector3.RIGHT,
					clampf((foot.z - pelvis.z) * 14.0, -6.0, 6.0))
		_overlay_grip(pose, grip)
		_grip_hands(pose, 0.35, 0.045)
		samples.append([phase * length, pose])
	samples.append([length, samples[0][1]])
	return _make_anim(_recenter(samples), length, true)

## Jump land variants from the Cinevva land clip: light = shallow,
## quick dip (pose blended toward aim stance, compressed time);
## heavy = deeper pelvis drop + chest pitch + brace, longer recovery.
func _jump_land(heavy: bool, grip: Dictionary) -> Animation:
	var land := _clip("cinevva", "jump_land")
	var aim := _seed_from(_clip("shooter", "bs_aim_idle"), 0.0)
	var length := 0.58 if heavy else 0.34
	var samples: Array = []
	var steps := int(round(length * 60.0))
	for i in steps + 1:
		var t := length * float(i) / float(steps)
		var u := t / length
		# Source window: contact dip through recovery (skip preamble).
		var src_t := lerpf(0.10, 0.88, _smooth(u)) if heavy else lerpf(0.16, 0.72, _smooth(u))
		var pose := _seed_from(land, src_t)
		if not heavy:
			pose = _pose_lerp(pose, aim, 0.45)
		var src_g := _fk(pose)
		var plant_l: Vector3 = (src_g["foot_l"] as Transform3D).origin
		var plant_r: Vector3 = (src_g["foot_r"] as Transform3D).origin
		plant_l.y = maxf(plant_l.y, 0.09)
		plant_r.y = maxf(plant_r.y, 0.09)
		var dip := sin(PI * clampf(u, 0.0, 1.0))
		var pelvis := _pelvis_global(pose)
		pose["pelvis_pos"] = _pelvis_local(pelvis + Vector3(0,
			(-0.07 if heavy else -0.03) * dip, 0.02 * dip))
		_delta(pose, "spine_02", Vector3.RIGHT, (11.0 if heavy else 4.0) * dip)
		_delta(pose, "spine_03", Vector3.RIGHT, (8.0 if heavy else 3.0) * dip)
		_delta(pose, "Head", Vector3.RIGHT, (-9.0 if heavy else -3.0) * dip)
		# Feet stay planted while the pelvis dips (leg IK), toes roll.
		_ik(pose, "thigh_l", "calf_l", "foot_l", plant_l, Vector3(0.15, 0.1, 1.0))
		_ik(pose, "thigh_r", "calf_r", "foot_r", plant_r, Vector3(-0.15, 0.1, 1.0))
		_aim(pose, "foot_l", "ball_l", _toe_target(plant_l, 18.0 + 10.0 * dip))
		_aim(pose, "foot_r", "ball_r", _toe_target(plant_r, 18.0 + 10.0 * dip))
		_overlay_grip(pose, grip)
		_grip_hands(pose, (0.9 if heavy else 0.45) * dip)
		samples.append([t, pose])
	return _make_anim(_recenter(samples), length, false)

## Pivot / sprint-stop-180 keyframe table in a yawing frame.
## side: +1 = turn toward character left (+X), -1 = right.
## angle: 90 or 180. The pelvis yaws toward the new travel direction
## (peak ~65% of angle at mid-clip, chest lags, head stays threat-
## facing), the plant foot pivots in place, the free foot steps around
## and catches, then hips re-square into the staggered aim stance.
## sprint_stop_180 starts from the sprint contact pose at speed.
func _pivot(seed: Dictionary, grip: Dictionary, side: float,
		angle: float, length: float, sprinting: bool) -> Animation:
	# Keys: [t_frac, pelvis_y, pelvis_yaw_frac, chest_yaw_frac,
	#        foot_l, foot_r, toe_l, toe_r, pitch, brace]
	# Foot targets are in the yawing pelvis frame (rotated by yaw).
	var plant := 18.0
	var swing := 80.0
	var toeoff := 120.0
	var fin_l := Vector3(0.20, 0.10, 0.16)
	var fin_r := Vector3(-0.16, 0.10, -0.22)
	var start_l := Vector3(0.10, 0.10, 0.44) if sprinting else Vector3(0.16, 0.10, 0.10)
	var start_r := Vector3(-0.10, 0.30, -0.52) if sprinting else Vector3(-0.16, 0.10, -0.12)
	# Plant foot = turn side foot; free foot steps around it.
	var keys := [
		[0.00, 0.69 if sprinting else 0.84, 0.00, 0.00, start_l, start_r,
			plant, toeoff if sprinting else plant, 8.0 if sprinting else 2.0, 0.5 if sprinting else 0.15],
		[0.22, 0.64 if sprinting else 0.78, 0.30, 0.12,
			Vector3(0.14, 0.10, 0.30), Vector3(-0.12, 0.34, -0.18),
			plant, swing, 10.0, 0.9],
		[0.48, 0.66 if sprinting else 0.76, 0.65, 0.34,
			Vector3(0.18, 0.10, 0.18), Vector3(-0.20, 0.30, 0.22),
			plant, swing, 8.0, 0.8],
		[0.72, 0.74, 0.42, 0.26,
			Vector3(0.20, 0.26, 0.02), Vector3(-0.18, 0.10, 0.30),
			swing, plant, 3.0, 0.45],
		[1.00, 0.86, 0.06, 0.04, fin_l, fin_r, plant, plant, -4.0, 0.0],
	]
	if side < 0.0:
		# Right turn: plant the right foot, left foot steps around.
		# Authored separately (foot roles/timing swapped), not a
		# mirrored copy — grip targets stay chest-relative.
		keys = [
			[0.00, 0.69 if sprinting else 0.84, 0.00, 0.00, start_l, start_r,
				plant, toeoff if sprinting else plant, 8.0 if sprinting else 2.0, 0.5 if sprinting else 0.15],
			[0.22, 0.64 if sprinting else 0.78, 0.30, 0.12,
				Vector3(0.12, 0.32, -0.14), Vector3(-0.14, 0.10, 0.32),
				swing, plant, 10.0, 0.9],
			[0.48, 0.66 if sprinting else 0.76, 0.65, 0.34,
				Vector3(0.20, 0.28, 0.24), Vector3(-0.18, 0.10, 0.16),
				swing, plant, 8.0, 0.8],
			[0.72, 0.74, 0.42, 0.26,
				Vector3(0.18, 0.10, 0.32), Vector3(-0.20, 0.24, -0.02),
				plant, swing, 3.0, 0.45],
			[1.00, 0.86, 0.06, 0.04, fin_l, fin_r, plant, plant, -4.0, 0.0],
		]
	var samples: Array = []
	var steps := int(round(length * 60.0))
	for i in steps + 1:
		var t := length * float(i) / float(steps)
		var u := t / length
		var a: Array = keys[0]
		var b: Array = keys[keys.size() - 1]
		for k in keys.size() - 1:
			if u >= float(keys[k][0]) and u <= float(keys[k + 1][0]):
				a = keys[k]
				b = keys[k + 1]
				break
		var span := maxf(float(b[0]) - float(a[0]), 0.0001)
		var f := _smooth((u - float(a[0])) / span)
		var pelvis_y := lerpf(float(a[1]), float(b[1]), f)
		var yaw := side * angle * lerpf(float(a[2]), float(b[2]), f)
		var chest_yaw := side * angle * lerpf(float(a[3]), float(b[3]), f)
		var foot_l: Vector3 = (a[4] as Vector3).lerp(b[4], f)
		var foot_r: Vector3 = (a[5] as Vector3).lerp(b[5], f)
		var toe_l := lerpf(float(a[6]), float(b[6]), f)
		var toe_r := lerpf(float(a[7]), float(b[7]), f)
		var pitch := lerpf(float(a[8]), float(b[8]), f)
		var brace := lerpf(float(a[9]), float(b[9]), f)
		# Rotate foot targets with the pelvis frame.
		var rot_y := Basis(Vector3.UP, deg_to_rad(yaw))
		foot_l = rot_y * foot_l
		foot_r = rot_y * foot_r
		var pose := _copy_pose(seed)
		pose["pelvis_pos"] = _pelvis_local(Vector3(0.02 * side * sin(PI * u), pelvis_y, 0))
		_delta(pose, "pelvis", Vector3.UP, yaw)
		_delta(pose, "pelvis", Vector3.RIGHT, pitch * 0.3)
		_delta(pose, "pelvis", Vector3.BACK, -6.0 * side * sin(PI * u))
		# Chest lags the hips; head counter-yaws to stay threat-facing.
		_delta(pose, "spine_02", Vector3.UP, chest_yaw - yaw)
		_delta(pose, "spine_02", Vector3.RIGHT, pitch * 0.35)
		_delta(pose, "spine_03", Vector3.RIGHT, pitch * 0.35)
		_delta(pose, "neck_01", Vector3.UP, -chest_yaw * 0.7)
		_delta(pose, "Head", Vector3.UP, -chest_yaw * 0.3)
		_delta(pose, "Head", Vector3.RIGHT, -pitch * 0.4)
		_ik(pose, "thigh_l", "calf_l", "foot_l", foot_l, Vector3(0.15, 0.1, 1.0))
		_ik(pose, "thigh_r", "calf_r", "foot_r", foot_r, Vector3(-0.15, 0.1, 1.0))
		_aim(pose, "foot_l", "ball_l", rot_y * _toe_target((a[4] as Vector3).lerp(b[4], f), toe_l))
		_aim(pose, "foot_r", "ball_r", rot_y * _toe_target((a[5] as Vector3).lerp(b[5], f), toe_r))
		_overlay_grip(pose, grip)
		_grip_hands(pose, brace)
		samples.append([t, pose])
	return _make_anim(samples, length, false)

## Dive recover: prone (+Z) -> forearm push -> knee under -> crouch
## -> staggered aim stance. Distinct from prone exit (pose chain):
## starts in the dive-end sprawl, right hand keeps the rifle.
func _dive_recover(grip: Dictionary) -> Animation:
	var prone := _seed_from(_clip("authored", "prone_crawl_forward"), 0.0)
	var aim := _seed_from(_clip("shooter", "bs_aim_idle"), 0.0)
	var length := 0.78
	# Keys: [t_frac, pelvis, foot_l, foot_r, hand_l, chest_pitch]
	var keys := [
		[0.00, Vector3(0, 0.16, -0.05), Vector3(0.22, 0.07, -0.72),
			Vector3(-0.20, 0.07, -0.80), Vector3(0.30, 0.05, 0.52), -18.0],
		[0.30, Vector3(0.02, 0.30, -0.02), Vector3(0.24, 0.08, -0.55),
			Vector3(-0.22, 0.10, -0.62), Vector3(0.28, 0.05, 0.40), -8.0],
		[0.55, Vector3(0.0, 0.52, 0.02), Vector3(0.20, 0.10, 0.05),
			Vector3(-0.18, 0.12, -0.48), Vector3(0.14, 0.34, 0.30), 14.0],
		[0.78, Vector3(0, 0.72, 0.0), Vector3(0.20, 0.10, 0.16),
			Vector3(-0.16, 0.10, -0.24), Vector3(0.02, 0.72, 0.40), 8.0],
		[1.00, Vector3(0, 0.86, -0.02), Vector3(0.20, 0.10, 0.16),
			Vector3(-0.16, 0.10, -0.22), Vector3(0.0, 0.98, 0.42), 0.0],
	]
	var samples: Array = []
	var steps := int(round(length * 60.0))
	for i in steps + 1:
		var t := length * float(i) / float(steps)
		var u := t / length
		var a: Array = keys[0]
		var b: Array = keys[keys.size() - 1]
		for k in keys.size() - 1:
			if u >= float(keys[k][0]) and u <= float(keys[k + 1][0]):
				a = keys[k]
				b = keys[k + 1]
				break
		var span := maxf(float(b[0]) - float(a[0]), 0.0001)
		var f := _smooth((u - float(a[0])) / span)
		# Base pose blends prone -> aim; IK targets author the limbs.
		_ctx = "dive_recover u=%.2f" % u
		var pose := _pose_lerp(prone, aim, _smooth(clampf(u * 1.15, 0.0, 1.0)))
		pose["pelvis_pos"] = _pelvis_local((a[1] as Vector3).lerp(b[1], f))
		var pitch := lerpf(float(a[5]), float(b[5]), f)
		_delta(pose, "spine_02", Vector3.RIGHT, pitch * 0.5)
		_delta(pose, "spine_03", Vector3.RIGHT, pitch * 0.5)
		_delta(pose, "Head", Vector3.RIGHT, -pitch * 0.5 - 6.0 * (1.0 - u))
		var foot_l: Vector3 = (a[2] as Vector3).lerp(b[2], f)
		var foot_r: Vector3 = (a[3] as Vector3).lerp(b[3], f)
		var hand_l: Vector3 = (a[4] as Vector3).lerp(b[4], f)
		# Late keys are chest-relative (absolute targets out-reach
		# the arm once the chest rises).
		var chest0: Vector3 = (_fk(pose)["spine_03"] as Transform3D).origin
		hand_l = hand_l.lerp(chest0 + Vector3(0.0, 0.03, 0.40),
			_smooth(clampf((u - 0.45) / 0.4, 0.0, 1.0)))
		_ik(pose, "thigh_l", "calf_l", "foot_l", foot_l, Vector3(0.6, 0.4, 0.6))
		_ik(pose, "thigh_r", "calf_r", "foot_r", foot_r, Vector3(-0.6, 0.4, 0.6))
		_aim(pose, "foot_l", "ball_l", foot_l + Vector3(0.03, -0.03, -0.15))
		_aim(pose, "foot_r", "ball_r", foot_r + Vector3(-0.03, -0.03, -0.15))
		_ik(pose, "upperarm_l", "lowerarm_l", "hand_l", hand_l, Vector3(0.8, -0.6, -0.3))
		# Right hand: rifle drag on the ground, then up to the grip.
		var chest_xf: Transform3D = _fk(pose)["spine_03"]
		var fwd := Vector3(chest_xf.basis.z.x, 0, chest_xf.basis.z.z)
		fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.BACK
		var left := Vector3.UP.cross(fwd)
		var grip_r: Vector3 = chest_xf.origin + left * -0.14 + Vector3.UP * -0.01 + fwd * 0.15
		var drag := Vector3(-0.18, 0.06 + 0.80 * _smooth(u), 0.26)
		var hand_r := drag.lerp(grip_r, _smooth(clampf((u - 0.45) / 0.45, 0.0, 1.0)))
		_ik(pose, "upperarm_r", "lowerarm_r", "hand_r", hand_r, Vector3(-0.8, -0.6, -0.3))
		_overlay_grip(pose, grip)
		samples.append([t, pose])
	return _make_anim(samples, length, false)

func _author() -> void:
	var grip := _seed_from(_clip("ual", "Pistol_Aim_Neutral"), 0.0)
	var sprint_seed := _seed_from(_clip("rifle", "tac_sprint"), 0.0)
	var aim_seed := _seed_from(_clip("shooter", "bs_aim_idle"), 0.0)
	var lib := AnimationLibrary.new()
	_ctx = "walk_to_sprint"
	lib.add_animation("walk_to_sprint", _walk_to_sprint())
	_ctx = "sprint_stop_180"
	lib.add_animation("sprint_stop_180",
		_pivot(sprint_seed, grip, 1.0, 180.0, 0.62, true))
	_ctx = "pivot_left_90"
	lib.add_animation("pivot_left_90", _pivot(aim_seed, grip, 1.0, 90.0, 0.42, false))
	lib.add_animation("pivot_right_90", _pivot(aim_seed, grip, -1.0, 90.0, 0.42, false))
	lib.add_animation("pivot_left_180", _pivot(aim_seed, grip, 1.0, 180.0, 0.62, false))
	lib.add_animation("pivot_right_180", _pivot(aim_seed, grip, -1.0, 180.0, 0.62, false))
	_ctx = "ads_diagonal_forward_left"
	lib.add_animation("ads_diagonal_forward_left", _ads_diagonal(true, true))
	lib.add_animation("ads_diagonal_forward_right", _ads_diagonal(true, false))
	lib.add_animation("ads_diagonal_back_left", _ads_diagonal(false, true))
	lib.add_animation("ads_diagonal_back_right", _ads_diagonal(false, false))
	_ctx = "dive_recover"
	lib.add_animation("dive_recover", _dive_recover(grip))
	_ctx = "jump_land_light"
	lib.add_animation("jump_land_light", _jump_land(false, grip))
	lib.add_animation("jump_land_heavy", _jump_land(true, grip))
	_ctx = "tactical_sprint_loop"
	lib.add_animation("tactical_sprint_loop", _tactical_loop(grip))
	print("[wz-author] worst IK error/clamp: %.4f m" % _ik_worst)
	if _ik_worst > 0.02:
		_failures.append("IK target unreachable by %.3f m" % _ik_worst)
	var err := ResourceSaver.save(lib, OUT_PATH)
	if err != OK:
		_failures.append("ResourceSaver.save failed (%d)" % err)
	else:
		print("[wz-author] saved ", OUT_PATH)

# ---------------------------------------------------------------- verify
func _verify() -> void:
	var lib: AnimationLibrary = ResourceLoader.load(OUT_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	if lib == null:
		_failures.append("wz library missing/unloadable")
		return
	var names: Array = []
	for n in lib.get_animation_list():
		names.append(str(n))
	names.sort()
	var want := CLIP_NAMES.duplicate()
	want.sort()
	if names != want:
		_failures.append("clip set %s != expected %s" % [str(names), str(want)])
	for clip in CLIP_NAMES:
		if not lib.has_animation(clip):
			continue
		var anim := lib.get_animation(clip)
		var tracked := {}
		for tr in anim.get_track_count():
			var path := anim.track_get_path(tr)
			var bn := str(path.get_subname(0)) if path.get_subname_count() > 0 else ""
			if str(path.get_concatenated_names()) != SKEL_PATH or not bone_names.has(bn):
				_failures.append("%s track %d path %s does not resolve" % [clip, tr, str(path)])
			tracked[bn] = true
		if tracked.size() != 65:
			_failures.append("%s tracks %d bones, expected 65" % [clip, tracked.size()])
		var pel := Vector2(99, -99)
		var pel_xz := Vector2.ZERO
		var min_y := 99.0
		var sep := Vector2(99, -99)
		var foot_range := {"foot_l": [Vector3(99, 99, 99), Vector3(-99, -99, -99)],
			"foot_r": [Vector3(99, 99, 99), Vector3(-99, -99, -99)]}
		var yaw_range := Vector2(99, -99)
		for i in 241:
			var t := anim.length * float(i) / 240.0
			var g := _fk(_seed_from(anim, t))
			var p: Vector3 = (g["pelvis"] as Transform3D).origin
			pel = Vector2(minf(pel.x, p.y), maxf(pel.y, p.y))
			pel_xz.x = maxf(pel_xz.x, absf(p.x))
			pel_xz.y = maxf(pel_xz.y, absf(p.z))
			# Pelvis facing yaw from its global basis Z axis.
			var fwd: Vector3 = (g["pelvis"] as Transform3D).basis.z
			var yaw := rad_to_deg(atan2(fwd.x, fwd.z))
			yaw_range = Vector2(minf(yaw_range.x, yaw), maxf(yaw_range.y, yaw))
			for bn in ["hand_l", "hand_r", "foot_l", "foot_r", "ball_l", "ball_r"]:
				min_y = minf(min_y, (g[bn] as Transform3D).origin.y)
			for bn in foot_range:
				var fp: Vector3 = (g[bn] as Transform3D).origin
				foot_range[bn][0] = Vector3(minf(foot_range[bn][0].x, fp.x),
					minf(foot_range[bn][0].y, fp.y), minf(foot_range[bn][0].z, fp.z))
				foot_range[bn][1] = Vector3(maxf(foot_range[bn][1].x, fp.x),
					maxf(foot_range[bn][1].y, fp.y), maxf(foot_range[bn][1].z, fp.z))
			var s: float = ((g["hand_l"] as Transform3D).origin - (g["hand_r"] as Transform3D).origin).length()
			sep = Vector2(minf(sep.x, s), maxf(sep.y, s))
		# Loop closure from stored keys.
		var max_gap := 0.0
		for tr in anim.get_track_count():
			var kc := anim.track_get_key_count(tr)
			if kc < 2 or anim.track_get_type(tr) != Animation.TYPE_ROTATION_3D:
				continue
			var q0: Quaternion = anim.track_get_key_value(tr, 0)
			var q1: Quaternion = anim.track_get_key_value(tr, kc - 1)
			max_gap = maxf(max_gap, rad_to_deg(2.0 * acos(clampf(absf(q0.dot(q1)), 0.0, 1.0))))
		var fr_l: Vector3 = foot_range["foot_l"][1] - foot_range["foot_l"][0]
		var fr_r: Vector3 = foot_range["foot_r"][1] - foot_range["foot_r"][0]
		print("[wz-verify] %-28s len=%.3f loop=%d pelvis_y=%.3f..%.3f |xz|<=%.3f/%.3f min_y=%.3f hand_sep=%.2f..%.2f foot_travel L=(%.2f,%.2f) R=(%.2f,%.2f) pelvis_yaw=%.0f..%.0f loop_gap=%.3f" % [
			clip, anim.length, anim.loop_mode, pel.x, pel.y, pel_xz.x, pel_xz.y,
			min_y, sep.x, sep.y, fr_l.x, fr_l.z, fr_r.x, fr_r.z,
			yaw_range.x, yaw_range.y, max_gap])
		if min_y < -0.01:
			_failures.append("%s penetrates floor: min_y %.3f" % [clip, min_y])
		if pel_xz.x > 0.08:
			_failures.append("%s not in-place: pelvis |x| %.3f" % [clip, pel_xz.x])
		# Pelvis z surge +-0.10 is the source gait's in-place
		# oscillation (recentered on the mean), not drift.
		var looping: bool = clip.begins_with("ads_diagonal") or clip == "tactical_sprint_loop"
		if looping and anim.loop_mode != Animation.LOOP_LINEAR:
			_failures.append(clip + " is not LOOP_LINEAR")
		if looping and max_gap > 0.5: # .res quaternion quantization
			_failures.append("%s loop not closed: %.3f deg" % [clip, max_gap])
		if not looping and anim.loop_mode != Animation.LOOP_NONE:
			_failures.append(clip + " should not loop")
		if clip.begins_with("ads_diagonal"):
			if fr_l.x < 0.12 or fr_l.z < 0.12:
				_failures.append("%s foot travel not diagonal: L x=%.2f z=%.2f" % [clip, fr_l.x, fr_l.z])
		if clip.begins_with("pivot") or clip == "sprint_stop_180":
			var want_yaw := 55.0 if clip.ends_with("90") else 105.0
			if yaw_range.y - yaw_range.x < want_yaw:
				_failures.append("%s pelvis yaw travel %.0f deg < %.0f" % [clip, yaw_range.y - yaw_range.x, want_yaw])
			if sep.y > 0.50:
				_failures.append("%s hands leave rifle: sep %.2f" % [clip, sep.y])
		if clip == "dive_recover" and (pel.x > 0.25 or pel.y < 0.80):
			_failures.append("dive_recover pelvis %.2f..%.2f, expected prone->standing" % [pel.x, pel.y])
		if clip == "jump_land_heavy" and pel.x > 0.62:
			_failures.append("jump_land_heavy dip too shallow: pelvis min %.2f" % pel.x)
		if clip == "jump_land_light" and pel.x < 0.55:
			_failures.append("jump_land_light dip too deep: pelvis min %.2f" % pel.x)

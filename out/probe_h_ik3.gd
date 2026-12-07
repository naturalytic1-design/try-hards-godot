extends SceneTree
## TEMP probe (Stream H, v3): designed rifle hold via CCD IK.
## Design (from the measurements):
##   - Spine blade -30 deg about Y (left shoulder FORWARD, right
##     shoulder back — the previous +30 was backwards) + neck
##     counter-rotation +30 deg so the head stays on target.
##   - Butt against the (bladed) right shoulder; barrel at EYE level
##     (head Y - 0.05 — a cheek weld, which also shortens the right
##     arm's reach vs shoulder height); the prop roll puts the barrel
##     0.22 m above the wrist, so wrist Y = barrel Y - 0.22 and
##     wrist Z = shoulder_R.z + 0.455 (grip 0.455 m forward of butt).
##   - Left hand on the handguard (rear mesh z=0.45 and mid z=0.65
##     both tried); CCD is shoulder+elbow ONLY — the clavicle is NOT
##     a free joint (v2 let it spin 140 deg and fake the reach).
## Prints per arm: CCD error, reach as % of max (0.547), elbow angle
## (180 = straight; a rifle hold wants ~150-170), muzzle, head basis.
const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const MAX_REACH := 0.547

var _anim: CharacterAnimation
var _skel: Skeleton3D

func _init() -> void:
	var rig_scene: PackedScene = load(RIG_PATH) as PackedScene
	var anim := CharacterAnimation.new()
	root.add_child(anim)
	anim.setup(rig_scene)
	_anim = anim
	_skel = anim.skeleton
	var p: AnimationPlayer = anim.anim_player
	var idle: Animation = p.get_animation("extra/Idle")
	var aim: Animation = p.get_animation("Pistol_Aim_Neutral")
	var jump: Animation = p.get_animation("jumpfix/JumpFixed")
	print("[ik3] === AIM ===")
	_solve(aim, idle, 0.08, "aim")
	print("[ik3] === JUMP ===")
	_solve(jump, null, 0.6, "jump")
	print("[ik3] DONE")
	quit(0)

func _bone_local_ovr(anim: Animation, idx: int, t: float, ovr: Dictionary) -> Transform3D:
	var rest: Transform3D = _skel.get_bone_rest(idx)
	var pos: Vector3 = rest.origin
	var rot: Quaternion = rest.basis.get_rotation_quaternion()
	var scl: Vector3 = rest.basis.get_scale()
	var bone_name: String = _skel.get_bone_name(idx)
	if ovr.has(bone_name):
		rot = ovr[bone_name]
	elif anim != null:
		for ti in range(anim.get_track_count()):
			if not str(anim.track_get_path(ti)).ends_with(":" + bone_name):
				continue
			var type: int = anim.track_get_type(ti)
			if type == Animation.TYPE_POSITION_3D:
				pos = anim.position_track_interpolate(ti, t)
			elif type == Animation.TYPE_ROTATION_3D:
				rot = anim.rotation_track_interpolate(ti, t)
			elif type == Animation.TYPE_SCALE_3D:
				scl = anim.scale_track_interpolate(ti, t)
	return Transform3D(Basis(rot).scaled(scl), pos)

func _in_upper(idx: int) -> bool:
	var spine := _skel.find_bone("spine_01")
	var p := idx
	while p != -1:
		if p == spine:
			return true
		p = _skel.get_bone_parent(p)
	return false

func _bone_global_ovr(anim: Animation, base_anim: Animation, bone: String, t: float, ovr: Dictionary) -> Transform3D:
	var idx := _skel.find_bone(bone)
	if idx < 0:
		return Transform3D()
	var use: Animation = anim
	if base_anim != null and not _in_upper(idx):
		use = base_anim
	var local := _bone_local_ovr(use, idx, t, ovr)
	var parent := _skel.get_bone_parent(idx)
	if parent < 0:
		return local
	return _bone_global_ovr(anim, base_anim, _skel.get_bone_name(parent), t, ovr) * local

func _set_hand_orientation(anim: Animation, base_anim: Animation, t: float, ovr: Dictionary, hand_bone: String, parent_bone: String, desired: Basis) -> void:
	var pg: Basis = _bone_global_ovr(anim, base_anim, parent_bone, t, ovr).basis.orthonormalized()
	var q_parent: Quaternion = pg.get_rotation_quaternion()
	var q_des: Quaternion = desired.orthonormalized().get_rotation_quaternion()
	ovr[hand_bone] = q_parent.inverse() * q_des

func _ccd(anim: Animation, base_anim: Animation, t: float, ovr: Dictionary, joints: Array, end_bone: String, target: Vector3, iters: int = 100) -> float:
	var err := 999.0
	for it in range(iters):
		var wrist: Vector3 = _bone_global_ovr(anim, base_anim, end_bone, t, ovr).origin
		err = wrist.distance_to(target)
		if err < 0.005:
			break
		for j in range(joints.size() - 1, -1, -1):
			var joint: String = joints[j]
			var jg := _bone_global_ovr(anim, base_anim, joint, t, ovr)
			var w2: Vector3 = _bone_global_ovr(anim, base_anim, end_bone, t, ovr).origin
			var a: Vector3 = (w2 - jg.origin)
			var b: Vector3 = (target - jg.origin)
			if a.length() < 0.001 or b.length() < 0.001:
				continue
			a = a.normalized()
			b = b.normalized()
			if a.angle_to(b) < 0.001:
				continue
			var q_world := Quaternion(a, b)
			var parent := _skel.get_bone_parent(_skel.find_bone(joint))
			var pg: Basis = Basis.IDENTITY
			if parent >= 0:
				pg = _bone_global_ovr(anim, base_anim, _skel.get_bone_name(parent), t, ovr).basis.orthonormalized()
			var d: Quaternion = (pg.inverse() * Basis(q_world) * pg).get_rotation_quaternion()
			var old_q: Quaternion = _bone_local_ovr(anim, _skel.find_bone(joint), t, ovr).basis.orthonormalized().get_rotation_quaternion()
			ovr[joint] = d * old_q
	return err

func _elbow_angle(anim: Animation, base_anim: Animation, t: float, ovr: Dictionary, side: String) -> float:
	var sh := _bone_global_ovr(anim, base_anim, "upperarm_" + side, t, ovr).origin
	var el := _bone_global_ovr(anim, base_anim, "lowerarm_" + side, t, ovr).origin
	var wr := _bone_global_ovr(anim, base_anim, "hand_" + side, t, ovr).origin
	var a: Vector3 = (el - sh).normalized()
	var b: Vector3 = (wr - el).normalized()
	return rad_to_deg(a.angle_to(b))

func _solve(clip: Animation, base: Animation, t: float, label: String) -> void:
	var ovr := {}
	var hr0 := _bone_global_ovr(clip, base, "hand_r", t, ovr)
	var head_y: float = _bone_global_ovr(clip, base, "Head", t, ovr).origin.y
	var sh_r0 := _bone_global_ovr(clip, base, "upperarm_r", t, ovr).origin
	var sh_l0 := _bone_global_ovr(clip, base, "upperarm_l", t, ovr).origin
	print("[ik3] %s before: handR=%s headY=%.2f shoulderR=%s shoulderL=%s" % [label, _f(hr0.origin), head_y, _f(sh_r0), _f(sh_l0)])
	# Blade -30 deg (left shoulder forward) + neck +30 to keep the head
	# on target. (v2 used +30, which moved the left shoulder BACK.)
	var spine_q: Quaternion = _bone_local_ovr(clip, _skel.find_bone("spine_01"), t, ovr).basis.orthonormalized().get_rotation_quaternion()
	ovr["spine_01"] = Quaternion(Vector3(0, 1, 0), deg_to_rad(-30.0)) * spine_q
	var neck_q: Quaternion = _bone_local_ovr(clip, _skel.find_bone("neck_01"), t, ovr).basis.orthonormalized().get_rotation_quaternion()
	ovr["neck_01"] = Quaternion(Vector3(0, 1, 0), deg_to_rad(30.0)) * neck_q
	var head0 := _bone_global_ovr(clip, base, "Head", t, {}).basis
	var head1 := _bone_global_ovr(clip, base, "Head", t, ovr).basis
	print("[ik3] %s BLADE: headZ before=%s after=%s shoulderR=%s shoulderL=%s" % [
		label, _f(head0.z), _f(head1.z),
		_f(_bone_global_ovr(clip, base, "upperarm_r", t, ovr).origin),
		_f(_bone_global_ovr(clip, base, "upperarm_l", t, ovr).origin)])
	# RIGHT wrist: butt at the bladed right shoulder, barrel at eye
	# level (head Y - 0.05), wrist 0.22 below the barrel, grip 0.455
	# forward of the butt.
	var sh_r1 := _bone_global_ovr(clip, base, "upperarm_r", t, ovr).origin
	var barrel_y: float = head_y - 0.05
	var target_r := Vector3(sh_r1.x, barrel_y - 0.22, sh_r1.z + 0.455)
	var reach_r: float = sh_r1.distance_to(target_r)
	var err_r: float = _ccd(clip, base, t, ovr, ["upperarm_r", "lowerarm_r"], "hand_r", target_r)
	_set_hand_orientation(clip, base, t, ovr, "hand_r", "lowerarm_r", Basis(Vector3(-1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, 1)))
	var hr1 := _bone_global_ovr(clip, base, "hand_r", t, ovr)
	print("[ik3] %s RIGHT: target=%s reach=%.3f (%.0f%%) err=%.4f elbow=%.0f deg wrist=%s basisY=%s basisZ=%s" % [
		label, _f(target_r), reach_r, 100.0 * reach_r / MAX_REACH, err_r,
		180.0 - _elbow_angle(clip, base, t, ovr, "r"), _f(hr1.origin), _f(hr1.basis.y), _f(hr1.basis.z)])
	# LEFT wrist: handguard from the solved right wrist (rolled prop).
	# Try REAR (mesh z=0.45, local (0,-0.199,0.138)) and MID (z=0.65).
	var ly := Vector3(0, 1, 0.25).normalized()
	var lz := Vector3(0, 0, 1)
	var lx := ly.cross(lz).normalized()
	lz = lx.cross(ly).normalized()
	var des_l := Basis(lx, ly, lz)
	for spec in [["REAR", Vector3(0, -0.199, 0.138)], ["MID", Vector3(0, -0.199, 0.250)]]:
		var ovr2 := ovr.duplicate()
		var fore: Vector3 = hr1 * (spec[1] as Vector3)
		var target_l: Vector3 = fore + Vector3(0, -0.05, 0)
		var sh_l1 := _bone_global_ovr(clip, base, "upperarm_l", t, ovr2).origin
		var reach_l: float = sh_l1.distance_to(target_l)
		var err_l: float = _ccd(clip, base, t, ovr2, ["upperarm_l", "lowerarm_l"], "hand_l", target_l)
		_set_hand_orientation(clip, base, t, ovr2, "hand_l", "lowerarm_l", des_l)
		var hl1 := _bone_global_ovr(clip, base, "hand_l", t, ovr2)
		print("[ik3] %s LEFT-%s: fore=%s target=%s reach=%.3f (%.0f%%) err=%.4f elbow=%.0f deg wrist=%s basisY=%s basisZ=%s" % [
			label, String(spec[0]), _f(fore), _f(target_l), reach_l, 100.0 * reach_l / MAX_REACH, err_l,
			180.0 - _elbow_angle(clip, base, t, ovr2, "l"), _f(hl1.origin), _f(hl1.basis.y), _f(hl1.basis.z)])
		if String(spec[0]) == "REAR":
			var muzzle: float = rad_to_deg((hr1.basis * Vector3(0, 0, 1)).normalized().angle_to(Vector3(0, 0, 1)))
			print("[ik3] %s FINAL (REAR): muzzle=%.1f deg L->fore=%.3f L-R=%.3f" % [label, muzzle, hl1.origin.distance_to(fore), hr1.origin.distance_to(hl1.origin)])
			print("[ik3] %s SOLVED QUATS (REAR):" % label)
			for b in ["spine_01", "neck_01", "upperarm_r", "lowerarm_r", "hand_r", "upperarm_l", "lowerarm_l", "hand_l"]:
				if ovr2.has(b):
					var q: Quaternion = ovr2[b]
					print("[ik3]   %-12s (%.4f, %.4f, %.4f, %.4f)" % [b, q.x, q.y, q.z, q.w])

func _f(v: Vector3) -> String:
	return "(%.2f,%.2f,%.2f)" % [v.x, v.y, v.z]

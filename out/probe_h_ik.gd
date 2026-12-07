extends SceneTree
## TEMP probe (Stream H): CCD two-bone IK for the rifle grip.
## Solves the arm chains (shoulder + elbow, optionally clavicle) to
## place the wrists on the weapon, from the authored aim pose:
##   RIGHT wrist -> (x, shoulder_y - 0.22, z - 0.05): after the 180 deg
##     prop roll the barrel sits 0.22 m ABOVE the wrist, so the wrist
##     at shoulder height - 0.22 puts the barrel at shoulder height.
##   LEFT wrist -> the handguard REAR (mesh z=0.45) computed from the
##     solved right wrist + the rolled-prop geometry, with a spine
##     blade (30 deg) + neck counter-rotation + clavicle forward.
## FK-with-overrides mirrors CharacterAnimation.sample_bone_global
## (upper body from `clip`, lower from `base`). Quat math uses
## ORTHONORMALIZED bases (the sampled globals carry import scale).
const RIG_PATH := "res://assets/characters/character-ual-standard.glb"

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
	# Diagnose: rest scales up the chain (is the import scale baked in?).
	for b in ["root", "pelvis", "spine_01", "upperarm_r", "lowerarm_r", "hand_r"]:
		var idx := _skel.find_bone(b)
		if idx >= 0:
			var rb: Basis = _skel.get_bone_rest(idx).basis
			print("[ik] rest %s scale=%s det=%.3f" % [b, _f(rb.get_scale()), rb.determinant()])
	var idle: Animation = p.get_animation("extra/Idle")
	var aim: Animation = p.get_animation("Pistol_Aim_Neutral")
	var jump: Animation = p.get_animation("jumpfix/JumpFixed")
	print("[ik] === AIM (raw Pistol_Aim_Neutral over Idle) ===")
	_solve_aim(aim, idle, 0.08)
	print("[ik] === JUMP (jumpfix/JumpFixed) ===")
	_solve_jump(jump, 0.6)
	print("[ik] DONE")
	quit(0)

# --- FK with rotation overrides (mirrors sample_bone_global) ---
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

# Set a hand bone's local quat so its GLOBAL basis equals `desired`
# (orthonormalized quat composition — the sampled globals carry scale).
func _set_hand_orientation(anim: Animation, base_anim: Animation, t: float, ovr: Dictionary, hand_bone: String, parent_bone: String, desired: Basis) -> void:
	var pg: Basis = _bone_global_ovr(anim, base_anim, parent_bone, t, ovr).basis.orthonormalized()
	var q_parent: Quaternion = pg.get_rotation_quaternion()
	var q_des: Quaternion = desired.orthonormalized().get_rotation_quaternion()
	ovr[hand_bone] = q_parent.inverse() * q_des

# --- CCD: rotate joints (distal->proximal) to bring `end_bone` to `target`.
func _ccd(anim: Animation, base_anim: Animation, t: float, ovr: Dictionary, joints: Array, end_bone: String, target: Vector3, iters: int = 80) -> float:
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

func _des_r() -> Basis:
	# Right-hand rifle-grip basis: fingers down, palm inward, +Z forward
	# (measured on aimfix/AimFixed: X~(-1,0,0) Y~(0,-1,0) Z~(0,0,1)).
	return Basis(Vector3(-1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, 1))

func _des_l() -> Basis:
	# Left hand on the handguard from below: fingers UP toward the
	# barrel, +Z forward. Y=(0,1,0.25)n, Z=(0,0,1), X=YxZ.
	var ly := Vector3(0, 1, 0.25).normalized()
	var lz := Vector3(0, 0, 1)
	var lx := ly.cross(lz).normalized()
	lz = lx.cross(ly).normalized()
	return Basis(lx, ly, lz)

func _solve_aim(aim: Animation, idle: Animation, t: float) -> void:
	var ovr := {}
	var hr0 := _bone_global_ovr(aim, idle, "hand_r", t, ovr)
	var hl0 := _bone_global_ovr(aim, idle, "hand_l", t, ovr)
	var sh_r0 := _bone_global_ovr(aim, idle, "upperarm_r", t, ovr).origin
	var sh_l0 := _bone_global_ovr(aim, idle, "upperarm_l", t, ovr).origin
	print("[ik] aim before: handR=%s handL=%s shoulderR=%s shoulderL=%s" % [_f(hr0.origin), _f(hl0.origin), _f(sh_r0), _f(sh_l0)])
	# Spine blade 30 deg + neck counter-rotation FIRST (it moves both
	# shoulders, so the arms are solved after it).
	var spine_q: Quaternion = _bone_local_ovr(aim, _skel.find_bone("spine_01"), t, ovr).basis.orthonormalized().get_rotation_quaternion()
	ovr["spine_01"] = Quaternion(Vector3(0, 1, 0), deg_to_rad(30.0)) * spine_q
	var neck_q: Quaternion = _bone_local_ovr(aim, _skel.find_bone("neck_01"), t, ovr).basis.orthonormalized().get_rotation_quaternion()
	ovr["neck_01"] = Quaternion(Vector3(0, 1, 0), deg_to_rad(-30.0)) * neck_q
	var head0 := _bone_global_ovr(aim, idle, "Head", t, {}).basis
	var head1 := _bone_global_ovr(aim, idle, "Head", t, ovr).basis
	print("[ik] aim BLADE: head basisZ before=%s after=%s (want ~(0,0,1))" % [_f(head0.z), _f(head1.z)])
	# RIGHT wrist target: shoulder height - 0.22, 0.05 m back.
	var sh_r1 := _bone_global_ovr(aim, idle, "upperarm_r", t, ovr).origin
	var target_r: Vector3 = Vector3(hr0.origin.x, sh_r1.y - 0.22, hr0.origin.z - 0.05)
	var err_r: float = _ccd(aim, idle, t, ovr, ["upperarm_r", "lowerarm_r"], "hand_r", target_r)
	_set_hand_orientation(aim, idle, t, ovr, "hand_r", "lowerarm_r", _des_r())
	var hr1 := _bone_global_ovr(aim, idle, "hand_r", t, ovr)
	print("[ik] aim RIGHT: target=%s err=%.4f wrist=%s basisY=%s basisZ=%s" % [_f(target_r), err_r, _f(hr1.origin), _f(hr1.basis.y), _f(hr1.basis.z)])
	# LEFT wrist target: handguard REAR from the solved right wrist.
	# Rolled prop: foregrip local (0,-0.199,0.138) (mesh z=0.45).
	var fore: Vector3 = hr1 * Vector3(0, -0.199, 0.138)
	var target_l: Vector3 = fore + Vector3(0, -0.05, 0)
	var sh_l1 := _bone_global_ovr(aim, idle, "upperarm_l", t, ovr).origin
	print("[ik] aim LEFT: fore=%s target=%s shoulderL=%s ->target=%.3f (max 0.547)" % [_f(fore), _f(target_l), _f(sh_l1), sh_l1.distance_to(target_l)])
	var err_l: float = _ccd(aim, idle, t, ovr, ["clavicle_l", "upperarm_l", "lowerarm_l"], "hand_l", target_l)
	_set_hand_orientation(aim, idle, t, ovr, "hand_l", "lowerarm_l", _des_l())
	var hl1 := _bone_global_ovr(aim, idle, "hand_l", t, ovr)
	print("[ik] aim LEFT: err=%.4f wrist=%s basisY=%s basisZ=%s" % [err_l, _f(hl1.origin), _f(hl1.basis.y), _f(hl1.basis.z)])
	var muzzle: float = rad_to_deg((hr1.basis * Vector3(0, 0, 1)).normalized().angle_to(Vector3(0, 0, 1)))
	print("[ik] aim FINAL: muzzle=%.1f deg L->fore=%.3f L-R=%.3f" % [muzzle, hl1.origin.distance_to(fore), hr1.origin.distance_to(hl1.origin)])
	print("[ik] aim SOLVED QUATS:")
	for b in ["spine_01", "neck_01", "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r", "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l"]:
		if ovr.has(b):
			var q: Quaternion = ovr[b]
			print("[ik]   %-12s (%.4f, %.4f, %.4f, %.4f)" % [b, q.x, q.y, q.z, q.w])

func _solve_jump(jump: Animation, t: float) -> void:
	var ovr := {}
	var hr0 := _bone_global_ovr(jump, null, "hand_r", t, ovr)
	var sh_r0 := _bone_global_ovr(jump, null, "upperarm_r", t, ovr).origin
	var sh_l0 := _bone_global_ovr(jump, null, "upperarm_l", t, ovr).origin
	print("[ik] jump before: handR=%s shoulderR=%s shoulderL=%s" % [_f(hr0.origin), _f(sh_r0), _f(sh_l0)])
	var spine_q: Quaternion = _bone_local_ovr(jump, _skel.find_bone("spine_01"), t, ovr).basis.orthonormalized().get_rotation_quaternion()
	ovr["spine_01"] = Quaternion(Vector3(0, 1, 0), deg_to_rad(30.0)) * spine_q
	var neck_q: Quaternion = _bone_local_ovr(jump, _skel.find_bone("neck_01"), t, ovr).basis.orthonormalized().get_rotation_quaternion()
	ovr["neck_01"] = Quaternion(Vector3(0, 1, 0), deg_to_rad(-30.0)) * neck_q
	var sh_r1 := _bone_global_ovr(jump, null, "upperarm_r", t, ovr).origin
	var target_r: Vector3 = Vector3(hr0.origin.x, sh_r1.y - 0.22, hr0.origin.z - 0.05)
	var err_r: float = _ccd(jump, null, t, ovr, ["upperarm_r", "lowerarm_r"], "hand_r", target_r)
	_set_hand_orientation(jump, null, t, ovr, "hand_r", "lowerarm_r", _des_r())
	var hr1 := _bone_global_ovr(jump, null, "hand_r", t, ovr)
	print("[ik] jump RIGHT: target=%s err=%.4f wrist=%s basisY=%s basisZ=%s" % [_f(target_r), err_r, _f(hr1.origin), _f(hr1.basis.y), _f(hr1.basis.z)])
	var fore: Vector3 = hr1 * Vector3(0, -0.199, 0.138)
	var target_l: Vector3 = fore + Vector3(0, -0.05, 0)
	var sh_l1 := _bone_global_ovr(jump, null, "upperarm_l", t, ovr).origin
	print("[ik] jump LEFT: fore=%s target=%s shoulderL=%s ->target=%.3f (max 0.547)" % [_f(fore), _f(target_l), _f(sh_l1), sh_l1.distance_to(target_l)])
	var err_l: float = _ccd(jump, null, t, ovr, ["clavicle_l", "upperarm_l", "lowerarm_l"], "hand_l", target_l)
	_set_hand_orientation(jump, null, t, ovr, "hand_l", "lowerarm_l", _des_l())
	var hl1 := _bone_global_ovr(jump, null, "hand_l", t, ovr)
	var muzzle: float = rad_to_deg((hr1.basis * Vector3(0, 0, 1)).normalized().angle_to(Vector3(0, 0, 1)))
	print("[ik] jump LEFT: err=%.4f wrist=%s basisY=%s basisZ=%s" % [err_l, _f(hl1.origin), _f(hl1.basis.y), _f(hl1.basis.z)])
	print("[ik] jump FINAL: muzzle=%.1f deg L->fore=%.3f L-R=%.3f" % [muzzle, hl1.origin.distance_to(fore), hr1.origin.distance_to(hl1.origin)])

func _f(v: Vector3) -> String:
	return "(%.2f,%.2f,%.2f)" % [v.x, v.y, v.z]

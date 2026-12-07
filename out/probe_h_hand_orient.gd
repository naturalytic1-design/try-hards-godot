extends SceneTree
## TEMP probe (Stream H): settle the hand/rifle orientation question.
## Prints hand_r basis axes + fingertip vectors in the aim pose and in
## the rest (TPose) pose, so we can tell whether the rifle's barrel
## sits above the hand (correct) or below it (upside-down), and which
## way the fingers point.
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
	var aim: Animation = p.get_animation("aimfix/AimFixed")
	var idle: Animation = p.get_animation("extra/Idle")
	var tpose: Animation = p.get_animation("extra/A_TPose") if p.has_animation("extra/A_TPose") else null
	print("[hand] tpose clip: %s" % ("found" if tpose != null else "MISSING"))
	_report("aim", aim, idle, 0.08)
	_report("fire", p.get_animation("aimfix/FireFixed"), idle, 0.3)
	if tpose != null:
		_report("tpose", tpose, null, 0.0)
	print("[hand] DONE")
	quit(0)

func _report(label: String, clip: Animation, base: Animation, t: float) -> void:
	var hr := CharacterAnimation.sample_bone_global(clip, base, _skel, "hand_r", t)
	var hl := CharacterAnimation.sample_bone_global(clip, base, _skel, "hand_l", t)
	var mid_r := CharacterAnimation.sample_bone_global(clip, base, _skel, "middle_02_r", t).origin
	var mid_l := CharacterAnimation.sample_bone_global(clip, base, _skel, "middle_02_l", t).origin
	var th_r := CharacterAnimation.sample_bone_global(clip, base, _skel, "thumb_01_r", t).origin
	var fa_r := CharacterAnimation.sample_bone_global(clip, base, _skel, "lowerarm_r", t).origin
	print("[hand] %s hand_r origin=%s basisX=%s basisY=%s basisZ=%s" % [label, _f(hr.origin), _f(hr.basis.x), _f(hr.basis.y), _f(hr.basis.z)])
	print("[hand] %s hand_l origin=%s basisX=%s basisY=%s basisZ=%s" % [label, _f(hl.origin), _f(hl.basis.x), _f(hl.basis.y), _f(hl.basis.z)])
	print("[hand] %s fingers: wrist->midR=%s wrist->midL=%s wrist->thumbR=%s forearm->wristR=%s" % [
		label, _f(mid_r - hr.origin), _f(mid_l - hl.origin), _f(th_r - hr.origin), _f(hr.origin - fa_r)])
	# Rifle points in skeleton space (prop rotation ZERO, scale 0.556):
	# barrel line point at grip z: local (0,0.221,0); grip centre (0,0.054,0);
	# foregrip (0,0.199,0.250); muzzle (0,0.221,0.455); butt (0,0.210,-0.455).
	for pt in [[ "barrel@ grip", Vector3(0, 0.221, 0.0)], ["gripCtr", Vector3(0, 0.054, 0.0)], ["foregrip", Vector3(0, 0.199, 0.250)], ["muzzle", Vector3(0, 0.221, 0.455)], ["butt", Vector3(0, 0.210, -0.455)]]:
		var wp: Vector3 = hr * (pt[1] as Vector3)
		print("[hand] %s rifle %-12s world=%s (rel wrist %s)" % [label, String(pt[0]), _f(wp), _f(wp - hr.origin)])

func _f(v: Vector3) -> String:
	return "(%.2f,%.2f,%.2f)" % [v.x, v.y, v.z]

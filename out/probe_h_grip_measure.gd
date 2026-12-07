extends SceneTree
## TEMP probe (Stream H): MEASURE the rifle grip in every key state
## BEFORE fixing it. For each state it prints:
##   hand_r / hand_l origins, hand-to-hand distance
##   grip point G (pistol grip centre, from the rifle mesh profile:
##     mesh (0,-0.10,0.20) -> hand space (0,0.054,-0.001)) and
##     hand_r->G distance (right hand on the pistol grip?)
##   foregrip point F (handguard underside, mesh (0,0.16,0.65) ->
##     hand space (0,0.199,0.250)) and hand_l->F distance (left hand
##     on the foregrip?), plus the travel the left hand needs
##   left shoulder position, left arm lengths (L1+L2) and the
##     shoulder->F distance vs max reach (can the arm reach?)
##   muzzle angle to forward (must stay <25 deg — G's fix)
## States use the clips the GAME tree drives (slidefix/jumpfix/aimfix)
## plus raw locomotion (extra/Idle, extra/Sprint, extra/Walk).
const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const GRIP_HAND := Vector3(0.0, -0.054, -0.001) # rolled prop: grip centre
const FOREGRIP_HAND := Vector3(0.0, -0.199, 0.250) # rolled prop: handguard MID
const FOREGRIP_REAR_HAND := Vector3(0.0, -0.199, 0.138) # rolled prop: handguard REAR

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
	print("[grip] libraries: %s" % str(p.get_animation_library_list()))
	# Left arm bone lengths (rigid — same in any pose): sample from idle.
	var idle: Animation = p.get_animation("extra/Idle")
	var ua: Vector3 = CharacterAnimation.sample_bone_global(idle, null, _skel, "upperarm_l", 0.5).origin
	var la: Vector3 = CharacterAnimation.sample_bone_global(idle, null, _skel, "lowerarm_l", 0.5).origin
	var ha: Vector3 = CharacterAnimation.sample_bone_global(idle, null, _skel, "hand_l", 0.5).origin
	var l1: float = ua.distance_to(la)
	var l2: float = la.distance_to(ha)
	print("[grip] left arm: upperarm=%.3f forearm=%.3f max_reach=%.3f" % [l1, l2, l1 + l2])
	var ua_r: Vector3 = CharacterAnimation.sample_bone_global(idle, null, _skel, "upperarm_r", 0.5).origin
	var la_r: Vector3 = CharacterAnimation.sample_bone_global(idle, null, _skel, "lowerarm_r", 0.5).origin
	var ha_r: Vector3 = CharacterAnimation.sample_bone_global(idle, null, _skel, "hand_r", 0.5).origin
	print("[grip] right arm: upperarm=%.3f forearm=%.3f max_reach=%.3f" % [ua_r.distance_to(la_r), la_r.distance_to(ha_r), ua_r.distance_to(la_r) + la_r.distance_to(ha_r)])
	_measure("idle", "extra/Idle", null, 0.5)
	_measure("aim", "aimfix/AimFixed", "extra/Idle", 0.08)
	_measure("aim-t0.5", "aimfix/AimFixed", "extra/Idle", 0.5)
	_measure("fire-t0.0", "aimfix/FireFixed", "extra/Idle", 0.0)
	_measure("fire-t0.15", "aimfix/FireFixed", "extra/Idle", 0.15)
	_measure("fire-t0.3", "aimfix/FireFixed", "extra/Idle", 0.3)
	_measure("fire-t0.6", "aimfix/FireFixed", "extra/Idle", 0.6)
	_measure("slide-hold-t0.3", "slidefix/SlideHoldFixed", null, 0.3)
	_measure("slide-hold-t1.0", "slidefix/SlideHoldFixed", null, 1.0)
	_measure("slide-hold-t1.6", "slidefix/SlideHoldFixed", null, 1.6)
	_measure("slide-start-t0.4", "slidefix/SlideStartFixed", null, 0.4)
	_measure("slide-exit-t0.25", "slidefix/SlideExitFixed", null, 0.25)
	_measure("jump-hold-t0.2", "jumpfix/JumpFixed", null, 0.2)
	_measure("jump-hold-t0.6", "jumpfix/JumpFixed", null, 0.6)
	_measure("jump-hold-t1.0", "jumpfix/JumpFixed", null, 1.0)
	_measure("sprint-t0.0", "extra/Sprint", null, 0.0)
	_measure("sprint-t0.25", "extra/Sprint", null, 0.25)
	_measure("sprint-t0.5", "extra/Sprint", null, 0.5)
	_measure("walk-t0.5", "extra/Walk", null, 0.5)
	print("[grip] DONE")
	quit(0)

func _measure(label: String, clip_name: String, base_name, t: float) -> void:
	var p: AnimationPlayer = _anim.anim_player
	if not p.has_animation(clip_name):
		print("[grip] %-18s MISSING clip %s" % [label, clip_name])
		return
	var clip: Animation = p.get_animation(clip_name)
	var base: Animation = p.get_animation(base_name) if base_name != null and p.has_animation(base_name) else null
	var hr := CharacterAnimation.sample_bone_global(clip, base, _skel, "hand_r", t)
	var hl := CharacterAnimation.sample_bone_global(clip, base, _skel, "hand_l", t)
	var sh_l := CharacterAnimation.sample_bone_global(clip, base, _skel, "upperarm_l", t).origin
	var el_l := CharacterAnimation.sample_bone_global(clip, base, _skel, "lowerarm_l", t).origin
	var pel := CharacterAnimation.sample_bone_global(clip, base, _skel, "pelvis", t).origin
	var grip_pt: Vector3 = hr * GRIP_HAND
	var fore_pt: Vector3 = hr * FOREGRIP_HAND
	var fore_rear_pt: Vector3 = hr * FOREGRIP_REAR_HAND
	var muzzle: float = CharacterAnimation.muzzle_angle_deg(clip, base, _skel, t)
	var l1: float = sh_l.distance_to(el_l)
	var l2: float = el_l.distance_to(hl.origin)
	var reach: float = sh_l.distance_to(fore_pt)
	var reach_rear: float = sh_l.distance_to(fore_rear_pt)
	print("[grip] %-18s t=%.2f muzz=%.1f | handR=%s handL=%s L-R=%.3f | R->grip=%.3f L->foreMID=%.3f L->foreREAR=%.3f | foreMID=%s foreREAR=%s | shoulderL=%s L1+L2=%.3f reachMID=%.3f reachREAR=%.3f | pelvisY=%.2f handL_y=%.2f" % [
		label, t, muzzle,
		_f(hr.origin), _f(hl.origin), hr.origin.distance_to(hl.origin),
		hr.origin.distance_to(grip_pt), hl.origin.distance_to(fore_pt), hl.origin.distance_to(fore_rear_pt),
		_f(fore_pt), _f(fore_rear_pt), _f(sh_l), l1 + l2, reach, reach_rear,
		pel.y, hl.origin.y])

func _f(v: Vector3) -> String:
	return "(%.2f,%.2f,%.2f)" % [v.x, v.y, v.z]

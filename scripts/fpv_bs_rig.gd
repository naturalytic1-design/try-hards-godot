## TryHardsFpvBsRig — Blood Strike-architecture FPV rig (2026-12-11 rebuild).
##
## Patrick's verdict on the Cransh SMG-direct viewmodel: "our fpv is
## complete trash with hands twisted gun not properly holding". This rig
## rebuilds the hold the Blood Strike way (mechanism study only,
## out/bs-fpv-study/ + out/bs-example/ — clean-room, nothing copied):
##
## - HANDS RIG separate from GUN rig, joined at hardpoints.
##   Hands: DJMaesen "First Person arms" (CC-BY-4.0, credit in
##   CREDITS.md) — 50 bones, clean chain chest>arm>elbow>wrist>fingers,
##   hands ARE children of the forearms, so two-bone IK solves the arm
##   chain AND the hand together (the bs-example demo's hand-only
##   override stretched the forearm; that failure cannot ship here).
##   FLAG: this revives the arms rig Patrick set aside 2026-12-10 —
##   justified by his FPV verdict + the BS architecture; the SMG rig's
##   split IK-control chains are why its hands read twisted.
## - GUN as PART RIGS: hungdo Delta CAR-15 (CC-BY, credit in
##   CREDITS.md), decimated and split into part rigs by
##   tools/car15_fpv_build.py -> assets/weapons/car15-fpv.glb
##   (21,818 tris, 0.78 m, grip at origin, muzzle -Z).
##   Receiver/barrel/stock/sights/mag/charge are separate part nodes
##   under GunParts; mag + charge move on reload/shot clip tracks.
## - HARDPOINTS: HP_gun (grip attach, rig origin — the standardized
##   grip offset: every gun attaches with its grip here), HP_Hand_Left_IK
##   (foregrip), HP_tip (muzzle), HP_mag, HP_sight. Right hand rides
##   the gun (IK target = HP_gun, solved every frame); left hand is
##   IK-solved to HP_Hand_Left_IK with a BLEND RATIO (1.0 on the
##   foregrip, 0.0 while handling the mag, ~0.15 s ramps — the
##   bs-example reload proof showed blend 1 during mag-out rips the
##   hand off the mag).
## - CLIPS authored with the hands on the gun (AnimationLibrary built
##   below: idle/walk/run/shot/reload/reload_full/draw/inspect). The
##   clips drive GunParts + part nodes + the left-hand blend target;
##   the IK layer keeps both hands glued through every clip, so the
##   hand-gun relationship is solved, never retargeted (the
##   HANDS-GUN-LESSON failure mode). Reload clip length is rescaled
##   to the GunData reload time by the viewmodel (speed = len/dur),
##   so the mag seats inside the combat window.
##
## Rig local space: origin at HP_gun (grip), gun along -Z, +Y up.
## The viewmodel's GunRoot pose table places this rig in camera space.
class_name TryHardsFpvBsRig
extends Node3D

const ARMS_PATH := "res://assets/viewmodel/first-person-arms.glb"
const GUN_PATH := "res://assets/weapons/car15-fpv.glb"

## Hardpoints in rig space, MEASURED from the actual CAR-15 geometry
## (tools/fpv_car15_measure.gd vertex dump, 2026-12-12 repair; the
## previous values were AK-geometry leftovers). Rig origin = grip
## centre by export construction; muzzle -Z, +Y up, metres.
## Grip mesh: x +-0.012, y -0.040..0.024, z 0.000..0.069.
const GUN_POS := Vector3.ZERO # grip centre at origin in the export
const HP_GUN := Vector3(0.0, -0.010, 0.034) # pistol grip contact centre
## Handguard tube (Object_10): y 0.025..0.081, z -0.357..-0.158,
## x +-0.028. Support palm contacts the underside at z=-0.26.
const HP_FOREGRIP := Vector3(0.0, 0.028, -0.260) # support palm contact
const HP_HANDGUARD_AXIS := Vector3(0.0, 0.053, -0.260) # tube centre
const HP_TIP := Vector3(0.0, 0.098, -0.505) # muzzle / bore centre
const HP_MAG := Vector3(-0.006, -0.025, -0.084) # magazine centre
## Mag axis from measured top centroid (-0.002,0.023,-0.071) to
## bottom centroid (-0.007,-0.079,-0.099): removal is down+forward.
const MAG_REMOVE_DIR := Vector3(-0.05, -0.96, -0.27)
const HP_SIGHT := Vector3(0.0, 0.175, -0.076) # optic axis centre
const HP_SIGHT_FRONT := Vector3(0.0, 0.162, -0.333) # front post top
const HP_EJECT := Vector3(0.028, 0.095, -0.075) # ejection port, right wall
const HP_TRIGGER := Vector3(0.0, 0.048, -0.032) # trigger blade centre
const HP_CHARGE := Vector3(0.0, 0.125, 0.048) # charging handle rear face

## Arms placement: cm rig scaled to meters, rotated PI (it reaches
## +Z as authored; the gun faces -Z), shoulders below/behind the gun
## so only forearms + gloved hands enter the frame (BS construction:
## no torso, sleeve stubs from the bottom edge).
const ARMS_SCALE := 0.0085 # 0.85x: authored sleeves dwarfed the CAR-15
const ARMS_POS := Vector3(-0.01, -0.37, 0.16) # low/back: elbows + cuffs stay below frame
const ARMS_YAW := 0.12 # slight blade: left shoulder forward
## Runtime-tunable copies of the placement constants. The probe uses
## these to test a hold before a value is baked back into the defaults.
var arms_scale := ARMS_SCALE
var arms_pos := ARMS_POS
var arms_yaw := ARMS_YAW
## Hand contact is PALM-based (2026-12-12 repair): the wrist target
## is derived so the palm bone lands on the measured grip/handguard
## contact point, using the palm offset in wrist-local space measured
## from the skeleton rest pose at build time (_palm_offset). These
## vars are small visual trim offsets on top (probe-tunable).
var right_wrist_offset := Vector3.ZERO
var left_wrist_offset := Vector3.ZERO
## Palm-bone offset from wrist, in wrist-local axes (metres), filled
## in _build from the actual skeleton. Palm surface sits ~1 cm from
## the bone toward the gun; contact points are on the gun surface,
## so the bone target is pulled back along the palm normal by
## PALM_SURFACE_M in _wrist_target_for_contact().
const PALM_SURFACE_M := 0.010
var _palm_offset := {"L": Vector3.ZERO, "R": Vector3.ZERO}
## Desired elbow anchor positions in rig space. A direction pole is
## not enough here: when the right hand target is up-left of its
## shoulder, projecting a nominal down-right pole onto the IK plane
## flips it down-left and drags the elbow across the body (the
## rejected preview's twisted right arm). Anchoring the pole to a
## point out/down/back keeps elbows outside the gun silhouette.
var pole_anchor_l := Vector3(-0.45, -0.55, 0.20)
var pole_anchor_r := Vector3(0.50, -0.55, 0.28)
## Wrist orientation offsets (euler, rig space) on top of authored hold
## bases below. The old code pinned wrists to REST orientation plus an
## euler; rest orientation depends on where the arms root sits, so the
## hands changed their grip whenever the arms placement changed. These
## bases are authored in gun/rig space from the hand geometry itself:
## wrist local -Z is finger length, local X runs across the knuckles,
## local Y is the palm-normal axis (measured from finger/palm bone
## offsets in the GLB). Right: fingers across the pistol grip (-X),
## knuckles stacked down the grip. Left: fingers up the near side of
## the handguard (+Y), knuckles along the gun axis, palm toward +X.
var right_wrist_euler := Vector3(0.0, -0.5, 0.0)
var left_wrist_euler := Vector3(0.0, -0.4, 0.0)
var right_wrist_basis := Basis(Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0))
var left_wrist_basis := Basis(Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, -1, 0))
var left_mag_wrist_basis := Basis(Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, -1, 0))
## Charging-handle grip: fingers point down/back hooking the handle
## wings, palm down toward the receiver.
var left_charge_wrist_basis := Basis(Vector3(-1, 0, 0), Vector3(0, 0.6, 0.8), Vector3(0, 0.8, -0.6))
## Desired dorsal (back-of-arm) directions in rig space. Position IK
## alone leaves roll around each arm segment unconstrained; aligning
## the bones' local +Y (dorsal in the rest pose) to these directions
## is what stops forearms reading twisted around the gun.
var dorsal_l := Vector3(-0.55, 0.80, 0.30)
var dorsal_r := Vector3(0.55, 0.80, 0.30)
## Finger curl added on top of the rest curl (rad per joint,
## proximal/middle/distal), about the wrist-local axis below.
const FINGER_CURL := [0.7, 0.9, 0.6, 0.35]
const TRIGGER_CURL := [0.15, 0.25, 0.15, 0.1]
const THUMB_CURL := [0.35, 0.45, 0.3, 0.2]
var finger_curl_scale := 0.75
var thumb_curl_scale := 0.7
# Curl axes in rig space: right fingers wrap the (near-vertical) pistol
# grip -> axis Y; left fingers wrap the handguard (gun axis) -> axis Z.
const CURL_AXIS_R := Vector3(0, -1, 0)
const CURL_AXIS_L := Vector3(0, 0, -1)
## Shoulder shift: translate a shoulder toward its hand target until
## within reach (the left arm cannot reach the foregrip from a
## natural shoulder — same layer as the Cinevva arms, capped and
## smoothed; shoulders sit below frame so the shift is invisible).
const SHOULDER_REACH := 0.30
const SHOULDER_MAX_SHIFT := 0.32
const SHOULDER_SHIFT_RATE := 20.0
var shoulder_reach := SHOULDER_REACH
var shoulder_reach_l := 0.34
var shoulder_reach_r := 0.34
var shoulder_max_shift := 0.38
## Left-hand IK blend ramp time (BS BlendRatio transitions).
const BLEND_RAMP_SECS := 0.15

const CLIP_IDLE := "idle"
const CLIP_WALK := "walk"
const CLIP_RUN := "run"
const CLIP_SHOT := "shot"
const CLIP_RELOAD := "reload"
const CLIP_RELOAD_FULL := "reload_full"
const CLIP_DRAW := "draw"
const CLIP_INSPECT := "inspect"
const INSPECT_SECS := 3.2

var active := false
var skeleton: Skeleton3D
var player: AnimationPlayer
var gun_parts: Node3D # clip-driven gun root (parts + hardpoints ride it)
var part_mag: Node3D
var part_charge: Node3D
var hardpoints: Dictionary = {}

## Clip-driven properties (Animation value tracks write these).
var clip_pos := Vector3.ZERO # GunParts offset
var clip_rot := Vector3.ZERO # GunParts euler offset
var mag_offset := Vector3.ZERO # magazine part offset (reload)
var mag_rot := Vector3.ZERO
var charge_offset := Vector3.ZERO # charging handle offset
var left_blend_target := 1.0 # 1 = foregrip, 0 = clip/mag hand
var left_charge_blend := 0.0 # free hand: 0 = magazine, 1 = charging handle
var left_hand_free := Vector3.ZERO # where the left hand goes at blend 0 (rig space, mag-relative handled in _solve)
var finger_open := 0.0 # 0 curled on grip, 1 open (inspect)

var _arms_root: Node3D
var _gun_root: Node3D
var _clip := ""
var _left_blend := 1.0
var _bones := {} # name -> idx
var _l1 := {}
var _l2 := {}
var _shoulder_shift := {"L": Vector3.ZERO, "R": Vector3.ZERO}
var _mag_base := Vector3.ZERO
var _charge_base := Vector3.ZERO


func _ready() -> void:
	process_priority = 90 # after viewmodel GunRoot transform, before render
	_build()


func _build() -> void:
	# --- Gun part rigs ---
	var gun_scene: Node3D = TryHardsViewmodel.load_glb_scene(GUN_PATH)
	if gun_scene == null:
		push_warning("[FpvBsRig] gun load failed")
		return
	gun_parts = Node3D.new()
	gun_parts.name = "GunParts"
	add_child(gun_parts)
	_gun_root = gun_scene
	_gun_root.name = "GunCAR15"
	_gun_root.position = GUN_POS
	gun_parts.add_child(_gun_root)
	# Reparent the moving parts into named part rigs, preserving their
	# transforms: magazine + charge are the CAR-15's own part nodes; the
	# body meshes stay as the receiver/barrel/stock/sights part.
	part_mag = _make_part("MagRig", "PartMag")
	part_charge = _make_part("ChargeRig", "PartCharge")
	var receiver := Node3D.new()
	receiver.name = "PartReceiver"
	gun_parts.add_child(receiver)
	# Hardpoints ride GunParts so they follow every clip.
	for hp_name in ["HP_gun", "HP_Hand_Left_IK", "HP_tip", "HP_mag", "HP_sight", "HP_sight_front", "HP_eject", "HP_barrel_base", "HP_trigger", "HP_charge"]:
		var m := Marker3D.new()
		m.name = hp_name
		gun_parts.add_child(m)
		hardpoints[hp_name] = m
	(hardpoints["HP_gun"] as Marker3D).position = HP_GUN
	(hardpoints["HP_Hand_Left_IK"] as Marker3D).position = HP_FOREGRIP
	(hardpoints["HP_tip"] as Marker3D).position = HP_TIP
	(hardpoints["HP_mag"] as Marker3D).position = HP_MAG
	(hardpoints["HP_sight"] as Marker3D).position = HP_SIGHT
	(hardpoints["HP_sight_front"] as Marker3D).position = HP_SIGHT_FRONT
	(hardpoints["HP_eject"] as Marker3D).position = HP_EJECT
	(hardpoints["HP_barrel_base"] as Marker3D).position = Vector3(0.0, HP_TIP.y, -0.16)
	(hardpoints["HP_trigger"] as Marker3D).position = HP_TRIGGER
	(hardpoints["HP_charge"] as Marker3D).position = HP_CHARGE

	# --- Hands rig ---
	var arms_scene: Node3D = TryHardsViewmodel.load_glb_scene(ARMS_PATH)
	if arms_scene == null:
		push_warning("[FpvBsRig] arms load failed")
		return
	_arms_root = Node3D.new()
	_arms_root.name = "ArmsRig"
	_arms_root.position = arms_pos
	_arms_root.rotation.y = arms_yaw
	add_child(_arms_root)
	arms_scene.name = "ArmsDJMaesen"
	arms_scene.scale = Vector3.ONE * arms_scale
	arms_scene.rotation.y = PI
	_arms_root.add_child(arms_scene)
	skeleton = _find(arms_scene, "Skeleton3D") as Skeleton3D
	if skeleton == null:
		push_warning("[FpvBsRig] arms skeleton missing")
		return
	for bn in ["chest_01", "L_arm_02", "L_elbow_03", "L_wrist_04", "L_palm_016",
			"R_arm_025", "R_elbow_026", "R_wrist_027", "R_palm_040"]:
		_bones[bn] = skeleton.find_bone(bn)
	# Palm offset in wrist-local axes, measured from the rest pose:
	# palm bone origin relative to wrist, expressed in the wrist's
	# own frame so any authored wrist basis can place the palm.
	for side in ["L", "R"]:
		var wri_i: int = _bones[side + ("_wrist_04" if side == "L" else "_wrist_027")]
		var palm_i: int = _bones[side + ("_palm_016" if side == "L" else "_palm_040")]
		var wrist_basis: Basis = _rest_xf(wri_i).basis.orthonormalized()
		_palm_offset[side] = wrist_basis.transposed() * (_rest_pos(palm_i) - _rest_pos(wri_i))
	for side in ["L", "R"]:
		var arm_i: int = _bones[side + ("_arm_02" if side == "L" else "_arm_025")]
		var elb_i: int = _bones[side + ("_elbow_03" if side == "L" else "_elbow_026")]
		var wri_i: int = _bones[side + ("_wrist_04" if side == "L" else "_wrist_027")]
		_l1[side] = _rest_pos(arm_i).distance_to(_rest_pos(elb_i))
		_l2[side] = _rest_pos(elb_i).distance_to(_rest_pos(wri_i))

	# --- Clips ---
	player = AnimationPlayer.new()
	player.name = "ClipPlayer"
	add_child(player)
	player.root_node = player.get_path_to(self)
	var lib := AnimationLibrary.new()
	lib.add_animation(CLIP_IDLE, _clip_idle())
	lib.add_animation(CLIP_WALK, _clip_loco(0.55, 0.02, 0.035))
	lib.add_animation(CLIP_RUN, _clip_loco(0.42, 0.03, 0.06))
	lib.add_animation(CLIP_SHOT, _clip_shot())
	lib.add_animation(CLIP_RELOAD, _clip_reload(false))
	lib.add_animation(CLIP_RELOAD_FULL, _clip_reload(true))
	lib.add_animation(CLIP_DRAW, _clip_draw())
	lib.add_animation(CLIP_INSPECT, _clip_inspect())
	player.add_animation_library("", lib)
	player.animation_finished.connect(_on_clip_finished)
	active = true
	play_clip(CLIP_IDLE)
	_solve(0.0)


## Move a named gun node under a new part-rig node, keeping its
## gun-space transform. The part node then carries clip offsets.
func _make_part(part_name: String, node_prefix: String) -> Node3D:
	var part := Node3D.new()
	part.name = part_name
	gun_parts.add_child(part)
	var nodes: Array = []
	_collect_named(_gun_root, node_prefix, nodes)
	if nodes.is_empty():
		push_warning("[FpvBsRig] gun part nodes missing: %s" % node_prefix)
	for node in nodes:
		var n3 := node as Node3D
		var xf: Transform3D = gun_parts.global_transform.affine_inverse() * n3.global_transform
		n3.get_parent().remove_child(n3)
		part.add_child(n3)
		n3.transform = xf
	if part_name == "MagRig":
		_mag_base = part.position
	if part_name == "ChargeRig":
		_charge_base = part.position
	return part


func _collect_named(n: Node, prefix: String, out: Array) -> void:
	if String(n.name).begins_with(prefix):
		out.append(n)
		return
	for ch in n.get_children():
		_collect_named(ch, prefix, out)


# --- Clip authoring (hands on gun: clips move the gun + parts; the
# IK layer below keeps both hands solved onto the hardpoints) ---

func _anim(length: float, loop: bool) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	return a


func _track(a: Animation, prop: String, keys: Array) -> void:
	var t := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t, NodePath(".:%s" % prop))
	a.track_set_interpolation_type(t, Animation.INTERPOLATION_LINEAR if prop in ["left_blend_target", "left_charge_blend", "finger_open"] else Animation.INTERPOLATION_CUBIC)
	for k in keys:
		a.track_insert_key(t, float(k[0]), k[1])


func _clip_idle() -> Animation:
	var a := _anim(2.4, true)
	_track(a, "clip_pos", [[0.0, Vector3.ZERO], [1.2, Vector3(0, 0.004, 0)], [2.4, Vector3.ZERO]])
	_track(a, "clip_rot", [[0.0, Vector3.ZERO], [1.2, Vector3(0.008, 0.006, 0)], [2.4, Vector3.ZERO]])
	_track(a, "left_blend_target", [[0.0, 1.0]])
	return a


func _clip_loco(period: float, bob: float, sway: float) -> Animation:
	var a := _anim(period, true)
	_track(a, "clip_pos", [
		[0.0, Vector3(0, 0, 0)], [period * 0.25, Vector3(sway * 0.4, -bob, 0)],
		[period * 0.5, Vector3(0, 0, 0)], [period * 0.75, Vector3(-sway * 0.4, -bob, 0)],
		[period, Vector3.ZERO]])
	_track(a, "clip_rot", [
		[0.0, Vector3(0, 0, sway)], [period * 0.5, Vector3(0, 0, -sway)], [period, Vector3(0, 0, sway)]])
	_track(a, "left_blend_target", [[0.0, 1.0]])
	return a


func _clip_shot() -> Animation:
	var a := _anim(0.28, false)
	_track(a, "clip_pos", [[0.0, Vector3(0, 0, 0.035)], [0.28, Vector3.ZERO]])
	_track(a, "clip_rot", [[0.0, Vector3(0.055, 0, 0.01)], [0.28, Vector3.ZERO]])
	_track(a, "charge_offset", [
		[0.0, Vector3.ZERO], [0.05, Vector3(0, 0, 0.045)],
		[0.14, Vector3(0, 0, 0.045)], [0.28, Vector3.ZERO]])
	_track(a, "left_blend_target", [[0.0, 1.0]])
	return a


## Reload: left blend drops to 0 while the mag is handled (the hand
## follows HP_mag via left_hand_free), mag part drops out with the
## hand, fresh mag seats at t=0.80, blend returns to 1. Full reload
## adds the charge rack at the end. Clip length 1.0 = normalized;
## the viewmodel rescales playback speed to the GunData time.
func _clip_reload(full: bool) -> Animation:
	var a := _anim(1.0, false)
	_track(a, "clip_rot", [
		[0.0, Vector3.ZERO], [0.18, Vector3(0.10, -0.12, -0.38)],
		[0.55, Vector3(0.12, -0.10, -0.42)], [0.85, Vector3(0.04, 0, -0.12)],
		[1.0, Vector3.ZERO]])
	_track(a, "clip_pos", [
		[0.0, Vector3.ZERO], [0.3, Vector3(0, 0.03, 0.02)],
		[0.7, Vector3(0, 0.035, 0.02)], [1.0, Vector3.ZERO]])
	if full:
		# Empty reload: blend stays 0 (free hand) through the rack.
		_track(a, "left_blend_target", [
			[0.0, 1.0], [0.12, 0.0], [0.97, 0.0], [1.0, 1.0]])
	else:
		_track(a, "left_blend_target", [
			[0.0, 1.0], [0.12, 0.0], [0.80, 0.0], [0.95, 1.0], [1.0, 1.0]])
	# Mag leaves the well along the measured removal direction
	# (down+forward, MAG_REMOVE_DIR) into the left hand, returns, seats.
	var out1: Vector3 = MAG_REMOVE_DIR * 0.05
	var out2: Vector3 = MAG_REMOVE_DIR * 0.16 + Vector3(-0.015, 0.0, 0.01)
	_track(a, "mag_offset", [
		[0.0, Vector3.ZERO], [0.22, out1],
		[0.42, out2], [0.58, out2 + Vector3(0, -0.01, 0)],
		[0.80, Vector3.ZERO], [1.0, Vector3.ZERO]])
	_track(a, "mag_rot", [
		[0.0, Vector3.ZERO], [0.42, Vector3(0.5, 0, 0.25)],
		[0.58, Vector3(0.5, 0, 0.25)], [0.80, Vector3.ZERO], [1.0, Vector3.ZERO]])
	if full:
		# Empty reload: after the mag seats, the left hand travels to
		# the charging handle and racks it, then returns to the
		# foregrip.
		_track(a, "left_charge_blend", [
			[0.0, 0.0], [0.80, 0.0], [0.88, 1.0], [0.96, 1.0], [1.0, 0.0]])
		_track(a, "charge_offset", [
			[0.0, Vector3.ZERO], [0.88, Vector3.ZERO],
			[0.93, Vector3(0, 0, 0.055)], [0.97, Vector3.ZERO],
			[1.0, Vector3.ZERO]])
	else:
		_track(a, "left_charge_blend", [[0.0, 0.0]])
	return a


func _clip_draw() -> Animation:
	var a := _anim(0.6, false)
	_track(a, "clip_pos", [
		[0.0, Vector3(0.05, -0.22, 0.10)], [0.6, Vector3.ZERO]])
	_track(a, "clip_rot", [
		[0.0, Vector3(0.55, -0.25, 0.2)], [0.6, Vector3.ZERO]])
	_track(a, "left_blend_target", [[0.0, 1.0]])
	return a


func _clip_inspect() -> Animation:
	var a := _anim(INSPECT_SECS, false)
	_track(a, "clip_pos", [
		[0.0, Vector3.ZERO], [0.7, Vector3(-0.04, 0.05, 0.10)],
		[2.4, Vector3(-0.04, 0.05, 0.10)], [INSPECT_SECS, Vector3.ZERO]])
	_track(a, "clip_rot", [
		[0.0, Vector3.ZERO], [0.7, Vector3(0.25, -0.85, 0.55)],
		[1.6, Vector3(0.1, -1.25, 0.75)], [2.4, Vector3(0.3, -0.6, 0.4)],
		[INSPECT_SECS, Vector3.ZERO]])
	_track(a, "left_blend_target", [[0.0, 1.0], [0.5, 0.0], [2.6, 0.0], [3.0, 1.0]])
	_track(a, "finger_open", [[0.0, 0.0], [0.6, 0.7], [2.6, 0.7], [INSPECT_SECS, 0.0]])
	return a


# --- Playback API (viewmodel drives these) ---

func play_clip(clip: String, speed: float = 1.0) -> void:
	if not active or player == null or not player.has_animation(clip):
		return
	if _clip == clip and speed == 1.0:
		return
	_clip = clip
	player.play(clip, -1.0, speed)
	player.seek(0.0, true)


## Force-restart a clip even if already playing (one-shots).
func force_clip(clip: String, speed: float = 1.0) -> void:
	_clip = ""
	play_clip(clip, speed)


func current_clip() -> String:
	return _clip


func clip_length(clip: String) -> float:
	if player != null and player.has_animation(clip):
		return player.get_animation(clip).length
	return 0.0


func _on_clip_finished(anim_name: StringName) -> void:
	if String(anim_name) in [CLIP_SHOT, CLIP_RELOAD, CLIP_RELOAD_FULL, CLIP_DRAW, CLIP_INSPECT]:
		_clip = ""
		play_clip(CLIP_IDLE)


func advance(delta: float) -> void:
	if player != null and active:
		player.advance(delta)
	_solve(delta)


func _process(delta: float) -> void:
	if active:
		_solve(delta)


# --- IK solve: arm chain + hand together, every frame ---

func _solve(delta: float) -> void:
	if not active or skeleton == null:
		return
	# Apply clip offsets to the gun part rigs.
	gun_parts.position = clip_pos
	gun_parts.rotation = clip_rot
	if part_mag != null:
		part_mag.position = _mag_base + mag_offset
		part_mag.rotation = mag_rot
	if part_charge != null:
		part_charge.position = _charge_base + charge_offset
	# Blend ratio ramp (~0.15 s).
	var rate := delta / BLEND_RAMP_SECS if delta > 0.0 else 1.0
	_left_blend = clampf(move_toward(_left_blend, clampf(left_blend_target, 0.0, 1.0), rate), 0.0, 1.0)
	# Reset arm bones to rest, then solve (idempotent, no accumulation).
	for side in ["L", "R"]:
		for suffix in (["_arm_02", "_elbow_03", "_wrist_04"] if side == "L" else ["_arm_025", "_elbow_026", "_wrist_027"]):
			var idx: int = _bones[side + suffix]
			skeleton.set_bone_pose(idx, skeleton.get_bone_rest(idx))
	# Targets in rig space, PALM-based: wrist targets are derived so
	# the palm bone lands on the measured contact points (grip
	# backstrap / handguard underside / magazine / charging handle).
	# Right rides HP_gun; left blends foregrip <-> free hand, and the
	# free hand blends magazine <-> charging handle (empty reload).
	var gun_xf := Transform3D(Basis.from_euler(clip_rot), clip_pos)
	var right_basis: Basis = Basis.from_euler(clip_rot) * Basis.from_euler(right_wrist_euler) * right_wrist_basis
	var free_basis := Basis(left_mag_wrist_basis.get_rotation_quaternion().slerp(
		left_charge_wrist_basis.get_rotation_quaternion(),
		clampf(left_charge_blend, 0.0, 1.0)))
	var left_basis: Basis = Basis.from_euler(clip_rot) * Basis.from_euler(left_wrist_euler) * Basis(
		free_basis.get_rotation_quaternion().slerp(
			left_wrist_basis.get_rotation_quaternion(), _left_blend))
	var right_contact: Vector3 = gun_xf * (HP_GUN + Vector3(0.010, -0.005, 0.021))
	var right_target: Vector3 = _wrist_target_for_contact("R", right_contact, right_basis) + right_wrist_offset
	var fore_contact: Vector3 = gun_xf * (HP_FOREGRIP + Vector3(-0.012, -0.014, 0.0))
	var fore_target: Vector3 = _wrist_target_for_contact("L", fore_contact, left_basis) + left_wrist_offset
	var mag_contact: Vector3 = gun_xf * (HP_MAG + mag_offset + Vector3(-0.016, -0.01, 0.0))
	var mag_target: Vector3 = _wrist_target_for_contact("L", mag_contact, left_basis)
	var charge_contact: Vector3 = gun_xf * (HP_CHARGE + charge_offset + Vector3(-0.01, 0.012, 0.012))
	var charge_target: Vector3 = _wrist_target_for_contact("L", charge_contact, left_basis)
	var free_target: Vector3 = mag_target.lerp(charge_target, clampf(left_charge_blend, 0.0, 1.0))
	var left_target: Vector3 = free_target.lerp(fore_target, _left_blend)
	_solve_arm("R", right_target, delta)
	_solve_arm("L", left_target, delta)
	_pin_wrist("R", right_basis)
	_pin_wrist("L", left_basis)
	_apply_finger_curl()
	_aim_index_at_trigger(gun_xf)


## Right index finger rests at the trigger: aim the proximal index
## bone at the measured trigger blade instead of wrapping it around
## the grip with the other fingers. Distal joints keep their light
## curl, so the fingertip lands on/near the blade.
func _aim_index_at_trigger(gun_xf: Transform3D) -> void:
	var base_i := -1
	var mid_i := -1
	for i in skeleton.get_bone_count():
		var bn := skeleton.get_bone_name(i)
		if bn.begins_with("R_point1_"):
			base_i = i
		elif bn.begins_with("R_point2_"):
			mid_i = i
	if base_i < 0 or mid_i < 0:
		return
	var trigger: Vector3 = gun_xf * HP_TRIGGER
	_aim_bone(base_i, _bone_rig_xf(mid_i).origin, trigger)


## Wrist position that puts the palm bone on `contact` (rig space)
## when the wrist is pinned to `desired_basis`.
func _wrist_target_for_contact(side: String, contact: Vector3, desired_basis: Basis) -> Vector3:
	return contact - desired_basis * (_palm_offset[side] as Vector3)


func _solve_arm(side: String, target_rig: Vector3, delta: float) -> void:
	var arm_i: int = _bones[side + ("_arm_02" if side == "L" else "_arm_025")]
	var elb_i: int = _bones[side + ("_elbow_03" if side == "L" else "_elbow_026")]
	var wri_i: int = _bones[side + ("_wrist_04" if side == "L" else "_wrist_027")]
	var l1: float = _l1[side]
	var l2: float = _l2[side]
	# Shoulder shift into reach (smoothed, capped).
	var shoulder: Vector3 = _bone_rig_xf(arm_i).origin
	var to_target := target_rig - shoulder
	var want := Vector3.ZERO
	var reach := shoulder_reach_l if side == "L" else shoulder_reach_r
	if to_target.length() > reach:
		want = to_target.normalized() * minf(to_target.length() - reach, shoulder_max_shift)
	var k := 1.0 - exp(-SHOULDER_SHIFT_RATE * maxf(delta, 0.0)) if delta > 0.0 else 1.0
	_shoulder_shift[side] = (_shoulder_shift[side] as Vector3).lerp(want, k)
	var parent_i := skeleton.get_bone_parent(arm_i)
	var parent_xf := _bone_rig_xf(parent_i)
	var shift_parent: Vector3 = parent_xf.affine_inverse().basis * _shoulder_shift[side]
	# Bone local space is cm (arms scene scaled 0.01): convert.
	skeleton.set_bone_pose_position(arm_i,
		skeleton.get_bone_rest(arm_i).origin + shift_parent)
	shoulder = _bone_rig_xf(arm_i).origin
	var elbow: Vector3 = _bone_rig_xf(elb_i).origin
	var d := clampf(shoulder.distance_to(target_rig), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var axis := (target_rig - shoulder).normalized()
	# Pole: elbows point down-and-out (natural FPS carry).
	var pole := (pole_anchor_l if side == "L" else pole_anchor_r) - shoulder
	pole -= axis * pole.dot(axis)
	if pole.length() < 0.001:
		pole = Vector3.DOWN - axis * Vector3.DOWN.dot(axis)
	pole = pole.normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var elbow_target := shoulder + axis * x + pole * h
	_aim_bone(arm_i, elbow, elbow_target)
	var dorsal := dorsal_l if side == "L" else dorsal_r
	_roll_bone_dorsal(arm_i, (elbow_target - shoulder).normalized(), dorsal)
	var wrist_now: Vector3 = _bone_rig_xf(wri_i).origin
	_aim_bone(elb_i, wrist_now, target_rig)
	_roll_bone_dorsal(elb_i, (target_rig - elbow_target).normalized(), dorsal)


## Rotate a bone so the vector joint->from_pos lands on joint->to_pos
## (rig space), via delta quaternion in parent space.
func _aim_bone(idx: int, from_pos: Vector3, to_pos: Vector3) -> void:
	var joint: Vector3 = _bone_rig_xf(idx).origin
	var a := (from_pos - joint).normalized()
	var b := (to_pos - joint).normalized()
	if a.length() < 0.001 or b.length() < 0.001 or a.angle_to(b) < 0.0001:
		return
	var q_world: Quaternion
	if a.dot(b) < -0.9999:
		var perp := a.cross(Vector3.UP)
		if perp.length() < 0.001:
			perp = a.cross(Vector3.RIGHT)
		q_world = Quaternion(perp.normalized(), PI)
	else:
		q_world = Quaternion(a, b)
	var parent_i := skeleton.get_bone_parent(idx)
	var q_parent: Quaternion = _bone_rig_xf(parent_i).basis.orthonormalized().get_rotation_quaternion()
	var q_delta: Quaternion = (q_parent.inverse() * q_world * q_parent).normalized()
	var cur: Quaternion = skeleton.get_bone_pose(idx).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(idx, (q_delta * cur).normalized())


## Roll a bone around its segment axis until its local +Y (dorsal
## side in rest pose) faces `desired_dir` as closely as the segment
## allows. Rolling around the segment cannot move the child joint,
## so hand/elbow targets stay exact while sleeve/forearm twist is
## brought under anatomical control.
func _roll_bone_dorsal(idx: int, segment_dir: Vector3, desired_dir: Vector3) -> void:
	if segment_dir.length() < 0.001:
		return
	var axis := segment_dir.normalized()
	var cur: Vector3 = _bone_rig_xf(idx).basis.y.normalized()
	cur -= axis * cur.dot(axis)
	var want := desired_dir.normalized()
	want -= axis * want.dot(axis)
	if cur.length() < 0.001 or want.length() < 0.001:
		return
	cur = cur.normalized()
	want = want.normalized()
	var angle := cur.signed_angle_to(want, axis)
	if absf(angle) < 0.0001:
		return
	var q_world := Quaternion(axis, angle)
	var parent_i := skeleton.get_bone_parent(idx)
	var q_parent: Quaternion = _bone_rig_xf(parent_i).basis.orthonormalized().get_rotation_quaternion()
	var q_delta: Quaternion = (q_parent.inverse() * q_world * q_parent).normalized()
	var cur_local: Quaternion = skeleton.get_bone_pose(idx).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(idx, (q_delta * cur_local).normalized())


## Pin wrist orientation to the authored hold basis (rig space,
## following the gun clip rotation so the hand rides the gun through
## reload/inspect rolls).
func _pin_wrist(side: String, desired: Basis) -> void:
	var wri_i: int = _bones[side + ("_wrist_04" if side == "L" else "_wrist_027")]
	var cur_global: Quaternion = _bone_rig_xf(wri_i).basis.orthonormalized().get_rotation_quaternion()
	var q_des: Quaternion = desired.orthonormalized().get_rotation_quaternion()
	var q_world: Quaternion = (q_des * cur_global.inverse()).normalized()
	var parent_i := skeleton.get_bone_parent(wri_i)
	var q_parent: Quaternion = _bone_rig_xf(parent_i).basis.orthonormalized().get_rotation_quaternion()
	var q_delta: Quaternion = (q_parent.inverse() * q_world * q_parent).normalized()
	var cur_local: Quaternion = skeleton.get_bone_pose(wri_i).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(wri_i, (q_delta * cur_local).normalized())


func _apply_finger_curl() -> void:
	_curl_hand("L", false)
	_curl_hand("R", true)


func _curl_hand(side: String, is_trigger: bool) -> void:
	var wri_i: int = _bones[side + ("_wrist_04" if side == "L" else "_wrist_027")]
	var open_scale := 1.0 - (0.75 * clampf(finger_open, 0.0, 1.0) if side == "L" else 0.0)
	if side == "L":
		# Hook the charging handle harder than the handguard grip.
		open_scale *= 1.0 + 0.35 * clampf(left_charge_blend, 0.0, 1.0) * (1.0 - _left_blend)
	for finger in ["point", "middle", "ring", "pink"]:
		var angles: Array = TRIGGER_CURL if (is_trigger and finger == "point") else FINGER_CURL
		_curl_finger(side, wri_i, finger, angles, open_scale)
	_curl_finger(side, wri_i, "thumb", THUMB_CURL, open_scale)


func _curl_finger(side: String, wri_i: int, finger: String, angles: Array, open_scale: float) -> void:
	# Finger bone names: L_point1_09, L_point2_00, ... (suffix varies).
	# All four joints curl (the tip joint was previously left at rest,
	# leaving fingertips straight while the rest of the finger wrapped).
	# Curl is set from REST every frame: no accumulation across frames.
	for j in range(4):
		var idx := -1
		for i in skeleton.get_bone_count():
			var bn := skeleton.get_bone_name(i)
			if bn.begins_with("%s_%s%d_" % [side, finger, j + 1]):
				idx = i
				break
		if idx < 0:
			continue
		var parent_i := skeleton.get_bone_parent(idx)
		# Curl axis in wrist space -> parent space.
		var axis_rig: Vector3 = Basis.from_euler(clip_rot) * (CURL_AXIS_R if side == "R" else CURL_AXIS_L)
		var parent_basis: Basis = _bone_rig_xf(parent_i).basis.orthonormalized()
		var axis_parent: Vector3 = (parent_basis.inverse() * axis_rig).normalized()
		var curl_scale := thumb_curl_scale if finger == "thumb" else finger_curl_scale
		var q_curl := Quaternion(axis_parent, float(angles[j]) * open_scale * curl_scale)
		var rest_rot: Quaternion = skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(idx, (q_curl * rest_rot).normalized())


# --- Measurement API (tests / probes) ---

func left_blend() -> float:
	return _left_blend


func wrist_rig_pos(side: String) -> Vector3:
	var wri_i: int = _bones[side + ("_wrist_04" if side == "L" else "_wrist_027")]
	return _bone_rig_xf(wri_i).origin


func elbow_rig_pos(side: String) -> Vector3:
	var elb_i: int = _bones[side + ("_elbow_03" if side == "L" else "_elbow_026")]
	return _bone_rig_xf(elb_i).origin


func hardpoint_rig_pos(hp_name: String) -> Vector3:
	var m: Marker3D = hardpoints.get(hp_name)
	if m == null:
		return Vector3.ZERO
	return global_transform.affine_inverse() * m.global_position


## Palm-bone contact errors (m): right palm -> grip contact point,
## left palm -> handguard contact point. This is the grip proof;
## wrist-origin distance alone does not prove hand contact.
func palm_contact_errors() -> Vector2:
	var gun_xf := Transform3D(Basis.from_euler(clip_rot), clip_pos)
	var rc: Vector3 = gun_xf * (HP_GUN + Vector3(0.010, -0.005, 0.021))
	var lc: Vector3 = gun_xf * (HP_FOREGRIP + Vector3(-0.012, -0.014, 0.0))
	return Vector2(palm_rig_pos("R").distance_to(rc),
		palm_rig_pos("L").distance_to(lc))


func palm_rig_pos(side: String) -> Vector3:
	var palm_i: int = _bones[side + ("_palm_016" if side == "L" else "_palm_040")]
	return _bone_rig_xf(palm_i).origin


## Distance (m) from a fingertip bone to a rig-space point, e.g.
## right index tip -> HP_TRIGGER (index rests at the trigger).
func fingertip_distance(side: String, finger: String, point_rig: Vector3) -> float:
	for j in range(4, 0, -1):
		for i in skeleton.get_bone_count():
			if skeleton.get_bone_name(i).begins_with("%s_%s%d_" % [side, finger, j]):
				return _bone_rig_xf(i).origin.distance_to(point_rig)
	return -1.0


## Hand-to-hardpoint distances (m): palm-based (see
## palm_contact_errors). Kept as the test/probe API.
func hand_distances() -> Vector2:
	return palm_contact_errors()


# --- Helpers ---

## Bone global transform in RIG space, composed from current local
## poses (fresh after set_bone_pose_*, unlike cached global poses).
func _bone_rig_xf(idx: int) -> Transform3D:
	var chain: Array[int] = []
	var p := idx
	while p >= 0:
		chain.push_front(p)
		p = skeleton.get_bone_parent(p)
	var xf := global_transform.affine_inverse() * skeleton.global_transform
	for b in chain:
		xf = xf * skeleton.get_bone_pose(b)
	return xf


func _rest_xf(idx: int) -> Transform3D:
	var chain: Array[int] = []
	var p := idx
	while p >= 0:
		chain.push_front(p)
		p = skeleton.get_bone_parent(p)
	var xf := global_transform.affine_inverse() * skeleton.global_transform
	for b in chain:
		xf = xf * skeleton.get_bone_rest(b)
	return xf


func _rest_pos(idx: int) -> Vector3:
	return _rest_xf(idx).origin


func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for ch in n.get_children():
		var f := _find(ch, cls)
		if f != null:
			return f
	return null


func _find_named(n: Node, node_name: String) -> Node:
	if n.name == node_name:
		return n
	for ch in n.get_children():
		var f := _find_named(ch, node_name)
		if f != null:
			return f
	return null

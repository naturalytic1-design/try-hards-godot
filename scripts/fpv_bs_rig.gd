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
const ARMS_SCALE := 0.0080 # 0.80x: authored sleeves dwarfed the CAR-15
const ARMS_POS := Vector3(-0.01, -0.44, 0.18) # low/back: elbows + open cuffs stay below frame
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
var right_wrist_euler := Vector3.ZERO
var left_wrist_euler := Vector3.ZERO
## Anatomical hand axes measured from the DJMaesen bind geometry:
## fingers run +Z in bind space, palm surface faces -Y, knuckles
## spread point->pink diagonally. Expressed in wrist-bone local
## coordinates those directions are the constants below. Authoring
## a wrist Basis directly from guessed local axes put palms beside
## the gun with fingers pointing away; instead each contact now
## specifies desired finger direction + palm normal in gun space
## and _hand_basis() solves the wrist rotation that produces them.
const HAND_FINGER_LOCAL_L := Vector3(-0.793, 0.385, -0.471)
const HAND_FINGER_LOCAL_R := Vector3(0.793, 0.385, -0.471)
const HAND_PALM_LOCAL_L := Vector3(-0.560, -0.766, 0.317)
const HAND_PALM_LOCAL_R := Vector3(0.560, -0.766, 0.317)

static func _hand_basis(side: String, finger_dir: Vector3, palm_normal: Vector3) -> Basis:
	var local_f := (HAND_FINGER_LOCAL_L if side == "L" else HAND_FINGER_LOCAL_R).normalized()
	var local_p := (HAND_PALM_LOCAL_L if side == "L" else HAND_PALM_LOCAL_R).normalized()
	var local_s := local_f.cross(local_p).normalized()
	local_p = local_s.cross(local_f).normalized()
	var want_f := finger_dir.normalized()
	var want_p := palm_normal.normalized()
	var want_s := want_f.cross(want_p).normalized()
	want_p = want_s.cross(want_f).normalized()
	var local_frame := Basis(local_f, local_p, local_s)
	var want_frame := Basis(want_f, want_p, want_s)
	return (want_frame * local_frame.transposed()).orthonormalized()

# Right grip: fingers across the grip toward -X/forward, palm
# surface facing forward-left into the backstrap.
var right_wrist_basis := _hand_basis("R", Vector3(-0.85, -0.10, -0.52), Vector3(-0.52, 0.05, 0.85))
# Left support: palm on left underside, fingers wrapping up/right
# around the handguard tube, palm normal toward tube centre.
var left_wrist_basis := _hand_basis("L", Vector3(0.55, 0.83, -0.08), Vector3(0.83, -0.55, 0.08))
# Left magazine: palm on left/rear face, fingers crossing the
# magazine toward +X/front so curl wraps the front edge.
var left_mag_wrist_basis := _hand_basis("L", Vector3(0.80, -0.35, -0.49), Vector3(0.49, 0.05, 0.80))
# Open transit hands: fingers up, palms forward.
var left_transit_wrist_basis := _hand_basis("L", Vector3(-0.15, 0.98, -0.10), Vector3(0.10, 0.10, -0.99))
var right_transit_wrist_basis := _hand_basis("R", Vector3(0.15, 0.98, -0.10), Vector3(-0.10, 0.10, -0.99))
# Right charging handle: fingers forward/down over the wings,
# palm surface facing down onto the handle.
var right_charge_wrist_basis := _hand_basis("R", Vector3(0.05, -0.35, -0.94), Vector3(0.0, -0.94, 0.35))
## Palm-BONE targets in gun-local space. The palm surface sits
## ~33 mm from the palm bone along the palm normal (measured on
## skinned verts), so bone targets are offset behind the measured
## weapon surface points; placing the bone itself on the surface
## buried the palm mesh. Mesh contact is measured separately.
const RIGHT_GRIP_CONTACT := Vector3(0.027, -0.017, 0.027)
const LEFT_SUPPORT_CONTACT := Vector3(-0.048, 0.036, -0.251)
const LEFT_MAG_CONTACT := Vector3(-0.035, -0.060, -0.090)
const RIGHT_CHARGE_CONTACT := Vector3(0.014, 0.142, 0.058)
const LEFT_TRANSIT_POINT := Vector3(-0.17, -0.25, -0.08)
const RIGHT_TRANSIT_POINT := Vector3(0.18, -0.18, 0.10)

## --- Per-weapon viewmodels (step 1, 2026-12-12) ---
## Every GunData gun carries a viewmodel_id (resources/guns/*.tres);
## the rig builds each gun's real model once under GunParts and
## set_weapon_viewmodel() shows exactly one, swapping hardpoints,
## palm contacts and part rigs (mag/charge) with it. The CAR-15
## profile is the Phase 4 rig above, unchanged (MP5 slot);
## AK = Mega AK (3dassets.dev CC0), Glock = DJMaesen Madson D9
## (CC-BY-4.0, second copy in the file hidden), 1911 = hungdo Colt
## 1911 (CC-BY, merged meshes: no separate magazine part, so its
## reload is gun roll + hand travel with no visible mag drop).
## Transforms/hardpoints below are MEASURED from each GLB's world
## geometry (vertex bounds/centroids per region, 2026-12-12):
## every gun is placed grip-at-origin, muzzle -Z, sight line at
## rig y=0.175 so the shared ADS pose centres every sight.
## Palm contacts reuse the CAR-15 surface->palm-bone deltas
## (right grip +0.027/-0.007/-0.007, left support
## -0.048/+0.008/+0.009, left mag -0.029/-0.035/-0.006,
## right charge +0.014/+0.017/+0.010) on each gun's measured
## surface points. Blender pose contacts are CAR-15-authored and
## only apply to that profile.
var weapon_viewmodel_id := "car15"
var _weapon_roots: Dictionary = {} # id -> {root, mag, charge, mag_base, charge_base}
var _use_pose_contacts := true
var hp_gun := HP_GUN
var hp_foregrip := HP_FOREGRIP
var hp_tip := HP_TIP
var hp_mag := HP_MAG
var hp_sight := HP_SIGHT
var hp_sight_front := HP_SIGHT_FRONT
var hp_eject := HP_EJECT
var hp_trigger := HP_TRIGGER
var hp_charge := HP_CHARGE
var contact_right_grip := RIGHT_GRIP_CONTACT
var contact_left_support := LEFT_SUPPORT_CONTACT
var contact_left_mag := LEFT_MAG_CONTACT
var contact_right_charge := RIGHT_CHARGE_CONTACT
## Componentwise scale on the shared clip mag/charge offsets:
## pistols drop the mag down the grip (back, not forward).
var mag_offset_scale := Vector3.ONE
var charge_offset_scale := Vector3.ONE


static func weapon_profile(viewmodel_id: String) -> Dictionary:
	match viewmodel_id:
		"mega_ak":
			# Local: muzzle z+0.385/y0.164, grip z-0.10/y0.06,
			# mag centre z0.0/y0.064, handguard underside
			# z0.17/y0.13, sight line y0.19, stock z-0.385.
			# Scaled 0.85 + yaw PI + t(0,0.0135,-0.16): full
			# size put the stock butt 0.115 m from the ADS
			# camera, filling the frame (render-checked).
			return {
				"path": "res://assets/weapons/mega-ak-wood-stock-rifle.glb",
				"xf": Transform3D(
					Basis.from_euler(Vector3(0, PI, 0)).scaled(Vector3.ONE * 0.85),
					Vector3(0.0, 0.0135, -0.16)),
				"mag_node": "magazine", "charge_node": "charge",
				"hide_node": "", "mag_seat": Vector3.ZERO,
				"hp_gun": Vector3(0.0, 0.064, -0.075),
				"hp_foregrip": Vector3(0.0, 0.120, -0.250),
				"hp_tip": Vector3(0.0, 0.153, -0.487),
				"hp_mag": Vector3(0.0, 0.068, -0.160),
				"hp_sight": Vector3(0.0, 0.175, -0.160),
				"hp_sight_front": Vector3(0.0, 0.175, -0.458),
				"hp_eject": Vector3(0.024, 0.150, -0.200),
				"hp_trigger": Vector3(0.0, 0.107, -0.194),
				"hp_charge": Vector3(0.0, 0.170, -0.043),
				"contact_right_grip": Vector3(0.027, 0.057, -0.082),
				"contact_left_support": Vector3(-0.048, 0.116, -0.231),
				"contact_left_mag": Vector3(-0.029, 0.033, -0.166),
				"contact_right_charge": Vector3(0.014, 0.187, -0.033),
				"mag_offset_scale": Vector3(1.0, 0.9, 1.2),
				"charge_offset_scale": Vector3.ONE,
			}
		"madson_d9":
			# Local (first copy): muzzle z+52.8/y17.3, grip
			# z-7.6/y-15.3, trigger z14.7/y8.2, slide top
			# y24.7, body length 69.1 -> 0.21 m (s=0.00304).
			# Mag is authored dropped below the grip; mag_seat
			# raises it into the grip along its axis. The file's
			# second copy (MAdsonD9_1, incl. shell) is hidden.
			var ms := 0.00304
			return {
				"path": "res://assets/weapons/madson-d9.glb",
				"xf": Transform3D(
					Basis.from_euler(Vector3(0, PI, 0)).scaled(Vector3.ONE * ms),
					Vector3(0.0, 0.0999, -0.003)),
				"mag_node": "mag", "charge_node": "",
				"hide_node": "MAdsonD9_1",
				"mag_seat": Vector3(0.0, 18.0 * ms, -9.0 * ms),
				"hp_gun": Vector3(0.0, 0.053, 0.020),
				"hp_foregrip": Vector3(0.0, 0.058, -0.010),
				"hp_tip": Vector3(0.0, 0.152, -0.163),
				"hp_mag": Vector3(0.0, 0.054, 0.008),
				"hp_sight": Vector3(0.0, 0.175, -0.012),
				"hp_sight_front": Vector3(0.0, 0.172, -0.150),
				"hp_eject": Vector3(0.020, 0.155, -0.050),
				"hp_trigger": Vector3(0.0, 0.125, -0.048),
				"hp_charge": Vector3(0.0, 0.165, -0.010),
				"contact_right_grip": Vector3(0.027, 0.046, 0.013),
				"contact_left_support": Vector3(-0.048, 0.066, -0.001),
				"contact_left_mag": Vector3(-0.029, 0.019, 0.002),
				"contact_right_charge": Vector3(0.014, 0.182, 0.0),
				"mag_offset_scale": Vector3(0.3, 0.65, -0.6),
				"charge_offset_scale": Vector3(0.0, 0.0, 0.0),
			}
		"colt_1911":
			# Local: muzzle x-328/y247, grip centre x67/y72,
			# trigger x-20/y164, slide top y294, length 462.6
			# -> 0.216 m (s=0.000467). Basis maps local +X
			# (rear) to rig +Z, +Y up, +Z to rig -X.
			var cs := 0.000467
			return {
				"path": "res://assets/weapons/colt-1911.glb",
				"xf": Transform3D(
					Basis(Vector3(0, 0, 1), Vector3(0, 1, 0),
						Vector3(-1, 0, 0)).scaled(Vector3.ONE * cs),
					Vector3(0.0, 0.0377, -0.0113)),
				"mag_node": "", "charge_node": "",
				"hide_node": "", "mag_seat": Vector3.ZERO,
				"hp_gun": Vector3(0.0, 0.071, 0.020),
				"hp_foregrip": Vector3(0.0, 0.066, -0.010),
				"hp_tip": Vector3(0.0, 0.153, -0.164),
				"hp_mag": Vector3(0.0, 0.045, 0.025),
				"hp_sight": Vector3(0.0, 0.175, 0.020),
				"hp_sight_front": Vector3(0.0, 0.172, -0.155),
				"hp_eject": Vector3(0.020, 0.155, -0.020),
				"hp_trigger": Vector3(0.0, 0.114, -0.021),
				"hp_charge": Vector3(0.0, 0.160, 0.045),
				"contact_right_grip": Vector3(0.027, 0.064, 0.013),
				"contact_left_support": Vector3(-0.048, 0.074, -0.001),
				"contact_left_mag": Vector3(-0.029, 0.010, 0.019),
				"contact_right_charge": Vector3(0.014, 0.177, 0.055),
				"mag_offset_scale": Vector3(0.3, 0.65, -0.6),
				"charge_offset_scale": Vector3(0.0, 0.0, 0.0),
			}
	return {}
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
## Phase 4 (Patrick 2026-12-12): hand posing is authored in Blender
## (blender/fpv/author_hands.py, bpy headless) and exported as pose
## data Godot applies: finger/thumb curl degrees + axes, wrist
## finger/palm directions, thumb opposition, reload interaction
## timelines. Runtime IK still places hands on measured hardpoints;
## Blender owns hand shape/motion, Godot owns placement. The
## code-authored profiles below remain only as a loud fallback if
## the exported data is missing (validator gates on it loading).
const POSE_DATA_PATH := "res://resources/fpv_hand_poses.json"
var pose_data: Dictionary = {}
var pose_data_loaded := false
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
const SHOULDER_SHIFT_RATE := 60.0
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
## Interaction weights are explicit and separately measurable. The
## old single left_blend only meant "support-hand weight", so 0.00
## during reload was misread as failed IK while the validator never
## measured the magazine target. Phase 3 names every contact:
## left support / magazine / transit and right grip / charge /
## transit. A contact phase is only valid when its own weight is ~1
## AND the rendered palm/finger mesh is at that moving part.
var left_blend_target := 1.0 # left support-hand (handguard) weight
var left_mag_blend_target := 0.0 # left magazine-contact weight
var left_transit_blend_target := 0.0 # left open-hand travel weight
var right_charge_blend_target := 0.0 # right charging-handle weight
var right_transit_blend_target := 0.0 # right open-hand travel weight
# Compatibility for older probes: this used to mean left hand had
# travelled from magazine to charging handle. The right hand racks
# now, so expose the right charge weight under the old name too.
var left_charge_blend := 0.0
var finger_open := 0.0 # 0 curled on grip, 1 open (inspect)

var _arms_root: Node3D
var _gun_root: Node3D
var _clip := ""
var _left_blend := 1.0 # actual smoothed left support weight
var _left_mag_blend := 0.0 # actual smoothed left magazine weight
var _left_transit_blend := 0.0
var _right_charge_blend := 0.0 # actual smoothed right charge weight
var _right_transit_blend := 0.0
var _interaction_targets := {} # last solved rig-space contact points
var _bones := {} # name -> idx
var _l1 := {}
var _l2 := {}
var _shoulder_shift := {"L": Vector3.ZERO, "R": Vector3.ZERO}
var _cuff_caps := {}
var _contact_cache := {}
var _cuff_local := {}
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
	# Per-weapon viewmodels: register the CAR-15 (Phase 4 rig,
	# MP5 slot) and build the other guns' real models alongside,
	# hidden until set_weapon_viewmodel() selects one.
	_weapon_roots["car15"] = {
		"root": _gun_root, "mag": part_mag, "charge": part_charge,
		"mag_base": _mag_base, "charge_base": _charge_base,
	}
	for alt_id in ["mega_ak", "madson_d9", "colt_1911"]:
		_build_alt_gun(alt_id)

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

	_load_pose_data()
	_build_contact_cache()
	_build_cuff_caps()

	# --- Clips ---
	player = AnimationPlayer.new()
	# Manual advance only: viewmodel/tools call advance(delta).
	# Auto process + manual advance double-stepped clips, so reload
	# phases ran ~2x fast and validator mesh sampling (real seconds)
	# could finish a clip mid-measurement.
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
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



## Build one alternate gun's real model under GunParts (hidden):
## model node at the profile transform, magazine/charge nodes
## reparented into part rigs so the shared clips move them.
func _build_alt_gun(viewmodel_id: String) -> void:
	var prof := weapon_profile(viewmodel_id)
	if prof.is_empty():
		push_warning("[FpvBsRig] no weapon profile: " + viewmodel_id)
		return
	var scene: Node3D = TryHardsViewmodel.load_glb_scene(prof["path"])
	if scene == null:
		push_warning("[FpvBsRig] weapon model load failed: " + viewmodel_id)
		return
	var root := Node3D.new()
	root.name = "Gun_" + viewmodel_id
	gun_parts.add_child(root)
	scene.name = "Model_" + viewmodel_id
	scene.transform = prof["xf"]
	root.add_child(scene)
	var hide_name: String = prof["hide_node"]
	if hide_name != "":
		var dup := _find_named(scene, hide_name) as Node3D
		if dup != null:
			dup.visible = false
		else:
			push_warning("[FpvBsRig] duplicate node not found: " + hide_name)
	var mag_root := Node3D.new()
	mag_root.name = "MagRig_" + viewmodel_id
	gun_parts.add_child(mag_root)
	var charge_root := Node3D.new()
	charge_root.name = "ChargeRig_" + viewmodel_id
	gun_parts.add_child(charge_root)
	_reparent_part(scene, prof["mag_node"], mag_root)
	_reparent_part(scene, prof["charge_node"], charge_root)
	# Seat offset AFTER reparenting: _reparent_part preserves the
	# global transform, so a pre-set seat would be cancelled.
	mag_root.position = prof["mag_seat"]
	root.visible = false
	mag_root.visible = false
	charge_root.visible = false
	_weapon_roots[viewmodel_id] = {
		"root": root, "mag": mag_root, "charge": charge_root,
		"mag_base": mag_root.position, "charge_base": charge_root.position,
	}


## Move a named model node into a part rig, preserving its
## GunParts-space transform (the part rig then carries clip
## offsets on top). Empty name = the model has no such part
## (Colt merged meshes, pistol slides): the empty part rig
## still carries the hand targets, it just moves no mesh.
func _reparent_part(scene: Node3D, node_name: String, part: Node3D) -> void:
	if node_name == "":
		return
	var node := _find_named(scene, node_name) as Node3D
	if node == null:
		push_warning("[FpvBsRig] part node not found: " + node_name)
		return
	var xf: Transform3D = part.global_transform.affine_inverse() \
		* node.global_transform
	node.get_parent().remove_child(node)
	part.add_child(node)
	node.transform = xf


## Show one weapon's viewmodel: swap visible model, part rigs,
## hardpoints and palm contacts together. Unknown id keeps the
## current gun and warns (never a placeholder swap).
func set_weapon_viewmodel(viewmodel_id: String) -> bool:
	if not _weapon_roots.has(viewmodel_id):
		push_warning("[FpvBsRig] unknown weapon viewmodel: " + viewmodel_id)
		return false
	weapon_viewmodel_id = viewmodel_id
	mag_offset = Vector3.ZERO
	mag_rot = Vector3.ZERO
	charge_offset = Vector3.ZERO
	for id in _weapon_roots.keys():
		var entry: Dictionary = _weapon_roots[id]
		var on: bool = id == viewmodel_id
		(entry["root"] as Node3D).visible = on
		(entry["mag"] as Node3D).visible = on
		(entry["charge"] as Node3D).visible = on
	var active_entry: Dictionary = _weapon_roots[viewmodel_id]
	part_mag = active_entry["mag"]
	part_charge = active_entry["charge"]
	_mag_base = active_entry["mag_base"]
	_charge_base = active_entry["charge_base"]
	_use_pose_contacts = viewmodel_id == "car15"
	if viewmodel_id == "car15":
		hp_gun = HP_GUN
		hp_foregrip = HP_FOREGRIP
		hp_tip = HP_TIP
		hp_mag = HP_MAG
		hp_sight = HP_SIGHT
		hp_sight_front = HP_SIGHT_FRONT
		hp_eject = HP_EJECT
		hp_trigger = HP_TRIGGER
		hp_charge = HP_CHARGE
		contact_right_grip = RIGHT_GRIP_CONTACT
		contact_left_support = LEFT_SUPPORT_CONTACT
		contact_left_mag = LEFT_MAG_CONTACT
		contact_right_charge = RIGHT_CHARGE_CONTACT
		mag_offset_scale = Vector3.ONE
		charge_offset_scale = Vector3.ONE
	else:
		var prof := weapon_profile(viewmodel_id)
		hp_gun = prof["hp_gun"]
		hp_foregrip = prof["hp_foregrip"]
		hp_tip = prof["hp_tip"]
		hp_mag = prof["hp_mag"]
		hp_sight = prof["hp_sight"]
		hp_sight_front = prof["hp_sight_front"]
		hp_eject = prof["hp_eject"]
		hp_trigger = prof["hp_trigger"]
		hp_charge = prof["hp_charge"]
		contact_right_grip = prof["contact_right_grip"]
		contact_left_support = prof["contact_left_support"]
		contact_left_mag = prof["contact_left_mag"]
		contact_right_charge = prof["contact_right_charge"]
		mag_offset_scale = prof["mag_offset_scale"]
		charge_offset_scale = prof["charge_offset_scale"]
	(hardpoints["HP_gun"] as Marker3D).position = hp_gun
	(hardpoints["HP_Hand_Left_IK"] as Marker3D).position = hp_foregrip
	(hardpoints["HP_tip"] as Marker3D).position = hp_tip
	(hardpoints["HP_mag"] as Marker3D).position = hp_mag
	(hardpoints["HP_sight"] as Marker3D).position = hp_sight
	(hardpoints["HP_sight_front"] as Marker3D).position = hp_sight_front
	(hardpoints["HP_eject"] as Marker3D).position = hp_eject
	(hardpoints["HP_barrel_base"] as Marker3D).position = Vector3(0.0, hp_tip.y, hp_tip.z * 0.35)
	(hardpoints["HP_trigger"] as Marker3D).position = hp_trigger
	(hardpoints["HP_charge"] as Marker3D).position = hp_charge
	if active:
		_solve(0.0)
	return true


## Load Blender-authored hand pose data and apply wrist bases.
## Missing/invalid data is a loud error, never a silent placeholder:
## the fallback profiles keep the game running, the validator FAILs.
func _load_pose_data() -> void:
	pose_data = {}
	pose_data_loaded = false
	if not FileAccess.file_exists(POSE_DATA_PATH):
		push_error("[FpvBsRig] Blender pose data missing: " + POSE_DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(POSE_DATA_PATH))
	if not (parsed is Dictionary) or not (parsed as Dictionary).has("interactions"):
		push_error("[FpvBsRig] Blender pose data invalid: " + POSE_DATA_PATH)
		return
	pose_data = parsed
	pose_data_loaded = true
	var bases := {
		"right_grip": ["R", "right_wrist_basis"],
		"left_support": ["L", "left_wrist_basis"],
		"left_magazine": ["L", "left_mag_wrist_basis"],
		"left_transit": ["L", "left_transit_wrist_basis"],
		"right_transit": ["R", "right_transit_wrist_basis"],
		"right_charge": ["R", "right_charge_wrist_basis"],
	}
	for name in bases.keys():
		var inter := _pose_interaction(name)
		if inter.has("wrist_finger_dir") and inter.has("wrist_palm_normal"):
			set(bases[name][1], _hand_basis(bases[name][0],
				_arr3(inter["wrist_finger_dir"]), _arr3(inter["wrist_palm_normal"])))


func _pose_interaction(name: String) -> Dictionary:
	if not pose_data_loaded:
		return {}
	var interactions: Dictionary = pose_data.get("interactions", {})
	return interactions.get(name, {})


static func _arr3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## Authored curl profile for one interaction, degrees -> radians.
## Returns {} when Blender data is absent (caller uses fallback).
func _pose_curl_profile(name: String) -> Dictionary:
	var inter := _pose_interaction(name)
	if not inter.has("finger_curl_deg"):
		return {}
	var out := {}
	var deg: Dictionary = inter["finger_curl_deg"]
	for finger in deg.keys():
		var angles := []
		for v in deg[finger]:
			angles.append(deg_to_rad(float(v)))
		out[finger] = angles
	return out


func _pose_axis(name: String, key: String, fallback: Vector3) -> Vector3:
	var inter := _pose_interaction(name)
	if inter.has(key):
		return _arr3(inter[key])
	return fallback


## Palm-bone contact point authored in Blender pose data (trim
## behind the measured weapon surface), or the measured fallback.
func _pose_contact(name: String, fallback: Vector3) -> Vector3:
	var inter := _pose_interaction(name)
	if inter.has("contact_point"):
		return _arr3(inter["contact_point"])
	return fallback


## Contact for the ACTIVE weapon: Blender pose contacts are
## CAR-15-authored, so other guns use their measured profile
## contacts (the fallback) instead of the CAR-15 points.
func _contact(name: String, fallback: Vector3) -> Vector3:
	if not _use_pose_contacts:
		return fallback
	return _pose_contact(name, fallback)


## Reload interaction timeline keys [[t, weight], ...] from Blender
## data, or the fallback keys when data is absent.
func _pose_timeline(kind: String, track: String, fallback: Array) -> Array:
	if not pose_data_loaded:
		return fallback
	var timelines: Dictionary = pose_data.get("reload_timelines", {})
	var tl: Dictionary = timelines.get(kind, {})
	if not tl.has(track):
		return fallback
	var out := []
	for kv in tl[track]:
		out.append([float(kv[0]), float(kv[1])])
	return out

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
	# Part offsets must never cubic-overshoot: the old charge track
	# interpolated to z=-0.112 before the rack phase. Only gun pose
	# tracks use cubic smoothing; contacts/parts are linear.
	a.track_set_interpolation_type(t, Animation.INTERPOLATION_CUBIC if prop in ["clip_pos", "clip_rot"] else Animation.INTERPOLATION_LINEAR)
	for k in keys:
		a.track_insert_key(t, float(k[0]), k[1])


## Non-reload clips seat the magazine/charge: without these
## tracks a weapon swap mid-reload left the new gun's mag
## dropped (clip properties persist across clip changes).
func _seat_parts(a: Animation) -> void:
	_track(a, "mag_offset", [[0.0, Vector3.ZERO]])
	_track(a, "mag_rot", [[0.0, Vector3.ZERO]])
	_track(a, "charge_offset", [[0.0, Vector3.ZERO]])


func _interaction_tracks(a: Animation, support: Array, mag: Array = [[0.0, 0.0]], left_transit: Array = [[0.0, 0.0]], charge: Array = [[0.0, 0.0]], right_transit: Array = [[0.0, 0.0]]) -> void:
	_track(a, "left_blend_target", support)
	_track(a, "left_mag_blend_target", mag)
	_track(a, "left_transit_blend_target", left_transit)
	_track(a, "right_charge_blend_target", charge)
	_track(a, "right_transit_blend_target", right_transit)


func _clip_idle() -> Animation:
	var a := _anim(2.4, true)
	_track(a, "clip_pos", [[0.0, Vector3.ZERO], [1.2, Vector3(0, 0.004, 0)], [2.4, Vector3.ZERO]])
	_track(a, "clip_rot", [[0.0, Vector3.ZERO], [1.2, Vector3(0.008, 0.006, 0)], [2.4, Vector3.ZERO]])
	_seat_parts(a)
	_interaction_tracks(a, [[0.0, 1.0]])
	return a


func _clip_loco(period: float, bob: float, sway: float) -> Animation:
	var a := _anim(period, true)
	_track(a, "clip_pos", [
		[0.0, Vector3(0, 0, 0)], [period * 0.25, Vector3(sway * 0.4, -bob, 0)],
		[period * 0.5, Vector3(0, 0, 0)], [period * 0.75, Vector3(-sway * 0.4, -bob, 0)],
		[period, Vector3.ZERO]])
	_track(a, "clip_rot", [
		[0.0, Vector3(0, 0, sway)], [period * 0.5, Vector3(0, 0, -sway)], [period, Vector3(0, 0, sway)]])
	_seat_parts(a)
	_interaction_tracks(a, [[0.0, 1.0]])
	return a


func _clip_shot() -> Animation:
	var a := _anim(0.28, false)
	_track(a, "clip_pos", [[0.0, Vector3(0, 0, 0.035)], [0.28, Vector3.ZERO]])
	_track(a, "clip_rot", [[0.0, Vector3(0.055, 0, 0.01)], [0.28, Vector3.ZERO]])
	_track(a, "charge_offset", [
		[0.0, Vector3.ZERO], [0.05, Vector3(0, 0, 0.045)],
		[0.14, Vector3(0, 0, 0.045)], [0.28, Vector3.ZERO]])
	_interaction_tracks(a, [[0.0, 1.0]])
	return a


## Reload timelines are contact-first. The left hand releases the
## handguard, travels through an open transit target, establishes
## magazine contact, and only then does the magazine move. It stays
## attached through removal/insertion, releases after seating, and
## returns to support. Empty reload then transfers support to the
## left hand while the RIGHT hand leaves the grip, travels to the
## charging handle, pulls it, releases, and returns. Normalized
## 1.0 s clip; viewmodel rescales to GunData reload time.
func _clip_reload(full: bool) -> Animation:
	var a := _anim(1.0, false)
	_track(a, "clip_rot", [
		[0.0, Vector3.ZERO], [0.16, Vector3(0.10, -0.12, -0.38)],
		[0.52, Vector3(0.12, -0.10, -0.42)], [0.76, Vector3(0.05, -0.03, -0.14)],
		[0.88, Vector3(0.02, 0.0, -0.05)], [1.0, Vector3.ZERO]])
	_track(a, "clip_pos", [
		[0.0, Vector3.ZERO], [0.24, Vector3(0, 0.03, 0.02)],
		[0.66, Vector3(0, 0.035, 0.02)], [1.0, Vector3.ZERO]])
	if full:
		# Left hand: support -> transit -> magazine -> transit ->
		# support. Magazine seats at 0.64; support is restored before
		# the right hand leaves the grip.
		_interaction_tracks(a,
			_pose_timeline("empty", "support", [[0.0, 1.0], [0.07, 1.0], [0.14, 0.0], [0.74, 0.0], [0.82, 1.0], [1.0, 1.0]]),
			_pose_timeline("empty", "magazine", [[0.0, 0.0], [0.14, 0.0], [0.20, 1.0], [0.66, 1.0], [0.74, 0.0], [1.0, 0.0]]),
			_pose_timeline("empty", "left_transit", [[0.0, 0.0], [0.07, 0.0], [0.14, 1.0], [0.20, 0.0], [0.66, 0.0], [0.74, 1.0], [0.82, 0.0], [1.0, 0.0]]),
			_pose_timeline("empty", "charge", [[0.0, 0.0], [0.78, 0.0], [0.85, 1.0], [0.94, 1.0], [0.955, 0.0], [1.0, 0.0]]),
			_pose_timeline("empty", "right_transit", [[0.0, 0.0], [0.72, 0.0], [0.78, 1.0], [0.85, 0.0], [0.94, 0.0], [0.955, 1.0], [1.0, 0.0]]))
	else:
		_interaction_tracks(a,
			_pose_timeline("tactical", "support", [[0.0, 1.0], [0.07, 1.0], [0.14, 0.0], [0.84, 0.0], [0.93, 1.0], [1.0, 1.0]]),
			_pose_timeline("tactical", "magazine", [[0.0, 0.0], [0.14, 0.0], [0.20, 1.0], [0.76, 1.0], [0.84, 0.0], [1.0, 0.0]]),
			_pose_timeline("tactical", "left_transit", [[0.0, 0.0], [0.07, 0.0], [0.14, 1.0], [0.20, 0.0], [0.76, 0.0], [0.84, 1.0], [0.93, 0.0], [1.0, 0.0]]))
	# Magazine movement starts only after contact at 0.24 and follows
	# the measured removal direction. Tactical seats at 0.78; empty
	# seats earlier at 0.64 to leave time for the right-hand rack.
	var out1: Vector3 = MAG_REMOVE_DIR * 0.05
	var out2: Vector3 = MAG_REMOVE_DIR * 0.16 + Vector3(-0.015, 0.0, 0.01)
	if full:
		_track(a, "mag_offset", [
			[0.0, Vector3.ZERO], [0.24, Vector3.ZERO], [0.36, out1],
			[0.48, out2], [0.54, out2 + Vector3(0, -0.01, 0)],
			[0.60, Vector3.ZERO], [1.0, Vector3.ZERO]])
		_track(a, "mag_rot", [
			[0.0, Vector3.ZERO], [0.24, Vector3.ZERO],
			[0.48, Vector3(0.5, 0, 0.25)], [0.54, Vector3(0.5, 0, 0.25)],
			[0.60, Vector3.ZERO], [1.0, Vector3.ZERO]])
		# Charging handle moves only while right charge weight is 1.
		_track(a, "charge_offset", [
			[0.0, Vector3.ZERO], [0.87, Vector3.ZERO],
			[0.925, Vector3(0, 0, 0.055)], [0.94, Vector3(0, 0, 0.055)],
			[0.97, Vector3.ZERO], [1.0, Vector3.ZERO]])
	else:
		_track(a, "mag_offset", [
			[0.0, Vector3.ZERO], [0.24, Vector3.ZERO], [0.38, out1],
			[0.54, out2], [0.62, out2 + Vector3(0, -0.01, 0)],
			[0.76, Vector3.ZERO], [1.0, Vector3.ZERO]])
		_track(a, "mag_rot", [
			[0.0, Vector3.ZERO], [0.24, Vector3.ZERO],
			[0.54, Vector3(0.5, 0, 0.25)], [0.62, Vector3(0.5, 0, 0.25)],
			[0.76, Vector3.ZERO], [1.0, Vector3.ZERO]])
		_track(a, "charge_offset", [[0.0, Vector3.ZERO]])
	return a

func _clip_draw() -> Animation:
	var a := _anim(0.6, false)
	_track(a, "clip_pos", [
		[0.0, Vector3(0.05, -0.22, 0.10)], [0.6, Vector3.ZERO]])
	_track(a, "clip_rot", [
		[0.0, Vector3(0.55, -0.25, 0.2)], [0.6, Vector3.ZERO]])
	_seat_parts(a)
	_interaction_tracks(a, [[0.0, 1.0]])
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
	_interaction_tracks(a, [[0.0, 1.0], [0.5, 0.0], [2.6, 0.0], [3.0, 1.0]], [[0.0, 0.0]], [[0.0, 0.0], [0.5, 1.0], [2.6, 1.0], [3.0, 0.0]])
	_seat_parts(a)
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
		part_mag.position = _mag_base + mag_offset * mag_offset_scale
		part_mag.rotation = mag_rot
	if part_charge != null:
		part_charge.position = _charge_base + charge_offset * charge_offset_scale
	# Interaction weights come from the clip timeline itself (release,
	# transit and contact are authored phases). A short 40 ms ramp
	# only prevents a pop when clips are interrupted; it must not lag
	# behind a moving magazine/charging handle.
	var rate := delta / 0.008 if delta > 0.0 else 1.0
	_left_blend = clampf(move_toward(_left_blend, clampf(left_blend_target, 0.0, 1.0), rate), 0.0, 1.0)
	_left_mag_blend = clampf(move_toward(_left_mag_blend, clampf(left_mag_blend_target, 0.0, 1.0), rate), 0.0, 1.0)
	_left_transit_blend = clampf(move_toward(_left_transit_blend, clampf(left_transit_blend_target, 0.0, 1.0), rate), 0.0, 1.0)
	_right_charge_blend = clampf(move_toward(_right_charge_blend, clampf(right_charge_blend_target, 0.0, 1.0), rate), 0.0, 1.0)
	_right_transit_blend = clampf(move_toward(_right_transit_blend, clampf(right_transit_blend_target, 0.0, 1.0), rate), 0.0, 1.0)
	left_charge_blend = _right_charge_blend # legacy probe compatibility
	# Reset arm bones to rest, then solve (idempotent, no accumulation).
	for side in ["L", "R"]:
		for suffix in (["_arm_02", "_elbow_03", "_wrist_04"] if side == "L" else ["_arm_025", "_elbow_026", "_wrist_027"]):
			var idx: int = _bones[side + suffix]
			skeleton.set_bone_pose(idx, skeleton.get_bone_rest(idx))
	# Palm-surface targets in rig space. Moving contacts are composed
	# through the actual part-rig transforms (including magazine
	# rotation), so the hand follows the part it is holding.
	var gun_xf := Transform3D(Basis.from_euler(clip_rot), clip_pos)
	var right_grip_weight := clampf(1.0 - _right_charge_blend - _right_transit_blend, 0.0, 1.0)
	var grip_basis: Basis = Basis.from_euler(clip_rot) * Basis.from_euler(right_wrist_euler) * right_wrist_basis
	var charge_basis: Basis = Basis.from_euler(clip_rot) * right_charge_wrist_basis
	var right_transit_basis: Basis = Basis.from_euler(clip_rot) * right_transit_wrist_basis
	var right_basis := _blend_basis([
		[grip_basis, right_grip_weight],
		[charge_basis, _right_charge_blend],
		[right_transit_basis, _right_transit_blend]])
	var support_basis: Basis = Basis.from_euler(clip_rot) * Basis.from_euler(left_wrist_euler) * left_wrist_basis
	var mag_basis: Basis = Basis.from_euler(clip_rot) * Basis.from_euler(mag_rot) * left_mag_wrist_basis
	var left_transit_basis: Basis = Basis.from_euler(clip_rot) * left_transit_wrist_basis
	var left_basis := _blend_basis([
		[support_basis, _left_blend],
		[mag_basis, _left_mag_blend],
		[left_transit_basis, _left_transit_blend]])
	var grip_contact: Vector3 = gun_xf * _contact("right_grip", contact_right_grip)
	var support_contact: Vector3 = gun_xf * _contact("left_support", contact_left_support)
	# Magazine contact is authored in gun space; the part rig
	# carries only the clip offset (plus the Madson seat raise,
	# which is already inside contact_left_mag), so compose the
	# offset/rotation about the contact, not _mag_base.
	var mag_xf := gun_xf * Transform3D(Basis.from_euler(mag_rot),
		mag_offset * mag_offset_scale)
	var mag_contact: Vector3 = mag_xf * _contact("left_magazine", contact_left_mag)
	var charge_xf := gun_xf * Transform3D(Basis.IDENTITY,
		charge_offset * charge_offset_scale)
	var charge_contact: Vector3 = charge_xf * _contact("right_charge", contact_right_charge)
	var left_transit_contact: Vector3 = gun_xf * _pose_contact("left_transit", LEFT_TRANSIT_POINT)
	var right_transit_contact: Vector3 = gun_xf * _pose_contact("right_transit", RIGHT_TRANSIT_POINT)
	_interaction_targets = {
		"right_grip": grip_contact,
		"left_support": support_contact,
		"left_magazine": mag_contact,
		"right_charge": charge_contact,
		"left_transit": left_transit_contact,
		"right_transit": right_transit_contact,
	}
	var right_target := _weighted_point([
		[_wrist_target_for_contact("R", grip_contact, grip_basis) + right_wrist_offset, right_grip_weight],
		[_wrist_target_for_contact("R", charge_contact, charge_basis), _right_charge_blend],
		[_wrist_target_for_contact("R", right_transit_contact, right_transit_basis), _right_transit_blend]])
	var left_target := _weighted_point([
		[_wrist_target_for_contact("L", support_contact, support_basis) + left_wrist_offset, _left_blend],
		[_wrist_target_for_contact("L", mag_contact, mag_basis), _left_mag_blend],
		[_wrist_target_for_contact("L", left_transit_contact, left_transit_basis), _left_transit_blend]])
	_solve_arm("R", right_target, delta)
	_solve_arm("L", left_target, delta)
	_pin_wrist("R", right_basis)
	_pin_wrist("L", left_basis)
	_apply_finger_curl()
	if right_grip_weight > 0.65:
		_aim_index_at_trigger(gun_xf)
	_update_cuff_caps()

func _weighted_point(items: Array) -> Vector3:
	var total := 0.0
	var out := Vector3.ZERO
	for item in items:
		var w := clampf(float(item[1]), 0.0, 1.0)
		total += w
		out += (item[0] as Vector3) * w
	return out / total if total > 0.0001 else Vector3.ZERO


func _blend_basis(items: Array) -> Basis:
	var total := 0.0
	var acc := Quaternion(0, 0, 0, 0)
	var reference := Quaternion.IDENTITY
	var have_reference := false
	for item in items:
		var w := clampf(float(item[1]), 0.0, 1.0)
		if w <= 0.0001:
			continue
		var q: Quaternion = (item[0] as Basis).orthonormalized().get_rotation_quaternion()
		if not have_reference:
			reference = q
			have_reference = true
		elif q.dot(reference) < 0.0:
			q = Quaternion(-q.x, -q.y, -q.z, -q.w)
		acc = Quaternion(acc.x + q.x * w, acc.y + q.y * w,
			acc.z + q.z * w, acc.w + q.w * w)
		total += w
	if total <= 0.0001 or acc.length() < 0.0001:
		return Basis.IDENTITY
	return Basis(acc.normalized())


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
	var trigger: Vector3 = gun_xf * hp_trigger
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
	_curl_hand("L")
	_curl_hand("R")


func _curl_hand(side: String) -> void:
	# Interaction-specific anatomy, authored in Blender and exported
	# as pose data (degrees per joint + axes + thumb opposition);
	# blended by the same weights that drive the IK target. The
	# code profiles below are the pre-Phase-4 fallback only, used
	# (loudly, validator FAILs) if the Blender export is missing.
	var items := [] # [interaction_name, weight, fallback_profile, fallback_axis, fallback_thumb_axis]
	if side == "L":
		items = [
			["left_support", _left_blend, {
				"point": [0.55, 0.75, 0.55, 0.25],
				"middle": [0.80, 1.00, 0.70, 0.30],
				"ring": [0.90, 1.05, 0.75, 0.30],
				"pink": [0.75, 0.90, 0.65, 0.25],
				"thumb": [0.10, 0.20, 0.15, 0.05]},
				Vector3(0, 0, -1), Vector3(0, 1, 0)],
			["left_magazine", _left_mag_blend, {
				"point": [1.15, 1.35, 1.00, 0.45],
				"middle": [1.00, 1.25, 0.95, 0.40],
				"ring": [0.90, 1.10, 0.85, 0.40],
				"pink": [0.95, 1.05, 0.80, 0.35],
				"thumb": [0.45, 0.55, 0.40, 0.20]},
				Vector3(0, -1, 0), Vector3(0, 0, 1)],
			["left_transit", _left_transit_blend, {
				"point": [0.18, 0.25, 0.18, 0.08],
				"middle": [0.20, 0.28, 0.20, 0.08],
				"ring": [0.22, 0.30, 0.20, 0.08],
				"pink": [0.25, 0.32, 0.22, 0.08],
				"thumb": [0.12, 0.18, 0.12, 0.05]},
				Vector3(1, 0, 0), Vector3(1, 0, 0)],
		]
	else:
		var grip_weight := clampf(1.0 - _right_charge_blend - _right_transit_blend, 0.0, 1.0)
		items = [
			["right_grip", grip_weight, {
				"point": TRIGGER_CURL,
				"middle": [0.95, 1.15, 0.80, 0.35],
				"ring": [1.00, 1.20, 0.85, 0.35],
				"pink": [1.05, 1.20, 0.85, 0.35],
				"thumb": [0.30, 0.42, 0.30, 0.15]},
				Vector3(0, -1, 0), Vector3(0, 0, 1)],
			["right_charge", _right_charge_blend, {
				"point": [0.95, 1.20, 0.90, 0.40],
				"middle": [1.00, 1.25, 0.90, 0.40],
				"ring": [0.70, 0.90, 0.65, 0.30],
				"pink": [0.55, 0.75, 0.55, 0.25],
				"thumb": [0.35, 0.45, 0.32, 0.15]},
				Vector3(-1, 0, 0), Vector3(0, 1, 0)],
			["right_transit", _right_transit_blend, {
				"point": [0.18, 0.25, 0.18, 0.08],
				"middle": [0.20, 0.28, 0.20, 0.08],
				"ring": [0.22, 0.30, 0.20, 0.08],
				"pink": [0.25, 0.32, 0.22, 0.08],
				"thumb": [0.12, 0.18, 0.12, 0.05]},
				Vector3(1, 0, 0), Vector3(1, 0, 0)],
		]
	var profile_items := []
	var axis := Vector3.ZERO
	var thumb_axis := Vector3.ZERO
	var opposition_axis := Vector3.ZERO
	var opposition_weight := 0.0
	for item in items:
		var name: String = item[0]
		var w := clampf(float(item[1]), 0.0, 1.0)
		var authored := _pose_curl_profile(name)
		if not authored.is_empty():
			profile_items.append([authored, w])
		else:
			# Fallback angles are pre-scale; bake the scale in so the
			# blend matches authored (final-angle) profiles.
			var scaled := {}
			for finger in item[2].keys():
				var sc := thumb_curl_scale if finger == "thumb" else finger_curl_scale
				var angles := []
				for v in item[2][finger]:
					angles.append(float(v) * sc)
				scaled[finger] = angles
			profile_items.append([scaled, w])
		axis += _pose_axis(name, "curl_axis", item[3]) * w
		thumb_axis += _pose_axis(name, "thumb_axis", item[4]) * w
		var inter := _pose_interaction(name)
		opposition_axis += _pose_axis(name, "thumb_opposition_axis", Vector3(0, 0, -1)) * w
		opposition_weight += float(inter.get("thumb_opposition_weight", 0.65)) * w
	var profiles := _blend_profiles(profile_items)
	if axis.length() < 0.001:
		axis = Vector3(0, -1, 0)
	if thumb_axis.length() < 0.001:
		thumb_axis = axis
	if opposition_axis.length() < 0.001:
		opposition_axis = Vector3(0, 0, -1)
	axis = axis.normalized()
	thumb_axis = thumb_axis.normalized()
	opposition_axis = opposition_axis.normalized()
	var inspect_open := 1.0 - 0.75 * clampf(finger_open, 0.0, 1.0) if side == "L" else 1.0
	for finger in ["point", "middle", "ring", "pink", "thumb"]:
		_curl_finger(side, finger, profiles[finger],
			thumb_axis if finger == "thumb" else axis, inspect_open,
			opposition_axis, opposition_weight)


func _blend_profiles(items: Array) -> Dictionary:
	var out := {}
	var total := 0.0
	for item in items:
		total += clampf(float(item[1]), 0.0, 1.0)
	if total < 0.0001:
		total = 1.0
	for finger in ["point", "middle", "ring", "pink", "thumb"]:
		var angles := [0.0, 0.0, 0.0, 0.0]
		for item in items:
			var w := clampf(float(item[1]), 0.0, 1.0) / total
			var src: Array = item[0][finger]
			for j in range(4):
				angles[j] += float(src[j]) * w
		out[finger] = angles
	return out


func _curl_finger(side: String, finger: String, angles: Array,
		axis_gun: Vector3, open_scale: float,
		opposition_axis: Vector3 = Vector3(0, 0, -1),
		opposition_weight: float = 0.65) -> void:
	# Finger bone names: L_point1_09, L_point2_00, ... (suffix varies).
	# All four joints curl from REST every frame: no accumulation.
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
		var axis_rig: Vector3 = Basis.from_euler(clip_rot) * axis_gun
		if finger == "thumb" and j == 0:
			# Thumb opposition is a base rotation, not just flexion:
			# rotate the metacarpal toward the fingers before curling.
			axis_rig = (axis_rig + Basis.from_euler(clip_rot) * opposition_axis * opposition_weight).normalized()
		var parent_basis: Basis = _bone_rig_xf(parent_i).basis.orthonormalized()
		var axis_parent: Vector3 = (parent_basis.inverse() * axis_rig).normalized()
		# Angles are final joint flexion (Blender-authored degrees,
		# or fallback profiles with their scale already baked in).
		var q_curl := Quaternion(axis_parent, float(angles[j]) * open_scale)
		var rest_rot: Quaternion = skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(idx, (q_curl * rest_rot).normalized())


# --- Actual rendered-mesh contact sampling ---
# Palm-bone distance is only IK reach evidence. These functions skin
# the real hand vertices (plus triangle centroids) and measure
# point-to-triangle distance against the real weapon part meshes.
# Weapon shells are open/duplicated, so naive signed distance is
# unreliable. Phase 4 signed penetration instead orients each
# closest triangle's geometric normal away from the measured
# interior reference of its region (handguard axis / grip /
# magazine / charge / trigger centre) and only trusts the sign
# when the closest point is triangle-interior; deepest candidates
# are cross-checked by ray-parity against deduplicated region
# triangles. Behind-plane depth remains a diagnostic.

func _build_contact_cache() -> void:
	_contact_cache.clear()
	var arms_mi := _find_skinned_mesh(_arms_root)
	if arms_mi == null or arms_mi.skin == null or arms_mi.mesh == null:
		push_warning("[FpvBsRig] skinned arms mesh missing for contact sampling")
		return
	var skin := arms_mi.skin
	var slot_bone: Array[int] = []
	var slot_bind: Array[Transform3D] = []
	for slot in skin.get_bind_count():
		var bone := skin.get_bind_bone(slot)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(slot))
		slot_bone.append(bone)
		slot_bind.append(skin.get_bind_pose(slot))
	var hand_points := {} # "L_palm" -> Array of [pos, normal, bones, weights]
	var cuff_points := {"L": [], "R": []}
	for surface in arms_mi.mesh.get_surface_count():
		var arrays := arms_mi.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if verts.is_empty() or bones.is_empty() or weights.is_empty():
			continue
		var per := bones.size() / verts.size()
		var dominant: Array[String] = []
		for v in verts.size():
			var best_slot := -1
			var best_w := -1.0
			for k in per:
				var w := weights[v * per + k]
				if w > best_w:
					best_w = w
					best_slot = bones[v * per + k]
			var bone_idx := slot_bone[best_slot] if best_slot >= 0 and best_slot < slot_bone.size() else -1
			var bone_name := skeleton.get_bone_name(bone_idx) if bone_idx >= 0 else ""
			dominant.append(bone_name)
			var group := _hand_group(bone_name)
			if group != "":
				if not hand_points.has(group):
					hand_points[group] = []
				hand_points[group].append([verts[v], normals[v],
					_vertex_slots(bones, v, per), _vertex_weights(weights, v, per)])
			# Sleeve-end ring is arm-weighted, not elbow-weighted:
			# collect arm+elbow verts raw and transform to elbow-local
			# after the loop.
			if (bone_name.begins_with("L_arm") or bone_name.begins_with("L_elbow")
					or bone_name.begins_with("R_arm") or bone_name.begins_with("R_elbow")):
				cuff_points[bone_name.substr(0, 1)].append(verts[v])
		# Triangle centroids close the gaps between sparse vertices.
		var tri_count := indices.size() / 3 if not indices.is_empty() else verts.size() / 3
		for t in tri_count:
			var ids := [0, 0, 0]
			for k in 3:
				ids[k] = indices[t * 3 + k] if not indices.is_empty() else t * 3 + k
			var groups := [_hand_group(dominant[ids[0]]),
				_hand_group(dominant[ids[1]]), _hand_group(dominant[ids[2]])]
			var group := ""
			for g in groups:
				if g != "" and groups.count(g) >= 2:
					group = g
					break
			if group == "":
				continue
			var pos := (verts[ids[0]] + verts[ids[1]] + verts[ids[2]]) / 3.0
			var normal := (normals[ids[0]] + normals[ids[1]] + normals[ids[2]]).normalized()
			# Skin centroid with the first corner's weights; all three
			# corners belong to the same hand region by majority vote.
			hand_points[group].append([pos, normal,
				_vertex_slots(bones, ids[0], per), _vertex_weights(weights, ids[0], per)])
	for side in ["L", "R"]:
		var elbow_name: String = side + ("_elbow_03" if side == "L" else "_elbow_026")
		var elbow_slot := -1
		for slot in slot_bone.size():
			if slot_bone[slot] >= 0 and skeleton.get_bone_name(slot_bone[slot]) == elbow_name:
				elbow_slot = slot
				break
		var local_points := []
		if elbow_slot >= 0:
			for point in cuff_points[side]:
				local_points.append(slot_bind[elbow_slot] * point)
		_cuff_local[side] = _fit_cuff_ring(local_points)
	var weapon_tris := {} # region -> Array of [a,b,c,normal,node]
	var mesh_instances: Array = []
	_collect_mesh_instances(gun_parts, mesh_instances)
	for mi_v in mesh_instances:
		var mi := mi_v as MeshInstance3D
		if mi.mesh == null:
			continue
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var tri_count := indices.size() / 3 if not indices.is_empty() else verts.size() / 3
			for t in tri_count:
				var ids := [0, 0, 0]
				for k in 3:
					ids[k] = indices[t * 3 + k] if not indices.is_empty() else t * 3 + k
				var a: Vector3 = verts[ids[0]]
				var b: Vector3 = verts[ids[1]]
				var c: Vector3 = verts[ids[2]]
				var region := _weapon_region(String(mi.name), a, b, c)
				if region == "":
					continue
				if not weapon_tris.has(region):
					weapon_tris[region] = []
				var normal := (normals[ids[0]] + normals[ids[1]] + normals[ids[2]]).normalized()
				weapon_tris[region].append([a, b, c, normal, mi])
	_contact_cache = {
		"slot_bone": slot_bone,
		"slot_bind": slot_bind,
		"hand_points": hand_points,
		"weapon_tris": weapon_tris,
	}


func _find_skinned_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and (n as MeshInstance3D).skin != null:
		return n
	for ch in n.get_children():
		var found := _find_skinned_mesh(ch)
		if found != null:
			return found
	return null


func _collect_mesh_instances(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for ch in n.get_children():
		_collect_mesh_instances(ch, out)


func _vertex_slots(bones: PackedInt32Array, v: int, per: int) -> Array:
	var out := []
	for k in per:
		out.append(bones[v * per + k])
	return out


func _vertex_weights(weights: PackedFloat32Array, v: int, per: int) -> Array:
	var out := []
	for k in per:
		out.append(weights[v * per + k])
	return out


func _hand_group(bone_name: String) -> String:
	if bone_name.length() < 3 or bone_name[1] != "_":
		return ""
	var side := bone_name.substr(0, 1)
	if side != "L" and side != "R":
		return ""
	if bone_name.contains("_wrist_") or bone_name.contains("_palm_"):
		return side + "_palm"
	for finger in ["thumb", "point", "middle", "ring", "pink"]:
		for j in range(1, 4):
			if bone_name.begins_with("%s_%s%d_" % [side, finger, j]):
				return side + "_" + finger
	return ""


func _weapon_region(node_name: String, a: Vector3, b: Vector3, c: Vector3) -> String:
	var centroid := (a + b + c) / 3.0
	if node_name.begins_with("PartMag"):
		return "magazine" if centroid.y <= 0.035 else ""
	if node_name.begins_with("PartCharge"):
		return "charge"
	if node_name.begins_with("PartTrigger"):
		return "trigger"
	if node_name == "PartReceiver_Object_10":
		if centroid.z >= -0.34 and centroid.z <= -0.18 and absf(centroid.x) <= 0.035:
			return "handguard"
		return ""
	if node_name in ["PartReceiver_Object_6", "PartReceiver_Object_7",
			"PartReceiver_Object_8", "PartReceiver_Object_9"]:
		var in_box := centroid.x >= -0.02 and centroid.x <= 0.02 \
			and centroid.y >= -0.045 and centroid.y <= 0.03 \
			and centroid.z >= -0.005 and centroid.z <= 0.075
		var max_edge := maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a)))
		if in_box and max_edge < 0.035:
			return "grip"
	return ""


func _fit_cuff_ring(points: Array) -> Dictionary:
	if points.is_empty():
		return {}
	# Elbow-local forearm direction is -Z (wrist child translation).
	# The sleeve opening is the proximal (+Z) end of elbow-weighted
	# geometry; fit centre/radius from the most proximal decile.
	var sorted := points.duplicate()
	sorted.sort_custom(func(x: Vector3, y: Vector3) -> bool: return x.z > y.z)
	var take := maxi(12, sorted.size() / 50)
	var centre := Vector3.ZERO
	for i in mini(take, sorted.size()):
		centre += sorted[i]
	centre /= float(mini(take, sorted.size()))
	var radius := 0.0
	for i in mini(take, sorted.size()):
		var d: Vector3 = sorted[i] - centre
		radius = maxf(radius, Vector2(d.x, d.y).length())
	return {"centre_cm": centre, "radius_m": radius * arms_scale}


func mesh_contact_metrics(only_keys: Array = []) -> Dictionary:
	if _contact_cache.is_empty():
		_build_contact_cache()
	if _contact_cache.is_empty():
		return {}
	var slot_bone: Array = _contact_cache["slot_bone"]
	var slot_bind: Array = _contact_cache["slot_bind"]
	var rig_inv := global_transform.affine_inverse()
	var skin_mats: Array[Transform3D] = []
	for slot in slot_bone.size():
		var bone_idx: int = slot_bone[slot]
		if bone_idx < 0:
			skin_mats.append(Transform3D.IDENTITY)
		else:
			skin_mats.append(_bone_rig_xf(bone_idx) * (slot_bind[slot] as Transform3D))
	var wanted_groups := {}
	var wanted_regions := {}
	if not only_keys.is_empty():
		for key in only_keys:
			var bits := String(key).split("->")
			if bits.size() == 2:
				wanted_groups[bits[0]] = true
				wanted_regions[bits[1]] = true
	var hand_world := {}
	for group in _contact_cache["hand_points"].keys():
		if not wanted_groups.is_empty() and not wanted_groups.has(group):
			continue
		var pts := []
		var samples: Array = _contact_cache["hand_points"][group]
		# Stride-2 subsample: patch counts are comparative, and full
		# density made timeline validation impractical in GDScript.
		for sample_i in range(0, samples.size(), 2):
			var sample: Array = samples[sample_i]
			var pos := Vector3.ZERO
			var normal := Vector3.ZERO
			var slots: Array = sample[2]
			var weights: Array = sample[3]
			for k in slots.size():
				var w := float(weights[k])
				if w <= 0.0:
					continue
				var m: Transform3D = skin_mats[int(slots[k])]
				pos += w * (m * (sample[0] as Vector3))
				normal += w * (m.basis * (sample[1] as Vector3))
			pts.append([pos, normal.normalized()])
		hand_world[group] = pts
	var weapon_world := {}
	for region in _contact_cache["weapon_tris"].keys():
		if not wanted_regions.is_empty() and not wanted_regions.has(region):
			continue
		var tris := []
		for tri in _contact_cache["weapon_tris"][region]:
			var mi := tri[4] as MeshInstance3D
			var xf := rig_inv * mi.global_transform
			tris.append([xf * (tri[0] as Vector3), xf * (tri[1] as Vector3),
				xf * (tri[2] as Vector3), (xf.basis * (tri[3] as Vector3)).normalized()])
		weapon_world[region] = tris
	var pairs := [
		["L_palm", "handguard"], ["L_point", "handguard"],
		["L_middle", "handguard"], ["L_ring", "handguard"],
		["L_pink", "handguard"], ["L_thumb", "handguard"],
		["L_palm", "magazine"], ["L_point", "magazine"],
		["L_middle", "magazine"], ["L_ring", "magazine"],
		["L_pink", "magazine"], ["L_thumb", "magazine"],
		["R_palm", "grip"], ["R_point", "grip"],
		["R_middle", "grip"], ["R_ring", "grip"],
		["R_pink", "grip"], ["R_thumb", "grip"],
		["R_palm", "charge"], ["R_point", "charge"],
		["R_middle", "charge"], ["R_ring", "charge"],
		["R_pink", "charge"], ["R_thumb", "charge"],
		["R_point", "trigger"],
	]
	var grids := {}
	for region in weapon_world.keys():
		grids[region] = _contact_grid(weapon_world[region])
	# Measured interior references for signed penetration, composed
	# through the same clip/part transforms as the contact targets.
	var gun_xf := Transform3D(Basis.from_euler(clip_rot), clip_pos)
	var mag_xf := gun_xf * Transform3D(Basis.from_euler(mag_rot),
		mag_offset * mag_offset_scale)
	var refs := {
		"handguard": [gun_xf * Vector3(0, HP_HANDGUARD_AXIS.y, 0),
			(gun_xf.basis * Vector3(0, 0, 1)).normalized()],
		"grip": [gun_xf * hp_gun, Vector3.ZERO],
		"magazine": [mag_xf * hp_mag, Vector3.ZERO],
		"charge": [gun_xf * (hp_charge + charge_offset * charge_offset_scale), Vector3.ZERO],
		"trigger": [gun_xf * hp_trigger, Vector3.ZERO],
	}
	var out := {}
	for pair in pairs:
		var key: String = pair[0] + "->" + pair[1]
		if not only_keys.is_empty() and not only_keys.has(key):
			continue
		var ref: Array = refs.get(pair[1], [Vector3.ZERO, Vector3.ZERO])
		out[key] = _contact_pair(
			hand_world.get(pair[0], []), weapon_world.get(pair[1], []),
			grids.get(pair[1], {}), ref[0], ref[1])
	return out


const CONTACT_CELL := 0.02
const CONTACT_SEARCH := 0.02


func _contact_grid(tris: Array) -> Dictionary:
	# Uniform grid over triangle AABBs, built once per weapon region
	# per state and shared by every hand group measured against it.
	var grid := {}
	for ti in tris.size():
		var tri: Array = tris[ti]
		var tri_min: Vector3 = (tri[0] as Vector3).min(tri[1]).min(tri[2]) - Vector3.ONE * CONTACT_SEARCH
		var tri_max: Vector3 = (tri[0] as Vector3).max(tri[1]).max(tri[2]) + Vector3.ONE * CONTACT_SEARCH
		var lo := Vector3i(floori(tri_min.x / CONTACT_CELL), floori(tri_min.y / CONTACT_CELL), floori(tri_min.z / CONTACT_CELL))
		var hi := Vector3i(floori(tri_max.x / CONTACT_CELL), floori(tri_max.y / CONTACT_CELL), floori(tri_max.z / CONTACT_CELL))
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for z in range(lo.z, hi.z + 1):
					var key := Vector3i(x, y, z)
					if not grid.has(key):
						grid[key] = []
					grid[key].append(ti)
	return grid


func _contact_pair(points: Array, tris: Array, grid: Dictionary,
		interior_ref: Vector3 = Vector3.ZERO,
		interior_axis: Vector3 = Vector3.ZERO) -> Dictionary:
	if points.is_empty() or tris.is_empty():
		return {"available": false, "points": points.size(), "tris": tris.size()}
	# Distances beyond 20 mm are reported as a lower bound, which is
	# enough to fail a contact check honestly.
	const CELL := CONTACT_CELL
	const SEARCH := CONTACT_SEARCH
	var distances: Array[float] = []
	var behind: Array[float] = []
	var penetrations: Array[float] = []
	var pen_candidates := [] # [depth, point] deepest-first later
	var patch3 := 0
	var patch5 := 0
	var min_d := INF
	var nearest_hand := Vector3.ZERO
	var nearest_weapon := Vector3.ZERO
	for sample in points:
		var p: Vector3 = sample[0]
		var key := Vector3i(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))
		var best := SEARCH
		var best_point := p
		var best_normal := Vector3.ZERO
		var best_tri: Array = []
		var seen := {}
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for dz in range(-1, 2):
					for ti in grid.get(key + Vector3i(dx, dy, dz), []):
						if seen.has(ti):
							continue
						seen[ti] = true
						var tri: Array = tris[ti]
						var closest := _closest_point_triangle(p, tri[0], tri[1], tri[2])
						var d := p.distance_to(closest)
						if d < best:
							best = d
							best_point = closest
							best_normal = tri[3]
							best_tri = tri
		distances.append(best)
		if best < min_d:
			min_d = best
			nearest_hand = p
			nearest_weapon = best_point
		if best <= 0.003 and (sample[1] as Vector3).dot(best_normal) < -0.3:
			patch3 += 1
		if best <= 0.005:
			patch5 += 1
		if best <= 0.010 and best_normal != Vector3.ZERO:
			behind.append(maxf(0.0, -(p - best_point).dot(best_normal)))
		# Signed penetration: geometric normal of the closest
		# triangle, oriented away from the region's measured
		# interior reference (axis point for the handguard tube,
		# part centre otherwise). Only triangle-interior closest
		# points carry a trustworthy sign; edge/vertex closest
		# points are excluded rather than guessed.
		if best <= 0.012 and not best_tri.is_empty():
			var a: Vector3 = best_tri[0]
			var b: Vector3 = best_tri[1]
			var c: Vector3 = best_tri[2]
			if _tri_interior(best_point, a, b, c):
				var geo_n := (b - a).cross(c - a)
				if geo_n.length() > 0.0000001:
					geo_n = geo_n.normalized()
					var centroid := (a + b + c) / 3.0
					var ref := interior_ref
					if interior_axis != Vector3.ZERO:
						ref = interior_ref + interior_axis * (centroid - interior_ref).dot(interior_axis)
					if geo_n.dot(centroid - ref) < 0.0:
						geo_n = -geo_n
					var signed := (p - best_point).dot(geo_n)
					var pen := maxf(0.0, -signed)
					penetrations.append(pen)
					if pen > 0.002:
						pen_candidates.append([pen, p])
	distances.sort()
	behind.sort()
	penetrations.sort()
	# Ray-parity cross-check on the deepest candidates against
	# deduplicated region triangles (duplicated shells would
	# double-count crossings). Majority of 3 axis rays odd = inside.
	var parity_checked := 0
	var parity_inside := 0
	if not pen_candidates.is_empty():
		pen_candidates.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
		var deduped := _dedupe_tris(tris)
		for cand in pen_candidates.slice(0, mini(40, pen_candidates.size())):
			parity_checked += 1
			if _ray_parity_inside(cand[1], deduped):
				parity_inside += 1
	return {
		"available": true,
		"points": points.size(),
		"tris": tris.size(),
		"min_m": min_d,
		"p10_m": distances[mini(distances.size() - 1, int(distances.size() * 0.10))],
		"patch_3mm": patch3,
		"patch_5mm": patch5,
		"behind_p95_m": behind[mini(behind.size() - 1, int(behind.size() * 0.95))] if not behind.is_empty() else 0.0,
		"behind_max_m": behind[-1] if not behind.is_empty() else 0.0,
		"pen_max_m": penetrations[-1] if not penetrations.is_empty() else 0.0,
		"pen_p95_m": penetrations[mini(penetrations.size() - 1, int(penetrations.size() * 0.95))] if not penetrations.is_empty() else 0.0,
		"pen_samples": penetrations.size(),
		"pen_count_2mm": pen_candidates.size(),
		"parity_checked": parity_checked,
		"parity_inside": parity_inside,
		"nearest_hand": [nearest_hand.x, nearest_hand.y, nearest_hand.z],
		"nearest_weapon": [nearest_weapon.x, nearest_weapon.y, nearest_weapon.z],
		"distance_cap_m": SEARCH,
	}


## True when the closest point lies inside the triangle (all
## barycentric coordinates comfortably positive), so a signed
## distance against the triangle plane is meaningful.
func _tri_interior(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> bool:
	var v0 := b - a
	var v1 := c - a
	var v2 := p - a
	var d00 := v0.dot(v0)
	var d01 := v0.dot(v1)
	var d11 := v1.dot(v1)
	var d20 := v2.dot(v0)
	var d21 := v2.dot(v1)
	var denom := d00 * d11 - d01 * d01
	if absf(denom) < 0.0000000001:
		return false
	var v := (d11 * d20 - d01 * d21) / denom
	var w := (d00 * d21 - d01 * d20) / denom
	var u := 1.0 - v - w
	return u > 0.02 and v > 0.02 and w > 0.02


func _dedupe_tris(tris: Array) -> Array:
	var seen := {}
	var out := []
	for tri in tris:
		var keys := []
		for v in [tri[0], tri[1], tri[2]]:
			var q := Vector3i(roundi(v.x * 2000.0), roundi(v.y * 2000.0), roundi(v.z * 2000.0))
			keys.append(q)
		keys.sort_custom(func(x: Vector3i, y: Vector3i) -> bool:
			if x.x != y.x:
				return x.x < y.x
			if x.y != y.y:
				return x.y < y.y
			return x.z < y.z)
		var key := str(keys[0]) + str(keys[1]) + str(keys[2])
		if not seen.has(key):
			seen[key] = true
			out.append(tri)
	return out


## Inside test by ray parity: 3 axis rays against deduplicated
## region triangles, majority odd crossing count = inside. Open
## shells can leak a ray; the majority vote is the cross-check,
## not the primary signed measure.
func _ray_parity_inside(p: Vector3, tris: Array) -> bool:
	var odd_votes := 0
	for dir in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		var crossings := 0
		for tri in tris:
			if _ray_hits_triangle(p, dir, tri[0], tri[1], tri[2]):
				crossings += 1
		if crossings % 2 == 1:
			odd_votes += 1
	return odd_votes >= 2


func _ray_hits_triangle(origin: Vector3, dir: Vector3,
		a: Vector3, b: Vector3, c: Vector3) -> bool:
	var e1 := b - a
	var e2 := c - a
	var h := dir.cross(e2)
	var det := e1.dot(h)
	if absf(det) < 0.00000001:
		return false
	var inv := 1.0 / det
	var tvec := origin - a
	var u := tvec.dot(h) * inv
	if u < 0.0 or u > 1.0:
		return false
	var q := tvec.cross(e1)
	var v := dir.dot(q) * inv
	if v < 0.0 or u + v > 1.0:
		return false
	return e2.dot(q) * inv > 0.00001


func _closest_point_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denom := 1.0 / (va + vb + vc)
	return a + ab * (vb * denom) + ac * (vc * denom)


## The DJMaesen sleeve ends in an open truncated tube. A fitted,
## slightly domed dark cap at each forearm opening stops it reading
## as a hollow pipe without modifying the source arm model. Caps
## follow the solved elbow->wrist axis every frame.
func _build_cuff_caps() -> void:
	for side in ["L", "R"]:
		var cap := MeshInstance3D.new()
		cap.name = "SleeveCuffCap" + side
		var mesh := CylinderMesh.new()
		var fitted: Dictionary = _cuff_local.get(side, {})
		var radius := clampf(float(fitted.get("radius_m", 0.045)), 0.035, 0.055)
		mesh.top_radius = radius * 0.96
		mesh.bottom_radius = radius
		mesh.height = 0.016
		mesh.radial_segments = 28
		cap.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.030, 0.033, 0.037)
		mat.roughness = 0.95
		cap.material_override = mat
		cap.visible = false # fitted cap still detached in FPV; cuff is pushed below frame instead
		add_child(cap)
		_cuff_caps[side] = cap


func _update_cuff_caps() -> void:
	for side in ["L", "R"]:
		var cap: MeshInstance3D = _cuff_caps.get(side)
		var fitted: Dictionary = _cuff_local.get(side, {})
		if cap == null or fitted.is_empty():
			continue
		var elb_i: int = _bones[side + ("_elbow_03" if side == "L" else "_elbow_026")]
		var elbow_xf := _bone_rig_xf(elb_i)
		var centre: Vector3 = elbow_xf * (fitted["centre_cm"] as Vector3)
		# Cylinder axis aligns elbow->opening centre (proximal arm axis).
		var axis := (elbow_xf.basis * (fitted["centre_cm"] as Vector3)).normalized()
		var helper := Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
		var x_axis := helper.cross(axis).normalized()
		var z_axis := x_axis.cross(axis).normalized()
		cap.transform = Transform3D(Basis(x_axis, axis, z_axis), centre)

# --- Measurement API (tests / probes) ---

func left_blend() -> float:
	return _left_blend


func interaction_weights() -> Dictionary:
	return {
		"left_support": _left_blend,
		"left_magazine": _left_mag_blend,
		"left_transit": _left_transit_blend,
		"right_grip": clampf(1.0 - _right_charge_blend - _right_transit_blend, 0.0, 1.0),
		"right_charge": _right_charge_blend,
		"right_transit": _right_transit_blend,
	}


func interaction_targets() -> Dictionary:
	return _interaction_targets.duplicate()


func palm_error_to(side: String, target_name: String) -> float:
	if not _interaction_targets.has(target_name):
		return -1.0
	return palm_rig_pos(side).distance_to(_interaction_targets[target_name])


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


## Palm-bone errors against the CURRENT intended contacts. During
## reload the left reference is the moving magazine, not the
## handguard; during the rack the right reference is the moving
## charging handle, not the grip. The old implementation always
## measured left palm -> handguard, producing 0.2622/0.3925 m
## "errors" during reload while the validator ignored them.
func palm_contact_errors() -> Vector2:
	var weights := interaction_weights()
	var right_target := "right_charge" if weights["right_charge"] > 0.5 else "right_grip"
	var left_target := "left_magazine" if weights["left_magazine"] > 0.5 else "left_support"
	return Vector2(palm_error_to("R", right_target),
		palm_error_to("L", left_target))

## Measurable anatomy for the current solved pose (Phase 4 replaces
## the old "manual visual anatomy" UNVERIFIED with numbers where
## possible): wrist bend = forearm direction vs hand direction
## (wrist -> finger-base centroid), elbow interior angle, and the
## authored finger/thumb joint flexion ranges from Blender pose
## data. Naturalness of the silhouette still needs Patrick's eye.
func anatomy_metrics() -> Dictionary:
	var out := {}
	for side in ["L", "R"]:
		var shoulder_i: int = _bones[side + ("_arm_02" if side == "L" else "_arm_025")]
		var shoulder := _bone_rig_xf(shoulder_i).origin
		var elbow := elbow_rig_pos(side)
		var wrist := wrist_rig_pos(side)
		var base_centroid := Vector3.ZERO
		var base_count := 0
		for finger in ["point", "middle", "ring", "pink"]:
			for i in skeleton.get_bone_count():
				if skeleton.get_bone_name(i).begins_with("%s_%s1_" % [side, finger]):
					base_centroid += _bone_rig_xf(i).origin
					base_count += 1
					break
		if base_count > 0:
			base_centroid /= float(base_count)
		var forearm_dir := (wrist - elbow).normalized()
		var hand_dir := (base_centroid - wrist).normalized()
		var upper_dir := (elbow - shoulder).normalized()
		out[side] = {
			"wrist_bend_deg": rad_to_deg(forearm_dir.angle_to(hand_dir)),
			"elbow_interior_deg": rad_to_deg((shoulder - elbow).normalized().angle_to(forearm_dir)),
			"upper_forearm_deg": rad_to_deg(upper_dir.angle_to(forearm_dir)),
			"shoulder": [shoulder.x, shoulder.y, shoulder.z],
			"elbow": [elbow.x, elbow.y, elbow.z],
			"wrist": [wrist.x, wrist.y, wrist.z],
		}
	# Authored joint flexion ranges (Blender pose data).
	var max_finger_deg := 0.0
	var max_thumb_deg := 0.0
	if pose_data_loaded:
		var interactions: Dictionary = pose_data.get("interactions", {})
		for name in interactions.keys():
			var deg: Dictionary = interactions[name].get("finger_curl_deg", {})
			for finger in deg.keys():
				for v in deg[finger]:
					if finger == "thumb":
						max_thumb_deg = maxf(max_thumb_deg, float(v))
					else:
						max_finger_deg = maxf(max_finger_deg, float(v))
	out["authored_max_finger_joint_deg"] = max_finger_deg
	out["authored_max_thumb_joint_deg"] = max_thumb_deg
	out["pose_data_loaded"] = pose_data_loaded
	return out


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

## TryHardsFpvBsRig — modular FPV part-rig (2026-12-11 rebuild,
## grip-diagnostic architecture 2026-12-12).
##
## Patrick's verdict on the Cransh SMG-direct viewmodel: "our fpv is
## complete trash with hands twisted gun not properly holding".
## Modular architecture for content growth (attachments, skins, new
## weapons swap without re-animating hands):
##
## - HANDS: DJMaesen "First Person arms" (CC-BY-4.0, credit in
##   CREDITS.md) — 50 bones, exact chains chest_01 > L_arm_02 >
##   L_elbow_03 > L_wrist_04 and R_arm_025 > R_elbow_026 >
##   R_wrist_027 (palms L_palm_016 / R_palm_040). No idle/hold
##   animation in the GLB, so the hold is SkeletonIK3D both arms
##   (left root L_arm_02 tip L_wrist_04 to LeftHandGripMarker on
##   the handguard, palm up/inward via override_tip_basis; right
##   R_arm_025 -> R_wrist_027 to RightHandGripMarker) plus
##   AnimationPlayer finger-curl tracks baked from Blender pose
##   data. Runtime code NEVER writes a bone pose: the old custom
##   solver rotated arm/wrist/finger bones and dislocated the
##   shoulders to reach -- the candy-wrapper twist.
## - WEAPON hangs off the dedicated weapon bone: Skeleton3D >
##   RightHandWeaponAttachment (BoneAttachment3D, hand_r_wep —
##   identity-rest child of R_wrist_027; hand_l_wep mirrors it on
##   L_wrist_04 as the support socket. MoCap Online weapon-bone
##   idea, Patrick 2026-12-17. IK tips/fingers stay on the wrist
##   chain, grips unchanged) >
##   WeaponGripOffset > GunParts (part kit: receiver/barrel/stock/
##   sights/mag/charge + attachment slots optic/muzzle/foregrip/
##   laser at measured hardpoints). Code transforms only
##   WeaponGripOffset (calibrated grip alignment; compensated
##   while the right hand racks the charging handle).
## - GUNS as part kits at measured hardpoints, grip at rig origin,
##   muzzle -Z, sight line rig y=0.175: CAR-15 (hungdo CC-BY,
##   21,818 tris), Mega AK, Madson D9, Colt 1911. Adding a weapon
##   = part kit + profile hardpoints/contacts + GunData, no code.
## - CLIPS (idle/walk/run/shot/reload/reload_full/draw/inspect)
##   drive the clip gun transform, part nodes, interaction weights
##   and finger tracks; IK markers follow the contacts, so hands
##   stay glued through every clip. Reload is contact-first:
##   left hand magazine, right hand racks on empty reload.
##
## Rig local space: origin at HP_gun (grip), gun along -Z, +Y up.
## The viewmodel's GunRoot pose table places this rig in camera
## space (ModularRig sits 0.12 m forward of GunRoot, so the
## diagnostic hip (0.09,-0.12,-0.10) puts the grip at z=-0.22).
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
## (2026-12-13: moving the contact forward to z=-0.30 spoilt the
## front-hand grip -- fingers splayed beside the handguard instead
## of wrapping it, Patrick. Restored to the authored contact.)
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

## Arms placement: cm rig scaled to metres, rotated PI (it reaches
## +Z as authored; the gun faces -Z). Diagnostic fix 2026-12-12:
## the old 0.80x arms at (-0.01,-0.44,0.18) could not reach the
## hardpoints (left shoulder->wrist 0.72 m vs 0.36 m of arm), so
## code dislocated the shoulder bones up/forward every frame --
## the candy-wrapper twist. At true metre scale (0.010) with the
## shoulders placed where a shooter's shoulders are relative to
## the grip, both SkeletonIK3D chains reach naturally with elbows
## bent and cuffs below/behind the hip frame. No shoulder shift.
const ARMS_SCALE := 0.0100 # cm -> m, true scale
const ARMS_POS := Vector3(-0.02, -0.23, -0.10)
const ARMS_YAW := 0.0
## Runtime-tunable copies of the placement constants. The probe uses
## these to test a hold before a value is baked back into the defaults.
var arms_scale := ARMS_SCALE
var arms_pos := ARMS_POS
var arms_yaw := ARMS_YAW
## Per-weapon hand-scale multiplier on ARMS_SCALE (Patrick
## 2026-12-15 fix-all #5): true-scale hands fit the rifles but
## dwarf the pistols (fingers wrap over the slide, thumb covers
## the grip). Pistols shrink the whole arms rig; rifles stay 1.0
## (unchanged). Applied in set_weapon_viewmodel() before the
## finger tracks rebake, so palm offsets / trigger aim / gun
## counter-scale all follow the effective arms_scale.
var hand_scale := 1.0
var _base_arms_scale := ARMS_SCALE # arms_scale as built (probe preset kept)
var _arms_scene: Node3D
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
var _palm_offset_base := {"L": Vector3.ZERO, "R": Vector3.ZERO} # at hand_scale 1.0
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
# Swap-stutter caches (Patrick 2026-12-17): pose JSON parse +
# clip/finger library bake used to run on EVERY swap, mid-frame.
# Both are per-gun constants, so bake once at build (loading) and
# a swap becomes visibility toggles + a cached library hand-off.
var _pose_cache: Dictionary = {} # vid -> {data, bases}
var _library_cache: Dictionary = {} # vid -> AnimationLibrary
var perf_pose_loads := 0 # real JSON file reads (tests/perf probe)
var perf_library_bakes := 0 # real _build_library() runs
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
## Pump shotgun: the support hand grips the moving forend, so its
## IK contact rides charge_offset with the part (profile data).
var support_follows_charge := false


## Mega low5k class bases (Patrick 2026-12-21: under-5k bake-first,
## black like CoD, procedural-first): shared AR/pistol profile
## defaults promoted here ONCE; each Mega gun states only its
## unique path/transform/hardpoints/contacts. Merged single-mesh
## GLBs carry no mag/charge nodes, so reload/inspect/swap/melee
## OneShots are gun roll + hand travel (Colt precedent), never a
## fake mag drop. fpv_scale lets TPS undo the FPV scale.
static func _mega_profile(unique: Dictionary, pistol: bool) -> Dictionary:
	var prof := {
		"black": true,
		"mag_node": "", "charge_node": "", "hide_node": "",
		"mag_seat": Vector3.ZERO,
		"mag_offset_scale": Vector3(0.3, 0.65, -0.6) if pistol else Vector3(1.0, 0.9, 1.0),
		"charge_offset_scale": Vector3.ZERO if pistol else Vector3.ONE,
		"hand_scale": 0.85 if pistol else 1.0,
	}
	prof.merge(unique, true)
	return prof


static func weapon_profile(viewmodel_id: String) -> Dictionary:
	match viewmodel_id:
		"mp5a5":
			# Real MP5A5 (Rotuma CC BY, Patrick 2026-12-17 —
			# MP5 slot was a CAR-15 rifle, his catch). Model
			# sockets measured: GripR (0,.02,.11), GripL
			# (-.017,.068,-.43), Muzzle (0,.099,-.68), body
			# z -.68..+.68 (1.36 m = 2x), top y .27. Scale
			# 0.62 -> 0.84 m gun, sight line rig y .175,
			# grip at (0,.02,.02), muzzle (0,.069,-.47).
			return {
				"path": "res://assets/weapons/mp5a5.glb",
				"xf": Transform3D(
					Basis.IDENTITY.scaled(Vector3.ONE * 0.56),
					Vector3(0.0, 0.024, -0.048)),
				"mag_node": "Magazine", "charge_node": "ChargingHandle",
				"hide_node": "", "mag_seat": Vector3.ZERO,
				"hp_gun": Vector3(0.0, 0.036, 0.014),
				"hp_foregrip": Vector3(0.0, 0.046, -0.240),
				"hp_tip": Vector3(0.0, 0.079, -0.429),
				"hp_mag": Vector3(0.0, -0.013, -0.171),
				"hp_sight": Vector3(0.0, 0.175, -0.100),
				"hp_sight_front": Vector3(0.0, 0.172, -0.384),
				"hp_eject": Vector3(0.034, 0.091, -0.087),
				"hp_trigger": Vector3(0.0, 0.013, -0.059),
				"hp_charge": Vector3(-0.018, 0.130, -0.284),
				"contact_right_grip": Vector3(0.027, 0.029, 0.007),
				"contact_left_support": Vector3(-0.042, 0.054, -0.231),
				"contact_left_mag": Vector3(-0.032, -0.025, -0.162),
				"contact_right_charge": Vector3(-0.006, 0.144, -0.274),
				"mag_offset_scale": Vector3(1.0, 0.9, 0.8),
				"charge_offset_scale": Vector3.ONE,
				"hand_scale": 0.95, # slim SMG grip/handguard
			}
		"mega_ar", "mega_ak", "short_carbine", "service_pistol":
			return _mega_low5k_profile(viewmodel_id)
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
				"hp_foregrip": Vector3(-0.012, 0.052, 0.016), # left grip panel
				"hp_tip": Vector3(0.0, 0.152, -0.163),
				"hp_mag": Vector3(0.0, 0.054, 0.008),
				"hp_sight": Vector3(0.0, 0.175, -0.012),
				"hp_sight_front": Vector3(0.0, 0.172, -0.150),
				"hp_eject": Vector3(0.020, 0.155, -0.050),
				"hp_trigger": Vector3(0.0, 0.125, -0.048),
				"hp_charge": Vector3(0.0, 0.165, -0.010),
				"contact_right_grip": Vector3(0.024, 0.048, 0.020),
				"contact_left_support": Vector3(-0.034, 0.052, 0.016),
				"contact_left_mag": Vector3(-0.030, 0.008, 0.022),
				"contact_right_charge": Vector3(0.0, 0.168, 0.002),
				"hand_scale": 0.86, # pistol: hands fit the short grip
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
				"hp_foregrip": Vector3(-0.015, 0.058, 0.020), # left grip panel
				"hp_tip": Vector3(0.0, 0.153, -0.164),
				"hp_mag": Vector3(0.0, 0.045, 0.025),
				"hp_sight": Vector3(0.0, 0.175, 0.020),
				"hp_sight_front": Vector3(0.0, 0.172, -0.155),
				"hp_eject": Vector3(0.020, 0.155, -0.020),
				"hp_trigger": Vector3(0.0, 0.114, -0.021),
				"hp_charge": Vector3(0.0, 0.160, 0.045),
				"contact_right_grip": Vector3(0.026, 0.058, 0.024),
				"contact_left_support": Vector3(-0.036, 0.058, 0.020),
				"contact_left_mag": Vector3(-0.032, 0.010, 0.028),
				"contact_right_charge": Vector3(0.0, 0.170, 0.018),
				"hand_scale": 0.82, # slim grip: smallest hands
				"mag_offset_scale": Vector3(0.3, 0.65, -0.6),
				"charge_offset_scale": Vector3(0.0, 0.0, 0.0),
			}

		"pump_shotgun", "mag_shotgun", "semi_shotgun":
			# Mega Weapon Pack shotguns, low5k black bake-first
			# (tools/process_mega_shotguns.py; Patrick 2026-12-21).
			# Local: muzzle +Z, stock -Z, grip z~-0.16, sight top
			# y~0.19. Yaw PI + scale, grip at the Mega AK grip point
			# (z=-0.082; first render at z=-0.027 filled the frame
			# with stock), sight line y=0.175, muzzle z~-0.50.
			# Moving parts split from the merged mesh: pump forend
			# (charge rig, left hand rides it), box magazine +
			# bolt handle (mag), bolt handle (semi). Tube guns
			# have no magazine part: shell reload feeds the port.
			match viewmodel_id:
				"pump_shotgun":
					return {
						"path": "res://assets/weapons/mega-pump-shotgun.glb",
						"xf": Transform3D(
							Basis.from_euler(Vector3(0, PI, 0)).scaled(Vector3.ONE * 0.686),
							Vector3(0.005, 0.047, -0.186)),
						"mag_node": "", "charge_node": "pump",
						"hide_node": "", "mag_seat": Vector3.ZERO,
						"support_follows_charge": true,
						"tps_scale": 1.0 / 0.686,
						"hp_gun": Vector3(0.0, 0.082, -0.076),
						"hp_foregrip": Vector3(0.0, 0.113, -0.269),
						"hp_tip": Vector3(0.0, 0.154, -0.502),
						"hp_mag": Vector3(0.0, 0.116, -0.144),
						"hp_sight": Vector3(0.0, 0.175, -0.117),
						"hp_sight_front": Vector3(0.0, 0.168, -0.488),
						"hp_eject": Vector3(0.026, 0.147, -0.117),
						"hp_trigger": Vector3(0.0, 0.113, -0.11),
						"hp_charge": Vector3(0.0, 0.113, -0.269),
						"contact_right_grip": Vector3(0.024, 0.076, -0.082),
						"contact_left_support": Vector3(-0.042, 0.12, -0.261),
						"contact_left_mag": Vector3(-0.045, 0.03, -0.15),
						"contact_right_charge": Vector3(-0.042, 0.12, -0.261),
						"mag_offset_scale": Vector3.ONE,
						"charge_offset_scale": Vector3.ONE,
						"hand_scale": 1.0,
					}
				"mag_shotgun":
					return {
						"path": "res://assets/weapons/mega-mag-shotgun.glb",
						"xf": Transform3D(
							Basis.from_euler(Vector3(0, PI, 0)).scaled(Vector3.ONE * 0.723),
							Vector3(0.0, 0.031, -0.199)),
						"mag_node": "magazine", "charge_node": "charge",
						"hide_node": "", "mag_seat": Vector3.ZERO,
						"tps_scale": 1.0 / 0.723,
						"hp_gun": Vector3(0.0, 0.068, -0.076),
						"hp_foregrip": Vector3(0.0, 0.127, -0.286),
						"hp_tip": Vector3(0.0, 0.149, -0.5),
						"hp_mag": Vector3(0.0, 0.075, -0.156),
						"hp_sight": Vector3(0.0, 0.178, -0.127),
						"hp_sight_front": Vector3(0.0, 0.188, -0.344),
						"hp_eject": Vector3(0.02, 0.155, -0.142),
						"hp_trigger": Vector3(0.0, 0.104, -0.109),
						"hp_charge": Vector3(-0.017, 0.162, -0.153),
						"contact_right_grip": Vector3(0.023, 0.062, -0.082),
						"contact_left_support": Vector3(-0.041, 0.133, -0.278),
						"contact_left_mag": Vector3(-0.032, 0.04, -0.161),
						"contact_right_charge": Vector3(-0.005, 0.172, -0.144),
						"mag_offset_scale": Vector3(1.0, 0.9, 0.8),
						"charge_offset_scale": Vector3.ONE,
						"hand_scale": 1.0,
					}
				_: # semi_shotgun
					return {
						"path": "res://assets/weapons/mega-semi-shotgun.glb",
						"xf": Transform3D(
							Basis.from_euler(Vector3(0, PI, 0)).scaled(Vector3.ONE * 0.615),
							Vector3(0.0, 0.06, -0.184)),
						"mag_node": "", "charge_node": "charge",
						"hide_node": "", "mag_seat": Vector3.ZERO,
						"tps_scale": 1.0 / 0.615,
						"hp_gun": Vector3(0.0, 0.091, -0.076),
						"hp_foregrip": Vector3(0.0, 0.125, -0.294),
						"hp_tip": Vector3(0.0, 0.151, -0.479),
						"hp_mag": Vector3(0.0, 0.125, -0.147),
						"hp_sight": Vector3(0.0, 0.175, -0.122),
						"hp_sight_front": Vector3(0.0, 0.168, -0.469),
						"hp_eject": Vector3(0.016, 0.153, -0.134),
						"hp_trigger": Vector3(0.0, 0.128, -0.11),
						"hp_charge": Vector3(-0.016, 0.156, -0.142),
						"contact_right_grip": Vector3(0.022, 0.086, -0.082),
						"contact_left_support": Vector3(-0.039, 0.132, -0.287),
						"contact_left_mag": Vector3(-0.045, 0.035, -0.152),
						"contact_right_charge": Vector3(-0.005, 0.166, -0.134),
						"mag_offset_scale": Vector3.ONE,
						"charge_offset_scale": Vector3.ONE,
						"hand_scale": 1.0,
					}
		"chassis_sniper", "wood_sniper", "battle_marksman":
			# Mega low-poly snipers (2026-12-21): under-5k bake-first
			# GLBs (4908/4770/4938 tris), BLACK CoD albedo, bolt/
			# charge + magazine as separate nodes. Model space:
			# muzzle +Z, up +Y, bolt on -X after the Blender mirror;
			# yaw PI + scale puts muzzle -Z, grip at origin, scope
			# line at rig y=0.175. Hardpoints measured from the
			# source part bounds (see docs/mega-sniper.md).
			var profs := {
				"chassis_sniper": {
					"path": "res://assets/weapons/chassis-sniper-low5k.glb",
					"s": 0.72, "t": Vector3(0.0, -0.055, -0.216),
					"charge_node": "bolt",
					"hp_gun": Vector3(0.0, 0.085, 0.0),
					"hp_foregrip": Vector3(0.0, 0.114, -0.290),
					"hp_tip": Vector3(0.0, 0.139, -0.655),
					"hp_mag": Vector3(-0.007, 0.071, -0.097),
					"hp_sight": Vector3(0.0, 0.175, -0.144),
					"hp_sight_front": Vector3(0.0, 0.175, -0.230),
					"hp_eject": Vector3(0.014, 0.157, -0.130),
					"hp_trigger": Vector3(0.0, 0.107, -0.043),
					"hp_charge": Vector3(0.029, 0.168, -0.144),
					"contact_right_grip": Vector3(0.027, 0.078, -0.007),
					"contact_left_support": Vector3(-0.048, 0.122, -0.290),
					"contact_left_mag": Vector3(-0.036, 0.036, -0.103),
					"contact_right_charge": Vector3(0.043, 0.185, -0.134),
				},
				"wood_sniper": {
					"path": "res://assets/weapons/wood-sniper-low5k.glb",
					"s": 0.75, "t": Vector3(0.0, 0.025, -0.240),
					"charge_node": "bolt",
					"hp_gun": Vector3(0.0, 0.104, 0.0),
					"hp_foregrip": Vector3(0.0, 0.096, -0.300),
					"hp_tip": Vector3(0.0, 0.148, -0.679),
					"hp_mag": Vector3(-0.011, 0.104, -0.135),
					"hp_sight": Vector3(0.0, 0.175, -0.120),
					"hp_sight_front": Vector3(0.0, 0.175, -0.202),
					"hp_eject": Vector3(0.015, 0.163, -0.165),
					"hp_trigger": Vector3(0.0, 0.118, -0.045),
					"hp_charge": Vector3(0.026, 0.175, -0.172),
					"contact_right_grip": Vector3(0.027, 0.097, -0.007),
					"contact_left_support": Vector3(-0.048, 0.104, -0.300),
					"contact_left_mag": Vector3(-0.040, 0.069, -0.141),
					"contact_right_charge": Vector3(0.040, 0.192, -0.162),
				},
				"battle_marksman": {
					"path": "res://assets/weapons/battle-marksman-low5k.glb",
					"s": 0.78, "t": Vector3(0.0, 0.008, -0.210),
					"charge_node": "charge",
					"hp_gun": Vector3(0.0, 0.097, 0.001),
					"hp_foregrip": Vector3(0.0, 0.105, -0.305),
					"hp_tip": Vector3(0.0, 0.160, -0.635),
					"hp_mag": Vector3(0.0, 0.082, -0.116),
					"hp_sight": Vector3(0.0, 0.175, -0.093),
					"hp_sight_front": Vector3(0.0, 0.175, -0.187),
					"hp_eject": Vector3(0.016, 0.168, -0.132),
					"hp_trigger": Vector3(0.0, 0.121, -0.038),
					"hp_charge": Vector3(0.0, 0.183, -0.005),
					"contact_right_grip": Vector3(0.027, 0.090, -0.006),
					"contact_left_support": Vector3(-0.048, 0.113, -0.305),
					"contact_left_mag": Vector3(-0.029, 0.047, -0.122),
					"contact_right_charge": Vector3(0.014, 0.200, 0.005),
				},
			}
			var p: Dictionary = profs[viewmodel_id]
			return {
				"path": p["path"],
				"xf": Transform3D(
					Basis.from_euler(Vector3(0, PI, 0)).scaled(
						Vector3.ONE * float(p["s"])),
					p["t"]),
				"mag_node": "magazine", "charge_node": p["charge_node"],
				"hide_node": "", "mag_seat": Vector3.ZERO,
				"hp_gun": p["hp_gun"], "hp_foregrip": p["hp_foregrip"],
				"hp_tip": p["hp_tip"], "hp_mag": p["hp_mag"],
				"hp_sight": p["hp_sight"],
				"hp_sight_front": p["hp_sight_front"],
				"hp_eject": p["hp_eject"], "hp_trigger": p["hp_trigger"],
				"hp_charge": p["hp_charge"],
				"contact_right_grip": p["contact_right_grip"],
				"contact_left_support": p["contact_left_support"],
				"contact_left_mag": p["contact_left_mag"],
				"contact_right_charge": p["contact_right_charge"],
				# Bolt travel is longer than a charging handle pull.
				"mag_offset_scale": Vector3(1.0, 0.9, 1.0),
				"charge_offset_scale": Vector3(1.0, 1.0, 1.6),
				"hand_scale": 1.0, # rifle: true-scale hands
				"bolt_action": viewmodel_id != "battle_marksman",
			}
		"gpmg":
			# Mega GPMG low-5k (Patrick 2026-12-21 under-5k flip):
			# model muzzle +Z, length 1.20, receiver centre x 0.031,
			# grip z-0.30, belt box z-0.17, charge z-0.33, sight
			# line y0.25 (measured part bounds). Scale 0.70 + yaw PI:
			# muzzle rig z-0.63, sight line rig y0.175. Belt reload:
			# no magazine part — feed tray + ChargingHandle only.
			return {
				"path": "res://assets/weapons/gpmg.glb",
				"xf": Transform3D(
					Basis.from_euler(Vector3(0, PI, 0)).scaled(Vector3.ONE * 0.70),
					Vector3(0.022, 0.0, -0.21)),
				"mag_node": "", "charge_node": "ChargingHandle",
				"hide_node": "", "mag_seat": Vector3.ZERO,
				"reload_style": "belt", "metal_lift": 1.4,
				"hp_gun": Vector3(0.0, 0.049, 0.0),
				"hp_foregrip": Vector3(0.0, 0.077, -0.224),
				"hp_tip": Vector3(0.0, 0.105, -0.63),
				"hp_mag": Vector3(0.0, 0.07, -0.091),
				"hp_sight": Vector3(0.0, 0.175, -0.014),
				"hp_sight_front": Vector3(0.0, 0.168, -0.434),
				"hp_eject": Vector3(0.03, 0.119, -0.091),
				"hp_trigger": Vector3(0.0, 0.077, -0.028),
				"hp_charge": Vector3(-0.013, 0.147, 0.021),
				"contact_right_grip": Vector3(0.027, 0.042, -0.007),
				"contact_left_support": Vector3(-0.048, 0.085, -0.215),
				"contact_left_mag": Vector3(-0.045, 0.13, -0.12),
				"contact_right_charge": Vector3(-0.001, 0.161, 0.031),
				"mag_offset_scale": Vector3.ONE,
				"charge_offset_scale": Vector3(1.0, 1.0, 1.4),
				"hand_scale": 1.0,
			}
		"bullpup_smg":
			# Mega bullpup SMG low-5k: length 0.504, mag BEHIND grip
			# (model z-0.178), grip z-0.03, sight y0.215. Scale 1.35
			# + yaw PI, muzzle rig z-0.381, mag rig z+0.20 (reload
			# hand travels back — bullpup identity, own timeline).
			return {
				"path": "res://assets/weapons/bullpup-smg.glb",
				"xf": Transform3D(
					Basis.from_euler(Vector3(0, PI, 0)).scaled(Vector3.ONE * 1.35),
					Vector3(0.0, -0.115, -0.041)),
				"mag_node": "Magazine", "charge_node": "ChargingHandle",
				"hide_node": "", "mag_seat": Vector3.ZERO,
				"reload_style": "mag", "metal_lift": 2.4,
				"hp_gun": Vector3(0.0, -0.034, 0.0),
				"hp_foregrip": Vector3(0.0, 0.047, -0.216),
				"hp_tip": Vector3(0.0, 0.101, -0.381),
				"hp_mag": Vector3(0.0, -0.032, 0.20),
				"hp_sight": Vector3(0.0, 0.175, 0.23),
				"hp_sight_front": Vector3(0.0, 0.168, -0.297),
				"hp_eject": Vector3(0.03, 0.101, 0.027),
				"hp_trigger": Vector3(0.0, 0.02, -0.041),
				"hp_charge": Vector3(0.0, 0.129, -0.151),
				"contact_right_grip": Vector3(0.027, -0.041, -0.007),
				"contact_left_support": Vector3(-0.044, 0.055, -0.207),
				"contact_left_mag": Vector3(-0.032, -0.044, 0.209),
				"contact_right_charge": Vector3(0.012, 0.143, -0.141),
				"mag_offset_scale": Vector3(1.0, 0.9, 0.7),
				"charge_offset_scale": Vector3.ONE,
				"hand_scale": 0.95,
			}
		"classic_smg":
			# Mega classic SMG low-5k (walnut accent kept): length
			# 0.65, mag z+0.038, grip z-0.09, sight y0.215.
			# Scale 1.05 + yaw PI, muzzle rig z-0.436.
			return {
				"path": "res://assets/weapons/classic-smg.glb",
				"xf": Transform3D(
					Basis.from_euler(Vector3(0, PI, 0)).scaled(Vector3.ONE * 1.05),
					Vector3(0.0, -0.051, -0.095)),
				"mag_node": "Magazine", "charge_node": "ChargingHandle",
				"hide_node": "", "mag_seat": Vector3.ZERO,
				"reload_style": "mag", "metal_lift": 2.4,
				"hp_gun": Vector3(0.0, 0.012, 0.0),
				"hp_foregrip": Vector3(0.0, 0.065, -0.304),
				"hp_tip": Vector3(0.0, 0.117, -0.436),
				"hp_mag": Vector3(0.0, 0.011, -0.134),
				"hp_sight": Vector3(0.0, 0.175, -0.01),
				"hp_sight_front": Vector3(0.0, 0.17, -0.378),
				"hp_eject": Vector3(0.03, 0.117, -0.116),
				"hp_trigger": Vector3(0.0, 0.054, -0.052),
				"hp_charge": Vector3(0.0, 0.137, 0.003),
				"contact_right_grip": Vector3(0.027, 0.005, -0.007),
				"contact_left_support": Vector3(-0.046, 0.073, -0.295),
				"contact_left_mag": Vector3(-0.032, -0.001, -0.125),
				"contact_right_charge": Vector3(0.012, 0.151, 0.013),
				"mag_offset_scale": Vector3(1.0, 0.95, 0.9),
				"charge_offset_scale": Vector3.ONE,
				"hand_scale": 0.97,
			}
		"folding_smg":
			# Mega folding-stock SMG low-5k: length 0.453, mag
			# z+0.052, grip z-0.03, ribbed handguard z+0.14,
			# sight y0.205. Scale 1.35 + yaw PI, muzzle z-0.347.
			return {
				"path": "res://assets/weapons/folding-smg.glb",
				"xf": Transform3D(
					Basis.from_euler(Vector3(0, PI, 0)).scaled(Vector3.ONE * 1.35),
					Vector3(0.0, -0.102, -0.041)),
				"mag_node": "Magazine", "charge_node": "ChargingHandle",
				"hide_node": "", "mag_seat": Vector3.ZERO,
				"reload_style": "mag", "metal_lift": 2.4,
				"hp_gun": Vector3(0.0, -0.021, 0.0),
				"hp_foregrip": Vector3(0.0, 0.06, -0.23),
				"hp_tip": Vector3(0.0, 0.108, -0.347),
				"hp_mag": Vector3(0.0, -0.025, -0.111),
				"hp_sight": Vector3(0.0, 0.175, 0.027),
				"hp_sight_front": Vector3(0.0, 0.168, -0.283),
				"hp_eject": Vector3(0.03, 0.108, -0.081),
				"hp_trigger": Vector3(0.0, 0.033, -0.054),
				"hp_charge": Vector3(0.0, 0.129, 0.043),
				"contact_right_grip": Vector3(0.026, -0.028, -0.007),
				"contact_left_support": Vector3(-0.042, 0.068, -0.221),
				"contact_left_mag": Vector3(-0.03, -0.037, -0.102),
				"contact_right_charge": Vector3(0.012, 0.143, 0.053),
				"mag_offset_scale": Vector3(1.0, 0.85, 0.75),
				"charge_offset_scale": Vector3.ONE,
				"hand_scale": 0.92,
			}
	return {}


## Mega low5k black class-base profiles. Local GLB space (measured
## vertex bounds/clusters 2026-12-21): muzzle +Z, sight line
## y=0.216 rifles / 0.146 pistol, grip/mag/handguard clusters per
## gun. Transform = yaw PI + fpv_scale + t placing sight line at
## rig y=0.175 and grip at its anchor z; hardpoints/contacts are
## that transform applied to the measured local points (palm-bone
## deltas: right grip +0.027/-0.007/-0.007, left support
## -0.048/0/+0.014, left mag -0.029/-0.035/-0.006, right charge
## +0.014/+0.017/+0.010 — the CAR-15/Mega-AK measured deltas).
static func _mega_low5k_profile(viewmodel_id: String) -> Dictionary:
	match viewmodel_id:
		"mega_ar": # 4,690 tris, 0.83 m, grip local z-0.125, mag z-0.02
			return _mega_profile({
				"path": "res://assets/weapons/mega-ar-low5k.glb",
				"fpv_scale": 0.85,
				"xf": Transform3D(Basis.from_euler(Vector3(0, PI, 0)).scaled(Vector3.ONE * 0.85), Vector3(0.0, -0.009, -0.151)),
				"hp_gun": Vector3(0.0, 0.047, -0.045),
				"hp_foregrip": Vector3(0.0, 0.107, -0.270),
				"hp_tip": Vector3(0.0, 0.130, -0.504),
				"hp_mag": Vector3(0.0, 0.038, -0.134),
				"hp_sight": Vector3(0.0, 0.175, -0.015),
				"hp_sight_front": Vector3(0.0, 0.173, -0.415),
				"hp_eject": Vector3(0.026, 0.132, -0.100),
				"hp_trigger": Vector3(0.0, 0.081, -0.075),
				"hp_charge": Vector3(0.0, 0.140, 0.006),
				"contact_right_grip": Vector3(0.027, 0.040, -0.052),
				"contact_left_support": Vector3(-0.055, 0.087, -0.256),
				"contact_left_mag": Vector3(-0.029, 0.003, -0.140),
				"contact_right_charge": Vector3(0.014, 0.157, 0.016),
			}, false)
		"mega_ak": # 4,590 tris, 0.77 m, grip local z-0.10, mag z+0.01
			return _mega_profile({
				"path": "res://assets/weapons/mega-ak-low5k.glb",
				"fpv_scale": 0.85,
				"xf": Transform3D(Basis.from_euler(Vector3(0, PI, 0)).scaled(Vector3.ONE * 0.85), Vector3(0.0, -0.009, -0.160)),
				"hp_gun": Vector3(0.0, 0.047, -0.075),
				"hp_foregrip": Vector3(0.0, 0.106, -0.271),
				"hp_tip": Vector3(0.0, 0.130, -0.487),
				"hp_mag": Vector3(0.0, 0.038, -0.169),
				"hp_sight": Vector3(0.0, 0.175, -0.058),
				"hp_sight_front": Vector3(0.0, 0.173, -0.402),
				"hp_eject": Vector3(0.026, 0.132, -0.143),
				"hp_trigger": Vector3(0.0, 0.081, -0.109),
				"hp_charge": Vector3(0.0, 0.136, -0.151),
				"contact_right_grip": Vector3(0.027, 0.040, -0.082),
				"contact_left_support": Vector3(-0.055, 0.086, -0.257),
				"contact_left_mag": Vector3(-0.029, 0.003, -0.175),
				"contact_right_charge": Vector3(0.014, 0.153, -0.141),
			}, false)
		"short_carbine": # 4,517 tris, 0.68 m, grip local z-0.105, mag z-0.01
			return _mega_profile({
				"path": "res://assets/weapons/short-carbine-low5k.glb",
				"fpv_scale": 0.85,
				"xf": Transform3D(Basis.from_euler(Vector3(0, PI, 0)).scaled(Vector3.ONE * 0.85), Vector3(0.0, -0.009, -0.149)),
				"hp_gun": Vector3(0.0, 0.047, -0.060),
				"hp_foregrip": Vector3(0.0, 0.107, -0.251),
				"hp_tip": Vector3(0.0, 0.131, -0.438),
				"hp_mag": Vector3(0.0, 0.038, -0.141),
				"hp_sight": Vector3(0.0, 0.175, -0.043),
				"hp_sight_front": Vector3(0.0, 0.173, -0.341),
				"hp_eject": Vector3(0.026, 0.132, -0.107),
				"hp_trigger": Vector3(0.0, 0.081, -0.090),
				"hp_charge": Vector3(0.0, 0.140, -0.022),
				"contact_right_grip": Vector3(0.027, 0.040, -0.067),
				"contact_left_support": Vector3(-0.055, 0.087, -0.237),
				"contact_left_mag": Vector3(-0.029, 0.003, -0.147),
				"contact_right_charge": Vector3(0.014, 0.157, -0.012),
			}, false)
		"service_pistol": # 4,557 tris, 0.20 m, grip local z-0.035
			return _mega_profile({
				"path": "res://assets/weapons/service-pistol-low5k.glb",
				"fpv_scale": 1.15,
				"xf": Transform3D(Basis.from_euler(Vector3(0, PI, 0)).scaled(Vector3.ONE * 1.15), Vector3(0.0, 0.007, -0.070)),
				"hp_gun": Vector3(0.0, 0.062, -0.030),
				"hp_foregrip": Vector3(-0.014, 0.062, -0.036),
				"hp_tip": Vector3(0.0, 0.153, -0.184),
				"hp_mag": Vector3(0.0, 0.042, -0.027),
				"hp_sight": Vector3(0.0, 0.175, 0.026),
				"hp_sight_front": Vector3(0.0, 0.175, -0.169),
				"hp_eject": Vector3(0.020, 0.159, -0.093),
				"hp_trigger": Vector3(0.0, 0.097, -0.076),
				"hp_charge": Vector3(0.0, 0.168, 0.033),
				"contact_right_grip": Vector3(0.027, 0.055, -0.037),
				"contact_left_support": Vector3(-0.036, 0.066, -0.040),
				"contact_left_mag": Vector3(-0.030, 0.020, -0.013),
				"contact_right_charge": Vector3(0.0, 0.171, 0.045),
			}, true)
	return {}


## Hand-scale multiplier for a weapon id. Rifles (car15/mega_ak)
## and unknown ids stay true scale; pistols shrink (see profile).
static func hand_scale_for(viewmodel_id: String) -> float:
	var prof := weapon_profile(viewmodel_id)
	return float(prof.get("hand_scale", 1.0))


## Apply a hand-scale multiplier: arms scene scale, effective
## arms_scale (gun counter-scale + trigger aim read it) and palm
## offsets move together, so IK wrist targets still land the
## (smaller) palm bone on the same measured contacts.
func _apply_hand_scale(multiplier: float) -> void:
	hand_scale = multiplier
	arms_scale = _base_arms_scale * multiplier
	if _arms_scene != null:
		_arms_scene.scale = Vector3.ONE * arms_scale
	for side in ["L", "R"]:
		_palm_offset[side] = (_palm_offset_base[side] as Vector3) * multiplier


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
## Per-weapon authored grips (Patrick 2026-12-13: one grip spammed
## across guns is wrong). Each gun has its OWN Blender pose file:
## rifle handguard support vs two-hand pistol grip, own curl,
## wrist bases, contacts and reload timelines. No shared JSON.
const POSE_DATA_PATHS := {
	"car15": "res://resources/fpv_hand_poses_car15.json",
	"mega_ak": "res://resources/fpv_hand_poses_mega_ak.json",
	"mp5a5": "res://resources/fpv_hand_poses_mp5a5.json",
	"madson_d9": "res://resources/fpv_hand_poses_madson_d9.json",
	"colt_1911": "res://resources/fpv_hand_poses_colt_1911.json",
	"pump_shotgun": "res://resources/fpv_hand_poses_pump_shotgun.json",
	"mag_shotgun": "res://resources/fpv_hand_poses_mag_shotgun.json",
	"semi_shotgun": "res://resources/fpv_hand_poses_semi_shotgun.json",
	"chassis_sniper": "res://resources/fpv_hand_poses_chassis_sniper.json",
	"wood_sniper": "res://resources/fpv_hand_poses_wood_sniper.json",
	"battle_marksman": "res://resources/fpv_hand_poses_battle_marksman.json",
	"gpmg": "res://resources/fpv_hand_poses_gpmg.json",
	"bullpup_smg": "res://resources/fpv_hand_poses_bullpup_smg.json",
	"classic_smg": "res://resources/fpv_hand_poses_classic_smg.json",
	"folding_smg": "res://resources/fpv_hand_poses_folding_smg.json",
	"mega_ar": "res://resources/fpv_hand_poses_mega_ar.json",
	"short_carbine": "res://resources/fpv_hand_poses_short_carbine.json",
	"service_pistol": "res://resources/fpv_hand_poses_service_pistol.json",
}
var pose_data: Dictionary = {}
var pose_data_loaded := false
# Curl axes in rig space: right fingers wrap the (near-vertical) pistol
# grip -> axis Y; left fingers wrap the handguard (gun axis) -> axis Z.
const CURL_AXIS_R := Vector3(0, -1, 0)
const CURL_AXIS_L := Vector3(0, 0, -1)
## No shoulder shift: arms are placed at true scale where both
## SkeletonIK3D chains reach their markers naturally (see
## ARMS_SCALE/ARMS_POS). The old code-shifted shoulders were the
## candy-wrapper twist Patrick flagged 2026-12-12.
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
const CLIP_PUMP := "pump"
const CLIP_SHELL_RELOAD := "shell_reload"
const CLIP_BOLT := "bolt_cycle"
const INSPECT_SECS := 3.2

var active := false
## Live game: _process advances clips per render frame (Roblox
## viewmodel pattern). Probes/tests set false and step advance().
var auto_advance := true
## Attachment slots (modular growth): optic/muzzle/foregrip/laser
## attach at measured hardpoints; adding a weapon = part kit +
## pose targets + profile data, no code changes.
var attachments := {"optic": true, "muzzle": false,
	"foregrip": false, "laser": false}
var _optic_meshes: Array = []
var skeleton: Skeleton3D
var player: AnimationPlayer
## Grip diagnostic hierarchy (Patrick 2026-12-12): the weapon hangs
## off the right hand bone -- Skeleton3D > RightHandWeaponAttachment
## (BoneAttachment3D, R_wrist_027) > WeaponGripOffset > GunParts.
## Code rotates/translates WeaponGripOffset only; arm bones are
## solved by SkeletonIK3D, finger bones by AnimationPlayer tracks.
## No set_bone_pose_* anywhere in this rig.
var weapon_attachment: BoneAttachment3D
var left_weapon_socket: BoneAttachment3D
var weapon_grip_offset: Node3D
const WEAPON_BONE_L := "hand_l_wep"
const WEAPON_BONE_R := "hand_r_wep"
var left_hand_grip_marker: Marker3D # on the handguard, left IK target
var right_hand_grip_marker: Marker3D # right IK target (grip/charge)
var left_arm_ik: SkeletonIK3D
var right_arm_ik: SkeletonIK3D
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
## ONE-HAND back draw (Patrick 2026-12-13): 0 = left hand on
## gun (normal authored grip), 1 = left hand fully released,
## dropped low-left out of frame while the RIGHT hand alone
## carries the gun over the shoulder. Driven by
## ViewmodelController.swap_left_release() via CodVmVariant;
## re-grips as the gun settles (weight ramps back to 0).
var swap_left_release := 0.0
## FPV mantle (Patrick 2026-12-17): left hand plants on the
## ledge (low vault one-hand / high climb two-hand pull-up)
## while the right hand keeps the weapon. Weight + camera-space
## plant point driven by ViewmodelController via CodVmVariant.
var mantle_left_plant := 0.0
var mantle_plant_point := Vector3(-0.20, -0.24, -0.58) # camera space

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
var _cuff_caps := {}
var _contact_cache := {}
var _cuff_local := {}
var _mag_base := Vector3.ZERO
var _charge_base := Vector3.ZERO


func _ready() -> void:
	process_priority = 90 # after viewmodel GunRoot transform, before render
	_build()


func _notification(what: int) -> void:
	# IK target paths are absolute; GunRoot reparents into the
	# SubViewport after build, so refresh them on tree entry.
	if what == NOTIFICATION_ENTER_TREE and left_arm_ik != null:
		left_arm_ik.start()
		right_arm_ik.start()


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
	for alt_id in ["mp5a5", "mega_ak", "madson_d9", "colt_1911",
			"pump_shotgun", "mag_shotgun", "semi_shotgun",
			"chassis_sniper", "wood_sniper", "battle_marksman",
			"gpmg", "bullpup_smg", "classic_smg", "folding_smg",
			"mega_ar", "short_carbine", "service_pistol"]:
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
	_base_arms_scale = arms_scale
	arms_scene.scale = Vector3.ONE * arms_scale
	arms_scene.rotation.y = PI
	_arms_root.add_child(arms_scene)
	_arms_scene = arms_scene
	_apply_camo_arms(arms_scene)
	skeleton = _find(arms_scene, "Skeleton3D") as Skeleton3D
	if skeleton == null:
		push_warning("[FpvBsRig] arms skeleton missing")
		return
	for bn in ["chest_01", "L_arm_02", "L_elbow_03", "L_wrist_04", "L_palm_016",
			"R_arm_025", "R_elbow_026", "R_wrist_027", "R_palm_040"]:
		_bones[bn] = skeleton.find_bone(bn)
	_ensure_weapon_bones()
	# Palm offset in wrist-local axes, measured from the rest pose:
	# palm bone origin relative to wrist, expressed in the wrist's
	# own frame so any authored wrist basis can place the palm.
	for side in ["L", "R"]:
		var wri_i: int = _bones[side + ("_wrist_04" if side == "L" else "_wrist_027")]
		var palm_i: int = _bones[side + ("_palm_016" if side == "L" else "_palm_040")]
		var wrist_basis: Basis = _rest_xf(wri_i).basis.orthonormalized()
		_palm_offset[side] = wrist_basis.transposed() * (_rest_pos(palm_i) - _rest_pos(wri_i))
		_palm_offset_base[side] = _palm_offset[side]
	for side in ["L", "R"]:
		var arm_i: int = _bones[side + ("_arm_02" if side == "L" else "_arm_025")]
		var elb_i: int = _bones[side + ("_elbow_03" if side == "L" else "_elbow_026")]
		var wri_i: int = _bones[side + ("_wrist_04" if side == "L" else "_wrist_027")]
		_l1[side] = _rest_pos(arm_i).distance_to(_rest_pos(elb_i))
		_l2[side] = _rest_pos(elb_i).distance_to(_rest_pos(wri_i))

	_build_grip_attachment()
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
	var car_lib := _build_library()
	_library_cache["car15"] = car_lib
	player.add_animation_library("", car_lib)
	player.animation_finished.connect(_on_clip_finished)
	_prewarm_swap_caches()
	_apply_viewmodel_layers(self)
	_collect_optic_meshes()
	active = true
	play_clip(CLIP_IDLE)
	_solve(0.0)



## Grip diagnostic hierarchy: weapon parented to the right hand
## bone through BoneAttachment3D + WeaponGripOffset; left arm
## solved by SkeletonIK3D (root L_arm_02, tip L_wrist_04) to
## LeftHandGripMarker on the handguard; right arm likewise
## (R_arm_025 -> R_wrist_027) to RightHandGripMarker. Exact
## DJMaesen bone names verified from the GLB skin (50 joints):
## _rootJoint > chest_01 > L_arm_02 > L_elbow_03 > L_wrist_04 and
## R_arm_025 > R_elbow_026 > R_wrist_027, palms L_palm_016 /
## R_palm_040. There are no upperarm_l/hand_l bones in this rig
## and the GLB carries no idle/hold animation, so IK + authored
## finger tracks are the hold.
## Dedicated weapon bones on the FPV arms (same names as TPS UAL):
## identity-rest children of the wrists, appended indices, no skin
## weights. The gun sockets to hand_r_wep; SkeletonIK3D tips and
## finger tracks keep solving the original wrist/finger chain, so
## authored per-weapon grips are unchanged in the SubViewport.
func _ensure_weapon_bones() -> void:
	for pair in [["L_wrist_04", WEAPON_BONE_L], ["R_wrist_027", WEAPON_BONE_R]]:
		if skeleton.find_bone(pair[1]) < 0:
			var parent: int = _bones[pair[0]]
			if parent < 0:
				continue
			var idx := skeleton.get_bone_count()
			skeleton.add_bone(pair[1])
			skeleton.set_bone_parent(idx, parent)
			skeleton.set_bone_rest(idx, Transform3D.IDENTITY)
			skeleton.set_bone_pose_position(idx, Vector3.ZERO)
			skeleton.set_bone_pose_rotation(idx, Quaternion.IDENTITY)
			skeleton.set_bone_pose_scale(idx, Vector3.ONE)
			skeleton.set_bone_enabled(idx, true)
		_bones[pair[1]] = skeleton.find_bone(pair[1])

func _build_grip_attachment() -> void:
	weapon_attachment = BoneAttachment3D.new()
	weapon_attachment.name = "RightHandWeaponAttachment"
	weapon_attachment.bone_name = WEAPON_BONE_R
	skeleton.add_child(weapon_attachment)
	left_weapon_socket = BoneAttachment3D.new()
	left_weapon_socket.name = "LeftWeaponSocket"
	left_weapon_socket.bone_name = WEAPON_BONE_L
	skeleton.add_child(left_weapon_socket)
	weapon_grip_offset = Node3D.new()
	weapon_grip_offset.name = "WeaponGripOffset"
	weapon_attachment.add_child(weapon_grip_offset)
	# Move the whole gun part kit under the offset node. GunParts
	# local transform stays identity; WeaponGripOffset carries the
	# calibrated grip alignment (see _solve).
	remove_child(gun_parts)
	weapon_grip_offset.add_child(gun_parts)
	gun_parts.transform = Transform3D.IDENTITY
	left_hand_grip_marker = Marker3D.new()
	left_hand_grip_marker.name = "LeftHandGripMarker"
	gun_parts.add_child(left_hand_grip_marker)
	right_hand_grip_marker = Marker3D.new()
	right_hand_grip_marker.name = "RightHandGripMarker"
	add_child(right_hand_grip_marker)
	left_arm_ik = _make_arm_ik("LeftArmIK", "L_arm_02", "L_wrist_04",
		left_hand_grip_marker, pole_anchor_l)
	right_arm_ik = _make_arm_ik("RightArmIK", "R_arm_025", "R_wrist_027",
		right_hand_grip_marker, pole_anchor_r)
	# Right magnet pulled the wrist 6.5 mm off the grip contact at
	# run-bob extremes (measured); FABRIK elbow plane from rest
	# pose already puts the right elbow out/back off-screen.
	right_arm_ik.use_magnet = false


func _make_arm_ik(ik_name: String, root_bone: String, tip_bone: String,
		target: Marker3D, pole_rig: Vector3) -> SkeletonIK3D:
	var ik := SkeletonIK3D.new()
	ik.name = ik_name
	ik.root_bone = root_bone
	ik.tip_bone = tip_bone
	skeleton.add_child(ik)
	# target_node paths do not resolve/apply for this scaled,
	# reparented rig in Godot 4.7 (verified by probe: wrist stayed
	# at rest); _solve drives ik.target from the marker's global
	# transform every frame instead. Marker remains the target.
	ik.target_node = NodePath("")
	ik.override_tip_basis = true # palm up/inward from marker basis
	ik.use_magnet = true
	# Magnet (elbow pole) in skeleton-local space, converted from
	# the authored rig-space anchor out/down/back of the gun.
	ik.magnet = skeleton.global_transform.affine_inverse() * (global_transform * pole_rig)
	ik.min_distance = 0.001
	ik.max_iterations = 24 # 128 CCD iters/arm/frame was pure CPU waste; 24 converges the same grip
	ik.interpolation = 1.0
	ik.active = true
	ik.start()
	return ik


## Material-class optics (Patrick 2026-12-22: gun/hands almost
## completely black like a shadow baked in). Measured root cause:
## the imported MR texture DOUBLE-APPLIES with the scalars set
## here (Godot multiplies scalar x texture channel), so iron ran
## metallic ~0.7-0.81 (diffuse killed) at effective roughness
## ~0.15 (mirror: specular only in a hairline streak, black
## everywhere else) over a baked albedo averaging lum ~21/255
## (Mega) / 58 (Krinkov) / 24 (Magazine). The glTF occlusion
## channel also imported as AO (CAR15/A2000 R~0.29 = 71% of
## ambient deleted — a baked shadow, literally). Compatibility
## renderer has no strong IBL to save high-metallic black.
## Fix per class: clear MR/AO textures so scalars mean what they
## say (normal map kept — that is the surface detail), metallic
## capped so diffuse modelling survives, baked albedo lifted
## into readable black (not grey), fresnel rim for edge
## separation. No emission wash: the VM light rig does the work.
## Returns a tuned duplicate; caller owns the override slot.
static func tune_viewmodel_material(orig: StandardMaterial3D) -> StandardMaterial3D:
	var dup := orig.duplicate() as StandardMaterial3D
	var n := orig.resource_name.to_lower()
	dup.emission_enabled = false
	dup.emission_energy_multiplier = 0.0
	# Baked AO / MR double-apply off for every VM surface.
	dup.ao_enabled = false
	dup.ao_texture = null
	dup.metallic_texture = null
	dup.roughness_texture = null
	if "glass" in n or "lens" in n:
		# Optic glass: see-through tint + hard sky reflection.
		dup.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dup.albedo_color = Color(0.10, 0.14, 0.18, 0.22)
		dup.metallic = 0.85
		dup.roughness = 0.06
		dup.metallic_specular = 1.0
	elif "rubber" in n or "polymer" in n or "walnut" in n \
			or "wood" in n or "ember" in n or "grip" in n:
		dup.metallic = 0.0
		dup.roughness = 0.78
		dup.metallic_specular = 0.38
		dup.rim_enabled = true
		dup.rim = 0.45
		dup.rim_tint = 0.35
		if "_bake" in n:
			# Baked walnut/rubber albedo is near-black too: lift
			# so wood reads brown-black, not a void slab.
			dup.albedo_color = Color(3.0, 2.7, 2.4, dup.albedo_color.a)
	elif "arm" in n or "skin" in n or "body" in n or "cloth" in n \
			or "sleeve" in n or "glove" in n:
		# Sleeve/glove cloth is baked near-black in the same
		# texture as lit skin (arms median lum 18/255): modest
		# lift (skin must not blow) + rim so the sleeve edge
		# separates from the gun/background instead of merging
		# into one silhouette.
		dup.metallic = 0.0
		dup.roughness = 0.85
		dup.metallic_specular = 0.38
		dup.rim_enabled = true
		dup.rim = 0.55
		dup.rim_tint = 0.35
		if dup.albedo_texture != null:
			dup.albedo_color = Color(1.28, 1.26, 1.22,
				dup.albedo_color.a)
	elif "gunmetal" in n or "alloy" in n or "steel" in n \
			or "iron" in n or "krinkov" in n or "magazine" in n \
			or "car15" in n or "a2000" in n or "divelight" in n \
			or "receiver" in n or "barrel" in n or "metal" in n:
		# Black CoD iron, lit: metallic capped at 0.45 so the
		# key/fill diffuse models the receiver; roughness 0.42
		# spreads the specular into a readable edge sheen
		# instead of a mirror hairline; rim picks out the
		# silhouette edges. Still black — lift only recovers
		# the bake detail the metallic bake attenuated.
		dup.metallic = 0.45
		dup.roughness = 0.42
		dup.metallic_specular = 0.75
		dup.rim_enabled = true
		dup.rim = 0.5
		dup.rim_tint = 0.3
		if "_bake" in n:
			dup.albedo_color = Color(4.5, 4.5, 4.65,
				dup.albedo_color.a)
		elif dup.albedo_texture != null:
			# Krinkov/Magazine/CAR15 textures are dark too
			# (mean lum 24-67/255), just less extreme.
			dup.albedo_color = Color(1.85, 1.85, 1.9,
				dup.albedo_color.a)
	else:
		dup.metallic = minf(dup.metallic, 0.35)
		dup.roughness = clampf(dup.roughness, 0.45, 0.8)
		dup.metallic_specular = 0.45
		dup.rim_enabled = true
		dup.rim = 0.45
		dup.rim_tint = 0.35
		# Pure-black untextured parts (AK Null.001 albedo 0,0,0)
		# can never catch light: floor them to dark iron.
		if dup.albedo_texture == null \
				and dup.albedo_color.get_luminance() < 0.02:
			dup.albedo_color = Color(0.055, 0.055, 0.06,
				dup.albedo_color.a)
	return dup


## CoD black read for Mega low5k guns: baked albedo is already
## black, but source metallic 0.85-0.95 mirrors the SubViewport
## sky and the gun renders blue-grey (render-judged 2026-12-21).
## Override per surface: metallic capped, roughness floored,
## specular damped, faint emission from the bake so detail reads
## without lifting the gun to grey. Accent (sight dot) untouched
## in the texture.
static func apply_black_materials(scene: Node) -> void:
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := mi as MeshInstance3D
		if mesh_inst.mesh == null:
			continue
		for surf in mesh_inst.mesh.get_surface_count():
			var orig := mesh_inst.mesh.surface_get_material(surf) as StandardMaterial3D
			if orig == null:
				continue
			mesh_inst.set_surface_override_material(surf,
				tune_viewmodel_material(orig))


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
	# Patrick 2026-12-21: guns black like CoD, only accents change.
	# The bake-first metallic albedo is near-black (diffuse bake
	# attenuates by 1-metallic), so metal/olive surfaces get an
	# albedo lift + metallic cap to read as dark gunmetal, not a
	# void; walnut/ember/polymer/rubber accents untouched.
	var metal_lift := float(prof.get("metal_lift", 0.0))
	if metal_lift > 0.0:
		for mi in scene.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.mesh == null:
				continue
			for surf in m.mesh.get_surface_count():
				var orig := m.mesh.surface_get_material(surf) \
					as StandardMaterial3D
				if orig == null:
					continue
				var mat_name := orig.resource_name.to_lower()
				if not ("gunmetal" in mat_name or "alloy" in mat_name
						or "steel" in mat_name or "olive" in mat_name):
					continue
				# Through tune_* (MR/AO double-apply off,
				# metallic cap, rim): a raw duplicate here used
				# to block _apply_viewmodel_layers from ever
				# tuning these surfaces (override present), so
				# SMG/GPMG iron kept the black-silhouette MR
				# stack. Profile lift is a floor, not a cap.
				var dup := tune_viewmodel_material(orig)
				if dup.albedo_color.r < metal_lift:
					dup.albedo_color = Color(metal_lift, metal_lift,
						metal_lift * 1.05, dup.albedo_color.a)
				m.set_surface_override_material(surf, dup)
	if bool(prof.get("black", false)):
		apply_black_materials(scene)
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
## Clips + finger tracks baked from the ACTIVE weapon's authored
## pose data. Rebuilt on every weapon switch so finger curl,
## wrist bases and reload timelines are that gun's own.
## Bake every gun's pose data + clip library NOW (build/loading),
## so the first in-match swap never pays JSON parse + finger-track
## bake mid-frame. Restores the CAR-15 pose/scale afterwards; the
## visible gun never changes (roots stay hidden as built).
func _prewarm_swap_caches() -> void:
	for vid in POSE_DATA_PATHS.keys():
		if _library_cache.has(vid):
			continue
		_apply_hand_scale(hand_scale_for(vid))
		_load_pose_data(vid)
		_library_cache[vid] = _build_library(vid)
	_apply_hand_scale(hand_scale_for("car15"))
	_load_pose_data("car15")


## Cached per-gun library; bakes only on a cache miss (a gun added
## after build), never on a repeat swap.
func _library_for(viewmodel_id: String) -> AnimationLibrary:
	if not _library_cache.has(viewmodel_id):
		_library_cache[viewmodel_id] = _build_library(viewmodel_id)
	return _library_cache[viewmodel_id]


## Gun whose library is baking (belt-reload clip selection in
## _clip_reload reads it; set by _build_library from its arg).
var _baking_viewmodel_id := "car15"

func _build_library(viewmodel_id: String = "car15") -> AnimationLibrary:
	_baking_viewmodel_id = viewmodel_id
	perf_library_bakes += 1
	var lib := AnimationLibrary.new()
	lib.add_animation(CLIP_IDLE, _clip_idle())
	lib.add_animation(CLIP_WALK, _clip_loco(0.55, 0.02, 0.035))
	lib.add_animation(CLIP_RUN, _clip_loco(0.42, 0.03, 0.06))
	lib.add_animation(CLIP_SHOT, _clip_shot())
	lib.add_animation(CLIP_RELOAD, _clip_reload(false))
	lib.add_animation(CLIP_RELOAD_FULL, _clip_reload(true))
	lib.add_animation(CLIP_DRAW, _clip_draw())
	lib.add_animation(CLIP_INSPECT, _clip_inspect())
	lib.add_animation(CLIP_PUMP, _clip_pump())
	lib.add_animation(CLIP_SHELL_RELOAD, _clip_shell_reload())
	# Bolt guns only: the cycle is a discrete OneShot (lift/pull/
	# push/lock), never a base state. Marksman is semi, no bolt.
	if bool(weapon_profile(viewmodel_id).get("bolt_action", false)):
		lib.add_animation(CLIP_BOLT, _clip_bolt_cycle())
	_add_finger_tracks(lib)
	return lib


## Every gun MeshInstance3D across all built weapon roots (model +
## mag/charge part rigs), arms excluded — the camo apply target
## (BO6 wave 3). All guns, not just the visible one, so a swap
## never flashes the previous gun's finish.
func gun_meshes() -> Array:
	var out: Array = []
	for id in _weapon_roots:
		var entry: Dictionary = _weapon_roots[id]
		for key in ["root", "mag", "charge"]:
			var node := entry.get(key) as Node
			if node != null:
				out.append_array(WeaponCamo.meshes_under(node))
	return out


func set_weapon_viewmodel(viewmodel_id: String) -> bool:
	if not _weapon_roots.has(viewmodel_id):
		push_warning("[FpvBsRig] unknown weapon viewmodel: " + viewmodel_id)
		return false
	weapon_viewmodel_id = viewmodel_id
	# Hand scale first: finger-track rebake below reads palm
	# offsets / arms_scale, so it must bake at this gun's size.
	_apply_hand_scale(hand_scale_for(viewmodel_id))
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
	_use_pose_contacts = true
	# Load THIS gun's authored grip and rebake finger tracks.
	if POSE_DATA_PATHS.has(viewmodel_id):
		_load_pose_data(viewmodel_id)
		if player != null and player.has_animation_library(""):
			var keep := current_clip()
			player.remove_animation_library("")
			player.add_animation_library("", _library_for(viewmodel_id))
			if keep != "":
				play_clip(keep)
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
		support_follows_charge = false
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
		support_follows_charge = bool(prof.get("support_follows_charge", false))
	(hardpoints["HP_gun"] as Marker3D).position = hp_gun
	(hardpoints["HP_Hand_Left_IK"] as Marker3D).position = hp_foregrip
	(hardpoints["HP_tip"] as Marker3D).position = hp_tip
	(hardpoints["HP_mag"] as Marker3D).position = hp_mag
	(hardpoints["HP_sight"] as Marker3D).position = hp_sight
	(hardpoints["HP_sight_front"] as Marker3D).position = hp_sight_front
	(hardpoints["HP_eject"] as Marker3D).position = hp_eject
	(hardpoints["HP_barrel_base"] as Marker3D).position = Vector3(0.0, hp_tip.y, hp_tip.z * 0.35)
	(hardpoints["HP_trigger"] as Marker3D).position = hp_trigger
	_rebuild_gunsmith_meshes() # hardpoints moved: remount attachments
	(hardpoints["HP_charge"] as Marker3D).position = hp_charge
	if active:
		_solve(0.0)
	return true


## Load Blender-authored hand pose data and apply wrist bases.
## Missing/invalid data is a loud error, never a silent placeholder:
## the fallback profiles keep the game running, the validator FAILs.
func _load_pose_data(viewmodel_id: String = "car15") -> void:
	# Cache hit: re-apply parsed data + wrist bases, no file IO /
	# JSON parse on the swap frame.
	if _pose_cache.has(viewmodel_id):
		var hit: Dictionary = _pose_cache[viewmodel_id]
		pose_data = hit["data"]
		pose_data_loaded = true
		for prop in hit["bases"]:
			set(prop, hit["bases"][prop])
		return
	pose_data = {}
	pose_data_loaded = false
	var path: String = POSE_DATA_PATHS.get(viewmodel_id, POSE_DATA_PATH)
	if not FileAccess.file_exists(path):
		push_error("[FpvBsRig] Blender pose data missing: " + path)
		return
	perf_pose_loads += 1
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary) or not (parsed as Dictionary).has("interactions"):
		push_error("[FpvBsRig] Blender pose data invalid: " + path)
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
	var solved_bases := {}
	for name in bases.keys():
		var inter := _pose_interaction(name)
		if inter.has("wrist_finger_dir") and inter.has("wrist_palm_normal"):
			var basis := _hand_basis(bases[name][0],
				_arr3(inter["wrist_finger_dir"]), _arr3(inter["wrist_palm_normal"]))
			set(bases[name][1], basis)
			solved_bases[bases[name][1]] = basis
	_pose_cache[viewmodel_id] = {"data": pose_data, "bases": solved_bases}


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
	# Pose contacts are authored per weapon now (own JSON each),
	# so they apply to every gun, not just the CAR-15.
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
	# Breathing kept small: at ADS this clip is what the sight
	# rides on, and 4 mm of lift swung the sight +-0.04 of
	# screen height off axis on the pistols (measured).
	_track(a, "clip_pos", [[0.0, Vector3.ZERO], [2.4, Vector3.ZERO]]) # breathing derived (WeaponPoseSystem), single owner
	_track(a, "clip_rot", [[0.0, Vector3.ZERO], [2.4, Vector3.ZERO]])
	_seat_parts(a)
	_interaction_tracks(a, [[0.0, 1.0]])
	return a


func _clip_loco(period: float, bob: float, sway: float) -> Animation:
	var a := _anim(period, true)
	# Bob/sway derived by WeaponPoseSystem (stride phase + strafe
	# spring), single owner — clip carries hands only, no offset.
	_track(a, "clip_pos", [[0.0, Vector3.ZERO], [period, Vector3.ZERO]])
	_track(a, "clip_rot", [[0.0, Vector3.ZERO], [period, Vector3.ZERO]])
	_seat_parts(a)
	_interaction_tracks(a, [[0.0, 1.0]])
	return a


func _clip_shot() -> Animation:
	var a := _anim(0.28, false)
	_track(a, "clip_pos", [[0.0, Vector3.ZERO], [0.28, Vector3.ZERO]]) # kick derived via recoil Curve
	_track(a, "clip_rot", [[0.0, Vector3.ZERO], [0.28, Vector3.ZERO]])
	_track(a, "charge_offset", [
		[0.0, Vector3.ZERO], [0.05, Vector3(0, 0, 0.045)],
		[0.14, Vector3(0, 0, 0.045)], [0.28, Vector3.ZERO]])
	_interaction_tracks(a, [[0.0, 1.0]])
	return a


## Bolt cycle OneShot (bolt snipers, after every shot): right hand
## leaves the grip, pinches the bolt ball, lift -> pull -> push ->
## lock, returns to grip; left hand never leaves the forend. The
## bolt part rides charge_offset (arc offsets stand in for handle
## rotation — the part rig pivot is the grip origin, so a true
## rotation would orbit the bolt). Normalized 1.0 s; cod_vm
## rescales to GunData.bolt_cycle_secs. Cancels inherit the
## ActionCancel table (swap/reload/melee interrupt via idle).
func _clip_bolt_cycle() -> Animation:
	var a := _anim(1.0, false)
	_track(a, "clip_pos", [
		[0.0, Vector3.ZERO], [0.3, Vector3(0.015, -0.008, 0.01)],
		[0.7, Vector3(0.015, -0.008, 0.01)], [1.0, Vector3.ZERO]])
	_track(a, "clip_rot", [
		[0.0, Vector3.ZERO], [0.3, Vector3(0.03, -0.04, -0.10)],
		[0.7, Vector3(0.03, -0.04, -0.10)], [1.0, Vector3.ZERO]])
	# Bolt: lift (up/right arc), pull back, push forward, lock down.
	_track(a, "charge_offset", [
		[0.0, Vector3.ZERO], [0.22, Vector3.ZERO],
		[0.34, Vector3(0.018, 0.026, 0.0)],
		[0.52, Vector3(0.018, 0.026, 0.070)],
		[0.58, Vector3(0.018, 0.026, 0.070)],
		[0.74, Vector3(0.018, 0.026, 0.0)],
		[0.84, Vector3.ZERO], [1.0, Vector3.ZERO]])
	_track(a, "mag_offset", [[0.0, Vector3.ZERO]])
	_track(a, "mag_rot", [[0.0, Vector3.ZERO]])
	_interaction_tracks(a,
		[[0.0, 1.0]],
		[[0.0, 0.0]],
		[[0.0, 0.0]],
		[[0.0, 0.0], [0.10, 0.0], [0.22, 1.0], [0.84, 1.0],
			[0.92, 0.0], [1.0, 0.0]],
		[[0.0, 0.0], [0.04, 0.0], [0.10, 1.0], [0.22, 0.0],
			[0.84, 0.0], [0.92, 1.0], [1.0, 0.0]])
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
	# Belt-fed (GPMG): feed-cover/belt/charge OneShot, no mag part.
	if String(weapon_profile(_baking_viewmodel_id).get(
			"reload_style", "mag")) == "belt":
		return _clip_reload_belt(full)
	var a := _anim(1.0, false)
	# Centre protection: the gun cants and shifts RIGHT/DOWN in
	# the lower-right quadrant; it never lifts toward camera/
	# centre (old pose: +0.035 up, +0.02 toward camera, roll
	# -0.42 swept the receiver into the protected centre).
	# Empty reload cants harder than tactical (gun rolled over
	# for the rack); tactical stays flatter, mag retained.
	var cant := -0.38 if full else -0.26
	var lift := 0.12 if full else 0.07
	_track(a, "clip_rot", [
		[0.0, Vector3.ZERO], [0.16, Vector3(lift, -0.10, cant)],
		[0.52, Vector3(lift + 0.02, -0.08, cant - 0.03)],
		[0.76, Vector3(0.04, -0.02, -0.11)],
		[0.88, Vector3(0.02, 0.0, -0.04)], [1.0, Vector3.ZERO]])
	# Empty reload shifts further right/down: the right hand's
	# rack travel to the charging handle otherwise crosses centre.
	var shift := Vector3(0.065, -0.03, 0.0) if full else Vector3(0.04, -0.015, 0.0)
	_track(a, "clip_pos", [
		[0.0, Vector3.ZERO], [0.24, shift * 0.9],
		[0.66, shift], [0.9, shift], [1.0, Vector3.ZERO]])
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
	# Tactical mag is retained in hand (shorter travel); empty
	# mag drops clear before the rack.
	var out2: Vector3 = (MAG_REMOVE_DIR * 0.23 \
		+ Vector3(-0.02, -0.02, 0.01)) * (1.0 if full else 0.85)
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

## Pump rack OneShot (normalized 0.55 s; combat rescales to
## GunData.cycle_time_secs): recoil hold, forend racks BACK toward
## the shooter (+Z rig) with the left hand glued to it
## (support_follows_charge), pause, drive forward, seat. Right
## hand never leaves the grip; gun stays in the lower-right.
func _clip_pump() -> Animation:
	var a := _anim(0.55, false)
	_track(a, "clip_pos", [
		[0.0, Vector3.ZERO], [0.10, Vector3(0.0, 0.004, 0.012)],
		[0.30, Vector3(0.0, 0.0, 0.006)], [0.55, Vector3.ZERO]])
	_track(a, "clip_rot", [
		[0.0, Vector3.ZERO], [0.10, Vector3(0.05, 0.0, 0.02)],
		[0.30, Vector3(0.02, 0.0, 0.0)], [0.55, Vector3.ZERO]])
	_track(a, "charge_offset", [
		[0.0, Vector3.ZERO], [0.14, Vector3.ZERO],
		[0.28, Vector3(0, 0, 0.085)], [0.36, Vector3(0, 0, 0.085)],
		[0.48, Vector3.ZERO], [0.55, Vector3.ZERO]])
	_track(a, "mag_offset", [[0.0, Vector3.ZERO]])
	_track(a, "mag_rot", [[0.0, Vector3.ZERO]])
	_interaction_tracks(a, [[0.0, 1.0]])
	return a


## Tube shell reload, ONE shell per loop (normalized 1.0 s,
## rescaled to GunData.shell_reload_secs and looped by the
## viewmodel for the whole feed): gun cants to expose the loading
## port, left hand leaves the forend, feeds a shell at the port
## (left_magazine contact = port), returns to support. No part
## moves — the shell itself is in the hand, not modelled.
func _clip_shell_reload() -> Animation:
	var a := _anim(1.0, true)
	_track(a, "clip_rot", [
		[0.0, Vector3(0.10, -0.06, -0.30)],
		[0.5, Vector3(0.12, -0.06, -0.33)],
		[1.0, Vector3(0.10, -0.06, -0.30)]])
	_track(a, "clip_pos", [
		[0.0, Vector3(0.04, -0.02, 0.0)],
		[0.5, Vector3(0.045, -0.025, 0.0)],
		[1.0, Vector3(0.04, -0.02, 0.0)]])
	_seat_parts(a)
	_interaction_tracks(a,
		[[0.0, 1.0], [0.12, 0.0], [0.88, 0.0], [1.0, 1.0]],
		[[0.0, 0.0], [0.30, 0.0], [0.42, 1.0], [0.62, 1.0],
			[0.74, 0.0], [1.0, 0.0]],
		[[0.0, 0.0], [0.12, 1.0], [0.30, 0.0], [0.62, 0.0],
			[0.74, 1.0], [0.88, 0.0], [1.0, 0.0]])
	return a



## Belt reload OneShot (GPMG, Patrick 2026-12-21): the gun cants
## top-toward the shooter in the lower-right quadrant, LEFT hand
## leaves the handguard for the feed tray (contact_left_mag is the
## tray contact for this profile), two press beats seat the belt /
## close the cover, then the RIGHT hand racks the ChargingHandle
## (charge part moves only under full charge weight). Tactical and
## empty share the sequence; empty cants harder and racks twice as
## long. Normalized 1.0 s; viewmodel rescales to GunData belt time
## (5.6/6.4 s), so beats read at belt pace, not mag pace. Cancel
## rules are ActionCancel's — this clip adds no cancel logic.
func _clip_reload_belt(full: bool) -> Animation:
	var a := _anim(1.0, false)
	var cant := -0.42 if full else -0.34
	_track(a, "clip_rot", [
		[0.0, Vector3.ZERO], [0.14, Vector3(0.16, -0.12, cant)],
		[0.55, Vector3(0.18, -0.10, cant - 0.02)],
		[0.72, Vector3(0.10, -0.05, -0.16)],
		[0.88, Vector3(0.03, 0.0, -0.05)], [1.0, Vector3.ZERO]])
	_track(a, "clip_pos", [
		[0.0, Vector3.ZERO], [0.2, Vector3(0.07, -0.07, 0.0)],
		[0.7, Vector3(0.07, -0.07, 0.0)],
		[0.92, Vector3(0.02, -0.01, 0.0)], [1.0, Vector3.ZERO]])
	# Left: support -> transit -> feed tray (press beats ride the
	# gun cant; contact holds 0.26..0.62) -> transit -> support.
	# Right: grip -> transit -> charge pull -> grip.
	_interaction_tracks(a,
		_pose_timeline("belt", "support", [[0.0, 1.0], [0.08, 1.0], [0.16, 0.0], [0.68, 0.0], [0.76, 1.0], [1.0, 1.0]]),
		_pose_timeline("belt", "magazine", [[0.0, 0.0], [0.16, 0.0], [0.26, 1.0], [0.62, 1.0], [0.68, 0.0], [1.0, 0.0]]),
		_pose_timeline("belt", "left_transit", [[0.0, 0.0], [0.08, 0.0], [0.16, 1.0], [0.26, 0.0], [0.62, 0.0], [0.68, 1.0], [0.76, 0.0], [1.0, 0.0]]),
		_pose_timeline("belt", "charge", [[0.0, 0.0], [0.78, 0.0], [0.85, 1.0], [0.93, 1.0], [0.955, 0.0], [1.0, 0.0]]),
		_pose_timeline("belt", "right_transit", [[0.0, 0.0], [0.72, 0.0], [0.78, 1.0], [0.85, 0.0], [0.93, 0.0], [0.955, 1.0], [1.0, 0.0]]))
	# No magazine part on a belt gun: mag rig stays seated.
	_track(a, "mag_offset", [[0.0, Vector3.ZERO]])
	_track(a, "mag_rot", [[0.0, Vector3.ZERO]])
	# Charge handle pulls only while right charge weight is 1;
	# empty holds the rack longer (second beat) before release.
	if full:
		_track(a, "charge_offset", [
			[0.0, Vector3.ZERO], [0.86, Vector3.ZERO],
			[0.905, Vector3(0, 0, 0.055)], [0.935, Vector3(0, 0, 0.055)],
			[0.97, Vector3.ZERO], [1.0, Vector3.ZERO]])
	else:
		_track(a, "charge_offset", [
			[0.0, Vector3.ZERO], [0.86, Vector3.ZERO],
			[0.91, Vector3(0, 0, 0.05)], [0.93, Vector3(0, 0, 0.05)],
			[0.965, Vector3.ZERO], [1.0, Vector3.ZERO]])
	return a

func _clip_draw() -> Animation:
	var a := _anim(0.6, false)
	# Draw rises from below-right; muzzle stays right of centre
	# for the whole rise (no leftward sweep into the crosshair).
	_track(a, "clip_pos", [
		[0.0, Vector3(0.09, -0.24, 0.08)], [0.6, Vector3.ZERO]])
	_track(a, "clip_rot", [
		[0.0, Vector3(0.50, -0.32, 0.16)], [0.6, Vector3.ZERO]])
	_seat_parts(a)
	_interaction_tracks(a, [[0.0, 1.0]])
	return a


func _clip_inspect() -> Animation:
	var a := _anim(INSPECT_SECS, false)
	# Centre protection: inspect presents the gun's side in the
	# LOWER-RIGHT quadrant — shifted right/down, yaw capped at
	# -0.70. The old pose (-0.04 left, +0.05 up, +0.10 toward
	# camera, yaw -1.25) filled the protected centre
	# (probe: ~12.7k intrusion px/frame).
	_track(a, "clip_pos", [
		[0.0, Vector3.ZERO], [0.7, Vector3(0.07, -0.03, 0.02)],
		[2.4, Vector3(0.07, -0.03, 0.02)], [INSPECT_SECS, Vector3.ZERO]])
	_track(a, "clip_rot", [
		[0.0, Vector3.ZERO], [0.7, Vector3(0.18, -0.52, 0.34)],
		[1.6, Vector3(0.08, -0.70, 0.46)], [2.4, Vector3(0.22, -0.42, 0.26)],
		[INSPECT_SECS, Vector3.ZERO]])
	_interaction_tracks(a, [[0.0, 1.0], [0.5, 0.0], [2.6, 0.0], [3.0, 1.0]], [[0.0, 0.0]], [[0.0, 0.0], [0.5, 1.0], [2.6, 1.0], [3.0, 0.0]])
	_seat_parts(a)
	_track(a, "finger_open", [[0.0, 0.0], [0.6, 0.7], [2.6, 0.7], [INSPECT_SECS, 0.0]])
	return a


# --- Playback API (viewmodel drives these) ---

## Blend of the last clip start (inspect polish 2026-12-21:
## one-shot entry/exit crossfades instead of snapping; tests read
## this, rendering shows it).
var last_blend_secs := 0.0

func play_clip(clip: String, speed: float = 1.0,
		blend_secs: float = 0.0) -> void:
	if not active or player == null or not player.has_animation(clip):
		return
	if _clip == clip and speed == 1.0:
		return
	_clip = clip
	last_blend_secs = blend_secs
	player.play(clip, blend_secs, speed)
	if blend_secs <= 0.0:
		player.seek(0.0, true)


## Force-restart a clip even if already playing (one-shots).
func force_clip(clip: String, speed: float = 1.0,
		blend_secs: float = 0.0) -> void:
	_clip = ""
	play_clip(clip, speed, blend_secs)


func current_clip() -> String:
	return _clip


func clip_length(clip: String) -> float:
	if player != null and player.has_animation(clip):
		return player.get_animation(clip).length
	return 0.0


## Attachment slot position in rig space (measured hardpoints).
func attachment_slot_pos(slot: String) -> Vector3:
	match slot:
		"optic":
			return hp_sight
		"muzzle":
			return hp_tip
		"foregrip":
			return hp_foregrip
		"laser":
			return hp_eject + Vector3(0.0, -0.03, -0.10)
	return Vector3.ZERO


## Swap an attachment on/off. Optic is a real separable part on
## the CAR-15 (PartReceiver_Object_3 + glass _4, measured bounds
## y 0.139..0.208); other weapons have no separable optic mesh,
## so the swap honestly returns false there instead of faking it.
func set_attachment(slot: String, on: bool) -> bool:
	if not attachments.has(slot):
		return false
	if slot == "optic":
		if weapon_viewmodel_id != "car15" or _optic_meshes.is_empty():
			return false
		for mi in _optic_meshes:
			(mi as MeshInstance3D).visible = on
	attachments[slot] = on
	return true


## BO6 gunsmith visual attachments (2026-12-21): procedural black
## meshes on the measured hardpoints, clear of both hand contacts
## (foregrip forward of the support palm, laser on the handguard
## side, optic on the sight axis). Grips/finger tracks untouched.
## Re-applied on weapon change because hardpoints move per gun.
var _gunsmith_ids: Dictionary = {}
var _gunsmith_root: Node3D

func apply_gunsmith_attachments(ids: Dictionary) -> void:
	_gunsmith_ids = ids.duplicate()
	_rebuild_gunsmith_meshes()

func gunsmith_attachment_ids() -> Dictionary:
	return _gunsmith_ids.duplicate()

func _rebuild_gunsmith_meshes() -> void:
	if gun_parts == null:
		return
	if _gunsmith_root != null:
		_gunsmith_root.queue_free()
	_gunsmith_root = Node3D.new()
	_gunsmith_root.name = "GunsmithAttachments"
	gun_parts.add_child(_gunsmith_root)
	if _gunsmith_ids.is_empty():
		return
	var sight: Vector3 = (hardpoints["HP_sight"] as Marker3D).position
	var tip: Vector3 = (hardpoints["HP_tip"] as Marker3D).position
	var fore: Vector3 = (hardpoints["HP_Hand_Left_IK"] as Marker3D).position
	var mag: Vector3 = (hardpoints["HP_mag"] as Marker3D).position
	var charge: Vector3 = (hardpoints["HP_charge"] as Marker3D).position
	# slot -> mount position in rig space
	var mounts := {
		"optic": sight,
		"muzzle": tip,
		"barrel": tip,
		"laser": Vector3(0.038, tip.y - 0.012, fore.z - 0.055),
		"grip": Vector3(0.0, fore.y - 0.018, fore.z - 0.095),
		"ammo": mag,
		"stock": Vector3(0.0, charge.y - 0.035, charge.z + 0.055),
	}
	for slot in _gunsmith_ids:
		var att_id := String(_gunsmith_ids[slot])
		var mesh := AttachmentMeshes.build(att_id)
		if mesh == null:
			continue # internal ammo etc: stats only, no fake mesh
		mesh.position = mounts.get(slot, Vector3.ZERO)
		_gunsmith_root.add_child(mesh)
	# Layer/shadow only: _apply_viewmodel_layers also lifts material
	# albedo, which would compound on our shared attachment mats.
	var stack: Array = [_gunsmith_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			(n as MeshInstance3D).layers = 2
			(n as MeshInstance3D).cast_shadow = \
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for c in n.get_children():
			stack.append(c)

func _collect_optic_meshes() -> void:
	_optic_meshes.clear()
	var stack: Array = [_gun_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and String(n.name) in \
				["PartReceiver_Object_3", "PartReceiver_Object_4"]:
			_optic_meshes.append(n)
			if String(n.name) == "PartReceiver_Object_4":
				_make_lens_clear(n as MeshInstance3D)
		for c in n.get_children():
			stack.append(c)


## Patrick 2026-12-13: "didn't the gun come with a scope?" Yes --
## the CAR-15's own A2000 optic (PartReceiver_Object_3 body +
## Object_4 A2000_glass). Keep the original model and material;
## the ONLY change is lowering the glass alpha (0.30 -> 0.12) so
## the sight picture is visible through the original lens. No
## fake reticle overlay: the original optic has none modelled.
func _make_lens_clear(mi: MeshInstance3D) -> void:
	for surf in mi.mesh.get_surface_count():
		var orig := mi.mesh.surface_get_material(surf) as BaseMaterial3D
		if orig == null:
			continue
		var std := orig as StandardMaterial3D
		if std != null:
			# Glass class: tinted reflector, alpha low enough to
			# aim through (0.22), sky streak sells the optic.
			mi.set_surface_override_material(surf,
				tune_viewmodel_material(std))
		else:
			var mat := orig.duplicate() as BaseMaterial3D
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color.a = 0.12
			mi.set_surface_override_material(surf, mat)


## Camo sleeve/glove (Iron Rift look, Patrick 2026-12-19): the
## DJMaesen arms albedo recolored at build time (black cloth ->
## desert camo, skin/fingers kept, fold detail preserved via
## luminance). Generated from the shipped texture so no new
## asset/import can go missing in an APK. Texture swap only —
## 50-bone rig, fingers, per-weapon grips, HandIK unchanged.
## Their static arms are NOT adopted.
func _apply_camo_arms(root: Node) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for surf in m.mesh.get_surface_count():
			var orig := m.mesh.surface_get_material(surf) as StandardMaterial3D
			if orig == null or orig.albedo_texture == null:
				continue
			var camo := _make_camo_texture(orig.albedo_texture)
			if camo == null:
				continue
			var dup := orig.duplicate() as StandardMaterial3D
			dup.albedo_texture = camo
			dup.albedo_color = Color(1.15, 1.15, 1.15)
			dup.metallic = 0.0
			dup.roughness = 0.85
			# Same black-silhouette guards as tune_*: baked AO
			# (arms occlusion channel) and MR double-apply off,
			# rim so glove/sleeve edges separate from the gun.
			dup.ao_enabled = false
			dup.ao_texture = null
			dup.metallic_texture = null
			dup.roughness_texture = null
			dup.metallic_specular = 0.38
			dup.rim_enabled = true
			dup.rim = 0.55
			dup.rim_tint = 0.35
			m.set_surface_override_material(surf, dup)

func _make_camo_texture(src_tex: Texture2D) -> Texture2D:
	var img := src_tex.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	img.resize(512, 512, Image.INTERPOLATE_BILINEAR)
	var noise := FastNoiseLite.new()
	noise.seed = 20261219
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 3
	var mask := noise.get_image(512, 512)
	var palette := [Color(0.36, 0.38, 0.25), Color(0.48, 0.49, 0.33),
		Color(0.66, 0.60, 0.45), Color(0.42, 0.37, 0.25),
		Color(0.75, 0.68, 0.52)]
	for y in 512:
		for x in 512:
			var c := img.get_pixel(x, y)
			var lum := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			var sat := maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
			var cloth := 1.0
			if lum > 0.27:
				cloth = maxf(0.0, 1.0 - (lum - 0.27) / 0.24)
			if sat > 0.18 and c.r > c.g + 0.05:
				cloth = 0.0 # skin
			if cloth <= 0.0:
				continue
			var band := clampi(int(mask.get_pixel(x, y).r * 5.0), 0, 4)
			var k := 0.45 + minf(lum, 0.35) / 0.35 * 0.85
			var camo_col: Color = palette[band] * k
			img.set_pixel(x, y, c.lerp(camo_col, cloth))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Viewmodel isolation: layer 2 only (SubViewport camera culls
## it, main camera excludes it), shadows off, no collision
## objects anywhere in the rig.
func _apply_viewmodel_layers(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.layers = 2
		mi.cast_shadow = \
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Viewmodel lighting: source PBR is near-black metal.
		# SubViewport now HAS sky reflections (cod_vm_variant
		# vm_env, 2026-12-21), so this metallic clamp is a
		# brightness guard, not a reflection workaround; raising
		# the 0.5 cap toward source 0.85-0.95 is the next A/B
		# (unproven: metal suppresses diffuse, may darken).
		# Materials are per-load copies, world models unaffected.
		if mi.mesh != null:
			for surf in mi.mesh.get_surface_count():
				# Surfaces with an override (camo arms, clear lens,
				# black-material pass) already own their optics.
				if mi.get_surface_override_material(surf) != null:
					continue
				var mat := mi.mesh.surface_get_material(surf) \
					as StandardMaterial3D
				if mat != null:
					mi.set_surface_override_material(surf,
						tune_viewmodel_material(mat))
	for c in n.get_children():
		_apply_viewmodel_layers(c)


func _on_clip_finished(anim_name: StringName) -> void:
	if String(anim_name) in [CLIP_SHOT, CLIP_RELOAD, CLIP_RELOAD_FULL, CLIP_DRAW, CLIP_INSPECT]:
		_clip = ""
		play_clip(CLIP_IDLE)


func advance(delta: float) -> void:
	if player != null and active:
		player.advance(delta)
	_solve(delta)
	_force_attachment_update()


func _process(delta: float) -> void:
	if active:
		if auto_advance and player != null:
			player.advance(delta)
		_solve(delta)
		_force_attachment_update()


## BoneAttachment3D global transform updates on skeleton update;
## force it so GunParts/hardpoints/mesh-contact read the current
## frame's pose even under manual advance (tests, capture).
func _force_attachment_update() -> void:
	if skeleton != null:
		skeleton.force_update_all_bone_transforms()
	if weapon_attachment != null:
		weapon_attachment.force_update_transform()
	if left_weapon_socket != null:
		left_weapon_socket.force_update_transform()
	if gun_parts != null:
		gun_parts.force_update_transform()


# --- IK solve: arm chain + hand together, every frame ---

func _solve(delta: float) -> void:
	if not active or skeleton == null:
		return
	# GunParts local stays identity under WeaponGripOffset; the
	# clip transform is realised by the offset node (below), so
	# the gun rides the right hand bone, never a code-rotated bone.
	gun_parts.transform = Transform3D.IDENTITY
	if part_mag != null:
		part_mag.position = _mag_base + mag_offset * mag_offset_scale
		part_mag.rotation = mag_rot
	if part_charge != null:
		part_charge.position = _charge_base + charge_offset * charge_offset_scale
	# Interaction weights come from the clip timeline itself (release,
	# transit and contact are authored phases). A short 8 ms ramp
	# only prevents a pop when clips are interrupted; it must not lag
	# behind a moving magazine/charging handle.
	var rate := delta / 0.008 if delta > 0.0 else 1.0
	_left_blend = clampf(move_toward(_left_blend, clampf(left_blend_target, 0.0, 1.0), rate), 0.0, 1.0)
	_left_mag_blend = clampf(move_toward(_left_mag_blend, clampf(left_mag_blend_target, 0.0, 1.0), rate), 0.0, 1.0)
	_left_transit_blend = clampf(move_toward(_left_transit_blend, clampf(left_transit_blend_target, 0.0, 1.0), rate), 0.0, 1.0)
	_right_charge_blend = clampf(move_toward(_right_charge_blend, clampf(right_charge_blend_target, 0.0, 1.0), rate), 0.0, 1.0)
	_right_transit_blend = clampf(move_toward(_right_transit_blend, clampf(right_transit_blend_target, 0.0, 1.0), rate), 0.0, 1.0)
	left_charge_blend = _right_charge_blend # legacy probe compatibility
	var weights := {
		"left_support": _left_blend, "left_magazine": _left_mag_blend,
		"left_transit": _left_transit_blend,
		"right_charge": _right_charge_blend,
		"right_transit": _right_transit_blend,
		"right_grip": clampf(1.0 - _right_charge_blend - _right_transit_blend, 0.0, 1.0),
	}
	var bases := _interaction_bases(clip_rot, mag_rot, weights)
	var right_basis: Basis = bases["right"]
	var left_basis: Basis = bases["left"]
	var grip_basis: Basis = bases["grip"]
	# Palm-surface targets in rig space. Moving contacts are composed
	# through the desired clip gun transform (including magazine
	# rotation), so the hand follows the part it is holding.
	var gun_xf := Transform3D(Basis.from_euler(clip_rot), clip_pos)
	var grip_contact: Vector3 = gun_xf * _contact("right_grip", contact_right_grip)
	var support_local: Vector3 = _contact("left_support", contact_left_support)
	if support_follows_charge:
		support_local += charge_offset * charge_offset_scale
	var support_contact: Vector3 = gun_xf * support_local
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
	var grip_wrist_target := _wrist_target_for_contact("R", grip_contact, grip_basis) + right_wrist_offset
	var right_target := _weighted_point([
		[grip_wrist_target, weights["right_grip"]],
		[_wrist_target_for_contact("R", charge_contact, bases["charge"]), _right_charge_blend],
		[_wrist_target_for_contact("R", right_transit_contact, bases["right_transit"]), _right_transit_blend]])
	var left_target := _weighted_point([
		[_wrist_target_for_contact("L", support_contact, bases["support"]) + left_wrist_offset, _left_blend],
		[_wrist_target_for_contact("L", mag_contact, bases["mag"]), _left_mag_blend],
		[_wrist_target_for_contact("L", left_transit_contact, bases["left_transit"]), _left_transit_blend]])
	# ONE-HAND draw: blend the left IK target off the gun to a
	# dropped low-left rest (camera-space, so the pivot swing
	# does not drag the released arm over the shoulder with the
	# gun — only the right hand carries it). Left wrist basis
	# relaxes fingers-down. At release 0 this is untouched, so
	# authored per-weapon grips are exactly as before.
	var release := clampf(swap_left_release, 0.0, 1.0)
	if release > 0.001:
		var released_basis := _hand_basis("L",
			Vector3(-0.15, -1.0, 0.10), Vector3(0.85, 0.0, 0.50))
		var released_palm := _released_left_palm_rig()
		_interaction_targets["left_released"] = released_palm
		left_target = left_target.lerp(
			_wrist_target_for_contact("L", released_palm, released_basis),
			release)
		left_basis = _blend_basis(
			[[left_basis, 1.0 - release], [released_basis, release]])
	# Mantle plant: left palm flat on the ledge top ahead-left
	# (camera space, so the pivot swing does not drag the planted
	# hand with the gun). _hand_basis(side, finger_dir, palm_normal):
	# fingers point FORWARD over the ledge edge (slightly down as
	# they curl over it), palm normal DOWN onto the ledge top.
	# (Patrick 2026-12-17: these were swapped — fingers pointed
	# down and the palm faced forward, hand planted knuckle-first.)
	# Desired directions are camera-space; convert to rig space so
	# the pivot swing (gun lowered/canted) does not tilt the
	# planted hand off the ledge.
	var plant := clampf(mantle_left_plant, 0.0, 1.0)
	if plant > 0.001:
		var finger_cam := Vector3(-0.08, -0.22, -1.0)
		var palm_cam := Vector3(0.0, -1.0, 0.22)
		if is_inside_tree():
			var cam := get_viewport().get_camera_3d()
			if cam != null:
				var to_rig := global_transform.basis.orthonormalized().inverse() \
					* cam.global_transform.basis.orthonormalized()
				finger_cam = to_rig * finger_cam
				palm_cam = to_rig * palm_cam
		var plant_basis := _hand_basis("L", finger_cam, palm_cam)
		var plant_palm := _mantle_plant_palm_rig()
		_interaction_targets["left_mantle_plant"] = plant_palm
		left_target = left_target.lerp(
			_wrist_target_for_contact("L", plant_palm, plant_basis),
			plant)
		left_basis = _blend_basis(
			[[left_basis, 1.0 - plant], [plant_basis, plant]])
	# IK targets are marker nodes, never bone writes: right marker in
	# rig space, left marker on the gun (handguard at support, then
	# magazine/transit through the reload) so the left hand is glued
	# to the actual gun part even if the attachment lags a frame.
	if right_hand_grip_marker != null:
		right_hand_grip_marker.transform = Transform3D(right_basis, right_target)
	if left_hand_grip_marker != null:
		left_hand_grip_marker.transform = gun_xf.affine_inverse() \
			* Transform3D(left_basis, left_target)
	# Drive SkeletonIK3D targets from the markers (global space).
	if left_arm_ik != null:
		left_arm_ik.target = global_transform \
			* Transform3D(left_basis, left_target)
		# Released: elbow pole swings forward/down so the dropped
		# forearm points away from camera (cuff not a blob in frame).
		var pole_l := pole_anchor_l.lerp(
			Vector3(-0.50, -0.60, -0.35), maxf(release, clampf(mantle_left_plant, 0.0, 1.0)))
		left_arm_ik.magnet = skeleton.global_transform.affine_inverse() * (global_transform * pole_l)
	if right_arm_ik != null:
		right_arm_ik.target = global_transform \
			* Transform3D(right_basis, right_target)
		right_arm_ik.magnet = skeleton.global_transform.affine_inverse() * (global_transform * pole_anchor_r)
	# Apply IK immediately for this frame (continuous start() did
	# not take effect under manual clip advance / physics-mode
	# skeleton modifiers in probe; start(true) is the documented
	# one-frame application, renewed every solve).
	if left_arm_ik != null:
		left_arm_ik.start(true)
	if right_arm_ik != null:
		right_arm_ik.start(true)
	# WeaponGripOffset: calibrated so that when the right wrist IK
	# reaches the grip target, GunParts lands exactly on the clip
	# gun transform. The calibration is constant per weapon (grip
	# target/basis are rigid in gun space). While the right hand
	# leaves the grip (charge/transit), blend the offset to the
	# compensated transform that holds the gun on the clip pose
	# while the hand racks -- offset node only, bones untouched.
	if weapon_grip_offset != null:
		var desired_wrist := Transform3D(grip_basis, grip_wrist_target)
		var calibrated := desired_wrist.affine_inverse() * gun_xf
		var grip_weight := float(weights["right_grip"])
		var offset_rig := calibrated
		if grip_weight < 0.999:
			var wrist_i: int = _bones["R_wrist_027"]
			var wrist_xf := _bone_rig_xf(wrist_i)
			var actual_wrist := Transform3D(
				wrist_xf.basis.orthonormalized(), wrist_xf.origin)
			var compensated := actual_wrist.affine_inverse() * gun_xf
			offset_rig = _blend_transform(
				compensated, calibrated, grip_weight)
		# BoneAttachment inherits the skeleton's cm scale; counter
		# it so GunParts is metre-scale in rig space.
		var inv_scale := 1.0 / arms_scale
		weapon_grip_offset.transform = Transform3D(Basis(
			offset_rig.basis.x * inv_scale,
			offset_rig.basis.y * inv_scale,
			offset_rig.basis.z * inv_scale),
			offset_rig.origin * inv_scale)
	_update_cuff_caps()


## Wrist bases per interaction, blended by weight. Shared by the
## IK marker targets and the authored finger-track generation.
func _interaction_bases(clip_rot_value: Vector3, mag_rot_value: Vector3,
		weights: Dictionary) -> Dictionary:
	var gun_basis := Basis.from_euler(clip_rot_value)
	var grip_basis: Basis = gun_basis * Basis.from_euler(right_wrist_euler) * right_wrist_basis
	var charge_basis: Basis = gun_basis * right_charge_wrist_basis
	var right_transit_basis: Basis = gun_basis * right_transit_wrist_basis
	var support_basis: Basis = gun_basis * Basis.from_euler(left_wrist_euler) * left_wrist_basis
	var mag_basis: Basis = gun_basis * Basis.from_euler(mag_rot_value) * left_mag_wrist_basis
	var left_transit_basis: Basis = gun_basis * left_transit_wrist_basis
	return {
		"grip": grip_basis, "charge": charge_basis,
		"right_transit": right_transit_basis,
		"support": support_basis, "mag": mag_basis,
		"left_transit": left_transit_basis,
		"right": _blend_basis([
			[grip_basis, weights.get("right_grip", 1.0)],
			[charge_basis, weights.get("right_charge", 0.0)],
			[right_transit_basis, weights.get("right_transit", 0.0)]]),
		"left": _blend_basis([
			[support_basis, weights.get("left_support", 1.0)],
			[mag_basis, weights.get("left_magazine", 0.0)],
			[left_transit_basis, weights.get("left_transit", 0.0)]]),
	}


func _blend_transform(a: Transform3D, b: Transform3D, w: float) -> Transform3D:
	var qa := a.basis.orthonormalized().get_rotation_quaternion()
	var qb := b.basis.orthonormalized().get_rotation_quaternion()
	return Transform3D(Basis(qa.slerp(qb, clampf(w, 0.0, 1.0))),
		a.origin.lerp(b.origin, clampf(w, 0.0, 1.0)))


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


## Released left palm target in rig space: fixed low-left in
## CAMERA space (below/out of the hip frame), converted through
## the rig's global transform so the swap pivot swing — which
## moves the whole rig — does not carry the released left arm
## with the gun. Falls back to a rig-space drop with no camera
## (headless probes).
func _released_left_palm_rig() -> Vector3:
	if is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			return global_transform.affine_inverse() * \
				(cam.global_transform * Vector3(-0.32, -0.46, -0.38))
	return Vector3(-0.30, -0.48, 0.02)


## Mantle plant palm in rig space: camera-space plant point
## converted through the rig global transform (same trick as
## the released palm — planted hand stays on the ledge while
## the gun/pivot moves).
func _mantle_plant_palm_rig() -> Vector3:
	if is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			return global_transform.affine_inverse() * \
				(cam.global_transform * mantle_plant_point)
	return mantle_plant_point


## Wrist position that puts the palm bone on `contact` (rig space)
## when the wrist is pinned to `desired_basis`.
func _wrist_target_for_contact(side: String, contact: Vector3, desired_basis: Basis) -> Vector3:
	return contact - desired_basis * (_palm_offset[side] as Vector3)


# --- Finger animation tracks (authored pose data -> Animation) ---
# Diagnostic fix: finger bones are driven by AnimationPlayer
# rotation tracks baked at build from the Blender-authored pose
# profiles (resources/fpv_hand_poses.json), sampled against each
# clip's interaction-weight timeline. Runtime code never writes a
# bone pose; SkeletonIK3D solves the arms, these tracks curl the
# fingers, WeaponGripOffset carries the gun.

func _add_finger_tracks(lib: AnimationLibrary) -> void:
	var skeleton_path := str(get_path_to(skeleton))
	var finger_bones: Array[String] = []
	for i in skeleton.get_bone_count():
		var bn := skeleton.get_bone_name(i)
		if "_thumb" in bn or "_point" in bn or "_middle" in bn \
				or "_ring" in bn or "_pink" in bn:
			finger_bones.append(bn)
	for clip_name in lib.get_animation_list():
		var anim := lib.get_animation(clip_name)
		var tracks := {}
		for bn in finger_bones:
			var t := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(t, NodePath(skeleton_path + ":" + bn))
			tracks[bn] = t
		var steps := maxi(2, int(ceil(anim.length * 30.0)) + 1)
		for step in steps:
			var time := minf(float(step) / 30.0, anim.length)
			var pose := _finger_pose_at(anim, time)
			for bn in finger_bones:
				if pose.has(bn):
					anim.rotation_track_insert_key(tracks[bn], time, pose[bn])


func _clip_value(anim: Animation, prop: String, time: float,
		fallback: Variant) -> Variant:
	var t := anim.find_track(NodePath(".:%s" % prop), Animation.TYPE_VALUE)
	if t < 0:
		return fallback
	return anim.value_track_interpolate(t, time)


func _finger_pose_at(anim: Animation, time: float) -> Dictionary:
	var clip_pos_value: Vector3 = _clip_value(anim, "clip_pos", time, Vector3.ZERO)
	var clip_rot_value: Vector3 = _clip_value(anim, "clip_rot", time, Vector3.ZERO)
	var mag_rot_value: Vector3 = _clip_value(anim, "mag_rot", time, Vector3.ZERO)
	var finger_open_value: float = _clip_value(anim, "finger_open", time, 0.0)
	var weights := {
		"left_support": float(_clip_value(anim, "left_blend_target", time, 1.0)),
		"left_magazine": float(_clip_value(anim, "left_mag_blend_target", time, 0.0)),
		"left_transit": float(_clip_value(anim, "left_transit_blend_target", time, 0.0)),
		"right_charge": float(_clip_value(anim, "right_charge_blend_target", time, 0.0)),
		"right_transit": float(_clip_value(anim, "right_transit_blend_target", time, 0.0)),
	}
	weights["right_grip"] = clampf(1.0 - weights["right_charge"] \
		- weights["right_transit"], 0.0, 1.0)
	var bases := _interaction_bases(clip_rot_value, mag_rot_value, weights)
	var gun_xf := Transform3D(Basis.from_euler(clip_rot_value), clip_pos_value)
	var grip_contact: Vector3 = gun_xf * _contact("right_grip", contact_right_grip)
	var grip_wrist := _wrist_target_for_contact("R", grip_contact, bases["grip"]) \
		+ right_wrist_offset
	var pose := {}
	pose.merge(_finger_pose("L", weights, clip_rot_value, bases["left"],
		finger_open_value, gun_xf, grip_wrist))
	pose.merge(_finger_pose("R", weights, clip_rot_value, bases["right"],
		finger_open_value, gun_xf, grip_wrist))
	return pose


## Local bone-pose quaternions for one hand at the given interaction
## weights. Pure math from the authored profiles -- no skeleton
## writes. Parent bases are chained from the desired wrist basis
## (ring/pinky through the palm bone rest basis).
func _finger_pose(side: String, weights: Dictionary,
		clip_rot_value: Vector3, wrist_basis: Basis,
		finger_open_value: float, gun_xf: Transform3D,
		grip_wrist: Vector3) -> Dictionary:
	var items := []
	if side == "L":
		items = [
			["left_support", weights.get("left_support", 1.0), {
				"point": [0.55, 0.75, 0.55, 0.25],
				"middle": [0.80, 1.00, 0.70, 0.30],
				"ring": [0.90, 1.05, 0.75, 0.30],
				"pink": [0.75, 0.90, 0.65, 0.25],
				"thumb": [0.10, 0.20, 0.15, 0.05]},
				Vector3(0, 0, -1), Vector3(0, 1, 0)],
			["left_magazine", weights.get("left_magazine", 0.0), {
				"point": [1.15, 1.35, 1.00, 0.45],
				"middle": [1.00, 1.25, 0.95, 0.40],
				"ring": [0.90, 1.10, 0.85, 0.40],
				"pink": [0.95, 1.05, 0.80, 0.35],
				"thumb": [0.45, 0.55, 0.40, 0.20]},
				Vector3(0, -1, 0), Vector3(0, 0, 1)],
			["left_transit", weights.get("left_transit", 0.0), {
				"point": [0.18, 0.25, 0.18, 0.08],
				"middle": [0.20, 0.28, 0.20, 0.08],
				"ring": [0.22, 0.30, 0.20, 0.08],
				"pink": [0.25, 0.32, 0.22, 0.08],
				"thumb": [0.12, 0.18, 0.12, 0.05]},
				Vector3(1, 0, 0), Vector3(1, 0, 0)],
		]
	else:
		items = [
			["right_grip", weights.get("right_grip", 1.0), {
				"point": TRIGGER_CURL,
				"middle": [0.95, 1.15, 0.80, 0.35],
				"ring": [1.00, 1.20, 0.85, 0.35],
				"pink": [1.05, 1.20, 0.85, 0.35],
				"thumb": [0.30, 0.42, 0.30, 0.15]},
				Vector3(0, -1, 0), Vector3(0, 0, 1)],
			["right_charge", weights.get("right_charge", 0.0), {
				"point": [0.95, 1.20, 0.90, 0.40],
				"middle": [1.00, 1.25, 0.90, 0.40],
				"ring": [0.70, 0.90, 0.65, 0.30],
				"pink": [0.55, 0.75, 0.55, 0.25],
				"thumb": [0.35, 0.45, 0.32, 0.15]},
				Vector3(-1, 0, 0), Vector3(0, 1, 0)],
			["right_transit", weights.get("right_transit", 0.0), {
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
		var interaction_name: String = item[0]
		var w := clampf(float(item[1]), 0.0, 1.0)
		var authored := _pose_curl_profile(interaction_name)
		if not authored.is_empty():
			profile_items.append([authored, w])
		else:
			var scaled := {}
			for finger in item[2].keys():
				var sc := thumb_curl_scale if finger == "thumb" else finger_curl_scale
				var angles := []
				for v in item[2][finger]:
					angles.append(float(v) * sc)
				scaled[finger] = angles
			profile_items.append([scaled, w])
		axis += _pose_axis(interaction_name, "curl_axis", item[3]) * w
		thumb_axis += _pose_axis(interaction_name, "thumb_axis", item[4]) * w
		var inter := _pose_interaction(interaction_name)
		opposition_axis += _pose_axis(interaction_name,
			"thumb_opposition_axis", Vector3(0, 0, -1)) * w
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
	var inspect_open := 1.0 - 0.75 * clampf(finger_open_value, 0.0, 1.0) \
		if side == "L" else 1.0
	var palm_i: int = _bones[side + ("_palm_016" if side == "L" else "_palm_040")]
	var palm_basis: Basis = wrist_basis \
		* skeleton.get_bone_rest(palm_i).basis.orthonormalized()
	var pose := {}
	for finger in ["point", "middle", "ring", "pink", "thumb"]:
		var parent_basis: Basis = palm_basis if finger in ["ring", "pink"] \
			else wrist_basis
		for j in range(4):
			var idx := _finger_bone_index(side, finger, j)
			if idx < 0:
				continue
			var axis_rig: Vector3 = Basis.from_euler(clip_rot_value) \
				* (thumb_axis if finger == "thumb" else axis)
			if finger == "thumb" and j == 0:
				axis_rig = (axis_rig + Basis.from_euler(clip_rot_value) \
					* opposition_axis * opposition_weight).normalized()
			var axis_parent: Vector3 = (parent_basis.inverse() * axis_rig).normalized()
			var angle := float(profiles[finger][j])
			# True-scale index is long; authored near-straight
			# trigger finger overshoots the blade by ~7 cm. Curl
			# the distal joints so the pad lands on the trigger.
			if side == "R" and finger == "point" \
					and float(weights.get("right_grip", 1.0)) > 0.65:
				angle = maxf(angle, [0.0, 1.45, 1.10, 0.70][j])
			var q_curl := Quaternion(axis_parent, angle * inspect_open)
			var rest_rot: Quaternion = skeleton.get_bone_rest(idx) \
				.basis.get_rotation_quaternion()
			var local_q: Quaternion = (q_curl * rest_rot).normalized()
			# Right index rests on the trigger blade while gripping:
			# aim the proximal joint at the measured trigger point.
			if side == "R" and finger == "point" and j == 0 \
					and float(weights.get("right_grip", 1.0)) > 0.65:
				local_q = _index_trigger_quat(local_q, wrist_basis,
					gun_xf, grip_wrist)
			pose[skeleton.get_bone_name(idx)] = local_q
			parent_basis = (parent_basis * Basis(local_q)).orthonormalized()
	return pose


func _finger_bone_index(side: String, finger: String, joint: int) -> int:
	for i in skeleton.get_bone_count():
		if skeleton.get_bone_name(i).begins_with(
				"%s_%s%d_" % [side, finger, joint + 1]):
			return i
	return -1


## Proximal right-index local rotation aiming the mid joint at the
## trigger blade (pure math; baked into the finger tracks).
func _index_trigger_quat(local_q: Quaternion, wrist_basis: Basis,
		gun_xf: Transform3D, grip_wrist: Vector3) -> Quaternion:
	var base_i := _finger_bone_index("R", "point", 0)
	var mid_i := _finger_bone_index("R", "point", 1)
	if base_i < 0 or mid_i < 0:
		return local_q
	var base_offset: Vector3 = wrist_basis \
		* (skeleton.get_bone_rest(base_i).origin * arms_scale)
	var proximal_basis: Basis = (wrist_basis * Basis(local_q)).orthonormalized()
	var mid_offset: Vector3 = base_offset + proximal_basis \
		* (skeleton.get_bone_rest(mid_i).origin * arms_scale)
	var trigger: Vector3 = gun_xf * hp_trigger
	var a := mid_offset.normalized()
	var b := (trigger - grip_wrist).normalized()
	if a.length() < 0.001 or b.length() < 0.001 or a.angle_to(b) < 0.0001:
		return local_q
	var q_world: Quaternion
	if a.dot(b) < -0.9999:
		var perp := a.cross(Vector3.UP)
		if perp.length() < 0.001:
			perp = a.cross(Vector3.RIGHT)
		q_world = Quaternion(perp.normalized(), PI)
	else:
		q_world = Quaternion(a, b)
	var q_parent: Quaternion = wrist_basis.orthonormalized() \
		.get_rotation_quaternion()
	var q_delta: Quaternion = (q_parent.inverse() * q_world * q_parent).normalized()
	return (q_delta * local_q).normalized()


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
## poses (fresh after IK/animation, unlike cached global poses).
func _bone_rig_xf(idx: int) -> Transform3D:
	# Global pose (not local pose chain): SkeletonIK3D applies its
	# result as bones_global_pose_override, which the local pose
	# chain does not see. This is the rendered bone transform.
	return global_transform.affine_inverse() * skeleton.global_transform \
		* skeleton.get_bone_global_pose(idx)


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

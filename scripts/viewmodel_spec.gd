## Corrected supplied viewmodel spec (Patrick 2026-12-19).
## The supplied controller text arrived with underscores stripped
## (findbone, Larm02, handlwep, HPgun, megaak, transparentbg...)
## and several wrong Godot 4.7 names. This module is the fixed,
## wired version: exact supplied profiles/hardpoints/contacts as
## data, bone-name resolution for the AK rig's ":" vs "_"
## import sanitisation, and the ACTIVE branch values (Iron Rift
## look: bigger hip, ADS FOV 50, pulled-back ADS) kept separate
## so the two never get mixed. Existing systems stay owners:
## ViewmodelController (spring/ADS/stance/swap/mantle),
## CodVmVariant (SubViewport/equip), TryHardsFpvBsRig (IK/grips).
class_name TryHardsViewmodelSpec
extends RefCounted

const WORLD_HIP_FOV := 90.0
const WORLD_ADS_FOV := 55.0
const VM_HIP_FOV := 56.0
const VM_ADS_FOV_SUPPLIED := 45.0 # main-branch number in supplied code
const VM_ADS_FOV_ACTIVE := 50.0 # Iron Rift look branch (clearer ADS)
const ADS_SPEED := 10.0
const SIGHT_LINE_Y := 0.175
const SPRING_STIFFNESS := 180.0
const SPRING_DAMPING := 18.0
const SWAY_POS_AMOUNT := 0.0015
const SWAY_ROT_DEG_AMOUNT := 0.32
const STRAFE_ROLL_DEG := 3.0
const BOB_FREQ := 11.0
const BOB_AMP := Vector2(0.010, 0.012)
const PALM_SURFACE_OFFSET := 0.010

## Supplied exact pivot profiles (main-branch numbers).
const SUPPLIED_PIVOT_PROFILES := {
	"modular_rifle": {
		"hip_pos": Vector3(0.13, -0.21, -0.24),
		"hip_rot": Vector3(3.5, 5.0, -4.0),
		"ads_pos": Vector3(0.0, -0.177, -0.05),
		"ads_rot": Vector3.ZERO},
	"modular_pistol": {
		"hip_pos": Vector3(0.085, -0.238, -0.25),
		"hip_rot": Vector3(10.0, 12.0, -4.0),
		"ads_pos": Vector3(0.0, -0.1765, -0.02),
		"ads_rot": Vector3.ZERO},
	"ak74u": {
		"hip_pos": Vector3(0.135, -0.205, -0.18),
		"hip_rot": Vector3(-2.0, 6.0, -4.0),
		"ads_pos": Vector3(0.03, -0.145, -0.10),
		"ads_rot": Vector3.ZERO},
}

## Active profiles on this branch = supplied rotations, Iron Rift
## look positions (bigger hip z, ADS pulled back). CodVmVariant
## reads these; do not edit one without the render proof.
const ACTIVE_PIVOT_PROFILES := {
	"modular_rifle": {
		"hip_pos": Vector3(0.125, -0.20, -0.205),
		"hip_rot": Vector3(3.5, 5.0, -4.0),
		"ads_pos": Vector3(0.0, -0.177, -0.10),
		"ads_rot": Vector3.ZERO},
	"modular_pistol": {
		"hip_pos": Vector3(0.082, -0.23, -0.21),
		"hip_rot": Vector3(10.0, 12.0, -4.0),
		"ads_pos": Vector3(0.0, -0.1765, -0.06),
		"ads_rot": Vector3.ZERO},
	"ak74u": {
		"hip_pos": Vector3(0.13, -0.20, -0.135),
		"hip_rot": Vector3(-2.0, 6.0, -4.0),
		"ads_pos": Vector3(0.03, -0.145, -0.15),
		"ads_rot": Vector3.ZERO},
}

## Stance offsets from hip — identical to ViewmodelController's
## _stance_target() (supplied code copied ours here).
const STANCE_OFFSETS := {
	"idle": {"pos": Vector3.ZERO, "rot": Vector3.ZERO},
	"sprint": {"pos": Vector3(-0.02, -0.03, -0.01), "rot": Vector3(-8, 21, -8)},
	"tac_sprint": {"pos": Vector3(0.07, -0.05, 0.01), "rot": Vector3(18, -18, -20)},
	"slide": {"pos": Vector3(0.02, -0.04, -0.01), "rot": Vector3(2, 8, -14)},
	"dive": {"pos": Vector3(-0.03, -0.07, -0.05), "rot": Vector3(16, -4, 14)},
	"mantle": {"pos": Vector3(0.03, -0.05, 0.02), "rot": Vector3(8, -6, -8)},
	"crouch": {"pos": Vector3(0, -0.005, 0), "rot": Vector3(0, 0, -2)},
	"prone": {"pos": Vector3(0, -0.005, 0), "rot": Vector3(0, 0, -2)},
}

const AK_CENTRE_GUARD := {
	"inspect": {"pos": Vector3(0.085, -0.055, 0.0), "rot": Vector3(0.0, -8.0, 5.0)},
	"reload": {"pos": Vector3(0.085, -0.055, 0.0), "rot": Vector3(0.0, -10.0, 5.0)},
}

## Per-gun hardpoints + palm contacts (rig space, measured).
## Keys are the REAL marker names (HP_gun, HP_Hand_Left_IK, ...),
## not the stripped HPgun/HPHandLeftIK from the supplied text.
const GUNS := {
	"car15": {"profile": "modular_rifle", "hand_scale": 1.0, "recoil": 1.0,
		"r_contact": Vector3(0.027, -0.017, 0.027),
		"l_contact": Vector3(-0.048, 0.036, -0.251),
		"HP_gun": Vector3(0, -0.010, 0.034), "HP_Hand_Left_IK": Vector3(0, 0.028, -0.260),
		"HP_tip": Vector3(0, 0.098, -0.505), "HP_mag": Vector3(-0.006, -0.025, -0.084),
		"HP_sight": Vector3(0, SIGHT_LINE_Y, -0.076), "HP_sight_front": Vector3(0, 0.162, -0.333),
		"HP_eject": Vector3(0.028, 0.095, -0.075), "HP_trigger": Vector3(0, 0.048, -0.032),
		"HP_charge": Vector3(0, 0.125, 0.048)},
	"mp5a5": {"profile": "modular_rifle", "hand_scale": 0.95, "recoil": 0.8,
		"r_contact": Vector3(0.027, 0.029, 0.007),
		"l_contact": Vector3(-0.042, 0.054, -0.231),
		"HP_gun": Vector3(0, 0.036, 0.014), "HP_Hand_Left_IK": Vector3(0, 0.046, -0.240),
		"HP_tip": Vector3(0, 0.079, -0.429), "HP_mag": Vector3(0, -0.013, -0.171),
		"HP_sight": Vector3(0, SIGHT_LINE_Y, -0.100), "HP_sight_front": Vector3(0, 0.172, -0.384),
		"HP_eject": Vector3(0.034, 0.091, -0.087), "HP_trigger": Vector3(0, 0.013, -0.059),
		"HP_charge": Vector3(-0.018, 0.130, -0.284)},
	"madson_d9": {"profile": "modular_pistol", "hand_scale": 0.86, "recoil": 0.9,
		"r_contact": Vector3(0.024, 0.048, 0.020),
		"l_contact": Vector3(-0.034, 0.052, 0.016),
		"HP_gun": Vector3(0, 0.053, 0.020), "HP_Hand_Left_IK": Vector3(-0.012, 0.052, 0.016),
		"HP_tip": Vector3(0, 0.152, -0.163), "HP_mag": Vector3(0, 0.054, 0.008),
		"HP_sight": Vector3(0, SIGHT_LINE_Y, -0.012), "HP_sight_front": Vector3(0, 0.172, -0.150),
		"HP_eject": Vector3(0.020, 0.155, -0.050), "HP_trigger": Vector3(0, 0.125, -0.048),
		"HP_charge": Vector3(0, 0.165, -0.010)},
	"colt_1911": {"profile": "modular_pistol", "hand_scale": 0.82, "recoil": 1.15,
		"r_contact": Vector3(0.026, 0.058, 0.024),
		"l_contact": Vector3(-0.036, 0.058, 0.020),
		"HP_gun": Vector3(0, 0.071, 0.020), "HP_Hand_Left_IK": Vector3(-0.015, 0.058, 0.020),
		"HP_tip": Vector3(0, 0.153, -0.164), "HP_mag": Vector3(0, 0.045, 0.025),
		"HP_sight": Vector3(0, SIGHT_LINE_Y, 0.020), "HP_sight_front": Vector3(0, 0.172, -0.155),
		"HP_eject": Vector3(0.020, 0.155, -0.020), "HP_trigger": Vector3(0, 0.114, -0.021),
		"HP_charge": Vector3(0, 0.160, 0.045)},
	# Mega low5k black class bases (2026-12-21): modular procedural
	# rig, shared rifle/pistol pivot profiles, unique contacts only.
	"mega_ar": {"profile": "modular_rifle", "hand_scale": 1.0, "recoil": 1.1,
		"r_contact": Vector3(0.027, 0.040, -0.052),
		"l_contact": Vector3(-0.055, 0.087, -0.256),
		"HP_gun": Vector3(0, 0.047, -0.045), "HP_Hand_Left_IK": Vector3(0, 0.107, -0.270),
		"HP_tip": Vector3(0, 0.130, -0.504), "HP_mag": Vector3(0, 0.038, -0.134),
		"HP_sight": Vector3(0, SIGHT_LINE_Y, -0.015), "HP_sight_front": Vector3(0, 0.173, -0.415),
		"HP_eject": Vector3(0.026, 0.132, -0.100), "HP_trigger": Vector3(0, 0.081, -0.075),
		"HP_charge": Vector3(0, 0.140, 0.006)},
	"mega_ak": {"profile": "modular_rifle", "hand_scale": 1.0, "recoil": 1.25,
		"r_contact": Vector3(0.027, 0.040, -0.082),
		"l_contact": Vector3(-0.055, 0.086, -0.257),
		"HP_gun": Vector3(0, 0.047, -0.075), "HP_Hand_Left_IK": Vector3(0, 0.106, -0.271),
		"HP_tip": Vector3(0, 0.130, -0.487), "HP_mag": Vector3(0, 0.038, -0.169),
		"HP_sight": Vector3(0, SIGHT_LINE_Y, -0.058), "HP_sight_front": Vector3(0, 0.173, -0.402),
		"HP_eject": Vector3(0.026, 0.132, -0.143), "HP_trigger": Vector3(0, 0.081, -0.109),
		"HP_charge": Vector3(0, 0.136, -0.151)},
	"short_carbine": {"profile": "modular_rifle", "hand_scale": 1.0, "recoil": 1.0,
		"r_contact": Vector3(0.027, 0.040, -0.067),
		"l_contact": Vector3(-0.055, 0.087, -0.237),
		"HP_gun": Vector3(0, 0.047, -0.060), "HP_Hand_Left_IK": Vector3(0, 0.107, -0.251),
		"HP_tip": Vector3(0, 0.131, -0.438), "HP_mag": Vector3(0, 0.038, -0.141),
		"HP_sight": Vector3(0, SIGHT_LINE_Y, -0.043), "HP_sight_front": Vector3(0, 0.173, -0.341),
		"HP_eject": Vector3(0.026, 0.132, -0.107), "HP_trigger": Vector3(0, 0.081, -0.090),
		"HP_charge": Vector3(0, 0.140, -0.022)},
	"service_pistol": {"profile": "modular_pistol", "hand_scale": 0.85, "recoil": 0.95,
		"r_contact": Vector3(0.027, 0.055, -0.037),
		"l_contact": Vector3(-0.036, 0.066, -0.040),
		"HP_gun": Vector3(0, 0.062, -0.030), "HP_Hand_Left_IK": Vector3(-0.014, 0.062, -0.036),
		"HP_tip": Vector3(0, 0.153, -0.184), "HP_mag": Vector3(0, 0.042, -0.027),
		"HP_sight": Vector3(0, SIGHT_LINE_Y, 0.026), "HP_sight_front": Vector3(0, SIGHT_LINE_Y, -0.169),
		"HP_eject": Vector3(0.020, 0.159, -0.093), "HP_trigger": Vector3(0, 0.097, -0.076),
		"HP_charge": Vector3(0, 0.168, 0.033)},
}

## Resolve a bone name against the actual imported skeleton:
## GLTF import may keep "mixamorig7:RightHand_023" or sanitise
## ":" to "_". Try exact, then both variants. (Supplied code
## replaced "*" — never present — so it could never resolve.)
static func resolve_bone_name(skel: Skeleton3D, preferred: String) -> String:
	if skel == null:
		return preferred
	if skel.find_bone(preferred) != -1:
		return preferred
	var colon := ("mixamorig7:" + preferred.trim_prefix("mixamorig7_")) \
		if preferred.begins_with("mixamorig7_") else preferred
	if colon != preferred and skel.find_bone(colon) != -1:
		return colon
	var under := preferred.replace(":", "_")
	if under != preferred and skel.find_bone(under) != -1:
		return under
	return preferred

static func profile_key_for(weapon_id: String) -> String:
	var g: Dictionary = GUNS.get(weapon_id, {})
	return String(g.get("profile", "modular_rifle"))

static func recoil_scale_for(weapon_id: String) -> float:
	var g: Dictionary = GUNS.get(weapon_id, {})
	return float(g.get("recoil", 1.0))

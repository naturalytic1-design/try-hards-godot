## TpsWeaponHold — per-weapon third-person gun models + hold data.
##
## Every GunData gun shows ITS OWN model on the TPS body (bots,
## remotes, own shadow/legs body): MP5A5 (mp5 slot), Mega AK
## (ak47), Madson D9 (glock), Colt 1911 (colt1911) — the owned
## assets the FPV rig already measured (fpv_bs_rig.gd profiles:
## grip-at-origin rig space, muzzle -Z, +Y up, hardpoints measured
## from the GLB geometry 2026-12-12). TPS reuses those measured
## transforms/hardpoints instead of re-measuring: MAP rotates FPV
## rig space into hand_r bone space (muzzle +Z, barrel on the
## hand's -Y side — fingers point down/inward in the carry pose,
## so -Y is up, matching the old generic prop's marker layout).
## The gun root is seated so the measured grip contact sits at the
## hand origin (palm contact), and the Foregrip/Muzzle markers +
## left-hand IK target come from the same measured points, so
## switch changes model, markers and IK target together.
class_name TpsWeaponHold
extends RefCounted

## FPV rig space -> hand_r bone space: (x, y, z) -> (x, -y, -z).
const MAP_BASIS := Basis(Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1))

## GunData gun_id -> FPV viewmodel profile id (resources/guns/*.tres).
const GUN_TO_PROFILE := {
	"ak47": "mega_ak",
	"mp5": "mp5a5",
	"mp5a5": "mp5a5",
	"glock": "madson_d9",
	"colt1911": "colt_1911",
	"mega_ak": "mega_ak",
	"mega_ar": "mega_ar",
	"short_carbine": "short_carbine",
	"service_pistol": "service_pistol",
	"car15": "car15",
	"madson_d9": "madson_d9",
	"colt_1911": "colt_1911",
	"pump_shotgun": "pump_shotgun",
	"mag_shotgun": "mag_shotgun",
	"semi_shotgun": "semi_shotgun",
	"chassis_sniper": "chassis_sniper",
	"wood_sniper": "wood_sniper",
	"battle_marksman": "battle_marksman",
	"gpmg": "gpmg",
	"bullpup_smg": "bullpup_smg",
	"classic_smg": "classic_smg",
	"folding_smg": "folding_smg",
}

## Wrist-target offsets from the measured palm contact, TPS hand
## space. The IK drives the hand BONE (wrist); the palm centre sits
## ~0.06 m along hand-local +Y (finger direction, audit
## tools/tps_hold_audit.gd), so the wrist target is pulled off the
## gun surface or the palm buries into the handguard/grip panel.
## Rifles: wrist below/behind the handguard contact (+Y is down in
## hand space), fingers curl up around the tube. Pistols: left
## wrist left/below the grip panel, fingers wrap the front strap.
const FORE_WRIST_OFFSET := {
	"car15": Vector3(0.0, 0.015, -0.01),
	"mp5a5": Vector3(0.0, 0.015, -0.01),
	"mega_ak": Vector3(0.0, 0.015, -0.01),
	"mega_ar": Vector3(0.0, 0.015, -0.01),
	"short_carbine": Vector3(0.0, 0.015, -0.01),
	"service_pistol": Vector3(-0.02, 0.012, -0.01),
	"madson_d9": Vector3(-0.02, 0.012, -0.01),
	"colt_1911": Vector3(-0.02, 0.012, -0.01),
	"pump_shotgun": Vector3(0.0, 0.015, -0.01),
	"mag_shotgun": Vector3(0.0, 0.015, -0.01),
	"semi_shotgun": Vector3(0.0, 0.015, -0.01),
	"chassis_sniper": Vector3(0.0, 0.015, -0.01),
	"wood_sniper": Vector3(0.0, 0.015, -0.01),
	"battle_marksman": Vector3(0.0, 0.015, -0.01),
	"gpmg": Vector3(0.0, 0.015, -0.01),
	"bullpup_smg": Vector3(0.0, 0.015, -0.01),
	"classic_smg": Vector3(0.0, 0.015, -0.01),
	"folding_smg": Vector3(0.0, 0.015, -0.01),
}

## Whole-gun seat shift in hand space (grip contact off the wrist
## origin toward the palm). Tuned on rendered frames, see
## out/tps-hold/ contact sheet.
const GRIP_SEAT_OFFSET := Vector3(0.0, 0.01, 0.02)

static func profile_id_for(gun_id: String) -> String:
	return GUN_TO_PROFILE.get(gun_id, "")

static func is_pistol(profile_id: String) -> bool:
	return profile_id == "madson_d9" or profile_id == "colt_1911" \
		or profile_id == "service_pistol"

## Full TPS hold profile for a gun_id / viewmodel id, or {} when
## unknown (caller keeps the current model — never a placeholder).
## Keys: profile_id, path, model_xf (under WeaponGripOffset),
## grip_pos, foregrip_pos (left wrist IK target), fore_contact_pos
## (measured palm contact, for contact measurement), muzzle_pos,
## hide_node, mag_node, mag_seat_tps (world-space seat direction
## is applied by the caller in grip-offset space).
static func profile_for(gun_id: String) -> Dictionary:
	var pid := profile_id_for(gun_id)
	if pid == "":
		return {}
	var path := ""
	var xf := Transform3D.IDENTITY
	var hp_gun := Vector3.ZERO
	var fore_contact := Vector3.ZERO
	var hp_tip := Vector3.ZERO
	var hide_node := ""
	var mag_node := ""
	var mag_seat := Vector3.ZERO
	var black := false
	# TPS true-scale multiplier on the FPV placement: Mega low5k
	# FPV profiles scale rifles 0.85x (stock clears ADS camera)
	# and the service pistol 1.15x; third person shows the real
	# gun, so undo fpv_scale. Others are true scale in FPV.
	var k := 1.0
	if pid == "car15":
		path = TryHardsFpvBsRig.GUN_PATH
		hp_gun = TryHardsFpvBsRig.HP_GUN
		fore_contact = TryHardsFpvBsRig.LEFT_SUPPORT_CONTACT
		hp_tip = TryHardsFpvBsRig.HP_TIP
	else:
		var prof := TryHardsFpvBsRig.weapon_profile(pid)
		if prof.is_empty():
			return {}
		path = prof["path"]
		xf = prof["xf"]
		hp_gun = prof["hp_gun"]
		fore_contact = prof["contact_left_support"]
		hp_tip = prof["hp_tip"]
		hide_node = prof["hide_node"]
		mag_node = prof["mag_node"]
		mag_seat = prof["mag_seat"]
		black = bool(prof.get("black", false))
		var fpv_scale := float(prof.get("fpv_scale", 1.0))
		if fpv_scale > 0.0:
			k = 1.0 / fpv_scale
		# Shotgun profiles carry explicit tps_scale (FPV shrink
		# undone in TPS); it wins over fpv_scale when present.
		k = float(prof.get("tps_scale", k))
	var scaled_xf := Transform3D(
		Basis(xf.basis.x * k, xf.basis.y * k, xf.basis.z * k), xf.origin * k)
	# Seat: measured grip contact -> GRIP_SEAT_OFFSET in hand space.
	var model_xf := Transform3D(MAP_BASIS, GRIP_SEAT_OFFSET) \
		* Transform3D(Basis.IDENTITY, -hp_gun * k) * scaled_xf
	return {
		"profile_id": pid,
		"path": path,
		"model_xf": model_xf,
		"grip_pos": GRIP_SEAT_OFFSET,
		"foregrip_pos": GRIP_SEAT_OFFSET + MAP_BASIS * ((fore_contact - hp_gun) * k) \
			+ FORE_WRIST_OFFSET[pid],
		"fore_contact_pos": GRIP_SEAT_OFFSET + MAP_BASIS * ((fore_contact - hp_gun) * k),
		"muzzle_pos": GRIP_SEAT_OFFSET + MAP_BASIS * ((hp_tip - hp_gun) * k),
		"hide_node": hide_node,
		"mag_node": mag_node,
		# Mag seat in grip-offset (hand) space: FPV rig-space seat
		# mapped the same way as every other point.
		"mag_seat_tps": MAP_BASIS * (mag_seat * k),
		"is_pistol": is_pistol(pid),
		"black": black,
	}

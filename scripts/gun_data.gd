## GunData — ENGINE-SPEC §4: ONE resource per gun (.tres), the single
## source of gun truth. Replaces the old three-way split
## (weapon_defs.gd dicts + WeaponResource .tres + WeaponTuning .tres):
## those classes now DERIVE their views from GunData, and combat /
## gunsmith / loadout read GunData. Adding a gun = a new .tres in
## resources/guns/ registered in GUN_PATHS (§0: no new code).
##
## Stock values are the migrated tuned numbers (AK 30/34dmg/2.3s,
## MP5 30/24/2.0s, Glock 20/22/1.6s). Fields §4 adds that the game
## did not have (burst, reserve, chambered, armor, penetration,
## recoil pattern, bloom, projectile, per-gun audio, attachment
## meshes/markers) carry own-tuning defaults; reserve_cap -1 =
## unlimited (the shipped FFA behaviour) and chambered_round false
## for the three stock guns, so migration changes no tuned number.
class_name GunData
extends Resource

enum Category { AR, SMG, LMG, SNIPER, SHOTGUN, PISTOL }
enum FireMode { AUTO, BURST, SEMI }
enum HitType { HITSCAN, PROJECTILE }
enum Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }

## Attachment slots (§4). The gunsmith's historic slot keys map:
## grip = underbarrel, ammo = magazine (kept so saves/tests hold).
const ATTACHMENT_SLOTS: Array[String] = [
	"optic", "muzzle", "barrel", "underbarrel", "magazine", "stock"]
const SLOT_KEY_MAP := {
	"underbarrel": "grip", "magazine": "ammo",
	"optic": "optic", "muzzle": "muzzle", "barrel": "barrel", "stock": "stock",
}

## Markers every gun model must carry (§4 marker contract).
const REQUIRED_MARKERS: Array[String] = [
	"Muzzle", "EjectPort", "MagBone", "Grip", "Foregrip", "Sight"]

## Gun registry: WeaponDefs.WeaponKind -> .tres. A new gun adds one
## .tres + one line here; no gameplay code changes.
const GUN_PATHS := {
	WeaponDefs.WeaponKind.AK: "res://resources/guns/ak47.tres",
	WeaponDefs.WeaponKind.MP5: "res://resources/guns/mp5.tres",
	WeaponDefs.WeaponKind.GLOCK: "res://resources/guns/glock.tres",
	WeaponDefs.WeaponKind.COLT1911: "res://resources/guns/colt1911.tres",
	WeaponDefs.WeaponKind.PUMP_SHOTGUN: "res://resources/guns/pump_shotgun.tres",
	WeaponDefs.WeaponKind.MAG_SHOTGUN: "res://resources/guns/mag_shotgun.tres",
	WeaponDefs.WeaponKind.SEMI_SHOTGUN: "res://resources/guns/semi_shotgun.tres",
	WeaponDefs.WeaponKind.CHASSIS_SNIPER: "res://resources/guns/chassis_sniper.tres",
	WeaponDefs.WeaponKind.WOOD_SNIPER: "res://resources/guns/wood_sniper.tres",
	WeaponDefs.WeaponKind.BATTLE_MARKSMAN: "res://resources/guns/battle_marksman.tres",
	WeaponDefs.WeaponKind.GPMG: "res://resources/guns/gpmg.tres",
	WeaponDefs.WeaponKind.BULLPUP_SMG: "res://resources/guns/bullpup_smg.tres",
	WeaponDefs.WeaponKind.CLASSIC_SMG: "res://resources/guns/classic_smg.tres",
	WeaponDefs.WeaponKind.FOLDING_SMG: "res://resources/guns/folding_smg.tres",
	WeaponDefs.WeaponKind.MEGA_AR: "res://resources/guns/mega_ar.tres",
	WeaponDefs.WeaponKind.SHORT_CARBINE: "res://resources/guns/short_carbine.tres",
	WeaponDefs.WeaponKind.SERVICE_PISTOL: "res://resources/guns/service_pistol.tres",
}

static func load_for_kind(kind: int) -> GunData:
	if not GUN_PATHS.has(kind):
		return null
	return load(GUN_PATHS[kind]) as GunData

static func load_path(path: String) -> GunData:
	return load(path) as GunData

@export_group("Identity")
@export var gun_id := ""
@export var display_name := ""
@export var category: Category = Category.AR
@export var rarity: Rarity = Rarity.COMMON
## World-model scene for this gun (Step 4 world models).
@export var model_scene: PackedScene
## First-person viewmodel profile id (step 1 per-weapon
## viewmodels): fpv_bs_rig builds that gun's real model with
## measured hardpoints. AK=mega_ak, MP5=mp5a5, Glock=madson_d9,
## 1911=colt_1911.
@export var viewmodel_id := "car15"
@export var icon: Texture2D

@export_group("Fire")
## Selectable modes; fire_modes[0] is the default.
@export var fire_modes: Array[FireMode] = [FireMode.AUTO]
@export var rpm := 600.0
@export var burst_count := 3
## Seconds between bursts (trigger must re-press after this + burst).
@export var burst_delay_secs := 0.25
@export var mag_size := 30
## Reserve ammo cap; -1 = unlimited (shipped FFA behaviour).
@export var reserve_cap := -1
## A round stays chambered on a tactical reload (mag+1 after reload).
@export var chambered_round := false
## Reload OneShot style: "mag" swaps the whole magazine (seat
## fraction); "belt" is the GPMG feed-cover/belt/charge sequence
## (fpv_bs_rig belt clip); "shell" feeds one shell at a time into
## a tube — ammo rises per shell, fire/swap/sprint-cancel keeps
## the shells already loaded, and an empty tube needs the cycle
## action to chamber the first.
@export var reload_style := "mag"
@export var reload_tactical_secs := 2.3
@export var reload_empty_secs := 2.9
@export var shell_reload_secs := 0.55 # per shell, shell style only
## Manual cycle after each shot: "" (self-loading), "pump" (pump
## shotgun forend rack OneShot; fire locked until it finishes).
@export var cycle_action := ""
@export var cycle_time_secs := 0.0
@export var ads_time_secs := 0.28
## Bolt-action: after every shot the bolt must cycle (lift/pull/
## push/lock OneShot) before the next round chambers. Combat locks
## fire for bolt_cycle_secs; rpm already prices the cycle in, this
## is the animation/state window. Semi/auto guns leave it false.
@export var bolt_action := false
@export var bolt_cycle_secs := 0.9
@export var swap_time_secs := 0.5
@export var sprint_out_time_secs := 0.18

@export_group("Damage")
## No silent damage default: 0 fails validate(), so a .tres that
## omits base_damage is loud instead of quietly inheriting the AK's
## old values (the AK itself states 15.0 / x1.5 in ak47.tres;
## Wave 3 2026-12-21 class-identity TTK vs 100 HP — see
## test/test_ttk_balance.gd for the bands per class).
@export var base_damage := 0.0
## Falloff table: (distance_m, multiplier) points, linear between,
## clamped outside. Migrated from the old exponential per-10m curve
## evaluated at the anchor distances.
@export var falloff_table: PackedVector2Array = PackedVector2Array([Vector2(0, 1)])
## 1.0 = no head bonus until a .tres states its multiplier. The old
## 4.0 default silently gave the AK a 136-damage one-tap headshot
## against 100 HP; every shipped gun states its own (1.35-1.6).
## Only bolt snipers one-shot heads (by design, Wave 3); every
## other single headshot stays under 60 — test_ttk_balance.gd.
@export var headshot_mult := 1.0
@export var torso_mult := 1.0
@export var limb_mult := 1.0
## Multiplier applied when the target has armor (>0).
@export var armor_mult := 0.85
## Metres of cover the shot can penetrate (0 = none).
@export var penetration_depth_m := 0.0
## Cumulative range multiplier from attachments/perks (1.0 stock).
## Carried on the data so to_stats()/from_stats() compose passes
## and the derived WeaponTuning bands can read it back — Step 3
## stretched the falloff table but lost the multiplier, so the
## gunsmith range bands never moved (flagged Step 4, fixed Step 5).
@export var range_mult := 1.0
@export var penetration_damage_mult := 0.6

@export_group("Recoil")
## Learnable deterministic pattern: degrees of aim offset ADDED per
## shot index (cumulative sum is the spray shape). Past the array
## the last entry repeats. Pitch positive = muzzle climbs.
@export var recoil_pattern_pitch_deg: PackedFloat32Array = PackedFloat32Array([0.35])
@export var recoil_pattern_yaw_deg: PackedFloat32Array = PackedFloat32Array([0.0])
## Designer-editable Curve form of the pattern (resources/recoil/):
## x = shot index, y = degrees added by that shot. When set, the
## curve is what combat samples (RecoilCurves); the arrays above
## stay as fallback + equivalence oracle (test_recoil_curves).
@export var recoil_vertical_curve: Curve
@export var recoil_horizontal_curve: Curve
## Degrees/second the accumulated offset recovers toward zero.
@export var recoil_recovery_deg_per_sec := 6.0
## Recovery rate as a curve: x = seconds spent recovering in this
## spray, y = deg/sec toward zero. Shipped guns carry a constant
## curve at recoil_recovery_deg_per_sec (no feel change); bend it
## to ease recovery in/out per gun.
@export var recoil_recovery_curve: Curve
@export var ads_recoil_mult := 0.7
## Viewmodel kick per shot (position m, rotation rad).
@export var viewmodel_kick_pos := Vector3(0, 0, 0.02)
@export var viewmodel_kick_rot := Vector3(0.05, 0.02, 0)

@export_group("Pellets")
## Pellets per shell (1 = single bullet). base_damage is PER PELLET;
## each pellet resolves its own ray in ShotPipeline.resolve_pellets.
@export var pellet_count := 1
## Pellet cone half-angle added to the state spread, hip / ADS.
@export var pellet_spread_hip_deg := 0.0
@export var pellet_spread_ads_deg := 0.0

@export_group("Spread")
@export var hip_spread_deg := 0.25
@export var ads_spread_deg := 0.075
## Extra spread while moving / airborne (added to base; migrated so
## base+penalty equals the old spread_moving / spread_airborne).
@export var movement_penalty_deg := 4.25
@export var jump_penalty_deg := 8.75
@export var crouch_spread_mult := 0.7
## Per-shot bloom added to spread, and its recovery.
@export var bloom_per_shot_deg := 0.12
@export var bloom_max_deg := 2.5
@export var bloom_recovery_deg_per_sec := 3.0

@export_group("Handling")
@export var move_speed_mult := 1.0
@export var ads_move_speed_mult := 0.55
@export var sway_amount := 1.0
@export var ads_fov := 55.0 # per-weapon ADS world FOV; .tres overrides (AK 52/MP5 55/pistols 57). Was 48 data-only: live path ignored it and used fixed 55
@export var ads_sensitivity_mult := 0.75

## ONE base pose per weapon (Patrick 2026-12-20): every FPV state
## (idle breathing, sway, bob, ADS, hip-fire, tac-sprint, recoil)
## is DERIVED from this data by WeaponPoseSystem — no per-weapon
## clips or code. Defaults reproduce the approved shared pose;
## a gun overrides data only. Base-pose reference art lands
## separately; until then defaults are the shipped pose, unchanged.
@export_group("Base pose (derived FPV)")
@export var base_pose_pos := Vector3(0.09, -0.12, -0.44)
@export var base_pose_rot := Vector3(0.06, 0.20, 0.04)
@export var ads_pose_pos := Vector3(0.0, -0.175, -0.40)
@export var ads_pose_rot := Vector3.ZERO
@export var breathing_amp_m := 0.004
@export var bob_scale := 1.0
@export var strafe_tilt_gain := 1.0
## Recoil visual decay as editable Curve data (null = shared
## default curve). Gameplay recoil pattern above stays separate:
## tuning this curve never changes accuracy.
@export var recoil_curve: Curve
@export var recoil_decay_secs := 0.35
@export var sprint_pose_offset := Vector3(0.0, -0.90, 0.0)
@export var sprint_pose_rot := Vector3(0.30, 0.0, 0.0)
@export var hip_fire_offset := Vector3(0.0, 0.0, 0.045)
@export var hip_fire_rot := Vector3(0.06, 0.0, 0.0)

@export_group("Hit type")
@export var hit_type: HitType = HitType.HITSCAN
@export var projectile_speed_mps := 650.0
## Gravity applied to a projectile, m/s^2 (drop).
@export var projectile_gravity := 9.8

@export_group("Audio")
@export var fire_near: AudioStream
@export var fire_far: AudioStream
@export var fire_pitch := 1.0
## Reload step sounds (mag out / mag in / rack); empty = shared clip.
@export var reload_steps: Array[AudioStream] = []
@export var dry_fire: AudioStream

@export_group("Attachments")
## Slots this gun accepts (subset of ATTACHMENT_SLOTS).
@export var attachment_slots: Array[String] = [
	"optic", "muzzle", "barrel", "underbarrel", "magazine", "stock"]
## BO6 gunsmith (2026-12-21): attachment-driven presentation/stealth
## state carried on the tuned copy. Stock = full flash, firing
## reveals on the minimap, nothing equipped.
@export var muzzle_flash_mult := 1.0
@export var reveal_on_fire := true
## slot -> attachment id on the tuned copy (visual mesh mounting).
@export var equipped_attachments: Dictionary = {}

func interval_secs() -> float:
	return 60.0 / maxf(rpm, 1.0)

func default_fire_mode() -> int:
	return int(fire_modes[0]) if not fire_modes.is_empty() else FireMode.SEMI

## Falloff multiplier at a distance (table, linear interp, clamped).
func falloff_mult_at(distance_m: float) -> float:
	if falloff_table.is_empty():
		return 1.0
	if distance_m <= falloff_table[0].x:
		return falloff_table[0].y
	for i in range(1, falloff_table.size()):
		var a := falloff_table[i - 1]
		var b := falloff_table[i]
		if distance_m <= b.x:
			if b.x <= a.x:
				return b.y
			return lerpf(a.y, b.y, (distance_m - a.x) / (b.x - a.x))
	return falloff_table[falloff_table.size() - 1].y

func damage_at(distance_m: float) -> float:
	return base_damage * falloff_mult_at(distance_m)

## Zone multiplier (§4; zones plug in from Step 4 hitboxes, the
## pipeline already resolves a zone parameter). Unknown = torso.
## Nine zones (Patrick 2026-12-19): factors on the gun's stated
## head/torso/limb multipliers, so shipped balance holds:
## chest = body, head = headshot, limbs taper
## outward (hand/calf cheapest). Legacy limb/torso still resolve.
func zone_mult(zone: String) -> float:
	match zone:
		"head":
			return headshot_mult
		"neck":
			return lerpf(torso_mult, headshot_mult, 0.5)
		"chest", "torso":
			return torso_mult
		"abdomen":
			return torso_mult * 0.95
		"upper_arm", "thigh", "limb":
			return limb_mult
		"lower_arm", "calf":
			return limb_mult * 0.9
		"hand":
			return limb_mult * 0.8
		_:
			return torso_mult

## Full damage: falloff x zone x armor.
func damage_for(distance_m: float, zone: String, armored: bool) -> float:
	var dmg := damage_at(distance_m) * zone_mult(zone)
	if armored:
		dmg *= armor_mult
	return dmg

## Recoil pattern offset (pitch, yaw) in degrees ADDED by shot
## `shot_index` (0-based within a spray). Deterministic: same index,
## same offset, every run, every seed — the pattern is learnable.
func recoil_offset_for_shot(shot_index: int) -> Vector2:
	return RecoilCurves.pattern_offset(recoil_vertical_curve,
		recoil_horizontal_curve, recoil_pattern_pitch_deg,
		recoil_pattern_yaw_deg, shot_index)

## Recovery rate (deg/sec) after `elapsed_secs` spent recovering
## in the current spray; flat recoil_recovery_deg_per_sec when the
## gun has no recovery curve.
func recoil_recovery_rate_at(elapsed_secs: float = 0.0) -> float:
	return RecoilCurves.recovery_rate(recoil_recovery_curve,
		recoil_recovery_deg_per_sec, elapsed_secs)

## Spread (degrees, cone half-angle) for a shot state. Bloom is the
## caller's accumulated per-shot bloom, passed in.
func spread_deg(ads: bool, moving: bool, airborne: bool, crouched: bool, bloom_deg: float) -> float:
	var s := ads_spread_deg if ads else hip_spread_deg
	if moving:
		s += movement_penalty_deg
	if airborne:
		s += jump_penalty_deg
	if crouched:
		s *= crouch_spread_mult
	return s + bloom_deg

## Flat stat dictionary — the form AttachmentDefs/PerkDefs compose
## over (same keys WeaponTuning used, so gunsmith math is unchanged).
func to_stats() -> Dictionary:
	return {
		"damage": base_damage,
		"damage_mid": damage_at(25.0),
		"damage_far": damage_at(45.0),
		"range": range_mult,
		"fire_rate": interval_secs(),
		"mag_size": float(mag_size),
		"reload_time": reload_tactical_secs,
		"ads_time": ads_time_secs,
		"sprint_to_fire": sprint_out_time_secs,
		"spread_hip": hip_spread_deg,
		"spread_ads": ads_spread_deg,
		"recoil_vertical": viewmodel_kick_rot.x,
		"recoil_horizontal": viewmodel_kick_rot.y,
		"bullet_velocity": projectile_speed_mps,
		"move_speed": move_speed_mult,
		"ads_fov": ads_fov,
		"sway": sway_amount,
		"muzzle_flash": muzzle_flash_mult,
	}

## A copy with composed flat stats applied. "range" stretches the
## falloff table distances; "damage" scales base damage (falloff
## multipliers unchanged, so every band scales together).
static func from_stats(base: GunData, stats: Dictionary) -> GunData:
	var g := base.duplicate() as GunData
	g.base_damage = float(stats.get("damage", base.base_damage))
	var total_range_mult: float = float(stats.get("range", base.range_mult))
	var stretch: float = total_range_mult / base.range_mult if base.range_mult > 0.0 else 1.0
	if not is_equal_approx(stretch, 1.0):
		var table := PackedVector2Array()
		for pt in base.falloff_table:
			table.append(Vector2(pt.x * stretch, pt.y))
		g.falloff_table = table
	g.range_mult = total_range_mult
	var interval: float = float(stats.get("fire_rate", base.interval_secs()))
	if interval > 0.0:
		g.rpm = 60.0 / interval
	g.mag_size = maxi(1, int(round(float(stats.get("mag_size", float(base.mag_size))))))
	var reload_mult := 1.0
	if base.reload_tactical_secs > 0.0:
		reload_mult = float(stats.get("reload_time", base.reload_tactical_secs)) / base.reload_tactical_secs
	g.reload_tactical_secs = base.reload_tactical_secs * reload_mult
	g.reload_empty_secs = base.reload_empty_secs * reload_mult
	g.ads_time_secs = float(stats.get("ads_time", base.ads_time_secs))
	g.sprint_out_time_secs = float(stats.get("sprint_to_fire", base.sprint_out_time_secs))
	g.hip_spread_deg = float(stats.get("spread_hip", base.hip_spread_deg))
	g.ads_spread_deg = float(stats.get("spread_ads", base.ads_spread_deg))
	g.viewmodel_kick_rot = Vector3(
		float(stats.get("recoil_vertical", base.viewmodel_kick_rot.x)),
		float(stats.get("recoil_horizontal", base.viewmodel_kick_rot.y)),
		base.viewmodel_kick_rot.z)
	# Recoil pattern scales with the kick modifiers so attachments
	# that tame kick also tame the spray shape. Curves scale with
	# their axis the same way; scaled_curve always duplicates, so
	# the tuned copy never shares (or mutates) the stock curve.
	if base.viewmodel_kick_rot.x > 0.0:
		var pm: float = g.viewmodel_kick_rot.x / base.viewmodel_kick_rot.x
		var pitch := PackedFloat32Array()
		for v in base.recoil_pattern_pitch_deg:
			pitch.append(v * pm)
		g.recoil_pattern_pitch_deg = pitch
		g.recoil_vertical_curve = RecoilCurves.scaled_curve(
			base.recoil_vertical_curve, pm)
	elif base.recoil_vertical_curve != null:
		g.recoil_vertical_curve = base.recoil_vertical_curve.duplicate()
	if base.viewmodel_kick_rot.y > 0.0:
		var ym: float = g.viewmodel_kick_rot.y / base.viewmodel_kick_rot.y
		var yaw := PackedFloat32Array()
		for v in base.recoil_pattern_yaw_deg:
			yaw.append(v * ym)
		g.recoil_pattern_yaw_deg = yaw
		g.recoil_horizontal_curve = RecoilCurves.scaled_curve(
			base.recoil_horizontal_curve, ym)
	elif base.recoil_horizontal_curve != null:
		g.recoil_horizontal_curve = base.recoil_horizontal_curve.duplicate()
	if base.recoil_recovery_curve != null:
		g.recoil_recovery_curve = base.recoil_recovery_curve.duplicate()
	g.projectile_speed_mps = float(stats.get("bullet_velocity", base.projectile_speed_mps))
	g.move_speed_mult = float(stats.get("move_speed", base.move_speed_mult))
	# Optic zoom: ads_fov is the ADS world FOV the viewmodel already
	# feeds the camera; clamp so a 4x on a bolt gun stays usable.
	g.ads_fov = clampf(float(stats.get("ads_fov", base.ads_fov)), 10.0, 75.0)
	g.sway_amount = maxf(float(stats.get("sway", base.sway_amount)), 0.05)
	g.muzzle_flash_mult = clampf(float(stats.get("muzzle_flash", base.muzzle_flash_mult)), 0.05, 1.5)
	g.reveal_on_fire = base.reveal_on_fire
	g.equipped_attachments = base.equipped_attachments.duplicate()
	return g

## A copy with attachments applied (multiplicative, capped).
func with_attachments(attachments: Array) -> GunData:
	var g := GunData.from_stats(self, AttachmentDefs.compose(to_stats(), attachments))
	var flags := AttachmentDefs.flags_for(attachments)
	g.reveal_on_fire = not bool(flags.get("suppresses_reveal", false))
	g.equipped_attachments = {}
	for att in attachments:
		if att is Dictionary:
			var att_id := String((att as Dictionary).get("id", "none"))
			var slot := AttachmentDefs.slot_of(att_id)
			if slot != "":
				g.equipped_attachments[slot] = att_id
	return g

## A copy with perks applied on top.
func with_perks(perk_ids: Array) -> GunData:
	return GunData.from_stats(self, PerkDefs.compose(to_stats(), perk_ids))

## Schema validation: returns error strings, empty = valid.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if gun_id.is_empty():
		errors.append("gun_id empty")
	if display_name.is_empty():
		errors.append("display_name empty")
	if fire_modes.is_empty():
		errors.append("no fire modes")
	if rpm <= 0.0:
		errors.append("rpm <= 0")
	if mag_size <= 0:
		errors.append("mag_size <= 0")
	if pellet_count < 1:
		errors.append("pellet_count < 1")
	if reload_style not in ["mag", "shell", "belt"]:
		errors.append("unknown reload_style: " + reload_style)
	if reload_style == "shell" and shell_reload_secs <= 0.0:
		errors.append("shell_reload_secs <= 0")
	if cycle_action not in ["", "pump"]:
		errors.append("unknown cycle_action: " + cycle_action)
	if cycle_action != "" and cycle_time_secs <= 0.0:
		errors.append("cycle_time_secs <= 0")
	if reload_tactical_secs <= 0.0 or reload_empty_secs <= 0.0:
		errors.append("reload time <= 0")
	if base_damage <= 0.0:
		errors.append("base_damage <= 0")
	if headshot_mult < 1.0:
		errors.append("headshot_mult < 1")
	if falloff_table.is_empty():
		errors.append("falloff table empty")
	else:
		for i in range(1, falloff_table.size()):
			if falloff_table[i].x <= falloff_table[i - 1].x:
				errors.append("falloff table distances not increasing")
				break
	if recoil_pattern_pitch_deg.is_empty() and recoil_vertical_curve == null:
		errors.append("recoil pattern empty")
	if recoil_pattern_yaw_deg.is_empty() and recoil_horizontal_curve == null:
		errors.append("recoil pattern empty")
	errors.append_array(RecoilCurves.validate_curve(
		recoil_vertical_curve, "recoil vertical"))
	errors.append_array(RecoilCurves.validate_curve(
		recoil_horizontal_curve, "recoil horizontal"))
	errors.append_array(RecoilCurves.validate_curve(
		recoil_recovery_curve, "recoil recovery", true))
	for slot in attachment_slots:
		if not ATTACHMENT_SLOTS.has(slot):
			errors.append("unknown attachment slot: " + slot)
	if hit_type == HitType.PROJECTILE and projectile_speed_mps <= 0.0:
		errors.append("projectile speed <= 0")
	return errors

## Marker contract (§4): which REQUIRED_MARKERS a model root lacks.
static func missing_markers(model_root: Node) -> Array[String]:
	var missing: Array[String] = []
	if model_root == null:
		return REQUIRED_MARKERS.duplicate()
	for marker in REQUIRED_MARKERS:
		if model_root.find_child(marker, true, false) == null:
			missing.append(marker)
	return missing

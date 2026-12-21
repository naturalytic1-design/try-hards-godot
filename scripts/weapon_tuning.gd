## WeaponTuning — gunsmith tuning view, DERIVED from GunData
## (ENGINE-SPEC §4 Step 3). The .tres files in resources/tuning/ are
## retired; from_weapon_defs()/from_gun_data() build this view from
## resources/guns/*.tres. Attachment/perk composition still runs
## over to_stats(), and GunData.from_stats() applies the result.
##
## The field SHAPE follows the CODM playbook (Skill §5: damage bands,
## range bands, head/limb multipliers, fire rate, ADS time,
## sprint-to-fire, hip/ADS spread, recoil, bullet velocity). The NUMBERS
## are Try Hards' own: the stock values come from our own
## scripts/weapon_defs.gd (the Unity port) and resources/weapons/*.tres,
## and the fields WeaponDefs does not have (ADS time, sprint-to-fire,
## bullet velocity, limb multiplier) are our own tuning choices, not
## copied from CODM or any other game. See SOURCES.md (Gunsmith stream).
##
## Stock parity: WeaponTuning.from_weapon_defs(kind) builds the tuning
## for the AK / MP5 / Glock from WeaponDefs, so the three launch weapons
## plug into this Resource without changing their effective stats.
## Damage bands are a stepwise approximation of WeaponDefs' exponential
## falloff: the close/mid/far band damages are WeaponDefs.damage_at()
## evaluated at 0 m / 25 m / 45 m, so the band anchors match exactly and
## the steps between them are the documented approximation.
##
## Attachment/perk math lives in AttachmentDefs / PerkDefs and is applied
## through with_attachments() / with_perks(): modifiers multiply, and the
## total multiplier per stat is clamped to the caps in AttachmentDefs,
## so stacking can never push a stat past a sane bound.
class_name WeaponTuning
extends Resource

@export_group("Identity")
@export var weapon_name := ""
@export var weapon_id := 0

@export_group("Damage")
## Damage inside range_close_m.
@export var damage_close := 10.0
## Damage between range_close_m and range_far_m.
@export var damage_mid := 9.6
## Damage beyond range_far_m.
@export var damage_far := 9.1
@export var range_close_m := 15.0
@export var range_far_m := 35.0
@export var head_mult := 2.0
## Limb (arm/leg) multiplier. 1.0 at launch: limbs take body damage,
## only the head is a bonus. A tuning choice, not a measured value.
@export var limb_mult := 1.0

@export_group("Fire")
## Seconds between shots (WeaponDefs interval_secs).
@export var fire_rate := 0.10
@export var automatic := true
@export var mag_size := 30
@export var reload_secs := 2.3
@export var draw_secs := 0.5

@export_group("Handling")
## Seconds to raise the weapon into ADS. Own tuning (WeaponDefs has no
## ADS time; player_combat/viewmodel read it from here after plug-in).
@export var ads_time_secs := 0.28
## Seconds from sprint until the weapon can fire. Own tuning.
@export var sprint_to_fire_secs := 0.18
@export var hip_spread_deg := 0.25
## ADS spread. Stock = hip * 0.3, matching player_combat's ADS spread
## multiplier (spread *= 0.3 while ADS).
@export var ads_spread_deg := 0.075
## Per-shot camera kick, radians. Mirrors WeaponResource.recoil
## (pitch, yaw); roll is 0 for all three launch weapons.
@export var recoil_vertical := 0.05
@export var recoil_horizontal := 0.02
## Muzzle velocity in m/s. Own tuning (close range is hitscan; beyond a
## velocity-dependent distance travel time applies — playbook §5).
@export var bullet_velocity_mps := 650.0
## Move-speed multiplier from attachments + perks (lightweight 1.06,
## heavy barrel 0.97, ...). 1.0 = stock speed. Carried on the tuning
## (not in to_stats only) so the movement code can read it from the
## same tuning combat reads; 1.0 keeps stock behaviour exactly.
@export var move_speed_mult := 1.0
## BO6 gunsmith stats (2026-12-21): optic zoom FOV, sway, flash.
@export var ads_fov := 55.0
@export var sway_amount := 1.0
@export var muzzle_flash_mult := 1.0

## Build the stock tuning for a weapon kind from its GunData
## (ENGINE-SPEC §4 Step 3: GunData is the source; this is a derived
## gunsmith view). Damage bands are GunData.damage_at at 0/25/45 m.
static func from_weapon_defs(kind: int) -> WeaponTuning:
	var gun := GunData.load_for_kind(kind)
	if gun == null:
		gun = GunData.load_for_kind(WeaponDefs.WeaponKind.AK)
	return from_gun_data(gun, kind)

static func from_gun_data(gun: GunData, kind: int = 0) -> WeaponTuning:
	var t := WeaponTuning.new()
	t.weapon_name = gun.display_name
	t.weapon_id = kind
	# Band anchors scale with the gun's range multiplier: the
	# bands move with range, band damage scales with damage
	# (hollow-point +8% damage / -10% range reads +8% in every
	# band, boundaries at 13.5/31.5 m — the gunsmith contract).
	t.damage_close = gun.damage_at(0.0)
	t.damage_mid = gun.damage_at(25.0 * gun.range_mult)
	t.damage_far = gun.damage_at(45.0 * gun.range_mult)
	t.range_close_m = 15.0 * gun.range_mult
	t.range_far_m = 35.0 * gun.range_mult
	t.head_mult = gun.headshot_mult
	t.limb_mult = gun.limb_mult
	t.fire_rate = gun.interval_secs()
	t.automatic = gun.default_fire_mode() == GunData.FireMode.AUTO
	t.mag_size = gun.mag_size
	t.reload_secs = gun.reload_tactical_secs
	t.draw_secs = gun.swap_time_secs
	t.hip_spread_deg = gun.hip_spread_deg
	t.ads_spread_deg = gun.ads_spread_deg
	t.ads_time_secs = gun.ads_time_secs
	t.sprint_to_fire_secs = gun.sprint_out_time_secs
	t.recoil_vertical = gun.viewmodel_kick_rot.x
	t.recoil_horizontal = gun.viewmodel_kick_rot.y
	t.bullet_velocity_mps = gun.projectile_speed_mps
	t.move_speed_mult = gun.move_speed_mult
	t.ads_fov = gun.ads_fov
	t.sway_amount = gun.sway_amount
	t.muzzle_flash_mult = gun.muzzle_flash_mult
	return t

## Banded damage at a distance, before hit-zone multipliers.
func damage_at(distance_m: float) -> float:
	if distance_m <= range_close_m:
		return damage_close
	if distance_m <= range_far_m:
		return damage_mid
	return damage_far

## Damage at a distance for a hit zone: "head", "limb", anything else
## is body damage.
func damage_for(distance_m: float, zone: String) -> float:
	var dmg := damage_at(distance_m)
	match zone:
		"head":
			return dmg * head_mult
		"limb":
			return dmg * limb_mult
	return dmg

## Fire rate in rounds per minute (display only).
func rpm() -> float:
	if fire_rate <= 0.0:
		return 0.0
	return 60.0 / fire_rate

## The tuning as a flat stat dictionary, the form AttachmentDefs and
## PerkDefs compose over. Keys are the stat names both defs use.
func to_stats() -> Dictionary:
	return {
		"damage": damage_close,
		"damage_mid": damage_mid,
		"damage_far": damage_far,
		"range": 1.0,
		"fire_rate": fire_rate,
		"mag_size": float(mag_size),
		"reload_time": reload_secs,
		"ads_time": ads_time_secs,
		"sprint_to_fire": sprint_to_fire_secs,
		"spread_hip": hip_spread_deg,
		"spread_ads": ads_spread_deg,
		"recoil_vertical": recoil_vertical,
		"recoil_horizontal": recoil_horizontal,
		"bullet_velocity": bullet_velocity_mps,
		# Current multiplier, not a hardcoded 1.0: with_perks() runs
		# after with_attachments() on the same tuning, so a hardcoded
		# 1.0 here would silently drop the attachments' speed mods.
		"move_speed": move_speed_mult,
		"ads_fov": ads_fov,
		"sway": sway_amount,
		"muzzle_flash": muzzle_flash_mult,
	}

## A copy of this tuning with flat stats applied back onto the fields.
## "range" is a multiplier on both band boundaries; "damage" scales all
## three band damages; "move_speed" lands on move_speed_mult (movement
## reads it from here — it has no other field on this Resource).
static func from_stats(base: WeaponTuning, stats: Dictionary) -> WeaponTuning:
	var t := base.duplicate() as WeaponTuning
	var dmg_mult: float = float(stats.get("damage", base.damage_close)) / base.damage_close if base.damage_close > 0.0 else 1.0
	t.damage_close = float(stats.get("damage", base.damage_close))
	t.damage_mid = base.damage_mid * dmg_mult
	t.damage_far = base.damage_far * dmg_mult
	# The compose step multiplies the CURRENT move_speed_mult (which
	# already holds the attachment pass), so this assignment must use
	# the composed value, not re-derive it from the base.
	t.move_speed_mult = float(stats.get("move_speed", base.move_speed_mult))
	var range_mult: float = float(stats.get("range", 1.0))
	t.range_close_m = base.range_close_m * range_mult
	t.range_far_m = base.range_far_m * range_mult
	t.fire_rate = float(stats.get("fire_rate", base.fire_rate))
	t.mag_size = maxi(1, int(round(float(stats.get("mag_size", float(base.mag_size))))))
	t.reload_secs = float(stats.get("reload_time", base.reload_secs))
	t.ads_time_secs = float(stats.get("ads_time", base.ads_time_secs))
	t.sprint_to_fire_secs = float(stats.get("sprint_to_fire", base.sprint_to_fire_secs))
	t.hip_spread_deg = float(stats.get("spread_hip", base.hip_spread_deg))
	t.ads_spread_deg = float(stats.get("spread_ads", base.ads_spread_deg))
	t.recoil_vertical = float(stats.get("recoil_vertical", base.recoil_vertical))
	t.recoil_horizontal = float(stats.get("recoil_horizontal", base.recoil_horizontal))
	t.bullet_velocity_mps = float(stats.get("bullet_velocity", base.bullet_velocity_mps))
	t.ads_fov = float(stats.get("ads_fov", base.ads_fov))
	t.sway_amount = float(stats.get("sway", base.sway_amount))
	t.muzzle_flash_mult = float(stats.get("muzzle_flash", base.muzzle_flash_mult))
	return t

## A new tuning with the given attachments applied (multiplicative,
## capped — see AttachmentDefs). The base tuning is not modified.
func with_attachments(attachments: Array) -> WeaponTuning:
	var stats := AttachmentDefs.compose(to_stats(), attachments)
	return WeaponTuning.from_stats(self, stats)

## A new tuning with the given perks applied on top of the current
## tuning (attachments first, then perks — same compose rule).
func with_perks(perk_ids: Array) -> WeaponTuning:
	var stats := PerkDefs.compose(to_stats(), perk_ids)
	return WeaponTuning.from_stats(self, stats)

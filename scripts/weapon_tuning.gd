## WeaponTuning — data-driven per-weapon tuning as a Resource.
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
@export var damage_close := 34.0
## Damage between range_close_m and range_far_m.
@export var damage_mid := 30.0
## Damage beyond range_far_m.
@export var damage_far := 27.0
@export var range_close_m := 15.0
@export var range_far_m := 35.0
@export var head_mult := 4.0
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

## Per-weapon fields WeaponDefs does not have. Own tuning, chosen for
## feel against the weapon's role (rifle slow/steady, SMG fast,
## pistol fastest to aim). Indexed by WeaponDefs.WeaponKind.
const _EXTRA := {
	WeaponDefs.WeaponKind.AK: {
		"ads_time_secs": 0.28, "sprint_to_fire_secs": 0.18,
		"recoil_vertical": 0.05, "recoil_horizontal": 0.02,
		"bullet_velocity_mps": 650.0,
	},
	WeaponDefs.WeaponKind.MP5: {
		"ads_time_secs": 0.24, "sprint_to_fire_secs": 0.15,
		"recoil_vertical": 0.035, "recoil_horizontal": 0.015,
		"bullet_velocity_mps": 420.0,
	},
	WeaponDefs.WeaponKind.GLOCK: {
		"ads_time_secs": 0.20, "sprint_to_fire_secs": 0.12,
		"recoil_vertical": 0.025, "recoil_horizontal": 0.01,
		"bullet_velocity_mps": 360.0,
	},
}

## Build the stock tuning for a weapon kind from WeaponDefs.
## Every field WeaponDefs owns matches it exactly; the rest come from
## _EXTRA (own tuning) or are derived from the def (ADS spread).
static func from_weapon_defs(kind: int) -> WeaponTuning:
	var def: Dictionary = WeaponDefs.for_kind(kind)
	var t := WeaponTuning.new()
	t.weapon_name = String(def["name"])
	t.weapon_id = kind
	t.damage_close = float(def["damage"])
	# Band anchors: the exponential falloff evaluated at 25 m / 45 m.
	t.damage_mid = WeaponDefs.damage_at(def, 25.0)
	t.damage_far = WeaponDefs.damage_at(def, 45.0)
	t.head_mult = float(def["head_mult"])
	t.fire_rate = float(def["interval_secs"])
	t.automatic = bool(def["automatic"])
	t.mag_size = int(def["mag"])
	t.reload_secs = float(def["reload_secs"])
	t.draw_secs = float(def["draw_secs"])
	t.hip_spread_deg = float(def["spread_stand"])
	t.ads_spread_deg = t.hip_spread_deg * 0.3
	var extra: Dictionary = _EXTRA.get(kind, _EXTRA[WeaponDefs.WeaponKind.AK])
	t.ads_time_secs = float(extra["ads_time_secs"])
	t.sprint_to_fire_secs = float(extra["sprint_to_fire_secs"])
	t.recoil_vertical = float(extra["recoil_vertical"])
	t.recoil_horizontal = float(extra["recoil_horizontal"])
	t.bullet_velocity_mps = float(extra["bullet_velocity_mps"])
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

## WeaponDefs — legacy kind enum + stat-dict view, DERIVED from
## GunData (ENGINE-SPEC §4 Step 3). The dicts are no longer a data
## source: for_kind() builds them from resources/guns/*.tres, so
## existing callers (HUD name, match controller, tests) keep working
## while GunData is the single source of truth.
class_name WeaponDefs
extends RefCounted

## Appended only, so saved kind ints never shift (COLT1911=5).
## Mega wiring 2026-12-21 merge order: shotguns 6-8, snipers/
## marksman 9-11, LMG/SMG 12-15, AR/pistol bases 16-18. The AK
## kind itself is the mega-ak class base (ak47.tres -> mega_ak);
## AK74U external rig is empty-rig fallback only, grip untouched.
enum WeaponKind { AK, MP5, GLOCK, KNIFE, GRENADE, COLT1911,
	PUMP_SHOTGUN, MAG_SHOTGUN, SEMI_SHOTGUN,
	CHASSIS_SNIPER, WOOD_SNIPER, BATTLE_MARKSMAN,
	GPMG, BULLPUP_SMG, CLASSIC_SMG, FOLDING_SMG,
	MEGA_AR, SHORT_CARBINE, SERVICE_PISTOL }

static var _cache: Dictionary = {}

static func for_kind(kind: int) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	var gun := GunData.load_for_kind(kind)
	if gun == null:
		gun = GunData.load_for_kind(WeaponKind.AK)
	var d := dict_for_gun(gun)
	_cache[kind] = d
	return d

## The legacy stat dictionary for a GunData (tuned or stock).
static func dict_for_gun(gun: GunData) -> Dictionary:
	return {
		"name": gun.display_name,
		"interval_secs": gun.interval_secs(),
		"automatic": gun.default_fire_mode() == GunData.FireMode.AUTO,
		"mag": gun.mag_size,
		"reload_secs": gun.reload_tactical_secs,
		"reload_empty_secs": gun.reload_empty_secs,
		"draw_secs": gun.swap_time_secs,
		"damage": gun.base_damage,
		"head_mult": gun.headshot_mult,
		"spread_stand": gun.hip_spread_deg,
		"spread_moving": gun.hip_spread_deg + gun.movement_penalty_deg,
		"spread_airborne": gun.hip_spread_deg + gun.jump_penalty_deg,
		"crouch_mult": gun.crouch_spread_mult,
		"falloff_table": gun.falloff_table,
		"pellet_count": gun.pellet_count,
	}

## Damage at a distance from a legacy dict: base x falloff table
## (same math as GunData.damage_at).
static func damage_at(def: Dictionary, distance_m: float) -> float:
	var base: float = float(def.get("damage", 0.0))
	var table: PackedVector2Array = def.get("falloff_table", PackedVector2Array())
	if table.is_empty():
		return base
	if distance_m <= table[0].x:
		return base * table[0].y
	for i in range(1, table.size()):
		if distance_m <= table[i].x:
			var a := table[i - 1]
			var b := table[i]
			return base * lerpf(a.y, b.y, (distance_m - a.x) / maxf(b.x - a.x, 0.001))
	return base * table[table.size() - 1].y

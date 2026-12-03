## WeaponDefs — port of Unity Assets/Scripts/Player/WeaponDefs.cs
## (AK, MP5, Glock + knife/grenade). Spray patterns are recoil-kick curves
## in the build phase; the numbers below are the authoritative stats.
class_name WeaponDefs
extends RefCounted

enum WeaponKind { AK, MP5, GLOCK, KNIFE, GRENADE }

const AK := {
	"name": "AK", "interval_secs": 0.10, "automatic": true, "mag": 30,
	"reload_secs": 2.3, "draw_secs": 0.5, "damage": 34.0, "head_mult": 4.0,
	"falloff_per_10m": 0.98, "spread_stand": 0.25, "spread_moving": 4.5,
	"spread_airborne": 9.0, "crouch_mult": 0.7,
}
const MP5 := {
	"name": "MP5", "interval_secs": 0.075, "automatic": true, "mag": 30,
	"reload_secs": 2.0, "draw_secs": 0.4, "damage": 24.0, "head_mult": 3.0,
	"falloff_per_10m": 0.85, "spread_stand": 0.45, "spread_moving": 1.8,
	"spread_airborne": 6.0, "crouch_mult": 0.75,
}
const GLOCK := {
	"name": "Glock", "interval_secs": 0.13, "automatic": false, "mag": 20,
	"reload_secs": 1.6, "draw_secs": 0.3, "damage": 22.0, "head_mult": 3.2,
	"falloff_per_10m": 0.88, "spread_stand": 0.45, "spread_moving": 1.8,
	"spread_airborne": 6.0, "crouch_mult": 0.75,
}

static func for_kind(kind: int) -> Dictionary:
	match kind:
		WeaponKind.AK:
			return AK
		WeaponKind.MP5:
			return MP5
		WeaponKind.GLOCK:
			return GLOCK
		_:
			return AK

## Damage at a distance, before walls: linear falloff per 10 m.
static func damage_at(def: Dictionary, distance_m: float) -> float:
	return def["damage"] * pow(def["falloff_per_10m"], distance_m / 10.0)

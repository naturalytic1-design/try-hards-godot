## PerkDefs — the perk list as data, same pattern as AttachmentDefs.
##
## The SHAPE (small perk list, each with a clear effect) follows the
## CODM playbook's perk idea (§6: Lightweight-style perks trade move
## speed in percent terms; §11: Toughness-style flinch resistance).
## The NUMBERS and effects are Try Hards' own tuning — NOT copied from
## CODM or any other game (see SOURCES.md, Gunsmith stream). No CODM
## perk value was used as a source here.
##
## Each perk is a Dictionary:
##   { "id", "name", "desc", "mods": { stat: multiplier, ... },
##     "flags": { gameplay flag: value, ... } }
## "mods" compose over weapon stats exactly like attachments
## (multiplicative, capped by AttachmentDefs.CAPS). "flags" are
## non-stat gameplay effects (e.g. less flinch, ammo on kill) carried
## as data for the plug-in step — the combat code reads them when it
## applies perks; this stream only defines and validates them.
## A loadout holds at most MAX_PERKS perks (Loadout enforces it).
class_name PerkDefs
extends RefCounted

const MAX_PERKS := 2

const PERKS := [
	{"id": "lightweight", "name": "LIGHTWEIGHT",
		"desc": "Move 6% faster; aim a touch quicker.",
		"mods": {"move_speed": 1.06, "ads_time": 0.97}, "flags": {}},
	{"id": "sleight_of_hand", "name": "SLEIGHT OF HAND",
		"desc": "Reload 15% faster.",
		"mods": {"reload_time": 0.85}, "flags": {}},
	{"id": "quickdraw", "name": "QUICKDRAW",
		"desc": "Aim down sights and fire out of sprint 10% faster.",
		"mods": {"ads_time": 0.90, "sprint_to_fire": 0.90}, "flags": {}},
	{"id": "steady_aim", "name": "STEADY AIM",
		"desc": "15% tighter hipfire; a touch less sideways drift.",
		"mods": {"spread_hip": 0.85, "recoil_horizontal": 0.95}, "flags": {}},
	{"id": "toughness", "name": "TOUGHNESS",
		"desc": "40% less aim flinch when you are hit.",
		"mods": {}, "flags": {"flinch_mult": 0.60}},
	{"id": "scavenger", "name": "SCAVENGER",
		"desc": "Refill reserve ammo on every kill.",
		"mods": {}, "flags": {"ammo_on_kill": true}},
]

## One perk by id. Unknown id -> {} (empty = no perk).
static func by_id(perk_id: String) -> Dictionary:
	for perk in PERKS:
		if String(perk["id"]) == perk_id:
			return perk
	return {}

## Is this a real perk id?
static func is_valid(perk_id: String) -> bool:
	return not by_id(perk_id).is_empty()

## All perk ids, in display order.
static func all_ids() -> Array[String]:
	var ids: Array[String] = []
	for perk in PERKS:
		ids.append(String(perk["id"]))
	return ids

## Compose perk stat modifiers over base stats — the same rule as
## attachments (multiplicative, capped by AttachmentDefs.CAPS).
## Flags are NOT stats and are left out; use flags_for() for them.
static func compose(base_stats: Dictionary, perk_ids: Array) -> Dictionary:
	var perks: Array = []
	for pid in perk_ids:
		var perk := by_id(String(pid))
		if not perk.is_empty():
			perks.append(perk)
	return AttachmentDefs.compose(base_stats, perks)

## The merged gameplay flags for a perk list (later perks win on a
## clash). E.g. {"flinch_mult": 0.6} or {"ammo_on_kill": true}.
static func flags_for(perk_ids: Array) -> Dictionary:
	var out := {}
	for pid in perk_ids:
		var perk := by_id(String(pid))
		if perk.is_empty():
			continue
		for key in (perk.get("flags", {}) as Dictionary):
			out[key] = (perk["flags"] as Dictionary)[key]
	return out

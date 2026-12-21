## AttachmentDefs — per-weapon attachments as data.
##
## The SHAPE follows the CODM playbook (§5: attachments trade
## spread / recoil / range / ADS time in percent terms; §12: the
## gunsmith is a data table, not per-weapon code). The NUMBERS are Try
## Hards' own tuning — chosen for this game, NOT copied from CODM or
## any other game (CODM's exact attachment values were never a source
## here; see SOURCES.md, Gunsmith stream).
##
## Slots (§4: optic/muzzle/barrel/underbarrel/magazine/stock; the
## historic keys grip=underbarrel, ammo=magazine are kept so saves
## and tests hold). One attachment per slot
## per weapon. Each attachment is a Dictionary:
##   { "id", "name", "desc", "mods": { stat: multiplier, ... } }
## Mods multiply the base stat: 0.90 = −10%, 1.10 = +10%. A key ending
## in "_add" is additive instead (mag_size_add: +10 rounds).
##
## COMPOSITION RULE (documented, tested): multiple attachments stack
## MULTIPLICATIVELY — two −10% recoil attachments give 0.9 × 0.9 =
## 0.81×, never 0.80×. After composing, the total multiplier for each
## stat is clamped to CAPS, so no stack can push a stat past a sane
## bound no matter how many attachments combine. Additive mods apply
## after the multiplier, then the result is clamped to the same caps
## where a cap exists for the stat.
class_name AttachmentDefs
extends RefCounted

const SLOT_MUZZLE := "muzzle"
const SLOT_BARREL := "barrel"
const SLOT_OPTIC := "optic"
const SLOT_STOCK := "stock"
const SLOT_GRIP := "grip"
const SLOT_AMMO := "ammo"
const SLOT_LASER := "laser"
const SLOTS: Array[String] = [SLOT_OPTIC, SLOT_MUZZLE, SLOT_BARREL, SLOT_GRIP, SLOT_LASER, SLOT_AMMO, SLOT_STOCK]

## Total-multiplier clamp per stat: [min, max]. A stat with no entry
## here is unclamped (only used for stats the game actually tunes).
const CAPS := {
	"damage": [0.85, 1.25],
	"recoil_vertical": [0.50, 1.50],
	"recoil_horizontal": [0.50, 1.50],
	"range": [0.70, 1.40],
	"ads_time": [0.65, 1.60],
	"spread_hip": [0.50, 1.80],
	"spread_ads": [0.50, 1.80],
	"sprint_to_fire": [0.70, 1.50],
	"reload_time": [0.70, 1.40],
	"mag_size": [0.50, 2.00],
	"bullet_velocity": [0.80, 1.30],
	"move_speed": [0.90, 1.15],
	"fire_rate": [0.85, 1.20],
	"ads_fov": [0.22, 1.05],
	"sway": [0.40, 1.80],
	"muzzle_flash": [0.15, 1.30],
}

## The "none" attachment every slot starts with: no modifiers.
const NONE := {"id": "none", "name": "NONE", "desc": "No attachment.", "mods": {}}

const ATTACHMENTS := {
	SLOT_MUZZLE: [
		NONE,
		{"id": "suppressor", "name": "SUPPRESSOR",
			"desc": "No minimap reveal, flash cut; slower to aim, shorter reach.",
			"flags": {"suppresses_reveal": true},
			"mods": {"recoil_vertical": 0.92, "recoil_horizontal": 0.95, "ads_time": 1.08, "range": 0.95, "bullet_velocity": 0.95, "muzzle_flash": 0.25}},
		{"id": "compensator", "name": "COMPENSATOR",
			"desc": "Ports gas up; far less climb, more sideways drift.",
			"mods": {"recoil_vertical": 0.80, "recoil_horizontal": 1.10, "spread_hip": 1.04}},
		{"id": "muzzle_brake", "name": "MUZZLE BRAKE",
			"desc": "Vents gas sideways; much less climb, wider hip spread.",
			"mods": {"recoil_vertical": 0.85, "recoil_horizontal": 1.05, "spread_hip": 1.05}},
		{"id": "flash_hider", "name": "FLASH HIDER",
			"desc": "Hides the flash; slightly steadier ADS.",
			"mods": {"spread_ads": 0.97, "recoil_horizontal": 0.97, "muzzle_flash": 0.40}},
	],
	SLOT_BARREL: [
		NONE,
		{"id": "long_barrel", "name": "LONG BARREL",
			"desc": "Steadier, longer reach; slower to aim.",
			"mods": {"recoil_vertical": 0.90, "recoil_horizontal": 0.85, "range": 1.10, "ads_time": 1.10, "spread_ads": 1.08}},
		{"id": "short_barrel", "name": "SHORT BARREL",
			"desc": "Snappier to aim; shorter reach, more kick.",
			"mods": {"ads_time": 0.88, "sprint_to_fire": 0.90, "range": 0.88, "recoil_vertical": 1.08, "spread_hip": 1.05}},
		{"id": "heavy_barrel", "name": "HEAVY BARREL",
			"desc": "Weighted barrel eats vertical kick; heavy to carry.",
			"mods": {"recoil_vertical": 0.88, "recoil_horizontal": 0.92, "ads_time": 1.15, "move_speed": 0.97}},
	],
	SLOT_OPTIC: [
		NONE,
		{"id": "red_dot", "name": "RED DOT",
			"desc": "1.15x sight picture; steadier ADS.",
			"mods": {"spread_ads": 0.92, "ads_time": 1.03, "ads_fov": 0.87, "sway": 0.95}},
		{"id": "holographic", "name": "HOLOGRAPHIC",
			"desc": "Wide 1.3x window; steadier still, slower to raise.",
			"mods": {"spread_ads": 0.90, "ads_time": 1.06, "ads_fov": 0.77, "sway": 0.92}},
		{"id": "magnifier_2x", "name": "2X MAGNIFIER",
			"desc": "2x zoom, tight ADS grouping; slow to raise, more sway.",
			"mods": {"spread_ads": 0.85, "ads_time": 1.12, "ads_fov": 0.50, "sway": 1.15}},
		{"id": "scope_4x", "name": "4X SCOPE",
			"desc": "4x zoom for range; slowest raise, heavy sway up close.",
			"mods": {"spread_ads": 0.82, "ads_time": 1.25, "ads_fov": 0.27, "sway": 1.35, "sprint_to_fire": 1.08}},
	],
	SLOT_STOCK: [
		NONE,
		{"id": "tactical_stock", "name": "TACTICAL STOCK",
			"desc": "Braced shoulder weld; steadier sideways, quicker to fire.",
			"mods": {"recoil_horizontal": 0.90, "ads_time": 0.95, "sprint_to_fire": 0.95, "sway": 0.85}},
		{"id": "lightweight_stock", "name": "LIGHTWEIGHT STOCK",
			"desc": "Faster on the move and to aim; more vertical kick.",
			"mods": {"move_speed": 1.04, "ads_time": 0.93, "recoil_vertical": 1.05, "sway": 1.08}},
		{"id": "heavy_stock", "name": "HEAVY STOCK",
			"desc": "Anchors the gun; slowest on the move.",
			"mods": {"recoil_vertical": 0.90, "recoil_horizontal": 0.90, "move_speed": 0.96, "sway": 0.78}},
	],
	SLOT_GRIP: [
		NONE,
		{"id": "vertical_grip", "name": "VERTICAL GRIP",
			"desc": "Pulls the muzzle down; slightly slower to aim.",
			"mods": {"recoil_vertical": 0.88, "ads_time": 1.05, "sway": 0.90}},
		{"id": "angled_grip", "name": "ANGLED GRIP",
			"desc": "Controls sideways drift; quicker to aim.",
			"mods": {"recoil_horizontal": 0.88, "ads_time": 0.97, "sway": 0.94}},
		{"id": "stippled_grip", "name": "STIPPLED GRIP",
			"desc": "Faster out of sprint and to aim; a touch more drift.",
			"mods": {"sprint_to_fire": 0.90, "ads_time": 0.97, "recoil_horizontal": 1.04}},
	],
	SLOT_AMMO: [
		NONE,
		{"id": "extended_mag", "name": "EXTENDED MAG",
			"desc": "+10 rounds; slower reload.",
			"mods": {"mag_size_add": 10.0, "reload_time": 1.08}},
		{"id": "fast_mag", "name": "FAST MAG",
			"desc": "15% faster reload; a touch slower to aim.",
			"mods": {"reload_time": 0.85, "ads_time": 1.02}},
		{"id": "high_velocity", "name": "HIGH VELOCITY",
			"desc": "Flatter, harder-hitting at range; more vertical kick.",
			"mods": {"bullet_velocity": 1.12, "range": 1.06, "recoil_vertical": 1.06}},
		{"id": "hollow_point", "name": "HOLLOW POINT",
			"desc": "+8% damage up close; falls off faster at range.",
			"mods": {"damage": 1.08, "range": 0.90, "bullet_velocity": 0.95}},
	],
	SLOT_LASER: [
		NONE,
		{"id": "laser_sight", "name": "LASER SIGHT",
			"desc": "Tight hip-fire cone; a touch slower to aim.",
			"mods": {"spread_hip": 0.70, "ads_time": 1.02}},
		{"id": "tac_laser", "name": "TAC LASER",
			"desc": "Hip cone + faster sprint-out; visible beam.",
			"mods": {"spread_hip": 0.80, "sprint_to_fire": 0.90, "ads_time": 0.98}},
	],
}

## All attachments for a slot (including NONE first). Unknown slot -> [].
static func for_slot(slot: String) -> Array:
	return ATTACHMENTS.get(slot, []).duplicate()

## One attachment by slot + id. Unknown id -> NONE.
static func by_id(slot: String, att_id: String) -> Dictionary:
	for att in ATTACHMENTS.get(slot, []):
		if String(att["id"]) == att_id:
			return att
	return NONE

## Is this a real attachment id for this slot (not NONE, not unknown)?
static func is_valid(slot: String, att_id: String) -> bool:
	if att_id == "none":
		return false
	for att in ATTACHMENTS.get(slot, []):
		if String(att["id"]) == att_id:
			return true
	return false

## Compose attachment modifiers over base stats. `attachments` is an
## Array of attachment Dictionaries (as returned by by_id / for_slot).
## Multiplicative stacking, then per-stat caps, then additive mods.
## Returns a NEW Dictionary; the base is not modified.
static func compose(base_stats: Dictionary, attachments: Array) -> Dictionary:
	var out := base_stats.duplicate()
	var mults := {}
	var adds := {}
	for att in attachments:
		if not (att is Dictionary):
			continue
		var mods: Dictionary = att.get("mods", {})
		for stat in mods:
			var value: float = float(mods[stat])
			if String(stat).ends_with("_add"):
				var key := String(stat).trim_suffix("_add")
				adds[key] = float(adds.get(key, 0.0)) + value
			else:
				mults[stat] = float(mults.get(stat, 1.0)) * value
	for stat in mults:
		if not out.has(stat):
			continue
		var total: float = float(mults[stat])
		if CAPS.has(stat):
			var cap: Array = CAPS[stat]
			total = clampf(total, float(cap[0]), float(cap[1]))
		out[stat] = float(out[stat]) * total
	for stat in adds:
		if not out.has(stat):
			continue
		out[stat] = float(out[stat]) + float(adds[stat])
		if CAPS.has(stat):
			var cap2: Array = CAPS[stat]
			var base_val: float = float(base_stats[stat])
			if base_val > 0.0:
				var ratio: float = clampf(float(out[stat]) / base_val, float(cap2[0]), float(cap2[1]))
				out[stat] = base_val * ratio
	return out

## Total multiplier one attachment list applies to a stat (before caps),
## for display / debugging. 1.0 when nothing touches the stat.
static func total_multiplier(attachments: Array, stat: String) -> float:
	var total := 1.0
	for att in attachments:
		if att is Dictionary:
			total *= float((att as Dictionary).get("mods", {}).get(stat, 1.0))
	return total

## Which slot an attachment id belongs to ("" when unknown/none).
static func slot_of(att_id: String) -> String:
	for slot in SLOTS:
		if is_valid(slot, att_id):
			return slot
	return ""

## Merged boolean flags for an attachment list (suppressor stealth
## etc). Later attachments win on a clash.
static func flags_for(attachments: Array) -> Dictionary:
	var out := {}
	for att in attachments:
		if att is Dictionary:
			for k in (att as Dictionary).get("flags", {}):
				out[k] = att["flags"][k]
	return out

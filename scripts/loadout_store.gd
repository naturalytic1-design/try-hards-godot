## LoadoutStore — persist one Loadout in user://loadout.cfg.
##
## Same pattern as TryHardsSettings (ConfigFile in user://, defaults
## on first run): the loadout survives restarts and a corrupt or
## missing save falls back to the default loadout, never a crash.
## Attachments + perks ride as JSON strings because ConfigFile has no
## nested-Dictionary type.
class_name LoadoutStore
extends RefCounted

const PATH := "user://loadout.cfg"

## Save a loadout. Returns true when the file wrote cleanly.
static func save(loadout: Loadout) -> bool:
	var cfg := ConfigFile.new()
	var d := loadout.to_dict()
	cfg.set_value("loadout", "primary", int(d["primary"]))
	cfg.set_value("loadout", "secondary", int(d["secondary"]))
	cfg.set_value("loadout", "attachments", JSON.stringify(d["attachments"]))
	cfg.set_value("loadout", "perks", JSON.stringify(d["perks"]))
	# outfit/equipment were in to_dict() but never saved (meta audit
	# 2026-12-21): the equipment choice reset to FRAG every restart.
	cfg.set_value("loadout", "outfit_id", String(d["outfit_id"]))
	cfg.set_value("loadout", "equipment", int(d["equipment"]))
	cfg.set_value("loadout", "camos", JSON.stringify(d["camos"]))
	return cfg.save(PATH) == OK

## Load the saved loadout, or the default when the file is missing,
## unreadable, or holds anything invalid. Never crashes: every bad
## value is dropped by Loadout.from_dict on the way in.
static func load() -> Loadout:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return Loadout.default_loadout()
	var d := {
		"primary": int(cfg.get_value("loadout", "primary", WeaponDefs.WeaponKind.AK)),
		"secondary": int(cfg.get_value("loadout", "secondary", WeaponDefs.WeaponKind.GLOCK)),
		"attachments": {},
		"perks": [],
		"outfit_id": String(cfg.get_value("loadout", "outfit_id", "default")),
		"equipment": int(cfg.get_value("loadout", "equipment", Grenade.Kind.FRAG)),
		"camos": {},
	}
	# Instance API, not JSON.parse_string: the static call prints an
	# engine error on bad JSON, and a corrupt save must load silently.
	var att_parsed: Variant = _parse_json(String(cfg.get_value("loadout", "attachments", "{}")))
	if att_parsed is Dictionary:
		d["attachments"] = att_parsed
	var perks_parsed: Variant = _parse_json(String(cfg.get_value("loadout", "perks", "[]")))
	if perks_parsed is Array:
		d["perks"] = perks_parsed
	var camos_parsed: Variant = _parse_json(String(cfg.get_value("loadout", "camos", "{}")))
	if camos_parsed is Dictionary:
		d["camos"] = camos_parsed
	return Loadout.from_dict(d)

## Silent JSON parse: bad input returns null with no engine error
## logged, so a corrupt save loads quietly (and GUT counts no error).
static func _parse_json(text: String) -> Variant:
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data

## Delete the saved loadout (used by tests to leave no trace).
## Safe when the file does not exist.
static func erase() -> void:
	DirAccess.remove_absolute(PATH)

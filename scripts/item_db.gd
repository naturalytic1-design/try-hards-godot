## ItemDB — ENGINE-SPEC §1 autoload registry: guns (GunData),
## attachments, outfits. Data-driven (§0): a new gun is a .tres in
## resources/guns/, a new outfit a .tres in resources/outfits/ —
## both are discovered by directory scan, no code change. Attachments
## come from the AttachmentDefs catalogue as typed AttachmentData.
##
## Autoload name is ItemDB; the class is TryHardsItemDB so the two
## never collide (the AudioManager pattern). Call sites use ItemDB.
## Tests may instantiate TryHardsItemDB directly and call reload().
class_name TryHardsItemDB
extends Node

const GUNS_DIR := "res://resources/guns"
const OUTFITS_DIR := "res://resources/outfits"
const DEFAULT_OUTFIT_ID := "default"

var _guns: Dictionary = {} # gun_id -> GunData
var _outfits: Dictionary = {} # outfit_id -> OutfitData
var _attachments: Dictionary = {} # "slot/id" -> AttachmentData
var _loaded := false

func _ready() -> void:
	reload()

## (Re)scan the data directories. Idempotent; safe in tests.
func reload() -> void:
	_guns.clear()
	_outfits.clear()
	_attachments.clear()
	for path in _tres_paths(GUNS_DIR):
		var gun := load(path) as GunData
		if gun != null and not gun.gun_id.is_empty():
			_guns[gun.gun_id] = gun
	for path in _tres_paths(OUTFITS_DIR):
		var outfit := load(path) as OutfitData
		if outfit != null and not outfit.outfit_id.is_empty():
			_outfits[outfit.outfit_id] = outfit
	for slot_key in AttachmentDefs.SLOTS:
		for entry in AttachmentDefs.for_slot(slot_key):
			var att := AttachmentData.from_dict(slot_key, entry)
			_attachments[att.slot + "/" + att.attachment_id] = att
	_loaded = true

func _ensure_loaded() -> void:
	if not _loaded:
		reload()

## .tres paths in a res:// directory. In an export the directory
## listing carries .remap suffixes for imported resources; strip
## them so load() sees the authored path (BUILD 7 lesson class).
static func _tres_paths(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for file_name in dir.get_files():
		var name := file_name
		if name.ends_with(".remap"):
			name = name.trim_suffix(".remap")
		if name.ends_with(".tres"):
			out.append(dir_path + "/" + name)
	out.sort()
	return out

# --- Guns -----------------------------------------------------------

func gun_ids() -> Array[String]:
	_ensure_loaded()
	var ids: Array[String] = []
	for id in _guns:
		ids.append(String(id))
	ids.sort()
	return ids

func gun(gun_id: String) -> GunData:
	_ensure_loaded()
	return _guns.get(gun_id, null)

func has_gun(gun_id: String) -> bool:
	_ensure_loaded()
	return _guns.has(gun_id)

## Register a gun at runtime (tests, future loot/mod data). The
## .tres scan stays the shipped route.
func register_gun(gun_data: GunData) -> void:
	_ensure_loaded()
	if gun_data != null and not gun_data.gun_id.is_empty():
		_guns[gun_data.gun_id] = gun_data

# --- Outfits --------------------------------------------------------

func outfit_ids() -> Array[String]:
	_ensure_loaded()
	var ids: Array[String] = []
	for id in _outfits:
		ids.append(String(id))
	ids.sort()
	return ids

## The outfit, or the default outfit for an unknown id (a stale save
## or a remote peer on newer data must never render naked/broken).
func outfit(outfit_id: String) -> OutfitData:
	_ensure_loaded()
	if _outfits.has(outfit_id):
		return _outfits[outfit_id]
	return _outfits.get(DEFAULT_OUTFIT_ID, null)

func has_outfit(outfit_id: String) -> bool:
	_ensure_loaded()
	return _outfits.has(outfit_id)

func register_outfit(outfit_data: OutfitData) -> void:
	_ensure_loaded()
	if outfit_data != null and not outfit_data.outfit_id.is_empty():
		_outfits[outfit_data.outfit_id] = outfit_data

# --- Attachments ----------------------------------------------------

## One attachment by §4 slot + id (slot keys grip/ammo also accepted,
## mapped to underbarrel/magazine). Null for unknown.
func attachment(slot: String, attachment_id: String) -> AttachmentData:
	_ensure_loaded()
	var spec_slot := slot
	for key in GunData.SLOT_KEY_MAP:
		if GunData.SLOT_KEY_MAP[key] == slot:
			spec_slot = key
			break
	return _attachments.get(spec_slot + "/" + attachment_id, null)

func attachments_for_slot(slot: String) -> Array[AttachmentData]:
	_ensure_loaded()
	var out: Array[AttachmentData] = []
	for key in _attachments:
		var att: AttachmentData = _attachments[key]
		if att.slot == slot:
			out.append(att)
	out.sort_custom(func(a: AttachmentData, b: AttachmentData) -> bool:
		return a.attachment_id < b.attachment_id)
	return out

## Is this loadout's muzzle attachment a suppressor (§6 audio radius)?
static func is_suppressed(loadout: Loadout, weapon_kind: int) -> bool:
	if loadout == null:
		return false
	return loadout.attachment_for(weapon_kind, AttachmentDefs.SLOT_MUZZLE) == "suppressor"

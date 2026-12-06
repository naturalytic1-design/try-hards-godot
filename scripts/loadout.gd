## Loadout — one player's weapon + attachment + perk selection.
##
## Primary + secondary weapon kinds (WeaponDefs.WeaponKind), one
## attachment id per slot per weapon (only non-NONE stored), and up to
## PerkDefs.MAX_PERKS perks. Pure data: no UI, no file IO (that is
## LoadoutStore). Validation is strict on the way in — unknown weapon
## kinds, attachment ids and perk ids are dropped, never stored — so a
## hand-edited or old-version save can never produce a broken loadout.
##
## effective_tuning(kind) is the plug-in API: the stock WeaponTuning
## for the weapon with this loadout's attachments and perks applied.
## The combat/viewmodel streams read it after the prototype is
## verified; until then it is exercised by tests only.
class_name Loadout
extends RefCounted

var primary_kind: int = WeaponDefs.WeaponKind.AK
var secondary_kind: int = WeaponDefs.WeaponKind.GLOCK
## { weapon_kind (int): { slot (String): attachment_id (String) } }
var attachments: Dictionary = {}
## Array[String] of perk ids, at most PerkDefs.MAX_PERKS.
var perks: Array[String] = []

static func default_loadout() -> Loadout:
	var l := Loadout.new()
	return l

## Is this a weapon the loadout can hold? Knife/grenade are not
## loadout weapons — primary/secondary are guns only.
static func is_gun_kind(kind: int) -> bool:
	return kind == WeaponDefs.WeaponKind.AK \
		or kind == WeaponDefs.WeaponKind.MP5 \
		or kind == WeaponDefs.WeaponKind.GLOCK

func set_primary(kind: int) -> bool:
	if not is_gun_kind(kind):
		return false
	primary_kind = kind
	return true

func set_secondary(kind: int) -> bool:
	if not is_gun_kind(kind):
		return false
	secondary_kind = kind
	return true

## The attachment id in a slot for a weapon ("none" when empty).
func attachment_for(kind: int, slot: String) -> String:
	var per_weapon: Dictionary = attachments.get(kind, {})
	return String(per_weapon.get(slot, "none"))

## Set (or clear with "none") one attachment. Returns false when the
## slot or id is unknown — nothing is stored in that case.
func set_attachment(kind: int, slot: String, att_id: String) -> bool:
	if not is_gun_kind(kind):
		return false
	if not AttachmentDefs.SLOTS.has(slot):
		return false
	if att_id != "none" and not AttachmentDefs.is_valid(slot, att_id):
		return false
	if att_id == "none":
		var per_weapon: Dictionary = attachments.get(kind, {})
		per_weapon.erase(slot)
		if per_weapon.is_empty():
			attachments.erase(kind)
		else:
			attachments[kind] = per_weapon
		return true
	if not attachments.has(kind):
		attachments[kind] = {}
	(attachments[kind] as Dictionary)[slot] = att_id
	return true

## All attachment Dictionaries for a weapon, in slot order (NONE
## entries included, so compose() always sees one per slot).
func attachment_dicts_for(kind: int) -> Array:
	var out: Array = []
	for slot in AttachmentDefs.SLOTS:
		out.append(AttachmentDefs.by_id(slot, attachment_for(kind, slot)))
	return out

## Toggle a perk: on when off (replacing the oldest when full), off
## when on. Returns false for an unknown perk id.
func toggle_perk(perk_id: String) -> bool:
	if not PerkDefs.is_valid(perk_id):
		return false
	if perks.has(perk_id):
		perks.erase(perk_id)
		return true
	if perks.size() >= PerkDefs.MAX_PERKS:
		perks.remove_at(0)
	perks.append(perk_id)
	return true

## The effective tuning for a weapon in this loadout: stock tuning,
## then this weapon's attachments, then the loadout's perks.
func effective_tuning(kind: int) -> WeaponTuning:
	var t := WeaponTuning.from_weapon_defs(kind)
	t = t.with_attachments(attachment_dicts_for(kind))
	t = t.with_perks(perks)
	return t

## The effective tuning for the primary weapon.
func effective_primary_tuning() -> WeaponTuning:
	return effective_tuning(primary_kind)

func to_dict() -> Dictionary:
	var att := {}
	for kind in attachments:
		att[str(kind)] = (attachments[kind] as Dictionary).duplicate()
	return {
		"primary": primary_kind,
		"secondary": secondary_kind,
		"attachments": att,
		"perks": perks.duplicate(),
	}

## Build from a Dictionary (e.g. LoadoutStore / a save file). Unknown
## or invalid entries are dropped; a fully invalid dict still yields
## a usable default loadout, never a crash.
static func from_dict(d: Dictionary) -> Loadout:
	var l := Loadout.new()
	if d.is_empty():
		return l
	var primary := int(d.get("primary", WeaponDefs.WeaponKind.AK))
	if is_gun_kind(primary):
		l.primary_kind = primary
	var secondary := int(d.get("secondary", WeaponDefs.WeaponKind.GLOCK))
	if is_gun_kind(secondary):
		l.secondary_kind = secondary
	var att: Dictionary = d.get("attachments", {})
	for kind_key in att:
		var kind := int(kind_key)
		if not is_gun_kind(kind):
			continue
		var per_weapon: Dictionary = att[kind_key]
		for slot in per_weapon:
			l.set_attachment(kind, String(slot), String(per_weapon[slot]))
	var perk_list: Array = d.get("perks", [])
	for pid in perk_list:
		# A duplicated id in the save must not toggle the perk back
		# off — only add ids not already held.
		if not l.perks.has(String(pid)):
			l.toggle_perk(String(pid))
	return l

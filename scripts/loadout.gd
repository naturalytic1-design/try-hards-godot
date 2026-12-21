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
## The menu owns the loadout (loads it from LoadoutStore, shows the
## LoadoutUI, saves on every change); combat / viewmodel read the
## effective tuning / resource at match start — see the Integrate
## call-site list in the GunWire report (player_combat.gd still reads
## WeaponDefs directly until that step lands).
class_name Loadout
extends RefCounted

var primary_kind: int = WeaponDefs.WeaponKind.AK
var secondary_kind: int = WeaponDefs.WeaponKind.GLOCK
## { weapon_kind (int): { slot (String): attachment_id (String) } }
var attachments: Dictionary = {}
## Array[String] of perk ids, at most PerkDefs.MAX_PERKS.
var perks: Array[String] = []
## §6 outfit id (ItemDB registry; unknown ids fall back to default).
var outfit_id := "default"
## Thrown equipment kind (Grenade.Kind, Phase 6): frag default
## preserves the old one-grenade behaviour exactly.
var equipment_kind: int = Grenade.Kind.FRAG
## { weapon_kind (int): camo_id (String) } — only non-matte stored
## (BO6 wave 3). Unlock gating lives in WeaponCamo + the loadout UI;
## the data layer only refuses unknown camo ids / non-gun kinds.
var camos: Dictionary = {}

## The camo id worn by a weapon ("matte" when none selected).
func camo_for(kind: int) -> String:
	return String(camos.get(kind, WeaponCamo.DEFAULT_ID))

## Set (or clear with "matte") one weapon's camo. False when the
## kind is not a gun or the id is unknown — nothing is stored then.
func set_camo(kind: int, camo_id: String) -> bool:
	if not is_gun_kind(kind) or not WeaponCamo.is_valid_id(camo_id):
		return false
	if camo_id == WeaponCamo.DEFAULT_ID:
		camos.erase(kind)
	else:
		camos[kind] = camo_id
	return true

func set_equipment(p_kind: int) -> bool:
	if not Grenade.is_valid_kind(p_kind):
		return false
	equipment_kind = p_kind
	return true

static func default_loadout() -> Loadout:
	var l := Loadout.new()
	return l

## Is this a weapon the loadout can hold? Knife/grenade are not
## loadout weapons — primary/secondary are guns only.
static func is_gun_kind(kind: int) -> bool:
	# Registry-driven: every GunData gun is loadout-holdable;
	# knife/grenade have no .tres and stay out. New class = new
	# .tres + GUN_PATHS line, loadout follows with no code change.
	return GunData.GUN_PATHS.has(kind)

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
## The effective GunData for a weapon: stock .tres with this
## loadout's attachments and perks applied (§4). THE plug-in API —
## combat and the gunsmith read this; tuning/resource are views.
func effective_gun_data(kind: int) -> GunData:
	var gun := GunData.load_for_kind(kind)
	if gun == null:
		return null
	gun = gun.with_attachments(attachment_dicts_for(kind))
	gun = gun.with_perks(perks)
	return gun

func effective_tuning(kind: int) -> WeaponTuning:
	var gun := effective_gun_data(kind)
	if gun == null:
		return WeaponTuning.from_weapon_defs(kind)
	return WeaponTuning.from_gun_data(gun, kind)

## The effective tuning for the primary weapon.
func effective_primary_tuning() -> WeaponTuning:
	return effective_tuning(primary_kind)

## The move-speed multiplier the equipped weapon gives (lightweight
## 1.06, heavy barrel 0.97, ...). Movement reads this from the
## effective tuning; 1.0 is stock speed.
func move_speed_mult_for(kind: int) -> float:
	return effective_tuning(kind).move_speed_mult

## The merged gameplay flags for this loadout's perks (later perks
## win on a clash). Stat perks are already in effective_tuning();
## these are the non-stat effects combat reads: {"flinch_mult": 0.6}
## (toughness) and {"ammo_on_kill": true} (scavenger). Both flags are
## exposed here for real, but neither has a consumer yet — there is
## no flinch system and no reserve-ammo system in the game, so the
## Integrate step wires the call sites (see the GunWire report).
func perk_flags() -> Dictionary:
	return PerkDefs.flags_for(perks)

## The effective WEAPON RESOURCE for a weapon in this loadout: the
## stock .tres duplicated with the effective tuning applied. This is
## what combat / the viewmodel read at match start — the tuned
## damage, fire rate, mag, reload, draw, recoil and spread, not the
## stock numbers. Null only when the kind has no .tres (never for a
## gun kind: the loadout only holds guns).
func effective_resource(kind: int) -> WeaponResource:
	var gun := effective_gun_data(kind)
	if gun == null:
		return null
	return WeaponResource.from_gun_data(gun, kind)

## The effective resource for the primary weapon.
func effective_primary_resource() -> WeaponResource:
	return effective_resource(primary_kind)

func to_dict() -> Dictionary:
	var att := {}
	for kind in attachments:
		att[str(kind)] = (attachments[kind] as Dictionary).duplicate()
	return {
		"primary": primary_kind,
		"secondary": secondary_kind,
		"attachments": att,
		"perks": perks.duplicate(),
		"outfit_id": outfit_id,
		"equipment": equipment_kind,
		"camos": _camos_to_dict(),
	}

func _camos_to_dict() -> Dictionary:
	var out := {}
	for kind in camos:
		out[str(kind)] = String(camos[kind])
	return out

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
	var camo_dict: Dictionary = d.get("camos", {})
	for kind_key in camo_dict:
		l.set_camo(int(kind_key), String(camo_dict[kind_key]))
	l.outfit_id = String(d.get("outfit_id", "default"))
	l.set_equipment(int(d.get("equipment", Grenade.Kind.FRAG)))
	var perk_list: Array = d.get("perks", [])
	for pid in perk_list:
		# A duplicated id in the save must not toggle the perk back
		# off — only add ids not already held.
		if not l.perks.has(String(pid)):
			l.toggle_perk(String(pid))
	return l

## AttachmentData — ENGINE-SPEC §4: one attachment as data: stat
## modifiers plus optional mesh and marker offsets. The gunsmith
## catalogue lives in AttachmentDefs (dictionaries, unchanged API);
## this resource is the typed view of one catalogue entry, so a
## future attachment .tres / mesh drop-in needs no code.
class_name AttachmentData
extends Resource

@export var attachment_id := "none"
@export var display_name := "NONE"
## §4 slot name (optic/muzzle/barrel/underbarrel/magazine/stock).
@export var slot := ""
@export var description := ""
## Stat multipliers (key ending "_add" is additive) — AttachmentDefs
## compose() semantics.
@export var mods: Dictionary = {}
## Optional mesh scene mounted on the gun model; null = stats only
## (no attachment meshes sourced yet — see SOURCES.md).
@export var mesh_scene: PackedScene
## Optional marker offsets: marker name -> Transform3D offset applied
## when this attachment is equipped (e.g. Sight raised by an optic).
@export var marker_offsets: Dictionary = {}

## Typed view of a catalogue dictionary (AttachmentDefs.by_id).
## `slot_key` is the historic gunsmith key (grip/ammo); stored here
## under its §4 name.
static func from_dict(slot_key: String, d: Dictionary) -> AttachmentData:
	var a := AttachmentData.new()
	a.attachment_id = String(d.get("id", "none"))
	a.display_name = String(d.get("name", "NONE"))
	a.description = String(d.get("desc", ""))
	a.slot = slot_key
	for spec_slot in GunData.SLOT_KEY_MAP:
		if GunData.SLOT_KEY_MAP[spec_slot] == slot_key:
			a.slot = spec_slot
			break
	a.mods = (d.get("mods", {}) as Dictionary).duplicate()
	if d.has("mesh_scene"):
		a.mesh_scene = d["mesh_scene"]
	if d.has("marker_offsets"):
		a.marker_offsets = (d["marker_offsets"] as Dictionary).duplicate()
	return a

func to_dict() -> Dictionary:
	return {"id": attachment_id, "name": display_name,
		"desc": description, "mods": mods.duplicate()}

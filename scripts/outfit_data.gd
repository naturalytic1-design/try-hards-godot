## OutfitData — ENGINE-SPEC §6 outfits as data: one .tres per outfit
## in resources/outfits/, registered by ItemDB. An outfit item is a
## mesh part + a material on the shared UAL skeleton, so the same
## outfit renders identically in the lobby preview, in-match and in
## the kill-cam (all three build a WorldModel and apply_outfit()).
## Adding an outfit needs no code: a new .tres with slot colours
## (and, when a CC0/CC-BY part exists, a slot mesh scene path).
##
## Honest asset state (Step 4): the UAL mannequin is ONE skinned
## mesh. WorldModel splits it by dominant bone into real slot meshes
## (head/torso/legs/gloves/boots), so those slots take per-outfit
## materials today. hair_helmet and backpack have NO geometry in any
## clean-licence asset in the repo — those slots exist in data and
## stay empty until a part is sourced; no placeholder mesh is faked.
class_name OutfitData
extends Resource

## Modular slots (§6). Order is the equip/preview order.
const SLOTS: Array[String] = [
	"head", "hair_helmet", "torso", "legs", "gloves", "boots", "backpack",
]
## Slots with real split geometry from the mannequin today.
const GEOMETRY_SLOTS: Array[String] = ["head", "torso", "legs", "gloves", "boots"]
## Slots awaiting a sourced CC0/CC-BY part (data seam only).
const EMPTY_SLOTS: Array[String] = ["hair_helmet", "backpack"]

@export var outfit_id := "default"
@export var display_name := "Default"
## slot -> Color albedo applied over the slot mesh's material.
## A missing slot keeps the mannequin's authored material.
@export var slot_colors: Dictionary = {}
## slot -> res:// path of a PackedScene whose skinned MeshInstance3D
## (same UAL bone names) replaces the split slot mesh. Empty today.
@export var slot_mesh_paths: Dictionary = {}
@export var roughness := 0.85

func color_for(slot: String) -> Color:
	return slot_colors.get(slot, Color(1, 1, 1, 0)) # alpha 0 = unset

func has_color(slot: String) -> bool:
	return slot_colors.has(slot)

func mesh_path_for(slot: String) -> String:
	return String(slot_mesh_paths.get(slot, ""))

func validate() -> Array[String]:
	var errors: Array[String] = []
	if outfit_id.is_empty():
		errors.append("outfit_id empty")
	if display_name.is_empty():
		errors.append("display_name empty")
	for slot in slot_colors:
		if not SLOTS.has(String(slot)):
			errors.append("unknown slot color: " + String(slot))
	for slot in slot_mesh_paths:
		if not SLOTS.has(String(slot)):
			errors.append("unknown slot mesh: " + String(slot))
		var path := String(slot_mesh_paths[slot])
		if not path.is_empty() and not ResourceLoader.exists(path):
			errors.append("slot mesh missing: " + path)
	return errors

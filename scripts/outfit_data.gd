## OutfitData — ENGINE-SPEC §6 outfits as data: one .tres per outfit
## in resources/outfits/, registered by ItemDB. An outfit item is a
## mesh part + a material on the shared UAL skeleton, so the same
## outfit renders identically in the lobby preview, in-match and in
## the kill-cam (all three build a WorldModel and apply_outfit()).
## Adding an outfit needs no code: a new .tres with slot colours
## (and, when a CC0/CC-BY part exists, a slot mesh scene path).
##
## Asset state: the UAL mannequin is ONE skinned mesh. WorldModel
## splits it by dominant bone into slot meshes (head/torso/legs/
## gloves/boots) taking per-outfit materials. hair_helmet, vest and
## backpack wear the code-built OperatorGear kit (no CC0 part exists
## in the repo; Iron Rift stays banked) — vertex-coloured parts, so
## their slot colour is a TINT multiplied over the part palette.
## A sourced CC0 part replaces any slot via slot_mesh_paths. An outfit
## may instead wear a sourced full body (body_mesh_path): one skinned
## mesh on the same UAL skeleton replaces every slot + gear (default
## outfit: CC0 operator body, assets/characters/operator-cc0/).
class_name OutfitData
extends Resource

## Modular slots (§6). Order is the equip/preview order.
const SLOTS: Array[String] = [
	"head", "hair_helmet", "torso", "vest", "legs", "gloves", "boots", "backpack",
]
## Slots with real geometry on the body (split mannequin + gear kit).
const GEOMETRY_SLOTS: Array[String] = [
	"head", "hair_helmet", "torso", "vest", "legs", "gloves", "boots", "backpack",
]
## Code-built gear slots: slot colour is a tint over vertex colours.
const GEAR_SLOTS: Array[String] = ["hair_helmet", "vest", "backpack"]
## Slots awaiting a sourced part. None: the gear kit fills them all.
const EMPTY_SLOTS: Array[String] = []

@export var outfit_id := "default"
@export var display_name := "Default"
## slot -> Color albedo applied over the slot mesh's material.
## A missing slot keeps the mannequin's authored material.
@export var slot_colors: Dictionary = {}
## slot -> res:// path of a PackedScene whose skinned MeshInstance3D
## (same UAL bone names) replaces the split slot mesh. Empty today.
@export var slot_mesh_paths: Dictionary = {}
## Optional sourced full-body scene (skinned MeshInstance3D(s) on the
## UAL bone names; an "OwnLegs" mesh becomes the owner legs view).
## When set, WorldModel hides the split slots, gear kit and merged
## body and shows this body instead (1 draw for bots/remotes).
@export var body_mesh_path := ""
## Tint multiplied over the body mesh's authored texture.
@export var body_tint := Color(1, 1, 1, 1)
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
	if not body_mesh_path.is_empty() and not ResourceLoader.exists(body_mesh_path):
		errors.append("body mesh missing: " + body_mesh_path)
	return errors

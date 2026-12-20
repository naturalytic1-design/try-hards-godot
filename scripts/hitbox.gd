## Hitbox — one §6 hit-detection volume: an Area3D capsule on the
## dedicated hitbox layer (layer 6), following one animated bone.
## ShotPipeline raycasts with collide_with_areas and reads the zone
## from the "hit_zone" meta (Step 3 seam); damage forwards to the
## owning character's apply_damage, so bots, remote players and the
## local player all resolve through the interface combat already
## calls. The movement capsule (layer 1/2) is untouched — it is for
## collision, this is for being shot.
class_name Hitbox
extends Area3D

## Physics layer 6 (bit 5). ShotPipeline.HITBOX_LAYER_BIT mirrors it.
const LAYER_BIT := 1 << 5

var zone := "chest" # nine zones: head/neck/chest/abdomen/upper_arm/lower_arm/hand/thigh/calf
var bone_name := ""
## Node whose apply_damage(amount, headshot, from_pos) takes the hit
## (BotController / PlayerSync / PlayerCombat).
var damage_target: Node = null
## The character body this hitbox belongs to (shooter exclusion,
## LOS ownership, victim identity).
var owner_body: Node = null

func setup(p_zone: String, p_bone_name: String, p_owner_body: Node,
		p_damage_target: Node) -> void:
	zone = p_zone
	bone_name = p_bone_name
	owner_body = p_owner_body
	damage_target = p_damage_target
	name = "Hitbox_" + p_bone_name
	collision_layer = LAYER_BIT
	collision_mask = 0
	monitoring = false # never detects; only shot rays detect it
	monitorable = true
	set_meta("hit_zone", zone)
	add_to_group("hitbox")
	if zone == "head":
		add_to_group("head") # legacy group the pipeline also honours

## The hitscan interface (player_combat calls collider.apply_damage).
func apply_damage(amount: float, headshot: bool, from_pos: Vector3 = Vector3.ZERO, weapon_kind: int = -1) -> bool:
	if damage_target != null and damage_target.has_method("apply_damage"):
		return bool(damage_target.apply_damage(amount, headshot, from_pos, weapon_kind))
	return false

## LadderVolume — ENGINE-SPEC §2 LADDER state volume (Step 1).
##
## A climbable region: an Area3D box the player grabs by pushing
## toward it (wish direction along climb_dir). PlayerMovement owns
## the climb logic; this node is pure data (where the ladder is,
## which way it faces, how fast it climbs), so adding a ladder to a
## map is placing one of these plus a visual — no new code
## (spec §0 data-driven rule).
##
## The volume is NOT a physics blocker: the wall behind the ladder
## provides collision, the volume only marks the grab region.
## Movement queries the "ladder_volumes" group each tick and tests
## the player's centre against each box (few ladders per map, so a
## linear scan is the right cost).
##
## Visual/clip gap (reported, Step 1): there is no ladder-loop
## animation clip in the repo (UAL ClimbUp_1m is the 1 m mantle
## one-shot). The climb logic is real; the third-person rig shows
## the standing pose while climbing until Step 2's AnimationTree
## work sources a loop clip.
class_name LadderVolume
extends Area3D

const GROUP := "ladder_volumes"

## Box size in metres (mirrors the CollisionShape3D box).
## Convention: volume top = ledge top + 0.25 m, bottom = floor.
## The sim exits at feet >= top - 0.25 and lifts feet to top - 0.2.
@export var size: Vector3 = Vector3(1.0, 2.2, 0.8)
## Horizontal direction the climber faces / pushes toward (into
## the wall). Normalised on ready.
@export var climb_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
## Vertical climb speed at full stick, m/s.
@export var climb_speed: float = GameConfig.LADDER_CLIMB_SPEED
## Lateral shuffle speed along the ladder, m/s.
@export var strafe_speed: float = GameConfig.LADDER_STRAFE_SPEED

func _ready() -> void:
	add_to_group(GROUP)
	climb_dir = climb_dir.normalized()
	if climb_dir.length_squared() < 0.5:
		climb_dir = Vector3(0.0, 0.0, -1.0)
	# Detection only: never blocks movement or bullets.
	collision_layer = 0
	collision_mask = 0
	monitoring = false
	monitorable = false

## Build a ready-to-place ladder volume (shape included). Maps and
## tests use this so the box and `size` can never disagree.
static func create(p_position: Vector3, p_size: Vector3, p_climb_dir: Vector3) -> LadderVolume:
	var ladder := LadderVolume.new()
	ladder.position = p_position
	ladder.size = p_size
	ladder.climb_dir = p_climb_dir
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = p_size
	shape.shape = box
	ladder.add_child(shape)
	return ladder

func contains_point(world_point: Vector3) -> bool:
	var local: Vector3 = to_local(world_point)
	return absf(local.x) <= size.x * 0.5 \
		and absf(local.y) <= size.y * 0.5 \
		and absf(local.z) <= size.z * 0.5

func top_y() -> float:
	return global_position.y + size.y * 0.5

func bottom_y() -> float:
	return global_position.y - size.y * 0.5

## Where the climber steps off at the top: past the wall face, at
## ledge height. The sim pushes the player this way on exit and
## gravity settles them onto the ledge.
func top_exit_point() -> Vector3:
	return global_position + climb_dir * (size.z * 0.5 + 0.4) \
		+ Vector3.UP * (size.y * 0.5 - 0.25)

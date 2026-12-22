## FootstepSurface — the ONE footstep notify's surface brain.
##
## There is a single footfall trigger for every character (the gait
## stride notify in PlayerMovement, shared by the local player and
## every bot). At that trigger, detect() casts one short ray straight
## down from the stepping foot and resolves what it lands on to a
## canonical surface. Sound (AudioManager) and particles
## (EffectsManager.footstep_puff) both read profile() for that
## surface, so adding a surface never means adding a notify, a
## signal, or a per-surface branch at a call site — one row here.
##
## Canonical surfaces: concrete / metal / wood / dirt / grass /
## carpet / sand. Every surface has its own sample pair
## (audio/step_<surface>_{a,b}.ogg): concrete/grass/wood/carpet
## are Kenney CC0 recordings, metal/dirt/sand are original
## procedural synthesis (tools/gen_footstep_synth.py). profile()
## names the sample key either way, so no caller branches.
class_name FootstepSurface
extends RefCounted

const SURFACES: Array[String] = [
	"concrete", "metal", "wood", "dirt", "grass", "carpet", "sand", "gravel",
]
## Surfaces with their own recordings; the rest pitch-shift concrete.
const SAMPLED_SURFACES: Array[String] = ["concrete", "grass", "wood",
	"carpet", "metal", "dirt", "sand", "gravel"]
const DEFAULT_SURFACE := "concrete"
## World geometry lives on physics layer 1 (arena bodies, floor).
## Masking the foot ray to it keeps hitboxes (layer 6) and triggers
## out of the answer; the stepping body itself is excluded by RID.
const WORLD_MASK := 1
const RAY_UP_M := 0.4 # start above the foot (step-up / slope slack)
const RAY_DOWN_M := 0.6 # reach below the origin (ground snap slack)

## Per-surface presentation: which sample pair plays, and the dust
## puff that sells the material (colour / speed / life). Particle
## COUNT is not here — that is the graphics-level budget owned by
## EffectsManager, so Low phones stay cheap on every surface.
const PROFILES := {
	"concrete": {"sample": "concrete", "color": Color(0.72, 0.70, 0.66, 0.35),
		"speed": 0.55, "lifetime": 0.45, "rise": 0.25},
	"metal": {"sample": "metal", "color": Color(0.62, 0.66, 0.72, 0.22),
		"speed": 0.35, "lifetime": 0.30, "rise": 0.10},
	"wood": {"sample": "wood", "color": Color(0.62, 0.48, 0.32, 0.32),
		"speed": 0.50, "lifetime": 0.45, "rise": 0.20},
	"dirt": {"sample": "dirt", "color": Color(0.52, 0.40, 0.28, 0.50),
		"speed": 0.70, "lifetime": 0.65, "rise": 0.35},
	"grass": {"sample": "grass", "color": Color(0.38, 0.58, 0.30, 0.45),
		"speed": 0.60, "lifetime": 0.55, "rise": 0.40},
	"carpet": {"sample": "carpet", "color": Color(0.55, 0.42, 0.45, 0.25),
		"speed": 0.30, "lifetime": 0.35, "rise": 0.12},
	"sand": {"sample": "sand", "color": Color(0.85, 0.74, 0.52, 0.55),
		"speed": 0.75, "lifetime": 0.70, "rise": 0.30},
	"gravel": {"sample": "gravel", "color": Color(0.60, 0.56, 0.50, 0.45),
		"speed": 0.65, "lifetime": 0.55, "rise": 0.35},
}


## Any raw tag/name -> canonical surface. Explicit tags arrive via
## meta "surface" / group "surface_<name>" (arena_neon tags every
## body: containers/barrels metal, crates wood, floor concrete);
## untagged geometry falls through the name heuristics, then concrete.
static func normalize(raw: String) -> String:
	var s := raw.to_lower().strip_edges()
	if s in SURFACES:
		return s
	if "metal" in s or "container" in s or "barrel" in s or "steel" in s \
			or "ladder" in s or "crane" in s or "tunnel" in s:
		return "metal"
	if "wood" in s or "crate" in s or "timber" in s or "plank" in s:
		return "wood"
	if "grass" in s or "turf" in s:
		return "grass"
	if "carpet" in s or "rug" in s:
		return "carpet"
	if "gravel" in s:
		return "gravel"
	if "sand" in s:
		return "sand"
	if "dirt" in s or "soil" in s or "mud" in s:
		return "dirt"
	return DEFAULT_SURFACE


## Surface of a struck collider: explicit meta/group wins (walking
## up parents, so a shape under a tagged body still resolves), then
## the node name, then concrete. Never returns an unknown surface.
static func resolve_collider(collider: Object) -> String:
	if collider is Node:
		var n: Node = collider as Node
		while n != null:
			if n.has_meta("surface"):
				return normalize(String(n.get_meta("surface")))
			for group in n.get_groups():
				if String(group).begins_with("surface_"):
					return normalize(String(group).trim_prefix("surface_"))
			n = n.get_parent()
		return normalize((collider as Node).name)
	return DEFAULT_SURFACE


## Presentation row for a surface (sample key + particle look).
## Unknown input resolves to the concrete row — callers never branch.
static func profile(surface: String) -> Dictionary:
	var key := normalize(surface)
	var row: Dictionary = (PROFILES[key] as Dictionary).duplicate()
	row["surface"] = key
	return row


## The downward raycast at the footfall notify. `body` is the
## stepping character; `foot_offset` shifts the ray to the foot that
## landed (left/right of the capsule), so straddling a crate edge
## reads the surface actually under that foot. Returns
## {surface, position, normal, hit} — position/normal are the real
## contact point for the particle spawn; on a miss (airborne edge,
## no world underfoot) surface is concrete at the body's feet and
## hit=false so callers can skip the puff.
static func detect(body: Node3D, foot_offset: Vector3 = Vector3.ZERO) -> Dictionary:
	var feet := body.global_position + foot_offset
	var miss := {"surface": DEFAULT_SURFACE, "position": feet,
		"normal": Vector3.UP, "hit": false}
	if body == null or not body.is_inside_tree():
		return miss
	var space := body.get_world_3d().direct_space_state
	if space == null:
		return miss
	var query := PhysicsRayQueryParameters3D.create(
		feet + Vector3.UP * RAY_UP_M, feet + Vector3.DOWN * RAY_DOWN_M)
	query.collision_mask = WORLD_MASK
	if body is CollisionObject3D:
		query.exclude = [(body as CollisionObject3D).get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return miss
	return {
		"surface": resolve_collider(hit.get("collider")),
		"position": hit.get("position", feet),
		"normal": hit.get("normal", Vector3.UP),
		"hit": true,
	}

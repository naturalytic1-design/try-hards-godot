## ShotPipeline — ENGINE-SPEC §4: the ONE shared shot resolution
## function, server-authoritative in shape, running offline the same
## way. Player combat calls it today; bots (Step 5) and netcode
## (Step 7) reuse it with their own context. Pure resolution: it
## computes direction, raycasts, resolves zone/armor/falloff and
## returns a result Dictionary — applying damage and playing client
## effects stay with the caller, driven by combat's signals
## (shot_fired / hit_confirmed / damage_dealt).
##
## Deterministic given seed: spread uses a seeded RNG, the recoil
## pattern offset is data (GunData), so the same seed + shot index
## reproduces the exact same ray.
class_name ShotPipeline
extends RefCounted

## Hitbox physics layer (§6 Step 4: bone-following Hitbox areas).
## The ray mask is world (layer 1: cover, dummies, local capsule) +
## hitbox layer ONLY: bot/remote movement capsules sit on layer 2
## and must not occlude their own head hitbox (the 0.4 m capsule
## surface is in front of the 0.135 m head capsule at head height).
const HITBOX_LAYER_BIT := 1 << 5 # layer 6
const WORLD_LAYER_BIT := 1 # layer 1
const SHOT_MASK := WORLD_LAYER_BIT | HITBOX_LAYER_BIT

## Resolve one shot.
## ctx keys:
##   origin: Vector3 (camera/eye), basis: Basis (aim basis, -Z fwd)
##   shot_index: int (index within the spray, for recoil pattern)
##   recoil_offset_deg: Vector2 accumulated pattern offset to apply
##   spread_deg: float cone half-angle (already state-adjusted)
##   seed_value: int RNG seed for spread (deterministic)
##   space: PhysicsDirectSpaceState3D (null = no raycast, dir only)
##   exclude: Array[RID] (the shooter)
##   range_m: float
##   zone_override: String ("" = resolve from collider; Step 4
##     hitboxes set meta "hit_zone"; legacy "head" group honoured)
##   armor_override: float (-1 = read collider "armor" if present)
## Returns: {direction, spread_offset_deg: Vector2, hit: bool,
##   position, normal, collider, distance_m, zone, armored,
##   damage, penetrated: bool}
static func resolve_shot(gun: GunData, ctx: Dictionary) -> Dictionary:
	var basis: Basis = ctx.get("basis", Basis.IDENTITY)
	var origin: Vector3 = ctx.get("origin", Vector3.ZERO)
	var recoil: Vector2 = ctx.get("recoil_offset_deg", Vector2.ZERO)
	var spread_deg: float = float(ctx.get("spread_deg", 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(ctx.get("seed_value", 0))
	var spread_off := Vector2(
		rng.randf_range(-spread_deg, spread_deg),
		rng.randf_range(-spread_deg, spread_deg))
	# Aim: recoil pattern climbs (pitch up = rotate about local X by
	# -pitch), spread is a cone offset in local pitch/yaw.
	var dir: Vector3 = -basis.z
	dir = dir.rotated(basis.x, deg_to_rad(-(recoil.x + spread_off.x)))
	dir = dir.rotated(basis.y, deg_to_rad(-(recoil.y + spread_off.y)))
	dir = dir.normalized()

	var result := {
		"direction": dir,
		"spread_offset_deg": spread_off,
		"recoil_offset_deg": recoil,
		"hit": false,
		"position": origin + dir * float(ctx.get("range_m", 250.0)),
		"normal": Vector3.ZERO,
		"collider": null,
		"distance_m": float(ctx.get("range_m", 250.0)),
		"zone": "torso",
		"armored": false,
		"damage": 0.0,
		"penetrated": false,
	}
	var space: PhysicsDirectSpaceState3D = ctx.get("space", null)
	if space == null:
		return result
	var range_m: float = float(ctx.get("range_m", 250.0))
	var exclude: Array = ctx.get("exclude", [])
	var hit := _ray(space, origin, origin + dir * range_m, exclude)
	if hit.is_empty():
		return result
	# Penetration: a non-damageable surface thinner than the gun's
	# penetration depth lets the shot continue at reduced damage.
	var pen_mult := 1.0
	if gun.penetration_depth_m > 0.0 and not _is_damageable(hit["collider"]):
		var exit_origin: Vector3 = (hit["position"] as Vector3) + dir * (gun.penetration_depth_m + 0.01)
		var remaining: float = range_m - origin.distance_to(exit_origin)
		if remaining > 0.0:
			var hit2 := _ray(space, exit_origin, exit_origin + dir * remaining, exclude)
			if not hit2.is_empty() and _is_damageable(hit2["collider"]):
				hit = hit2
				pen_mult = gun.penetration_damage_mult
				result["penetrated"] = true
	result["hit"] = true
	result["position"] = hit["position"]
	result["normal"] = hit["normal"]
	result["collider"] = hit["collider"]
	result["distance_m"] = origin.distance_to(hit["position"])
	result["zone"] = resolve_zone(hit["collider"], String(ctx.get("zone_override", "")))
	result["armored"] = resolve_armored(hit["collider"], float(ctx.get("armor_override", -1.0)))
	result["damage"] = gun.damage_for(result["distance_m"], result["zone"], result["armored"]) * pen_mult
	return result

static func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, exclude: Array) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = SHOT_MASK
	query.collide_with_areas = true # Hitbox areas (§6)
	query.collide_with_bodies = true
	var ex: Array[RID] = []
	for rid in exclude:
		ex.append(rid)
	query.exclude = ex
	return space.intersect_ray(query)

static func _is_damageable(collider: Object) -> bool:
	return collider != null and collider.has_method("apply_damage")

## Hit zone for a collider: explicit override wins, then Step 4
## hitbox meta, then the legacy "head" group, else torso.
static func resolve_zone(collider: Object, zone_override: String) -> String:
	if not zone_override.is_empty():
		return zone_override
	if collider is Node:
		var node := collider as Node
		if node.has_meta("hit_zone"):
			return String(node.get_meta("hit_zone"))
		if node.is_in_group("head"):
			return "head"
	return "torso"

static func resolve_armored(collider: Object, armor_override: float) -> bool:
	if armor_override >= 0.0:
		return armor_override > 0.0
	if collider != null:
		var armor: Variant = collider.get("armor")
		if armor != null:
			return float(armor) > 0.0
	return false

## Projectile path points (deterministic): stepped ballistic arc
## for a projectile gun. The live pooled projectile in
## EffectsManager integrates the same math per physics tick; this
## is the shared/testable form and the no-effects fallback.
static func projectile_points(origin: Vector3, direction: Vector3,
		speed_mps: float, gravity: float, range_m: float, step_secs: float = 1.0 / 60.0) -> PackedVector3Array:
	var points := PackedVector3Array()
	var pos := origin
	var vel := direction.normalized() * speed_mps
	points.append(pos)
	var travelled := 0.0
	while travelled < range_m:
		vel.y -= gravity * step_secs
		var next := pos + vel * step_secs
		travelled += pos.distance_to(next)
		pos = next
		points.append(pos)
		if points.size() > 10000:
			break
	return points

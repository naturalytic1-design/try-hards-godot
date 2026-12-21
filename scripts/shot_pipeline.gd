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
## surface is in front of the 0.12 m head capsule at head height).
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
		"surface": "concrete",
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
	hit = _prioritize_zone(space, origin, dir, range_m, exclude, hit)
	# Penetration: a non-damageable surface thinner than the gun's
	# penetration depth lets the shot continue at reduced damage.
	# The continuation ray alone does NOT prove thin cover: starting
	# it pen_depth past the entry face lands INSIDE a thick wall and
	# the ray exits the far side, so any wall was penetrable
	# (audit 2026-12-19). Measure the real thickness first, the same
	# way validate_server_ray does: backward world ray from the
	# damageable hit finds the cover's far face; far-face distance
	# minus entry distance must fit the penetration depth.
	var pen_mult := 1.0
	if gun.penetration_depth_m > 0.0 and not _is_damageable(hit["collider"]):
		var exit_origin: Vector3 = (hit["position"] as Vector3) + dir * (gun.penetration_depth_m + 0.01)
		var remaining: float = range_m - origin.distance_to(exit_origin)
		if remaining > 0.0:
			var hit2 := _ray(space, exit_origin, exit_origin + dir * remaining, exclude)
			if not hit2.is_empty() and _is_damageable(hit2["collider"]):
				var entry_dist: float = origin.distance_to(hit["position"])
				var back_exclude: Array = exclude.duplicate()
				if hit2["collider"] is CollisionObject3D:
					back_exclude.append((hit2["collider"] as CollisionObject3D).get_rid())
				var back := _ray_world_only(space, hit2["position"], origin, back_exclude)
				var thickness := INF
				if not back.is_empty():
					thickness = origin.distance_to(back["position"]) - entry_dist
				if thickness <= gun.penetration_depth_m + 0.05:
					hit = _prioritize_zone(space, origin, dir, range_m, exclude, hit2)
					pen_mult = gun.penetration_damage_mult
					result["penetrated"] = true
	result["hit"] = true
	result["position"] = hit["position"]
	result["normal"] = hit["normal"]
	result["collider"] = hit["collider"]
	result["distance_m"] = origin.distance_to(hit["position"])
	result["zone"] = resolve_zone(hit["collider"], String(ctx.get("zone_override", "")))
	result["surface"] = resolve_surface(hit["collider"])
	result["armored"] = resolve_armored(hit["collider"], float(ctx.get("armor_override", -1.0)))
	result["damage"] = gun.damage_for(result["distance_m"], result["zone"], result["armored"]) * pen_mult
	return result

## Resolve every pellet of one shell (shotguns; pellet_count 1 =
## the single-bullet path, identical result). Each pellet gets its
## own deterministic seed and the gun's pellet cone added to the
## state spread in ctx ("ads" picks the ADS cone). Returns one
## result Dictionary per pellet, same shape as resolve_shot, each
## tagged "pellet_index". Damage is per pellet (GunData.base_damage).
static func resolve_pellets(gun: GunData, ctx: Dictionary) -> Array:
	var count := maxi(gun.pellet_count, 1)
	var cone: float = gun.pellet_spread_ads_deg if bool(ctx.get("ads", false)) \
		else gun.pellet_spread_hip_deg
	var out: Array = []
	for i in count:
		var pctx := ctx.duplicate()
		pctx["spread_deg"] = float(ctx.get("spread_deg", 0.0)) + cone
		pctx["seed_value"] = int(ctx.get("seed_value", 0)) * 131 + i * 1009
		var r := resolve_shot(gun, pctx)
		r["pellet_index"] = i
		out.append(r)
	return out


## Server-side re-raycast of a client's claimed gun hit (anti-cheat).
## The client claims it hit <target_body> at <hit_pos> from <origin>;
## the server casts that exact segment again against ITS world +
## hitboxes and decides what actually happened:
##   - first thing struck is the target's hitbox/body -> ok, zone is
##     the SERVER's zone (a claimed headshot that re-rays into the
##     torso is downgraded by the caller, never upgraded by claim);
##   - a wall/other body is struck first -> rejected, unless the
##     cover is thinner than the gun's penetration_depth_m (measured
##     by a backward ray from the claimed hit point, so a thick wall
##     cannot be "penetrated" by starting the continuation ray
##     inside it) and the continuation reaches the target;
##   - nothing is struck (rig pose / interpolation drift between the
##     client's puppet and the server's) -> geometric fallback: ok
##     only if the segment passes within tolerance of the target's
##     capsule axis AND a world-only ray to that axis point is
##     unoccluded. Zone then comes from the claimed hit height, with
##     head requiring the point inside the head sphere.
## Returns {ok: bool, zone: String, penetrated: bool, reason: String}.
const SERVER_RAY_AXIS_TOLERANCE_M := 0.55 # capsule r 0.4 + interp/lag slack
const SERVER_HEAD_CENTER_Y := 1.62
const SERVER_HEAD_RADIUS_M := 0.30 # head capsule r 0.12 + slack

static func validate_server_ray(space: PhysicsDirectSpaceState3D,
		origin: Vector3, hit_pos: Vector3, target_body: Node,
		target_pos: Vector3, exclude: Array, gun: GunData) -> Dictionary:
	var reject := {"ok": false, "zone": "torso", "penetrated": false, "reason": ""}
	if space == null:
		reject["reason"] = "no_space"
		return reject
	var seg: Vector3 = hit_pos - origin
	var seg_len: float = seg.length()
	if seg_len <= 0.001:
		reject["reason"] = "degenerate_ray"
		return reject
	var dir: Vector3 = seg / seg_len
	# Cast a little past the claimed point: the claimed point is on
	# the client's hitbox surface, the server's may sit cm behind it.
	var hit := _ray(space, origin, hit_pos + dir * 0.35, exclude)
	if not hit.is_empty():
		hit = _prioritize_zone(space, origin, dir,
			seg_len + 0.35, exclude, hit)
		var collider: Object = hit["collider"]
		if _is_target_collider(collider, target_body):
			return {"ok": true, "zone": resolve_zone(collider, ""),
				"penetrated": false, "reason": "server_ray_target"}
		if _is_damageable(collider):
			# Someone/something else's hitbox ate the shot first.
			reject["reason"] = "blocked_by_other_body"
			return reject
		# World cover first: penetration only through genuinely thin
		# cover. Backward ray from the claimed hit finds the cover's
		# far face; thickness = segment - entry - exit gap.
		if gun == null or gun.penetration_depth_m <= 0.0:
			reject["reason"] = "occluded"
			return reject
		var entry_dist: float = origin.distance_to(hit["position"])
		var back := _ray_world_only(space, hit_pos, origin, exclude)
		if back.is_empty():
			reject["reason"] = "occluded"
			return reject
		var exit_gap: float = hit_pos.distance_to(back["position"])
		var thickness: float = seg_len - entry_dist - exit_gap
		if thickness > gun.penetration_depth_m + 0.05:
			reject["reason"] = "occluded_thick_cover"
			return reject
		var exit_origin: Vector3 = (back["position"] as Vector3) + dir * 0.02
		var hit2 := _ray(space, exit_origin, hit_pos + dir * 0.35, exclude)
		if hit2.is_empty() or not _is_target_collider(hit2["collider"], target_body):
			# Thin cover, but the server's target is not behind the
			# claimed point: fall through to the geometric check.
			pass
		else:
			return {"ok": true, "zone": resolve_zone(hit2["collider"], ""),
				"penetrated": true, "reason": "server_ray_penetrated"}
	# Geometric fallback (pose/interp drift): segment must pass near
	# the target capsule axis, with clear world LOS to that point.
	var axis_a: Vector3 = target_pos + Vector3(0.0, 0.25, 0.0)
	var axis_b: Vector3 = target_pos + Vector3(0.0, 1.65, 0.0)
	var closest: Vector3 = _closest_point_on_segment_to_segment(
		origin, hit_pos, axis_a, axis_b)
	if closest.distance_to(_closest_point_on_segment(closest, axis_a, axis_b)) \
			> SERVER_RAY_AXIS_TOLERANCE_M:
		reject["reason"] = "ray_misses_target"
		return reject
	var axis_point: Vector3 = _closest_point_on_segment(closest, axis_a, axis_b)
	var los := _ray_world_only(space, origin, axis_point, exclude)
	if not los.is_empty() and origin.distance_to(los["position"]) \
			< origin.distance_to(axis_point) - SERVER_RAY_AXIS_TOLERANCE_M:
		reject["reason"] = "occluded"
		return reject
	var head_center: Vector3 = target_pos + Vector3(0.0, SERVER_HEAD_CENTER_Y, 0.0)
	var zone := "head" if hit_pos.distance_to(head_center) <= SERVER_HEAD_RADIUS_M else "torso"
	return {"ok": true, "zone": zone, "penetrated": false,
		"reason": "geometric_fallback"}


## Phase 9 lag-comp validation: the claimed segment against the
## target's REWOUND hitbox capsules (LagCompensation sample: where
## the target was when the shooter saw it), with the world checked
## at today's geometry (cover does not move). The caller excludes
## the target's CURRENT body/hitboxes from <exclude> — the body is
## somewhere else now and must not block its own past pose — while
## other bodies and walls still block. Zone priority matches the
## live ray: the highest-rank capsule the segment passes through
## wins (arm in front of chest resolves chest). Thin-cover
## penetration is measured the same way as validate_server_ray.
## Pose/interp slack: capsule radius + REWIND_POSE_SLACK_M.
## Returns {ok, zone, penetrated, reason} like validate_server_ray.
const REWIND_POSE_SLACK_M := 0.10

## Stance axis profiles for the no-capsule fallback + the hit-point
## gate (lag-comp slide audit G2/G3): stance ->
## Vector4(axis_low_y, axis_high_y, head_center_y, axis_tolerance_m),
## heights relative to the sample position (feet). The fallback used
## to be standing-height (0.25..1.65, head 1.62) for every stance, so
## a prone/sliding target behind ~0.9 m low cover could be falsely
## accepted by a ray at y=1.3 clearing the cover — segments are
## empty exactly when the puppet is >3 m from validation or its
## stance mismatched (G4), i.e. most likely mid slide/dive. Axis
## tops follow the pose heights (slide capsule 0.9 m, prone collider
## 0.68 m / view 0.5 m, crouch view 1.2 m); low-stance tolerance is
## chest-capsule radius x stance scale + pose slack (~0.32), NOT the
## standing 0.55 — at 0.55 a y=1.3 ray still passes within tolerance
## of the slide axis top (0.9) and the false accept survives.
const STANCE_AXIS_PROFILES := {
	PlayerSnapshot.Stance.STAND: Vector4(0.25, 1.65, 1.62, 0.55),
	PlayerSnapshot.Stance.CROUCH: Vector4(0.25, 1.25, 1.15, 0.45),
	PlayerSnapshot.Stance.SLIDE: Vector4(0.20, 0.90, 0.65, 0.32),
	PlayerSnapshot.Stance.PRONE: Vector4(0.15, 0.55, 0.45, 0.32),
}
## Head-sphere radius per stance for the fallback zone call; low
## stances shrink with their capsules (see Hitboxes.STANCE_SCALE).
const STANCE_HEAD_RADIUS_M := {
	PlayerSnapshot.Stance.STAND: 0.30,
	PlayerSnapshot.Stance.CROUCH: 0.25,
	PlayerSnapshot.Stance.SLIDE: 0.20,
	PlayerSnapshot.Stance.PRONE: 0.18,
}
## Slack above the stance axis top for NetManager's hit-point gate:
## capsule caps + interp drift. Standing cap = 1.65+0.5 = 2.15 m
## (was a flat 2.3 for every stance — a prone head is ~0.45 m).
const STANCE_HIT_CAP_SLACK_M := 0.5

## Axis profile for a recorded sample. Keyed off stance AND
## movement_state: a DIVE sample recorded before dive had a stance
## (or by a legacy peer) still gets the prone profile.
static func stance_axis_profile(stance: int,
		movement_state: int = -1) -> Vector4:
	if movement_state == CharacterAnimation.RemoteState.DIVE:
		return STANCE_AXIS_PROFILES[PlayerSnapshot.Stance.PRONE]
	return STANCE_AXIS_PROFILES.get(stance,
		STANCE_AXIS_PROFILES[PlayerSnapshot.Stance.STAND])

## Effective stance for profile lookups (DIVE folds to PRONE).
static func effective_stance(stance: int,
		movement_state: int = -1) -> int:
	if movement_state == CharacterAnimation.RemoteState.DIVE:
		return PlayerSnapshot.Stance.PRONE
	return stance if STANCE_AXIS_PROFILES.has(stance) \
		else PlayerSnapshot.Stance.STAND

## Highest claimed hit-point height (relative to target position)
## the gate accepts for this stance.
static func stance_hit_cap_y(stance: int,
		movement_state: int = -1) -> float:
	return stance_axis_profile(stance, movement_state).y \
		+ STANCE_HIT_CAP_SLACK_M

static func validate_rewound_ray(space: PhysicsDirectSpaceState3D,
		origin: Vector3, hit_pos: Vector3, sample: Dictionary,
		exclude: Array, gun: GunData) -> Dictionary:
	var reject := {"ok": false, "zone": "torso",
		"penetrated": false, "reason": ""}
	if sample.is_empty():
		reject["reason"] = "no_history_sample"
		return reject
	var seg: Vector3 = hit_pos - origin
	var seg_len: float = seg.length()
	if seg_len <= 0.001:
		reject["reason"] = "degenerate_ray"
		return reject
	var dir: Vector3 = seg / seg_len
	var ray_end: Vector3 = hit_pos + dir * 0.35
	# Capsule pass: closest approach of the ray segment to each
	# rewound capsule axis.
	var best_zone := ""
	var best_rank := -1
	var best_point := Vector3.ZERO
	var best_dist := INF
	for box in sample.get("hitboxes", []):
		var a: Vector3 = box["a"]
		var b: Vector3 = box["b"]
		var radius: float = float(box["radius"]) + REWIND_POSE_SLACK_M
		var on_ray: Vector3 = _closest_point_on_segment_to_segment(
			origin, ray_end, a, b)
		var on_axis: Vector3 = _closest_point_on_segment(on_ray, a, b)
		var dist: float = on_ray.distance_to(on_axis)
		if dist > radius:
			continue
		var zone := String(box["zone"])
		var rank: int = ZONE_RANK.get(zone, 0)
		if rank > best_rank or (rank == best_rank and dist < best_dist):
			best_zone = zone
			best_rank = rank
			best_point = on_axis
			best_dist = dist
	if best_zone.is_empty() and not (sample.get("hitboxes", []) as Array).is_empty():
		# Capsules were recorded and the segment struck none of
		# them: a miss then is a miss, no axis-tolerance rescue.
		reject["reason"] = "rewound_ray_misses_target"
		return reject
	if best_zone.is_empty():
		# No recorded capsules: fall back to capsule-axis geometry
		# around the rewound position, sized by the sample's STANCE
		# (audit G2) — a prone/slide/dive axis, head centre and
		# tolerance, never the standing column. A ray over low
		# cover at standing height misses a low axis by more than
		# the low-stance tolerance and rejects.
		var target_pos: Vector3 = sample.get("position", Vector3.ZERO)
		var stance := int(sample.get("stance",
			PlayerSnapshot.Stance.STAND))
		var move_state := int(sample.get("movement_state", -1))
		var profile := stance_axis_profile(stance, move_state)
		var eff_stance := effective_stance(stance, move_state)
		var axis_a: Vector3 = target_pos + Vector3(0.0, profile.x, 0.0)
		var axis_b: Vector3 = target_pos + Vector3(0.0, profile.y, 0.0)
		var on_ray2: Vector3 = _closest_point_on_segment_to_segment(
			origin, ray_end, axis_a, axis_b)
		var on_axis2: Vector3 = _closest_point_on_segment(
			on_ray2, axis_a, axis_b)
		if on_ray2.distance_to(on_axis2) > profile.w:
			reject["reason"] = "rewound_ray_misses_target"
			return reject
		var head_center: Vector3 = target_pos \
			+ Vector3(0.0, profile.z, 0.0)
		var head_radius: float = STANCE_HEAD_RADIUS_M.get(
			eff_stance, SERVER_HEAD_RADIUS_M)
		# Low stances: head and chest centres sit closer vertically
		# than the head radius (prone 0.45 vs chest ~0.35), so the
		# sphere alone would call every chest ray a headshot. A
		# low-stance head call also needs the claimed point at or
		# above head-centre height.
		var head_ok := hit_pos.distance_to(head_center) <= head_radius \
			and (eff_stance == PlayerSnapshot.Stance.STAND \
				or hit_pos.y >= head_center.y - 0.02)
		best_zone = "head" if head_ok else "torso"
		best_point = on_axis2
	# World/body occlusion between shooter and the rewound capsule:
	# first thing struck along the segment (target's current body
	# excluded by the caller) must not be cover or another body
	# short of the capsule point, thin-cover penetration aside.
	if space != null:
		var hit := _ray(space, origin, ray_end, exclude)
		if not hit.is_empty():
			var hit_dist: float = origin.distance_to(hit["position"])
			var capsule_dist: float = origin.distance_to(best_point)
			if hit_dist < capsule_dist - SERVER_RAY_AXIS_TOLERANCE_M:
				if _is_damageable(hit["collider"]) \
						or hit["collider"] is Hitbox:
					reject["reason"] = "blocked_by_other_body"
					return reject
				if gun == null or gun.penetration_depth_m <= 0.0:
					reject["reason"] = "occluded"
					return reject
				var back := _ray_world_only(space, best_point,
					origin, exclude)
				if back.is_empty():
					reject["reason"] = "occluded"
					return reject
				var thickness: float = capsule_dist - hit_dist \
					- best_point.distance_to(back["position"])
				if thickness > gun.penetration_depth_m + 0.05:
					reject["reason"] = "occluded_thick_cover"
					return reject
				return {"ok": true, "zone": best_zone,
					"penetrated": true,
					"reason": "rewound_ray_penetrated"}
	return {"ok": true, "zone": best_zone, "penetrated": false,
		"reason": "rewound_ray_target"}

## Zone priority (Patrick 2026-12-17, Blood Strike-style mechanism,
## clean-room): arms holding a rifle sit in front of the chest, so
## a centre-mass ray used to resolve "limb". If the first hit is a
## low-priority zone, look a short way further along the SAME ray:
## a higher-priority zone of the SAME character (head > chest >
## abdomen > limb) wins. A limb with nothing vital behind it, a
## wall, or another character still resolves exactly as before.
const ZONE_RANK := {"head": 8, "neck": 7, "chest": 6, "abdomen": 5,
	"upper_arm": 4, "thigh": 3, "lower_arm": 2, "calf": 1,
	"hand": 0, "limb": 0}
const ZONE_PRIORITY_LOOKAHEAD_M := 0.45

static func _prioritize_zone(space: PhysicsDirectSpaceState3D,
		origin: Vector3, dir: Vector3, range_m: float,
		exclude: Array, hit: Dictionary) -> Dictionary:
	var first: Object = hit["collider"]
	if not (first is Hitbox):
		return hit
	var first_box := first as Hitbox
	var best := hit
	var best_rank: int = ZONE_RANK.get(first_box.zone, 0)
	if best_rank >= 8:
		return hit
	var first_dist: float = origin.distance_to(hit["position"])
	var ex: Array = exclude.duplicate()
	ex.append(first_box.get_rid())
	for i in range(4):
		var next := _ray(space, origin,
			origin + dir * minf(range_m, first_dist + ZONE_PRIORITY_LOOKAHEAD_M), ex)
		if next.is_empty():
			break
		var collider: Object = next["collider"]
		if not (collider is Hitbox):
			break # cover / another body behind the limb: limb stands
		var box := collider as Hitbox
		if box.owner_body != first_box.owner_body \
				and box.damage_target != first_box.damage_target:
			break # a different character behind: first hit stands
		var rank: int = ZONE_RANK.get(box.zone, 0)
		if rank > best_rank:
			best = next
			best_rank = rank
			if best_rank >= 8:
				break
		ex.append(box.get_rid())
	return best

static func _is_target_collider(collider: Object, target_body: Node) -> bool:
	if collider == null or target_body == null:
		return false
	if collider == target_body:
		return true
	if collider is Hitbox:
		var box := collider as Hitbox
		return box.owner_body == target_body or box.damage_target == target_body
	return false

static func _ray_world_only(space: PhysicsDirectSpaceState3D,
		from: Vector3, to: Vector3, exclude: Array) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = WORLD_LAYER_BIT
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var ex: Array[RID] = []
	for rid in exclude:
		ex.append(rid)
	query.exclude = ex
	return space.intersect_ray(query)

static func _closest_point_on_segment(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab: Vector3 = b - a
	var denom: float = ab.length_squared()
	if denom <= 0.000001:
		return a
	return a + ab * clampf((p - a).dot(ab) / denom, 0.0, 1.0)

## Closest point on segment a1-b1 to segment a2-b2 (sampled refine:
## exact enough for a tolerance check, no matrix solve needed).
static func _closest_point_on_segment_to_segment(
		a1: Vector3, b1: Vector3, a2: Vector3, b2: Vector3) -> Vector3:
	var best: Vector3 = a1
	var best_d := INF
	for i in range(17):
		var p: Vector3 = a1.lerp(b1, float(i) / 16.0)
		var d: float = p.distance_to(_closest_point_on_segment(p, a2, b2))
		if d < best_d:
			best_d = d
			best = p
	# Refine around the best sample.
	var step: float = a1.distance_to(b1) / 16.0
	for i in range(9):
		var t: float = clampf((best - a1).length() / maxf(a1.distance_to(b1), 0.001)
			+ (float(i) - 4.0) * step / maxf(a1.distance_to(b1), 0.001) * 0.25, 0.0, 1.0)
		var p2: Vector3 = a1.lerp(b1, t)
		var d2: float = p2.distance_to(_closest_point_on_segment(p2, a2, b2))
		if d2 < best_d:
			best_d = d2
			best = p2
	return best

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

## Struck material for impact sound/FX: explicit meta/group wins,
## then name heuristics (containers/barrels metal, crates wood,
## floor/walls/barriers concrete). Damageable bodies = "flesh"
## (hit-variant sound owns those, no world impact clank).
static func resolve_surface(collider: Object) -> String:
	if collider == null:
		return "concrete"
	if _is_damageable(collider) or collider is Hitbox:
		return "flesh"
	if collider is Node:
		var node := collider as Node
		var n: Node = node
		while n != null:
			if n.has_meta("surface"):
				return TryHardsAudioManager.impact_surface(String(n.get_meta("surface")))
			for group in n.get_groups():
				if String(group).begins_with("surface_"):
					return TryHardsAudioManager.impact_surface(String(group).trim_prefix("surface_"))
			n = n.get_parent()
		return TryHardsAudioManager.impact_surface(node.name)
	return "concrete"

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

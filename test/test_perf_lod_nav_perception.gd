## Perf pass 2026-12-15: animation LOD sized for the 46x22 m map,
## pre-baked navmesh (the runtime bake shipped EMPTY), bot
## perception stagger + LOS ray early-outs. Every claim here is
## measured: tick counts, ray counts, polygon/path checks.
extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

const DT := 1.0 / 60.0
const RIG_PATH := "res://assets/characters/character-ual-standard.glb"

func _make_body(is_owner: bool = false) -> Dictionary:
	var body := CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	add_child_autofree(body)
	var anim := CharacterAnimation.new()
	body.add_child(anim)
	anim.setup(load(RIG_PATH),
		SharedAnimLibraries.shared_library("extra"), null)
	var wm := WorldModel.new()
	wm.name = "WorldModel"
	body.add_child(wm)
	wm.setup(anim, body, body, is_owner)
	return {"body": body, "anim": anim, "wm": wm}

func _make_bare_bot(pos: Vector3) -> BotController:
	var bot := BotController.new()
	bot.collision_layer = 2
	bot.collision_mask = 1
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(shape)
	bot.init_bot(BotController.BotPattern.WALK, pos, 180.0)
	add_child_autofree(bot)
	return bot

func _make_wall(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	add_child_autofree(body)

# --- Animation LOD -----------------------------------------------------

func test_lod_tiers_engage_inside_the_played_map() -> void:
	FeelAdaptiveQuality.current_level = 2 # High + few bots: legacy distances
	WorldModel.bot_count = 4
	var rig := _make_body()
	var wm: WorldModel = rig["wm"]
	# ArenaNeon is 46x22 m (diagonal ~51 m): every tier must be
	# reachable at real in-map camera distances.
	assert_eq(wm.update_lod(12.0), 0, "close fight: full rate")
	assert_eq(wm.update_lod(25.0), 1, "mid-arena: 30 Hz tier")
	assert_eq(wm.update_lod(45.0), 2, "cross-map: 15 Hz tier")
	assert_lt(WorldModel.LOD_FAR_DISTANCE, 51.0,
		"far tier reachable inside the map diagonal")
	# Measured pose ticks over a simulated second at cross-map range.
	var before := wm.anim_ticks()
	for i in 60:
		wm.tick_animation(DT)
	var far_ticks := wm.anim_ticks() - before
	print("[PERF] anim ticks/s at 45 m: %d (full rate would be 60)" % far_ticks)
	assert_between(far_ticks, 13, 17, "~15 pose ticks/s cross-map")
	# Hitbox refresh is gated with the pose in reduced tiers.
	assert_false(wm.hitboxes.is_processing(),
		"hitboxes refresh on anim tick, not every frame, when far")
	wm.update_lod(5.0)
	assert_false(wm.hitboxes.is_processing(),
		"hitboxes refresh on tick_animation rate, never per-frame process")
	# Merged body: one visible draw, slots hidden (20-bot draws).
	assert_not_null(wm.merged_body(), "bot body merged to one mesh")
	assert_true(wm.merged_body().visible, "merged body visible")
	assert_false(wm.slot_mesh("torso").visible, "slot meshes hidden behind merged")
	FeelAdaptiveQuality.current_level = 1

func test_owner_never_lods() -> void:
	var rig := _make_body(true)
	var wm: WorldModel = rig["wm"]
	assert_eq(wm.update_lod(100.0), 0, "owner stays full rate at any distance")
	assert_eq(wm.anim_rate_hz(), 0.0, "owner anim rate is full")

# --- Pre-baked navmesh ---------------------------------------------------

func test_neon_navmesh_prebaked_and_paths() -> void:
	var t0 := Time.get_ticks_usec()
	var arena := ArenaNeon.build_arena(self)
	autofree(arena) # else arena colliders leak into later tests
	var build_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var region := arena.find_child("NavRegion", true, false) as NavigationRegion3D
	assert_not_null(region, "arena has a nav region")
	var nav := region.navigation_mesh
	print("[PERF] build_arena %.2f ms, navmesh polys=%d verts=%d baking=%s" % [
		build_ms, nav.get_polygon_count(), nav.get_vertices().size(),
		str(region.is_baking())])
	assert_gt(nav.get_polygon_count(), 100,
		"pre-baked navmesh has real polygons (runtime bake shipped 0)")
	assert_false(region.is_baking(), "no runtime bake at startup")
	var map := region.get_navigation_map()
	# Navigation map sync lands on a process/physics frame after
	# the region enters the tree; poll briefly instead of assuming.
	for i in 60:
		await get_tree().physics_frame
		NavigationServer3D.map_force_update(map)
		if NavigationServer3D.map_get_iteration_id(map) > 0 \
				and NavigationServer3D.map_get_closest_point(
				map, Vector3(-25.5, 0.0, -15.5)).distance_to(
				Vector3(-25.5, 0.0, -15.5)) < 0.6:
			break
	for s in ArenaNeon.get_spawn_points():
		var closest := NavigationServer3D.map_get_closest_point(map, s)
		assert_lt(s.distance_to(closest), 0.6,
			"spawn %s sits on the navmesh" % str(s))
	var path := NavigationServer3D.map_get_path(map,
		Vector3(-25.5, 0.0, -15.5), Vector3(25.5, 0.0, 15.5), true)
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i].distance_to(path[i - 1])
	print("[PERF] NW->SE nav path: %d points, %.1f m" % [path.size(), length])
	assert_gt(path.size(), 2, "corner-to-corner path exists")
	assert_between(length, 55.0, 95.0,
		"path routes around cover (straight line is 59.7 m)")

# --- Perception stagger + ray counts -------------------------------------

func test_perception_phases_never_collide() -> void:
	var bots: Array[BotController] = []
	for slot in 4:
		var bot := _make_bare_bot(Vector3(float(slot) * 5.0, 0.9, 0.0))
		bot.set_perception_phase(slot)
		bot.set_physics_process(false) # manual _perceive stepping only
		bot.set_process(false)
		bots.append(bot)
	await get_tree().physics_frame
	var max_per_tick := 0
	for tick in 12:
		var swept := 0
		for bot in bots:
			var before := bot.perception_ticks()
			bot._perceive(DT)
			if bot.perception_ticks() > before:
				swept += 1
		max_per_tick = maxi(max_per_tick, swept)
	print("[PERF] perception sweeps: max %d bot(s) per tick over 12 ticks" % max_per_tick)
	assert_eq(max_per_tick, 1, "4 bots sweep on 4 different ticks, never together")
	for bot in bots:
		assert_eq(bot.perception_ticks(), 2,
			"each bot still sweeps every 0.1 s (2 in 12 ticks)")

func test_los_early_out_ray_counts() -> void:
	var rig := _make_body()
	var wm: WorldModel = rig["wm"]
	for i in 30:
		(rig["anim"] as CharacterAnimation).drive_remote(
			0.0, CharacterAnimation.RemoteState.IDLE)
		await get_tree().physics_frame
	var space := (rig["body"] as Node3D).get_world_3d().direct_space_state
	var eye := Vector3(0.0, 1.6, -8.0)
	# Open ground: chest-first settles {any, chest} in one ray.
	var before := WorldModel.perf_ray_count
	var los := wm.los_any_chest(space, eye)
	var open_rays := WorldModel.perf_ray_count - before
	before = WorldModel.perf_ray_count
	var full := wm.line_of_sight(space, eye)
	var full_rays := WorldModel.perf_ray_count - before
	before = WorldModel.perf_ray_count
	var chest := wm.chest_visible(space, eye)
	var chest_rays := WorldModel.perf_ray_count - before
	print("[PERF] LOS rays open: any_chest=%d full3=%d chest_only=%d" % [
		open_rays, full_rays, chest_rays])
	assert_true(los["any"] and los["chest"], "open target seen, chest seen")
	assert_eq(open_rays, 1, "open-ground perception costs 1 ray, not 3")
	assert_eq(full_rays, 3, "full three-point LOS still 3 rays")
	assert_true(chest, "chest gate sees open chest")
	assert_eq(chest_rays, 1, "fire gate costs 1 ray per tick, not 3")
	assert_eq(bool(full["chest"]), bool(los["chest"]),
		"early-out agrees with full LOS on chest")
	# Waist wall: chest blocked, head visible — any/chest must
	# still agree with the full three-point answer.
	_make_wall(Vector3(0.0, 0.55, -4.0), Vector3(4.0, 1.1, 0.2))
	await get_tree().physics_frame
	await get_tree().physics_frame
	los = wm.los_any_chest(space, eye)
	full = wm.line_of_sight(space, eye)
	assert_eq(bool(los["any"]), bool(full["any"]),
		"behind waist wall: any agrees with full LOS")
	assert_eq(bool(los["chest"]), bool(full["chest"]),
		"behind waist wall: chest agrees with full LOS")
	assert_true(los["any"], "head over the wall still perceived")

func test_cover_search_early_exit_and_worst_case() -> void:
	var bot := _make_bare_bot(Vector3(0.0, 0.9, 0.0))
	await get_tree().physics_frame
	# No cover anywhere: full 48-ray worst case, returns false
	# (call site now cools down 0.5 s instead of retrying per tick).
	var before := BotController.perf_ray_count
	assert_false(bot._find_cover(Vector3(0.0, 1.4, -10.0)),
		"open ground has no cover")
	assert_eq(BotController.perf_ray_count - before, 48,
		"no-cover worst case is the full ring search")
	# Wall 2 m toward the threat: inner ring (r=4) has cover, so
	# outer rings are never rayed.
	_make_wall(Vector3(0.0, 1.5, -2.0), Vector3(20.0, 3.0, 0.5))
	await get_tree().physics_frame
	await get_tree().physics_frame
	before = BotController.perf_ray_count
	assert_true(bot._find_cover(Vector3(0.0, 1.4, -10.0)),
		"cover found behind the wall")
	var rays := BotController.perf_ray_count - before
	print("[PERF] cover search rays with near cover: %d (was always 48)" % rays)
	assert_eq(rays, 16, "inner-ring cover exits before outer rings")

func test_lod_hysteresis_no_thrash_at_thresholds() -> void:
	FeelAdaptiveQuality.current_level = 2
	WorldModel.bot_count = 4
	var rig := _make_body()
	var wm: WorldModel = rig["wm"]
	assert_eq(wm.update_lod(17.0), 0, "below entry: full rate")
	assert_eq(wm.update_lod(18.5), 1, "crossing 18 m enters mid")
	# Hovering across the entry line must hold the tier.
	for d in [17.5, 18.5, 17.2, 18.2, 16.5]:
		assert_eq(wm.update_lod(d), 1,
			"hover at %.1f m holds mid tier (no thrash)" % d)
	assert_eq(wm.update_lod(15.5), 0, "below 16 m exit: full rate again")
	assert_eq(wm.update_lod(17.5), 0, "17.5 m does not re-enter mid")
	assert_eq(wm.update_lod(33.0), 2, "crossing 32 m enters far")
	for d in [31.0, 33.0, 29.5, 30.0]:
		assert_eq(wm.update_lod(d), 2,
			"hover at %.1f m holds far tier (no slot popping)" % d)
	assert_false(wm.slot_mesh("gloves").visible,
		"slots stay hidden behind merged body at far tier")
	assert_eq(wm.update_lod(28.0), 1, "below 29 m exit: back to mid")
	assert_true(wm.merged_body().visible, "merged body visible in mid")
	assert_eq(wm.update_lod(10.0), 0, "close: full rate")
	# Many bots / Low pulls tiers in (Patrick: many bots lag).
	WorldModel.bot_count = 20
	assert_eq(wm.update_lod(10.0), 1, "20 bots: 10 m is mid tier")
	assert_eq(wm.update_lod(20.0), 2, "20 bots: 20 m is far tier")
	WorldModel.bot_count = 4
	FeelAdaptiveQuality.current_level = 0
	assert_eq(wm.anim_rate_hz(), 10.0, "Low far anim 10 Hz")
	FeelAdaptiveQuality.current_level = 1

func test_outfit_reapply_deduped() -> void:
	var rig := _make_body()
	var wm: WorldModel = rig["wm"]
	# setup() already applied "default"; re-applying the worn
	# outfit (the old spawn path did it 2-3x per bot) is a no-op.
	var before := WorldModel.perf_outfit_applies
	wm.apply_outfit_by_id("default")
	wm.apply_outfit_by_id("default")
	assert_eq(WorldModel.perf_outfit_applies, before,
		"same-outfit re-apply does no work")
	wm.apply_outfit_by_id("desert")
	assert_eq(WorldModel.perf_outfit_applies, before + 1,
		"changing outfit applies once")
	wm.apply_outfit_by_id("desert")
	assert_eq(WorldModel.perf_outfit_applies, before + 1,
		"re-applying the new outfit is deduped too")
	assert_eq(wm.outfit_id, "desert", "wearing desert")

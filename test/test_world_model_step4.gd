## ENGINE-SPEC §6/§10 Step 4 tests: WorldModel modular slots +
## outfits, own-player shadow-only visibility + legs layer, snapshot
## interpolation (100 ms / extrapolate 150 ms / freeze), bone-following
## hitboxes with zone damage through ShotPipeline, stance shrink,
## pitch aim-offset + muzzle marker, direction-aware ladder, LOS
## 3-point helper, distance LOD + anim rates, audio radii + wall
## low-pass, ItemDB registry, hit feedback variants.
extends GutTest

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
		load("res://assets/characters/ual_library.tres") as AnimationLibrary, null)
	(anim.get_child(0) as Node3D).rotation.y = PI
	anim.anim_tree.process_callback = AnimationTree.ANIMATION_PROCESS_PHYSICS
	var wm := WorldModel.new()
	wm.name = "WorldModel"
	body.add_child(wm)
	wm.setup(anim, body, body, is_owner)
	return {"body": body, "anim": anim, "wm": wm}

func _drive(anim: CharacterAnimation, frames: int, speed: float = 0.0,
		state: int = CharacterAnimation.RemoteState.IDLE,
		pitch: float = 0.0) -> void:
	for i in frames:
		anim.drive_remote(speed, state, false, Vector2(0.0, 1.0), pitch)
		await get_tree().physics_frame

func _shoot_at(box: Hitbox, from_offset: Vector3, exclude: Array = []) -> Dictionary:
	var gun := GunData.load_for_kind(WeaponDefs.WeaponKind.AK)
	var from: Vector3 = box.global_position + from_offset
	var basis := Basis.looking_at((box.global_position - from).normalized(), Vector3.UP)
	return ShotPipeline.resolve_shot(gun, {
		"origin": from, "basis": basis, "spread_deg": 0.0, "seed_value": 7,
		"space": box.get_world_3d().direct_space_state,
		"exclude": exclude, "range_m": 50.0})

# --- ItemDB (§1) -------------------------------------------------------

func test_item_db_registry() -> void:
	var db := TryHardsItemDB.new()
	add_child_autofree(db)
	db.reload()
	print("[STEP4] ItemDB guns=%s outfits=%s" % [db.gun_ids(), db.outfit_ids()])
	assert_eq(db.gun_ids(), ["ak47", "glock", "mp5"] as Array[String], "guns discovered from .tres dir")
	assert_true(db.has_outfit("default") and db.has_outfit("desert") and db.has_outfit("night"),
		"outfits discovered from .tres dir")
	assert_not_null(db.gun("ak47"), "gun by id")
	assert_eq(db.outfit("no_such_outfit").outfit_id, "default", "unknown outfit falls back to default")
	var supp := db.attachment("muzzle", "suppressor")
	assert_not_null(supp, "suppressor attachment registered")
	assert_eq(supp.slot, "muzzle", "attachment slot is the §4 name")
	assert_not_null(db.attachment("grip", "vertical_grip"), "historic grip key maps to underbarrel")
	assert_eq(db.attachment("grip", "vertical_grip").slot, "underbarrel")
	# Adding an outfit is data-only: register + apply, no code change.
	var custom := OutfitData.new()
	custom.outfit_id = "test_custom"
	custom.display_name = "Test"
	custom.slot_colors = {"torso": Color(1, 0, 0)}
	assert_eq(custom.validate().size(), 0, "custom outfit validates")
	db.register_outfit(custom)
	assert_true(db.has_outfit("test_custom"), "registered outfit is in the DB")
	# Loadout outfit persistence round-trip.
	var loadout := Loadout.default_loadout()
	loadout.outfit_id = "night"
	assert_eq(Loadout.from_dict(loadout.to_dict()).outfit_id, "night", "outfit survives save/load")
	# Suppressor detection for the §6 gunshot radius.
	assert_false(TryHardsItemDB.is_suppressed(loadout, WeaponDefs.WeaponKind.AK))
	loadout.set_attachment(WeaponDefs.WeaponKind.AK, "muzzle", "suppressor")
	assert_true(TryHardsItemDB.is_suppressed(loadout, WeaponDefs.WeaponKind.AK))

# --- Snapshot interpolation (§6) ---------------------------------------

func test_snapshot_buffer_interpolation_and_loss() -> void:
	var buffer := PlayerSnapshot.Buffer.new()
	# 20 Hz stream, sprint 5.5 m/s toward -Z for 1 s.
	for i in 21:
		var snap := PlayerSnapshot.new()
		snap.time = i * 0.05
		snap.position = Vector3(0, 0, -5.5 * snap.time)
		snap.yaw = 0.0
		snap.speed = 5.5
		buffer.push(snap)
	# Render at 60 fps from t=0.1: no frame jump over 0.1 m.
	var prev := Vector3.ZERO
	var max_jump := 0.0
	var first := true
	for frame in 55:
		var now := 0.1 + frame / 60.0
		var sample := buffer.sample(now)
		if not first:
			max_jump = maxf(max_jump, sample.position.distance_to(prev))
		prev = sample.position
		first = false
	print("[STEP4] interp max frame jump %.4f m at 5.5 m/s" % max_jump)
	assert_lt(max_jump, 0.1, "no position jump over 0.1 m between frames (§10)")
	# 100 ms behind: at now=1.0 the render position is t=0.9's.
	var behind := buffer.sample(1.0)
	assert_almost_eq(behind.position.z, -5.5 * 0.9, 0.01, "rendered 100 ms behind newest")
	# Packet loss: extrapolate at most 150 ms past the last snapshot
	# (t=1.0, z=-5.5), then freeze exactly.
	var extra := buffer.sample(1.0 + 0.1 + 0.1) # render t=1.1: 100 ms extra
	assert_almost_eq(extra.position.z, -5.5 - 5.5 * 0.1, 0.01, "extrapolates on packet loss")
	var frozen1 := buffer.sample(2.0)
	var frozen2 := buffer.sample(3.0)
	assert_almost_eq(frozen1.position.z, -5.5 - 5.5 * 0.15, 0.01, "extrapolation capped at 150 ms")
	assert_eq(frozen1.position, frozen2.position, "frozen after the extrapolation cap")
	# Out-of-order packets are dropped, never rewind the stream.
	var stale := PlayerSnapshot.new()
	stale.time = 0.5
	stale.position = Vector3(99, 0, 99)
	buffer.push(stale)
	assert_eq(buffer.newest().time, 1.0, "stale snapshot dropped")

# --- WorldModel slots + outfits (§6) -----------------------------------

func test_world_model_slots_and_outfit() -> void:
	var rig := _make_body()
	var wm: WorldModel = rig["wm"]
	await _drive(rig["anim"], 5)
	print("[STEP4] geometry slots=%s" % [wm.geometry_slots()])
	for slot in OutfitData.GEOMETRY_SLOTS:
		assert_not_null(wm.slot_mesh(slot), "%s slot has real split geometry" % slot)
		assert_gt(wm.slot_tri_count(slot), 50, "%s slot has triangles" % slot)
		print("[STEP4] slot %s tris=%d" % [slot, wm.slot_tri_count(slot)])
	for slot in OutfitData.GEAR_SLOTS:
		assert_not_null(wm.slot_mesh(slot), "%s gear slot has code-built kit geometry" % slot)
		assert_gt(wm.slot_tri_count(slot), 800, "%s kit triangles" % slot)
	# Outfit material applies per slot and changes with the data.
	wm.apply_outfit_by_id("desert")
	var desert_mat := wm.slot_mesh("torso").material_override as StandardMaterial3D
	assert_not_null(desert_mat, "desert torso material applied")
	wm.apply_outfit_by_id("night")
	var night_mat := wm.slot_mesh("torso").material_override as StandardMaterial3D
	assert_ne(desert_mat.albedo_color, night_mat.albedo_color, "outfit data drives slot colour")
	assert_eq(wm.outfit_id, "night")
	# Weapon markers: grip at the hand, muzzle 0.51 m forward of it.
	assert_not_null(wm.grip_marker(), "Grip marker on the prop")
	assert_not_null(wm.muzzle_marker(), "Muzzle marker on the prop")
	var grip_to_muzzle := wm.grip_marker().global_position.distance_to(wm.muzzle_global_position())
	print("[STEP4] grip->muzzle %.3f m" % grip_to_muzzle)
	assert_almost_eq(grip_to_muzzle, 0.51, 0.03, "muzzle at the measured prop tip")
	assert_eq(wm.muzzle_global_position(), wm.muzzle_marker().global_position,
		"flash/tracer origin is the marker itself")

func test_own_world_model_shadow_only_and_legs() -> void:
	var rig := _make_body(true)
	var wm: WorldModel = rig["wm"]
	await _drive(rig["anim"], 5)
	# Every body/prop mesh: layer 1 + shadow-only (own camera sees
	# the shadow, not the body — render-layer proof, §10).
	var checked := 0
	for node in (rig["anim"] as CharacterAnimation).find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.layers == WorldModel.OWN_LEGS_LAYER_BIT:
			continue
		if not mi.visible:
			continue # the split-away original
		checked += 1
		assert_eq(mi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
			"%s is shadow-only for the owner" % mi.name)
		assert_eq(mi.layers, 1, "%s on render layer 1" % mi.name)
	assert_gt(checked, 5, "slot + prop meshes checked")
	# Legs duplicates on the own-legs layer, toggled by pose.
	assert_false(wm.own_legs_visible(), "legs hidden standing")
	wm.set_own_legs_visible(true)
	assert_true(wm.own_legs_visible(), "legs shown (slide/mantle/prone)")
	var legs_found := 0
	for node in (rig["anim"] as CharacterAnimation).find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).layers == WorldModel.OWN_LEGS_LAYER_BIT:
			legs_found += 1
			assert_eq((node as MeshInstance3D).cast_shadow,
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "own legs cast no second shadow")
	assert_eq(legs_found, 2, "legs + boots duplicates on own-legs layer")

# --- Hitboxes (§6) ------------------------------------------------------

func test_hitbox_zones_through_pipeline() -> void:
	var rig := _make_body()
	var wm: WorldModel = rig["wm"]
	await _drive(rig["anim"], 30)
	wm.hitboxes.update_now()
	assert_eq(wm.hitboxes.boxes().size(), 14, "14 bone hitboxes built (9 zones)")
	assert_true(wm.hitboxes.is_complete(), "full 14-capsule set on the UAL rig")
	for zone in ["head", "neck", "chest", "abdomen", "upper_arm",
			"lower_arm", "hand", "thigh", "calf"]:
		assert_true(wm.hitboxes.zones().has(zone), "zone %s present" % zone)
	for box in wm.hitboxes.boxes():
		assert_eq(box.collision_layer, Hitbox.LAYER_BIT, "%s on hitbox layer 6" % box.bone_name)
		assert_eq(String(box.get_meta("hit_zone")), box.zone, "hit_zone meta set for pipeline")
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Head: x2.0 damage through the pipeline (AK 10 base).
	var head := _shoot_at(wm.hitboxes.box_for_bone("Head"), Vector3(0, 0, -5))
	print("[STEP4] head shot zone=%s dmg=%.1f dist=%.2f" % [head["zone"], head["damage"], head["distance_m"]])
	assert_true(head["hit"], "head ray hits")
	assert_eq(head["zone"], "head", "head zone resolved from hitbox")
	assert_almost_eq(float(head["damage"]), 22.5, 2.0, "headshot damage is x1.5 (15*1.5=22.5 at point blank)")
	# Chest / abdomen: torso multiplier.
	var chest := _shoot_at(wm.hitboxes.box_for_bone("spine_03"), Vector3(0, 0, -5))
	print("[STEP4] chest shot zone=%s dmg=%.1f" % [chest["zone"], chest["damage"]])
	assert_eq(chest["zone"], "chest")
	assert_almost_eq(float(chest["damage"]), 15.0, 2.0, "chest takes base damage (TTK Wave 3 AK 15)")
	var abdomen := _shoot_at(wm.hitboxes.box_for_bone("spine_01"), Vector3(0, 0, -5))
	assert_eq(abdomen["zone"], "abdomen")
	assert_almost_eq(float(abdomen["damage"]), 14.25, 2.0, "abdomen takes torso x0.95 damage")
	# Limb: thigh from the front.
	var thigh := _shoot_at(wm.hitboxes.box_for_bone("thigh_l"), Vector3(0, 0, -5))
	print("[STEP4] thigh shot zone=%s dmg=%.1f" % [thigh["zone"], thigh["damage"]])
	assert_eq(thigh["zone"], "thigh", "thigh resolves as its own zone")
	# Shooter exclusion: own hitboxes excluded = the ray passes through.
	var excluded := _shoot_at(wm.hitboxes.box_for_bone("Head"), Vector3(0, 0, -5),
		wm.hitboxes.rids())
	assert_false(excluded["hit"], "shooter never hits their own hitboxes")

func test_hitbox_stance_shrink_and_bone_follow() -> void:
	var rig := _make_body()
	var anim: CharacterAnimation = rig["anim"]
	var wm: WorldModel = rig["wm"]
	await _drive(anim, 30)
	wm.hitboxes.update_now()
	var stand_height := wm.hitboxes.world_aabb().size.y
	var stand_head_y := wm.hitboxes.box_for_bone("Head").global_position.y
	# Crouch.
	await _drive(anim, 60, 0.0, CharacterAnimation.RemoteState.CROUCH)
	wm.set_stance(PlayerSnapshot.Stance.CROUCH)
	wm.hitboxes.update_now()
	var crouch_height := wm.hitboxes.world_aabb().size.y
	var crouch_head_y := wm.hitboxes.box_for_bone("Head").global_position.y
	# Prone.
	await _drive(anim, 120, 0.0, CharacterAnimation.RemoteState.PRONE)
	wm.set_stance(PlayerSnapshot.Stance.PRONE)
	wm.hitboxes.update_now()
	var prone_height := wm.hitboxes.world_aabb().size.y
	var prone_head_y := wm.hitboxes.box_for_bone("Head").global_position.y
	print("[STEP4] hitbox AABB height stand=%.2f crouch=%.2f prone=%.2f; head y %.2f/%.2f/%.2f" % [
		stand_height, crouch_height, prone_height, stand_head_y, crouch_head_y, prone_head_y])
	assert_lt(crouch_height, stand_height - 0.3, "crouch shrinks the hitbox set")
	assert_lt(prone_height, crouch_height - 0.2, "prone shrinks it further")
	assert_almost_eq(wm.hitboxes.stance_scale(), 0.82, 0.001, "prone capsule scale applied")
	# Bone follow: thigh hitbox swings while running.
	wm.set_stance(PlayerSnapshot.Stance.STAND)
	var thigh_positions: Array[Vector3] = []
	for i in 60:
		anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
		wm.hitboxes.update_now()
		thigh_positions.append(wm.hitboxes.box_for_bone("thigh_l").global_position)
	var swing := 0.0
	for p in thigh_positions:
		swing = maxf(swing, p.distance_to(thigh_positions[0]))
	print("[STEP4] thigh hitbox swing while running %.3f m" % swing)
	assert_gt(swing, 0.15, "hitbox follows the animated limb bone")

# --- Aim visibility + ladder (§6) ----------------------------------------

func test_remote_pitch_bends_spine() -> void:
	var rig := _make_body()
	var anim: CharacterAnimation = rig["anim"]
	var wm: WorldModel = rig["wm"]
	await _drive(anim, 30, 0.0, CharacterAnimation.RemoteState.IDLE, 0.6)
	wm.hitboxes.update_now()
	var head_up := wm.hitboxes.box_for_bone("Head").global_position
	await _drive(anim, 30, 0.0, CharacterAnimation.RemoteState.IDLE, -0.6)
	wm.hitboxes.update_now()
	var head_down := wm.hitboxes.box_for_bone("Head").global_position
	var bend := head_up.distance_to(head_down)
	print("[STEP4] head displacement pitch +0.6 vs -0.6: %.3f m (up=%s down=%s)" % [bend, head_up, head_down])
	assert_gt(bend, 0.08, "replicated pitch visibly bends the spine/head")

func test_ladder_direction_aware() -> void:
	var rig := _make_body()
	var anim: CharacterAnimation = rig["anim"]
	assert_true(anim.has_ladder_clip(), "ladder_up present")
	assert_true(anim.has_ladder_down_clip(), "ladder_down present")
	anim.play_ladder(-1)
	assert_eq(anim.ladder_direction(), -1, "descending plays ladder_down")
	anim.play_ladder(1)
	assert_eq(anim.ladder_direction(), 1, "climbing plays ladder_up")
	# Through the snapshot drive path too.
	var snap := PlayerSnapshot.new()
	snap.movement_state = CharacterAnimation.RemoteState.LADDER
	snap.ladder_dir = -1
	(rig["wm"] as WorldModel).drive_from_snapshot(snap)
	assert_eq(anim.ladder_direction(), -1, "snapshot ladder_dir drives playback")

# --- LOS + LOD (§6) -------------------------------------------------------

func test_line_of_sight_three_points() -> void:
	var rig := _make_body()
	var wm: WorldModel = rig["wm"]
	await _drive(rig["anim"], 30)
	wm.hitboxes.update_now()
	# Waist-high wall between viewer (z=-6) and body (origin).
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wall_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 1.1, 0.2)
	wall_shape.shape = box
	wall_shape.position = Vector3(0.0, 0.55, -3.0)
	wall.add_child(wall_shape)
	add_child_autofree(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := (rig["body"] as Node3D).get_world_3d().direct_space_state
	var los := wm.line_of_sight(space, Vector3(0.0, 1.6, -6.0))
	print("[STEP4] LOS over 1.1m wall: %s points=%s" % [los, wm.los_points()])
	assert_true(los["head"], "head visible over the wall")
	assert_false(los["feet"], "feet hidden behind the wall")
	assert_true(los["any"], "any-point visibility for bot perception")

func test_distance_lod_and_anim_rates() -> void:
	var rig := _make_body()
	var wm: WorldModel = rig["wm"]
	# Thresholds sized for the 46x22 m ArenaNeon map (diagonal
	# ~51 m): the old 80/150 m tiers never engaged in play.
	assert_eq(wm.update_lod(10.0), 0, "full detail inside 18 m")
	assert_eq(wm.anim_rate_hz(), 0.0, "full rate inside 18 m")
	assert_eq(wm.update_lod(25.0), 1, "mid tier past 18 m")
	assert_almost_eq(wm.anim_rate_hz(), 30.0, 0.01, "30 Hz past 18 m")
	assert_eq(wm.update_lod(40.0), 2, "far tier past 32 m")
	assert_almost_eq(wm.anim_rate_hz(), 15.0, 0.01, "15 Hz past 32 m")
	assert_false(wm.slot_mesh("gloves").visible, "far tier hides small slots (low detail)")
	assert_true(wm.slot_mesh("torso").visible, "far tier keeps torso")
	# Measured tick counts over a simulated second at each tier.
	wm.update_lod(25.0)
	var before := wm.anim_ticks()
	for i in 60:
		wm.tick_animation(1.0 / 60.0)
	var mid_ticks := wm.anim_ticks() - before
	wm.update_lod(40.0)
	before = wm.anim_ticks()
	for i in 60:
		wm.tick_animation(1.0 / 60.0)
	var far_ticks := wm.anim_ticks() - before
	print("[STEP4] anim ticks in 1 s: mid=%d far=%d" % [mid_ticks, far_ticks])
	assert_between(mid_ticks, 28, 32, "~30 ticks/s in mid tier")
	assert_between(far_ticks, 13, 17, "~15 ticks/s in far tier")
	wm.update_lod(10.0)
	assert_true(wm.slot_mesh("gloves").visible, "detail restored when close again")

# --- Audio visibility (§6) ------------------------------------------------

func test_audio_radii_and_wall_lowpass() -> void:
	# Spec footstep radii at the boundary.
	for kind_radius in [["footstep_walk", 20.0], ["footstep_sprint", 35.0],
			["footstep_crouch", 8.0], ["footstep_slide", 25.0]]:
		var kind: String = kind_radius[0]
		var radius: float = kind_radius[1]
		assert_true(TryHardsAudioManager.audibility(kind, radius - 0.1, false)["audible"],
			"%s audible just inside %.0f m" % [kind, radius])
		assert_false(TryHardsAudioManager.audibility(kind, radius + 0.1, false)["audible"],
			"%s inaudible just past %.0f m" % [kind, radius])
	# Suppressed vs unsuppressed gunshot.
	assert_gt(TryHardsAudioManager.radius_for("gunshot"),
		TryHardsAudioManager.radius_for("gunshot_suppressed") * 2.0,
		"suppressor cuts gunshot radius hard")
	assert_true(TryHardsAudioManager.audibility("gunshot_suppressed", 50.0, false)["audible"] == false,
		"suppressed shot inaudible at 50 m")
	assert_true(TryHardsAudioManager.audibility("gunshot", 50.0, false)["audible"],
		"unsuppressed shot audible at 50 m")
	# Wall low-pass through the real occlusion raycast.
	var listener := Node3D.new()
	listener.position = Vector3(0.0, 1.6, -6.0)
	add_child_autofree(listener)
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wall_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 3.0, 0.2)
	wall_shape.shape = box
	wall_shape.position = Vector3(0.0, 1.5, -3.0)
	wall.add_child(wall_shape)
	add_child_autofree(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var previous_listener: Node3D = AudioManager.listener_node
	AudioManager.listener_node = listener
	var occluded := AudioManager.play_world_event("footstep_walk", Vector3(0.0, 0.1, 0.0))
	var clear := AudioManager.play_world_event("footstep_walk", Vector3(5.0, 0.1, -6.0))
	AudioManager.listener_node = previous_listener
	print("[STEP4] occluded cutoff=%.0f Hz clear cutoff=%.0f Hz" % [
		occluded["cutoff_hz"], clear["cutoff_hz"]])
	assert_true(occluded["occluded"], "wall occludes the footstep")
	assert_almost_eq(float(occluded["cutoff_hz"]), TryHardsAudioManager.OCCLUDED_CUTOFF_HZ, 1.0,
		"low-pass engages behind the wall")
	assert_false(clear["occluded"], "side footstep is clear")
	assert_almost_eq(float(clear["cutoff_hz"]), TryHardsAudioManager.CLEAR_CUTOFF_HZ, 1.0,
		"full bandwidth in the open")

# --- Hit feedback (§6) ------------------------------------------------------

func test_hit_feedback_variants_and_direction() -> void:
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.show_hitmarker(34.0, false, false)
	assert_eq(ui._hitmarker.scale, Vector2.ONE, "plain hitmarker 1.0x")
	ui.show_hitmarker(136.0, true, false)
	assert_almost_eq(ui._hitmarker.scale.x, 1.25, 0.001, "headshot hitmarker pops 1.25x")
	assert_eq(ui._hitmarker.color, Hitmarker.COL_HEADSHOT, "headshot hitmarker is orange-red, not gold")
	ui.show_hitmarker(34.0, false, true)
	assert_almost_eq(ui._hitmarker.scale.x, 1.5, 0.001, "kill hitmarker pops 1.5x")
	# Direction: ahead 0, right +90 deg, behind 180 deg (yaw 0 = -Z).
	assert_almost_eq(TouchUI.damage_direction_angle(Vector3.ZERO, 0.0, Vector3(0, 0, -5)), 0.0, 0.01)
	assert_almost_eq(TouchUI.damage_direction_angle(Vector3.ZERO, 0.0, Vector3(5, 0, 0)), PI / 2.0, 0.01)
	assert_almost_eq(absf(TouchUI.damage_direction_angle(Vector3.ZERO, 0.0, Vector3(0, 0, 5))), PI, 0.01)
	# Combat emits damage_taken with the attacker position.
	var combat := PlayerCombat.new()
	add_child_autofree(combat)
	var seen: Array = []
	combat.damage_taken.connect(func(amount: float, from_pos: Vector3) -> void:
		seen.append([amount, from_pos]))
	combat.apply_damage(10.0, false, Vector3(3, 0, 0))
	assert_eq(seen.size(), 1, "damage_taken emitted once")
	assert_eq(seen[0][1], Vector3(3, 0, 0), "attacker position carried")

# --- Remote snapshot drive + bot snapshot (§6) ------------------------------

func test_remote_snapshot_stream_no_jumps() -> void:
	var s := PlayerSync.new()
	s.peer_id = 7
	s.player_name = "Remote"
	s.is_local = false
	add_child_autofree(s)
	assert_not_null(s.world_model, "remote carries a WorldModel")
	assert_not_null(s.world_model.hitboxes, "remote hitboxes built")
	s.set_state_direct(Vector3.ZERO, 0.0, 0.0)
	# 20 Hz full snapshots at walk speed, rendered at 60 fps.
	var prev := s.global_position
	var max_jump := 0.0
	var next_snap := 0.05
	for frame in 120:
		var now := frame / 60.0
		while next_snap <= now:
			var snap := PlayerSnapshot.new()
			snap.time = next_snap
			snap.position = Vector3(0, 0, -4.8 * next_snap)
			snap.speed = 4.8
			snap.movement_state = CharacterAnimation.RemoteState.MOVE
			snap.pitch = 0.4
			s.apply_snapshot(snap)
			next_snap += 0.05
		s._process(1.0 / 60.0)
		max_jump = maxf(max_jump, s.global_position.distance_to(prev))
		prev = s.global_position
	print("[STEP4] remote stream max frame jump %.4f m, pos=%s" % [max_jump, s.global_position])
	assert_lt(max_jump, 0.1, "remote interpolation never jumps over 0.1 m/frame")
	assert_lt(s.global_position.z, -7.0, "remote travelled with the stream")

func test_bot_snapshot_fields() -> void:
	var floor_body := StaticBody3D.new()
	var fshape := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(50.0, 1.0, 50.0)
	fshape.shape = fbox
	fshape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(fshape)
	add_child_autofree(floor_body)
	var bot := BotController.new()
	var bshape := CollisionShape3D.new()
	var bcap := CapsuleShape3D.new()
	bcap.radius = 0.4
	bcap.height = 1.8
	bshape.shape = bcap
	bshape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(bshape)
	add_child_autofree(bot)
	# Step 5: snapshot state is real sim state, driven by frames —
	# queue crouch frames ahead of the brain's and step the sim.
	# 10 ticks: crouched, before the 0.25 s hold matures into prone.
	for i in 10:
		var f := InputFrame.new()
		f.buttons = InputFrame.Btn.CROUCH
		bot.enqueue_input(f)
	for i in 10:
		bot._physics_process(1.0 / 60.0)
	var snap := bot.make_snapshot(1.0)
	assert_eq(snap.movement_state, CharacterAnimation.RemoteState.CROUCH)
	assert_eq(snap.stance, PlayerSnapshot.Stance.CROUCH)
	assert_eq(snap.weapon_id, "ak47")
	assert_true(snap.alive)

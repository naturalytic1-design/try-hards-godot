## Operator kit tests: code-built helmet/vest/backpack gear slots
## on the UAL mannequin — geometry present, tri budget, bone
## influences, seated bounds, outfit tints, merged-body surfaces,
## owner shadow-only, far-LOD slot hiding.
extends GutTest

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"

func _make_body(is_owner: bool = false) -> Dictionary:
	var body := CharacterBody3D.new()
	add_child_autofree(body)
	var anim := CharacterAnimation.new()
	body.add_child(anim)
	anim.setup(load(RIG_PATH),
		null, null) # generated library absent in worktree; setup falls back
	(anim.get_child(0) as Node3D).rotation.y = PI
	var wm := WorldModel.new()
	body.add_child(wm)
	wm.setup(anim, body, body, is_owner)
	return {"body": body, "anim": anim, "wm": wm}

func test_gear_slots_have_geometry_within_budget() -> void:
	var wm: WorldModel = _make_body()["wm"]
	for slot in OutfitData.GEAR_SLOTS:
		assert_not_null(wm.slot_mesh(slot), "%s gear slot built" % slot)
		assert_gt(wm.slot_tri_count(slot), 800, "%s has real kit geometry" % slot)
		print("[OPERATOR] %s tris=%d aabb=%s" % [slot,
			wm.slot_tri_count(slot), wm.slot_mesh(slot).mesh.get_aabb()])
	var total := wm.gear_tri_count()
	print("[OPERATOR] kit total tris=%d" % total)
	assert_between(total, 4000, 8000, "whole kit inside 5-8k tri budget (with margin)")
	assert_eq(OutfitData.EMPTY_SLOTS.size(), 0, "no empty outfit slots remain")
	for slot in OutfitData.SLOTS:
		assert_true(wm.geometry_slots().has(slot), "%s in geometry slots" % slot)

func test_gear_seated_on_measured_bounds() -> void:
	var wm: WorldModel = _make_body()["wm"]
	var helmet := wm.slot_mesh("hair_helmet").mesh.get_aabb()
	assert_gt(helmet.end.y, 1.83, "helmet crown clears head top 1.829")
	assert_lt(helmet.position.y, 1.56, "mask/chin strap reaches chin")
	assert_gt(helmet.end.z, 0.12, "goggles/NVG proud of face front 0.118")
	var vest := wm.slot_mesh("vest").mesh.get_aabb()
	assert_gt(vest.end.z, 0.15, "mag pouches proud of chest front 0.129")
	assert_gt(vest.end.y, 1.50, "shoulder pads over traps")
	assert_lt(vest.position.y, 0.50, "knee pads at knee height")
	var pack := wm.slot_mesh("backpack").mesh.get_aabb()
	assert_lt(pack.position.z, -0.30, "pack body behind back -0.164")
	assert_gt(pack.end.y, 1.50, "pack lid/antenna above shoulders")
	assert_lt(pack.size.x, 0.55, "pack width sane vs torso 0.35")

func test_gear_bone_influences_and_weights() -> void:
	var wm: WorldModel = _make_body()["wm"]
	var skin := wm.slot_mesh("vest").skin
	for slot in OutfitData.GEAR_SLOTS:
		var arrays := wm.slot_mesh(slot).mesh.surface_get_arrays(0)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var used := {}
		var max_influences := 0
		for v in weights.size() / 4:
			var sum := 0.0
			var influences := 0
			for k in 4:
				sum += weights[v * 4 + k]
				if weights[v * 4 + k] > 0.001:
					influences += 1
					used[skin.get_bind_name(bones[v * 4 + k])] = true
			assert_almost_eq(sum, 1.0, 0.01, "%s vertex weights normalised" % slot)
			max_influences = maxi(max_influences, influences)
		print("[OPERATOR] %s bones=%s max_influences=%d" % [slot, used.keys(), max_influences])
		assert_lte(max_influences, 3, "%s <=3 bone influences per vertex" % slot)
		assert_false(used.has("root"), "%s not bound to root" % slot)

func test_gear_outfit_tints_and_merged_surfaces() -> void:
	var wm: WorldModel = _make_body()["wm"]
	# Default outfit wears the sourced CC0 body; desert/night keep the
	# code-built kit on the merged bot body.
	wm.apply_outfit_by_id("desert")
	# Bot path: merged body carries body + gear surfaces.
	var merged := wm.merged_body()
	assert_not_null(merged, "bot merged body built")
	assert_true(merged.visible, "merged body visible")
	assert_eq(merged.mesh.get_surface_count(), 2, "body + gear surfaces (2 draws)")
	var merged_tris := 0
	for s in merged.mesh.get_surface_count():
		merged_tris += (merged.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	print("[OPERATOR] merged tris=%d (body+kit)" % merged_tris)
	assert_gt(merged_tris, 13744, "merged includes kit over 13,744-tri mannequin")
	# Gear material: vertex-colour palette x outfit tint + fabric.
	var desert := wm.slot_mesh("vest").material_override as StandardMaterial3D
	assert_not_null(desert, "desert vest material")
	assert_true(desert.vertex_color_use_as_albedo, "gear part palette via vertex colours")
	assert_not_null(desert.albedo_texture, "gear fabric texture (not untextured)")
	wm.apply_outfit_by_id("night")
	var night := wm.slot_mesh("vest").material_override as StandardMaterial3D
	assert_ne(desert.albedo_color, night.albedo_color, "outfit tint drives gear colour")
	# Body cloth textured too; skin plain.
	var torso := wm.slot_mesh("torso").material_override as StandardMaterial3D
	assert_not_null(torso.albedo_texture, "uniform fabric weave")
	var head := wm.slot_mesh("head").material_override as StandardMaterial3D
	assert_null(head.albedo_texture, "skin stays plain")

func test_gear_owner_shadow_only_and_far_lod() -> void:
	var owner: WorldModel = _make_body(true)["wm"]
	for slot in OutfitData.GEAR_SLOTS:
		var mi := owner.slot_mesh(slot)
		assert_eq(mi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
			"owner %s shadow-only" % slot)
	# Slot-path far LOD hides helmet/pack, keeps vest silhouette.
	owner.update_lod(0.0) # owner never LODs; use a bot for tier logic
	var bot: WorldModel = _make_body()["wm"]
	bot.apply_outfit_by_id("desert") # slot/merged body, not CC0 body
	bot.merged_body().visible = false # force slot-path visibility logic
	bot.update_lod(40.0)
	assert_false(bot.slot_mesh("hair_helmet").visible, "far hides helmet slot")
	assert_false(bot.slot_mesh("backpack").visible, "far hides backpack slot")

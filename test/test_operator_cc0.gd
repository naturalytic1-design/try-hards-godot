## CC0 operator body tests: sourced full body on the default outfit
## (Mint Special Forces Soldier + 3DAssets backpack, both CC0 1.0),
## TPV tri budget, UAL rig compatibility (bind names, weights, AABB),
## outfit switching vs the code-built kit, owner shadow/own-legs.
extends GutTest

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"

func _make_body(is_owner: bool = false) -> Dictionary:
	var body := CharacterBody3D.new()
	add_child_autofree(body)
	var anim := CharacterAnimation.new()
	body.add_child(anim)
	anim.setup(load(RIG_PATH), null, null)
	(anim.get_child(0) as Node3D).rotation.y = PI
	var wm := WorldModel.new()
	body.add_child(wm)
	wm.setup(anim, body, body, is_owner)
	return {"body": body, "anim": anim, "wm": wm}

func _body_meshes(anim: CharacterAnimation) -> Array:
	var part := anim.skeleton.find_child("OutfitBody", true, false)
	assert_not_null(part, "OutfitBody node under skeleton")
	return part.find_children("*", "MeshInstance3D", true, false)

func test_default_outfit_wears_cc0_body_within_budget() -> void:
	var made := _make_body()
	var wm: WorldModel = made["wm"]
	assert_true(wm.body_visible(), "CC0 body visible on default outfit")
	var tris := wm.body_tri_count()
	print("[OPERATOR-CC0] body tris=%d" % tris)
	assert_between(tris, 5000, 8000, "whole TPV body inside 5-8k budget")
	assert_false(wm.merged_body().visible, "merged slot body hidden")
	for slot in OutfitData.SLOTS:
		assert_false(wm.slot_mesh(slot).visible, "%s slot hidden under body" % slot)
	var names := []
	for mi in _body_meshes(made["anim"]):
		names.append(mi.name)
	assert_true(names.has("OperatorBody"), "body mesh present: %s" % [names])
	assert_true(names.has("Backpack"), "CC0 backpack present")
	assert_true(names.has("OwnLegs"), "own-legs subset present")

func test_cc0_body_rig_compatibility() -> void:
	var made := _make_body()
	var anim: CharacterAnimation = made["anim"]
	for mi in _body_meshes(anim):
		if mi.name == "OwnLegs":
			continue
		assert_not_null(mi.skin, "%s skinned" % mi.name)
		var binds := {}
		for i in mi.skin.get_bind_count():
			binds[mi.skin.get_bind_name(i)] = true
			assert_gte(anim.skeleton.find_bone(mi.skin.get_bind_name(i)), 0,
				"bind %s exists on UAL skeleton" % mi.skin.get_bind_name(i))
		for bone in ["Head", "spine_03", "upperarm_l", "hand_l", "thigh_l", "foot_r"]:
			assert_true(binds.has(bone), "%s bound to %s" % [mi.name, bone])
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for v in weights.size() / 4:
			var sum := 0.0
			for k in 4:
				sum += weights[v * 4 + k]
			assert_almost_eq(sum, 1.0, 0.02, "%s weights normalised" % mi.name)
	# Seated bounds: 1.83 m operator, feet on ground (bind AABB).
	for mi in _body_meshes(anim):
		if mi.name == "OperatorBody":
			var aabb: AABB = mi.mesh.get_aabb()
			print("[OPERATOR-CC0] body aabb=%s" % aabb)
			assert_between(aabb.size.y, 1.75, 1.90, "operator height ~1.83 m")
			assert_almost_eq(aabb.position.y, 0.0, 0.05, "feet at ground")

func test_outfit_switching_body_and_kit() -> void:
	var wm: WorldModel = _make_body()["wm"]
	assert_true(wm.body_visible(), "default: CC0 body")
	wm.apply_outfit_by_id("desert")
	assert_false(wm.body_visible(), "desert: body hidden, kit worn")
	assert_true(wm.merged_body().visible, "desert: merged kit body visible")
	wm.apply_outfit_by_id("default")
	assert_true(wm.body_visible(), "back to default: CC0 body again")
	assert_false(wm.merged_body().visible, "merged hidden again")

func test_cc0_body_owner_shadow_and_own_legs() -> void:
	var made := _make_body(true)
	var wm: WorldModel = made["wm"]
	assert_true(wm.body_visible(), "owner wears CC0 body")
	for mi in _body_meshes(made["anim"]):
		if mi.name == "OwnLegs":
			assert_eq(mi.layers, WorldModel.OWN_LEGS_LAYER_BIT,
				"own legs on owner layer")
			assert_false(mi.visible, "own legs hidden standing")
		else:
			assert_eq(mi.cast_shadow,
				GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
				"owner %s shadow-only" % mi.name)
	wm.set_own_legs_visible(true)
	assert_true(wm.own_legs_visible(), "slide/prone shows CC0 own legs")
	wm.set_own_legs_visible(false)
	assert_false(wm.own_legs_visible(), "own legs hidden again")

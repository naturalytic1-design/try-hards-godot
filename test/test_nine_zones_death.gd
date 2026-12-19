## Nine hit zones + death variants (Patrick 2026-12-19).
extends GutTest

func test_nine_zones_defined() -> void:
	var zones := {}
	for bone in Hitboxes.DEFS:
		zones[Hitboxes.DEFS[bone][0]] = true
	assert_eq(zones.size(), 9, "nine distinct zones: %s" % str(zones.keys()))
	for z in ["head", "neck", "chest", "abdomen", "upper_arm",
			"lower_arm", "hand", "thigh", "calf"]:
		assert_true(zones.has(z), z)
	assert_eq(Hitboxes.DEFS.size(), 14, "14 capsules")

func test_zone_damage_ordering() -> void:
	var g := GunData.new()
	g.base_damage = 10.0
	g.headshot_mult = 2.0
	g.torso_mult = 1.0
	g.limb_mult = 0.9
	assert_almost_eq(g.damage_for(0.0, "head", false), 20.0, 0.001)
	assert_almost_eq(g.damage_for(0.0, "neck", false), 15.0, 0.001)
	assert_almost_eq(g.damage_for(0.0, "chest", false), 10.0, 0.001)
	assert_almost_eq(g.damage_for(0.0, "abdomen", false), 9.5, 0.001)
	assert_almost_eq(g.damage_for(0.0, "upper_arm", false), 9.0, 0.001)
	assert_almost_eq(g.damage_for(0.0, "thigh", false), 9.0, 0.001)
	assert_almost_eq(g.damage_for(0.0, "lower_arm", false), 8.1, 0.001)
	assert_almost_eq(g.damage_for(0.0, "calf", false), 8.1, 0.001)
	assert_almost_eq(g.damage_for(0.0, "hand", false), 7.2, 0.001)
	# Legacy zones still resolve (server/old claims).
	assert_almost_eq(g.damage_for(0.0, "limb", false), 9.0, 0.001)
	assert_almost_eq(g.damage_for(0.0, "torso", false), 10.0, 0.001)

func test_death_variants_by_direction() -> void:
	var a := CharacterAnimation.new()
	add_child_autofree(a)
	a.global_position = Vector3.ZERO
	a.rotation = Vector3.ZERO # facing -Z
	a.play_death(Vector3(0, 0, -5), false)
	assert_eq(a.death_variant, "front")
	a.play_death(Vector3(0, 0, 5), false)
	assert_eq(a.death_variant, "back")
	a.play_death(Vector3(5, 0, 0), false)
	assert_eq(a.death_variant, "right")
	a.play_death(Vector3(-5, 0, 0), false)
	assert_eq(a.death_variant, "left")
	a.play_death(Vector3(0, 0, -5), true)
	assert_eq(a.death_variant, "headshot")
	a.play_respawn()
	assert_eq(a.death_variant, "")

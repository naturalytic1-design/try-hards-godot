## Weapon visual pass (Patrick 2026-12-22: gun stretched/centred,
## black iron not rubber). Pins: (1) CodVmVariant carries
## camo_by_kind — its absence aborted main._apply_loadout before
## set_weapon(), so the loadout gun never equipped and the default
## AK74U fallback sat centred at the default pivot; (2) hip pivots
## lower-right + pushed back, ADS sight y unchanged; (3) material
## classes: iron metallic, rubber/walnut/skin dielectric, glass
## reflective tint, no flat emission wash.
extends GutTest

const VmSpec := preload("res://scripts/viewmodel_spec.gd")

func test_variant_accepts_camo_by_kind() -> void:
	var v := CodVmVariant.new()
	add_child_autofree(v)
	v.camo_by_kind = {0: "matte"}
	assert_eq(String(v.camo_by_kind.get(0, "")), "matte")
	assert_eq(v.camo_applied_id(), WeaponCamo.DEFAULT_ID)

func test_hip_profiles_lower_right_pushed_back() -> void:
	for key in ["modular_rifle", "modular_pistol", "ak74u",
			"modular_sniper"]:
		var prof: Dictionary = VmSpec.ACTIVE_PIVOT_PROFILES[key]
		var hip: Vector3 = prof["hip_pos"]
		assert_true(hip.x >= 0.105, key + " hip right")
		assert_true(hip.y <= -0.23, key + " hip low")
		assert_true(hip.z <= -0.215, key + " hip pushed back")
	# ADS sight axis unchanged: pivot y + sight-line y ~= 0.
	var rifle: Dictionary = VmSpec.ACTIVE_PIVOT_PROFILES["modular_rifle"]
	assert_almost_eq(rifle["ads_pos"].y + VmSpec.SIGHT_LINE_Y,
		-0.002, 0.001, "rifle ADS sight centred")
	assert_true(rifle["ads_pos"].z <= -0.155, "ADS pulled back")
	# Controller pre-equip default is the lower-right pose, never
	# the old centred close pose (0.09,-0.12,-0.10).
	var c := ViewmodelController.new()
	add_child_autofree(c)
	assert_true(c.hip_position.x >= 0.155 and c.hip_position.y <= -0.25
		and c.hip_position.z <= -0.30, "controller default hip")
	assert_eq(c.hip_viewmodel_fov, 56.0)
	assert_true(c.ads_viewmodel_fov >= 45.0
		and c.ads_viewmodel_fov <= 50.0, "ADS VM FOV in 45-50")

func _mat(name: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = name
	m.metallic = 0.95
	m.roughness = 1.0
	return TryHardsFpvBsRig.tune_viewmodel_material(m)

func test_material_classes() -> void:
	var iron := _mat("gunmetal_bake_low")
	assert_true(iron.metallic >= 0.75, "iron metallic")
	assert_true(iron.roughness >= 0.3 and iron.roughness <= 0.45,
		"iron roughness")
	assert_true(iron.emission_energy_multiplier <= 0.1,
		"no flat emission wash on iron")
	for name in ["rubber_bake_low", "walnut_bake_low", "arms"]:
		var d := _mat(name)
		assert_eq(d.metallic, 0.0, name + " dielectric (no sky mirror)")
		assert_true(d.roughness >= 0.8, name + " matte")
		assert_false(d.emission_enabled, name + " no emission")
	var glass := _mat("A2000_glass")
	assert_true(glass.metallic >= 0.8 and glass.roughness <= 0.1,
		"glass reflective")
	assert_true(glass.albedo_color.a >= 0.15
		and glass.albedo_color.a <= 0.3, "glass see-through tint")

## Weapon visual pass (Patrick 2026-12-22: gun stretched/centred,
## black iron not rubber; later same day: gun/hands almost
## completely black like a shadow baked in). Pins: (1) CodVmVariant carries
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
	# Imported glTF stack: MR + occlusion textures that used to
	# double-apply with the scalars (effective roughness ~0.15
	# mirror, AO deleting ambient = baked shadow silhouette).
	var tex := PlaceholderTexture2D.new()
	m.metallic_texture = tex
	m.roughness_texture = tex
	m.ao_enabled = true
	m.ao_texture = tex
	m.albedo_texture = tex
	return TryHardsFpvBsRig.tune_viewmodel_material(m)

func test_material_classes() -> void:
	var iron := _mat("gunmetal_bake_low")
	# Metallic capped: 0.82 over near-black bake killed diffuse
	# and Compatibility IBL could not model the gun (silhouette).
	assert_true(iron.metallic >= 0.35 and iron.metallic <= 0.55,
		"iron metallic capped so diffuse models it")
	assert_true(iron.roughness >= 0.35 and iron.roughness <= 0.5,
		"iron roughness spreads specular into edge sheen")
	assert_true(iron.metallic_specular >= 0.65, "iron specular edges")
	assert_true(iron.rim_enabled, "iron rim edge separation")
	assert_true(iron.albedo_color.r >= 4.0,
		"baked near-black albedo lifted into readable black")
	assert_false(iron.emission_enabled, "no emission wash on iron")
	for name in ["gunmetal_bake_low", "rubber_bake_low",
			"walnut_bake_low", "arms", "Ch08_body", "Krinkov"]:
		var d := _mat(name)
		assert_false(d.ao_enabled, name + " baked AO off")
		assert_null(d.ao_texture, name + " AO texture cleared")
		assert_null(d.metallic_texture,
			name + " MR texture cleared (no scalar double-apply)")
		assert_null(d.roughness_texture,
			name + " roughness texture cleared")
	for name in ["rubber_bake_low", "walnut_bake_low", "arms"]:
		var d := _mat(name)
		assert_eq(d.metallic, 0.0, name + " dielectric (no sky mirror)")
		assert_true(d.roughness >= 0.75, name + " matte")
		assert_false(d.emission_enabled, name + " no emission")
		assert_true(d.rim_enabled, name + " rim edge separation")
	var glass := _mat("A2000_glass")
	assert_true(glass.metallic >= 0.8 and glass.roughness <= 0.1,
		"glass reflective")
	assert_true(glass.albedo_color.a >= 0.15
		and glass.albedo_color.a <= 0.3, "glass see-through tint")
	# Pure-black untextured part (AK Null.001) gets a floor.
	var null_mat := StandardMaterial3D.new()
	null_mat.resource_name = "Null.001"
	null_mat.albedo_color = Color(0, 0, 0)
	var floored := TryHardsFpvBsRig.tune_viewmodel_material(null_mat)
	assert_true(floored.albedo_color.get_luminance() >= 0.04,
		"pure-black part floored to dark iron")

func test_vm_subviewport_owns_world_and_lights_itself() -> void:
	var cam := Camera3D.new()
	add_child_autofree(cam)
	var v := CodVmVariant.new()
	cam.add_child(v)
	v.setup(null, null, null, cam)
	var vp := v._container.get_child(0) as SubViewport
	assert_not_null(vp, "VM subviewport exists")
	assert_true(vp.own_world_3d,
		"VM lit separate from world shadow/probes/baked AO")
	assert_true(vp.transparent_bg, "VM composites over world")
	var env: Environment = v._vm_cam.environment
	assert_not_null(env, "VM camera carries its own environment")
	assert_true(env.ambient_light_energy >= 0.8,
		"ambient carries shadow side (was 0.62 silhouette)")
	for light_name in ["ViewmodelKey", "ViewmodelRim", "ViewmodelFill"]:
		var l := v._vm_cam.find_child(light_name, false, false) as Light3D
		assert_not_null(l, light_name + " exists")
		assert_eq(l.light_cull_mask, 2, light_name + " layer-2 only")
		assert_false(l.shadow_enabled, light_name + " shadowless")
		assert_true(l.light_energy >= 0.8,
			light_name + " strong enough without world leak")

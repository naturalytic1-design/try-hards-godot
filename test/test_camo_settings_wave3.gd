## BO6 wave 3 (2026-12-21): weapon camos (unlock by weapon level,
## procedural shader finishes, matte-black default, no yellow) +
## settings completeness (weapon FOV, minimap rotation, layout
## presets). Defaults must preserve pre-wave behaviour exactly.
## (FPV rig apply verified by a one-off probe run 2026-12-21:
## crimson pattern reached BS-rig gun surfaces; not kept as a test
## because building the full viewmodel errors in sparse checkouts.)
extends GutTest

const SETTINGS_PATH := "user://test_camo_settings_wave3.cfg"

func after_each() -> void:
	LoadoutStore.erase()

# --- Camo catalog / unlocks ----------------------------------------

func test_catalog_shape_and_no_yellow() -> void:
	assert_eq(WeaponCamo.CAMOS.size(), 7)
	var prev_level := 0
	for camo in WeaponCamo.CAMOS:
		assert_gt(int(camo["unlock_level"]), prev_level,
			"unlock levels ascend")
		prev_level = int(camo["unlock_level"])
		for key in ["swatch", "base", "accent", "accent2"]:
			if camo.has(key):
				var c: Color = camo[key]
				assert_false(c.r > 0.55 and c.g > 0.42 and c.b < 0.28,
					"no yellow in %s %s" % [camo["id"], key])
	assert_eq(int(WeaponCamo.by_id("matte")["pattern"]), 0,
		"matte = pattern off (stock black untouched)")
	assert_eq(WeaponCamo.unlock_level("mastery"), 20,
		"mastery at max weapon level")

func test_unlock_gating_by_weapon_level() -> void:
	assert_true(WeaponCamo.is_unlocked_for_level(1, "matte"))
	assert_false(WeaponCamo.is_unlocked_for_level(2, "carbon"))
	assert_true(WeaponCamo.is_unlocked_for_level(3, "carbon"))
	assert_false(WeaponCamo.is_unlocked_for_level(19, "mastery"))
	assert_true(WeaponCamo.is_unlocked_for_level(20, "mastery"))
	assert_eq(WeaponCamo.newly_unlocked(4, 5), ["desert"] as Array[String])
	assert_eq(WeaponCamo.newly_unlocked(1, 20).size(), 6)
	assert_eq(String(WeaponCamo.next_locked(1)["id"]), "carbon")
	assert_true(WeaponCamo.next_locked(20).is_empty())

func test_loadout_camo_data_and_persistence() -> void:
	var l := Loadout.default_loadout()
	var ak := WeaponDefs.WeaponKind.AK
	assert_eq(l.camo_for(ak), "matte")
	assert_true(l.set_camo(ak, "crimson"))
	assert_eq(l.camo_for(ak), "crimson")
	assert_false(l.set_camo(ak, "rainbow"), "unknown id refused")
	assert_false(l.set_camo(9999, "carbon"), "non-gun kind refused")
	var back := Loadout.from_dict(l.to_dict())
	assert_eq(back.camo_for(ak), "crimson", "dict round-trip")
	assert_true(LoadoutStore.save(l))
	assert_eq(LoadoutStore.load().camo_for(ak), "crimson",
		"store round-trip survives restart")
	assert_true(l.set_camo(ak, "matte"))
	assert_false(l.camos.has(ak), "matte clears the entry")

func test_camo_apply_skips_skin_and_glass_and_matte_restores() -> void:
	var mi := MeshInstance3D.new()
	add_child_autofree(mi)
	var mesh := ArrayMesh.new()
	for mat_name in ["gunmetal_bake", "Ch08_body", "optic_glass"]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3.RIGHT)
		st.add_vertex(Vector3.FORWARD)
		var mat := StandardMaterial3D.new()
		mat.resource_name = mat_name
		mat.albedo_color = Color(0.05, 0.05, 0.06)
		st.set_material(mat)
		st.commit(mesh)
	mi.mesh = mesh
	var applied := WeaponCamo.apply_to_meshes([mi], "crimson")
	assert_eq(applied, 1, "only the gun-finish surface is dressed")
	var shmat := mi.get_surface_override_material(0) as ShaderMaterial
	assert_not_null(shmat)
	assert_eq(int(shmat.get_shader_parameter("camo_pattern")), 4)
	assert_null(mi.get_surface_override_material(1), "arms untouched")
	assert_null(mi.get_surface_override_material(2), "glass untouched")
	WeaponCamo.apply_to_meshes([mi], "matte")
	assert_null(mi.get_surface_override_material(0),
		"matte restores the exact pre-camo override")

func test_progress_announces_camo_unlock() -> void:
	var p := TryHardsProgress.new()
	p.save_path = "user://test_camo_progress.cfg"
	var ak := WeaponDefs.WeaponKind.AK
	p.weapon_xp[str(ak)] = TryHardsProgress.weapon_xp_for_level(5) - 10
	var report := p.record_match_result(
		{"kills": 1, "weapon_kind": ak, "day": "2026-12-21"})
	assert_eq(report["weapon_level_after"], 5)
	assert_true((report["camos_unlocked"] as Array).has("desert"))
	var announced := false
	for line in report["unlocks"]:
		if "DESERT DUST" in String(line):
			announced = true
	assert_true(announced, "match-end unlock list names the camo")

# --- Settings completeness ------------------------------------------

func test_new_settings_defaults_preserve_behaviour() -> void:
	var s := TryHardsSettings.new()
	assert_eq(s.weapon_fov, 69.0, "69 = shipped VM_FOV")
	assert_false(s.minimap_rotate, "north-up is the shipped map")
	assert_eq(s.layout_preset, FeelHudLayout.PRESET_STANDARD)

func test_new_settings_persist_clamp_and_snapshot() -> void:
	var s := TryHardsSettings.new()
	s.weapon_fov = 78.0
	s.minimap_rotate = true
	s.layout_preset = FeelHudLayout.PRESET_CLAW
	s.save(SETTINGS_PATH)
	var loaded := TryHardsSettings.load_settings(SETTINGS_PATH)
	assert_eq(loaded.weapon_fov, 78.0)
	assert_true(loaded.minimap_rotate)
	assert_eq(loaded.layout_preset, FeelHudLayout.PRESET_CLAW)
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("controls", "weapon_fov", 400.0)
	cfg.set_value("hud", "layout_preset", 99)
	cfg.save(SETTINGS_PATH)
	var clamped := TryHardsSettings.load_settings(SETTINGS_PATH)
	assert_eq(clamped.weapon_fov, TryHardsSettings.WEAPON_FOV_MAX)
	assert_eq(clamped.layout_preset, 3)
	var s2 := TryHardsSettings.new()
	assert_true(s2.apply_snapshot_dict(s.snapshot_dict()))
	assert_eq(s2.weapon_fov, 78.0)
	assert_true(s2.minimap_rotate)

func test_layout_presets_apply_and_standard_restores() -> void:
	var s := TryHardsSettings.new()
	s.apply_layout_preset(FeelHudLayout.PRESET_CLAW)
	assert_true(s.left_fire, "claw shows left FIRE")
	var layout := FeelHudLayout.from_dict(s.hud_layout)
	assert_eq(layout.button_rect("FIRE")["pos"], Vector2(800, -430))
	s.apply_layout_preset(FeelHudLayout.PRESET_STANDARD)
	assert_false(s.left_fire)
	assert_true(s.hud_layout.is_empty(),
		"standard = shipped layout, no overrides")
	s.apply_layout_preset(99)
	assert_eq(s.layout_preset, FeelHudLayout.PRESET_PRO, "clamped")

func test_minimap_rotation_faces_up() -> void:
	var mm := Minimap.new()
	add_child_autofree(mm)
	mm.size = Vector2(560, 360)
	mm.set_self_yaw(PI / 2.0) # facing -x (west)
	assert_eq(mm.world_to_map(Vector3(-10, 0, 0)), Vector2(180, 180),
		"north-up default unchanged")
	mm.rotate_with_player = true
	var ahead := mm.world_to_map(Vector3(-10, 0, 0))
	assert_almost_eq(ahead.x, 280.0, 0.01, "ahead is centred")
	assert_lt(ahead.y, 180.0, "ahead is up in rotate mode")
	assert_eq(mm.world_to_map_north(Vector3(-10, 0, 0)), Vector2(180, 180),
		"north form stays north-referenced for UAV bearing")

func test_weapon_fov_override_keeps_ads_step() -> void:
	var vm := TryHardsViewmodel.new()
	autofree(vm)
	assert_eq(vm.current_vm_fov(), TryHardsViewmodel.VM_FOV,
		"default framing unchanged")
	vm.weapon_fov_override = 80.0
	assert_eq(vm.current_vm_fov(), 80.0)
	vm._ads_blend = 1.0
	assert_eq(vm.current_vm_fov(), 63.0, "ADS keeps the -17 step")


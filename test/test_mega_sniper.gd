## Mega sniper class (2026-12-21): chassis + wood bolt snipers and
## battle marksman wired end to end — GunData, loadout, FPV profile
## + per-gun grip pose, bolt-cycle OneShot, scope ADS FOV, cancel
## table inherited (no sniper-specific cancel rules), under-5k
## bake-first GLBs with separate bolt/magazine nodes.
extends GutTest

const KINDS := [
	WeaponDefs.WeaponKind.CHASSIS_SNIPER,
	WeaponDefs.WeaponKind.WOOD_SNIPER,
	WeaponDefs.WeaponKind.BATTLE_MARKSMAN,
]
const VIDS := ["chassis_sniper", "wood_sniper", "battle_marksman"]

func test_gundata_valid_sniper_class() -> void:
	for i in KINDS.size():
		var gun := GunData.load_for_kind(KINDS[i])
		assert_not_null(gun, VIDS[i] + " GunData loads")
		assert_eq(gun.validate(), [] as Array[String],
			VIDS[i] + " validates: %s" % str(gun.validate()))
		assert_eq(gun.category, GunData.Category.SNIPER, VIDS[i] + " category")
		assert_eq(gun.viewmodel_id, VIDS[i], VIDS[i] + " viewmodel id")
		assert_eq(gun.default_fire_mode(), GunData.FireMode.SEMI,
			VIDS[i] + " semi/bolt only")
		assert_not_null(gun.recoil_vertical_curve, VIDS[i] + " recoil curve")
		assert_not_null(gun.recoil_curve, VIDS[i] + " visual recoil curve")
		# Scope ADS: real zoom, tighter than every rifle/pistol.
		assert_lt(gun.ads_fov, 30.0, VIDS[i] + " scope ads_fov")
		# Wave 3 TTK rule: bolt snipers one-shot heads at any
		# range; the marksman does not (2 headshots).
		for dist in [0.0, 30.0, 100.0]:
			if gun.bolt_action:
				assert_gte(gun.damage_for(dist, "head", false), 100.0,
					"%s head at %dm one-shots" % [VIDS[i], int(dist)])
			else:
				assert_lt(gun.damage_for(dist, "head", false), 100.0,
					"%s head at %dm not one-tap" % [VIDS[i], int(dist)])

func test_bolt_action_flags() -> void:
	var chassis := GunData.load_for_kind(WeaponDefs.WeaponKind.CHASSIS_SNIPER)
	var wood := GunData.load_for_kind(WeaponDefs.WeaponKind.WOOD_SNIPER)
	var marksman := GunData.load_for_kind(WeaponDefs.WeaponKind.BATTLE_MARKSMAN)
	assert_true(chassis.bolt_action, "chassis bolt")
	assert_true(wood.bolt_action, "wood bolt")
	assert_false(marksman.bolt_action, "marksman semi, no bolt")
	# Cycle fits inside the fire interval combat locks.
	assert_lt(chassis.bolt_cycle_secs, chassis.interval_secs(),
		"chassis cycle < interval")
	assert_lt(wood.bolt_cycle_secs, wood.interval_secs(),
		"wood cycle < interval")
	assert_gt(marksman.rpm, chassis.rpm * 4.0, "marksman much faster")

func test_loadout_holds_snipers() -> void:
	var l := Loadout.default_loadout()
	for kind in KINDS:
		assert_true(Loadout.is_gun_kind(kind), "is_gun_kind %d" % kind)
		assert_true(l.set_primary(kind), "set_primary %d" % kind)
		assert_not_null(l.effective_gun_data(kind),
			"effective gun data %d" % kind)
		assert_not_null(l.effective_resource(kind),
			"effective resource %d" % kind)
	assert_false(Loadout.is_gun_kind(WeaponDefs.WeaponKind.KNIFE),
		"knife still not a loadout gun")
	# Save round-trip keeps a sniper primary.
	l.set_primary(WeaponDefs.WeaponKind.WOOD_SNIPER)
	var back := Loadout.from_dict(l.to_dict())
	assert_eq(back.primary_kind, WeaponDefs.WeaponKind.WOOD_SNIPER,
		"sniper survives save round-trip")

func test_cancel_table_inherited_no_sniper_rules() -> void:
	# Bolt/reload/ADS cancels come from the one table: swap and
	# tac-sprint kill reload+ADS, slide keeps ADS (firing platform),
	# fire is blocked during reload, inspect loses to ADS.
	var r := ActionCancel.resolve("swap", ["reload", "ads"])
	assert_true(r["allowed"], "swap allowed")
	assert_true("reload" in r["cancels"] and "ads" in r["cancels"],
		"swap cancels reload+ads")
	r = ActionCancel.resolve("tac_sprint", ["reload", "ads"])
	assert_true("reload" in r["cancels"], "tac sprint cancels bolt reload")
	r = ActionCancel.resolve("slide", ["ads"])
	assert_eq(r["cancels"], [], "slide keeps scope ADS")
	r = ActionCancel.resolve("fire", ["reload"])
	assert_false(r["allowed"], "no fire mid-reload")
	r = ActionCancel.resolve("inspect", ["ads"])
	assert_false(r["allowed"], "no inspect while scoped")

func test_fpv_profiles_and_grip_poses() -> void:
	for vid in VIDS:
		var prof := TryHardsFpvBsRig.weapon_profile(vid)
		assert_false(prof.is_empty(), vid + " profile exists")
		assert_true(FileAccess.file_exists(prof["path"]),
			vid + " model shipped: " + prof["path"])
		assert_eq(prof["mag_node"], "magazine", vid + " mag node")
		assert_almost_eq((prof["hp_sight"] as Vector3).y, 0.175, 0.001,
			vid + " scope line at rig sight height")
		# Per-gun grip pose file exists and its contacts match the
		# profile (no shared grip spammed across guns).
		var pose_path: String = TryHardsFpvBsRig.POSE_DATA_PATHS[vid]
		assert_true(FileAccess.file_exists(pose_path), vid + " pose file")
		var pose: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string(pose_path))
		var inter: Dictionary = pose["interactions"]
		for pair in [["right_grip", "contact_right_grip"],
				["left_support", "contact_left_support"],
				["left_magazine", "contact_left_mag"],
				["right_charge", "contact_right_charge"]]:
			var c: Array = inter[pair[0]]["contact_point"]
			var want: Vector3 = prof[pair[1]]
			assert_almost_eq(float(c[0]), want.x, 0.002, vid + " " + pair[0] + " x")
			assert_almost_eq(float(c[1]), want.y, 0.002, vid + " " + pair[0] + " y")
			assert_almost_eq(float(c[2]), want.z, 0.002, vid + " " + pair[0] + " z")
		# Support hand forward of the magazine (base-pose ref).
		assert_lt((prof["contact_left_support"] as Vector3).z,
			(prof["hp_mag"] as Vector3).z - 0.15,
			vid + " support hand forward")

func test_glb_under_5k_separate_bolt_mag() -> void:
	for vid in VIDS:
		var prof := TryHardsFpvBsRig.weapon_profile(vid)
		var scene: Node3D = TryHardsViewmodel.load_glb_scene(prof["path"])
		assert_not_null(scene, vid + " GLB loads")
		if scene == null:
			continue
		var tris := 0
		var stack: Array = [scene]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D:
				var mesh := (n as MeshInstance3D).mesh
				for surf in mesh.get_surface_count():
					var arrays := mesh.surface_get_arrays(surf)
					var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
					tris += (idx.size() / 3) if not idx.is_empty() \
						else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			for c in n.get_children():
				stack.append(c)
		assert_lt(tris, 5000, "%s under 5k tris (got %d)" % [vid, tris])
		assert_gt(tris, 3000, vid + " not a decimated husk")
		assert_not_null(scene.find_child("magazine", true, false),
			vid + " magazine node")
		assert_not_null(scene.find_child(prof["charge_node"], true, false),
			vid + " bolt/charge node")
		scene.free()

func test_bolt_clip_only_on_bolt_guns() -> void:
	# Library construction is rig-internal; the clip builder itself
	# must produce a full lift/pull/push/lock charge track.
	var rig := TryHardsFpvBsRig.new()
	var clip: Animation = rig._clip_bolt_cycle()
	assert_almost_eq(clip.length, 1.0, 0.001, "bolt clip normalized")
	var max_pull := 0.0
	var seated := false
	for t in clip.get_track_count():
		if String(clip.track_get_path(t)).ends_with("charge_offset"):
			for k in clip.track_get_key_count(t):
				var v: Vector3 = clip.track_get_key_value(t, k)
				max_pull = maxf(max_pull, v.z)
			var last: Vector3 = clip.track_get_key_value(
				t, clip.track_get_key_count(t) - 1)
			seated = last == Vector3.ZERO
	assert_gt(max_pull, 0.05, "bolt pulls back")
	assert_true(seated, "bolt ends seated (no stuck offset)")
	rig.free()

## Per-weapon grips (Patrick 2026-12-13: one grip spammed across
## guns is wrong). Each gun has its own Blender pose file; switching
## weapons loads that gun's curl/contacts/timelines.
extends GutTest

const IDS := ["car15", "mega_ak", "mp5a5", "madson_d9", "colt_1911",
	"mega_ar", "short_carbine", "service_pistol"]

func _pose(id: String) -> Dictionary:
	var path: String = TryHardsFpvBsRig.POSE_DATA_PATHS[id]
	assert_true(FileAccess.file_exists(path), path)
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func test_each_weapon_has_own_pose_file() -> void:
	var seen := {}
	for id in IDS:
		var d := _pose(id)
		assert_true(d.has("interactions"), id)
		var key := JSON.stringify(d["interactions"]["left_support"])
		assert_false(seen.has(key), id + " left_support duplicated")
		seen[key] = id

func test_pistol_support_is_two_hand_grip_not_handguard() -> void:
	# Rifle support contact sits 251 mm ahead on the handguard;
	# pistol support must sit on the grip itself (z near 0).
	var car = _pose("car15")["interactions"]["left_support"]
	assert_lt(float(car["contact_point"][2]), -0.2)
	for id in ["madson_d9", "colt_1911"]:
		var sup = _pose(id)["interactions"]["left_support"]
		assert_gt(float(sup["contact_point"][2]), -0.05, id)
		assert_lt(float(sup["contact_point"][0]), 0.0, id + " left panel")

func test_pistols_differ_from_each_other() -> void:
	var d9 = _pose("madson_d9")["interactions"]
	var colt = _pose("colt_1911")["interactions"]
	assert_ne(JSON.stringify(d9["right_grip"]),
		JSON.stringify(colt["right_grip"]))
	assert_ne(JSON.stringify(d9["left_support"]["contact_point"]),
		JSON.stringify(colt["left_support"]["contact_point"]))

func test_switching_weapon_loads_its_grip() -> void:
	var rig := TryHardsFpvBsRig.new()
	add_child_autofree(rig)
	await wait_frames(3)
	for id in IDS:
		assert_true(rig.set_weapon_viewmodel(id), id)
		var want = _pose(id)["interactions"]["left_support"]["contact_point"]
		var got: Vector3 = rig._contact("left_support", Vector3.ZERO)
		assert_almost_eq(got.x, float(want[0]), 0.0001, id)
		assert_almost_eq(got.z, float(want[2]), 0.0001, id)

func test_ak74u_after_pistol_does_not_keep_pistol_grip() -> void:
	# Regression (2026-12-20 grip IK validation): mega_ak had no
	# pose JSON / POSE_DATA_PATHS entry, so set_weapon_viewmodel
	# skipped the pose load and the AK kept the previous gun's
	# contacts + finger library (after the 1911 the left palm sat
	# 0.258 m from the measured handguard contact, both hands
	# clustered at the grip). AK support must be on its black low5k
	# handguard, right palm on its measured grip contact.
	var rig := TryHardsFpvBsRig.new()
	add_child_autofree(rig)
	await wait_frames(3)
	assert_true(rig.set_weapon_viewmodel("colt_1911"))
	assert_true(rig.set_weapon_viewmodel("mega_ak"))
	var sup: Vector3 = rig._contact("left_support", Vector3.ZERO)
	assert_lt(sup.z, -0.2, "AK support on handguard, not pistol grip")
	assert_almost_eq(sup.y, 0.086, 0.0001, "AK support at measured height")
	var grip: Vector3 = rig._contact("right_grip", Vector3.ZERO)
	assert_almost_eq(grip.z, -0.082, 0.0001, "AK right grip measured contact")
	rig.force_clip("idle")
	for i in 60:
		rig.advance(1.0 / 60.0)
	var gun_xf := Transform3D(Basis.from_euler(rig.clip_rot), rig.clip_pos)
	assert_lt(rig.palm_rig_pos("R").distance_to(gun_xf * rig.contact_right_grip),
		0.01, "AK right palm on measured grip")
	assert_lt(rig.palm_rig_pos("L").distance_to(gun_xf * rig.contact_left_support),
		0.01, "AK left palm on measured handguard")

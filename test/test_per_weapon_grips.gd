## Per-weapon grips (Patrick 2026-12-13: one grip spammed across
## guns is wrong). Each gun has its own Blender pose file; switching
## weapons loads that gun's curl/contacts/timelines.
extends GutTest

const IDS := ["car15", "mp5a5", "madson_d9", "colt_1911"]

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

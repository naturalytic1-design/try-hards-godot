## Hitbox capsules separate from the visual mesh (audit
## 2026-12-20): 9 zones / 14 bone capsules as Area3D volumes on
## layer 6, no mesh geometry involved, and the Phase 9 lag-comp
## history records/interpolates those same capsules.
##
## Synthetic skeleton (no rig asset): bones at known positions so
## capsule centres/segments are exact, and a visual MeshInstance
## + layer-2 movement capsule prove neither is what shots hit.
extends GutTest

const BONE_POS := {
	"Head": Vector3(0.0, 1.60, 0.0),
	"neck_01": Vector3(0.0, 1.45, 0.0),
	"spine_03": Vector3(0.0, 1.28, 0.0),
	"spine_01": Vector3(0.0, 1.02, 0.0),
	"upperarm_l": Vector3(-0.30, 1.38, 0.0),
	"upperarm_r": Vector3(0.30, 1.38, 0.0),
	"lowerarm_l": Vector3(-0.34, 1.12, 0.0),
	"lowerarm_r": Vector3(0.34, 1.12, 0.0),
	"hand_l": Vector3(-0.36, 0.88, 0.0),
	"hand_r": Vector3(0.36, 0.88, 0.0),
	"thigh_l": Vector3(-0.12, 0.86, 0.0),
	"thigh_r": Vector3(0.12, 0.86, 0.0),
	"calf_l": Vector3(-0.12, 0.46, 0.0),
	"calf_r": Vector3(0.12, 0.46, 0.0),
}

func _make_skeleton() -> Skeleton3D:
	var skeleton := Skeleton3D.new()
	for bone_name in BONE_POS:
		var idx := skeleton.add_bone(bone_name)
		var xf := Transform3D(Basis.IDENTITY, BONE_POS[bone_name])
		skeleton.set_bone_rest(idx, xf)
		skeleton.set_bone_pose_position(idx, BONE_POS[bone_name])
	return skeleton

## Body (layer-2 movement capsule) + skeleton + Hitboxes +
## a big visual mesh box. Returns the pieces.
func _make_character() -> Dictionary:
	var body := CharacterBody3D.new()
	body.collision_layer = 2 # movement capsule: never a shot target
	body.collision_mask = 1
	var move_shape := CollisionShape3D.new()
	var move_cap := CapsuleShape3D.new()
	move_cap.radius = 0.4
	move_cap.height = 1.8
	move_shape.shape = move_cap
	move_shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(move_shape)
	add_child_autofree(body)
	var skeleton := _make_skeleton()
	body.add_child(skeleton)
	var visual := MeshInstance3D.new()
	visual.name = "VisualMesh"
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.8, 1.8, 0.5)
	visual.mesh = box_mesh
	visual.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(visual)
	var hitboxes := Hitboxes.new()
	body.add_child(hitboxes)
	hitboxes.setup(skeleton, body, body)
	return {"body": body, "skeleton": skeleton,
		"visual": visual, "hitboxes": hitboxes}

func test_defs_invariant_height_covers_radius() -> void:
	# CapsuleShape3D clamps radius to height/2: a def with
	# height < 2*radius silently builds a slimmer capsule than
	# authored (chest was r=0.18, not 0.20). Pin the invariant
	# and the built shape's actual radius/height.
	assert_eq(Hitboxes.DEFS.size(), 14, "14 capsules defined")
	for bone_name in Hitboxes.DEFS:
		var def: Array = Hitboxes.DEFS[bone_name]
		assert_gte(float(def[2]), 2.0 * float(def[1]),
			"%s height >= 2*radius" % bone_name)
		var shape := Hitboxes._shared_shape(bone_name,
			PlayerSnapshot.Stance.STAND)
		assert_almost_eq(shape.radius, float(def[1]), 0.001,
			"%s built radius is the authored radius" % bone_name)
		assert_almost_eq(shape.height, float(def[2]), 0.001,
			"%s built height is the authored height" % bone_name)

func test_fourteen_capsules_nine_zones_no_mesh() -> void:
	var c := _make_character()
	var hitboxes: Hitboxes = c["hitboxes"]
	assert_eq(hitboxes.boxes().size(), 14, "14 capsules built")
	assert_true(hitboxes.is_complete(), "complete set")
	assert_eq(hitboxes.zones().size(), 9, "9 distinct zones")
	var counts := {}
	for box in hitboxes.boxes():
		counts[box.zone] = int(counts.get(box.zone, 0)) + 1
		# Separate from the visual mesh: an Area3D volume on the
		# hitbox layer only, one capsule shape, no mesh nodes.
		assert_eq(box.collision_layer, Hitbox.LAYER_BIT,
			"%s on layer 6 only" % box.bone_name)
		assert_eq(box.collision_mask, 0, "%s detects nothing" % box.bone_name)
		assert_false(box.monitoring, "%s never monitors" % box.bone_name)
		assert_true(box.monitorable, "%s is ray-detectable" % box.bone_name)
		assert_eq(String(box.get_meta("hit_zone")), box.zone)
		assert_eq(box.get_child_count(), 1, "%s one shape child" % box.bone_name)
		var shape_node := box.get_child(0) as CollisionShape3D
		assert_not_null(shape_node, "%s child is a CollisionShape3D" % box.bone_name)
		assert_true(shape_node.shape is CapsuleShape3D,
			"%s shape is a capsule, not mesh geometry" % box.bone_name)
	assert_eq(hitboxes.find_children("*", "MeshInstance3D", true, false).size(),
		0, "no MeshInstance3D anywhere under Hitboxes")
	for zone in ["head", "neck", "chest", "abdomen"]:
		assert_eq(int(counts[zone]), 1, "%s x1" % zone)
	for zone in ["upper_arm", "lower_arm", "hand", "thigh", "calf"]:
		assert_eq(int(counts[zone]), 2, "%s x2 (both sides)" % zone)
	# Setup is idempotent: no duplicate set stacking.
	hitboxes.setup(c["skeleton"], c["body"], c["body"])
	assert_eq(hitboxes.boxes().size(), 14, "second setup adds nothing")

func test_visual_mesh_and_movement_capsule_are_not_the_hitbox() -> void:
	var c := _make_character()
	var hitboxes: Hitboxes = c["hitboxes"]
	hitboxes.update_now()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var head_y: float = hitboxes.box_for_bone("Head").global_position.y
	var gun := GunData.new()
	gun.base_damage = 10.0
	gun.headshot_mult = 2.0
	# Ray down -Z at head height: passes through the visual mesh
	# box (z 0.25..-0.25, no collision) and the layer-2 movement
	# capsule (r 0.4, top 1.8, excluded from SHOT_MASK) and must
	# resolve on the head capsule alone.
	var shot := ShotPipeline.resolve_shot(gun, {
		"origin": Vector3(0.0, head_y, 5.0), "basis": Basis.IDENTITY,
		"spread_deg": 0.0, "seed_value": 7,
		"space": hitboxes.get_world_3d().direct_space_state,
		"exclude": [], "range_m": 50.0})
	assert_true(bool(shot["hit"]), "head ray hits")
	assert_eq(String(shot["zone"]), "head", "zone from capsule, not mesh/body")
	assert_true(shot["collider"] is Hitbox, "collider is the Hitbox area")
	# Hiding + freeing the visual mesh changes no capsule.
	var before := hitboxes.capsule_segments()
	(c["visual"] as MeshInstance3D).visible = false
	(c["visual"] as MeshInstance3D).queue_free()
	await get_tree().process_frame
	var after := hitboxes.capsule_segments()
	assert_eq(after.size(), before.size(), "mesh removal keeps 14 capsules")
	for i in before.size():
		assert_eq(after[i]["a"], before[i]["a"], "segment a unchanged")
		assert_eq(after[i]["b"], before[i]["b"], "segment b unchanged")
		assert_eq(after[i]["radius"], before[i]["radius"])

func test_capsule_segments_geometry_and_freshness() -> void:
	var c := _make_character()
	var hitboxes: Hitboxes = c["hitboxes"]
	var segments := hitboxes.capsule_segments()
	assert_eq(segments.size(), 14, "one segment per capsule")
	for segment in segments:
		var def: Array = Hitboxes.DEFS[segment["bone"]]
		assert_eq(String(segment["zone"]), String(def[0]))
		assert_almost_eq(float(segment["radius"]), float(def[1]), 0.001,
			"%s segment radius = authored radius" % segment["bone"])
		var axis_len: float = (segment["a"] as Vector3).distance_to(segment["b"])
		assert_almost_eq(axis_len,
			maxf(float(def[2]) - 2.0 * float(def[1]), 0.0), 0.001,
			"%s axis length = height - 2*radius" % segment["bone"])
	# Freshness: move the body, read segments WITHOUT update_now.
	# Lag-comp recording must not carry a LOD-tick-stale pose.
	(c["body"] as Node3D).global_position += Vector3(2.0, 0.0, -3.0)
	var moved := hitboxes.capsule_segments()
	for i in segments.size():
		assert_eq(moved[i]["a"],
			(segments[i]["a"] as Vector3) + Vector3(2.0, 0.0, -3.0),
			"segments re-snap to the skeleton on read")

func test_shared_shapes_and_stance_scale() -> void:
	var a := _make_character()
	var b := _make_character()
	var ha: Hitboxes = a["hitboxes"]
	var hb: Hitboxes = b["hitboxes"]
	var shape_a: Shape3D = ha.box_for_bone("Head").get_node("Shape").shape
	var shape_b: Shape3D = hb.box_for_bone("Head").get_node("Shape").shape
	assert_same(shape_a, shape_b, "characters share (bone, stance) capsules")
	ha.set_stance(PlayerSnapshot.Stance.PRONE)
	var prone: CapsuleShape3D = ha.box_for_bone("Head").get_node("Shape").shape
	assert_almost_eq(prone.radius, 0.12 * 0.82, 0.001,
		"prone capsule radius scales 0.82")
	assert_almost_eq((shape_b as CapsuleShape3D).radius, 0.12, 0.001,
		"other character untouched by stance swap")
	assert_lte(Hitboxes.shared_shape_count(), 56,
		"shared capsules bounded by 14 bones x 4 stances")

func test_lag_history_uses_capsules_interpolated() -> void:
	var c := _make_character()
	var hitboxes: Hitboxes = c["hitboxes"]
	var lag := LagCompensation.new()
	# Record the real capsule set at x=0 (t=1000), then x=1
	# (t=1100): history samples carry all 14 capsules.
	(c["body"] as Node3D).global_position = Vector3(0, 0, -10)
	lag.record(8, 1000, Vector3(0, 0, -10), 0.0, 0.0, -1,
		PlayerSnapshot.Stance.STAND, hitboxes.capsule_segments())
	(c["body"] as Node3D).global_position = Vector3(1, 0, -10)
	lag.record(8, 1100, Vector3(1, 0, -10), 0.0, 0.0, -1,
		PlayerSnapshot.Stance.STAND, hitboxes.capsule_segments())
	var mid := lag.sample_at(8, 1050)
	assert_false(mid.is_empty(), "interpolated sample exists")
	assert_eq((mid["hitboxes"] as Array).size(), 14,
		"history sample carries 14 capsules")
	assert_almost_eq((mid["position"] as Vector3).x, 0.5, 0.01)
	var zones := {}
	for box in mid["hitboxes"]:
		zones[box["zone"]] = true
	assert_eq(zones.size(), 9, "history capsules cover 9 zones")

func test_lag_history_capsules_rotate_with_yaw() -> void:
	# Target turns in place 0 -> 90 deg over 100 ms. The capsule
	# offset +X at yaw 0 sits at -Z offset at yaw 90; the
	# interpolated sample (yaw 45) must carry it to the 45 deg
	# offset, not leave it at the nearest sample's heading.
	var lag := LagCompensation.new()
	var cap0 := [{"zone": "head", "bone": "Head",
		"a": Vector3(0.3, 1.5, -10), "b": Vector3(0.3, 1.7, -10),
		"radius": 0.12}]
	var cap1 := [{"zone": "head", "bone": "Head",
		"a": Vector3(0.0, 1.5, -10.3), "b": Vector3(0.0, 1.7, -10.3),
		"radius": 0.12}]
	lag.record(8, 1000, Vector3(0, 0, -10), 0.0, 0.0, -1, 0, cap0)
	lag.record(8, 1100, Vector3(0, 0, -10), PI / 2.0, 0.0, -1, 0, cap1)
	var mid := lag.sample_at(8, 1050)
	assert_almost_eq(float(mid["yaw"]), PI / 4.0, 0.001, "yaw interpolated")
	var a: Vector3 = mid["hitboxes"][0]["a"]
	var expected := Vector3(0.3, 0, 0).rotated(Vector3.UP, PI / 4.0) \
		+ Vector3(0, 1.5, -10)
	assert_almost_eq(a.x, expected.x, 0.01, "capsule rotated with yaw (x)")
	assert_almost_eq(a.y, expected.y, 0.01, "capsule height kept")
	assert_almost_eq(a.z, expected.z, 0.01, "capsule rotated with yaw (z)")

func test_rewound_ray_validates_against_capsules() -> void:
	var sample := {"position": Vector3(0, 0, -10), "hitboxes": [
		{"zone": "head", "bone": "Head", "a": Vector3(0, 1.52, -10),
			"b": Vector3(0, 1.68, -10), "radius": 0.12},
		{"zone": "chest", "bone": "spine_03", "a": Vector3(0, 1.35, -10),
			"b": Vector3(0, 1.35, -10), "radius": 0.20},
	]}
	var gun := GunData.new()
	var verdict := ShotPipeline.validate_rewound_ray(null,
		Vector3(0, 1.6, 0), Vector3(0, 1.6, -10), sample, [], gun)
	assert_true(bool(verdict["ok"]), "rewound head capsule hit passes")
	assert_eq(String(verdict["zone"]), "head", "zone from rewound capsule")
	verdict = ShotPipeline.validate_rewound_ray(null,
		Vector3(0, 1.6, 0), Vector3(1.0, 1.6, -10), sample, [], gun)
	assert_false(bool(verdict["ok"]),
		"segment missing every recorded capsule rejects (no axis rescue)")
	assert_eq(String(verdict["reason"]), "rewound_ray_misses_target")

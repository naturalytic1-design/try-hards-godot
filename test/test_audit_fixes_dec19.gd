## Audit fixes 2026-12-19 (external code audit, player_movement pass):
## 1. Aim assist had no target provider — PlayerCombat.visible_target_dirs
##    never existed, so TouchUI's assist was inert in game.
## 2. Wall penetration in ShotPipeline.resolve_shot never measured
##    cover thickness — the continuation ray started inside thick
##    walls and exited the far side (server validation already
##    measured; the local/offline path did not).
## 3. Mantle path clearance sampled only the landing point ([1.0]),
##    so the climb could clip overhangs mid-trajectory.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gtest=res://test/test_audit_fixes_dec19.gd -gexit
extends GutTest

func _physics_settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame

func _add_box(pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	add_child_autofree(body)
	return body

## Chest hitbox enemy at `pos` (feet), chest at +1.2 m.
func _add_enemy(pos: Vector3, damage_target: Node = null) -> Hitbox:
	var owner_body := Node3D.new()
	owner_body.position = pos
	add_child_autofree(owner_body)
	var dt: Node = damage_target
	if dt == null:
		dt = PlayerCombat.new()
		add_child_autofree(dt)
	var box := Hitbox.new()
	box.setup("chest", "spine", owner_body, dt)
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.2
	cap.height = 0.6
	shape.shape = cap
	box.add_child(shape)
	box.position = Vector3(0.0, 1.2, 0.0)
	owner_body.add_child(box)
	return box

func _make_combat_with_camera() -> PlayerCombat:
	var combat := PlayerCombat.new()
	add_child_autofree(combat)
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.6, 0.0)
	add_child_autofree(cam)
	combat.fps_camera = cam
	return combat

# --- 1. Aim-assist target provider ---

func test_visible_target_dirs_finds_live_enemy_in_front() -> void:
	var combat := _make_combat_with_camera()
	_add_enemy(Vector3(0.0, 0.0, -10.0))
	await _physics_settle()
	var dirs: Array = combat.visible_target_dirs()
	assert_eq(dirs.size(), 1, "one live enemy in front gives one target dir")
	if dirs.size() == 1:
		assert_almost_eq((dirs[0] as Vector3).z, -1.0, 0.05,
			"dir points from camera toward the enemy chest")

func test_visible_target_dirs_blocked_by_wall() -> void:
	var combat := _make_combat_with_camera()
	_add_enemy(Vector3(0.0, 0.0, -10.0))
	_add_box(Vector3(0.0, 1.5, -5.0), Vector3(4.0, 3.0, 0.5))
	await _physics_settle()
	assert_eq(combat.visible_target_dirs().size(), 0,
		"enemy behind a wall does not magnetise the crosshair")

func test_visible_target_dirs_skips_dead_behind_and_self() -> void:
	var combat := _make_combat_with_camera()
	var dead := PlayerCombat.new()
	add_child_autofree(dead)
	dead.is_dead = true
	dead.health = 0.0
	_add_enemy(Vector3(0.0, 0.0, -10.0), dead)
	_add_enemy(Vector3(0.0, 0.0, 10.0)) # behind the camera
	_add_enemy(Vector3(1.0, 0.0, -10.0), combat) # own hitboxes
	await _physics_settle()
	assert_eq(combat.visible_target_dirs().size(), 0,
		"dead, behind-camera and self targets are all excluded")

# --- 2. Wall penetration thickness (local resolve_shot path) ---

func _resolve_ak_shot() -> Dictionary:
	var gun := GunData.load_for_kind(WeaponDefs.WeaponKind.AK)
	return ShotPipeline.resolve_shot(gun, {
		"origin": Vector3(0.0, 1.2, 0.0),
		"basis": Basis.IDENTITY,
		"spread_deg": 0.0,
		"seed_value": 1,
		"space": get_tree().root.get_world_3d().direct_space_state,
		"exclude": [],
		"range_m": GameConfig.SHOT_RANGE,
	})

func test_resolve_shot_cannot_penetrate_thick_wall() -> void:
	_add_enemy(Vector3(0.0, 0.0, -10.0))
	_add_box(Vector3(0.0, 1.5, -5.0), Vector3(4.0, 3.0, 1.0)) # 1 m >> AK pen 0.2
	await _physics_settle()
	var result := _resolve_ak_shot()
	assert_true(bool(result["hit"]), "shot hits the wall")
	assert_false(bool(result["penetrated"]),
		"1 m wall is not penetrated by a 0.2 m penetration gun")
	assert_almost_eq((result["position"] as Vector3).z, -4.5, 0.05,
		"hit resolves on the wall face, not the enemy behind it")

func test_resolve_shot_penetrates_thin_cover() -> void:
	_add_enemy(Vector3(0.0, 0.0, -10.0))
	_add_box(Vector3(0.0, 1.5, -5.0), Vector3(4.0, 3.0, 0.1)) # 0.1 m < AK pen 0.2
	await _physics_settle()
	var result := _resolve_ak_shot()
	assert_true(bool(result["penetrated"]), "thin cover still penetrates")
	assert_almost_eq((result["position"] as Vector3).z, -9.8, 0.3,
		"penetrated shot resolves on the enemy chest behind the cover")

# --- 3. Mantle trajectory clearance ---

func test_mantle_path_clear_samples_trajectory_not_just_landing() -> void:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	add_child_autofree(m)
	var from := Vector3(0.0, 0.0, 0.0)
	var to := Vector3(0.0, 1.3, -1.0)
	await _physics_settle()
	var space: PhysicsDirectSpaceState3D = get_tree().root.get_world_3d().direct_space_state
	assert_true(m._mantle_path_clear(space, from, to),
		"clear trajectory passes")
	# Overhang over the rise point (s=0.5: pos (0,1.3,0), folded
	# capsule centre y 1.66) that the landing sample never touches.
	var blocker := _add_box(Vector3(0.0, 1.66, 0.0), Vector3(1.0, 0.5, 0.5))
	await _physics_settle()
	assert_false(m._mantle_path_clear(space, from, to),
		"overhang mid-trajectory rejects the mantle (was: landing-only)")
	blocker.queue_free()
	await _physics_settle()
	assert_true(m._mantle_path_clear(space, from, to),
		"removing the overhang clears the path again")

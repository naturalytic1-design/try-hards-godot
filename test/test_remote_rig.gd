## Rig stream tests — the remote player is the REAL UAL rig, not a
## capsule placeholder (BUILD 10 headline job; rig source of truth
## switched from the 72-joint Cinevva rig to the 65-joint UAL rig in
## BUILD 11). A remote PlayerSync carries the 65-joint rig the bots use (CharacterAnimation +
## AnimationTree, meshes visible), drives its gait from the synced
## movement (speed derived from the interpolated position delta — state
## packets carry pos/yaw/pitch only, no protocol change), hides the rig
## with the node on death, and keeps the collision capsule as the
## hitbox on layer 2.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -ginclude_subdirs=false -gtest=test_remote_rig.gd \
##     -gjunit_xml_file=res://test/junit-remote-rig.xml -gexit
extends GutTest

const FRAME_DELTA := 1.0 / 60.0

func _make_remote(peer_id: int = 7) -> PlayerSync:
	var s := PlayerSync.new()
	s.peer_id = peer_id
	s.player_name = "Remote %d" % peer_id
	s.is_local = false
	add_child_autofree(s) # _ready builds the body + rig here
	return s

## Advance the synced target at a steady speed (m/s) toward -Z for
## `frames` frames, driving the puppet's _process by hand so the test
## is deterministic (no engine frames pass inside a test function).
## The puppet lerps at INTERP_RATE, so after the first frames it tracks
## the target at the target's speed in steady state.
func _drive_frames(s: PlayerSync, speed: float, frames: int) -> void:
	for i in frames:
		s._target_position += Vector3(0.0, 0.0, -speed * FRAME_DELTA)
		s._process(FRAME_DELTA)

func _all_meshes(node: Node) -> Array:
	return node.find_children("*", "MeshInstance3D", true, false)

# --- The rig is present, the capsule mesh is gone ---

func test_remote_has_rig_skeleton_and_tree() -> void:
	var s := _make_remote()
	assert_not_null(s.character_anim, "remote sync has a CharacterAnimation driver")
	assert_true(s.character_anim is CharacterAnimation, "the driver is a CharacterAnimation")
	var anim: CharacterAnimation = s.character_anim
	assert_not_null(anim.skeleton, "the rig has a Skeleton3D")
	assert_not_null(anim.anim_tree, "the rig has an AnimationTree")
	assert_true(anim.anim_tree.active, "the AnimationTree is active")
	# BUILD 12 E2: 65, not 72 — the rig source of truth switched from the
	# 72-joint Cinevva rig to the 65-joint UAL rig in BUILD 11; the test
	# still asserted the old count. The game is correct; the test was stale.
	assert_eq(anim.skeleton.get_bone_count(), 65, "the UAL rig has 65 joints")
	# The tree's travel("Alive") only takes effect on the next processed
	# frame, so the state reads Start until a frame passes. The reveal
	# runs in PlayerSync._process, which fires before the tree's own
	# process in the same frame — so allow a few frames for both the
	# transition and the reveal to land, in either order.
	assert_eq(anim.current_tree_state(), "Start", "the tree starts in Start before its first processed frame")
	assert_false(s.character_anim.visible, "the rig starts hidden so the bind pose is never on screen")
	var alive := false
	for i in 5:
		await get_tree().process_frame
		if anim.current_tree_state() == "Alive":
			alive = true
			break
	assert_true(alive, "the Life state machine entered Alive")
	var revealed := false
	for i in 5:
		await get_tree().process_frame
		if s.character_anim.visible:
			revealed = true
			break
	assert_true(revealed, "the rig is revealed once the tree is Alive")

func test_remote_has_no_capsule_mesh() -> void:
	var s := _make_remote()
	assert_null(s.get_node_or_null("BodyMesh"), "no placeholder BodyMesh node")
	for mesh_inst in _all_meshes(s):
		assert_false((mesh_inst as MeshInstance3D).mesh is CapsuleMesh, "no CapsuleMesh anywhere in the remote visual")

func test_remote_rig_meshes_visible() -> void:
	var s := _make_remote()
	var meshes := _all_meshes(s.character_anim)
	assert_true(meshes.size() > 0, "the rig actually has meshes (not an empty rig)")
	# Step 4: the mannequin splits into modular slot meshes; the
	# original is hidden, every slot/prop mesh is visible.
	var visible_slots := 0
	for mesh_inst in meshes:
		var mi := mesh_inst as MeshInstance3D
		if mi.name.begins_with("Slot_"):
			visible_slots += 1
			assert_true(mi.visible, "slot mesh %s is visible" % mi.name)
		elif mi.name == "Mannequin":
			assert_false(mi.visible, "split-away original mannequin is hidden")
	assert_eq(visible_slots, 5, "five geometry slots on the remote body")

func test_remote_rig_faces_synced_forward() -> void:
	var s := _make_remote()
	var rig: Node = s.character_anim.get_child(0)
	assert_true(rig is Node3D, "the rig root is a Node3D")
	assert_almost_eq((rig as Node3D).rotation.y, PI, 0.001, "rig rotated PI like the bots (Cinevva faces +Z, body faces -Z)")

func test_rig_scene_is_shared_across_remotes() -> void:
	var a := _make_remote(7)
	var b := _make_remote(8)
	assert_not_null(PlayerSync.shared_rig_scene(), "the rig scene is cached after the first remote spawns")
	assert_not_same(a.character_anim.anim_player, b.character_anim.anim_player, "each remote has its own AnimationPlayer (per-instance state)")
	assert_eq(a.character_anim.skeleton.get_bone_count(), b.character_anim.skeleton.get_bone_count(), "both remotes run the same rig")

func test_local_sync_has_no_rig() -> void:
	var s := PlayerSync.new()
	s.peer_id = 1
	s.player_name = "Local"
	s.is_local = true
	add_child_autofree(s)
	assert_null(s.character_anim, "the local logic-only node builds no visual")
	assert_null(s.get_node_or_null("CharacterAnimation"), "the local node has no CharacterAnimation child")

# --- Animation follows the synced speed ---

func test_anim_idle_at_zero_speed() -> void:
	var s := _make_remote()
	s.set_state_direct(Vector3.ZERO, 0.0, 0.0)
	_drive_frames(s, 0.0, 30)
	assert_almost_eq(s.character_anim.current_blend(), 0.0, 0.05, "standing still blends to Idle")

func test_anim_walk_at_walk_speed() -> void:
	var s := _make_remote()
	s.set_state_direct(Vector3.ZERO, 0.0, 0.0)
	_drive_frames(s, GameConfig.WALK_SPEED, 60)
	assert_almost_eq(s.character_anim.current_blend(), GameConfig.WALK_SPEED, 0.5, "walking at 4.8 m/s blends to the walk point")
	# BUILD 12 E2: ~1.59, not 1.0 — the UAL ladder (Walk 0.92, Jog 2.49,
	# Sprint 3.01, re-measured in c08de96) tops out at Sprint 3.01, so
	# walk at 4.8 m/s plays the Sprint clip at 4.8/3.01 ≈ 1.59x. The old
	# 1.0 expectation was written against the pre-remeasure ladder
	# (Sprint 4.83). 1.59x is below the 1.76x leg-blur threshold the old
	# list hit; walk/sprint differ by cadence (same clip, 15% apart) and
	# tac is clearly faster — documented in character_animation.gd.
	assert_almost_eq(s.character_anim.current_step_rate(), 1.0, 0.15, "walk at 4.8 m/s plays at ~1.0x (stance-speed natives, 2026-12-11)")

func test_anim_run_at_run_speed() -> void:
	var s := _make_remote()
	s.set_state_direct(Vector3.ZERO, 0.0, 0.0)
	_drive_frames(s, GameConfig.RUN_SPEED, 60)
	assert_almost_eq(s.character_anim.current_blend(), GameConfig.RUN_SPEED, 0.5, "running at 5.5 m/s blends past the walk point")
	assert_true(s.character_anim.current_blend() > 4.8, "run blends above walk — walk and run are distinct gaits")

func test_anim_returns_to_idle_when_remote_stops() -> void:
	var s := _make_remote()
	s.set_state_direct(Vector3.ZERO, 0.0, 0.0)
	_drive_frames(s, GameConfig.WALK_SPEED, 60)
	assert_true(s.character_anim.current_blend() > 4.0, "moving first (sanity)")
	_drive_frames(s, 0.0, 90) # target stops; the puppet settles onto it
	# The blend guard only writes on a >0.05 change, so the decaying
	# speed freezes the blend near ~0.26, not exactly 0 — still deep in
	# the Idle band (walk point is 1.2), not a walk.
	assert_lt(s.character_anim.current_blend(), 0.5, "stopping returns the blend to the Idle band")

func test_anim_drive_remote_contract() -> void:
	# Direct contract check (same calls the bots use): the embedded
	# driver maps replicated speed to blend without any _process.
	# The blend is DAMPED (BlendEngine, 12 m/s per second), so each
	# speed is driven until it settles before asserting.
	var s := _make_remote()
	var anim: CharacterAnimation = s.character_anim
	for i in range(40):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		await get_tree().physics_frame
	assert_almost_eq(anim.current_blend(), 0.0, 0.01, "IDLE at 0 blends to Idle")
	for i in range(40):
		anim.drive_remote(4.8, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
	assert_almost_eq(anim.current_blend(), 4.8, 0.01, "MOVE at 4.8 blends to walk")
	for i in range(40):
		anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
	assert_almost_eq(anim.current_blend(), 5.5, 0.01, "MOVE at 5.5 blends to run")

# --- Death hides the rig; the hitbox stays ---

func test_death_hides_rig() -> void:
	var s := _make_remote()
	s.apply_remote_health(0.0, true, 2)
	assert_false(s.visible, "dead remote player is hidden")
	assert_false(s.is_visible_in_tree(), "the rig hides with the node (it is a child)")
	assert_true(s._shape.disabled, "dead remote player cannot be shot")
	s.apply_remote_health(100.0, false, 0)
	assert_true(s.visible, "respawned remote player is visible again")
	assert_true(s.is_visible_in_tree(), "the rig comes back with the node")

func test_hitbox_capsule_still_present_on_layer_2() -> void:
	var s := _make_remote()
	assert_eq(s.collision_layer, 2, "remote sync is on layer 2 like the bots")
	assert_not_null(s._shape, "remote sync has a collision shape")
	assert_true(s._shape.shape is CapsuleShape3D, "the hitbox is still a capsule")
	var capsule: CapsuleShape3D = s._shape.shape as CapsuleShape3D
	assert_almost_eq(capsule.radius, 0.4, 0.001, "hitbox radius 0.4")
	assert_almost_eq(capsule.height, 1.8, 0.001, "hitbox height 1.8")

func test_remote_is_hittable_by_raycast() -> void:
	# A real physics query against the hitbox: a ray down through the
	# capsule must hit this node's collider.
	var s := _make_remote()
	s.set_state_direct(Vector3.ZERO, 0.0, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space: PhysicsDirectSpaceState3D = s.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(0.0, 3.0, 0.0), Vector3(0.0, 0.0, 0.0))
	query.collision_mask = 2
	var hit: Dictionary = space.intersect_ray(query)
	assert_false(hit.is_empty(), "a ray through the capsule hits something on layer 2")
	assert_same(hit.get("collider"), s, "the ray hits the remote player's hitbox")

# --- Yaw follows the synced yaw ---

func test_remote_yaw_follows_synced_yaw() -> void:
	var s := _make_remote()
	s.set_state_direct(Vector3.ZERO, 0.0, 0.0)
	s._target_yaw = 1.2
	for i in 60:
		s._process(FRAME_DELTA)
	assert_almost_eq(s.rotation.y, 1.2, 0.02, "remote yaw converges on the synced yaw")
	var rig: Node = s.character_anim.get_child(0)
	assert_almost_eq((rig as Node3D).rotation.y, PI, 0.001, "the rig keeps its PI facing correction while the node turns")

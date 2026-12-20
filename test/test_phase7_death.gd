## Phase 7 ragdoll / death cam / killcam tests (Patrick
## 2026-12-20): PhysicalBone3D ragdoll on the TPS skeleton with a
## low-end active cap + procedural fallback, local death cam
## (fall/roll/look-at-killer), InputFrame killcam recorder +
## killer-POV replay with skip, respawn flow intact.
extends GutTest

func after_each() -> void:
	assert_eq(RagdollDeath.active_count(), 0,
		"no ragdoll leaks between tests")

## Programmatic UAL-shaped skeleton (same bone names/chain as the
## real rig): pelvis -> spine x3 -> neck -> head, clavicle ->
## upperarm -> lowerarm, thigh -> calf. Bone Y runs along the
## limb, child offsets +Y, exactly the hitbox convention.
func _skeleton() -> Skeleton3D:
	var skel := Skeleton3D.new()
	var defs := [
		["root", -1, Vector3.ZERO],
		["pelvis", 0, Vector3(0, 0.95, 0)],
		["spine_01", 1, Vector3(0, 0.14, 0)],
		["spine_02", 2, Vector3(0, 0.13, 0)],
		["spine_03", 3, Vector3(0, 0.14, 0)],
		["neck_01", 4, Vector3(0, 0.17, 0)],
		["Head", 5, Vector3(0, 0.09, 0)],
		["clavicle_l", 4, Vector3(0.08, 0.14, 0)],
		["upperarm_l", 7, Vector3(0.16, 0.02, 0)],
		["lowerarm_l", 8, Vector3(0, 0.27, 0)],
		["clavicle_r", 4, Vector3(-0.08, 0.14, 0)],
		["upperarm_r", 10, Vector3(-0.16, 0.02, 0)],
		["lowerarm_r", 11, Vector3(0, 0.27, 0)],
		["thigh_l", 1, Vector3(0.09, -0.03, 0)],
		["calf_l", 13, Vector3(0, -0.40, 0)],
		["thigh_r", 1, Vector3(-0.09, -0.03, 0)],
		["calf_r", 15, Vector3(0, -0.40, 0)],
	]
	# Legs point DOWN: their bone Y must run down the limb, so the
	# thigh/calf rests carry a PI roll about X (Y -> -Y).
	for i in defs.size():
		var bone_name: String = defs[i][0]
		skel.add_bone(bone_name)
		skel.set_bone_parent(i, int(defs[i][1]))
		var basis := Basis.IDENTITY
		if bone_name.begins_with("thigh") or bone_name.begins_with("calf"):
			basis = Basis(Vector3.RIGHT, PI)
		skel.set_bone_rest(i, Transform3D(basis, defs[i][2]))
		skel.set_bone_pose_position(i, defs[i][2])
		skel.set_bone_pose_rotation(i, basis.get_rotation_quaternion())
	return skel

## CharacterAnimation stub carrying only the skeleton (the ragdoll
## reads anim.skeleton / anim.anim_tree; no clips needed).
func _anim_with_skeleton(pos: Vector3) -> CharacterAnimation:
	var anim := CharacterAnimation.new()
	anim.position = pos
	var skel := _skeleton()
	anim.add_child(skel)
	anim.skeleton = skel
	add_child_autofree(anim)
	return anim

func _floor() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	body.add_child(shape)
	add_child_autofree(body)

func test_ragdoll_builds_and_falls() -> void:
	_floor()
	var anim := _anim_with_skeleton(Vector3.ZERO)
	var rag := RagdollDeath.start_for(anim, Vector3(0, 1.6, -5))
	assert_not_null(rag, "ragdoll starts on a resolving rig")
	assert_eq(rag.bone_count, 16, "16 physical bones")
	assert_eq(RagdollDeath.active_count(), 1)
	var start_y := rag.pelvis_position().y
	for i in 70: # ~1.2 s of physics
		await get_tree().physics_frame
	assert_lt(rag.pelvis_position().y, start_y - 0.25,
		"pelvis fell toward the floor (was %.2f now %.2f)"
		% [start_y, rag.pelvis_position().y])
	assert_gt(rag.pelvis_position().y, -0.2, "corpse rests on the floor")
	rag.stop()
	assert_eq(RagdollDeath.active_count(), 0)

func test_ragdoll_cap_and_fallback() -> void:
	_floor()
	var rags: Array = []
	for i in RagdollDeath.MAX_ACTIVE:
		var anim := _anim_with_skeleton(Vector3(i * 3.0, 0, 0))
		var rag := RagdollDeath.start_for(anim, Vector3.ZERO)
		assert_not_null(rag, "ragdoll %d under the cap" % i)
		rags.append(rag)
	var extra := _anim_with_skeleton(Vector3(20, 0, 0))
	assert_null(RagdollDeath.start_for(extra, Vector3.ZERO),
		"past the cap = procedural fallback (null)")
	# A rig with no skeleton also falls back, never crashes.
	var bare := CharacterAnimation.new()
	add_child_autofree(bare)
	assert_null(RagdollDeath.start_for(bare, Vector3.ZERO))
	assert_null(RagdollDeath.start_for(null, Vector3.ZERO))
	for rag in rags:
		rag.stop()
	assert_eq(RagdollDeath.active_count(), 0)
	# Cap frees up after a stop (respawn path).
	var again := RagdollDeath.start_for(extra, Vector3.ZERO)
	assert_not_null(again, "slot reusable after stop")
	again.stop()

func test_combat_death_ragdoll_and_respawn() -> void:
	_floor()
	var movement := PlayerMovement.new()
	movement.collision_layer = 2
	var rig := Node3D.new()
	rig.position = Vector3.UP * 1.55
	movement.add_child(rig)
	movement.view_rig = rig
	var anim := CharacterAnimation.new()
	var skel := _skeleton()
	anim.add_child(skel)
	anim.skeleton = skel
	movement.add_child(anim)
	var combat := PlayerCombat.new()
	combat.is_local_player = false
	combat.respawn_delay_secs = 0.5
	movement.add_child(combat)
	combat.movement = movement
	combat.character_anim = anim
	add_child_autofree(movement)
	var killed := combat.apply_damage(500.0, false, Vector3(0, 1.6, -5))
	assert_true(killed)
	assert_true(combat.is_dead)
	assert_true(combat.ragdoll_active, "bot death ragdolls")
	assert_eq(RagdollDeath.active_count(), 1)
	combat._process(0.6) # respawn timer elapses
	assert_false(combat.is_dead, "respawn flow intact")
	assert_false(combat.ragdoll_active, "ragdoll stopped on respawn")
	assert_eq(RagdollDeath.active_count(), 0)
	assert_almost_eq(combat.health, GameConfig.MAX_HEALTH, 0.01)

func test_death_cam_fall_roll_look_at_killer() -> void:
	var movement := PlayerMovement.new()
	var rig := Node3D.new()
	rig.position = Vector3.UP * 1.7
	movement.add_child(rig)
	movement.view_rig = rig
	add_child_autofree(movement)
	# Bots (death cam disabled) never run it.
	movement.begin_death_cam(Vector3(5, 1.6, 0))
	assert_false(movement.death_cam_active, "disabled = no death cam")
	movement.death_cam_enabled = true
	movement.request_state(PlayerMovement.State.DEAD)
	movement.begin_death_cam(Vector3(5, 1.6, 0)) # killer due east
	assert_true(movement.death_cam_active)
	for i in 60:
		movement.tick_death_cam(1.0 / 60.0)
		movement._update_pose_height(1.0 / 60.0)
		movement._update_fov_and_roll(1.0 / 60.0)
	assert_almost_eq(movement.death_cam_fall(), 1.0, 0.01, "fall complete")
	assert_almost_eq(movement.death_cam_eye_height(),
		PlayerMovement.DEATH_CAM_EYE_M, 0.05, "eye on the ground")
	assert_gt(absf(movement.camera_roll_deg), 20.0, "body roll applied")
	# Facing east = yaw -PI/2 in rig convention.
	assert_almost_eq(wrapf(rig.rotation.y, -PI, PI), -PI / 2.0, 0.15,
		"look eased onto the killer")
	movement.on_combat_respawned()
	assert_false(movement.death_cam_active, "respawn clears death cam")

func _fighter(pos: Vector3, local: bool) -> Array:
	var movement := PlayerMovement.new()
	movement.position = pos
	var rig := Node3D.new()
	rig.position = Vector3.UP * 1.55
	movement.add_child(rig)
	movement.view_rig = rig
	var combat := PlayerCombat.new()
	combat.is_local_player = local
	movement.add_child(combat)
	combat.movement = movement
	add_child_autofree(movement)
	return [movement, combat]

func test_killcam_records_and_replays_killer_pov() -> void:
	var kc := Killcam.new()
	add_child_autofree(kc)
	var local := _fighter(Vector3.ZERO, true)
	var killer := _fighter(Vector3(-6, 0, 0), false)
	kc.register("local", local[0], local[1], "YOU")
	kc.register("bot-1", killer[0], killer[1], "BOT-1")
	kc.register("bot-1", killer[0], killer[1], "BOT-1") # idempotent
	assert_eq(kc.tracked_count(), 2)
	# No killer known yet: no replay.
	assert_false(kc.start_replay(), "unknown killer = death cam only")
	# 4 s of samples: killer strafes east, firing.
	var frame := InputFrame.new(1, Vector2(0, 1), Vector2.ZERO,
		InputFrame.Btn.FIRE, InputFrame.Btn.FIRE, 0)
	(killer[0] as PlayerMovement).current_frame = frame
	for i in 81:
		kc._time = float(i) / Killcam.SAMPLE_HZ
		(killer[0] as PlayerMovement).position.x = -6.0 + float(i) * 0.05
		kc._sample_all()
	assert_gt(kc.sample_count(), 100, "ring holds both bodies")
	var killer_samples := kc.samples_for("bot-1", 0.0, kc._time)
	assert_gt(killer_samples.size(), 60)
	assert_true((int(killer_samples[10]["buttons"]) & InputFrame.Btn.FIRE) != 0,
		"InputFrame buttons recorded")
	# The kill: killer's combat reports damage on the local player.
	(killer[1] as PlayerCombat).damage_dealt.emit("local", 34.0, "chest", true)
	assert_eq(kc.last_attacker_id(), "bot-1")
	assert_true(kc.start_replay(), "replay starts")
	assert_true(kc.is_replaying())
	assert_eq(kc.killer_name, "BOT-1")
	var early: Vector3 = kc.replay_pose_at(0.0)["pos"]
	var late: Vector3 = kc.replay_pose_at(Killcam.REPLAY_SECS)["pos"]
	assert_gt(late.x, early.x + 1.0, "camera retraces the killer path")
	var finished := [false]
	kc.replay_finished.connect(func() -> void: finished[0] = true)
	kc.stop_replay() # SKIP button path
	assert_false(kc.is_replaying())
	assert_true(finished[0], "skip emits replay_finished")
	kc.stop_replay() # respawn calls it again: safe no-op

func test_killcam_ring_prunes_and_stale_attacker() -> void:
	var kc := Killcam.new()
	add_child_autofree(kc)
	var killer := _fighter(Vector3.ZERO, false)
	kc.register("bot-1", killer[0], killer[1], "BOT-1")
	kc._time = 0.0
	kc._sample_all()
	kc._time = Killcam.WINDOW_SECS + 2.0
	kc._sample_all()
	assert_eq(kc.sample_count(), 1, "old samples pruned from the ring")
	(killer[1] as PlayerCombat).damage_dealt.emit("local", 10.0, "chest", false)
	kc._time += 30.0 # death long after the fight: not this killer
	assert_false(kc.start_replay(), "stale attribution = no replay")

func test_killcam_setting_persists_and_shares() -> void:
	var s := TryHardsSettings.new()
	assert_true(s.killcam_enabled, "killcam default on")
	s.killcam_enabled = false
	var path := "user://test_phase7_settings.cfg"
	s.save(path)
	var loaded := TryHardsSettings.load_settings(path)
	assert_false(loaded.killcam_enabled, "persisted")
	var other := TryHardsSettings.new()
	assert_true(other.import_share_code(s.export_share_code()))
	assert_false(other.killcam_enabled, "share code carries killcam")

func test_ragdoll_freeze_holds_pose() -> void:
	# Regression: PhysicalBone3D has no freeze flag (render capture
	# caught the script error); freeze must hold the settled pose.
	_floor()
	var anim := _anim_with_skeleton(Vector3.ZERO)
	var rag := RagdollDeath.start_for(anim, Vector3(0, 1.6, -5))
	assert_not_null(rag)
	await wait_physics_frames(90)
	rag._freeze()
	assert_true(rag.is_frozen())
	var held := rag.pelvis_position()
	await wait_physics_frames(30)
	assert_almost_eq(rag.pelvis_position().distance_to(held), 0.0, 0.01,
		"frozen corpse does not move")
	rag.stop()

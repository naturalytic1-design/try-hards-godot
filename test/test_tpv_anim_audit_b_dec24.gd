## TPV anim audit B (2026-12-24): crouch/prone/mantle/dive/idle/omni,
## capsule heights, transition pops. Pins the audit fixes:
## - prone height 0.68 clamped capsule radius 0.4 -> 0.34 and never
##   restored it (standing capsule stayed 0.68 m wide after prone)
## - mantle capsule kept stand height through the folded climb
## - remote (PlayerSync) capsule never shrank for crouch/prone/etc.
## - dive/slide/crouch -> prone fired the stand-height prone-entry
##   clip (pelvis pop +0.235 m/frame rendered); prone -> crouch
##   fired stand-height exit + crouch-enter (overshoot to standing)
## - mantle clip 0.667 s at rate 1 vs 0.5/0.65/0.9 s climbs
## - omni tac strafe/back played the forward tac gait (glide)
## - drive_bot mapped mantle/dive/air/ladder/downed to MOVE
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gselect=test_tpv_anim_audit_b_dec24.gd -gexit
extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	assert_not_null(rig_scene, "the rig GLB loads")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	return anim

func _make_movement() -> PlayerMovement:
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
	return m

func _capsule(m: Node) -> CapsuleShape3D:
	var shape: CollisionShape3D = m.get_node_or_null("CollisionShape3D") as CollisionShape3D
	return shape.shape as CapsuleShape3D

func _settle_pose_height(m: PlayerMovement, frames: int = 90) -> void:
	for i in range(frames):
		m._update_pose_height(1.0 / 60.0)

# --- capsule heights / radius restore ---

func test_prone_capsule_radius_restores_on_stand() -> void:
	var m := _make_movement()
	m.request_state(PlayerMovement.State.PRONE)
	_settle_pose_height(m)
	assert_almost_eq(_capsule(m).height, GameConfig.PRONE_CAPSULE_HEIGHT, 0.01,
		"prone capsule height 0.68")
	assert_almost_eq(_capsule(m).radius, 0.34, 0.01,
		"prone radius is height/2 (engine clamp, now explicit)")
	m.request_state(PlayerMovement.State.IDLE)
	_settle_pose_height(m)
	assert_almost_eq(_capsule(m).height, 1.8, 0.01, "stand height restored")
	assert_almost_eq(_capsule(m).radius, 0.4, 0.01,
		"stand radius restored to 0.4 (was stuck at 0.34)")

func test_crouch_slide_dive_capsule_heights() -> void:
	var m := _make_movement()
	m.request_state(PlayerMovement.State.CROUCH_IDLE)
	_settle_pose_height(m)
	assert_almost_eq(_capsule(m).height, 1.34, 0.01, "crouch capsule 1.34")
	assert_almost_eq(_capsule(m).radius, 0.4, 0.01, "crouch radius full")
	m.request_state(PlayerMovement.State.SLIDE)
	_settle_pose_height(m)
	assert_almost_eq(_capsule(m).height, GameConfig.SLIDE_CAPSULE_HEIGHT, 0.01,
		"slide capsule 0.9")
	m.request_state(PlayerMovement.State.AIR)
	m.current_pose = PlayerMovement.Pose.DIVE
	_settle_pose_height(m)
	assert_almost_eq(_capsule(m).height, GameConfig.PRONE_CAPSULE_HEIGHT, 0.01,
		"dive capsule prone height")
	m.current_pose = PlayerMovement.Pose.STAND
	_settle_pose_height(m)
	assert_almost_eq(_capsule(m).height, 1.8, 0.01,
		"plain air capsule stand height")
	assert_almost_eq(_capsule(m).radius, 0.4, 0.01, "radius restored after dive")

func test_mantle_capsule_is_crouch_height() -> void:
	var m := _make_movement()
	m.request_state(PlayerMovement.State.MANTLE)
	_settle_pose_height(m)
	assert_almost_eq(_capsule(m).height, 1.34, 0.01,
		"mantle capsule folded to crouch height (path-clear envelope)")

func test_remote_capsule_height_for_stance() -> void:
	assert_almost_eq(PlayerSync.capsule_height_for_stance(
		PlayerSnapshot.Stance.STAND), 1.8, 0.001, "remote stand 1.8")
	assert_almost_eq(PlayerSync.capsule_height_for_stance(
		PlayerSnapshot.Stance.CROUCH), 1.34, 0.001, "remote crouch 1.34")
	assert_almost_eq(PlayerSync.capsule_height_for_stance(
		PlayerSnapshot.Stance.SLIDE), GameConfig.SLIDE_CAPSULE_HEIGHT, 0.001,
		"remote slide")
	assert_almost_eq(PlayerSync.capsule_height_for_stance(
		PlayerSnapshot.Stance.PRONE), GameConfig.PRONE_CAPSULE_HEIGHT, 0.001,
		"remote prone/dive")

func test_remote_capsule_shrinks_and_restores() -> void:
	var sync := PlayerSync.new()
	add_child_autofree(sync) # _ready builds the capsule body
	for i in range(90):
		sync._update_capsule(1.0 / 60.0, PlayerSnapshot.Stance.PRONE)
	assert_almost_eq(_capsule(sync).height, GameConfig.PRONE_CAPSULE_HEIGHT,
		0.01, "remote prone capsule shrinks")
	for i in range(90):
		sync._update_capsule(1.0 / 60.0, PlayerSnapshot.Stance.STAND)
	assert_almost_eq(_capsule(sync).height, 1.8, 0.01, "remote stand restored")
	assert_almost_eq(_capsule(sync).radius, 0.4, 0.01,
		"remote radius restored")

# --- prone transition pops ---

func test_dive_to_prone_no_entry_clip_and_blend_snapped() -> void:
	var anim := _make_anim()
	anim.drive_remote(6.8, CharacterAnimation.RemoteState.DIVE)
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.PRONE)
	assert_ne(anim.anim_tree.get(CharacterAnimation.P_PRONE_ENTRY_REQ),
		AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE,
		"dive->prone does not fire stand-height prone entry")
	assert_almost_eq(anim.current_prone_blend(), 1.0, 0.05,
		"prone hold snapped under dive fade-out")

func test_crouch_to_prone_no_entry_clip() -> void:
	var anim := _make_anim()
	for i in range(30):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.CROUCH)
		await get_tree().physics_frame
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.PRONE)
	assert_ne(anim.anim_tree.get(CharacterAnimation.P_PRONE_ENTRY_REQ),
		AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE,
		"crouch->prone morphs on blends, no stand-height entry")

func test_stand_to_prone_still_fires_entry() -> void:
	var anim := _make_anim()
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.PRONE)
	assert_eq(anim.anim_tree.get(CharacterAnimation.P_PRONE_ENTRY_REQ),
		AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE,
		"stand->prone keeps the authored entry clip")

func test_prone_to_crouch_no_stand_height_clips() -> void:
	var anim := _make_anim()
	for i in range(30):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.PRONE)
		await get_tree().physics_frame
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.CROUCH)
	assert_ne(anim.anim_tree.get(CharacterAnimation.P_PRONE_EXIT_REQ),
		AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE,
		"prone->crouch does not fire stand-height prone exit")
	assert_ne(anim.anim_tree.get(CharacterAnimation.P_CROUCH_ENTER_REQ),
		AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE,
		"prone->crouch does not fire stand-height crouch enter")

func test_prone_to_stand_still_fires_exit() -> void:
	var anim := _make_anim()
	for i in range(30):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.PRONE)
		await get_tree().physics_frame
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
	assert_eq(anim.anim_tree.get(CharacterAnimation.P_PRONE_EXIT_REQ),
		AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE,
		"prone->stand keeps the authored exit clip")

# --- mantle timescale ---

func test_mantle_clip_timescaled_to_climb_duration() -> void:
	var anim := _make_anim()
	anim.play_mantle(true, false, GameConfig.MANTLE_CLIMB_SECS_CONTAINER)
	assert_almost_eq(float(anim.anim_tree.get(
		CharacterAnimation.P_MANTLE_TIMESCALE)), 0.667 / 0.9, 0.03,
		"container climb stretches clip to 0.9 s")
	anim.play_mantle(false, false, GameConfig.MANTLE_CLIMB_SECS)
	assert_almost_eq(float(anim.anim_tree.get(
		CharacterAnimation.P_MANTLE_TIMESCALE)), 0.667 / 0.5, 0.03,
		"low climb compresses clip to 0.5 s")

# --- omni tac gate ---

func test_tac_strafe_back_leave_forward_tac_gait() -> void:
	var anim := _make_anim()
	for i in range(40):
		anim.drive_remote(7.0, CharacterAnimation.RemoteState.MOVE,
			false, Vector2(0, 1))
		await get_tree().physics_frame
	assert_gt(anim._tac_blend, 0.8, "forward tac engages tac gait")
	for i in range(40):
		anim.drive_remote(7.0, CharacterAnimation.RemoteState.MOVE,
			false, Vector2(-1, 0))
		await get_tree().physics_frame
	assert_lt(anim._tac_blend, 0.2,
		"strafe tac leaves forward gait for directional locomotion")
	for i in range(40):
		anim.drive_remote(7.0, CharacterAnimation.RemoteState.MOVE,
			false, Vector2(0, -1))
		await get_tree().physics_frame
	assert_lt(anim._tac_blend, 0.2, "back tac leaves forward gait")

# --- drive_bot state mapping ---

func test_drive_bot_maps_mantle_and_dive() -> void:
	var anim := _make_anim()
	var bot := BotController.new()
	add_child_autofree(bot)
	bot.character_anim = anim
	bot.state = PlayerMovement.State.MANTLE
	anim.drive_bot(bot)
	assert_eq(anim._remote_state, CharacterAnimation.RemoteState.MANTLE,
		"mantling bot drives MANTLE, not MOVE")
	bot.state = PlayerMovement.State.AIR
	bot.current_pose = PlayerMovement.Pose.DIVE
	anim.drive_bot(bot)
	assert_eq(anim._remote_state, CharacterAnimation.RemoteState.DIVE,
		"diving bot drives DIVE, not MOVE")
	bot.current_pose = PlayerMovement.Pose.STAND
	bot.state = PlayerMovement.State.DOWNED
	anim.drive_bot(bot)
	assert_eq(anim._remote_state, CharacterAnimation.RemoteState.PRONE,
		"downed bot drives PRONE crawl")

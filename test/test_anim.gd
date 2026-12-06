## Anim stream tests — readable gait at PvP distance.
## The owner said the animations were "meh" and he "didn't know if any
## were inserted": the old BlendSpace topped out at Sprint 2.72 m/s while
## the game runs at 4.8-7.0, so every gait played a sprint clip at
## 1.76-2.57x speed (leg blur), and crouch played an upright sprint at
## 3x. These tests pin the fixes: blend follows real speed, step rate
## stays near 1.0 at game speeds, crouch is a distinct low branch, death
## is a distinct fall that holds, and the Net contract drive_remote()
## sets the right clip/state.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
extends GutTest

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-cinevva-wz-adjusted.glb")
	assert_not_null(rig_scene, "the rig GLB loads")
	var extra: AnimationLibrary = load("res://assets/characters/extra_library.tres") as AnimationLibrary
	assert_not_null(extra, "the extra library loads")
	var weapon: AnimationLibrary = load("res://assets/characters/weapon_library.tres") as AnimationLibrary
	assert_not_null(weapon, "the weapon library loads")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, weapon)
	return anim

func _locomotion(anim: CharacterAnimation) -> AnimationNodeBlendSpace2D:
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	return alive.get_node("Locomotion") as AnimationNodeBlendSpace2D

## Drive until the damped blend settles (the engine eases the blend
## vector at 12 m/s per second — a 0->7 step takes ~0.58 s — so a single
## drive call no longer lands on the target at once; see BlendEngine).
func _drive_until_settled(anim: CharacterAnimation, speed: float, state: int, frames: int = 40) -> void:
	for i in range(frames):
		anim.drive_remote(speed, state)
		await get_tree().physics_frame

func _hips_y(anim: CharacterAnimation) -> float:
	var hips: int = anim.skeleton.find_bone("mixamorig_Hips")
	if hips < 0:
		return -999.0
	return anim.skeleton.get_bone_global_pose(hips).origin.y

# --- The BlendSpace covers the real game speeds (2D since BUILD 10) ---
func test_blendspace_has_fast_points_to_tac_sprint() -> void:
	var anim := _make_anim()
	var loco := _locomotion(anim)
	assert_eq(loco.get_blend_point_count(), 9, "6 forward + 2 strafe + 1 backward: 9 points")
	# Forward axis keeps the measured natives (sorted by y).
	var forward_y := []
	for i in range(loco.get_blend_point_count()):
		var p: Vector2 = loco.get_blend_point_position(i)
		if absf(p.x) < 0.01:
			forward_y.append(p.y)
	forward_y.sort()
	# BlendSpace2D stores positions as float32, so match with tolerance.
	for expected in [4.83, 3.86]:
		var found := false
		for actual in forward_y:
			if absf(float(actual) - expected) < 0.01:
				found = true
		assert_true(found, "a forward point sits at %.2f (measured native)" % expected)

# --- Blend position follows the real (replicated) speed ---
func test_blend_position_follows_real_speed() -> void:
	var anim := _make_anim()
	await _drive_until_settled(anim, 0.0, CharacterAnimation.RemoteState.IDLE)
	assert_almost_eq(anim.current_blend(), 0.0, 0.01, "standing still blends to Idle")
	await _drive_until_settled(anim, 4.8, CharacterAnimation.RemoteState.MOVE)
	assert_almost_eq(anim.current_blend(), 4.8, 0.01, "walk 4.8 blends to the 4.8 point, not a saturated Sprint")
	await _drive_until_settled(anim, 5.5, CharacterAnimation.RemoteState.MOVE)
	assert_almost_eq(anim.current_blend(), 5.5, 0.01, "sprint 5.5 blends to the 5.5 point")
	await _drive_until_settled(anim, 7.0, CharacterAnimation.RemoteState.MOVE)
	assert_almost_eq(anim.current_blend(), 7.0, 0.01, "tac sprint 7.0 blends to the 7.0 point")

# --- Step rate stays near 1.0 at game speeds (the old code: 1.76 / 2.57) ---
func test_step_rate_near_one_at_game_speeds() -> void:
	var anim := _make_anim()
	await _drive_until_settled(anim, 4.8, CharacterAnimation.RemoteState.MOVE)
	assert_almost_eq(anim.current_step_rate(), 0.99, 0.06, "walk 4.8 plays at ~native rate, not 1.76x blur")
	await _drive_until_settled(anim, 7.0, CharacterAnimation.RemoteState.MOVE)
	assert_almost_eq(anim.current_step_rate(), 1.45, 0.06, "tac 7.0 plays at ~1.45x, not 2.57x blur")
	assert_true(anim.current_step_rate() < 1.6, "no game speed ever demands a leg-blurring rate")

# --- Crouch is a distinct low branch, not an upright sprint ---
func test_crouch_branch_is_distinct_and_low() -> void:
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	assert_true(alive.has_node("CrouchBlend"), "the crouch Blend2 is in the tree")
	assert_true(anim._has_crouch, "the driver knows the crouch branch")
	for i in range(20):
		anim.drive_remote(2.5, CharacterAnimation.RemoteState.CROUCH)
		await get_tree().physics_frame
	assert_almost_eq(anim.current_crouch_blend(), 1.0, 0.05, "crouch blend converges to 1")
	assert_true(_hips_y(anim) < 0.8, "crouched hips sit well below standing (~0.97 m), got %.2f" % _hips_y(anim))
	# Standing back up releases the branch.
	for i in range(20):
		anim.drive_remote(4.8, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
	assert_almost_eq(anim.current_crouch_blend(), 0.0, 0.05, "standing releases the crouch branch")

# --- Death is a distinct fall that holds (not a freeze, not a stand-up) ---
func test_death_falls_and_holds() -> void:
	var anim := _make_anim()
	anim.drive_remote(4.8, CharacterAnimation.RemoteState.MOVE)
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.DEAD)
	for i in range(10):
		await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Dead", "the tree travels to Dead")
	assert_true(anim.is_dead(), "is_dead() agrees with the tree state")
	# The Dead state plays the TRIMMED clip: the raw "Dead" spends its
	# first 1.25 s rising from a crouch; the trimmed copy starts at the
	# stagger and falls at once (length 2.96 -> ~1.71).
	assert_true(anim.anim_player.has_animation("trimmed/DeadTrimmed"), "the trimmed death clip is registered")
	var trimmed: Animation = anim.anim_player.get_animation("trimmed/DeadTrimmed")
	assert_almost_eq(trimmed.length, 2.96 - 1.25, 0.05, "trimmed death is ~1.71 s, preamble gone")
	# The trimmed clip ENDS prone: the last Hips position key is low.
	var hips_track := -1
	for t in range(trimmed.get_track_count()):
		var path: String = str(trimmed.track_get_path(t))
		if path.ends_with(":mixamorig_Hips") and trimmed.track_get_type(t) == Animation.TYPE_POSITION_3D:
			hips_track = t
			break
	assert_true(hips_track >= 0, "the trimmed death has a Hips position track")
	var last_key: int = trimmed.track_get_key_count(hips_track) - 1
	var end_pos: Vector3 = trimmed.track_get_key_value(hips_track, last_key)
	assert_true(end_pos.y < 0.5, "the death ends on the ground (hips %.2f m), got %.2f" % [end_pos.y, end_pos.y])
	# And it HOLDS: ten more frames in Dead, no return to Alive.
	for i in range(10):
		await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Dead", "death holds — no drift back to Alive")
	# Respawn travels back.
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
	for i in range(10):
		await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Alive", "a live state after DEAD respawns")

# --- Jump / slide / dive one-shots exist and fire without error ---
func test_drive_remote_jump_slide_dive_fire() -> void:
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	assert_true(alive.has_node("JumpShot"), "the Jump OneShot is in the tree (extra/jump)")
	assert_true(alive.has_node("SlideShot"), "the Slide OneShot is in the tree (Cinevva Slide)")
	assert_true(alive.has_node("DiveShot"), "the Dive OneShot is in the tree (extra/dive)")
	assert_true(anim._has_jump and anim._has_slide and anim._has_dive, "the driver knows all three clips")
	anim.drive_remote(5.0, CharacterAnimation.RemoteState.JUMP)
	anim.drive_remote(5.0, CharacterAnimation.RemoteState.MOVE) # landing aborts the jump
	anim.drive_remote(6.6, CharacterAnimation.RemoteState.SLIDE)
	anim.drive_remote(2.5, CharacterAnimation.RemoteState.MOVE) # slide end aborts the slide
	anim.drive_remote(5.0, CharacterAnimation.RemoteState.DIVE)
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.PRONE) # dive end aborts the dive
	await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Alive", "jump/slide/dive cycle leaves the tree Alive")

# --- drive_bot delegates to the same remote path (one drive, no drift) ---
func test_drive_bot_uses_remote_path() -> void:
	var anim := _make_anim()
	var bot := BotController.new()
	var bshape := CollisionShape3D.new()
	var bcap := CapsuleShape3D.new()
	bcap.radius = 0.4
	bcap.height = 1.8
	bshape.shape = bcap
	bshape.position = Vector3(0.0, 0.9, 0.0)
	bot.add_child(bshape)
	add_child_autofree(bot)
	bot.character_anim = anim
	# Run bot: blend follows its speed, step rate near 1. The blend is
	# DAMPED (BlendEngine, 12 m/s per second), so drive until it settles.
	bot.init_bot(BotController.BotPattern.RUN, Vector3(0.0, 0.9, 2.0), 180.0)
	for i in range(40):
		anim.drive_bot(bot)
		await get_tree().physics_frame
	assert_almost_eq(anim.current_blend(), 5.5, 0.01, "the run bot blends to 5.5")
	assert_almost_eq(anim.current_step_rate(), 1.14, 0.06, "the run bot steps at ~1.14x")
	# Crouch bot: the crouch branch engages (one call starts the lerp).
	bot.init_bot(BotController.BotPattern.CROUCH, Vector3(0.0, 0.9, 2.0), 180.0)
	anim.drive_bot(bot)
	assert_true(anim.current_crouch_blend() > 0.1, "the crouch bot engages the crouch branch")
	# Dead bot: the tree goes to Dead.
	bot.health = 0.0
	anim.drive_bot(bot)
	for i in range(10):
		await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Dead", "a dead bot travels to Dead")

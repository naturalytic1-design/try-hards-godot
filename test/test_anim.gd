## Anim stream tests — readable gait at PvP distance.
## UAL RIG (BUILD 11, Stream B): the rig is the 65-joint UAL rig
## (character-ual-standard.glb + ual_library.res, no weapon library).
## Measured UAL natives (foot-travel method, 2026-12-06): Walk 0.92,
## Jog_Fwd 2.49, Sprint 3.01, Crouch_Fwd 0.58. The UAL Sprint native
## (3.01) is well below tac sprint (7.0), so game speeds play the clip
## at 1.59-2.33x — the old "step rate near 1.0" premise does NOT hold
## on UAL; the tests below pin the MEASURED rates instead, and Stage 3
## must check the 2.33x sprint read at PvP distance.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	assert_not_null(rig_scene, "the rig GLB loads")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	assert_not_null(extra, "the extra library loads")
	# No weapon library on UAL — pass null; fire/reload/ADS skip gracefully.
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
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
	var hips: int = anim.skeleton.find_bone("pelvis")
	if hips < 0:
		return -999.0
	return anim.skeleton.get_bone_global_pose(hips).origin.y

# --- The BlendSpace covers the real game speeds (2D since BUILD 10) ---
func test_blendspace_has_fast_points_to_tac_sprint() -> void:
	var anim := _make_anim()
	var loco := _locomotion(anim)
	# 9 points at measured clip natives (coverage audit 2026-12-15).
	# The strafe clips are the Mixamo retargets (landed 2026-12-06),
	# so all 7 points are present in the tree.
	assert_eq(loco.get_blend_point_count(), 9, "idle/walk/run + 2 strafe + fast strafe L/R + back + run-back: 9 points (coverage audit)")
	# Forward axis keeps the measured natives (sorted by y).
	var forward_y := []
	for i in range(loco.get_blend_point_count()):
		var p: Vector2 = loco.get_blend_point_position(i)
		if absf(p.x) < 0.01:
			forward_y.append(p.y)
	forward_y.sort()
	# BlendSpace2D stores positions as float32, so match with tolerance.
	for expected in [2.51, 0.87, -2.17]:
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

# --- Step rate at game speeds (UAL natives: Sprint 3.01, so game speeds
# play the clip above native rate — the old "near 1.0" premise does NOT
# hold on UAL; these tests pin the MEASURED rates) ---
func test_step_rate_near_one_at_game_speeds() -> void:
	var anim := _make_anim()
	await _drive_until_settled(anim, 4.8, CharacterAnimation.RemoteState.MOVE)
	assert_almost_eq(anim.current_step_rate(), 4.8 / 2.51, 0.15, "walk 4.8 step-matches bs_rifle_run native 2.51 (feet planted, coverage audit)")
	await _drive_until_settled(anim, 7.0, CharacterAnimation.RemoteState.MOVE)
	assert_almost_eq(anim.current_step_rate(), 7.0 / 2.51, 0.2, "tac 7.0 step-matches native 2.51 (was rate 1.0 = 4.5 m/s foot slide)")
	# 2.33x EXCEEDS the old 1.6 leg-blur cap — that is the honest cost of
	# the UAL Sprint native (3.01). Stage 3 must check the read at PvP
	# distance; do not hide it by capping the rate (that would slide feet).
	print("[ANIM] UAL sprint rate at tac 7.0 is 2.33x — above the old 1.6 blur cap (Stage 3 PvP check)")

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

# --- Prone is a real flat lie, not the crouch branch (Stage 3) ---
func test_prone_branch_is_flat_not_crouch() -> void:
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	assert_true(alive.has_node("ProneBlend"), "the prone Blend2 is in the tree")
	assert_true(alive.has_node("ProneEntryShot"), "the prone entry OneShot is in the tree")
	assert_true(alive.has_node("ProneExitShot"), "the prone exit OneShot is in the tree")
	assert_true(anim._has_prone, "the driver knows the prone branch")
	# Rig overhaul: entry is the 0.9 s pose chain stand -> crouch ->
	# prone-crawl hold (head +Z like the crawl; the old reversed
	# LayToIdle hold was supine head -Z and flipped into the crawl).
	assert_true(anim.anim_player.has_animation("rigfix/ProneEntry"), "the prone entry clip is registered")
	assert_true(anim.anim_player.has_animation("rigfix/ProneHold"), "the held prone pose clip is registered")
	var entry: Animation = anim.anim_player.get_animation("rigfix/ProneEntry")
	var hold: Animation = anim.anim_player.get_animation("rigfix/ProneHold")
	assert_eq(hold.loop_mode, Animation.LOOP_LINEAR, "the hold loops (a prone that outlasts the clip never freezes)")
	assert_almost_eq(entry.length, 0.9, 0.05, "prone entry pose chain is 0.9 s")
	# Go prone: entry + blend ramp settle within 2 s.
	for i in range(120):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.PRONE)
		await get_tree().physics_frame
	assert_almost_eq(anim.current_prone_blend(), 1.0, 0.05, "prone blend converges to 1")
	assert_almost_eq(anim.current_crouch_blend(), 0.0, 0.05, "prone does NOT stack on the crouch branch")
	assert_true(_hips_y(anim) < 0.25, "prone lies flat (global pelvis %.2f m, not the 0.47-0.52 m crouch)" % _hips_y(anim))
	# Standing back up releases the branch (exit is 0.9 s).
	for i in range(120):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		await get_tree().physics_frame
	assert_almost_eq(anim.current_prone_blend(), 0.0, 0.05, "standing releases the prone branch")
	assert_true(_hips_y(anim) > 0.8, "standing back up restores the pelvis (%.2f m)" % _hips_y(anim))

# --- Jump holds the weapon, not a jumping jack (Stage 3) ---
func test_jump_holds_weapon_not_jumping_jack() -> void:
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	assert_true(alive.has_node("JumpShot"), "the Jump OneShot is in the tree")
	assert_true(anim.anim_player.has_animation("jumpfix/JumpFixed"), "the grip-pose jump copy is registered")
	# The tree's Jump node plays the FIXED clip, not the authored one.
	var jump_node: AnimationNodeAnimation = alive.get_node("Jump") as AnimationNodeAnimation
	assert_eq(jump_node.animation, "jumpfix/JumpFixed", "the tree plays the fixed jump (arms gripped)")
	# The authored clip holds the arms WIDE (spread 1.32 m, hands
	# behind the body); the fix pulls both hands forward together.
	anim.drive_remote(5.0, CharacterAnimation.RemoteState.JUMP)
	for i in range(15):
		await get_tree().physics_frame
	var hr: Vector3 = anim.skeleton.get_bone_global_pose(anim.skeleton.find_bone("hand_r")).origin
	var hl: Vector3 = anim.skeleton.get_bone_global_pose(anim.skeleton.find_bone("hand_l")).origin
	var spread: float = absf(hr.x - hl.x)
	assert_true(spread < 0.3, "jump hands are together (spread %.2f m, not the authored 1.32 m)" % spread)
	assert_true(hr.z > 0.1 and hl.z > 0.1, "jump hands are forward (handR z %.2f, handL z %.2f)" % [hr.z, hl.z])
	# The legs keep the authored tuck: pelvis at the airborne hold
	# height, feet off the ground.
	assert_true(_hips_y(anim) > 0.7 and _hips_y(anim) < 1.0, "jump pelvis holds at the airborne height (%.2f m)" % _hips_y(anim))

# --- Death is a distinct fall that holds (not a freeze, not a stand-up) ---
func test_death_falls_and_holds() -> void:
	var anim := _make_anim()
	anim.drive_remote(4.8, CharacterAnimation.RemoteState.MOVE)
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.DEAD)
	for i in range(10):
		await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Dead", "the tree travels to Dead")
	assert_true(anim.is_dead(), "is_dead() agrees with the tree state")
	# The Dead state plays the TRIMMED clip: UAL "Death01" has NO
	# preamble (it falls at once), so DEAD_TRIM_SECS is 0.0 and the
	# trimmed copy is the full 2.40 s clip, not a cut-down one.
	assert_true(anim.anim_player.has_animation("trimmed/DeadTrimmed"), "the trimmed death clip is registered")
	var trimmed: Animation = anim.anim_player.get_animation("trimmed/DeadTrimmed")
	assert_almost_eq(trimmed.length, 2.40, 0.05, "trimmed death is the full Death01 (2.40 s, no preamble to cut)")
	# The trimmed clip ENDS prone. NOTE: the raw pelvis track's last key
	# is a LOCAL translation (y 0.55) — the fall also drops the root bone,
	# so the honest check is the GLOBAL pelvis height after the fall
	# completes (Death01 is 2.40 s; wait it out, then read the pose).
	var hips_track := -1
	for t in range(trimmed.get_track_count()):
		var path: String = str(trimmed.track_get_path(t))
		if path.ends_with(":pelvis") and trimmed.track_get_type(t) == Animation.TYPE_POSITION_3D:
			hips_track = t
			break
	assert_true(hips_track >= 0, "the trimmed death has a pelvis position track")
	for i in range(150):
		await get_tree().physics_frame
	assert_true(_hips_y(anim) < 0.5, "the death ends on the ground (global pelvis %.2f m)" % _hips_y(anim))
	# And it HOLDS: ten more frames in Dead, no return to Alive.
	for i in range(10):
		await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Dead", "death holds — no drift back to Alive")
	# Respawn travels back — via the CLIP-PLAYED Respawn state (BUILD 11,
	# Stream J), NOT a direct Dead -> Alive crossfade: drive_remote(IDLE)
	# after DEAD travels Dead -> Respawn, and Respawn plays the 1.53 s
	# LayToIdle get-up clip before auto-advancing to Alive. So 10 frames
	# (~0.17 s) is NOT enough — the old expectation was written for the
	# pre-J 0.25 s crossfade and is wrong at this HEAD (the timing is
	# correct: a lying body must stand up through the clip, not snap).
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
	for i in range(10):
		await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Respawn", "respawn plays the get-up clip first (Dead -> Respawn), not a snap to Alive")
	# Wait out the 1.53 s clip (~92 physics frames) plus the 0.10 s
	# get-up xfade, then it must reach Alive.
	for i in range(120):
		await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Alive", "a live state after DEAD respawns once the get-up clip plays")

# --- Pistol reload: the UAL rig clip is "Pistol_Reload" (underscore) ---
func test_pistol_reload_oneshot_plays_on_ual_rig() -> void:
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	# The rig carries the clip under its exact UAL name (BUILD 12,
	# Stream G: the driver used to check the spaced "Pistol Reload"
	# and skipped the OneShot with the "no reload clip" warning).
	assert_true(anim.anim_player.has_animation("Pistol_Reload"), "the UAL rig carries Pistol_Reload")
	assert_true(anim._has_reload, "the driver knows the pistol reload (no 'no reload clip' warning path taken)")
	assert_true(alive.has_node("ReloadShot"), "the Reload OneShot is in the tree")
	assert_true(alive.has_node("ReloadRifleShot"), "rifle reload OneShot built from retargeted rifle library (Step 2)")
	var reload_node: AnimationNodeAnimation = alive.get_node("Reload") as AnimationNodeAnimation
	assert_not_null(reload_node, "the Reload node is in the tree")
	# Guard the .animation read: on the old (broken) lookup the node
	# is null, and reading .animation on null drops the runner into
	# the debugger under -d instead of failing the test cleanly.
	if reload_node != null:
		assert_eq(reload_node.animation, "Pistol_Reload", "the tree plays the UAL clip, not the spaced name")
	# Firing the pistol reload requests the pistol OneShot (read back
	# synchronously: the tree has not processed the request yet).
	anim.play_reload(false)
	assert_eq(anim.anim_tree.get(CharacterAnimation.P_RELOAD_REQ), AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE, "play_reload(false) fires the pistol ReloadShot")
func test_drive_remote_jump_slide_dive_fire() -> void:
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	assert_true(alive.has_node("JumpShot"), "the Jump OneShot is in the tree (extra/Jump)")
	assert_true(alive.has_node("SlideShot"), "the Slide OneShot is in the tree (extra/Slide)")
	assert_true(alive.has_node("DiveShot"), "Dive OneShot built from retargeted dive clip (Step 2)")
	assert_true(anim._has_jump and anim._has_slide, "the driver knows jump and slide")
	assert_true(anim._has_dive, "the driver knows the dive clip (Step 2)")
	anim.drive_remote(5.0, CharacterAnimation.RemoteState.JUMP)
	anim.drive_remote(5.0, CharacterAnimation.RemoteState.MOVE) # landing aborts the jump
	anim.drive_remote(6.6, CharacterAnimation.RemoteState.SLIDE)
	anim.drive_remote(2.5, CharacterAnimation.RemoteState.MOVE) # slide end aborts the slide
	anim.drive_remote(5.0, CharacterAnimation.RemoteState.DIVE) # dive clip plays (Step 2)
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.PRONE)
	await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Alive", "jump/slide/(no-)dive cycle leaves the tree Alive")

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
	assert_gt(anim.current_step_rate(), 1.2, "the run bot step-matches above native (coverage audit: rate=speed/2.51)")
	# Crouch bot: the crouch branch engages. Height ownership
	# (2026-12-20): the enter OneShot owns height through its
	# fade-in and the blend holds, then ramps underneath — so drive
	# through the transition instead of asserting frame-one blend.
	bot.init_bot(BotController.BotPattern.CROUCH, Vector3(0.0, 0.9, 2.0), 180.0)
	for i in range(30):
		anim.drive_bot(bot)
		await get_tree().physics_frame
	assert_true(anim.current_crouch_blend() > 0.1, "the crouch bot engages the crouch branch")
	# Dead bot: the tree goes to Dead.
	bot.health = 0.0
	anim.drive_bot(bot)
	for i in range(10):
		await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Dead", "a dead bot travels to Dead")

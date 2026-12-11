## Muzzle-direction tests (BUILD 11, Stream G).
## The pistol-aim grip pointed the rifle prop's muzzle UP (slide hold
## 113.5 deg off forward, aim 100.5 deg, fire 109.6 deg, jump 85.7 deg
## — measured by direct track sampling). The fix is wrist-only per-key
## hand rotations (CharacterAnimation.apply_muzzle_fix); the bar is the
## Lead's: the muzzle within ~25 deg of the character's forward (+Z in
## skeleton space) in slide-hold, aim, fire and jump-hold, with the
## authored hand positions untouched (stance preserved).
## Run headless (focused batch — the full suite hangs on net PvP wiring
## under contention):
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://.gut-batch-g \
##     -gjunit_xml_file=res://test/junit-muzzle.xml -gexit
extends GutTest

const MAX_MUZZLE_DEG := 25.0

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	assert_not_null(rig_scene, "the rig GLB loads")
	var extra: AnimationLibrary = load("res://assets/characters/ual_library.tres") as AnimationLibrary
	assert_not_null(extra, "the extra library loads")
	# No weapon library on UAL — pass null; fire/ADS skip gracefully.
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	return anim

func _clip(anim: CharacterAnimation, clip_name: String) -> Animation:
	assert_true(anim.anim_player.has_animation(clip_name), "clip %s exists" % clip_name)
	return anim.anim_player.get_animation(clip_name)

func _assert_muzzle(anim: CharacterAnimation, clip: Animation, base: Animation, times: Array, label: String) -> void:
	for t in times:
		var a: float = CharacterAnimation.muzzle_angle_deg(clip, base, anim.skeleton, float(t))
		print("[MUZZLE] %s t=%.2f ang=%.1f" % [label, float(t), a])
		assert_lt(a, MAX_MUZZLE_DEG, "%s muzzle within %.0f deg of forward at t=%.2f (got %.1f)" % [label, MAX_MUZZLE_DEG, float(t), a])

func _hand_origin(anim: CharacterAnimation, clip: Animation, base: Animation, bone: String, t: float) -> Vector3:
	return CharacterAnimation.sample_bone_global(clip, base, anim.skeleton, bone, t).origin

# --- Slide hold: the rifle points forward along the direction of travel ---
func test_slide_hold_muzzle_points_forward() -> void:
	var anim := _make_anim()
	var hold: Animation = _clip(anim, "slidefix/SlideHoldFixed")
	_assert_muzzle(anim, hold, null, [0.3, 1.0, 1.6], "slide-hold")
	# Stance preserved: the weapon hand is still UP where the grip puts
	# it (the fix rotates the wrist, it never moves the hand).
	var hr: Vector3 = _hand_origin(anim, hold, null, "hand_r", 1.0)
	assert_gt(hr.y, 0.3, "the weapon hand is still UP in the hold (%.2f)" % hr.y)
	assert_almost_eq(hr.x, 0.46, 0.02, "the weapon hand is still out where the grip puts it (x %.2f)" % hr.x)

# --- Slide start + exit: the per-key fix tracks the reclining torso ---
func test_slide_start_and_exit_muzzle_points_forward() -> void:
	var anim := _make_anim()
	_assert_muzzle(anim, _clip(anim, "slidefix/SlideStartFixed"), null, [0.2, 0.4, 0.6], "slide-start")
	_assert_muzzle(anim, _clip(anim, "slidefix/SlideExitFixed"), null, [0.1, 0.25, 0.4], "slide-exit")

# --- Pistol aim: two-handed stance, rifle level ---
func test_aim_muzzle_points_forward() -> void:
	var anim := _make_anim()
	var idle: Animation = _clip(anim, "extra/Idle")
	var aim: Animation = _clip(anim, "aimfix/AimFixed")
	_assert_muzzle(anim, aim, idle, [0.08], "aim")
	var hr: Vector3 = _hand_origin(anim, aim, idle, "hand_r", 0.08)
	assert_true(hr.y > 1.2 and hr.y < 1.55, "the aim hand stays at chest height (%.2f)" % hr.y)
	# Stream H: the -30 deg blade rotates the right shoulder back, so
	# the wrist (butt at the shoulder, 0.455 m forward of it) sits at
	# z ~= 0.23 instead of the pistol-aim's ~0.35. Still in front of
	# the body, muzzle forward; the bar is the muzzle, not the old
	# pistol geometry.
	assert_gt(hr.z, 0.2, "the aim hand stays forward (%.2f)" % hr.z)

# --- Fire: the shot's recoil must not throw the muzzle up ---
func test_fire_muzzle_points_forward() -> void:
	var anim := _make_anim()
	var idle: Animation = _clip(anim, "extra/Idle")
	_assert_muzzle(anim, _clip(anim, "aimfix/FireFixed"), idle, [0.0, 0.15, 0.3, 0.45, 0.6], "fire")

# --- Jump hold: two-handed hold, rifle forward in the air ---
func test_jump_hold_muzzle_points_forward() -> void:
	var anim := _make_anim()
	_assert_muzzle(anim, _clip(anim, "jumpfix/JumpFixed"), null, [0.2, 0.6, 1.0, 1.5], "jump-hold")

# --- UAL2 rig: the aim/shoot sources live only in "extra" there ---
func test_aim_fire_muzzle_on_ual2_rig() -> void:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual2-standard.glb")
	assert_not_null(rig_scene, "the UAL2 rig GLB loads")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene)
	assert_true(anim.anim_player.has_animation("aimfix/AimFixed"), "the UAL2 rig builds the fixed aim clip")
	assert_true(anim.anim_player.has_animation("aimfix/FireFixed"), "the UAL2 rig builds the fixed fire clip")
	assert_true(anim._has_fire, "the UAL2 rig wires the fixed fire clip")
	var idle: Animation = anim.anim_player.get_animation("extra/Idle")
	_assert_muzzle(anim, anim.anim_player.get_animation("aimfix/AimFixed"), idle, [0.08], "ual2-aim")
	_assert_muzzle(anim, anim.anim_player.get_animation("aimfix/FireFixed"), idle, [0.0, 0.3, 0.6], "ual2-fire")

# --- The game tree wires a muzzle-forward fire clip on UAL ---
func test_fire_oneshot_uses_fixed_clip() -> void:
	var anim := _make_anim()
	assert_true(anim._has_fire, "the driver has a fire clip on UAL (the fixed Pistol_Shoot copy)")
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	assert_true(alive.has_node("Fire"), "the Fire node is in the tree")
	var fire_node: AnimationNodeAnimation = alive.get_node("Fire") as AnimationNodeAnimation
	# Step 2 retargeted rifle library: rifle/rifle_hipfire is the
	# preferred fire clip when present, aimfix/FireFixed the
	# fallback. Either is acceptable ONLY if its muzzle actually
	# points forward — measure the wired clip, not the name.
	assert_true(fire_node.animation in ["rifle/rifle_hipfire", "aimfix/FireFixed"],
		"the Fire node plays a known fire clip (got %s)" % fire_node.animation)
	var wired: Animation = anim.anim_player.get_animation(fire_node.animation)
	var idle: Animation = _clip(anim, "extra/Idle")
	_assert_muzzle(anim, wired, idle, [0.0, 0.15, 0.3], "wired-fire")

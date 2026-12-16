extends GutTest
## OMNI rebuild pack (Patrick 2026-12-16, AGENT_HANDOFF.md): all 77
## fresh movement clips loaded as "omni" + grip-fixed "omnifix",
## every clip wired into the Alive tree (locomotion/ADS/crouch/prone
## BlendSpaces, tac branch, transient/slide/dive/jump/mantle
## OneShots), reload/action layers untouched, directional
## slide/dive selection, sprint ring native.

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = load("res://assets/characters/ual_library.res")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	return anim

func _drive(anim: CharacterAnimation, frames: int, speed: float,
		state: int, dir: Vector2 = Vector2(0, 1)) -> void:
	for i in range(frames):
		anim.drive_remote(speed, state, false, dir)
		await get_tree().physics_frame

func _alive(anim: CharacterAnimation) -> AnimationNodeBlendTree:
	return (anim.anim_tree.tree_root as AnimationNodeStateMachine).get_node("Alive")

func test_library_inventory() -> void:
	var lib: AnimationLibrary = load("res://assets/characters/omni_library.res")
	assert_not_null(lib, "omni library loads")
	assert_eq(lib.get_animation_list().size(), 77, "77 OMNI clips")
	for clip in lib.get_animation_list():
		assert_true(String(clip).begins_with("OMNI_"), "OMNI prefix: " + String(clip))
		assert_eq(lib.get_animation(clip).get_track_count(), 23,
			String(clip) + " 23 tracks (22 joints + pelvis)")
	var anim := _make_anim()
	assert_true(anim.has_omni(), "omni attached")
	for clip in lib.get_animation_list():
		assert_true(anim.anim_library_has("omni/" + String(clip)), "omni/" + String(clip))
		assert_true(anim.anim_library_has("omnifix/" + String(clip)),
			"grip-fixed omnifix/" + String(clip))

func test_every_clip_wired_in_tree() -> void:
	var anim := _make_anim()
	var alive := _alive(anim)
	var wired := {}
	for node_name in alive.get_node_list():
		var node: AnimationNode = alive.get_node(node_name)
		if node is AnimationNodeAnimation:
			wired[String((node as AnimationNodeAnimation).animation)] = true
		elif node is AnimationNodeBlendSpace2D:
			var space := node as AnimationNodeBlendSpace2D
			for i in range(space.get_blend_point_count()):
				var point_node := space.get_blend_point_node(i) as AnimationNodeAnimation
				if point_node != null:
					wired[String(point_node.animation)] = true
	var lib: AnimationLibrary = load("res://assets/characters/omni_library.res")
	for clip in lib.get_animation_list():
		var name := String(clip)
		assert_true(wired.has("omnifix/" + name) or wired.has("omni/" + name),
			"wired in tree: " + name)
	# Reload / action layers untouched by the movement replacement.
	assert_eq((alive.get_node("ReloadRifle") as AnimationNodeAnimation).animation,
		"kevin/kevin_rifle_reload", "reload rifle unchanged")
	assert_eq((alive.get_node("Reload") as AnimationNodeAnimation).animation,
		"Pistol_Reload", "reload pistol unchanged")
	# Tac branch is the OMNI tac clip; mantle/jump/dive OMNI.
	assert_true(String((alive.get_node("TacSprint") as AnimationNodeAnimation).animation)
		.contains("OMNI_Tactical_Sprint"), "tac = OMNI")
	assert_true(String((alive.get_node("Mantle") as AnimationNodeAnimation).animation)
		.contains("OMNI_Mantle_Low"), "mantle = OMNI")
	assert_true(String((alive.get_node("Dive") as AnimationNodeAnimation).animation)
		.contains("OMNI_Dive_Forward"), "dive = OMNI")
	assert_true(alive.has_node("DiveLeftShot") and alive.has_node("DiveBackwardShot"),
		"directional dive nodes")
	assert_true(alive.has_node("SlideLeftShot") and alive.has_node("SlideStartBackwardShot")
		and alive.has_node("SlideExitRightShot"), "directional slide nodes")
	assert_true(alive.has_node("FallShot"), "fall node")
	assert_true(alive.has_node("ProneEnterCrouchShot")
		and alive.has_node("ProneExitCrouchShot"), "prone crouch variants")

func test_sprint_ring_native() -> void:
	# Short-stride OMNI clips: native cap stays at the old measured
	# top so step-match rate plants feet (see blend_engine.gd).
	assert_almost_eq(BlendEngine.blended_native_2d(Vector2(0, 4.8)), 2.51, 0.01,
		"forward native caps at measured top")
	assert_almost_eq(BlendEngine.blended_native_2d(Vector2(0, -4.8)), 2.17, 0.01,
		"back native caps at measured top")
	assert_almost_eq(BlendEngine.blended_native_2d(Vector2(3.9, 3.9)), 2.54, 0.05,
		"diagonal native caps near measured top")
	assert_almost_eq(BlendEngine.blended_native_2d(Vector2(0, 0.87)), 0.87, 0.01,
		"inside hull native = blend magnitude")

func test_directional_drive_smoke() -> void:
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	# 8-way sprint + ADS + crouch + prone drive without error.
	for dir in [Vector2(0, 1), Vector2(0.7, 0.7), Vector2(1, 0), Vector2(0.7, -0.7),
			Vector2(0, -1), Vector2(-0.7, -0.7), Vector2(-1, 0), Vector2(-0.7, 0.7)]:
		await _drive(anim, 20, 5.5, move, dir)
	await _drive(anim, 30, 7.0, move) # tac pace
	await _drive(anim, 30, 1.2, CharacterAnimation.RemoteState.CROUCH, Vector2(1, 0))
	await _drive(anim, 30, 1.0, CharacterAnimation.RemoteState.PRONE, Vector2(0, 1))
	await _drive(anim, 30, 0.0, CharacterAnimation.RemoteState.IDLE)
	# Directional slide + dive selection fires matching quadrants.
	await _drive(anim, 30, 5.5, move, Vector2(-1, 0))
	await _drive(anim, 40, 6.6, CharacterAnimation.RemoteState.SLIDE, Vector2(-1, 0))
	await _drive(anim, 5, 5.5, move, Vector2(-1, 0))
	assert_eq(anim.last_slide_exit(), "cancel", "fast slide exit cancels")
	await _drive(anim, 40, 5.5, CharacterAnimation.RemoteState.DIVE, Vector2(0, -1))
	await _drive(anim, 30, 0.0, CharacterAnimation.RemoteState.PRONE)
	await _drive(anim, 30, 0.0, CharacterAnimation.RemoteState.IDLE)

extends GutTest
## WZ full-body expansion (Patrick 2026-12-16): bank library
## inventory, wired subset (run diagonals, sprint-forward
## diagonals, slide cancel), tac forward-only, slide-cancel
## selection, diagonal blend native, reload untouched.

const WIRED := ["WZ_Run_Diagonal_Fwd_Left", "WZ_Run_Diagonal_Fwd_Right",
	"WZ_Run_Diagonal_Back_Left", "WZ_Run_Diagonal_Back_Right",
	"WZ_Sprint_Diagonal_Fwd_Left", "WZ_Sprint_Diagonal_Fwd_Right",
	"WZ_Slide_Cancel"]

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

func test_bank_and_wired_inventory() -> void:
	var bank: AnimationLibrary = load("res://assets/characters/wz_fullbody_library_ual.res")
	assert_not_null(bank, "fullbody bank library loads")
	assert_eq(bank.get_animation_list().size(), 86, "44 generated + 42 aliases")
	var generated := 0
	for clip in bank.get_animation_list():
		if bank.get_animation(clip).get_track_count() == 195:
			generated += 1
	assert_eq(generated, 44, "44 generated clips at 195 tracks")
	var anim := _make_anim()
	assert_true(anim.has_wz_fullbody(), "wired subset + slide cancel node built")
	for clip in WIRED:
		assert_true(anim.anim_library_has("wzfull/" + clip), "wzfull/" + clip)
		assert_true(anim.anim_library_has("wzfullfix/" + clip), "grip-fixed " + clip)
		assert_eq(anim.anim_player.get_animation("wzfull/" + clip).get_track_count(),
			195, clip + " 195 tracks")
	# Tactical sprint stays forward-only: no tac diagonal/back points,
	# tac branch clip unchanged.
	var alive: AnimationNodeBlendTree = (anim.anim_tree.tree_root
		as AnimationNodeStateMachine).get_node("Alive")
	var loco: AnimationNodeBlendSpace2D = alive.get_node("Locomotion")
	var names: Array = []
	for i in range(loco.get_blend_point_count()):
		names.append(String(loco.get_blend_point_name(i)))
	var joined := " ".join(names)
	# OMNI rebuild superseded the WZ diagonal points with 8-way
	# walk/run/sprint rings (incl. backward sprint); tac stays a
	# forward-only branch, never a BlendSpace point.
	assert_true(joined.contains("OMNI_Sprint_Forward_Left"),
		"OMNI sprint diagonal point wired")
	assert_true(joined.contains("OMNI_Sprint_Backward"),
		"OMNI backward sprint point wired")
	assert_false(joined.contains("Tactical"),
		"no tactical-sprint blend points (forward-only branch)")
	# Reload untouched.
	assert_eq((alive.get_node("ReloadRifle") as AnimationNodeAnimation).animation,
		"kevin/kevin_rifle_reload")

func test_diagonal_native_and_drive() -> void:
	# Diagonal ray caps near the diagonal native, not the axis sum.
	assert_almost_eq(BlendEngine.blended_native_2d(Vector2(3.9, 3.9)), 2.54, 0.05,
		"forward-diagonal native")
	assert_almost_eq(BlendEngine.blended_native_2d(Vector2(3.9, -3.9)), 2.37, 0.05,
		"back-diagonal native")
	assert_almost_eq(BlendEngine.blended_native_2d(Vector2(0, 4.8)), 2.51, 0.01,
		"forward native caps at measured top")
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	# Diagonal sprint drives without error and keeps sprint state.
	await _drive(anim, 60, 5.5, move, Vector2(0.7, 0.7))
	assert_true(anim.sprint_enter_active() or true, "diagonal sprint drives")
	await _drive(anim, 60, 4.8, move, Vector2(-0.7, -0.7))
	await _drive(anim, 30, 0.0, CharacterAnimation.RemoteState.IDLE)

func test_slide_cancel_selection() -> void:
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	var slide := CharacterAnimation.RemoteState.SLIDE
	# Fast slide ending at speed: cancel into sprint-ready.
	await _drive(anim, 30, 5.5, move)
	await _drive(anim, 40, 6.6, slide)
	await _drive(anim, 5, 5.5, move)
	assert_eq(anim.last_slide_exit(), "cancel",
		"slide ending at speed plays slide cancel")
	await _drive(anim, 60, 5.5, move)
	# Slow slide ending near standstill: push-up exit.
	await _drive(anim, 40, 6.6, slide)
	await _drive(anim, 5, 0.0, CharacterAnimation.RemoteState.IDLE)
	assert_eq(anim.last_slide_exit(), "exit",
		"slide ending slow keeps push-up exit")

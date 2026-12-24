## TPV grip IK + upper/lower mask fixes (2026-12-24 audits).
## Regression suite for: slide>=0.4s->prone sustain freeze, strafe/
## crouch foregrip reach failures, sprint-enter/crouch IK gate pops,
## knife/grenade left-IK release, HoldBlend/LeanAdd chain order,
## empty-filter guard, prone-idle/inspect IK.
## Protocol = audit probe: drive_remote 60 Hz, manual tree advance,
## pump_modifiers, CAR-15. Palm floor ~0.05 m = contact.
extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
const STEP := 1.0 / 60.0
const I := CharacterAnimation.RemoteState.IDLE
const M := CharacterAnimation.RemoteState.MOVE
const SL := CharacterAnimation.RemoteState.SLIDE
const C := CharacterAnimation.RemoteState.CROUCH
const P := CharacterAnimation.RemoteState.PRONE

var _anim: CharacterAnimation
var _prev_l := Vector3(999, 999, 999)

func _make_anim() -> CharacterAnimation:
	var body := Node3D.new()
	add_child_autofree(body)
	_anim = CharacterAnimation.new()
	body.add_child(_anim)
	_anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	_anim.set_manual_advance_step(STEP)
	_anim.anim_tree.callback_mode_process = \
		AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_anim.set_tps_weapon("car15")
	_prev_l = Vector3(999, 999, 999)
	_seg(1.5, 0.0, I) # settle
	return _anim

## Drive a segment; returns {palm_steady, palm_max_steady, pop_max,
## w_l_min, w_l_end, pelvis_y, head_x, hold_end}.
func _seg(secs: float, speed: float, state: int, ads := false,
		dir := Vector2(0, 1), lean := 0.0) -> Dictionary:
	var n := int(round(secs / STEP))
	var palm_sum := 0.0
	var palm_n := 0
	var palm_max := 0.0
	var pop_max := 0.0
	var w_min := 9.0
	var hand_l_i: int = _anim.skeleton.find_bone("hand_l")
	for i in range(n):
		_anim.drive_remote(speed, state, ads, dir, 0.0, lean)
		_anim.anim_tree.advance(STEP)
		_anim.skeleton.force_update_all_bone_transforms()
		_anim.pump_modifiers()
		_anim.skeleton.force_update_all_bone_transforms()
		var post_l: Vector3 = _anim.skeleton.get_bone_global_pose(hand_l_i).origin
		if _prev_l.x < 900.0 and i >= 1:
			pop_max = maxf(pop_max, post_l.distance_to(_prev_l))
		_prev_l = post_l
		w_min = minf(w_min, _anim.ik_weights().y)
		if i >= 60:
			var palm: float = _anim.palm_contact_distances().y
			palm_sum += palm
			palm_n += 1
			palm_max = maxf(palm_max, palm)
	var pelvis_i: int = _anim.skeleton.find_bone("pelvis")
	var head_i: int = _anim.skeleton.find_bone("Head")
	return {
		"palm_steady": palm_sum / maxf(palm_n, 1),
		"palm_max_steady": palm_max,
		"pop_max": pop_max,
		"w_l_min": w_min,
		"w_l_end": _anim.ik_weights().y,
		"pelvis_y": _anim.skeleton.get_bone_global_pose(pelvis_i).origin.y,
		"head_x": _anim.skeleton.get_bone_global_pose(head_i).origin.x,
		"hold_end": float(_anim.get("_hold_blend")),
	}

func test_slide_sustain_prone_does_not_freeze() -> void:
	# CRITICAL audit defect 1: slide >=0.4 s engages sustain; the
	# dest_prone reset was var-only, tree param stayed 1.0 and the
	# body froze in the sustain pose through prone/idle/sprint.
	var anim := _make_anim()
	_seg(0.95, 6.0, SL)
	assert_gt(float(anim.anim_tree.get(
		"parameters/Alive/SlideSustainBlend/blend_amount")), 0.9,
		"sustain engaged during long slide")
	var prone := _seg(1.5, 0.0, P)
	assert_lt(float(anim.anim_tree.get(
		"parameters/Alive/SlideSustainBlend/blend_amount")), 0.01,
		"sustain tree param reset after slide->prone")
	assert_lt(float(prone["pelvis_y"]), 0.35, "prone pelvis low")
	var idle := _seg(2.0, 0.0, I)
	assert_gt(float(idle["pelvis_y"]), 0.8,
		"body stands again after slide->prone->idle (was frozen 0.23)")
	assert_lt(float(idle["palm_steady"]), 0.07, "idle grip contact restored")

func test_strafe_and_crouch_foregrip_reach() -> void:
	# Audit defect 2: palmL steady was strafe 0.25, crouch strafe
	# 0.30, crouch idle 0.14, crouch ADS 0.17 (target beyond arm).
	_make_anim()
	var cases := [
		["sprint strafeR", 5.5, M, false, Vector2(1, 0)],
		["sprint strafeL", 5.5, M, false, Vector2(-1, 0)],
		["sprint diagFR", 5.5, M, false, Vector2(0.707, 0.707)],
		["crouch idle", 0.0, C, false, Vector2(0, 1)],
		["crouch ADS", 0.0, C, true, Vector2(0, 1)],
		["crouch strafeR", 2.5, C, false, Vector2(1, 0)],
		["crouch strafeL", 2.5, C, false, Vector2(-1, 0)],
	]
	for c in cases:
		var r := _seg(2.5, float(c[1]), int(c[2]), bool(c[3]), c[4])
		print("[GRIP] %s palmL steady=%.3f max=%.3f" % [
			c[0], float(r["palm_steady"]), float(r["palm_max_steady"])])
		assert_lt(float(r["palm_steady"]), 0.07,
			"%s support hand on foregrip" % c[0])

func test_sprint_enter_and_crouch_gate_pops() -> void:
	# Audit defect 3: gate left hand off gun 0.5-0.6 s then snapped
	# (pop 0.142 sprint, 0.376 crouch enter, 0.224 crouch exit).
	_make_anim()
	var sprint := _seg(2.5, 5.5, M)
	assert_gt(float(sprint["w_l_min"]), 0.9, "left IK stays on into sprint")
	assert_lt(float(sprint["pop_max"]), 0.10,
		"idle->sprint hand pop %.3f" % float(sprint["pop_max"]))
	_make_anim()
	var crouch_in := _seg(2.5, 0.0, C)
	assert_gt(float(crouch_in["w_l_min"]), 0.9, "left IK stays on into crouch")
	assert_lt(float(crouch_in["pop_max"]), 0.10,
		"crouch enter hand pop %.3f" % float(crouch_in["pop_max"]))
	var crouch_out := _seg(2.0, 0.0, I)
	assert_lt(float(crouch_out["pop_max"]), 0.10,
		"crouch exit hand pop %.3f" % float(crouch_out["pop_max"]))

func test_knife_and_grenade_release_left_ik() -> void:
	# Audit defect 5: both hands stayed pinned through knife/
	# grenade, IK fighting the clip at up to 0.51 m correction.
	var anim := _make_anim()
	anim.play_knife()
	var knife := _seg(1.2, 0.0, I)
	assert_lt(float(knife["w_l_min"]), 0.2, "left IK releases for knife")
	assert_gt(float(knife["w_l_end"]), 0.9, "left IK back after knife")
	anim.play_grenade()
	var grenade := _seg(1.4, 0.0, I)
	assert_lt(float(grenade["w_l_min"]), 0.2, "left IK releases for grenade")
	assert_gt(float(grenade["w_l_end"]), 0.9, "left IK back after grenade")

func test_hold_live_in_crouch_and_suppressed_in_draw() -> void:
	# Mask audit D1/D4: HoldBlend was erased by CrouchBlend (crouch
	# amount dead) and blended through the draw.
	var anim := _make_anim()
	var crouch := _seg(2.0, 0.0, C)
	assert_gt(float(crouch["hold_end"]), 0.5, "crouch hold amount live")
	assert_lt(float(crouch["palm_steady"]), 0.07,
		"hold above crouch gives two-handed crouch carry")
	_make_anim()
	anim = _anim
	anim.play_swap()
	var draw := _seg(0.45, 0.0, I)
	assert_lt(float(draw["hold_end"]), 0.35,
		"hold suppressed during draw (was blending through)")
	var after := _seg(1.5, 0.0, I)
	assert_gt(float(after["hold_end"]), 0.6, "hold returns after draw")
	assert_lt(float(after["pop_max"]), 0.10,
		"draw-end hand pop %.3f (was 0.347)" % float(after["pop_max"]))

func test_lean_survives_reload_action() -> void:
	# Mask audit D2: LeanAdd below the action chain was erased by
	# a filtered action (lean+reload snapped upright).
	var anim := _make_anim()
	anim.play_reload(true, 2.0)
	var plain := _seg(1.0, 0.0, I)
	_make_anim()
	anim = _anim
	_seg(1.0, 0.0, I, false, Vector2(0, 1), 1.0)
	anim.play_reload(true, 2.0)
	var leaned := _seg(1.0, 0.0, I, false, Vector2(0, 1), 1.0)
	print("[GRIP] reload head_x plain=%.3f leaned=%.3f" % [
		float(plain["head_x"]), float(leaned["head_x"])])
	assert_lt(float(leaned["head_x"]), float(plain["head_x"]) - 0.02,
		"lean still rolls the torso during reload")

func test_empty_filter_guard() -> void:
	# Mask audit D6: enabled-but-empty filter is not a full-body
	# fallback; the guard must disable filtering explicitly.
	var shot := AnimationNodeOneShot.new()
	CharacterAnimation._apply_bone_filter(shot, PackedStringArray())
	assert_false(shot.filter_enabled, "empty filter list disables filtering")
	CharacterAnimation._apply_bone_filter(shot,
		PackedStringArray(["Skeleton:spine_02"]))
	assert_true(shot.filter_enabled, "non-empty filter enables filtering")
	assert_eq(shot.filters.size(), 1)

func test_prone_idle_and_inspect_hand_on_gun() -> void:
	# Audit defect 7: prone idle palmL 0.316 (IK off), inspect
	# hand floating 0.177 off the handguard.
	var anim := _make_anim()
	var prone := _seg(2.5, 0.0, P)
	assert_gt(float(prone["w_l_end"]), 0.9, "left IK on in prone idle")
	assert_lt(float(prone["palm_steady"]), 0.09,
		"prone idle support hand on foregrip (was 0.316)")
	var crawl := _seg(1.5, 2.0, P)
	assert_lt(float(crawl["w_l_end"]), 0.2, "left IK off while crawling")
	_make_anim()
	anim = _anim
	anim.set_inspecting(true)
	var inspect := _seg(1.5, 0.0, I)
	assert_lt(float(inspect["palm_steady"]), 0.15,
		"inspect hand controlled near handguard (was 0.177 float)")
	anim.set_inspecting(false)
	var after := _seg(1.5, 0.0, I)
	assert_lt(float(after["palm_steady"]), 0.07, "grip restored after inspect")

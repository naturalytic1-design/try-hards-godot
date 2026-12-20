extends GutTest
## OneShot cancel priority table (2026-12-20): matrix completeness,
## the locked §3/§4 cells, and combat integration for the audit
## fixes (inspect vs sprint/slide/dive/cook, swap vs cook, mantle
## lock, tac-sprint reload refusal, melee/grenade masking reload).
## Matrix doc: docs/oneshot-cancel-priority.md.

const A := OneShotPriority.Action
const V := OneShotPriority.Verdict


func _fighter() -> PlayerCombat:
	var m := PlayerMovement.new()
	m.collision_layer = 2
	var rig := Node3D.new()
	rig.name = "ViewRig"
	rig.position = Vector3.UP * 1.55
	m.add_child(rig)
	m.view_rig = rig
	var cam := Camera3D.new()
	rig.add_child(cam)
	var c := PlayerCombat.new()
	c.name = "PlayerCombat"
	c.is_local_player = false
	m.add_child(c)
	c.movement = m
	c.fps_camera = cam
	add_child_autofree(m)
	return c


# --- Table shape ---

func test_matrix_is_complete_and_valid() -> void:
	assert_eq(OneShotPriority.MATRIX.size(), A.size(), "one row per action")
	for incoming in A.size():
		assert_eq(OneShotPriority.MATRIX[incoming].size(), A.size(),
			"row %s has a verdict for every active action"
			% OneShotPriority.action_name(incoming))
		for active in A.size():
			var v := OneShotPriority.verdict(incoming, active)
			assert_true(v >= 0 and v < V.size(),
				"%s > %s is a valid verdict" % [
					OneShotPriority.action_name(incoming),
					OneShotPriority.action_name(active)])
	assert_eq(OneShotPriority.verdict(-1, A.RELOAD), V.BLOCKED,
		"out-of-range incoming fails closed")
	assert_eq(OneShotPriority.verdict(A.RELOAD, 99), V.BLOCKED,
		"out-of-range active fails closed")


func test_ranks_order_presentation_ownership() -> void:
	assert_gt(OneShotPriority.rank(A.DEATH), OneShotPriority.rank(A.MANTLE))
	assert_gt(OneShotPriority.rank(A.MANTLE), OneShotPriority.rank(A.SWAP))
	assert_gt(OneShotPriority.rank(A.SWAP), OneShotPriority.rank(A.DIVE))
	assert_gt(OneShotPriority.rank(A.DIVE), OneShotPriority.rank(A.SLIDE))
	assert_gt(OneShotPriority.rank(A.SLIDE), OneShotPriority.rank(A.MELEE))
	assert_eq(OneShotPriority.rank(A.MELEE), OneShotPriority.rank(A.GRENADE))
	assert_gt(OneShotPriority.rank(A.RELOAD), OneShotPriority.rank(A.FIRE))
	assert_gt(OneShotPriority.rank(A.FIRE), OneShotPriority.rank(A.INSPECT))


func test_locked_section3_section4_cells() -> void:
	# §3: reload interrupted ONLY by swap/tac-sprint/mantle/death.
	for incoming in [A.SWAP, A.TAC_SPRINT, A.MANTLE, A.DEATH]:
		assert_eq(OneShotPriority.verdict(incoming, A.RELOAD), V.CANCELS,
			"%s cancels reload" % OneShotPriority.action_name(incoming))
	for incoming in [A.MELEE, A.GRENADE, A.SLIDE, A.DIVE]:
		assert_eq(OneShotPriority.verdict(incoming, A.RELOAD), V.MASKS,
			"%s masks reload, never cancels it (§3)"
			% OneShotPriority.action_name(incoming))
	assert_eq(OneShotPriority.verdict(A.FIRE, A.RELOAD), V.BLOCKED,
		"fire blocked by reload")
	assert_eq(OneShotPriority.verdict(A.INSPECT, A.RELOAD), V.BLOCKED,
		"inspect refused during reload")
	# §4: fire cancels inspect; inspect refused during any action.
	assert_eq(OneShotPriority.verdict(A.FIRE, A.INSPECT), V.CANCELS)
	for active in A.size():
		assert_eq(OneShotPriority.verdict(A.INSPECT, active), V.BLOCKED,
			"inspect blocked by %s" % OneShotPriority.action_name(active))
	# Named-action cross cells.
	assert_eq(OneShotPriority.verdict(A.SWAP, A.SWAP), V.RESTARTS, "YY re-swap")
	assert_eq(OneShotPriority.verdict(A.MELEE, A.SWAP), V.MASKS)
	assert_eq(OneShotPriority.verdict(A.GRENADE, A.SWAP), V.MASKS)
	assert_eq(OneShotPriority.verdict(A.SWAP, A.GRENADE), V.CANCELS,
		"swap cancels cook")
	assert_eq(OneShotPriority.verdict(A.DIVE, A.SLIDE), V.CANCELS,
		"dive out of slide")
	assert_eq(OneShotPriority.verdict(A.SLIDE, A.INSPECT), V.CANCELS)
	assert_eq(OneShotPriority.verdict(A.DIVE, A.INSPECT), V.CANCELS)
	assert_eq(OneShotPriority.verdict(A.RELOAD, A.TAC_SPRINT), V.BLOCKED)
	assert_eq(OneShotPriority.verdict(A.RELOAD, A.SLIDE), V.COEXISTS,
		"slide-reload legal")
	for active in A.size():
		if active != A.DEATH:
			assert_eq(OneShotPriority.verdict(A.DEATH, active), V.CANCELS,
				"death cancels %s" % OneShotPriority.action_name(active))


# --- Combat integration ---

func test_inspect_cancelled_by_slide_dive_sprint_poll() -> void:
	var c := _fighter()
	c.start_inspect()
	assert_true(c.is_inspecting, "inspect running")
	c.movement.state = PlayerMovement.State.SLIDE
	c._update_sprint_lowered()
	assert_false(c.is_inspecting, "slide cancels inspect (was: ran under it)")
	c.movement.state = PlayerMovement.State.IDLE
	c.start_inspect()
	assert_true(c.is_inspecting, "inspect again")
	c.movement.current_pose = PlayerMovement.Pose.DIVE
	c._update_sprint_lowered()
	assert_false(c.is_inspecting, "dive cancels inspect")
	c.movement.current_pose = PlayerMovement.Pose.STAND
	c.start_inspect()
	c.movement.state = PlayerMovement.State.SPRINT
	c._update_sprint_lowered()
	assert_false(c.is_inspecting, "sprint cancels inspect")


func test_inspect_refused_during_melee_cook_slide() -> void:
	var c := _fighter()
	c._melee_timer = 0.5
	c.start_inspect()
	assert_false(c.is_inspecting, "inspect refused during melee swing")
	c._melee_timer = 0.0
	assert_true(c.start_cook(), "cook starts")
	c.start_inspect()
	assert_false(c.is_inspecting, "inspect refused while cooking")
	c.cancel_cook()
	c.movement.state = PlayerMovement.State.SLIDE
	c.start_inspect()
	assert_false(c.is_inspecting, "inspect refused during slide")


func test_cook_cancels_inspect_at_pin_pull() -> void:
	var c := _fighter()
	c.start_inspect()
	assert_true(c.is_inspecting)
	assert_true(c.start_cook(), "cook starts")
	assert_false(c.is_inspecting,
		"inspect cancelled at cook start, not only at throw")


func test_swap_cancels_cook_and_reload() -> void:
	var c := _fighter()
	c.ammo_in_mag = 5
	c.start_reload()
	assert_true(c.is_reloading, "reload running")
	assert_true(c.start_cook(), "cook masks reload")
	assert_true(c.is_reloading, "reload still running under cook (§3)")
	c.swap_weapon()
	assert_false(c.cooking, "swap cancels cook (was: fuse kept burning)")
	assert_false(c.is_reloading, "swap cancels reload (§3)")
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.SWAPPING)


func test_melee_and_grenade_mask_reload() -> void:
	var c := _fighter()
	c.grenades = 2
	c.ammo_in_mag = 5
	c.start_reload()
	assert_true(c.is_reloading)
	c.knife_slash()
	assert_true(c.is_reloading, "melee masks reload (§3)")
	c._melee_timer = 0.0
	c.throw_grenade(0.0, true)
	assert_true(c.is_reloading, "grenade masks reload (§3)")


func test_reload_refused_in_tac_sprint_allowed_in_slide() -> void:
	var c := _fighter()
	c.ammo_in_mag = 5
	c.movement.state = PlayerMovement.State.TAC_SPRINT
	c.start_reload()
	assert_false(c.is_reloading,
		"reload refused in tac-sprint (was: cancelled a frame later)")
	c.movement.state = PlayerMovement.State.SLIDE
	c.start_reload()
	assert_true(c.is_reloading, "slide-reload legal")


func test_mantle_lock_cancels_cook_inspect_reload() -> void:
	var c := _fighter()
	c.ammo_in_mag = 5
	c.start_reload()
	assert_true(c.start_cook())
	c.movement.state = PlayerMovement.State.MANTLE
	c._update_sprint_lowered()
	assert_false(c.cooking, "mantle lock cancels cook (was: kept burning)")
	assert_false(c.is_reloading, "mantle lock cancels reload")
	c.movement.state = PlayerMovement.State.IDLE
	c.start_inspect()
	assert_true(c.is_inspecting)
	c.movement.state = PlayerMovement.State.LADDER
	c._update_sprint_lowered()
	assert_false(c.is_inspecting, "ladder lock cancels inspect")


func test_throw_refused_during_mantle_and_cook() -> void:
	var c := _fighter()
	c.grenades = 2
	c.movement.state = PlayerMovement.State.MANTLE
	c.throw_grenade(0.0, true)
	assert_eq(c.grenades, 2, "throw refused while hands on ledge")
	c.movement.state = PlayerMovement.State.IDLE
	assert_true(c.start_cook())
	c.throw_grenade(0.0, true)
	assert_eq(c.grenades, 2, "instant throw refused while cooking")
	assert_true(c.cooking, "cook still in hand")

## WZ hit-feedback pass (2026-12-21): directional damage arcs use
## the CAMERA yaw (body yaw is static for the local player) and
## track the attacker as the player turns; finishing damage on a
## downed player shakes/sounds like a standing hit; hitmarker
## variants pop body < headshot < kill, red kill, never yellow.
extends GutTest

func _movement_with_rig() -> PlayerMovement:
	var m := PlayerMovement.new()
	var rig := Node3D.new()
	rig.name = "ViewRig"
	m.add_child(rig)
	m.view_rig = rig
	add_child_autofree(m)
	return m

func test_arc_tracks_attacker_as_player_turns() -> void:
	var ind := DamageDirectionIndicator.new()
	add_child_autofree(ind)
	# Attacker dead ahead at camera yaw 0 (world bearing 0 = -Z).
	ind.show_hit_world(0.0, 20.0)
	assert_almost_eq(ind.latest_angle(), 0.0, 0.001, "arc ahead")
	# Turn the camera +90 deg (left): the same attacker now reads
	# on the right of the crosshair, arc glued to them.
	ind.set_facing_yaw(PI / 2.0)
	assert_almost_eq(ind.latest_angle(), PI / 2.0, 0.001,
		"arc follows the turn, not the hit-frame snapshot")
	# Turn to face them again from the other side: back to ahead.
	ind.set_facing_yaw(0.0)
	assert_almost_eq(ind.latest_angle(), 0.0, 0.001)
	# Behind reads behind at any facing.
	ind.show_hit_world(PI, 20.0)
	assert_almost_eq(absf(ind.latest_angle()), PI, 0.001, "arc behind")
	ind.set_facing_yaw(PI)
	assert_almost_eq(ind.latest_angle(), 0.0, 0.001,
		"turning 180 to face a behind-attacker centres the arc")

func test_show_hit_screen_angle_refreshes_same_world_bearing() -> void:
	var ind := DamageDirectionIndicator.new()
	add_child_autofree(ind)
	ind.show_hit(0.0, 10.0) # ahead at facing 0
	ind.set_facing_yaw(1.0)
	# Same attacker, now 1 rad right on screen: refresh, no stack.
	ind.show_hit(1.0, 10.0)
	assert_eq(ind.arc_count(), 1, "same world bearing refreshes")
	# A genuinely different attacker stacks a second arc.
	ind.show_hit(-1.5, 10.0)
	assert_eq(ind.arc_count(), 2, "crossfire stacks")

func test_touch_ui_arc_uses_camera_yaw_not_body_yaw() -> void:
	var ui := TouchUI.new()
	add_child_autofree(ui)
	var m := _movement_with_rig()
	ui.movement = m
	# Local player: body yaw static 0, camera turned +90 deg, so
	# camera forward is -X. Attacker standing at -X is AHEAD.
	m.rotation.y = 0.0
	m.view_rig.rotation.y = PI / 2.0
	ui.show_damage_direction(Vector3(-5, 0, 0), 20.0)
	assert_true(ui.damage_direction_visible(), "arc showing")
	assert_almost_eq(ui.damage_direction_angle_now(), 0.0, 0.01,
		"attacker ahead of the CAMERA reads ahead (was off by the full turn)")
	# Player turns back to yaw 0: attacker at -X is now on the left.
	m.view_rig.rotation.y = 0.0
	ui._update_damage_dir_facing()
	assert_almost_eq(ui.damage_direction_angle_now(), -PI / 2.0, 0.01,
		"arc tracks the turn to the left side")

func test_downed_finishing_damage_shakes() -> void:
	var m := _movement_with_rig()
	var c := PlayerCombat.new()
	c.is_local_player = true
	add_child_autofree(c)
	c.movement = m
	c.force_downed()
	assert_true(c.is_downed)
	var bleed_before := c.bleed_left
	var killed := c.apply_damage(20.0, false, Vector3(0, 1.0, -6))
	assert_false(killed, "20 finishing damage does not finish")
	assert_lt(c.bleed_left, bleed_before, "bleed timer burned")
	assert_gt(m.trauma, 0.0,
		"downed hit feeds the same micro-shake as a standing hit")

func test_hitmarker_pop_order_and_no_yellow() -> void:
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.show_hitmarker(20.0, false, false)
	var body_pop := ui._hitmarker.scale.x
	assert_eq(ui._hitmarker.color, Hitmarker.COL_BODY, "body white")
	ui._hit_streak = 0 # compare variants at equal streak
	ui.show_hitmarker(40.0, true, false)
	var head_pop := ui._hitmarker.scale.x
	assert_eq(ui._hitmarker.color, Hitmarker.COL_HEADSHOT,
		"headshot orange-red")
	ui._hit_streak = 0
	ui.show_hitmarker(40.0, true, true)
	var kill_pop := ui._hitmarker.scale.x
	assert_eq(ui._hitmarker.color, Hitmarker.COL_KILL, "kill red")
	assert_true(ui._hitmarker.show_dot, "kill shows centre dot")
	assert_gt(head_pop, body_pop, "headshot pops bigger than body")
	assert_gt(kill_pop, head_pop, "kill pops bigger than headshot")
	for col in [Hitmarker.COL_BODY, Hitmarker.COL_HEADSHOT,
			Hitmarker.COL_KILL, DamageDirectionIndicator.COL]:
		assert_false(col.r > 0.8 and col.g > 0.65 and col.b < 0.35,
			"no yellow in hit feedback: %s" % col)

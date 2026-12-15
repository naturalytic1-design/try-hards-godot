## Multi-touch independence for the custom joystick + aim
## (Patrick 2026-12-15: analog unpredictable). The left stick and
## the right aim drag must own INDEPENDENT touch indices in either
## landing order: aim-first used to block the stick entirely (the
## press branch was gated on _aim_touch == -1), and a second
## left-half touch used to fall through and steal aim. Releases
## must free exactly their own index, wherever the finger ends
## (over the base, the aim area, or a button — hence _input
## routing for claimed drags/releases).
## Run headless:
##   godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://test/test_joystick_multitouch.gd -gexit
extends GutTest

func _make_touch() -> TouchUI:
	var touch := TouchUI.new()
	add_child_autofree(touch)
	# Movement stub so aim drags accumulate into _pending_look
	# (the look path no-ops without a view rig).
	var m := PlayerMovement.new()
	autofree(m)
	m.view_rig = Node3D.new()
	autofree(m.view_rig)
	touch.movement = m
	return touch

func _press(touch: TouchUI, index: int, pos: Vector2) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = true
	ev.position = pos
	touch._on_aim_gui_input(ev)

func _release(touch: TouchUI, index: int, pos: Vector2) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = false
	ev.position = pos
	touch._on_aim_gui_input(ev)

func _drag(touch: TouchUI, index: int, pos: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	touch._on_aim_gui_input(ev)

func _left(touch: TouchUI) -> Vector2:
	var vp: Vector2 = touch.get_viewport().get_visible_rect().size
	return Vector2(vp.x * 0.25, vp.y * 0.7)

func _right(touch: TouchUI) -> Vector2:
	var vp: Vector2 = touch.get_viewport().get_visible_rect().size
	return Vector2(vp.x * 0.75, vp.y * 0.5)

func test_aim_first_then_stick_both_live() -> void:
	var touch := _make_touch()
	var aim_pos := _right(touch)
	var stick_pos := _left(touch)
	_press(touch, 5, aim_pos)
	assert_eq(touch._aim_touch, 5, "right thumb claims aim")
	_drag(touch, 5, aim_pos + Vector2(80.0, 0.0))
	assert_gt(touch._pending_look.x, 0.0, "aim drag looks")
	# Stick lands SECOND, while aim is held: it must still claim.
	_press(touch, 2, stick_pos)
	assert_eq(touch._stick_touch, 2, "left thumb claims stick even with aim held")
	assert_eq(touch._aim_touch, 5, "aim keeps its own index")
	_drag(touch, 2, stick_pos + Vector2(0.0, -0.6) * touch._stick_radius_px)
	assert_gt(touch._stick.y, 0.3, "stick drag moves forward")
	var stick_now: Vector2 = touch._stick
	var look_now: Vector2 = touch._pending_look
	_drag(touch, 5, aim_pos + Vector2(160.0, 0.0))
	assert_gt(touch._pending_look.x, look_now.x, "aim still drags with stick held")
	assert_eq(touch._stick, stick_now, "aim drag does not move the stick")
	# Release the stick: aim must survive and keep dragging.
	_release(touch, 2, stick_pos)
	assert_eq(touch._stick_touch, -1, "stick release frees the stick")
	assert_eq(touch._stick, Vector2.ZERO, "stick release zeroes movement")
	assert_eq(touch._aim_touch, 5, "stick release does not free aim")
	look_now = touch._pending_look
	_drag(touch, 5, aim_pos + Vector2(240.0, 0.0))
	assert_gt(touch._pending_look.x, look_now.x, "aim drags after stick release")
	_release(touch, 5, aim_pos)
	assert_eq(touch._aim_touch, -1, "aim release frees aim")

func test_stick_first_then_aim_both_live() -> void:
	var touch := _make_touch()
	var aim_pos := _right(touch)
	var stick_pos := _left(touch)
	_press(touch, 0, stick_pos)
	assert_eq(touch._stick_touch, 0, "left thumb claims stick")
	_drag(touch, 0, stick_pos + Vector2(0.6, 0.0) * touch._stick_radius_px)
	assert_gt(touch._stick.x, 0.3, "stick drag strafes right")
	_press(touch, 1, aim_pos)
	assert_eq(touch._aim_touch, 1, "right thumb claims aim with stick held")
	assert_eq(touch._stick_touch, 0, "stick keeps its own index")
	_drag(touch, 1, aim_pos + Vector2(0.0, 80.0))
	assert_gt(touch._pending_look.y, 0.0, "aim drag looks with stick held")
	# Release aim first: the stick must survive and keep dragging.
	_release(touch, 1, aim_pos)
	assert_eq(touch._aim_touch, -1, "aim release frees aim")
	assert_eq(touch._stick_touch, 0, "aim release does not free the stick")
	_drag(touch, 0, stick_pos + Vector2(0.0, -0.6) * touch._stick_radius_px)
	assert_gt(touch._stick.y, 0.3, "stick still drags after aim release")
	_release(touch, 0, stick_pos)
	assert_eq(touch._stick_touch, -1)
	assert_eq(touch._stick, Vector2.ZERO)

func test_second_left_touch_never_steals_aim() -> void:
	var touch := _make_touch()
	var stick_pos := _left(touch)
	_press(touch, 0, stick_pos)
	_drag(touch, 0, stick_pos + Vector2(0.0, -0.6) * touch._stick_radius_px)
	var stick_now: Vector2 = touch._stick
	# Second finger in the left half while the stick is held:
	# ignored entirely — it must not become the aim finger.
	var vp: Vector2 = touch.get_viewport().get_visible_rect().size
	var second_left := Vector2(vp.x * 0.15, vp.y * 0.4)
	_press(touch, 1, second_left)
	assert_eq(touch._aim_touch, -1, "second left touch does not claim aim")
	assert_eq(touch._stick_touch, 0, "stick keeps its index")
	_drag(touch, 1, second_left + Vector2(200.0, 200.0))
	assert_eq(touch._pending_look, Vector2.ZERO, "second left drag does not aim")
	assert_eq(touch._stick, stick_now, "second left drag does not move the stick")
	_release(touch, 1, second_left)
	assert_eq(touch._stick_touch, 0, "second left release frees nothing")
	# Aim still claimable by a real right thumb afterwards.
	_press(touch, 2, _right(touch))
	assert_eq(touch._aim_touch, 2, "right thumb claims aim after ignored left touch")
	# A third left touch with both held is likewise ignored.
	_press(touch, 3, second_left)
	assert_eq(touch._aim_touch, 2, "third left touch does not steal aim")
	assert_eq(touch._stick_touch, 0)
	_release(touch, 3, second_left)
	assert_eq(touch._aim_touch, 2)
	assert_eq(touch._stick_touch, 0)

func test_second_right_touch_never_steals_aim_or_stick() -> void:
	var touch := _make_touch()
	_press(touch, 0, _right(touch))
	var vp: Vector2 = touch.get_viewport().get_visible_rect().size
	var second_right := Vector2(vp.x * 0.85, vp.y * 0.3)
	_press(touch, 1, second_right)
	assert_eq(touch._aim_touch, 0, "first aim finger keeps aim")
	assert_eq(touch._stick_touch, -1, "right touch never claims the stick")
	_drag(touch, 1, second_right + Vector2(200.0, 0.0))
	assert_eq(touch._pending_look, Vector2.ZERO, "second right drag does not aim")
	_release(touch, 1, second_right)
	assert_eq(touch._aim_touch, 0, "second right release frees nothing")

func test_unknown_release_and_drag_are_noops() -> void:
	var touch := _make_touch()
	_press(touch, 0, _left(touch))
	_press(touch, 1, _right(touch))
	_release(touch, 7, _left(touch))
	_drag(touch, 7, _right(touch) + Vector2(100.0, 100.0))
	assert_eq(touch._stick_touch, 0)
	assert_eq(touch._aim_touch, 1)
	assert_eq(touch._pending_look, Vector2.ZERO)

func test_base_handler_cross_releases_and_aim_first() -> void:
	var touch := _make_touch()
	# Headless viewport is square, so the default home (-780 ref)
	# sits off-screen left; move it into view first.
	touch.move_hud_button("JOYSTICK", Vector2(-400.0, 300.0))
	# Aim first, then the stick thumb lands ON the base control
	# (gui_input positions local to the base).
	_press(touch, 1, _right(touch))
	var base: Control = touch._stick_base
	var centre_local: Vector2 = base.size / 2.0
	var centre_vp: Vector2 = base.get_global_rect().get_center()
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.pressed = true
	press.position = centre_local
	touch._on_stick_gui_input(press)
	assert_eq(touch._stick_touch, 0, "base press claims stick with aim held")
	assert_eq(touch._aim_touch, 1)
	assert_lt(touch._stick_centre.distance_to(centre_vp), 2.0,
		"stick centre is the thumb point in viewport space")
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = centre_local + Vector2(0.0, -0.6) * touch._stick_radius_px
	touch._on_stick_gui_input(drag)
	assert_gt(touch._stick.y, 0.3, "base drag up moves forward")
	# Aim finger ends over the base: its release reaches the base
	# handler and must free aim, not the stick.
	var aim_rel := InputEventScreenTouch.new()
	aim_rel.index = 1
	aim_rel.pressed = false
	aim_rel.position = centre_local
	touch._on_stick_gui_input(aim_rel)
	assert_eq(touch._aim_touch, -1, "aim release over base frees aim")
	assert_eq(touch._stick_touch, 0, "aim release over base keeps the stick")
	# Stick finger ends over the aim area: frees the stick.
	_release(touch, 0, _left(touch))
	assert_eq(touch._stick_touch, -1)
	assert_eq(touch._stick, Vector2.ZERO)

func test_input_routing_claimed_drag_and_release() -> void:
	# _input sees every event before GUI routing, so a claimed
	# finger dragging/releasing over a BUTTON (whose gui_input
	# would swallow it) still drives/frees its own control.
	var touch := _make_touch()
	_press(touch, 0, _left(touch))
	_press(touch, 1, _right(touch))
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = _left(touch) + Vector2(0.0, -0.6) * touch._stick_radius_px
	touch._input(drag)
	assert_gt(touch._stick.y, 0.3, "claimed stick drag routed via _input")
	var rel := InputEventScreenTouch.new()
	rel.index = 1
	rel.pressed = false
	rel.position = _right(touch)
	touch._input(rel)
	assert_eq(touch._aim_touch, -1, "claimed aim release routed via _input")
	assert_eq(touch._stick_touch, 0, "aim release via _input keeps the stick")
	# Hidden HUD (menu): _input still fires, but a still-down
	# finger must not drag the stick; its release still frees it.
	touch.visible = false
	var hidden_drag := InputEventScreenDrag.new()
	hidden_drag.index = 0
	hidden_drag.position = _left(touch) + Vector2(0.6, 0.0) * touch._stick_radius_px
	var stick_before: Vector2 = touch._stick
	touch._input(hidden_drag)
	assert_eq(touch._stick, stick_before, "hidden HUD: claimed drag does not move the stick")
	var hidden_rel := InputEventScreenTouch.new()
	hidden_rel.index = 0
	hidden_rel.pressed = false
	hidden_rel.position = _left(touch)
	touch._input(hidden_rel)
	assert_eq(touch._stick_touch, -1, "hidden HUD: release still frees the stick")
	touch.visible = true
	_press(touch, 0, _left(touch))
	# Unclaimed indices pass through untouched (buttons own them).
	var stray := InputEventScreenTouch.new()
	stray.index = 9
	stray.pressed = false
	stray.position = _left(touch)
	touch._input(stray)
	assert_eq(touch._stick_touch, 0, "unclaimed release frees nothing")

func test_release_while_paused_frees_both() -> void:
	var touch := _make_touch()
	_press(touch, 0, _left(touch))
	_press(touch, 1, _right(touch))
	get_tree().paused = true
	_release(touch, 0, _left(touch))
	_release(touch, 1, _right(touch))
	# Presses while paused claim nothing.
	_press(touch, 2, _left(touch))
	_press(touch, 3, _right(touch))
	var stick_after: int = touch._stick_touch
	var aim_after: int = touch._aim_touch
	get_tree().paused = false
	assert_eq(stick_after, -1, "stick release under pause frees the index")
	assert_eq(aim_after, -1, "aim release under pause frees the index; paused presses claim nothing")

func test_base_local_to_viewport_uses_global_transform() -> void:
	# canvas_items stretch + expand: gui_input/_input positions and
	# get_global_rect() are both in canvas (visible-rect) space —
	# the stretch transform is applied by the viewport before
	# delivery, so it must NOT be applied again. What the old
	# rect.position + local got wrong is a scaled/rotated base.
	var touch := _make_touch()
	var base: Control = touch._stick_base
	base.scale = Vector2(2.0, 0.5)
	var local := Vector2(10.0, 20.0)
	var got: Vector2 = touch._base_local_to_viewport(local)
	assert_almost_eq(got.x, base.position.x + 20.0, 0.001,
		"x scaled by base scale (2x)")
	assert_almost_eq(got.y, base.position.y + 10.0, 0.001,
		"y scaled by base scale (0.5x)")
	assert_eq(got, base.get_global_transform() * local)
	base.scale = Vector2.ONE
	assert_eq(touch._base_local_to_viewport(local),
		base.get_global_rect().position + local,
		"unscaled base: same as before")

func test_stick_calibration_curve() -> void:
	# Documented calibration (touch_ui.gd constants): deadzone
	# 0.14, travel radius 140 ref px, response exponent 1.15
	# (finer low/mid control), sprint (remapped 0.88) reached at
	# ~0.91 raw, full at the edge, tac past 1.15.
	assert_eq(TouchUI.stick_vector(Vector2(0.13, 0.0)), Vector2.ZERO,
		"inside deadzone: silent")
	var mid := TouchUI.stick_vector(Vector2(0.57, 0.0)).length()
	assert_almost_eq(mid, pow(0.5, TouchUI.STICK_RESPONSE_EXP), 0.01)
	assert_lt(mid, 0.5, "mid stick is finer than linear")
	assert_lt(TouchUI.stick_vector(Vector2(0.85, 0.0)).length(),
		GameConfig.STICK_SPRINT_THRESHOLD, "0.85 raw: not sprint yet")
	assert_gte(TouchUI.stick_vector(Vector2(0.92, 0.0)).length(),
		GameConfig.STICK_SPRINT_THRESHOLD, "0.92 raw: sprint")
	assert_almost_eq(TouchUI.stick_vector(Vector2(1.0, 0.0)).length(), 1.0, 0.001)
	assert_gt(TouchUI.stick_vector(Vector2(1.2, 0.0)).length(), TouchUI.STICK_TAC)

func test_real_dispatch_aim_first_release_over_button() -> void:
	# End-to-end through the viewport's real input routing at
	# 1920x1080 (window px == canvas px): aim lands first, stick
	# second, stick releases over the FIRE button.
	var orig_size: Vector2i = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	await get_tree().process_frame
	var touch := _make_touch()
	await get_tree().process_frame
	var aim_pos := Vector2(1200.0, 540.0) # free right area
	var stick_pos := Vector2(480.0, 756.0) # free left area
	await _dispatch_touch(5, true, aim_pos)
	assert_eq(touch._aim_touch, 5, "dispatched aim press claims aim")
	await _dispatch_touch(2, true, stick_pos)
	assert_eq(touch._stick_touch, 2, "dispatched stick press claims stick after aim")
	assert_eq(touch._aim_touch, 5)
	await _dispatch_drag(2, stick_pos + Vector2(0.0, -84.0))
	assert_gt(touch._stick.y, 0.3, "dispatched stick drag moves")
	await _dispatch_drag(5, aim_pos + Vector2(80.0, 0.0))
	assert_gt(touch._pending_look.x, 0.0, "dispatched aim drag looks")
	var fire_centre: Vector2 = (touch._hud_buttons["FIRE"] as Button) \
		.get_global_rect().get_center()
	await _dispatch_touch(2, false, fire_centre)
	assert_eq(touch._stick_touch, -1, "stick release over FIRE frees the stick")
	assert_eq(touch._aim_touch, 5, "stick release over FIRE keeps aim")
	await _dispatch_touch(5, false, aim_pos)
	assert_eq(touch._aim_touch, -1, "aim release frees aim")
	get_tree().root.size = orig_size
	await get_tree().process_frame

func test_joystick_coords_across_resolutions_and_aspects() -> void:
	# project.godot: viewport 1920x1080, stretch canvas_items,
	# aspect expand. The viewport applies the stretch transform
	# before delivering input, so _input/gui_input positions,
	# get_visible_rect() and get_global_rect() are all canvas
	# space at every window size; only the visible rect grows
	# (expand) on wider/taller aspects. For each resolution:
	# check the visible rect, _scale, the base-local -> viewport
	# conversion via the global transform, then real dispatched
	# touches (window px) aim-first + stick-on-base + drag.
	var cases := [
		# [window px, expected visible rect (canvas px)]
		[Vector2i(1920, 1080), Vector2(1920, 1080)], # 16:9 native
		[Vector2i(960, 540), Vector2(1920, 1080)], # 16:9 half size
		[Vector2i(1280, 720), Vector2(1920, 1080)], # 16:9 smaller
		[Vector2i(2340, 1080), Vector2(2340, 1080)], # phone 19.5:9, width expands
		[Vector2i(2560, 1080), Vector2(2560, 1080)], # 21:9, width expands
		[Vector2i(1600, 1200), Vector2(1920, 1440)], # 4:3, height expands
		[Vector2i(1080, 1080), Vector2(1920, 1920)], # square, height expands
	]
	var orig_size: Vector2i = get_tree().root.size
	for case in cases:
		var window_px: Vector2i = case[0]
		var expected_vp: Vector2 = case[1]
		get_tree().root.size = window_px
		await get_tree().process_frame
		await get_tree().process_frame
		var touch := TouchUI.new()
		add_child(touch)
		await get_tree().process_frame
		var vp: Vector2 = touch.get_viewport().get_visible_rect().size
		assert_almost_eq(vp.x, expected_vp.x, 1.0,
			"%s: visible width" % str(window_px))
		assert_almost_eq(vp.y, expected_vp.y, 1.0,
			"%s: visible height" % str(window_px))
		assert_almost_eq(touch._scale, vp.y / 1080.0, 0.001,
			"%s: HUD scale follows visible height" % str(window_px))
		assert_almost_eq(touch._stick_radius_px,
			TouchUI.JOYSTICK_RADIUS * touch._scale, 0.01,
			"%s: knob travel scales with HUD" % str(window_px))
		# Window px -> canvas px is one uniform stretch factor.
		var stretch := Vector2(window_px) / vp
		assert_almost_eq(stretch.x, stretch.y, 0.001,
			"%s: uniform stretch" % str(window_px))
		# Move the stick home into view at every aspect (the
		# default -780 ref x is off-screen on square/tall aspects).
		touch.move_hud_button("JOYSTICK", Vector2(-400.0, 300.0))
		var base: Control = touch._stick_base
		var rect: Rect2 = base.get_global_rect()
		# Base-local -> viewport via the global transform: corners
		# and centre land exactly on the global rect, and the
		# with-canvas transform agrees (canvas transform is
		# identity; stretch must not be applied a second time).
		assert_lt(touch._base_local_to_viewport(Vector2.ZERO)
			.distance_to(rect.position), 1.0,
			"%s: base origin converts to global rect origin" % str(window_px))
		assert_lt(touch._base_local_to_viewport(base.size)
			.distance_to(rect.end), 1.0,
			"%s: base far corner converts to global rect end" % str(window_px))
		assert_lt(touch._base_local_to_viewport(base.size / 2.0)
			.distance_to(rect.get_center()), 1.0,
			"%s: base centre converts to global rect centre" % str(window_px))
		var probe_local := base.size * Vector2(0.25, 0.75)
		assert_lt(touch._base_local_to_viewport(probe_local).distance_to(
			base.get_global_transform_with_canvas() * probe_local), 1.0,
			"%s: global transform == with-canvas (no double stretch)" % str(window_px))
		# Real dispatch in window px: aim first (right free area),
		# then stick thumb exactly on the base centre.
		# Free right area at every aspect: clear of the button
		# cluster (centre-relative) and of the GUT runner's own
		# panel, which covers canvas x ~1283..1915 in headless
		# tests — on wide aspects the aim point goes right of it.
		var aim_canvas := Vector2(
			minf(vp.x / 2.0 + 200.0 * touch._scale, 1200.0),
			vp.y / 2.0 - 25.0 * touch._scale)
		if vp.x > 2000.0:
			aim_canvas.x = vp.x - 340.0 * touch._scale
		var centre_canvas: Vector2 = rect.get_center()
		await _dispatch_touch(5, true, aim_canvas * stretch)
		assert_eq(touch._aim_touch, 5,
			"%s: dispatched aim press claims aim" % str(window_px))
		await _dispatch_touch(2, true, centre_canvas * stretch)
		assert_eq(touch._stick_touch, 2,
			"%s: dispatched base press claims stick after aim" % str(window_px))
		assert_eq(touch._aim_touch, 5,
			"%s: aim keeps its index" % str(window_px))
		assert_lt(touch._stick_centre.distance_to(centre_canvas), 2.0,
			"%s: stick centre is the thumb point in canvas px (got %s want %s)"
			% [str(window_px), str(touch._stick_centre), str(centre_canvas)])
		assert_eq(touch._stick, Vector2.ZERO,
			"%s: no phantom offset on landing" % str(window_px))
		# Drag up 0.6 travel in window px: forward, no sideways.
		var drag_canvas := centre_canvas \
			+ Vector2(0.0, -0.6) * touch._stick_radius_px
		await _dispatch_drag(2, drag_canvas * stretch)
		assert_gt(touch._stick.y, 0.3,
			"%s: dispatched drag up moves forward (stick %s)"
			% [str(window_px), str(touch._stick)])
		assert_lt(absf(touch._stick.x), 0.05,
			"%s: dispatched drag up has no strafe" % str(window_px))
		await _dispatch_touch(2, false, drag_canvas * stretch)
		assert_eq(touch._stick_touch, -1,
			"%s: stick release frees the stick" % str(window_px))
		assert_eq(touch._aim_touch, 5,
			"%s: stick release keeps aim" % str(window_px))
		await _dispatch_touch(5, false, aim_canvas * stretch)
		assert_eq(touch._aim_touch, -1,
			"%s: aim release frees aim" % str(window_px))
		remove_child(touch)
		touch.free()
	get_tree().root.size = orig_size
	await get_tree().process_frame

func _dispatch_touch(index: int, pressed: bool, pos: Vector2) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = pressed
	ev.position = pos
	Input.parse_input_event(ev)
	await get_tree().process_frame

func _dispatch_drag(index: int, pos: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	Input.parse_input_event(ev)
	await get_tree().process_frame

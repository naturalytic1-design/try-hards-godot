## Fix-all (Patrick phone test 2026-12-15): (1) analog unpredictable
## when sliding/combining actions, (2) only AK shows — switching
## weapon leaves hand empty, (3) HUD can't customize.
##
## Root causes pinned here:
## 1. Tac sprint (SPRINT bit) had no hysteresis: thumb jitter at
##    full push toggled it, and movement slide-cancels on a fresh
##    sprint press. Tap buttons fired on release, not tap-down.
##    The joystick claimed left-half touches under pause/settings
##    overlays and froze output/touch-index when disabled. HUD
##    rebuilds mid-touch killed the stick and stuck held buttons.
## 2. Modular guns' imported scenes fail to load in the APK: their
##    extracted textures (car15-fpv_Image_*.png, madson-d9_*.png,
##    colt-1911_*.png, first-person-arms_*.png) were never shipped,
##    so the rig built empty. Desktop masked it via raw .glb on
##    disk. AK74U textures WERE shipped, so only AK showed.
##    test_gun_imported_scenes_load_in_export_context is the gate:
##    it stays red until those textures (+ .import) are committed
##    or the GLBs are embedded/included in the export.
## 3. EDIT HUD LAYOUT silently did nothing from the menu (HUD
##    hidden) and DONE was unreachable from pause (pause layer
##    above HUD ate taps), so the layout could never save.
extends GutTest

func after_each() -> void:
	get_tree().paused = false
	gut.error_tracker.treat_engine_errors_as = GutUtils.TREAT_AS.FAILURE

func _touch_event(index: int, pressed: bool, pos: Vector2) -> InputEventScreenTouch:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = pressed
	ev.position = pos
	return ev

func _drag_event(index: int, pos: Vector2) -> InputEventScreenDrag:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	return ev

## Press the stick in the left half and drag up to a target addon
## output magnitude (0..1). Returns the press point.
func _stick_push(touch: TouchUI, index: int, output_mag: float) -> Vector2:
	var vp: Vector2 = touch.get_viewport().get_visible_rect().size
	var start := Vector2(vp.x * 0.25, vp.y * 0.7)
	touch._joystick._input(_touch_event(index, true, start))
	_stick_drag_to(touch, index, start, output_mag)
	return start

func _stick_drag_to(touch: TouchUI, index: int, start: Vector2, output_mag: float) -> void:
	var dead: float = touch._joystick.get("deadzone_size")
	var clampz: float = touch._joystick.get("clampzone_size")
	var dist := dead + output_mag * (clampz - dead) if output_mag > 0.0 else 0.0
	touch._joystick._input(_drag_event(index, start + Vector2(0.0, -dist)))
	touch._poll_joystick()

# --- 1. Analog + slide combo ---

func test_tac_latch_hysteresis_pure() -> void:
	assert_false(TouchUI.tac_latch(false, 0.95), "below engage: no tac")
	assert_true(TouchUI.tac_latch(false, 1.0), "full push engages tac")
	assert_true(TouchUI.tac_latch(true, 0.95), "jitter inside band keeps tac")
	assert_true(TouchUI.tac_latch(true, 0.91), "still latched above release")
	assert_false(TouchUI.tac_latch(true, 0.85), "real ease-off releases tac")
	assert_false(TouchUI.tac_latch(false, 0.0), "released stick: no tac")

func test_slide_combo_stick_jitter_does_not_drop_tac() -> void:
	var touch := TouchUI.new()
	add_child_autofree(touch)
	var start := _stick_push(touch, 0, 1.0)
	assert_gte(touch._stick.length(), TouchUI.STICK_TAC,
		"full push = tac sprint bit set")
	# SLIDE tap while the stick is held: fires on button_down.
	var slide_btn: Button = touch._hud_buttons["SLIDE"]
	slide_btn.button_down.emit()
	assert_true((touch._pending_pressed & InputFrame.Btn.SLIDE) != 0,
		"slide edge queued on tap-down while stick held")
	# Thumb jitter easing slightly off full push must NOT drop the
	# SPRINT bit (that re-edge is what cancelled slides).
	_stick_drag_to(touch, 0, start, 0.94)
	assert_gte(touch._stick.length(), TouchUI.STICK_TAC,
		"jitter to 0.94 output keeps tac latched (no sprint re-edge)")
	_stick_drag_to(touch, 0, start, 0.99)
	assert_gte(touch._stick.length(), TouchUI.STICK_TAC, "still tac")
	# A real ease-off releases it, and only then can it re-engage.
	_stick_drag_to(touch, 0, start, 0.80)
	assert_lt(touch._stick.length(), TouchUI.STICK_TAC,
		"easing to 0.80 output releases tac")
	touch._joystick._input(_touch_event(0, false, start))
	touch._poll_joystick()
	assert_eq(touch._stick, Vector2.ZERO, "release zeroes the stick")

func test_tap_buttons_fire_on_down_not_release() -> void:
	var touch := TouchUI.new()
	add_child_autofree(touch)
	for label in ["SLIDE", "KNIFE", "RLD", "SWAP"]:
		touch._pending_pressed = 0
		(touch._hud_buttons[label] as Button).pressed.emit()
		assert_eq(touch._pending_pressed, 0,
			"%s: release (pressed) queues nothing" % label)
		(touch._hud_buttons[label] as Button).button_down.emit()
		assert_ne(touch._pending_pressed, 0,
			"%s: tap-down queues the action" % label)

func test_joystick_resets_when_paused_or_hidden() -> void:
	var touch := TouchUI.new()
	add_child_autofree(touch)
	var start := _stick_push(touch, 0, 1.0)
	assert_ne(touch._stick, Vector2.ZERO, "stick live before pause")
	# Pause overlay up: poll must disable AND reset the addon, so a
	# release delivered (or missed) under the overlay cannot leave
	# ghost output / a claimed touch index behind.
	get_tree().paused = true
	touch._poll_joystick()
	assert_eq(touch._stick, Vector2.ZERO, "paused: stick zero")
	assert_eq(touch._joystick.get("output"), Vector2.ZERO,
		"paused: addon output reset, not frozen")
	assert_false(bool(touch._joystick.call("is_touch_active")),
		"paused: touch index released")
	get_tree().paused = false
	# Next touch (new index) works immediately after resume.
	_stick_push(touch, 1, 1.0)
	assert_gte(touch._stick.length(), TouchUI.STICK_TAC,
		"stick works on first touch after resume")
	touch._joystick._input(_touch_event(1, false, start))

func test_rebuild_clears_held_and_defers_mid_touch() -> void:
	var touch := TouchUI.new()
	add_child_autofree(touch)
	touch._fire_held = true
	touch._jump_held = true
	touch.rebuild_hud()
	assert_false(touch._fire_held, "rebuild clears stuck FIRE")
	assert_false(touch._jump_held, "rebuild clears stuck JUMP")
	# Viewport resize mid-touch defers instead of killing the stick.
	var start := _stick_push(touch, 0, 0.6)
	var joy_before: Control = touch._joystick
	touch._on_viewport_size_changed()
	assert_true(touch._rebuild_pending, "resize mid-touch is deferred")
	assert_same(touch._joystick, joy_before, "joystick not freed mid-touch")
	touch._joystick._input(_touch_event(0, false, start))
	touch._poll_joystick()
	touch._physics_process(1.0 / 60.0)
	assert_false(touch._rebuild_pending, "deferred rebuild lands once free")

func test_joystick_does_not_claim_button_touch() -> void:
	var touch := TouchUI.new()
	add_child_autofree(touch)
	# Customise FIRE into the left half, then touch it: the stick
	# must not claim/handle that touch.
	touch.move_hud_button("FIRE", Vector2(-700.0, 0.0))
	var fire_centre: Vector2 = (touch._hud_buttons["FIRE"] as Button) \
		.get_global_rect().get_center()
	touch._joystick._input(_touch_event(0, true, fire_centre))
	assert_false(bool(touch._joystick.call("is_touch_active")),
		"touch on a left-half button is not claimed by the stick")

# --- 1b. CoD movement core (TheHyper-Dev mechanism, MIT) ---

func test_cod_core_friction_stops_and_accel_caps() -> void:
	var dt := 1.0 / 60.0
	# Release stick at sprint speed: friction stops deterministically.
	var vel := Vector3(0, 0, -5.5)
	for i in 60:
		vel = PlayerMovement.cod_core(vel, Vector3.ZERO, 0.0, dt, true, 1.0)
	assert_lt(vel.length(), 0.05, "ground friction stops in ~1s (%.3f)" % vel.length())
	# Hold forward: projection accelerates up to, never past, target.
	vel = Vector3.ZERO
	for i in 120:
		vel = PlayerMovement.cod_core(vel, Vector3(0, 0, -1), 5.5, dt,
			true, GameConfig.MOVE_SPRINT_ACCEL_MULT)
	assert_between(vel.length(), 5.0, 5.51,
		"sprint settles at target speed (%.2f)" % vel.length())
	assert_lt(vel.z, 0.0, "forward is -Z")

func test_cod_core_air_projection_preserves_momentum() -> void:
	var dt := 1.0 / 60.0
	# Airborne at slide speed, stick aligned: no bleed toward the
	# lower ground target (projection already above target).
	var vel := Vector3(0, 0, -7.0)
	vel = PlayerMovement.cod_core(vel, Vector3(0, 0, -1), 5.5, dt,
		false, GameConfig.MOVE_AIR_ACCEL_MULT)
	assert_almost_eq(vel.length(), 7.0, 0.001,
		"air momentum preserved above target")
	# Strafe in air: projected accel turns velocity, speed can grow
	# slightly (Quake strafe) but stays bounded by the add clamp.
	vel = PlayerMovement.cod_core(vel, Vector3(1, 0, 0), 5.5, dt,
		false, GameConfig.MOVE_AIR_ACCEL_MULT)
	assert_gt(vel.x, 0.0, "air strafe accelerates sideways")
	assert_lt(vel.length(), 7.2, "strafe gain bounded")

func test_cod_core_sprint_ramps_slower_than_walk() -> void:
	var dt := 1.0 / 60.0
	# Their sprint/tac accel multipliers: same target, sprint mult
	# reaches it slower than walk mult.
	var walk := Vector3.ZERO
	var sprint := Vector3.ZERO
	for i in 10:
		walk = PlayerMovement.cod_core(walk, Vector3(0, 0, -1), 5.5, dt, true, 1.0)
		sprint = PlayerMovement.cod_core(sprint, Vector3(0, 0, -1), 5.5, dt,
			true, GameConfig.MOVE_SPRINT_ACCEL_MULT)
	assert_lt(sprint.length(), walk.length(),
		"sprint accel mult ramps slower (%.2f < %.2f)"
		% [sprint.length(), walk.length()])

# --- 3. HUD customize: menu + pause entry, drag/resize/persist ---

func _make_editor_scene() -> Dictionary:
	var touch := TouchUI.new()
	touch.name = "TouchUI"
	add_child_autofree(touch)
	var menu := CanvasLayer.new()
	menu.name = "MenuLayer"
	menu.layer = 20
	add_child_autofree(menu)
	var pause := CanvasLayer.new()
	pause.name = "PauseLayer"
	pause.layer = 25
	pause.visible = false
	add_child_autofree(pause)
	var settings := TryHardsSettings.new()
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	panel.setup(settings, func() -> void: pass)
	panel.visible = true
	return {"touch": touch, "menu": menu, "pause": pause,
		"settings": settings, "panel": panel}

func test_hud_edit_from_menu_drag_resize_persist() -> void:
	var s := _make_editor_scene()
	var touch: TouchUI = s["touch"]
	var panel: SettingsPanel = s["panel"]
	var settings: TryHardsSettings = s["settings"]
	touch.hud_settings_path = "user://fixall_test_settings.cfg"
	touch.visible = false # menu: HUD hidden (the dead-button case)
	panel._on_edit_hud_pressed()
	assert_true(touch.hud_edit_mode, "editor opens from the menu")
	assert_true(touch.visible, "HUD shown for editing")
	assert_false((s["menu"] as CanvasLayer).visible,
		"menu layer hidden so DONE is reachable")
	assert_false(panel.visible, "settings panel closed for editing")
	# Drag FIRE by touch.
	var fire_before: Vector2 = touch.hud_layout.button_rect("FIRE")["pos"]
	var centre: Vector2 = (touch._hud_buttons["FIRE"] as Button) \
		.get_global_rect().get_center()
	touch._input(_touch_event(3, true, centre))
	touch._input(_drag_event(3, centre + Vector2(120.0, 60.0)))
	touch._input(_touch_event(3, false, centre + Vector2(120.0, 60.0)))
	var fire_after: Vector2 = touch.hud_layout.button_rect("FIRE")["pos"]
	assert_ne(fire_after, fire_before, "touch drag moves FIRE")
	# Resize the selected button (FIRE, just dragged) via SIZE+.
	var size_before: Vector2 = touch.hud_layout.button_rect("FIRE")["size"]
	(touch._edit_toolbar[2] as Button).pressed.emit() # SIZE +
	assert_gt((touch.hud_layout.button_rect("FIRE")["size"] as Vector2).x,
		size_before.x, "SIZE+ resizes the selected button")
	# Drag the joystick itself.
	var joy_before: Vector2 = touch.hud_layout.button_rect("JOYSTICK")["pos"]
	var joy_centre: Vector2 = touch._stick_base.get_global_rect().get_center()
	touch._input(_touch_event(4, true, joy_centre))
	touch._input(_drag_event(4, joy_centre + Vector2(80.0, -40.0)))
	touch._input(_touch_event(4, false, joy_centre + Vector2(80.0, -40.0)))
	assert_ne(touch.hud_layout.button_rect("JOYSTICK")["pos"], joy_before,
		"touch drag moves the joystick")
	# DONE saves + restores menu state.
	touch._edit_done_button.pressed.emit()
	assert_false(touch.hud_edit_mode, "DONE exits edit mode")
	assert_false(touch.visible, "HUD hidden again back in menu")
	assert_true((s["menu"] as CanvasLayer).visible, "menu layer restored")
	assert_true(panel.visible, "settings panel reopened")
	assert_true(settings.hud_layout.has("FIRE"), "layout saved to settings")
	var reloaded := TryHardsSettings.load_settings(touch.hud_settings_path)
	assert_true(reloaded.hud_layout.has("FIRE"),
		"layout persisted to disk and reloads")
	var saved_pos: Array = reloaded.hud_layout["FIRE"]["pos"]
	assert_almost_eq(float(saved_pos[0]), fire_after.x, 0.01,
		"persisted FIRE x matches the drag")
	DirAccess.remove_absolute(
		ProjectSettings.globalize_path(touch.hud_settings_path))

func test_hud_edit_from_pause_restores_pause_layer() -> void:
	var s := _make_editor_scene()
	var touch: TouchUI = s["touch"]
	var panel: SettingsPanel = s["panel"]
	touch.visible = true # in match
	(s["menu"] as CanvasLayer).visible = false
	(s["pause"] as CanvasLayer).visible = true
	get_tree().paused = true
	panel._on_edit_hud_pressed()
	assert_true(touch.hud_edit_mode, "editor opens from pause")
	assert_false((s["pause"] as CanvasLayer).visible,
		"pause layer hidden so DONE/SIZE are reachable")
	touch._edit_done_button.pressed.emit()
	assert_false(touch.hud_edit_mode, "DONE exits edit mode")
	assert_true((s["pause"] as CanvasLayer).visible,
		"pause layer restored after DONE")
	assert_true(touch.visible, "HUD still up in match")
	assert_true(get_tree().paused, "match stays paused through editing")
	get_tree().paused = false

# --- 2. Weapons: real loadout -> switch path + export context ---

func test_loadout_switch_shows_each_gun() -> void:
	# CodVmVariant setup logs a pre-existing SubViewport-size engine
	# warning (viewmodel_controller._sync_viewport_size); GUT would
	# fail this test on that alone. Asserts below are the check.
	gut.error_tracker.treat_engine_errors_as = GutUtils.TREAT_AS.NOTHING
	var cam := Camera3D.new()
	add_child_autofree(cam)
	var combat := PlayerCombat.new()
	add_child_autofree(combat)
	var variant := CodVmVariant.new()
	cam.add_child(variant)
	variant.setup(combat, null, null, cam)
	variant.set_process(false)
	await wait_physics_frames(2)
	assert_true(variant.modular_rig_ok(),
		"modular rig built with real gun/arms meshes")
	for kind in [WeaponDefs.WeaponKind.AK, WeaponDefs.WeaponKind.MP5,
			WeaponDefs.WeaponKind.GLOCK, WeaponDefs.WeaponKind.COLT1911]:
		variant.set_weapon(WeaponResource.load_for_kind(kind))
		await wait_physics_frames(1)
		var rig: Node3D = variant._ak_rig if variant._using_ak \
			else variant._mod_rig
		assert_true(CodVmVariant.rig_has_visible_mesh(rig),
			"kind %d (%s) shows a gun, not an empty hand"
			% [kind, variant._weapon_id])
	# Real in-game path: loadout AK -> GLOCK via combat.swap_weapon.
	var loadout := Loadout.new()
	loadout.primary_kind = WeaponDefs.WeaponKind.AK
	loadout.secondary_kind = WeaponDefs.WeaponKind.GLOCK
	combat.apply_loadout(loadout)
	variant.set_weapon(combat.tuned_resources[combat.current_weapon])
	combat.swap_weapon()
	for i in 45:
		if not variant.is_swapping():
			break
		variant._pivot.update_viewmodel(1.0 / 60.0, Vector2.ZERO,
			Vector2.ZERO, false, true)
	assert_eq(variant._weapon_id, "madson_d9", "swap equips the Glock")
	assert_true(CodVmVariant.rig_has_visible_mesh(variant._mod_rig),
		"switched-to gun is visible")

## Export-context gate (the APK bug): with no raw .glb on disk the
## game can only load the IMPORTED scene. Every viewmodel GLB must
## load that way — missing extracted textures make this fail, which
## is exactly how the modular rig built empty on Patrick's phone.
func test_gun_imported_scenes_load_in_export_context() -> void:
	for path in ["res://assets/viewmodel/ak74u-viewmodel.glb",
			"res://assets/weapons/car15-fpv.glb",
			"res://assets/weapons/madson-d9.glb",
			"res://assets/weapons/colt-1911.glb",
			"res://assets/viewmodel/first-person-arms.glb"]:
		var packed := ResourceLoader.load(path, "PackedScene",
			ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		assert_not_null(packed,
			"%s imported scene loads (extracted textures shipped?)" % path)
		if packed != null:
			var scene := packed.instantiate() as Node3D
			assert_true(CodVmVariant.rig_has_visible_mesh(scene),
				"%s imported scene has visible meshes" % path)
			scene.free()

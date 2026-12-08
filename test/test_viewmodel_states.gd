## Viewmodel state tests — Stream D (BUILD 11).
## Covers the 7 clean-room weapon states (idle / fire / reload /
## reload_full / melee / hide / take), the muzzle smoke pool,
## hold-breath while ADS, the Cinevva rig arms, and the three
## procedural-first moves: tac-raise, slide-cant, snappy ADS.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gtest=res://test/test_viewmodel_states.gd \
##     -gjunit_xml_file=res://test/junit-viewmodel-states.xml -gexit
extends GutTest

const STEP := 1.0 / 60.0

var _camera: Camera3D
var _vm: TryHardsViewmodel
var _movement: PlayerMovement


func _make_viewmodel() -> TryHardsViewmodel:
	_camera = Camera3D.new()
	_camera.fov = 80.0
	add_child_autofree(_camera)
	var vm := TryHardsViewmodel.new()
	_camera.add_child(vm)
	vm.setup(null, null, FeelPreset.new(), _camera)
	# Let the spawn draw animation finish so the hip pose is the baseline.
	_step(vm, 40)
	return vm


func _make_viewmodel_with_movement() -> TryHardsViewmodel:
	_camera = Camera3D.new()
	_camera.fov = 80.0
	add_child_autofree(_camera)
	_movement = PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	_movement.add_child(shape)
	add_child_autofree(_movement)
	var vm := TryHardsViewmodel.new()
	_camera.add_child(vm)
	vm.setup(null, _movement, FeelPreset.new(), _camera)
	_step(vm, 40)
	return vm


func _step(vm: TryHardsViewmodel, frames: int) -> void:
	for i in range(frames):
		vm._process(STEP)


func before_each() -> void:
	_vm = _make_viewmodel()


func after_each() -> void:
	_vm = null
	_camera = null
	_movement = null


# --- Melee: the gun sweeps across and dips, then returns ---

func test_melee_swings_gun_and_returns() -> void:
	_vm.play_melee(0.6)
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.MELEE, "melee sets the state")
	assert_true(_vm.is_melee_anim(), "melee starts the animation")
	_step(_vm, 18) # ~0.3 s in: mid-swing
	# Round 3 Stream D: the sweep reads against the HIP_YAW rest pose
	# (0.44 rad), so assert it swung 0.2 across from rest, not below
	# an absolute -0.2 — the -0.60 swing from the 0.44 rest lands at
	# -0.16, which is a full sweep but not below the old absolute bound.
	assert_true(_vm._gun_root.rotation.y < TryHardsViewmodel.HIP_YAW - 0.2,
		"mid-melee the gun has swept across (yaw)")
	# Round 3 Stream D: the dip reads against the HIP_PITCH rest pose
	# (0.24 rad), so assert it dips 0.2 below rest, not below an
	# absolute -0.1 — the old absolute bound has 0.01 margin at the
	# new rest pitch.
	assert_true(_vm._gun_root.rotation.x < TryHardsViewmodel.HIP_PITCH - 0.2,
		"mid-melee the gun has dipped (pitch)")
	_step(_vm, 30) # past 0.6 s total
	assert_false(_vm.is_melee_anim(), "the melee animation ends on time")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.IDLE, "melee returns to idle")
	# BUILD 13 Stream V: the rest yaw is HIP_YAW (0.29 rad — the barrel
	# points through the crosshair), not 0; the melee swing returns to
	# the hip yaw, not to a dead-centre yaw.
	assert_almost_eq(_vm._gun_root.rotation.y, TryHardsViewmodel.HIP_YAW, 0.05,
		"the gun comes back to the hip yaw")
	# Round 3 Stream D: the rest pitch is HIP_PITCH (0.24 rad — the
	# barrel line sits on the crosshair), not level 0.
	assert_almost_eq(_vm._gun_root.rotation.x, TryHardsViewmodel.HIP_PITCH, 0.05,
		"the gun comes back to the hip pitch")


# --- Hide / take: the gun sinks below the frame and rises back ---

func test_hide_sinks_gun_and_take_restores() -> void:
	_vm.play_hide()
	assert_true(_vm.is_hidden(), "hide marks the weapon hidden")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.HIDE, "hide sets the state")
	_step(_vm, 30)
	assert_true(_vm._gun_root.position.y < TryHardsViewmodel.HIP_POS.y - 0.3,
		"hidden, the gun has sunk well below the hip position")
	_vm.play_take(0.5)
	assert_false(_vm.is_hidden(), "take clears the hidden flag")
	_step(_vm, 40)
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.IDLE, "take finishes back at idle")
	assert_almost_eq(_vm._gun_root.position.y, TryHardsViewmodel.HIP_POS.y, 0.01,
		"the gun settles back at the hip position")


# --- Full reload: longer than tactical, ends with a rack ---

func test_reload_full_longer_and_racks() -> void:
	_vm.play_reload_full() # AK default: 2.3 + 0.6 = 2.9 s
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.RELOAD_FULL, "full reload sets the state")
	assert_true(_vm.is_reload_full_anim(), "full reload starts the animation")
	_step(_vm, 144) # 2.4 s in: a tactical reload (2.3 s) would be done
	assert_true(_vm.is_reload_full_anim(), "full reload is still going past the tactical reload time")
	assert_true(_vm._gun_root.position.y < TryHardsViewmodel.HIP_POS.y - 0.03,
		"late in the full reload the gun is still dipped")
	_step(_vm, 12) # ~2.6 s in: rack phase (last 22%)
	assert_true(_vm._gun_root.rotation.x > 0.15,
		"the rack phase pitches the gun up (charging handle)")
	_step(_vm, 30) # past 2.9 s total
	assert_false(_vm.is_reload_full_anim(), "the full reload ends on time")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.IDLE, "full reload returns to idle")
	assert_almost_eq(_vm._gun_root.position.y, TryHardsViewmodel.HIP_POS.y, 0.01,
		"the gun comes back up to the hip position")


# --- Fire: transient state + muzzle smoke that fades ---

func test_fire_state_transient_and_smoke() -> void:
	_vm.fire()
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.FIRE, "fire sets the state")
	var any_smoke := false
	for item in _vm._smoke_pool:
		any_smoke = any_smoke or bool(item["active"])
	assert_true(any_smoke, "firing spawns muzzle smoke")
	_step(_vm, 12) # 0.2 s later
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.IDLE,
		"fire is transient and returns to idle quickly")
	_step(_vm, 60) # 1.2 s total: smoke life is 0.7 s
	var any_left := false
	for item in _vm._smoke_pool:
		any_left = any_left or bool(item["active"])
	assert_false(any_left, "the muzzle smoke has faded out")


# --- Snappy ADS: spring overshoots, then settles fast ---

func test_ads_spring_overshoots_and_settles() -> void:
	_vm.set_ads(true)
	var max_blend := 0.0
	var frames_to_90 := -1
	for i in range(30):
		_vm._process(STEP)
		max_blend = maxf(max_blend, _vm._ads_blend)
		if frames_to_90 < 0 and _vm._ads_blend >= 0.9:
			frames_to_90 = i + 1
	assert_true(max_blend > 1.0, "the ADS spring overshoots past full blend (settle read)")
	assert_true(frames_to_90 > 0 and frames_to_90 <= 12,
		"ADS reaches 90% within 12 frames (snappy, not a slow lerp)")
	assert_almost_eq(_vm._ads_blend, 1.0, 0.02, "ADS settles at full blend")
	assert_almost_eq(_camera.fov, 60.0, 1.0, "ADS narrows the FOV to 60")
	_vm.set_ads(false)
	_step(_vm, 30)
	assert_almost_eq(_vm._ads_blend, 0.0, 0.02, "leaving ADS settles back to zero blend")
	assert_almost_eq(_camera.fov, 80.0, 1.0, "hip FOV returns to 80")


# --- ADS spring at probe/hitch step size (dt 0.05): must settle,
# not limit-cycle against the blend clamp (regression: the stiff ADS
# spring oscillated forever at 20 fps steps before substepping) ---

func test_ads_spring_settles_at_large_step() -> void:
	_vm.set_ads(true)
	for i in range(30): # 1.5 s at dt 0.05
		_vm._process(0.05)
	assert_almost_eq(_vm._ads_blend, 1.0, 0.02, "ADS settles at full blend even at dt 0.05")
	for i in range(10):
		_vm._process(0.05)
		assert_true(_vm._ads_blend > 0.95 and _vm._ads_blend < 1.07,
			"ADS stays settled (no limit cycle) at dt 0.05")
	_vm.set_ads(false)
	for i in range(30):
		_vm._process(0.05)
	assert_almost_eq(_vm._ads_blend, 0.0, 0.02, "leaving ADS settles back at dt 0.05")


# --- SubViewport owns its world: the viewmodel viewport must NOT
# share the main World3D, or the main scene (walls, floor) renders
# into the viewmodel texture and occludes the gun (regression:
# the probe's no-clip wall hid the receiver/mag/grip entirely).
func test_subviewport_owns_its_world() -> void:
	var vm := TryHardsViewmodel.new()
	vm.render_mode = TryHardsViewmodel.RenderMode.SUBVIEWPORT
	_camera.add_child(vm)
	vm.setup(null, null, FeelPreset.new(), _camera)
	assert_not_null(vm._viewport, "subviewport exists in SUBVIEWPORT mode")
	assert_true(vm._viewport.own_world_3d,
		"viewmodel viewport must own its world (no shared-world occlusion)")
	assert_not_null(vm._viewport.find_child("ViewmodelKey", true, false),
		"viewport world has its own key light")
	vm.queue_free()


# --- Arms ON by default (Stream A): the two-bone IK rework replaced
# the BUILD 11 hold-off — the head bone is collapsed, the left
# shoulder is shifted into reach, and both hands are IK-pinned to
# the gun, so the arms ship visible.
func test_arms_enabled_by_default() -> void:
	assert_true(_vm.arms_enabled, "arms ship enabled after the Stream A IK rework")
	assert_not_null(_vm._arms, "arms node built")
	assert_true(_vm._arms.visible, "arms node visible by default")
	_vm.set_arms_enabled(false)
	assert_false(_vm._arms.visible, "set_arms_enabled(false) hides them again")
	_vm.set_arms_enabled(true)
	assert_true(_vm._arms.visible, "set_arms_enabled(true) shows them again")


# --- Tac-raise: tac sprint springs the gun to its raised carry ---

func test_tac_raise_springs_gun_up() -> void:
	_vm = _make_viewmodel_with_movement()
	_movement.is_tac_sprinting = true
	_step(_vm, 30) # 0.5 s in: spring has largely settled
	assert_true(_vm._tac_blend > 0.8, "tac sprint drives the raise blend up")
	# Round 3 Stream D: the tac pitch is the TOTAL (HIP_PITCH +
	# TAC_RAISE_PITCH = 0.24 - 0.09 = 0.15 rad) — the carry is
	# flatter than the hip pose so the visual diagonal lands ~45 deg.
	assert_true(_vm._gun_root.rotation.x > (TryHardsViewmodel.HIP_PITCH + TryHardsViewmodel.TAC_RAISE_PITCH) * 0.8,
		"the gun carries at the total tac pitch in the tac sprint (0.15 rad target, round 3 Stream D)")
	_movement.is_tac_sprinting = false
	_step(_vm, 60)
	assert_true(_vm._tac_blend < 0.1, "leaving tac sprint drops the raise blend")
	assert_almost_eq(_vm._gun_root.rotation.x, TryHardsViewmodel.HIP_PITCH, 0.05,
		"the gun returns to the hip pitch")


# --- Slide-cant: sliding rolls the gun sideways ---

func test_slide_cant_rolls_gun() -> void:
	_vm = _make_viewmodel_with_movement()
	_movement.current_pose = PlayerMovement.Pose.SLIDE
	_step(_vm, 30)
	assert_true(_vm._cant_blend > 0.8, "sliding drives the cant blend up")
	assert_true(_vm._gun_root.rotation.z < -0.3,
		"the gun is canted sideways while sliding (-0.50 rad target)")
	_movement.current_pose = PlayerMovement.Pose.STAND
	_step(_vm, 60)
	assert_true(_vm._cant_blend < 0.1, "ending the slide drops the cant blend")
	assert_almost_eq(_vm._gun_root.rotation.z, 0.0, 0.05, "the gun returns to level roll")


# --- Hold-breath: sway damps hard, meter drains and releases ---

func test_hold_breath_damps_sway_and_drains() -> void:
	_vm.set_ads(true)
	_step(_vm, 30)
	_vm.set_hold_breath(true)
	assert_true(_vm.is_holding_breath(), "hold-breath engages while ADS")
	_step(_vm, 120) # 2 s held: half the 4 s meter
	assert_almost_eq(_vm.breath_level(), 0.5, 0.1, "the breath meter drains over 4 s")
	assert_true(_vm.is_holding_breath(), "still holding at half breath")
	_step(_vm, 120) # 2 s more: 4 s total, the meter is empty
	assert_false(_vm.is_holding_breath(), "empty breath releases automatically")
	assert_true(_vm.breath_level() < 0.02, "the breath meter empties")
	_step(_vm, 60) # 1 s of recovery: refills at 2x (half the meter)
	assert_almost_eq(_vm.breath_level(), 0.5, 0.1, "the breath meter refills after release")


func test_hold_breath_damps_sway_vs_no_hold() -> void:
	# Drive a fixed look velocity into the sway for 30 frames, once
	# without hold and once with, and compare the settled sway.
	_vm.set_ads(true)
	_step(_vm, 30)
	var no_hold := _sway_after_look(_vm, false)
	var vm2 := _make_viewmodel()
	vm2.set_ads(true)
	_step(vm2, 30)
	var held := _sway_after_look(vm2, true)
	assert_true(held < no_hold * 0.5, "holding breath damps sway to well under half")


func _sway_after_look(vm: TryHardsViewmodel, hold: bool) -> float:
	if hold:
		vm.set_hold_breath(true)
	for i in range(30):
		vm._look_vel = Vector2(2.0, 0.0)
		vm._process(STEP)
	return absf(vm._sway_rot.y)


# --- Arms: the Cinevva 72-joint rig, hands on the gun ---

func test_arms_use_cinevva_rig() -> void:
	assert_not_null(_vm._arms, "the viewmodel builds its arms")
	assert_not_null(_vm._arms.skeleton, "the arms have the rig skeleton")
	assert_eq(_vm._arms.skeleton.get_bone_count(), 72, "the arms rig is the 72-joint Cinevva rig")
	assert_true(_vm._arms.skeleton.find_bone("mixamorig_RightHand") >= 0, "right hand bone exists")
	assert_true(_vm._arms.skeleton.find_bone("mixamorig_LeftHand") >= 0, "left hand bone exists")
	assert_not_null(_vm._arms.player, "the arms have the rig AnimationPlayer")
	assert_true(_vm._arms.player.has_animation("weapon/ads_idle"), "the rifle aim clip exists")
	assert_true(_vm._arms.play_aim(), "the aim pose freezes")
	assert_true(_vm._arms.is_rifle, "the AK uses the rifle clip set")


func test_arms_follow_weapon_kind() -> void:
	var glock := load("res://resources/weapons/glock.tres") as WeaponResource
	_vm.set_weapon(glock)
	assert_false(_vm._arms.is_rifle, "the Glock switches the arms to the pistol clip set")
	assert_true(_vm._arms.player.has_animation("Pistol Aim Neutral"), "the pistol aim clip exists")
	var ak := load("res://resources/weapons/ak47.tres") as WeaponResource
	_vm.set_weapon(ak)
	assert_true(_vm._arms.is_rifle, "switching back restores the rifle clip set")


# --- State dispatch: all seven states by enum, no fakes ---

func test_play_state_dispatches_all_seven() -> void:
	assert_true(_vm.play_state(TryHardsViewmodel.WeaponState.IDLE), "IDLE dispatches")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.IDLE, "IDLE sets the state")
	assert_true(_vm.play_state(TryHardsViewmodel.WeaponState.FIRE), "FIRE dispatches")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.FIRE, "FIRE sets the state")
	assert_true(_vm.play_state(TryHardsViewmodel.WeaponState.RELOAD), "RELOAD dispatches")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.RELOAD, "RELOAD sets the state")
	assert_true(_vm.play_state(TryHardsViewmodel.WeaponState.RELOAD_FULL), "RELOAD_FULL dispatches")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.RELOAD_FULL, "RELOAD_FULL sets the state")
	assert_true(_vm.play_state(TryHardsViewmodel.WeaponState.MELEE), "MELEE dispatches")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.MELEE, "MELEE sets the state")
	assert_true(_vm.play_state(TryHardsViewmodel.WeaponState.HIDE), "HIDE dispatches")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.HIDE, "HIDE sets the state")
	assert_true(_vm.is_hidden(), "HIDE hides the weapon")
	assert_true(_vm.play_state(TryHardsViewmodel.WeaponState.TAKE), "TAKE dispatches")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.TAKE, "TAKE sets the state")
	assert_false(_vm.is_hidden(), "TAKE unhides the weapon")
	assert_false(_vm.play_state(99), "an unknown state id is rejected")

extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Animation interruption audit (2026-12-15): reload / inspect /
## melee / swap / fire transitions must never leave a stuck blend.
## Combat §3: reload is interrupted only by swap or tac-sprint
## cancel (death too); melee and grenade do not interrupt it.
## §4: fire cancels inspect. Matrix: docs/locomotion-coverage.md.

const STEP := 1.0 / 60.0

# --- Body (CharacterAnimation OneShots) ---

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	return anim

func test_body_cancel_reload_releases_hold() -> void:
	var anim := _make_anim()
	anim.play_reload(true, 2.0)
	assert_true(anim.is_reloading_anim(), "reload hold runs")
	anim.cancel_reload()
	assert_false(anim.is_reloading_anim(), "cancel_reload releases the hold at once")

func test_body_swap_interrupts_reload() -> void:
	var anim := _make_anim()
	anim.play_reload(true, 2.0)
	anim.play_swap()
	assert_false(anim.is_reloading_anim(), "swap draw cancels the body reload")
	assert_true(anim.is_drawing(), "draw owns the arms after swap")

func test_body_death_interrupts_reload() -> void:
	var anim := _make_anim()
	anim.play_reload(false, 2.0)
	anim.play_death()
	assert_false(anim.is_reloading_anim(), "no reload OneShot survives into respawn")

func test_body_knife_does_not_interrupt_reload() -> void:
	var anim := _make_anim()
	anim.play_reload(true, 0.5)
	anim.play_knife()
	assert_true(anim.is_reloading_anim(), "knife masks reload, does not cancel it (§3)")
	for i in range(60):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		await get_tree().physics_frame
	assert_false(anim.is_reloading_anim(), "reload hold expires on schedule after knife")

func test_body_fire_and_reload_do_not_stick() -> void:
	var anim := _make_anim()
	anim.play_fire()
	anim.play_reload(true, 0.3)
	anim.play_fire() # fire during reload: OneShot chain, no latch
	for i in range(60):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		await get_tree().physics_frame
	assert_false(anim.is_reloading_anim(), "reload expires; nothing stuck")

# --- Viewmodel state machine ---

var _camera: Camera3D
var _vm: TryHardsViewmodel

func _make_vm() -> TryHardsViewmodel:
	_camera = Camera3D.new()
	_camera.fov = 80.0
	add_child_autofree(_camera)
	var vm := TryHardsViewmodel.new()
	_camera.add_child(vm)
	vm.setup(null, null, FeelPreset.new(), _camera)
	_step(vm, 40) # spawn draw finishes
	return vm

func _step(vm: TryHardsViewmodel, frames: int) -> void:
	for i in range(frames):
		vm._process(STEP)

func before_each() -> void:
	_vm = _make_vm()

func after_each() -> void:
	_vm = null
	_camera = null

func test_vm_cancel_reload_clears_flags_state_and_clip() -> void:
	_vm.play_reload(2.0)
	assert_true(_vm.is_reloading_anim(), "reload running")
	_vm.cancel_reload()
	assert_false(_vm.is_reloading_anim(), "cancel clears reload flag")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.IDLE, "state back to idle")
	assert_ne(_vm._bs_rig.current_clip(), "reload", "arms clip handed back, not left reloading")

func test_vm_cancel_reload_full() -> void:
	_vm.play_reload_full(2.9)
	assert_true(_vm.is_reload_full_anim(), "full reload running")
	_vm.cancel_reload()
	assert_false(_vm.is_reload_full_anim(), "cancel clears full reload")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.IDLE, "state back to idle")

func test_vm_melee_during_reload_keeps_reload() -> void:
	_vm.play_reload(2.0)
	_step(_vm, 30) # 0.5 s in
	_vm.play_melee(0.6)
	assert_true(_vm.is_melee_anim(), "melee swings")
	assert_true(_vm.is_reloading_anim(), "reload keeps running under melee (§3)")
	_step(_vm, 40) # melee over, reload at ~1.17 s
	assert_false(_vm.is_melee_anim(), "melee ends")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.RELOAD, "state returns to reload, not idle")
	_step(_vm, 60) # past 2.0 s total reload
	assert_false(_vm.is_reloading_anim(), "reload ends on its original schedule")

func test_vm_inspect_cancelled_by_melee_reloadfull_hide_fire() -> void:
	assert_gt(_vm.play_inspect(), 0.0, "inspect clip exists on default weapon")
	_vm.play_melee(0.6)
	assert_false(_vm.is_inspecting(), "melee cancels inspect")
	_step(_vm, 40)
	assert_gt(_vm.play_inspect(), 0.0, "inspect again")
	_vm.play_reload_full(2.9)
	assert_false(_vm.is_inspecting(), "full reload cancels inspect")
	_vm.cancel_reload()
	assert_gt(_vm.play_inspect(), 0.0, "inspect again")
	_vm.play_hide()
	assert_false(_vm.is_inspecting(), "hide cancels inspect")
	_vm.play_take(0.5)
	_step(_vm, 40)
	assert_gt(_vm.play_inspect(), 0.0, "inspect again")
	_vm.fire()
	assert_false(_vm.is_inspecting(), "fire cancels inspect (§4)")

func test_vm_swap_during_reload_and_inspect() -> void:
	_vm.play_reload(2.0)
	_vm.play_draw(0.6, true)
	assert_false(_vm.is_reloading_anim(), "swap draw clears reload")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.TAKE, "draw owns the gun")
	_step(_vm, 40)
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.IDLE, "draw settles to idle")

func test_vm_fire_during_reload_does_not_clobber_state() -> void:
	_vm.play_reload(2.0)
	_vm.fire()
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.RELOAD, "fire does not strand state at idle")
	_step(_vm, 130)
	assert_false(_vm.is_reloading_anim(), "reload still ends on time")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.IDLE, "idle after reload")

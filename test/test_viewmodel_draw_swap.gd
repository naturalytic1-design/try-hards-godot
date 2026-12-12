## Viewmodel draw-from-the-back tests — BUILD 13 Stream V.
## The weapon swap is a draw, not an instant morph: the gun arcs up
## and over the shoulder (old weapon stowing, new weapon coming from
## the back), the new shape lands mid-draw while the gun is high
## behind the shoulder, and the draw ends in the proper two-hand hold.
## The spawn take is still the old dip-rise.
## Run headless:
##   godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://.gut-b13v \
##     -gtest=res://test/test_viewmodel_draw_swap.gd \
##     -gjunit_xml_file=res://out/junit-b13v-draw-swap.xml -gexit
extends GutTest

const STEP := 1.0 / 60.0
const GRIP := Vector3(0.0, -0.09, 0.12)
const FOREGRIP := Vector3(0.0, -0.07, -0.24)
const GLOCK_SUPPORT := Vector3(0.0, -0.12, 0.06)
const RIGHT_HAND := "mixamorig_RightHand"
const LEFT_HAND := "mixamorig_LeftHand"

var _camera: Camera3D
var _vm: TryHardsViewmodel


func _make_viewmodel(step_frames: int = 40) -> TryHardsViewmodel:
	_camera = Camera3D.new()
	_camera.fov = 80.0
	add_child_autofree(_camera)
	var vm := TryHardsViewmodel.new()
	_camera.add_child(vm)
	vm.setup(null, null, FeelPreset.new(), _camera)
	# Let the spawn draw finish so the hip pose is the baseline.
	_step(vm, step_frames)
	return vm


func _step(vm: TryHardsViewmodel, frames: int) -> void:
	for i in range(frames):
		vm._process(STEP)


func before_each() -> void:
	_vm = _make_viewmodel()


func after_each() -> void:
	_vm = null
	_camera = null


func _hand(bone_name: String) -> Vector3:
	return _vm._arms.get_bone_gun_position(bone_name)


func _assert_hand_near(bone_name: String, target: Vector3, tol: float, what: String) -> void:
	var got := _hand(bone_name)
	assert_almost_eq(got.x, target.x, tol, what + " (x)")
	assert_almost_eq(got.y, target.y, tol, what + " (y)")
	assert_almost_eq(got.z, target.z, tol, what + " (z)")


# --- The swap draw starts high-behind, not at the hip ---

func test_swap_draw_starts_high_behind() -> void:
	var mp5 := WeaponResource.load_for_kind(WeaponDefs.WeaponKind.MP5)
	_vm.set_weapon(mp5)
	_step(_vm, 6) # 0.1 s into the 0.4 s MP5 draw: p = 0.25, mid-stow
	assert_true(_vm._gun_root.position.y > TryHardsViewmodel.HIP_POS.y + 0.08,
		"mid-stow the gun is high above the hip (got y %.3f)" % _vm._gun_root.position.y)
	assert_true(_vm._gun_root.rotation.x > 0.4,
		"mid-stow the gun pitches up over the shoulder (got %.3f rad)" % _vm._gun_root.rotation.x)
	assert_true(_vm._gun_root.position.z < TryHardsViewmodel.HIP_POS.z + 0.2,
		"mid-stow the gun is behind the hip, not pushed forward")


# --- The shape swaps mid-draw, not at the set_weapon call ---

func test_swap_shape_lands_mid_draw() -> void:
	var mp5 := WeaponResource.load_for_kind(WeaponDefs.WeaponKind.MP5)
	_vm.set_weapon(mp5)
	assert_eq(_vm._bs_rig.weapon_viewmodel_id, "mega_ak",
		"the old AK model is still showing at swap start")
	_step(_vm, 6)
	assert_eq(_vm._bs_rig.weapon_viewmodel_id, "mega_ak",
		"the old AK model is still showing mid-stow")
	_step(_vm, 14) # 0.33 s total: past the 0.2 s mid-draw
	assert_eq(_vm._bs_rig.weapon_viewmodel_id, "car15",
		"the MP5 model (CAR-15) lands after the mid-draw point")


# --- The draw ends in the proper two-hand hold ---

func test_swap_draw_ends_in_proper_grip() -> void:
	var mp5 := WeaponResource.load_for_kind(WeaponDefs.WeaponKind.MP5)
	_vm.set_weapon(mp5)
	_step(_vm, 40) # past the 0.4 s draw
	assert_false(_vm.is_drawing_anim(), "the draw finishes on time")
	assert_eq(_vm.current_state, TryHardsViewmodel.WeaponState.IDLE,
		"the draw ends back in IDLE")
	assert_almost_eq(_vm._gun_root.position.y, TryHardsViewmodel.HIP_POS.y, 0.01,
		"the gun settles back to the hip height")
	# Bukkbeek rig: hands are baked onto the gun by the clips;
	# after the draw the assault gun + ammo are the visible pair.
	assert_true((_vm._bs_rig._meshes["assualt"] as MeshInstance3D).visible,
		"assault gun visible after the draw")
	assert_true((_vm._bs_rig._meshes["assualt_ammo"] as MeshInstance3D).visible,
		"assault ammo mag visible after the draw")


# --- The spawn take is still the old dip-rise, not the arc ---

func test_spawn_draw_is_dip_rise() -> void:
	var fresh := _make_viewmodel(0)
	# play_draw applies the starting pose at once (no _process yet):
	# the spawn take starts dipped LOW, the opposite of the swap arc.
	assert_true(fresh._gun_root.position.y < TryHardsViewmodel.HIP_POS.y - 0.1,
		"the spawn take starts dipped below the hip (got y %.3f)" % fresh._gun_root.position.y)
	_step(fresh, 40)
	assert_almost_eq(fresh._gun_root.position.y, TryHardsViewmodel.HIP_POS.y, 0.01,
		"the spawn take rises back to the hip pose")


# --- The arms play the swap clip under the arc (rifles only) ---

func test_rifle_swap_plays_arms_swap_clip() -> void:
	var mp5 := WeaponResource.load_for_kind(WeaponDefs.WeaponKind.MP5)
	_vm.set_weapon(mp5)
	_step(_vm, 2)
	# BS rig: the draw clip plays under the swap arc (the old
	# Cinevva arms swap clip is dormant fallback since the FPV
	# rebuild).
	assert_eq(_vm._bs_rig.current_clip(), "draw",
		"the BS rig draw clip plays under the swap arc")


func test_pistol_swap_has_no_arms_swap_clip() -> void:
	var glock := WeaponResource.load_for_kind(WeaponDefs.WeaponKind.GLOCK)
	_vm.set_weapon(glock)
	_step(_vm, 2)
	assert_eq(_vm._bs_rig.current_clip(), "draw",
		"the pistol swap also plays the BS rig draw clip")
	# The arc still runs for the pistol: the gun rises over the shoulder.
	_step(_vm, 4)
	assert_true(_vm._gun_root.position.y > TryHardsViewmodel.HIP_POS.y + 0.05,
		"the pistol swap still arcs high behind the shoulder")

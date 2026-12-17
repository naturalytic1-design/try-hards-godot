## FPV mantle animations (Patrick 2026-12-17): low vault one-hand
## plant + weapon right hand; high climb plant + weapon lowered.
## Curves on ViewmodelController, progress fed from movement.
extends GutTest

func _vm() -> ViewmodelController:
	return autofree(ViewmodelController.new())

func test_low_vault_plant_and_weapon_right() -> void:
	var vm := _vm()
	vm.set_mantle(true, false, 0.5)
	assert_almost_eq(vm.mantle_left_plant(), 1.0, 0.01, "left hand planted mid-vault")
	var off := vm._mantle_offset()
	assert_gt(off[0].x, 0.04, "weapon swung right, right hand only")
	assert_lt(off[0].y, 0.0, "weapon dips slightly, still ready")
	assert_gt(absf(off[1].z), 10.0, "weapon canted through the swing")
	var pt := vm.mantle_left_plant_point()
	assert_lt(pt.x, 0.0, "plant ahead-left")
	assert_lt(pt.z, -0.3, "plant forward on the ledge")

func test_high_climb_weapon_lowered_hard() -> void:
	var vm := _vm()
	vm.set_mantle(true, true, 0.5)
	assert_almost_eq(vm.mantle_left_plant(), 1.0, 0.01, "left hand planted mid-climb")
	var off := vm._mantle_offset()
	assert_lt(off[0].y, -0.12, "weapon lowered hard for two-hand pull")
	assert_gt(off[1].x, 25.0, "muzzle pitched down out of the way")
	var pt := vm.mantle_left_plant_point()
	assert_lt(pt.z, -0.3, "plant forward on the ledge top")

func test_mantle_curves_return_to_zero() -> void:
	var vm := _vm()
	for high in [false, true]:
		vm.set_mantle(true, high, 0.0)
		assert_almost_eq(vm.mantle_left_plant(), 0.0, 0.01, "no plant at start")
		vm.set_mantle(true, high, 1.0)
		assert_almost_eq(vm.mantle_left_plant(), 0.0, 0.01, "re-gripped at end")
		var off := vm._mantle_offset()
		assert_almost_eq(off[0].length(), 0.0, 0.01, "offset zero at end")
	vm.set_mantle(false, false, 0.5)
	assert_eq(vm.mantle_left_plant(), 0.0, "inactive mantle never plants")
	assert_eq(vm._mantle_offset()[0], Vector3.ZERO, "inactive mantle no offset")

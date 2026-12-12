## Gun tests — viewmodel feel + shape (BUILD 9, Gun stream).
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
## Covers: recoil kicks the gun and recovers, ADS blends + narrows FOV,
## reload dips the gun + drops the mag and ends, weapon switching changes
## the shape, flash shows + hides, draw rises into frame, and the combat
## reload refills the mag after its duration.
extends GutTest

const STEP := 1.0 / 60.0

var _camera: Camera3D
var _vm: TryHardsViewmodel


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


func _step(vm: TryHardsViewmodel, frames: int) -> void:
	for i in range(frames):
		vm._process(STEP)


func before_each() -> void:
	_vm = _make_viewmodel()


func after_each() -> void:
	_vm = null
	_camera = null


# --- Recoil: the gun itself kicks back + pitches up, then recovers ---

func test_recoil_kicks_gun_and_recovers() -> void:
	_vm.add_recoil(Vector3(0.05, 0.02, 0.0))
	assert_almost_eq(_vm._gun_kick, 1.0, 0.001, "firing sets the gun kick to full")
	_vm._process(STEP)
	assert_true(_vm._gun_root.position.z > TryHardsViewmodel.HIP_POS.z + 0.02,
		"the gun jumps back toward the camera on the shot")
	assert_true(_vm._gun_root.rotation.x > 0.03,
		"the gun pitches up on the shot")
	_step(_vm, 60)
	assert_true(_vm._gun_kick < 0.01, "the gun kick decays to ~0 within a second")
	assert_true(_vm._recoil_current.length() < 0.01, "the camera recoil recovers too")
	assert_almost_eq(_vm._gun_root.position.z, TryHardsViewmodel.HIP_POS.z, 0.005,
		"the gun returns to its hip position")


# --- ADS: blends to centre + narrows the FOV, and back ---

func test_ads_blends_and_narrows_fov() -> void:
	_vm.set_ads(true)
	_step(_vm, 30)
	assert_true(_vm.is_ads(), "ADS blend crosses halfway after the lerp")
	assert_almost_eq(_camera.fov, 60.0, 1.0, "ADS narrows the FOV to 60")
	assert_almost_eq(_vm._gun_root.position.x, 0.0, 0.02, "ADS centres the gun")
	_vm.set_ads(false)
	_step(_vm, 30)
	assert_false(_vm.is_ads(), "leaving ADS drops the blend back")
	# Hip FOV is the feel preset's (90 today), not a hardcoded 80.
	assert_almost_eq(_camera.fov, FeelPreset.new().hip_fov, 1.0,
		"hip FOV returns to the preset hip FOV")


# --- Reload: visible motion, not just an ammo number ---

func test_reload_anim_dips_gun_and_drops_mag() -> void:
	_vm.play_reload(2.3)
	assert_true(_vm.is_reloading_anim(), "reload starts the animation")
	_step(_vm, 69) # ~1.15 s in: mid-reload
	# Bukkbeek rig (branch bukkbeek-arms): the baked reload clip
	# owns gun + mag + left hand; gun root stays at the hip pose.
	_vm.advance_smg(69.0 * STEP) # manual-stepped: drive the rig clip too
	assert_eq(_vm._bs_rig.current_clip(), "reload",
		"mid-reload the bukkbeek reload clip is playing")
	assert_eq(_vm._bs_rig.player.current_animation, "assualt_burst_reload",
		"mid-reload the AK slot plays assualt_burst_reload")
	assert_true(_vm._bs_rig.player.current_animation_position > 0.5,
		"mid-reload the baked clip has advanced")
	_step(_vm, 80) # past 2.3 s total
	_vm.advance_smg(80.0 * STEP)
	assert_false(_vm.is_reloading_anim(), "the reload animation ends on time")
	assert_almost_eq(_vm._gun_root.position.y, TryHardsViewmodel.HIP_POS.y, 0.01,
		"the gun comes back up to the hip position")
	assert_eq(_vm._bs_rig.current_clip(), "idle",
		"the rig hands back to the idle ready pose")


# --- Weapon switching: the shape follows the weapon ---

func test_weapon_switch_changes_shape() -> void:
	# Per-weapon viewmodels: each GunData gun shows its bukkbeek
	# weapon (AK = assault burst, MP5/CAR-15 slot = assault,
	# Glock/1911 = pistol). On a swap the new
	# gun lands MID-DRAW (50% of draw_secs), not at the
	# set_weapon call — step past the midpoint before asserting.
	assert_eq(_vm._bs_rig.weapon_viewmodel_id, "mega_ak",
		"starts on the AK's Mega AK viewmodel")
	var mp5 := WeaponResource.load_for_kind(WeaponDefs.WeaponKind.MP5)
	_vm.set_weapon(mp5)
	assert_eq(_vm._bs_rig.weapon_viewmodel_id, "mega_ak",
		"old AK model still showing at swap start")
	_step(_vm, 20)
	assert_eq(_vm._bs_rig.weapon_viewmodel_id, "car15",
		"MP5 shows the CAR-15 viewmodel")
	assert_true(_vm._bs_rig.hp_tip.z < -0.4,
		"assault muzzle hardpoint well forward of the camera")
	assert_almost_eq(_vm.muzzle.position.z,
		_vm._bs_rig.hardpoint_rig_pos("HP_tip").z, 0.001,
		"flash muzzle anchor follows the CAR-15 tip hardpoint")
	var glock := WeaponResource.load_for_kind(WeaponDefs.WeaponKind.GLOCK)
	_vm.set_weapon(glock)
	_step(_vm, 20)
	assert_eq(_vm._bs_rig.weapon_viewmodel_id, "madson_d9",
		"Glock shows the Madson D9 viewmodel")
	assert_true(_vm._bs_rig.hp_tip.z > -0.20,
		"pistol muzzle is far closer than a rifle's")
	var colt := WeaponResource.load_for_kind(WeaponDefs.WeaponKind.COLT1911)
	assert_not_null(colt, "1911 GunData loads")
	_vm.set_weapon(colt)
	_step(_vm, 20)
	assert_eq(_vm._bs_rig.weapon_viewmodel_id, "colt_1911",
		"1911 shows the Colt 1911 viewmodel")
	var ak := WeaponResource.load_for_kind(WeaponDefs.WeaponKind.AK)
	_vm.set_weapon(ak)
	_step(_vm, 20)
	assert_eq(_vm._bs_rig.weapon_viewmodel_id, "mega_ak",
		"switching back restores the Mega AK")
	# Exactly one gun + its ammo mag visible at a time.
	var visible_count := 0
	for node_name in _vm._bs_rig._meshes.keys():
		if (_vm._bs_rig._meshes[node_name] as MeshInstance3D).visible:
			visible_count += 1
	assert_eq(visible_count, 2, "exactly one weapon + ammo mag visible")


func test_combat_weapon_changed_swaps_viewmodel_shape() -> void:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	add_child_autofree(m)
	var c := PlayerCombat.new()
	c.movement = m
	add_child_autofree(c)
	# Re-wire the viewmodel to this combat (setup already ran with null
	# combat in _make_viewmodel).
	_vm.setup(c, null, FeelPreset.new(), _camera)
	assert_eq(_vm._bs_rig.weapon_viewmodel_id, "mega_ak",
		"starts as the AK (Mega AK viewmodel)")
	c.swap_weapon() # AK -> MP5
	assert_eq(_vm._bs_rig.weapon_viewmodel_id, "mega_ak",
		"old AK model still showing at swap start")
	_step(_vm, 20) # past the MP5 mid-draw (0.2 s): shape lands
	assert_eq(_vm._bs_rig.weapon_viewmodel_id, "car15",
		"the swap signal reshapes the viewmodel to the MP5 (CAR-15)")
	c.swap_weapon() # MP5 -> AK
	_step(_vm, 20) # past the AK mid-draw (0.25 s)
	assert_eq(_vm._bs_rig.weapon_viewmodel_id, "mega_ak",
		"swapping back restores the AK (Mega AK)")


# --- Muzzle flash: shows on the shot, hides right after ---

func test_flash_shows_and_hides() -> void:
	_vm.flash()
	var any_visible := false
	for q in _vm._flash_pool:
		any_visible = any_visible or q.visible
	assert_true(any_visible, "firing shows a muzzle flash quad")
	_vm._process(0.1)
	for q in _vm._flash_pool:
		assert_false(q.visible, "the flash hides after its visible window")
	for q in _vm._flash_core_pool:
		assert_false(q.visible, "the flash core hides too")


# --- Draw: the gun rises into frame on equip ---

func test_draw_anim_rises_into_frame() -> void:
	_vm.play_draw(0.5)
	_vm._process(STEP)
	assert_true(_vm._gun_root.position.y < TryHardsViewmodel.HIP_POS.y - 0.1,
		"the draw starts with the gun dipped low")
	_step(_vm, 40)
	assert_false(_vm.is_drawing_anim(), "the draw finishes within its duration")
	assert_almost_eq(_vm._gun_root.position.y, TryHardsViewmodel.HIP_POS.y, 0.01,
		"the gun settles at the hip position")


# --- Combat reload: the mag refills after the reload duration ---

func test_combat_reload_refills_ammo_after_duration() -> void:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	add_child_autofree(m)
	var c := PlayerCombat.new()
	c.movement = m
	add_child_autofree(c)
	c.ammo_in_mag = 0
	c.start_reload()
	assert_true(c.is_reloading, "reload starts when the mag is empty")
	for i in range(180): # 3.0 s > AK empty reload 2.9 s (GunData, Step 3)
		c._process(STEP)
	assert_false(c.is_reloading, "reload ends after its duration")
	assert_eq(c.ammo_in_mag, 30, "the mag is full again after the reload")

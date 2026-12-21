## WZ feel pass (2026-12-21): TPV rim + movement FOV ease/punch
## + per-weapon ADS FOV. Pure logic/material asserts; the rim
## look itself was probe-rendered in Compatibility (edge
## luminance 37 -> ~68 at rim 0.35, centre +5).
extends GutTest

const DT := 1.0 / 60.0

func test_tpv_rim_on_slot_material() -> void:
	var outfit := OutfitData.new()
	outfit.outfit_id = "wz_rim_test"
	outfit.slot_colors = {"torso": Color(0.38, 0.42, 0.34)}
	var mat := WorldModel._slot_material(outfit, "torso") as StandardMaterial3D
	assert_not_null(mat)
	assert_true(mat.rim_enabled, "TPV slot material rim on")
	assert_almost_eq(mat.rim, WorldModel.TPV_RIM_AMOUNT, 0.001)
	assert_almost_eq(mat.rim_tint, WorldModel.TPV_RIM_TINT, 0.001)
	assert_almost_eq(WorldModel.TPV_RIM_AMOUNT, 0.35, 0.001,
		"subtle rim, not the 0.6 probe value")

func _movement(state: int, speed: float, want_tac: bool) -> PlayerMovement:
	var m := PlayerMovement.new()
	add_child_autofree(m)
	m.state = state
	m.speed = speed
	m._want_tac = want_tac
	return m

func test_sprint_kick_eases_in_fast_and_releases_soft() -> void:
	var m := _movement(PlayerMovement.State.SPRINT, GameConfig.RUN_SPEED, false)
	for i in 15: # 0.25 s
		m._update_fov_and_roll(DT)
	assert_gt(m.fov_kick, 4.2, "93%% of +5 sprint kick by 0.25 s (was +2.0 linear)")
	assert_lt(m.fov_kick, GameConfig.FOV_KICK_SPRINT_DEG, "no overshoot")
	m.state = PlayerMovement.State.IDLE
	m.speed = 0.0
	for i in 30: # 0.5 s release
		m._update_fov_and_roll(DT)
	assert_lt(m.fov_kick, 0.3, "release settles, no snap/pop")

func test_slide_entry_punch_decays_to_sustain() -> void:
	var m := _movement(PlayerMovement.State.SLIDE, 6.0, false)
	m._fov_kick = GameConfig.FOV_KICK_SPRINT_DEG # entered from sprint
	var peak := 0.0
	for i in 57: # 0.95 s slide; age mirrors the slide branch
		m._update_fov_and_roll(DT)
		m._slide_age += DT
		peak = maxf(peak, m.fov_kick)
	assert_gt(peak, 8.3, "entry punch reads (peak %.2f)" % peak)
	assert_lt(peak, GameConfig.FOV_KICK_SLIDE_DEG, "peak under +10 cap")
	assert_between(m.fov_kick, 6.0, 6.8,
		"decays to ~+6 sustain by slide end, not sustained +10")

func test_ads_fov_per_weapon() -> void:
	var ak := GunData.load_for_kind(WeaponDefs.WeaponKind.AK)
	var mp5 := GunData.load_for_kind(WeaponDefs.WeaponKind.MP5)
	var glock := GunData.load_for_kind(WeaponDefs.WeaponKind.GLOCK)
	var colt := GunData.load_for_kind(WeaponDefs.WeaponKind.COLT1911)
	assert_almost_eq(ak.ads_fov, 52.0, 0.001, "AK narrowest (AR zoom)")
	assert_almost_eq(mp5.ads_fov, 55.0, 0.001, "MP5 keeps old fixed 55")
	assert_almost_eq(glock.ads_fov, 57.0, 0.001, "pistol widest")
	assert_almost_eq(colt.ads_fov, 57.0, 0.001, "pistol widest")

func test_ads_fov_sync_preserves_per_weapon_ratio() -> void:
	var c := ViewmodelController.new()
	add_child_autofree(c)
	c.ads_world_fov = 52.0 # AK equipped
	c.hip_world_fov = 120.0
	assert_almost_eq(c.effective_ads_world_fov(), 52.0, 0.001,
		"sync OFF = per-weapon FOV")
	c.ads_fov_sync = true
	assert_almost_eq(c.effective_ads_world_fov(), 120.0 * 52.0 / 90.0, 0.01,
		"sync ON scales the weapon ratio, not fixed 55/90")

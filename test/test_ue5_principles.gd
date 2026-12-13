## UE5 shooter principles, Godot equivalents (Patrick 2026-12-13):
## 2D aim offset weights, reload notifies, additive recoil decay.
extends GutTest

func test_aim_offset_weights_sum_one() -> void:
	for nx in [-1.0, -0.5, 0.0, 0.37, 1.0]:
		for ny in [-1.0, -0.25, 0.0, 0.8, 1.0]:
			var w: Array = AdditiveDriver.aim_offset_weights(nx, ny)
			assert_eq(w.size(), 9)
			var total := 0.0
			for v in w:
				total += v
			assert_almost_eq(total, 1.0, 0.001)

func test_aim_offset_centre_and_corner() -> void:
	var c: Array = AdditiveDriver.aim_offset_weights(0.0, 0.0)
	assert_almost_eq(c[4], 1.0, 0.001) # centre pose only
	var corner: Array = AdditiveDriver.aim_offset_weights(1.0, 1.0)
	assert_almost_eq(corner[8], 1.0, 0.001)

func test_recoil_additive_decay() -> void:
	var d := AdditiveDriver.new()
	add_child_autofree(d)
	d.kick(1.0)
	assert_almost_eq(d.recoil(), 1.0, 0.001)
	d.tick(BlendEngine.RECOIL_DECAY_SECS)
	assert_almost_eq(d.recoil(), 0.0, 0.001)

func test_aim_offset_clamped() -> void:
	var d := AdditiveDriver.new()
	add_child_autofree(d)
	d.set_aim_offset(5.0, 0.5)
	assert_almost_eq(d.aim_yaw(), 1.2, 0.001)
	assert_almost_eq(d.aim_pitch(), 0.5, 0.001)

func test_reload_notify_fractions_ordered() -> void:
	assert_lt(PlayerCombat.RELOAD_MAG_RELEASE_FRAC, PlayerCombat.RELOAD_MAG_SEAT_FRAC)
	var src := FileAccess.get_file_as_string("res://scripts/player_combat.gd")
	assert_true(src.contains("signal mag_released"))
	assert_true(src.contains("signal mag_seated"))

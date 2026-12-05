## Feel gyro tests — FeelGyroAim (gap #8c).
## Covers: OFF / ADS-only / ALL gating, simulated gyro input producing
## a look delta, per-scope multipliers, the deadzone, and the
## no-hardware guard (120 exact-zero reads disables the node instead
## of fighting the touch look with phantom zeroes).
extends GutTest

const STEP := 1.0 / 60.0

var _gyro: FeelGyroAim


func before_each() -> void:
	_gyro = FeelGyroAim.new()
	_gyro.smoothing = 0.0 # tests read the raw scaled delta, no lag
	add_child_autofree(_gyro)


func after_each() -> void:
	_gyro = null


func test_off_mode_returns_zero() -> void:
	_gyro.mode = TryHardsSettings.GYRO_OFF
	_gyro.inject_gyro(Vector3(0.5, 0.5, 0.0))
	assert_eq(_gyro.gyro_delta(STEP, true, "standard"), Vector2.ZERO, "OFF never moves the aim")
	assert_false(_gyro.is_active(true))


func test_ads_only_gates_on_ads() -> void:
	_gyro.mode = TryHardsSettings.GYRO_ADS_ONLY
	_gyro.inject_gyro(Vector3(0.0, 1.0, 0.0))
	assert_eq(_gyro.gyro_delta(STEP, false, "standard"), Vector2.ZERO, "ADS-only is dead at hipfire")
	assert_false(_gyro.is_active(false))
	assert_true(_gyro.is_active(true))
	var d: Vector2 = _gyro.gyro_delta(STEP, true, "standard")
	assert_true(d.x != 0.0, "ADS-only moves the aim while ADS")


func test_all_mode_works_hipfire_and_ads() -> void:
	_gyro.mode = TryHardsSettings.GYRO_ALL
	_gyro.inject_gyro(Vector3(0.0, 1.0, 0.0))
	assert_true(_gyro.gyro_delta(STEP, false, "standard").x != 0.0, "ALL works at hipfire")
	assert_true(_gyro.gyro_delta(STEP, true, "standard").x != 0.0, "ALL works in ADS")


func test_simulated_gyro_scales_with_sensitivity_and_scope() -> void:
	_gyro.mode = TryHardsSettings.GYRO_ALL
	_gyro.sensitivity = 2.0
	_gyro.scope_sens["sniper"] = 0.5
	_gyro.inject_gyro(Vector3(0.0, 1.0, 0.0)) # 1 rad/s yaw
	var d_std: Vector2 = _gyro.gyro_delta(STEP, true, "standard")
	var d_snp: Vector2 = _gyro.gyro_delta(STEP, true, "sniper")
	# Standard: 1 rad/s x 2.0 gain x 1/60 s = 0.0333; sniper halves it.
	assert_almost_eq(d_std.x, -1.0 * 2.0 * STEP, 0.0001, "yaw delta = rate x gain x dt")
	assert_almost_eq(d_snp.x, d_std.x * 0.5, 0.0001, "per-scope gyro multiplier applies")


func test_deadzone_ignores_sensor_noise() -> void:
	_gyro.mode = TryHardsSettings.GYRO_ALL
	_gyro.inject_gyro(Vector3(0.001, 0.001, 0.0)) # below the 0.02 deadzone
	assert_eq(_gyro.gyro_delta(STEP, true, "standard"), Vector2.ZERO, "noise below the deadzone is ignored")


func test_no_hardware_disables_after_zero_reads() -> void:
	_gyro.mode = TryHardsSettings.GYRO_ALL
	_gyro.inject_gyro(Vector3.ZERO) # a device with no gyro reads zero
	for i in range(FeelGyroAim.ZERO_READS_TO_DISABLE):
		_gyro.gyro_delta(STEP, true, "standard")
	assert_true(_gyro.disabled_no_hardware, "120 zero reads latch the no-hardware flag")
	assert_false(_gyro.is_active(true), "disabled node reports inactive")
	assert_eq(_gyro.gyro_delta(STEP, true, "standard"), Vector2.ZERO, "disabled node never moves the aim")


func test_real_gyro_reads_reset_the_zero_counter() -> void:
	_gyro.mode = TryHardsSettings.GYRO_ALL
	_gyro.inject_gyro(Vector3.ZERO)
	for i in range(FeelGyroAim.ZERO_READS_TO_DISABLE - 1):
		_gyro.gyro_delta(STEP, true, "standard")
	assert_false(_gyro.disabled_no_hardware, "119 zero reads have not disabled it yet")
	_gyro.inject_gyro(Vector3(0.0, 1.0, 0.0)) # the player picks the phone up
	_gyro.gyro_delta(STEP, true, "standard")
	assert_false(_gyro.disabled_no_hardware, "a real reading resets the counter")
	_gyro.inject_gyro(Vector3.ZERO)
	for i in range(FeelGyroAim.ZERO_READS_TO_DISABLE - 1):
		_gyro.gyro_delta(STEP, true, "standard")
	assert_false(_gyro.disabled_no_hardware, "the counter restarted from zero")


func test_reset_clears_the_disable() -> void:
	_gyro.mode = TryHardsSettings.GYRO_ALL
	_gyro.inject_gyro(Vector3.ZERO)
	for i in range(FeelGyroAim.ZERO_READS_TO_DISABLE):
		_gyro.gyro_delta(STEP, true, "standard")
	assert_true(_gyro.disabled_no_hardware)
	_gyro.reset()
	assert_false(_gyro.disabled_no_hardware, "reset clears the latch")
	assert_true(_gyro.is_active(true))

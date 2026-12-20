extends GutTest

const ActionCancel = preload("res://scripts/action_cancel.gd")
## ActionCancel unification (Patrick 2026-12-21): one explicit
## priority/interrupt table for weapon x movement, wired into
## PlayerCombat production entry points. Must hold before
## shotgun/sniper/LMG actions are built on top of it.

func test_table_rules() -> void:
	# Swap is the hard reset; tac sprint is the sprint-cancel.
	assert_eq(ActionCancel.resolve("swap", ["reload", "ads", "inspect"])["cancels"],
		["reload", "ads", "inspect"])
	assert_eq(ActionCancel.resolve("tac_sprint", ["reload", "ads"])["cancels"],
		["reload", "ads"])
	# Regular sprint: reload lives, inspect/fire die.
	var sprint := ActionCancel.resolve("sprint", ["reload", "inspect", "fire"])
	assert_true(sprint["allowed"])
	assert_eq(sprint["cancels"], ["inspect", "fire"])
	# Slide is a firing platform: ADS/fire/reload coexist.
	var slide := ActionCancel.resolve("slide", ["ads", "fire", "reload", "inspect"])
	assert_eq(slide["cancels"], ["inspect"])
	# Melee masks reload, never cancels it (§3).
	assert_eq(ActionCancel.resolve("melee", ["reload", "inspect"])["cancels"],
		["inspect"])
	# Inspect loses to everything and cancels nothing.
	assert_false(ActionCancel.resolve("inspect", ["ads"])["allowed"])
	assert_false(ActionCancel.resolve("inspect", ["slide"])["allowed"])
	assert_eq(ActionCancel.resolve("inspect", [])["cancels"], [])
	# Blocked, not cancelled: fire/reload during swap, ADS in tac.
	assert_false(ActionCancel.resolve("fire", ["swap"])["allowed"])
	assert_false(ActionCancel.resolve("fire", ["sprint"])["allowed"])
	assert_false(ActionCancel.resolve("reload", ["swap"])["allowed"])
	assert_false(ActionCancel.resolve("ads", ["tac_sprint"])["allowed"])
	# Death/mantle lock the weapon entirely.
	assert_eq(ActionCancel.resolve("death",
		["reload", "inspect", "ads", "grenade"])["cancels"].size(), 4)
	assert_false(ActionCancel.resolve("grenade", ["mantle"])["allowed"])
	# Body order still answers through WZAnimationProfile.
	assert_true(ActionCancel.can_interrupt("locomotion", "dive"))
	assert_false(ActionCancel.can_interrupt("dive", "locomotion"))
	assert_gt(ActionCancel.priority_of("death"), ActionCancel.priority_of("mantle"))
	assert_gt(ActionCancel.priority_of("melee"), ActionCancel.priority_of("inspect"))

func _make_combat() -> PlayerCombat:
	var movement := PlayerMovement.new()
	add_child_autofree(movement)
	var combat := PlayerCombat.new()
	combat.movement = movement
	add_child_autofree(combat)
	return combat

func test_production_swap_cancels_reload_and_ads() -> void:
	var c := _make_combat()
	c.ammo_in_mag = 5
	c.start_reload()
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.RELOADING)
	c.toggle_ads(true)
	assert_true(c.is_ads, "ADS during reload stays legal")
	c.swap_weapon()
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.SWAPPING)
	assert_false(c.is_ads, "swap cancels ADS via table")
	assert_false(c.is_reloading, "swap cancels reload via table")
	assert_eq(c.ammo_in_mag, c.current_gun().mag_size,
		"pre-seat reload cancel restores snapshot, no free ammo")

func test_production_inspect_cancelled_by_fire_and_melee() -> void:
	var c := _make_combat()
	c.start_inspect()
	assert_true(c.is_inspecting)
	c.knife_slash()
	assert_false(c.is_inspecting, "melee cancels inspect via table")
	c._melee_timer = 0.0
	c.start_inspect()
	assert_true(c.is_inspecting)
	var shots_before := c.shots
	c.try_fire(true, true)
	assert_false(c.is_inspecting, "fire press cancels inspect via table")
	assert_eq(c.shots, shots_before,
		"no camera rig in test: shot pipeline not reached")

func test_production_tac_sprint_cancels_reload_sprint_does_not() -> void:
	var c := _make_combat()
	c.ammo_in_mag = 5
	c.start_reload()
	c.movement.state = PlayerMovement.State.SPRINT
	c._update_sprint_lowered()
	assert_true(c.is_reloading, "regular sprint + reload legal")
	c.movement.state = PlayerMovement.State.TAC_SPRINT
	c._update_sprint_lowered()
	assert_false(c.is_reloading, "tac sprint cancels reload via table")

func test_production_melee_keeps_reload() -> void:
	var c := _make_combat()
	c.ammo_in_mag = 5
	c.start_reload()
	c.knife_slash()
	assert_true(c.is_reloading, "melee masks reload, does not cancel (§3)")

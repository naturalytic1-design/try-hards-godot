## Reward layer tests (Wave 3): medals, killstreaks, UAV, announcer,
## scoreboard data, minimap UAV reveal. Logic driven off-tree with
## advance_time steps — deterministic, no scene needed.
extends GutTest

var _r: RewardLayer = null
var _medals: Array = []
var _announcer: Array = []

func before_each() -> void:
	_r = RewardLayer.new()
	_medals = []
	_announcer = []
	_r.medal_earned.connect(func(id, _t, _s, _p, _tier): _medals.append(id))
	_r.announcer.connect(func(text, _sub): _announcer.append(text))
	_r.reset_match()
	_announcer.clear()

func after_each() -> void:
	_r.free()
	_r = null

func _kills(n: int, ctx: Dictionary = {}) -> void:
	for i in n:
		_r.on_local_kill(ctx.duplicate())

# --- medals ----------------------------------------------------------
func test_first_blood_only_for_local_first_kill() -> void:
	_r.on_local_kill({"victim_id": "bot-1"})
	assert_has(_medals, "first_blood")
	_r.on_local_kill({"victim_id": "bot-2"})
	assert_eq(_medals.count("first_blood"), 1, "first blood once")

func test_enemy_first_blood_announced_no_medal() -> void:
	_r.on_any_kill("bot-1")
	assert_eq(_announcer, ["FIRST BLOOD"])
	_r.on_local_kill({"victim_id": "bot-1"})
	assert_does_not_have(_medals, "first_blood")

func test_headshot_medal_and_bonus_points() -> void:
	var popups: Array = []
	_r.score_popup.connect(func(p, _l): popups.append(p))
	_r.on_any_kill("bot-9") # burn first blood
	_r.on_local_kill({"victim_id": "bot-1", "headshot": true})
	assert_has(_medals, "headshot")
	assert_eq(popups[0], RewardLayer.KILL_POINTS + RewardLayer.HEADSHOT_BONUS)

func test_rapid_chain_double_triple_quad_fury() -> void:
	_kills(5)
	for id in ["double_kill", "triple_kill", "quad_kill", "fury_kill"]:
		assert_has(_medals, id)

func test_rapid_chain_expires() -> void:
	_r.on_local_kill({})
	_r.advance_time(RewardLayer.RAPID_WINDOW_SECS + 0.1)
	_r.on_local_kill({})
	assert_does_not_have(_medals, "double_kill", "slow second kill is no double")

func test_bloodthirsty_at_five_streak_merciless_at_ten() -> void:
	for i in 10:
		_r.on_local_kill({})
		_r.advance_time(RewardLayer.RAPID_WINDOW_SECS + 0.1) # no rapid medals
	assert_has(_medals, "bloodthirsty")
	assert_has(_medals, "merciless")
	assert_eq(_r.streak, 10)
	assert_eq(_r.best_streak, 10)

func test_death_resets_streak_and_rapid() -> void:
	_kills(4)
	_r.on_local_death("bot-1")
	assert_eq(_r.streak, 0)
	_r.on_local_kill({})
	assert_does_not_have(_medals, "fury_kill")

func test_long_shot_and_point_blank_thresholds() -> void:
	_r.on_any_kill("bot-9")
	_r.on_local_kill({"distance_m": 35.0})
	assert_has(_medals, "long_shot")
	_r.on_local_kill({"distance_m": 3.0})
	assert_has(_medals, "point_blank")
	_medals.clear()
	_r.on_local_kill({"distance_m": 20.0})
	assert_does_not_have(_medals, "long_shot")
	assert_does_not_have(_medals, "point_blank")
	_r.on_local_kill({}) # unknown distance: neither
	assert_does_not_have(_medals, "point_blank")

func test_revenge_and_comeback() -> void:
	_r.on_any_kill("bot-9")
	for i in 3:
		_r.on_local_death("bot-7")
	_r.on_local_kill({"victim_id": "bot-7"})
	assert_has(_medals, "revenge")
	assert_has(_medals, "comeback")

func test_buzzkill_needs_victim_streak() -> void:
	_r.on_any_kill("bot-9")
	_r.on_local_kill({"victim_streak": 3})
	assert_does_not_have(_medals, "buzzkill")
	_r.on_local_kill({"victim_streak": 4})
	assert_has(_medals, "buzzkill")

func test_announcer_calls_big_medals_only() -> void:
	_r.on_any_kill("bot-9")
	_announcer.clear()
	_r.on_local_kill({"headshot": true}) # tier 0: banner only
	assert_eq(_announcer, [])
	_r.on_local_kill({}) # double kill is announced
	assert_has(_announcer, "DOUBLE KILL")

# --- streaks / UAV ---------------------------------------------------
func test_uav_banked_at_three_call_in_and_expire() -> void:
	_kills(3)
	assert_eq(_r.banked_streaks(), ["UAV"] as Array[String])
	assert_has(_announcer, "UAV READY")
	assert_false(_r.uav_active(), "banked is not live until called")
	assert_eq(_r.call_in_streak(), "UAV")
	assert_true(_r.uav_active())
	assert_false(_r.uav_advanced())
	assert_almost_eq(_r.uav_secs_left(), RewardLayer.UAV_SECS, 0.01)
	_r.advance_time(RewardLayer.UAV_SECS + 0.1)
	assert_false(_r.uav_active())
	assert_has(_announcer, "UAV OFFLINE")

func test_banked_streak_survives_death() -> void:
	_kills(3)
	_r.on_local_death("bot-1")
	assert_eq(_r.next_banked(), "UAV", "BO6 rule: banked streaks persist")
	assert_eq(_r.call_in_streak(), "UAV")

func test_advanced_uav_at_eight_upgrades_live_uav() -> void:
	_kills(3)
	_r.call_in_streak()
	for i in 5:
		_r.advance_time(1.0)
		_r.on_local_kill({})
	assert_eq(_r.next_banked(), "ADVANCED_UAV")
	assert_eq(_r.call_in_streak(), "ADVANCED_UAV")
	assert_true(_r.uav_advanced())
	assert_gt(_r.uav_secs_left(), RewardLayer.UAV_SECS, "call-in extends the window")

func test_call_in_with_nothing_banked_is_noop() -> void:
	assert_eq(_r.call_in_streak(), "")
	assert_false(_r.uav_active())

func test_streak_progress_reporting() -> void:
	var seen: Array = []
	_r.streak_changed.connect(func(s, next_kind, to_next): seen.append([s, next_kind, to_next]))
	_r.on_local_kill({})
	assert_eq(seen[-1], [1, "UAV", 2])
	_kills(2)
	assert_eq(seen[-1], [3, "ADVANCED_UAV", 5])

func test_reset_clears_everything() -> void:
	_kills(3)
	_r.call_in_streak()
	_r.reset_match()
	assert_eq(_r.streak, 0)
	assert_eq(_r.banked_streaks().size(), 0)
	assert_false(_r.uav_active())
	assert_eq(_r.total_points, 0)

# --- minimap UAV -----------------------------------------------------
func _actor_at(pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	add_child_autofree(n)
	return n

func test_minimap_uav_sweep_reveals_enemy() -> void:
	var mm := Minimap.new()
	add_child_autofree(mm)
	mm.size = Vector2(340, 219)
	var enemy := _actor_at(Vector3(20, 0, -12)) # NE quadrant
	mm.set_actor("bot-1", enemy, Minimap.Kind.ENEMY)
	assert_false(mm.actor_visible("bot-1"), "hidden before UAV")
	mm.set_uav(true)
	var revealed := false
	for i in 80: # 4 s of sweep at 20 Hz
		mm._process(0.05)
		if mm.actor_visible("bot-1"):
			revealed = true
			break
	assert_true(revealed, "sweep pass lights the blip")
	mm.set_uav(false)
	mm._process(3.0)
	assert_false(mm.actor_visible("bot-1"), "blip fades after UAV ends")

func test_minimap_advanced_uav_always_shows_enemy() -> void:
	var mm := Minimap.new()
	add_child_autofree(mm)
	mm.size = Vector2(340, 219)
	mm.set_actor("bot-1", _actor_at(Vector3(-15, 0, 10)), Minimap.Kind.ENEMY)
	mm.set_uav(true, true)
	assert_true(mm.actor_visible("bot-1"))
	assert_true(mm.uav_advanced())
	mm.set_uav(false)
	assert_false(mm.uav_advanced())

# --- scoreboard / HUD ------------------------------------------------
func test_scoreboard_rows_rank_and_kd() -> void:
	var sb := Scoreboard.new()
	add_child_autofree(sb)
	sb.set_rows([
		{"id": "bot-1", "name": "VIPER", "is_bot": true, "kills": 7, "deaths": 3},
		{"id": "local", "name": "YOU", "is_bot": false, "kills": 5, "deaths": 2},
	], "local")
	assert_eq(sb.row_count(), 2)
	assert_eq(sb.local_rank(), 2)
	assert_eq(Scoreboard.kd_text(5, 2), "2.50")
	assert_eq(Scoreboard.kd_text(5, 0), "5.00")
	assert_false(sb.is_open())
	assert_true(sb.toggle())
	assert_true(sb.is_open())
	sb.advance_time(1.0)
	assert_true(sb.visible)
	sb.toggle()
	sb.advance_time(1.0)
	assert_false(sb.visible, "fades out and hides")

func test_reward_hud_medal_queue_and_pill() -> void:
	var hud := RewardHud.new()
	add_child_autofree(hud)
	hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hud.size = Vector2(1920, 1080)
	hud.setup(1.0)
	hud.show_medal("double_kill", "DOUBLE KILL", "2 rapid kills", 50, 0)
	hud.show_medal("headshot", "HEADSHOT", "Killing blow to the head", 25, 0)
	assert_eq(hud.current_medal_title(), "DOUBLE KILL")
	assert_eq(hud.queued_medals(), 1)
	hud.advance_time(RewardHud.MEDAL_HOLD + 0.01)
	assert_eq(hud.current_medal_title(), "HEADSHOT", "queue advances")
	assert_false(hud.pill_visible())
	hud.set_banked("UAV")
	assert_true(hud.pill_visible())
	var tapped := [false]
	hud.streak_pill_tapped.connect(func(): tapped[0] = true)
	hud._on_pill_gui_input(InputEventScreenTouch.new())
	assert_false(tapped[0], "unpressed touch does not call in")
	var press := InputEventScreenTouch.new()
	press.pressed = true
	hud._on_pill_gui_input(press)
	assert_true(tapped[0], "pill tap calls in the streak")

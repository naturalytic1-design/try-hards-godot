## Owed-fix audio (2026-12-22): death_body_fall was registered
## but never played and had no SOUND_RADII entry (radius 0 =
## silent positional); breathing loops had zero gameplay
## callers. Headless: state records, nothing plays (silence rule).
extends GutTest

var _am: TryHardsAudioManager


func before_each() -> void:
	_am = TryHardsAudioManager.new()
	add_child_autofree(_am)


func test_death_body_fall_stream_loads_and_has_radius() -> void:
	var stream: AudioStream = _am._action_streams.get("death_body_fall")
	assert_not_null(stream, "death_body_fall stream loads")
	assert_between(stream.get_length(), 0.8, 1.1,
		"enhanced fall keeps ~0.94 s length")
	assert_eq(TryHardsAudioManager.radius_for("death_body_fall"), 22.0,
		"positional radius present (was 0 = silent)")
	assert_true(TryHardsAudioManager.audibility(
		"death_body_fall", 10.0, false)["audible"],
		"audible to a nearby listener")
	assert_false(TryHardsAudioManager.audibility(
		"death_body_fall", 30.0, false)["audible"],
		"inaudible past 22 m")


func test_local_death_triggers_fall_and_stops_breath() -> void:
	_am.update_breath_from_state(true, false, false, false)
	assert_eq(_am.breath_kind(), "sprint")
	_am.register_local_death()
	assert_eq(_am.last_action, "death_body_fall",
		"victim-local death triggers the fall stream")
	assert_eq(_am.breath_kind(), "", "breathing stops on death")


func test_world_death_event_is_positional() -> void:
	var ev := _am.play_world_event("death_body_fall", Vector3.ZERO)
	assert_eq(String(ev["kind"]), "death_body_fall")
	assert_eq(float(ev["radius_m"]), 22.0)
	assert_true(bool(ev["audible"]), "nearby death fall audible")
	assert_eq(String(_am.last_world_event["kind"]), "death_body_fall")


func test_breath_transitions_no_double_start() -> void:
	# idle -> sprint -> ADS -> idle, with repeated per-frame
	# calls at each state (main.gd._process cadence).
	_am.update_breath_from_state(false, false, false, false)
	assert_eq(_am.breath_kind(), "")
	assert_eq(_am.breath_start_count, 0)
	for i in 5:
		_am.update_breath_from_state(true, false, false, false)
	assert_eq(_am.breath_kind(), "sprint")
	assert_eq(_am.breath_start_count, 1, "sprint loop started once")
	for i in 5:
		_am.update_breath_from_state(true, true, false, false)
	assert_eq(_am.breath_kind(), "ads", "ADS beats sprint")
	assert_eq(_am.breath_start_count, 2, "ADS loop started once")
	for i in 5:
		_am.update_breath_from_state(false, false, false, false)
	assert_eq(_am.breath_kind(), "")
	assert_eq(_am.breath_start_count, 2, "idle starts nothing")


func test_breath_priority_dead_and_downed() -> void:
	_am.update_breath_from_state(true, true, false, true)
	assert_eq(_am.breath_kind(), "downed", "downed beats ADS/sprint")
	_am.update_breath_from_state(true, true, true, true)
	assert_eq(_am.breath_kind(), "", "dead beats everything")

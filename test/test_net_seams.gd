## ENGINE-SPEC §8 netcode seams: tick/snapshot cadence, quantized
## snapshot wire form, input redundancy/dedupe/held-fill, lag-comp
## rewind cap, prediction reconciliation, loopback latency, room
## codes. LAN stays parked — no sockets anywhere in these tests.
extends GutTest

func _frame(tick: int, buttons: int = 0, pressed: int = 0) -> InputFrame:
	return InputFrame.new(tick, Vector2(0, 1), Vector2(0.01, 0), buttons, pressed, 0, tick - 6)

func test_snapshot_cadence_is_20hz_at_60hz_tick() -> void:
	var count := 0
	for t in 60:
		if NetSeams.should_snapshot(t):
			count += 1
	assert_eq(count, 20, "20 snapshots per 60 ticks")
	assert_eq(NetSeams.MAX_REWIND_TICKS, 12, "200 ms cap = 12 ticks")

func test_quantized_snapshot_round_trip() -> void:
	var s := PlayerSnapshot.new()
	s.tick = 123
	s.position = Vector3(1.234, -2.345, 10.006)
	s.yaw = 1.2345
	s.pitch = -0.3456
	s.weapon_id = "car15"
	s.ammo = 17
	s.health = 73
	s.armor = 40
	s.outfit_id = "default"
	var back := NetSeams.unpack_snapshot(NetSeams.pack_snapshot(s))
	assert_eq(back.tick, 123)
	assert_almost_eq(back.position.x, 1.23, 0.001, "1 cm quantum")
	assert_almost_eq(back.position.z, 10.01, 0.001)
	assert_almost_eq(back.yaw, 1.235, 0.001, "0.001 rad quantum")
	assert_eq(back.weapon_id, "car15")
	assert_eq(back.ammo, 17)
	assert_eq(back.health, 73)
	assert_eq(back.armor, 40)
	assert_almost_eq(back.time, 123.0 / 60.0, 0.0001)

func test_snapshot_dict_carries_section8_fields() -> void:
	var s := PlayerSnapshot.new()
	s.tick = 7
	s.ammo = 5
	s.health = 88
	s.armor = 12
	var back := PlayerSnapshot.from_dict(s.to_dict())
	assert_eq(back.tick, 7)
	assert_eq(back.ammo, 5)
	assert_eq(back.health, 88)
	assert_eq(back.armor, 12)
	# Older sender without the new keys still parses with defaults.
	var old := PlayerSnapshot.from_dict({"time": 1.0})
	assert_eq(old.health, 100)
	assert_eq(old.ammo, 0)

func test_input_packet_redundancy_survives_one_loss() -> void:
	var client := NetSeams.InputBuffer.new()
	var server := NetSeams.InputBuffer.new()
	for t in range(10, 16):
		client.push(_frame(t))
		var packet := client.build_packet()
		if t == 13:
			continue # this packet is lost on the wire
		server.receive_packet(packet)
	for t in range(10, 16):
		var f := server.pop_for_tick(t, null)
		assert_not_null(f, "tick %d delivered despite loss" % t)
		assert_eq(f.tick, t)
		assert_eq(f.render_tick, t - 6, "render_tick survives the wire")

func test_input_dedupe_and_stale_rejection() -> void:
	var buf := NetSeams.InputBuffer.new()
	assert_true(buf.push(_frame(5)))
	assert_false(buf.push(_frame(5)), "duplicate tick dropped")
	buf.pop_for_tick(5, null)
	assert_false(buf.push(_frame(5)), "consumed tick cannot replay")
	assert_false(buf.push(_frame(3)), "stale tick dropped")

func test_missing_tick_fills_held_only_without_edges() -> void:
	var server := NetSeams.InputBuffer.new()
	var prev := _frame(1, InputFrame.Btn.FIRE, InputFrame.Btn.JUMP)
	var fill := server.pop_for_tick(2, prev)
	assert_eq(fill.tick, 2)
	assert_true(fill.is_held(InputFrame.Btn.FIRE), "held persists")
	assert_false(fill.was_pressed(InputFrame.Btn.JUMP), "edge does not repeat")
	assert_eq(fill.look_delta, Vector2.ZERO, "look does not repeat")

func test_rewind_exact_clamped_and_future() -> void:
	var h := NetSeams.History.new()
	for t in range(0, 61):
		var s := PlayerSnapshot.new()
		s.tick = t
		s.position = Vector3(float(t), 0, 0)
		h.record(2, s)
	var exact := h.rewind(2, 55, 60)
	assert_true(exact["ok"])
	assert_eq(exact["reason"], "exact")
	assert_eq((exact["snapshot"] as PlayerSnapshot).position.x, 55.0)
	var clamped := h.rewind(2, 10, 60) # 50 ticks old > 200 ms cap
	assert_true(clamped["ok"])
	assert_eq(clamped["reason"], "clamped_to_200ms")
	assert_eq(clamped["used_tick"], 48, "60 - 12 tick cap")
	var future := h.rewind(2, 61, 60)
	assert_false(future["ok"], "future render_tick rejected")
	var none := h.rewind(99, 60, 60)
	assert_false(none["ok"], "unknown peer has no history")

func test_prediction_reconciliation_replays_unacked() -> void:
	var pred := NetSeams.Predictor.new()
	# Client predicted +1 m/tick along x for ticks 1..5.
	for t in range(1, 6):
		pred.record_prediction(t, Vector3(float(t), 0, 0))
	# Server says tick 3 was actually x=2.5 (0.5 m drift).
	var inputs: Array = []
	for t in range(3, 6):
		inputs.append(_frame(t))
	var step := func(pos: Vector3, _f: InputFrame) -> Vector3:
		return pos + Vector3(1, 0, 0)
	var r := pred.reconcile(3, Vector3(2.5, 0, 0), inputs, step)
	assert_almost_eq(r["error_m"], 0.5, 0.001)
	assert_eq(r["replayed_ticks"], 2, "ticks 4 and 5 replayed, 3 acked")
	assert_eq((r["corrected_position"] as Vector3).x, 4.5)

func test_loopback_latency_and_full_offline_loop() -> void:
	var wire := NetSeams.Loopback.new(3) # 3-tick latency each way
	var client := NetSeams.InputBuffer.new()
	var server := NetSeams.InputBuffer.new()
	client.push(_frame(10))
	wire.send_input_packet(10, client.build_packet())
	assert_eq(wire.poll_server(12).size(), 0, "not delivered early")
	var packets := wire.poll_server(13)
	assert_eq(packets.size(), 1)
	assert_eq(server.receive_packet(packets[0]), 1)
	var snap := PlayerSnapshot.new()
	snap.tick = 13
	snap.health = 90
	wire.send_snapshot(13, NetSeams.pack_snapshot(snap))
	var got := wire.poll_client(16)
	assert_eq(got.size(), 1)
	assert_eq(NetSeams.unpack_snapshot(got[0]).health, 90)

func test_room_codes() -> void:
	var code := NetSeams.make_room_code(42)
	assert_eq(code.length(), 6)
	assert_true(NetSeams.valid_room_code(code))
	assert_eq(NetSeams.make_room_code(42), code, "seeded code reproduces")
	assert_true(NetSeams.valid_room_code("abc-def".replace("-", "") + ""))
	assert_true(NetSeams.valid_room_code(" ABC234 "))
	assert_false(NetSeams.valid_room_code("ABC10O"), "ambiguous 1/0/O rejected")
	assert_false(NetSeams.valid_room_code("SHORT"))
	assert_false(NetSeams.valid_room_code("TOOLONG7"))

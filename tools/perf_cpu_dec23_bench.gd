## CPU micro-bench (perf-cpu-dec23): bare bots (no rig/anim tree —
## sparse worktree has no character assets), manual physics ticks.
## Measures brain+movement+combat tick cost at 4 and 20 bots and
## CharacterAnimation crouch/prone point-table builds. Relative
## before/after on this VM only — NOT phone FPS.
## Run: godot --headless --path . res://tools/perf_cpu_dec23_bench.tscn
extends Node3D

const DT := 1.0 / 60.0
const TICKS := 600

func _capsule(parent: Node3D) -> void:
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	parent.add_child(shape)

func _make_bot(pos: Vector3, slot: int) -> BotController:
	var bot := BotController.new()
	bot.collision_layer = 2
	bot.collision_mask = 1
	_capsule(bot)
	bot.init_bot(BotController.BotPattern.WALK, pos, 180.0)
	bot.set_perception_interval(clampf(0.1 * float(maxi(WorldModel.bot_count, 1)) / 6.0, 0.1, 0.3))
	bot.set_perception_phase(slot)
	add_child(bot)
	bot.set_physics_process(false)
	bot.set_process(false)
	if bot.combat != null:
		bot.combat.set_physics_process(false)
		bot.combat.set_process(false)
	bot.set_seed(777 + slot)
	return bot

func _run_bots(count: int) -> void:
	WorldModel.bot_count = count
	var bots: Array = []
	for i in count:
		var a := TAU * float(i) / float(count)
		bots.append(_make_bot(Vector3(cos(a) * 10.0, 0.9, sin(a) * 10.0), i))
	for bot in bots:
		for other in bots:
			if other != bot:
				bot.add_opponent(other, other.combat, other.name)
	# Warmup (first-think, gun load, ray query alloc).
	for t in 60:
		for bot in bots:
			bot._physics_process(DT)
			bot.combat._process(DT)
	var thinks0 := 0
	for bot in bots:
		thinks0 += bot._frame_tick
	var rays0 := WorldModel.perf_ray_count + BotController.perf_ray_count
	var start := Time.get_ticks_usec()
	for t in TICKS:
		for bot in bots:
			bot._physics_process(DT)
			bot.combat._process(DT)
	var usec := Time.get_ticks_usec() - start
	var thinks := 0
	for bot in bots:
		thinks += bot._frame_tick
	print("[PERF-CPU-BENCH] bots=%d ticks=%d total_ms=%.1f ms_per_tick=%.3f thinks=%d thinks_per_bot_s=%.1f rays=%d" % [
		count, TICKS, usec / 1000.0, usec / 1000.0 / TICKS,
		thinks - thinks0, float(thinks - thinks0) / count / (TICKS * DT),
		WorldModel.perf_ray_count + BotController.perf_ray_count - rays0])
	for bot in bots:
		remove_child(bot)
		bot.free()

func _ready() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300.0, 1.0, 300.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(shape)
	add_child(body)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_run_bots(4)
	_run_bots(20)
	# Anim point tables: called every _apply_locomotion tick.
	var ca := CharacterAnimation.new()
	var start := Time.get_ticks_usec()
	var n := 0
	for i in 20000:
		n += ca._crouch_points().size() + ca._prone_points().size()
	var usec := Time.get_ticks_usec() - start
	print("[PERF-CPU-BENCH] anim_points calls=40000 total_ms=%.1f usec_per_call=%.2f entries=%d" % [
		usec / 1000.0, usec / 40000.0, n])
	ca.free()
	get_tree().quit()

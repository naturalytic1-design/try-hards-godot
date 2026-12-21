extends Node
## Worker B2 draw-call / CPU audit (2026-12-21). Headless, no APK.
## Representative scene = ArenaNeon (the played map, built exactly as
## main._stage_arena builds it) + idle EffectsManager/TracerPool pools.
## Counts are structural (1 draw per mesh surface), not llvmpipe FPS:
## phone numbers still need Patrick's device + PerfProbe overlay.
## Run: godot --headless --path . res://tools/opt_draw_audit.tscn

const ArenaNeonScript := preload("res://scripts/arena_neon.gd")
const EffectsScript := preload("res://scripts/effects_manager.gd")
const TracerScript := preload("res://scripts/tracer_pool.gd")

func _ready() -> void:
	var arena: Node = ArenaNeonScript.build_arena(self)
	_report("arena", arena)
	var fx: Node = EffectsScript.new()
	add_child(fx)
	var tracer: Node = TracerScript.new()
	add_child(tracer)
	_report("effects_pool_idle", fx)
	_report("tracer_pool_idle", tracer)
	_microbench(arena)
	get_tree().quit()

func _report(label: String, node: Node) -> void:
	var counts := {}
	var surfaces := 0
	var tris := 0
	var mats := {}
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var cls := n.get_class()
		counts[cls] = int(counts.get(cls, 0)) + 1
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					surfaces += 1
					tris += mi.mesh.get_faces().size() / 3 if s == 0 else 0
					var mat := mi.get_surface_override_material(s)
					if mat == null:
						mat = mi.mesh.surface_get_material(s)
					mats[str(mat.get_instance_id()) if mat != null else "none"] = true
		for c in n.get_children():
			stack.append(c)
	var parts: Array[String] = []
	var keys := counts.keys()
	keys.sort()
	for k in keys:
		parts.append("%s=%d" % [k, counts[k]])
	print("[DRAW-AUDIT] %s surfaces(draws<=)=%d tris=%d materials=%d nodes=%s" % [
		label, surfaces, tris, mats.size(), " ".join(parts)])
	if label == "arena":
		var stack2: Array = [node]
		while not stack2.is_empty():
			var n2: Node = stack2.pop_back()
			if n2 is MeshInstance3D and (n2 as MeshInstance3D).mesh != null:
				var mi2 := n2 as MeshInstance3D
				var m2 := mi2.get_surface_override_material(0)
				if m2 == null:
					m2 = mi2.mesh.surface_get_material(0)
				var alb := ""
				if m2 is StandardMaterial3D:
					var sm := m2 as StandardMaterial3D
					alb = " albedo=%s tex=%s triplanar=%s vc=%s" % [sm.albedo_color, sm.albedo_texture != null, sm.uv1_triplanar, sm.vertex_color_use_as_albedo]
				var arr2 := mi2.mesh.surface_get_arrays(0)
				var v2: PackedVector3Array = arr2[Mesh.ARRAY_VERTEX]
				var i2 = arr2[Mesh.ARRAY_INDEX]
				print("[DRAW-AUDIT]   %s shadow=%d verts=%d idx=%d%s" % [mi2.name, int(mi2.cast_shadow), v2.size(), (i2 as PackedInt32Array).size() if i2 != null else -1, alb])
			for c2 in n2.get_children():
				stack2.append(c2)

## Relative CPU cost of the hot-path patterns this branch removes.
## Desktop headless numbers: ratios only, never phone ms.
func _microbench(arena: Node) -> void:
	var body := Node3D.new()
	var model := Node3D.new()
	model.name = "WorldModel"
	body.add_child(model)
	add_child(body)
	var n := 20000
	var t0 := Time.get_ticks_usec()
	var sink := 0
	for i in n:
		if body.get_node_or_null("WorldModel") != null:
			sink += 1
	var lookup_us := Time.get_ticks_usec() - t0
	t0 = Time.get_ticks_usec()
	for i in n:
		if model != null and is_instance_valid(model):
			sink += 1
	var cached_us := Time.get_ticks_usec() - t0
	t0 = Time.get_ticks_usec()
	for i in n:
		if "--tick" in OS.get_cmdline_user_args():
			sink += 1
	var cmdline_us := Time.get_ticks_usec() - t0
	var tick_cached := "--tick" in OS.get_cmdline_user_args()
	t0 = Time.get_ticks_usec()
	for i in n:
		if tick_cached:
			sink += 1
	var cmdline_cached_us := Time.get_ticks_usec() - t0
	print("[CPU-AUDIT] n=%d get_node_or_null=%dus cached_ref=%dus cmdline_args=%dus cached_bool=%dus sink=%d arena=%s" % [
		n, lookup_us, cached_us, cmdline_us, cmdline_cached_us, sink, arena.name])

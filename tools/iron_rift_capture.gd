## NOTE: banked chars/vm/props are .gdignore (export-excluded); remove .gdignore locally to rerun this capture.
extends Node3D
## Iron Rift asset proof: characters (native walk/idle/run), viewmodels,
## cranes, props. Dressing/candidate only; core Try Hards untouched.
var cam: Camera3D

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out/iron-rift"))
	var gfx: GDScript = load("res://scripts/graphics_aaa.gd")
	add_child(gfx.make_world_environment())
	gfx.apply_level(2)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_energy = 2.0
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(300, 300)
	ground.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.32, 0.33, 0.34)
	ground.material_override = gm
	add_child(ground)
	cam = Camera3D.new(); cam.fov = 60; cam.far = 400
	add_child(cam); cam.current = true

	# Characters in a row, native animations playing.
	var chars := ["operator", "player", "breacher", "sentinel", "exo", "warden"]
	var clips := ["run", "idle", "walk", "run", "walk", "walk"]
	for i in chars.size():
		var n := _place("res://assets/iron-rift/v4chars/%s.glb" % chars[i], Vector3((i - 2.5) * 2.2, 0, 0), 1.8)
		var ap := _find_anim(n)
		if ap and ap.has_animation(clips[i]):
			ap.play(clips[i]); ap.seek(0.4, true)
	await _shot(Vector3(0, 1.7, 7.5), Vector3(0, 1.0, 0), "characters")
	_clear()

	# Viewmodel guns + arms (reference only, not our rig).
	var vm := ["rifle", "shotgun", "launcher", "arm_l", "arm_r"]
	for i in vm.size():
		_place("res://assets/iron-rift/vm/%s.glb" % vm[i], Vector3((i - 2) * 1.6, 0.55, 0), 1.1)
	await _shot(Vector3(0, 1.1, 4.6), Vector3(0, 0.55, 0), "viewmodels")
	_clear()

	# Cranes / stacker at skyline scale.
	_place("res://assets/iron-rift/models/sts_crane.glb", Vector3(-16, 0, -14), 26.0)
	_place("res://assets/iron-rift/models/rtg_crane.glb", Vector3(14, 0, -20), 18.0)
	_place("res://assets/iron-rift/models/reach_stacker.glb", Vector3(2, 0, -6), 7.0)
	await _shot(Vector3(0, 6, 26), Vector3(0, 7, -14), "cranes")
	_clear()

	# Props row.
	var props := ["wooden_military_crate", "old_military_crate", "sandbags", "jersey_barrier", "barrel_03", "ammo_box", "medical_box", "propane_tank", "security_light"]
	for i in props.size():
		_place("res://assets/iron-rift/models/%s.glb" % props[i], Vector3((i - 4) * 1.9, 0, 0), 1.2)
	await _shot(Vector3(0, 2.2, 9.5), Vector3(0, 0.6, 0), "props")
	print("IRON CAPTURE DONE")
	get_tree().quit()

func _place(path: String, pos: Vector3, target_h: float) -> Node3D:
	var ps: PackedScene = load(path)
	var n: Node3D = ps.instantiate()
	add_child(n)
	var aabb := _aabb(n)
	var h := maxf(aabb.size.y, 0.001)
	var s := target_h / h
	n.scale = Vector3.ONE * s
	n.position = pos - Vector3(aabb.get_center().x * s, aabb.position.y * s, aabb.get_center().z * s)
	n.set_meta("iron", true)
	return n

func _aabb(n: Node) -> AABB:
	var out := AABB(); var first := true
	var stack: Array = [n]
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var local: AABB = mi.get_aabb()
			# approximate world AABB via global transform corners
			for i in 8:
				var corner := local.position + Vector3(
					local.size.x if i & 1 else 0.0,
					local.size.y if i & 2 else 0.0,
					local.size.z if i & 4 else 0.0)
				var w: Vector3 = mi.global_transform * corner
				if first: out = AABB(w, Vector3.ZERO); first = false
				else: out = out.expand(w)
		for ch in c.get_children(): stack.append(ch)
	return out

func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer: return n
	for c in n.get_children():
		var r := _find_anim(c)
		if r: return r
	return null

func _clear() -> void:
	for c in get_children():
		if c.has_meta("iron"): c.queue_free()
	await get_tree().process_frame

func _shot(from: Vector3, at: Vector3, name: String) -> void:
	cam.position = from
	cam.look_at(at, Vector3.UP)
	for i in 16: await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://out/iron-rift/%s.png" % name)
	print("SHOT ", name)

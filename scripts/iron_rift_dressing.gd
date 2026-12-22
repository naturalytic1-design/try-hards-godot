class_name IronRiftDressing
extends RefCounted
const GraphicsAAA := preload("res://scripts/graphics_aaa.gd")
## Iron Rift assets as subordinate dressing only (Patrick 2026-12-17).
## Core Try Hards unchanged: no movement/gun/viewmodel/rig changes.
## Cranes/props sit OUTSIDE the walls, no collision, shadows off,
## visibility-ranged. Characters/viewmodels are banked candidates in
## assets/iron-rift/ (.gdignore banked, excluded from export;
## walk/idle/run on 4 of 6, breacher no idle, warden walk only;
## guns single-piece, no split parts/reload; hands reference only) and
## are NOT wired into gameplay, grips or the CoD viewmodel.
## Credits: see CREDITS.md (Tripo AI-generated, Patrick's licence call).

# Heavy dressing removed (Patrick 2026-12-19, too many tris):
# STS crane 13,094 + RTG crane 18,750 + reach stacker 9,060 = 40,904 tris.
# Only light props stay: sandbags 2,797 + jersey barrier 2,615 = 5,412 tris.
const CRANES := []
const PROPS := [
	["res://assets/iron-rift/models/sandbags.glb", Vector3(-33, 0, -24), 1.1, 15.0],
	["res://assets/iron-rift/models/jersey_barrier.glb", Vector3(33, 0, 24), 1.0, -20.0],
]

static func add_skyline(root: Node3D) -> int:
	var placed := 0
	for spec in CRANES + PROPS:
		if _place(root, spec[0], spec[1], spec[2], spec[3]):
			placed += 1
	return placed

static func _place(root: Node3D, path: String, pos: Vector3, target_h: float, rot_deg: float) -> bool:
	if not ResourceLoader.exists(path):
		return false
	var ps: PackedScene = load(path)
	if ps == null:
		return false
	var n: Node3D = ps.instantiate()
	root.add_child(n)
	var aabb := _aabb(n)
	var s := target_h / maxf(aabb.size.y, 0.001)
	n.scale = Vector3.ONE * s
	n.rotation_degrees.y = rot_deg
	n.position = pos - Vector3(aabb.get_center().x * s, aabb.position.y * s, aabb.get_center().z * s)
	_apply_perf(n)
	return true

static func _apply_perf(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Outside-the-walls dressing (sandbags/jersey, ~1 m): small
		# dressing range with a real fade (the old flat 95 m had no
		# fade mode set, so it hard-popped if it ever culled).
		GraphicsAAA.apply_visibility_range_to_mesh_instance(mi)
	for c in n.get_children():
		_apply_perf(c)

static func _aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [n]
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var local: AABB = mi.get_aabb()
			for i in 8:
				var corner := local.position + Vector3(
					local.size.x if i & 1 else 0.0,
					local.size.y if i & 2 else 0.0,
					local.size.z if i & 4 else 0.0)
				var w: Vector3 = mi.global_transform * corner
				if first:
					out = AABB(w, Vector3.ZERO)
					first = false
				else:
					out = out.expand(w)
		for ch in c.get_children():
			stack.append(ch)
	return out

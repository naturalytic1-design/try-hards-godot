extends SceneTree
## TEMP probe (Stream H): rifle mesh profile — where are the pistol grip
## and the foregrip/handguard in model space? Prints per-z-bin min/max y
## so the grip (downward protrusion, rear) and handguard underside
## (forward) can be located. Model space = "Rifle" mesh local space.
const RIFLE_PATH := "res://assets/weapons/rifle-quaternius-zombie.glb"

func _init() -> void:
	var scene: PackedScene = load(RIFLE_PATH) as PackedScene
	var inst: Node = scene.instantiate()
	root.add_child(inst)
	var mi: MeshInstance3D = _find_mesh(inst)
	if mi == null:
		print("[rifgeom] NO MESH")
		quit(1)
		return
	var mesh: ArrayMesh = mi.mesh as ArrayMesh
	var verts: Array = []
	for s in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		var va: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for v in va:
			verts.append(v)
	print("[rifgeom] verts=%d" % verts.size())
	# z-bin profile: 0.1 m bins over the mesh z range.
	var bins := {}
	for v in verts:
		var b: int = int(floor(v.z / 0.1))
		if not bins.has(b):
			bins[b] = {"min_y": 999.0, "max_y": -999.0, "min_y_z": 0.0, "n": 0}
		var d: Dictionary = bins[b]
		d["n"] = int(d["n"]) + 1
		if v.y < float(d["min_y"]):
			d["min_y"] = v.y
			d["min_y_z"] = v.z
		if v.y > float(d["max_y"]):
			d["max_y"] = v.y
	var keys: Array = bins.keys()
	keys.sort()
	for b in keys:
		var d: Dictionary = bins[b]
		print("[rifgeom] z=[%.1f,%.1f) n=%d min_y=%.3f(max at z=%.3f) max_y=%.3f" % [
			float(b) * 0.1, (float(b) + 1.0) * 0.1, int(d["n"]),
			float(d["min_y"]), float(d["min_y_z"]), float(d["max_y"])])
	# Lowest vertices overall (grip bottom / mag bottom candidates).
	var sorted: Array = verts.duplicate()
	sorted.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y < b.y)
	print("[rifgeom] lowest 8 verts (x,y,z):")
	for i in range(mini(8, sorted.size())):
		var v: Vector3 = sorted[i]
		print("[rifgeom]   (%.3f, %.3f, %.3f)" % [v.x, v.y, v.z])
	# Vertices below y=-0.10 (below the receiver line): the grip/mag.
	var low: Array = []
	for v in verts:
		if v.y < -0.10:
			low.append(v)
	var zmin := 999.0
	var zmax := -999.0
	for v in low:
		zmin = minf(zmin, v.z)
		zmax = maxf(zmax, v.z)
	print("[rifgeom] verts y<-0.10: n=%d z range [%.3f, %.3f]" % [low.size(), zmin, zmax])
	print("[rifgeom] DONE")
	quit(0)

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n as MeshInstance3D
	for c in n.get_children():
		var f: MeshInstance3D = _find_mesh(c)
		if f != null:
			return f
	return null

## compute_grip_points.gd — headless tool: derive left/right hand grip
## points from a weapon GLB's own geometry instead of hand-measured
## constants (Patrick 2026-12-19: hands floating off the foregrip,
## see out/grip-audit/).
##
## Replaces manual entries like fpv_bs_rig.gd's per-weapon
## "hp_foregrip": Vector3(0.0, 0.046, -0.240) with a computed value,
## so a new gun needs no new round of by-eye tuning.
##
## METHOD (per named grip mesh — "foregrip"/"handguard"/"grip"/"pistolgrip"
## in the mesh/node name, case-insensitive):
##   1. Collect all surface vertices of that MeshInstance3D (local space).
##   2. Centroid = mean of vertices -> grip CENTER.
##   3. Covariance matrix of the centered vertices; largest eigenvector
##      (power iteration, no external solver needed) -> grip AXIS
##      (the handguard/grip's long axis -- becomes the hand's palm-
##      normal direction, matching the existing LEFT_GRIP_BASIS /
##      _pin_left_hand_orientation convention: palm faces the axis).
##   4. RADIUS = mean distance from centroid to vertices, projected
##      perpendicular to AXIS (drives finger-curl scale: see below).
##
## Run:
##   godot --headless -s tools/compute_grip_points.gd -- \
##     --glb=res://assets/weapons/car15.glb --out=res://resources/guns/car15_grip.tres
##
## Output: a GunGripData resource (see scripts/gun_grip_data.gd) with
## left_center/left_axis/left_radius/right_center/right_axis/right_radius,
## all in the GLB's own local space (same space fpv_bs_rig.gd already
## measures hp_foregrip / contact_right_grip in, so it drops straight in).
extends SceneTree

const GripDataScript := preload("res://scripts/gun_grip_data.gd")

const GRIP_NAME_PATTERNS := ["foregrip", "handguard", "grip", "pistolgrip", "fore_grip"]
const RIGHT_GRIP_PATTERNS := ["pistolgrip", "grip_r", "rightgrip", "mainhandle"]

func _init() -> void:
	var glb_path := ""
	var out_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--glb="):
			glb_path = arg.trim_prefix("--glb=")
		elif arg.begins_with("--out="):
			out_path = arg.trim_prefix("--out=")
	if glb_path.is_empty() or out_path.is_empty():
		push_error("[compute_grip_points] usage: --glb=res://... --out=res://...")
		quit(1)
		return
	var scene: PackedScene = ResourceLoader.load(glb_path) as PackedScene
	if scene == null:
		push_error("[compute_grip_points] could not load %s" % glb_path)
		quit(1)
		return
	var root := scene.instantiate()
	var left := _find_best_match(root, GRIP_NAME_PATTERNS, RIGHT_GRIP_PATTERNS, false)
	var right := _find_best_match(root, RIGHT_GRIP_PATTERNS, [], true)
	if left == null and right == null:
		push_error("[compute_grip_points] FAIL: no mesh matched grip name patterns in %s — rename the mesh or add markers manually" % glb_path)
		root.free()
		quit(1)
		return
	var data := GripDataScript.new()
	if left != null:
		var l := _measure_mesh(left)
		data.left_center = l.center
		data.left_axis = l.axis
		data.left_radius = l.radius
	else:
		push_warning("[compute_grip_points] no foregrip/handguard mesh found — left hand target NOT updated, keep the existing constant")
	if right != null:
		var r := _measure_mesh(right)
		data.right_center = r.center
		data.right_axis = r.axis
		data.right_radius = r.radius
	else:
		push_warning("[compute_grip_points] no pistol-grip mesh found — right hand target NOT updated, keep the existing constant")
	var err := ResourceSaver.save(data, out_path)
	if err != OK:
		push_error("[compute_grip_points] save failed: %s" % err)
		root.free()
		quit(1)
		return
	print("[compute_grip_points] OK: %s -> %s  left=%s r=%.3f  right=%s r=%.3f" % [
		glb_path, out_path, data.left_center, data.left_radius, data.right_center, data.right_radius])
	root.free()
	quit(0)


## Walk the tree for a MeshInstance3D whose own name or parent chain
## matches one of `include` patterns and none of `exclude` (so the
## pistol-grip mesh is never picked up as the foregrip and vice versa).
func _find_best_match(node: Node, include: Array, exclude: Array, require_include: bool) -> MeshInstance3D:
	var found: MeshInstance3D = null
	_walk(node, include, exclude, func(mi): found = mi)
	return found


func _walk(node: Node, include: Array, exclude: Array, on_match: Callable) -> void:
	if node is MeshInstance3D:
		var n := String(node.name).to_lower()
		var hit := false
		for p in include:
			if n.contains(p):
				hit = true
				break
		var excluded := false
		for p in exclude:
			if n.contains(p):
				excluded = true
				break
		if hit and not excluded:
			on_match.call(node as MeshInstance3D)
	for child in node.get_children():
		_walk(child, include, exclude, on_match)


## Returns {center: Vector3, axis: Vector3, radius: float}, all in the
## MeshInstance3D's OWN parent-relative... actually computed in the
## mesh instance's local space then transformed to the GLB root's
## local space via node.transform, so every gun's grip data lives in
## the same space fpv_bs_rig.gd already uses for HP_GUN / hp_foregrip.
func _measure_mesh(mi: MeshInstance3D) -> Dictionary:
	var verts: PackedVector3Array = _collect_vertices(mi.mesh)
	if verts.is_empty():
		return {"center": Vector3.ZERO, "axis": Vector3.UP, "radius": 0.01}
	# Local space -> GLB-root space (same space the rest of the
	# weapon's hardpoints are authored in).
	var to_root := mi.transform
	var pts: PackedVector3Array = PackedVector3Array()
	for v in verts:
		pts.append(to_root * v)
	var centroid := Vector3.ZERO
	for p in pts:
		centroid += p
	centroid /= pts.size()
	# Covariance matrix (symmetric 3x3), as three Vector3 rows.
	var cxx := 0.0
	var cxy := 0.0
	var cxz := 0.0
	var cyy := 0.0
	var cyz := 0.0
	var czz := 0.0
	for p in pts:
		var d := p - centroid
		cxx += d.x * d.x
		cxy += d.x * d.y
		cxz += d.x * d.z
		cyy += d.y * d.y
		cyz += d.y * d.z
		czz += d.z * d.z
	var n := float(pts.size())
	var row0 := Vector3(cxx, cxy, cxz) / n
	var row1 := Vector3(cxy, cyy, cyz) / n
	var row2 := Vector3(cxz, cyz, czz) / n
	# Power iteration for the dominant eigenvector (the grip's long
	# axis) — 40 iterations is overkill for a 3x3 but it's cheap and
	# this tool runs once per weapon, offline, not per frame.
	var axis := Vector3(1.0, 1.0, 1.0).normalized()
	for i in range(40):
		var next := Vector3(row0.dot(axis), row1.dot(axis), row2.dot(axis))
		if next.length() < 0.000001:
			break
		axis = next.normalized()
	# Radius = mean perpendicular distance from the axis line through
	# centroid (this is what the finger-curl scale should read: see
	# viewmodel_arms.gd FINGER_CURL comment — "a 10 cm finger needs
	# ~3.7 rad total to wrap a 4 cm grip").
	var radius := 0.0
	for p in pts:
		var d := p - centroid
		var perp := d - axis * d.dot(axis)
		radius += perp.length()
	radius /= n
	return {"center": centroid, "axis": axis, "radius": maxf(radius, 0.005)}


func _collect_vertices(mesh: Mesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mesh == null:
		return out
	for surf in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(surf)
		if arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] != null:
			out.append_array(arrays[Mesh.ARRAY_VERTEX])
	return out

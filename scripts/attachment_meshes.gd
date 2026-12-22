## AttachmentMeshes — procedural black/dark-iron low-poly meshes for
## gunsmith attachments (BO6 wave 3, 2026-12-21). One shared builder,
## data per attachment id; mounted by TryHardsFpvBsRig on its measured
## hardpoints. A full 7-slot build stays under ~400 tris (FPV budget
## 5k). Internal ammo types return null — no fake external mesh.
## Origin conventions (rig space, gun along -Z, +Y up):
##   optic  origin on the sight axis, base hangs below
##   muzzle origin at the muzzle tip, body extends -Z
##   laser/grip/stock/mag/barrel origin at their mount point
class_name AttachmentMeshes
extends RefCounted

static var _mat_black: StandardMaterial3D
static var _mat_iron: StandardMaterial3D
static var _mat_glass: StandardMaterial3D
static var _mat_dot: StandardMaterial3D
static var _mat_beam: StandardMaterial3D

static func _mats() -> void:
	if _mat_black != null:
		return
	_mat_black = StandardMaterial3D.new()
	# Black but lit (Patrick 2026-12-22 silhouette fix): metallic
	# capped like tune_viewmodel_material iron — 0.8 metallic on
	# near-black albedo rendered as a void on Compatibility.
	_mat_black.albedo_color = Color(0.10, 0.10, 0.11)
	_mat_black.metallic = 0.45
	_mat_black.roughness = 0.42
	_mat_black.metallic_specular = 0.75
	_mat_black.rim_enabled = true
	_mat_black.rim = 0.5
	_mat_black.rim_tint = 0.3
	_mat_iron = StandardMaterial3D.new()
	_mat_iron.albedo_color = Color(0.14, 0.14, 0.15)
	_mat_iron.metallic = 0.45
	_mat_iron.roughness = 0.4
	_mat_iron.metallic_specular = 0.75
	_mat_iron.rim_enabled = true
	_mat_iron.rim = 0.5
	_mat_iron.rim_tint = 0.3
	_mat_glass = StandardMaterial3D.new()
	_mat_glass.albedo_color = Color(0.08, 0.12, 0.16, 0.28) # dark tinted reflector
	_mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_glass.metallic = 0.85
	_mat_glass.roughness = 0.06
	_mat_glass.metallic_specular = 1.0
	_mat_dot = StandardMaterial3D.new()
	_mat_dot.albedo_color = Color(1.0, 0.08, 0.05)
	_mat_dot.emission_enabled = true
	_mat_dot.emission = Color(1.0, 0.08, 0.05)
	_mat_dot.emission_energy_multiplier = 2.5
	_mat_beam = StandardMaterial3D.new()
	_mat_beam.albedo_color = Color(0.0, 0.85, 1.0, 0.28)
	_mat_beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_beam.emission_enabled = true
	_mat_beam.emission = Color(0.0, 0.85, 1.0)
	_mat_beam.emission_energy_multiplier = 1.6
	_mat_beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

static func _box(parent: Node3D, size: Vector3, pos: Vector3,
		mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	m.material = mat
	mi.mesh = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

## Cylinder along Z (gun axis). radius_top faces -Z after rotation.
static func _cyl_z(parent: Node3D, r_back: float, r_front: float,
		length: float, pos: Vector3, mat: Material, sides := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = r_front
	m.bottom_radius = r_back
	m.height = length
	m.radial_segments = sides
	m.rings = 1
	m.material = mat
	mi.mesh = m
	mi.position = pos
	mi.rotation.x = PI / 2.0 # +Y (top) -> -Z (forward)
	parent.add_child(mi)
	return mi

static func _cyl_y(parent: Node3D, r: float, height: float,
		pos: Vector3, mat: Material, sides := 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = height
	m.radial_segments = sides
	m.rings = 1
	m.material = mat
	mi.mesh = m
	mi.position = pos
	parent.add_child(mi)
	return mi

## Build the mesh for one attachment id, or null when the attachment
## has no external form (ammo internals / none / unknown).
static func build(att_id: String) -> Node3D:
	_mats()
	var root := Node3D.new()
	root.name = "Att_" + att_id
	match att_id:
		"red_dot":
			_box(root, Vector3(0.030, 0.018, 0.055), Vector3(0, -0.030, 0), _mat_iron) # mount
			_box(root, Vector3(0.038, 0.042, 0.060), Vector3(0, 0.0, 0), _mat_black) # housing
			_cyl_z(root, 0.016, 0.016, 0.004, Vector3(0, 0.002, -0.031), _mat_glass, 16)
			_box(root, Vector3(0.003, 0.003, 0.002), Vector3(0, 0.002, 0.028), _mat_dot)
			_cyl_y(root, 0.008, 0.010, Vector3(0, 0.026, 0.010), _mat_iron) # dial
		"holographic":
			_box(root, Vector3(0.034, 0.014, 0.060), Vector3(0, -0.032, 0), _mat_iron)
			_box(root, Vector3(0.042, 0.007, 0.056), Vector3(0, 0.023, 0), _mat_black) # top bar
			_box(root, Vector3(0.005, 0.046, 0.056), Vector3(-0.018, 0, 0), _mat_black)
			_box(root, Vector3(0.005, 0.046, 0.056), Vector3(0.018, 0, 0), _mat_black)
			_box(root, Vector3(0.032, 0.040, 0.003), Vector3(0, 0, -0.016), _mat_glass)
			_box(root, Vector3(0.003, 0.003, 0.002), Vector3(0, 0, -0.018), _mat_dot)
		"magnifier_2x":
			_box(root, Vector3(0.028, 0.030, 0.040), Vector3(0, -0.032, 0.01), _mat_iron)
			_cyl_z(root, 0.020, 0.023, 0.110, Vector3(0, 0, 0), _mat_black, 14)
			_cyl_z(root, 0.018, 0.018, 0.004, Vector3(0, 0, -0.056), _mat_glass, 14)
			_cyl_y(root, 0.009, 0.012, Vector3(0, 0.026, 0.02), _mat_iron)
		"scope_4x":
			_box(root, Vector3(0.026, 0.026, 0.030), Vector3(0, -0.034, 0.05), _mat_iron)
			_box(root, Vector3(0.026, 0.026, 0.030), Vector3(0, -0.034, -0.05), _mat_iron)
			_cyl_z(root, 0.017, 0.017, 0.200, Vector3(0, 0, 0), _mat_black, 14)
			_cyl_z(root, 0.017, 0.026, 0.045, Vector3(0, 0, -0.115), _mat_black, 14) # objective
			_cyl_z(root, 0.022, 0.022, 0.004, Vector3(0, 0, -0.138), _mat_glass, 14)
			_cyl_z(root, 0.021, 0.017, 0.035, Vector3(0, 0, 0.112), _mat_iron, 14) # ocular
			_cyl_y(root, 0.013, 0.022, Vector3(0, 0.026, 0.0), _mat_iron) # turret
		"suppressor":
			_cyl_z(root, 0.021, 0.021, 0.170, Vector3(0, 0, -0.085), _mat_black, 14)
			_cyl_z(root, 0.023, 0.023, 0.018, Vector3(0, 0, -0.012), _mat_iron, 14)
			_cyl_z(root, 0.019, 0.019, 0.010, Vector3(0, 0, -0.172), _mat_iron, 14)
		"compensator":
			_cyl_z(root, 0.017, 0.015, 0.055, Vector3(0, 0, -0.028), _mat_iron, 12)
			for i in 3: # top ports
				_box(root, Vector3(0.020, 0.006, 0.008),
					Vector3(0, 0.016, -0.018 - i * 0.014), _mat_black)
		"muzzle_brake":
			_cyl_z(root, 0.019, 0.019, 0.060, Vector3(0, 0, -0.030), _mat_iron, 12)
			for side in [-1.0, 1.0]:
				_box(root, Vector3(0.006, 0.014, 0.030),
					Vector3(side * 0.019, 0, -0.035), _mat_black)
		"flash_hider":
			_cyl_z(root, 0.014, 0.017, 0.045, Vector3(0, 0, -0.023), _mat_iron, 12)
			for i in 4:
				var a := TAU * float(i) / 4.0 + PI / 4.0
				_box(root, Vector3(0.005, 0.005, 0.022),
					Vector3(cos(a) * 0.013, sin(a) * 0.013, -0.055), _mat_iron)
		"laser_sight", "tac_laser":
			_box(root, Vector3(0.024, 0.028, 0.055), Vector3.ZERO, _mat_black)
			_cyl_z(root, 0.007, 0.007, 0.008, Vector3(0, 0.004, -0.030), _mat_iron, 10)
			_box(root, Vector3(0.004, 0.004, 0.002), Vector3(0, 0.004, -0.035), _mat_beam)
			if att_id == "tac_laser": # visible beam, hip-fire read
				_box(root, Vector3(0.0025, 0.0025, 0.55),
					Vector3(0, 0.004, -0.31), _mat_beam)
		"vertical_grip":
			_box(root, Vector3(0.030, 0.014, 0.045), Vector3(0, 0.004, 0), _mat_iron)
			_box(root, Vector3(0.028, 0.085, 0.034), Vector3(0, -0.045, 0.006),
				_mat_black, Vector3(0.18, 0, 0))
		"angled_grip":
			_box(root, Vector3(0.030, 0.014, 0.060), Vector3(0, 0.004, 0), _mat_iron)
			_box(root, Vector3(0.028, 0.055, 0.030), Vector3(0, -0.028, -0.012),
				_mat_black, Vector3(0.65, 0, 0))
		"stippled_grip":
			_box(root, Vector3(0.034, 0.012, 0.085), Vector3(0, -0.002, 0), _mat_iron)
		"extended_mag":
			_box(root, Vector3(0.032, 0.110, 0.052), Vector3(0, -0.048, -0.006),
				_mat_black, Vector3(-0.22, 0, 0))
			_box(root, Vector3(0.036, 0.016, 0.058), Vector3(0, -0.104, -0.018),
				_mat_iron, Vector3(-0.22, 0, 0))
		"fast_mag":
			_box(root, Vector3(0.038, 0.030, 0.062), Vector3(0, -0.030, -0.002),
				_mat_iron, Vector3(-0.18, 0, 0)) # pull band
			_box(root, Vector3(0.036, 0.014, 0.058), Vector3(0, -0.068, -0.010),
				_mat_black, Vector3(-0.18, 0, 0))
		"tactical_stock":
			_box(root, Vector3(0.032, 0.022, 0.100), Vector3(0, 0.016, 0.015), _mat_black)
			_box(root, Vector3(0.034, 0.065, 0.016), Vector3(0, -0.006, 0.072), _mat_iron)
		"lightweight_stock":
			_box(root, Vector3(0.026, 0.020, 0.120), Vector3(0, 0.008, 0.02), _mat_iron)
			_box(root, Vector3(0.028, 0.060, 0.014), Vector3(0, -0.012, 0.085), _mat_black)
		"heavy_stock":
			_box(root, Vector3(0.042, 0.042, 0.120), Vector3(0, 0.010, 0.02), _mat_black)
			_box(root, Vector3(0.044, 0.090, 0.024), Vector3(0, -0.014, 0.088), _mat_iron)
		"long_barrel":
			_cyl_z(root, 0.013, 0.012, 0.140, Vector3(0, 0, -0.070), _mat_iron, 12)
		"short_barrel":
			_cyl_z(root, 0.016, 0.015, 0.050, Vector3(0, 0, 0.025), _mat_black, 12)
		"heavy_barrel":
			_cyl_z(root, 0.019, 0.017, 0.120, Vector3(0, 0, -0.020), _mat_black, 12)
		_:
			root.free()
			return null
	return root

## Triangle count of a built attachment (budget proof for tests).
static func tri_count(root: Node) -> int:
	var total := 0
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mesh := (n as MeshInstance3D).mesh
			for surf in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(surf)
				var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				if idx.size() > 0:
					total += idx.size() / 3
				else:
					total += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		for c in n.get_children():
			stack.append(c)
	return total

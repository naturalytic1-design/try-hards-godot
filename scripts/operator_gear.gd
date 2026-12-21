## OperatorGear — code-built Warzone/BO6-style operator kit
## (FAST helmet + goggles/mask/headset, plate-carrier vest with
## mag/admin/radio pouches, assault backpack) skinned to the UAL
## mannequin in bind-pose space (+Z = front, T-pose, 1.83 m).
##
## Why code-built: no CC0 helmet/vest/backpack geometry exists in
## the repo (Iron Rift operator is banked, do-not-wire; the CC0
## Military Character Kit needs a Patrick Sketchfab download).
## Every dimension below is seated on MEASURED mannequin bounds
## (tools/operator_probe.gd): head x±0.087 y1.55-1.83 z-0.112..0.118,
## chest x±0.172 z-0.164..0.129, waist x±0.162, pelvis x±0.137,
## shoulder top y~1.52. A sourced CC0 part later replaces a slot
## via OutfitData.slot_mesh_paths with no code change.
##
## Budget: whole kit 5-8k tris, 2-3 bones per slot (helmet
## Head/neck_01, vest spine_01/02/03, pack spine_02/03), vertex
## colours carry the part palette (outfit slot colour = tint),
## one shared procedural fabric-weave texture (no flat untextured
## surfaces). Gear merges into the bot merged-body mesh as its
## second surface: bots pay 2 draws, owner/lobby use slot meshes.
class_name OperatorGear
extends RefCounted

# Part palette (multiplied by the outfit tint per slot).
const C_OLIVE := Color(0.30, 0.33, 0.22)
const C_OLIVE_DARK := Color(0.20, 0.22, 0.15)
const C_OLIVE_LIGHT := Color(0.42, 0.45, 0.31)
const C_TAN := Color(0.48, 0.40, 0.27)
const C_POLYMER := Color(0.075, 0.075, 0.08)
const C_BLACK_FABRIC := Color(0.11, 0.11, 0.11)
const C_LENS := Color(0.10, 0.16, 0.20)
const C_MAG := Color(0.16, 0.16, 0.17)
const C_PATCH := Color(0.46, 0.41, 0.30)
const C_TAN_DARK := Color(0.37, 0.31, 0.21)
const C_MASK := Color(0.17, 0.18, 0.15)
const C_METAL := Color(0.35, 0.36, 0.38)
const C_PLATE := Color(0.23, 0.26, 0.17)
const C_GLOW := Color(0.55, 0.75, 0.30)

static var _fabric: ImageTexture = null
static var _mesh_cache: Dictionary = {} # bind signature -> {slot: ArrayMesh}

## Procedural fabric weave: 2px plain weave + fibre noise +
## stitch rows + soft value blotches. Near-white so it multiplies
## any outfit colour; repeat-wrapped, mipmapped.
static func fabric_texture() -> ImageTexture:
	if _fabric != null:
		return _fabric
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var weave := 0.035 if ((x >> 1) + (y >> 1)) % 2 == 0 else -0.035
			var fibre := 0.02 * sin(float(x) * 12.9898 + float(y) * 78.233)
			var blotch := 0.045 * sin(float(x) * 0.021 + 1.7) * sin(float(y) * 0.017 + 0.4)
			var v := 0.93 + weave + fibre + blotch
			# Stitch row every 64 px: dark seam + dashed light thread.
			if y % 64 == 0:
				v -= 0.16
			elif y % 64 == 3 and (x / 8) % 2 == 0:
				v += 0.05
			img.set_pixel(x, y, Color(v, v * 0.995, v * 0.98))
	img.generate_mipmaps()
	_fabric = ImageTexture.create_from_image(img)
	return _fabric

## Same TPV rim as WorldModel.TPV_RIM_* (duplicated to avoid a
## class-reference cycle WorldModel <-> OperatorGear).
static func _apply_rim(mat: StandardMaterial3D) -> void:
	mat.rim_enabled = true
	mat.rim = 0.35
	mat.rim_tint = 0.5

static func gear_material(tint: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = tint
	mat.albedo_texture = fabric_texture()
	mat.texture_repeat = 1 # TEXTURE_REPEAT_ENABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.roughness = roughness
	mat.metallic = 0.04
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED # thin shells/panels
	_apply_rim(mat)
	return mat

static func body_material(color: Color, roughness: float, textured: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if textured:
		mat.albedo_texture = fabric_texture()
		mat.texture_repeat = 1 # TEXTURE_REPEAT_ENABLED
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.uv1_scale = Vector3(7.0, 7.0, 1.0)
	mat.roughness = roughness
	_apply_rim(mat)
	return mat

## Build (or fetch cached) gear slot meshes for a skin's bind set.
## bind_index: bone name -> bind index in the mannequin skin.
static func build_slot_meshes(bind_index: Dictionary) -> Dictionary:
	var key := ""
	for bone in ["Head", "neck_01", "spine_01", "spine_02", "spine_03"]:
		key += str(bind_index.get(bone, -1)) + ","
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var out := {
		"hair_helmet": _build_helmet(bind_index),
		"vest": _build_vest(bind_index),
		"backpack": _build_backpack(bind_index),
	}
	_mesh_cache[key] = out
	var total := 0
	for slot in out:
		total += tri_count(out[slot])
	print("[OperatorGear] kit tris=%d helmet=%d vest=%d pack=%d" % [
		total, tri_count(out["hair_helmet"]), tri_count(out["vest"]),
		tri_count(out["backpack"])])
	return out

static func tri_count(mesh: ArrayMesh) -> int:
	var tris := 0
	for s in mesh.get_surface_count():
		tris += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return tris

# --- Accumulator -------------------------------------------------------

class Acc:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var bind_index: Dictionary

	func _init(p_bind_index: Dictionary) -> void:
		bind_index = p_bind_index

	## Weight spec: Dictionary bone->weight, or a mode string:
	## "head_neck" / "spine" / "spine23" blended by bind-space Y.
	func _weight_pairs(spec: Variant, p: Vector3) -> Array:
		if spec is Dictionary:
			var pairs: Array = []
			for bone in spec:
				pairs.append([bone, float(spec[bone])])
			return pairs
		match String(spec):
			"head_neck":
				var t := smoothstep(1.56, 1.66, p.y)
				return [["Head", t], ["neck_01", 1.0 - t]]
			"spine":
				# spine_01 waist -> spine_02 mid -> spine_03 chest.
				var a := smoothstep(1.10, 1.24, p.y)
				var b := smoothstep(1.26, 1.40, p.y)
				return [["spine_01", (1.0 - a) * (1.0 - b)],
					["spine_02", a * (1.0 - b)], ["spine_03", b]]
			"spine23":
				var t := smoothstep(1.14, 1.34, p.y)
				return [["spine_02", 1.0 - t], ["spine_03", t]]
		return [["spine_03", 1.0]]

	func add_vertex(p: Vector3, n: Vector3, uv: Vector2, color: Color,
			spec: Variant) -> int:
		var idx := verts.size()
		verts.append(p)
		normals.append(n.normalized())
		uvs.append(uv)
		colors.append(color)
		var pairs := _weight_pairs(spec, p)
		var total := 0.0
		for pair in pairs:
			total += float(pair[1])
		for k in 4:
			if k < pairs.size():
				bones.append(int(bind_index.get(pairs[k][0], 0)))
				weights.append(float(pairs[k][1]) / maxf(total, 0.0001))
			else:
				bones.append(0)
				weights.append(0.0)
		return idx

	func add_tri(a: int, b: int, c: int) -> void:
		indices.append_array([a, b, c])

	func add_quad(a: int, b: int, c: int, d: int) -> void:
		# a-b-c-d around the quad.
		indices.append_array([a, b, c, a, c, d])

	## Merge a PrimitiveMesh under a transform.
	func add_primitive(mesh: PrimitiveMesh, xform: Transform3D, color: Color,
			spec: Variant, uv_scale: float = 3.0) -> void:
		var arrays := mesh.get_mesh_arrays()
		var src_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var src_n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var src_uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var src_i: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var n_basis := xform.basis.inverse().transposed()
		var base := verts.size()
		for i in src_v.size():
			var p := xform * src_v[i]
			var uv := src_uv[i] * uv_scale if i < src_uv.size() else Vector2.ZERO
			add_vertex(p, n_basis * src_n[i], uv, color, spec)
		if src_i.is_empty():
			for i in src_v.size():
				indices.append(base + i)
		else:
			for i in src_i:
				indices.append(base + i)

	func box(center: Vector3, size: Vector3, color: Color, spec: Variant,
			rot := Vector3.ZERO, uv_scale := 3.0) -> void:
		var mesh := BoxMesh.new()
		mesh.size = size
		add_primitive(mesh, Transform3D(Basis.from_euler(rot), center),
			color, spec, uv_scale)

	## Soft fabric box: subdivided cube projected to a rounded box.
	func rounded_box(center: Vector3, size: Vector3, radius: float,
			color: Color, spec: Variant, rot := Vector3.ZERO,
			subdiv := 3, uv_scale := 3.0) -> void:
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.subdivide_width = subdiv
		mesh.subdivide_height = subdiv
		mesh.subdivide_depth = subdiv
		var arrays := mesh.get_mesh_arrays()
		var src_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var src_uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var src_i: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var half := size * 0.5
		var inner := Vector3(maxf(half.x - radius, 0.0),
			maxf(half.y - radius, 0.0), maxf(half.z - radius, 0.0))
		var basis := Basis.from_euler(rot)
		var base := verts.size()
		for i in src_v.size():
			var p := src_v[i]
			var clamped := Vector3(clampf(p.x, -inner.x, inner.x),
				clampf(p.y, -inner.y, inner.y), clampf(p.z, -inner.z, inner.z))
			var d := p - clamped
			var n_local := d.normalized() if d.length() > 0.0001 else Vector3.UP
			var rounded := clamped + n_local * radius
			add_vertex(center + basis * rounded, basis * n_local,
				src_uv[i] * uv_scale, color, spec)
		for i in src_i:
			indices.append(base + i)

	func ellipsoid(center: Vector3, radii: Vector3, color: Color,
			spec: Variant, rot := Vector3.ZERO, segs := 16, rings := 10,
			uv_scale := 3.0) -> void:
		var mesh := SphereMesh.new()
		mesh.radius = 1.0
		mesh.height = 2.0
		mesh.radial_segments = segs
		mesh.rings = rings
		var basis := Basis.from_euler(rot) * Basis.from_scale(radii)
		add_primitive(mesh, Transform3D(basis, center), color, spec, uv_scale)

	func cylinder(center: Vector3, radius: float, height: float,
			color: Color, spec: Variant, rot := Vector3.ZERO, segs := 12,
			top_radius := -1.0, uv_scale := 3.0, caps := true) -> void:
		var mesh := CylinderMesh.new()
		mesh.cap_top = caps
		mesh.cap_bottom = caps
		mesh.top_radius = radius if top_radius < 0.0 else top_radius
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = segs
		add_primitive(mesh, Transform3D(Basis.from_euler(rot), center),
			color, spec, uv_scale)

	func torus(center: Vector3, inner_r: float, outer_r: float,
			color: Color, spec: Variant, rot := Vector3.ZERO,
			rings := 14, ring_segs := 8) -> void:
		var mesh := TorusMesh.new()
		mesh.inner_radius = inner_r
		mesh.outer_radius = outer_r
		mesh.rings = rings
		mesh.ring_segments = ring_segs
		add_primitive(mesh, Transform3D(Basis.from_euler(rot), center),
			color, spec)

	## Box stretched between two points (straps, rails, antenna stays).
	func strap(p1: Vector3, p2: Vector3, width: float, thickness: float,
			color: Color, spec: Variant, width_hint := Vector3.RIGHT) -> void:
		var dir := (p2 - p1)
		var len := dir.length()
		if len < 0.0001:
			return
		dir /= len
		var side := width_hint.cross(dir)
		if side.length() < 0.001:
			side = Vector3.UP.cross(dir)
		side = side.normalized()
		var up := dir.cross(side).normalized()
		# Columns: width axis, thickness axis, length axis.
		var basis := Basis(side, up, dir)
		var mesh := BoxMesh.new()
		mesh.size = Vector3(width, thickness, len)
		add_primitive(mesh, Transform3D(basis, (p1 + p2) * 0.5), color, spec)

	## Tube along a polyline (hydration hose, mic boom, cords).
	func tube(points: Array, radius: float, color: Color, spec: Variant,
			segs := 6) -> void:
		var rings_idx: Array = []
		var prev_side := Vector3.RIGHT
		for i in points.size():
			var p: Vector3 = points[i]
			var tangent: Vector3
			if i == 0:
				tangent = (points[1] - p).normalized()
			elif i == points.size() - 1:
				tangent = (p - points[i - 1]).normalized()
			else:
				tangent = (points[i + 1] - points[i - 1]).normalized()
			var side := prev_side - tangent * prev_side.dot(tangent)
			if side.length() < 0.01:
				side = Vector3.UP - tangent * tangent.y
			side = side.normalized()
			prev_side = side
			var up := tangent.cross(side).normalized()
			var ring: Array = []
			for s in segs:
				var a := TAU * float(s) / float(segs)
				var n := side * cos(a) + up * sin(a)
				ring.append(add_vertex(p + n * radius, n,
					Vector2(float(s) / segs * 2.0, float(i)), color, spec))
			rings_idx.append(ring)
		for i in rings_idx.size() - 1:
			for s in segs:
				var s2 := (s + 1) % segs
				add_quad(rings_idx[i][s], rings_idx[i][s2],
					rings_idx[i + 1][s2], rings_idx[i + 1][s])

	## Grid surface from rows of [point, normal, uv]; flip reverses winding.
	func grid(rows: Array, color: Color, spec: Variant, flip := false) -> Array:
		var idx_rows: Array = []
		for row in rows:
			var idx_row: Array = []
			for cell in row:
				idx_row.append(add_vertex(cell[0], cell[1], cell[2], color, spec))
			idx_rows.append(idx_row)
		for r in idx_rows.size() - 1:
			for c in idx_rows[r].size() - 1:
				if flip:
					add_quad(idx_rows[r][c], idx_rows[r + 1][c],
						idx_rows[r + 1][c + 1], idx_rows[r][c + 1])
				else:
					add_quad(idx_rows[r][c], idx_rows[r][c + 1],
						idx_rows[r + 1][c + 1], idx_rows[r + 1][c])
		return idx_rows

	func build() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

# --- Helmet ------------------------------------------------------------

static func _ellipsoid_point(center: Vector3, radii: Vector3,
		theta: float, phi: float) -> Array:
	# theta azimuth from +Z (front), phi from +Y (top).
	var d := Vector3(sin(phi) * sin(theta), cos(phi), sin(phi) * cos(theta))
	var p := center + Vector3(d.x * radii.x, d.y * radii.y, d.z * radii.z)
	var n := Vector3(d.x / radii.x, d.y / radii.y, d.z / radii.z).normalized()
	return [p, n]

static func _build_helmet(bind_index: Dictionary) -> ArrayMesh:
	var acc := Acc.new(bind_index)
	var head := {"Head": 1.0}
	# FAST shell: high-cut sides, brow rim front, low occiput back.
	var center := Vector3(0, 1.702, -0.006)
	var radii := Vector3(0.108, 0.140, 0.137)
	var segs := 24
	var rows_n := 7
	var outer_rows: Array = []
	var inner_rows: Array = []
	for r in rows_n:
		var outer_row: Array = []
		var inner_row: Array = []
		for s in segs + 1:
			var theta := TAU * float(s) / float(segs)
			# Rim polar angle: front 1.38, side 1.62, back 1.86 rad.
			var rim := 1.62 - 0.24 * cos(theta)
			var phi := rim * float(r) / float(rows_n - 1)
			phi = maxf(phi, 0.06)
			var pn := _ellipsoid_point(center, radii, theta, phi)
			# Slight rim flare on the last row.
			var flare := 1.0 + 0.035 * smoothstep(0.8, 1.0, float(r) / float(rows_n - 1))
			var p: Vector3 = center + (pn[0] - center) * flare
			outer_row.append([p, pn[1], Vector2(float(s) / segs * 6.0, float(r) / rows_n * 2.0)])
			inner_row.append([center + (pn[0] - center) * 0.93, -pn[1],
				Vector2(float(s) / segs * 6.0, float(r) / rows_n * 2.0)])
		outer_rows.append(outer_row)
		inner_rows.append(inner_row)
	var outer_idx := acc.grid(outer_rows, C_OLIVE, head)
	# Rim band joining outer/inner last rows.
	var rim_outer: Array = outer_rows[rows_n - 1]
	var rim_inner: Array = inner_rows[rows_n - 1]
	var rim_rows: Array = [[], []]
	for s in segs + 1:
		rim_rows[0].append([rim_outer[s][0], Vector3.DOWN, Vector2(float(s) / segs * 6.0, 0)])
		rim_rows[1].append([rim_inner[s][0], Vector3.DOWN, Vector2(float(s) / segs * 6.0, 0.2)])
	acc.grid(rim_rows, C_OLIVE_DARK, head)
	# Crown cap fan (first row is a near-pole ring).
	var pole := acc.add_vertex(center + Vector3(0, radii.y, 0), Vector3.UP,
		Vector2(0.5, 0), C_OLIVE, head)
	for s in segs:
		acc.add_tri(pole, outer_idx[0][s + 1], outer_idx[0][s])
	# Velcro panels: crown + both sides (lighter, reads as kit).
	acc.box(Vector3(0, 1.838, -0.02), Vector3(0.068, 0.008, 0.088), C_OLIVE_LIGHT, head,
		Vector3(0.12, 0, 0))
	for side in [-1.0, 1.0]:
		acc.box(Vector3(side * 0.107, 1.745, -0.01), Vector3(0.008, 0.042, 0.085),
			C_OLIVE_LIGHT, head, Vector3(0, 0, side * -0.18))
		# ARC rail segments following the shell curve.
		for i in 3:
			var z := 0.055 - float(i) * 0.055
			acc.box(Vector3(side * 0.109, 1.698 - float(i) * 0.006, z),
				Vector3(0.014, 0.030, 0.052), C_POLYMER, head,
				Vector3(0.10, side * (0.25 - float(i) * 0.22), 0))
		# Headset ear cup + cushion + mount arm to rail.
		acc.cylinder(Vector3(side * 0.102, 1.648, -0.004), 0.044, 0.034,
			C_POLYMER, head, Vector3(0, 0, PI / 2.0), 12)
		acc.torus(Vector3(side * 0.088, 1.648, -0.004), 0.026, 0.042,
			C_BLACK_FABRIC, head, Vector3(0, PI / 2.0, 0), 10, 5)
		acc.box(Vector3(side * 0.104, 1.688, -0.004), Vector3(0.012, 0.045, 0.020),
			C_POLYMER, head)
	# NVG shroud + mount stub on the brow.
	acc.box(Vector3(0, 1.752, 0.116), Vector3(0.058, 0.075, 0.020), C_POLYMER,
		head, Vector3(-0.28, 0, 0))
	acc.box(Vector3(0, 1.760, 0.132), Vector3(0.034, 0.030, 0.026), C_POLYMER,
		head, Vector3(-0.28, 0, 0))
	acc.cylinder(Vector3(0, 1.782, 0.138), 0.009, 0.040, C_METAL, head,
		Vector3(0, 0, PI / 2.0), 10)
	# Bungee cords shroud -> shell sides.
	for side in [-1.0, 1.0]:
		acc.tube([Vector3(side * 0.028, 1.745, 0.122),
			Vector3(side * 0.075, 1.725, 0.095),
			Vector3(side * 0.100, 1.705, 0.045)], 0.0035, C_BLACK_FABRIC, head, 6)
	# Rear counterweight pouch + IR strobe.
	acc.rounded_box(Vector3(0, 1.672, -0.138), Vector3(0.105, 0.085, 0.038),
		0.016, C_OLIVE_DARK, head, Vector3(0.18, 0, 0), 3)
	acc.box(Vector3(0.045, 1.792, -0.085), Vector3(0.034, 0.020, 0.045),
		C_POLYMER, head, Vector3(0.5, 0, 0))
	acc.box(Vector3(0.045, 1.800, -0.096), Vector3(0.020, 0.008, 0.020),
		C_LENS, head, Vector3(0.5, 0, 0))
	# Goggles: lens band + frame + elastic strap around the shell.
	_goggle_band(acc, head)
	# Lower-face mask shell (balaclava) under the goggles.
	var mask_center := Vector3(0, 1.662, 0.008)
	var mask_radii := Vector3(0.097, 0.116, 0.121)
	var mask_rows: Array = []
	var mask_segs := 18
	for r in 6:
		var row: Array = []
		for s in mask_segs + 1:
			var theta := lerpf(-2.2, 2.2, float(s) / float(mask_segs))
			var phi_top := 1.34 + 0.34 * smoothstep(0.4, 2.2, absf(theta))
			var phi := lerpf(phi_top, 3.05, float(r) / 5.0)
			var pn := _ellipsoid_point(mask_center, mask_radii, theta, phi)
			row.append([pn[0], pn[1], Vector2(float(s) / mask_segs * 4.0, float(r))])
		mask_rows.append(row)
	acc.grid(mask_rows, C_MASK, "head_neck")
	# Nose bridge pad + mask top seam.
	acc.box(Vector3(0, 1.678, 0.112), Vector3(0.034, 0.030, 0.016), C_MASK,
		head, Vector3(-0.3, 0, 0))
	# Chin strap: cups -> chin cup + buckle.
	for side in [-1.0, 1.0]:
		acc.tube([Vector3(side * 0.096, 1.630, 0.010),
			Vector3(side * 0.070, 1.580, 0.045),
			Vector3(side * 0.026, 1.556, 0.062)], 0.006, C_BLACK_FABRIC,
			"head_neck", 6)
	acc.rounded_box(Vector3(0, 1.550, 0.064), Vector3(0.055, 0.026, 0.030),
		0.010, C_BLACK_FABRIC, "head_neck", Vector3(-0.4, 0, 0), 2)
	# Neck gaiter: closes mask-to-collar skin gap.
	acc.ellipsoid(Vector3(0, 1.538, -0.014), Vector3(0.106, 0.092, 0.136),
		C_MASK, {"neck_01": 0.82, "Head": 0.18}, Vector3(0.06, 0, 0), 14, 8)
	# Mic boom from left cup to mouth corner.
	acc.tube([Vector3(0.100, 1.640, 0.020), Vector3(0.088, 1.612, 0.075),
		Vector3(0.052, 1.600, 0.108)], 0.004, C_POLYMER, head, 6)
	acc.box(Vector3(0.044, 1.600, 0.112), Vector3(0.026, 0.016, 0.014),
		C_POLYMER, head, Vector3(0, 0.5, 0))
	return acc.build()

static func _goggle_band(acc: Acc, head: Dictionary) -> void:
	# Ellipse band around the eyes: lens front, frame sides, strap back.
	var center := Vector3(0, 0, -0.002)
	var rx := 0.103
	var rz := 0.125
	var segs := 36
	var y_top := 1.752
	var y_bot := 1.678
	# Build in azimuth runs so lens/frame/strap get own colours.
	var runs := [
		[-0.82, 0.82, C_LENS], [0.82, 1.85, C_POLYMER],
		[-1.85, -0.82, C_POLYMER], [1.85, PI, C_BLACK_FABRIC],
		[-PI, -1.85, C_BLACK_FABRIC],
	]
	for run in runs:
		var a0: float = run[0]
		var a1: float = run[1]
		var color: Color = run[2]
		var n := maxi(2, int(absf(a1 - a0) / TAU * float(segs)))
		var is_strap := absf(a0) > 1.8
		var top := 1.730 if is_strap else y_top
		var bot := 1.700 if is_strap else y_bot
		var rows: Array = [[], [], []]
		for s in n + 1:
			var theta := lerpf(a0, a1, float(s) / float(n))
			var p := Vector3(center.x + rx * sin(theta), 0, center.z + rz * cos(theta))
			var nrm := Vector3(sin(theta) / rx, 0, cos(theta) / rz).normalized()
			# Lens bulges forward at centre.
			var bulge := 1.0 + (0.05 * cos(theta) if color == C_LENS else 0.0)
			var outer := Vector3(p.x * bulge, 0, center.z + (p.z - center.z) * bulge)
			rows[0].append([outer + Vector3(0, top, 0), nrm, Vector2(float(s), 0)])
			rows[1].append([outer + Vector3(0, (top + bot) * 0.5, 0), nrm, Vector2(float(s), 0.5)])
			rows[2].append([outer + Vector3(0, bot, 0), nrm, Vector2(float(s), 1)])
		acc.grid(rows, color, head)
	# Frame brow bar + nose notch bridge.
	acc.box(Vector3(0, 1.758, 0.112), Vector3(0.120, 0.014, 0.030), C_POLYMER,
		head, Vector3(-0.15, 0, 0))

# --- Vest --------------------------------------------------------------

## Torso ellipse profile by height: [y, rx, rz] measured bounds + ease.
const TORSO_PROFILE := [
	[1.04, 0.150, 0.118], [1.14, 0.164, 0.126], [1.26, 0.176, 0.134],
	[1.36, 0.180, 0.137], [1.46, 0.168, 0.128],
]
const TORSO_CZ := -0.012

static func _torso_radii(y: float) -> Vector2:
	for i in TORSO_PROFILE.size() - 1:
		var a: Array = TORSO_PROFILE[i]
		var b: Array = TORSO_PROFILE[i + 1]
		if y <= float(b[0]):
			var t := clampf((y - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
			return Vector2(lerpf(a[1], b[1], t), lerpf(a[2], b[2], t))
	var last: Array = TORSO_PROFILE[TORSO_PROFILE.size() - 1]
	return Vector2(last[1], last[2])

static func _torso_point(theta: float, y: float, outset: float) -> Array:
	var radii := _torso_radii(y)
	var rx := radii.x + outset
	var rz := radii.y + outset
	var p := Vector3(rx * sin(theta), y, TORSO_CZ + rz * cos(theta))
	var n := Vector3(sin(theta) / rx, 0, cos(theta) / rz).normalized()
	return [p, n]

## Curved plate panel with thickness, top edge dipping at corners.
static func _plate_panel(acc: Acc, theta0: float, theta1: float,
		y_bot: float, y_top: float, outset: float, thickness: float,
		color: Color, top_dip := 0.0, with_inner := true) -> void:
	var cols := 12
	var rows_n := 5
	var outer_rows: Array = []
	var inner_rows: Array = []
	for r in rows_n:
		var outer_row: Array = []
		var inner_row: Array = []
		for c in cols + 1:
			var t := float(c) / float(cols)
			var theta := lerpf(theta0, theta1, t)
			var dip := top_dip * pow(absf(t - 0.5) * 2.0, 2.0)
			var y := lerpf(y_bot, y_top - dip, float(r) / float(rows_n - 1))
			var pn := _torso_point(theta, y, outset)
			outer_row.append([pn[0], pn[1], Vector2(t * 5.0, float(r))])
			inner_row.append([pn[0] - pn[1] * thickness, -pn[1],
				Vector2(t * 5.0, float(r))])
		outer_rows.append(outer_row)
		inner_rows.append(inner_row)
	acc.grid(outer_rows, color, "spine")
	if with_inner:
		acc.grid(inner_rows, C_OLIVE_DARK, "spine", true)
	# Edge strips: top + bottom + both sides.
	for edge in [[outer_rows[0], inner_rows[0]], [outer_rows[rows_n - 1], inner_rows[rows_n - 1]]]:
		var rows: Array = [[], []]
		for c in cols + 1:
			rows[0].append([edge[0][c][0], Vector3.DOWN, Vector2(float(c), 0)])
			rows[1].append([edge[1][c][0], Vector3.DOWN, Vector2(float(c), 0.2)])
		acc.grid(rows, C_OLIVE_DARK, "spine")

static func _molle_rows(acc: Acc, theta0: float, theta1: float,
		y_start: float, count: int, outset: float, color: Color) -> void:
	for i in count:
		var y := y_start + float(i) * 0.028
		var rows: Array = [[], []]
		var cols := 12
		for c in cols + 1:
			var theta := lerpf(theta0, theta1, float(c) / float(cols))
			var pn := _torso_point(theta, y, outset)
			rows[0].append([pn[0] + Vector3(0, 0.009, 0), pn[1], Vector2(float(c), 0)])
			rows[1].append([pn[0] - Vector3(0, 0.009, 0), pn[1], Vector2(float(c), 0.3)])
		acc.grid(rows, color, "spine")

static func _build_vest(bind_index: Dictionary) -> ArrayMesh:
	var acc := Acc.new(bind_index)
	# Front + back plate carriers, cummerbund sides.
	_plate_panel(acc, -1.18, 1.18, 1.075, 1.445, 0.012, 0.030, C_PLATE, 0.045)
	_plate_panel(acc, PI - 1.18, PI + 1.18, 1.075, 1.445, 0.012, 0.030, C_PLATE, 0.045)
	_plate_panel(acc, 1.12, PI - 1.12, 1.085, 1.255, 0.010, 0.020, C_OLIVE_DARK, 0.0, false)
	_plate_panel(acc, -(PI - 1.12), -1.12, 1.085, 1.255, 0.010, 0.020, C_OLIVE_DARK, 0.0, false)
	# MOLLE webbing: front below pouches, back panel rows.
	_molle_rows(acc, -0.95, 0.95, 1.095, 2, 0.016, C_OLIVE_DARK)
	_molle_rows(acc, PI - 0.95, PI + 0.95, 1.14, 6, 0.016, C_OLIVE_DARK)
	# Shoulder straps + pads over the traps, front plate to back plate.
	for side in [-1.0, 1.0]:
		var x: float = side * 0.105
		var path := [Vector3(x, 1.425, 0.108), Vector3(x, 1.495, 0.062),
			Vector3(x, 1.528, -0.008), Vector3(x, 1.495, -0.082),
			Vector3(x, 1.425, -0.128)]
		for i in path.size() - 1:
			acc.strap(path[i], path[i + 1], 0.072, 0.020, C_OLIVE, "spine",
				Vector3.RIGHT)
		# Pad sleeve on top + adjustment buckle at front.
		acc.rounded_box(Vector3(x, 1.532, -0.008), Vector3(0.088, 0.030, 0.150),
			0.013, C_OLIVE_DARK, "spine", Vector3(0.04, 0, 0), 1)
		acc.box(Vector3(x, 1.452, 0.096), Vector3(0.052, 0.040, 0.018),
			C_POLYMER, "spine", Vector3(-0.5, 0, 0))
	# Sternum strap + buckle.
	acc.strap(Vector3(-0.105, 1.438, 0.128), Vector3(0.105, 1.438, 0.128),
		0.024, 0.008, C_BLACK_FABRIC, "spine", Vector3.UP)
	acc.box(Vector3(0.030, 1.438, 0.134), Vector3(0.040, 0.030, 0.014),
		C_POLYMER, "spine")
	# Three open-top mag pouches with mags showing, centre front.
	for i in 3:
		var x := -0.096 + float(i) * 0.096
		var tilt := -x * 1.6 # yaw to follow chest curve
		acc.rounded_box(Vector3(x, 1.185, 0.148), Vector3(0.084, 0.150, 0.048),
			0.016, C_TAN_DARK, "spine", Vector3(0.06, tilt, 0), 2)
		# Elastic retention band + pull tab.
		acc.box(Vector3(x, 1.232, 0.172), Vector3(0.086, 0.026, 0.006),
			C_BLACK_FABRIC, "spine", Vector3(0.06, tilt, 0))
		acc.box(Vector3(x, 1.268, 0.160), Vector3(0.024, 0.034, 0.008),
			C_TAN, "spine", Vector3(0.35, tilt, 0))
		# Magazine body + baseplate peeking above the pouch.
		acc.box(Vector3(x, 1.285, 0.140), Vector3(0.054, 0.085, 0.026),
			C_MAG, "spine", Vector3(0.14, tilt, 0))
		acc.box(Vector3(x, 1.326, 0.134), Vector3(0.058, 0.014, 0.030),
			C_POLYMER, "spine", Vector3(0.14, tilt, 0))
	# Admin pouch upper chest + patch panel + zipper.
	acc.rounded_box(Vector3(0, 1.385, 0.140), Vector3(0.175, 0.095, 0.036),
		0.014, C_OLIVE_DARK, "spine", Vector3(0.05, 0, 0), 1)
	acc.box(Vector3(0, 1.398, 0.160), Vector3(0.110, 0.042, 0.006), C_PATCH,
		"spine", Vector3(0.05, 0, 0))
	acc.box(Vector3(0, 1.362, 0.160), Vector3(0.150, 0.008, 0.006),
		C_POLYMER, "spine", Vector3(0.05, 0, 0))
	# Radio pouch on left cummerbund + whip antenna to shoulder height.
	acc.rounded_box(Vector3(-0.188, 1.195, 0.030), Vector3(0.052, 0.165, 0.095),
		0.016, C_OLIVE_DARK, "spine", Vector3(0, 0.25, 0), 1)
	acc.box(Vector3(-0.196, 1.292, 0.030), Vector3(0.046, 0.036, 0.080),
		C_POLYMER, "spine", Vector3(0, 0.25, 0))
	acc.cylinder(Vector3(-0.205, 1.470, -0.005), 0.0035, 0.34, C_POLYMER,
		"spine", Vector3(0.06, 0, 0.05), 6, 0.0015)
	# Right side: TQ holder + shears handle.
	acc.rounded_box(Vector3(0.188, 1.165, 0.040), Vector3(0.048, 0.110, 0.070),
		0.014, C_TAN, "spine", Vector3(0, -0.25, 0), 1)
	acc.torus(Vector3(0.196, 1.245, 0.055), 0.014, 0.026, C_POLYMER, "spine",
		Vector3(0, 0.4, 0.3), 10, 5)
	# Glow stick + carabiner on the straps.
	acc.cylinder(Vector3(0.105, 1.472, 0.088), 0.008, 0.075, C_GLOW, "spine",
		Vector3(0.5, 0, 0.15), 8)
	acc.torus(Vector3(-0.118, 1.468, 0.082), 0.016, 0.028, C_METAL, "spine",
		Vector3(0.4, 0.3, 0), 10, 5)
	# Drag handle loop at back top.
	acc.tube([Vector3(-0.045, 1.440, -0.150), Vector3(-0.040, 1.495, -0.175),
		Vector3(0.040, 1.495, -0.175), Vector3(0.045, 1.440, -0.150)],
		0.009, C_OLIVE_DARK, "spine", 7)
	# Leg kit: knee pads, cargo pockets, holster, dump pouch —
	# pants read instead of mannequin briefs (Warzone silhouette).
	for side in [-1.0, 1.0]:
		var leg := "l" if side > 0.0 else "r"
		var knee_spec := {"thigh_" + leg: 0.35, "calf_" + leg: 0.65}
		acc.rounded_box(Vector3(side * 0.089, 0.552, 0.072),
			Vector3(0.108, 0.135, 0.048), 0.020, C_OLIVE_DARK, knee_spec,
			Vector3(0.18, 0, 0), 1)
		acc.box(Vector3(side * 0.089, 0.560, 0.098), Vector3(0.070, 0.080, 0.010),
			C_POLYMER, knee_spec, Vector3(0.18, 0, 0))
		acc.ellipsoid(Vector3(side * 0.089, 0.775, -0.002),
			Vector3(0.084, 0.235, 0.094), C_OLIVE_DARK,
			{"thigh_" + leg: 1.0}, Vector3.ZERO, 10, 7)
		acc.rounded_box(Vector3(side * 0.152, 0.795, 0.008),
			Vector3(0.045, 0.165, 0.135), 0.016, C_OLIVE,
			{"thigh_" + leg: 1.0}, Vector3.ZERO, 1)
		acc.box(Vector3(side * 0.176, 0.862, 0.008), Vector3(0.010, 0.045, 0.120),
			C_OLIVE_DARK, {"thigh_" + leg: 1.0})
	# Pistol holster right thigh + dump pouch left rear belt.
	acc.rounded_box(Vector3(-0.166, 0.720, 0.035), Vector3(0.052, 0.175, 0.090),
		0.016, C_OLIVE_DARK, {"thigh_r": 1.0}, Vector3(0.08, 0, 0), 1)
	acc.box(Vector3(-0.172, 0.815, 0.030), Vector3(0.040, 0.045, 0.070),
		C_POLYMER, {"thigh_r": 1.0}, Vector3(0.08, 0, 0))
	acc.rounded_box(Vector3(0.145, 0.975, -0.095), Vector3(0.110, 0.150, 0.075),
		0.024, C_OLIVE_DARK, "spine", Vector3(0.15, -0.4, 0), 1)
	# Pants seat over the mannequin pelvis (no briefs read).
	acc.ellipsoid(Vector3(0, 0.965, -0.008), Vector3(0.152, 0.128, 0.132),
		C_OLIVE_DARK, {"pelvis": 0.72, "spine_01": 0.28}, Vector3.ZERO, 12, 7)
	for side in [-1.0, 1.0]:
		var arm := "l" if side > 0.0 else "r"
		# Deltoid pad + bicep band + elbow pad (bind T-pose arms).
		acc.rounded_box(Vector3(side * 0.215, 1.478, -0.030),
			Vector3(0.115, 0.062, 0.125), 0.024, C_OLIVE_DARK,
			{"upperarm_" + arm: 1.0}, Vector3(0, 0, side * 0.15), 1)
		acc.cylinder(Vector3(side * 0.315, 1.438, -0.058), 0.074, 0.085,
			C_OLIVE_DARK, {"upperarm_" + arm: 1.0}, Vector3(0, 0, PI / 2.0), 12, -1.0, 3.0, false)
		acc.rounded_box(Vector3(side * 0.472, 1.428, -0.108),
			Vector3(0.085, 0.095, 0.045), 0.018, C_OLIVE_DARK,
			{"upperarm_" + arm: 0.45, "lowerarm_" + arm: 0.55},
			Vector3(0, side * 0.2, 0), 1)
		# Boot gaiter + shin guard over the mannequin foot/calf.
		var leg2 := "l" if side > 0.0 else "r"
		acc.cylinder(Vector3(side * 0.089, 0.155, -0.012), 0.064, 0.150,
			C_OLIVE_DARK, {"calf_" + leg2: 1.0}, Vector3(0.05, 0, 0), 12, 0.057, 3.0, false)
		acc.box(Vector3(side * 0.089, 0.165, 0.050), Vector3(0.070, 0.120, 0.014),
			C_POLYMER, {"calf_" + leg2: 1.0}, Vector3(0.08, 0, 0))
	# Belt line under the carrier: webbing + buckle (waist read).
	_plate_panel(acc, -PI, PI, 1.015, 1.075, 0.006, 0.016, C_BLACK_FABRIC, 0.0, false)
	acc.box(Vector3(0, 1.045, 0.122), Vector3(0.055, 0.038, 0.016), C_POLYMER,
		"spine")
	return acc.build()

# --- Backpack ----------------------------------------------------------

static func _build_backpack(bind_index: Dictionary) -> ArrayMesh:
	var acc := Acc.new(bind_index)
	var spec := "spine23"
	# Main assault pack body + top lid + rear/lower/side pockets.
	acc.rounded_box(Vector3(0, 1.205, -0.238), Vector3(0.312, 0.435, 0.172),
		0.056, C_OLIVE, spec, Vector3.ZERO, 2)
	acc.rounded_box(Vector3(0, 1.440, -0.234), Vector3(0.285, 0.090, 0.165),
		0.036, C_OLIVE_DARK, spec, Vector3.ZERO, 2)
	acc.rounded_box(Vector3(0, 1.200, -0.335), Vector3(0.232, 0.290, 0.058),
		0.024, C_OLIVE_DARK, spec, Vector3.ZERO, 2)
	acc.rounded_box(Vector3(0, 0.998, -0.324), Vector3(0.250, 0.140, 0.068),
		0.026, C_OLIVE, spec, Vector3.ZERO, 2)
	for side in [-1.0, 1.0]:
		acc.rounded_box(Vector3(side * 0.182, 1.125, -0.238),
			Vector3(0.068, 0.240, 0.130), 0.026, C_OLIVE_DARK, spec,
			Vector3.ZERO, 2)
		# Side compression strap + buckle.
		acc.box(Vector3(side * 0.219, 1.125, -0.238), Vector3(0.010, 0.030, 0.150),
			C_BLACK_FABRIC, spec)
		acc.box(Vector3(side * 0.221, 1.125, -0.238), Vector3(0.014, 0.042, 0.040),
			C_POLYMER, spec)
	# Rear MOLLE rows + patch + vertical compression straps/buckles.
	for i in 4:
		acc.box(Vector3(0, 1.105 + float(i) * 0.055, -0.368),
			Vector3(0.205, 0.020, 0.008), C_OLIVE, spec)
	acc.box(Vector3(0, 1.360, -0.368), Vector3(0.120, 0.045, 0.008), C_PATCH, spec)
	for side in [-1.0, 1.0]:
		var x: float = side * 0.085
		acc.box(Vector3(x, 1.230, -0.370), Vector3(0.028, 0.430, 0.008),
			C_BLACK_FABRIC, spec)
		acc.box(Vector3(x, 1.045, -0.374), Vector3(0.042, 0.055, 0.016),
			C_POLYMER, spec)
		acc.box(Vector3(x, 1.435, -0.330), Vector3(0.028, 0.008, 0.120),
			C_BLACK_FABRIC, spec)
	# Zipper lines on lid + rear pocket.
	acc.box(Vector3(0, 1.412, -0.318), Vector3(0.270, 0.010, 0.008), C_POLYMER, spec)
	acc.box(Vector3(0, 1.345, -0.368), Vector3(0.215, 0.008, 0.006), C_POLYMER, spec)
	# Bedroll under the pack + retaining straps.
	acc.cylinder(Vector3(0, 0.928, -0.242), 0.055, 0.305, C_OLIVE_DARK, spec,
		Vector3(0, 0, PI / 2.0), 12)
	for side in [-1.0, 1.0]:
		acc.torus(Vector3(side * 0.098, 0.928, -0.242), 0.049, 0.061,
			C_BLACK_FABRIC, spec, Vector3(0, PI / 2.0, 0), 12, 5)
	# Grab handle + hydration hose over the right shoulder to the chest.
	acc.tube([Vector3(-0.050, 1.505, -0.242), Vector3(-0.045, 1.552, -0.242),
		Vector3(0.045, 1.552, -0.242), Vector3(0.050, 1.505, -0.242)],
		0.010, C_OLIVE_DARK, spec, 7)
	acc.tube([Vector3(0.095, 1.490, -0.215), Vector3(0.140, 1.545, -0.110),
		Vector3(0.138, 1.530, 0.010), Vector3(0.120, 1.470, 0.105),
		Vector3(0.098, 1.408, 0.150)], 0.0085, C_OLIVE_DARK, spec, 7)
	acc.cylinder(Vector3(0.096, 1.392, 0.156), 0.011, 0.035, C_POLYMER, spec,
		Vector3(0.5, 0, 0), 8)
	# Whip antenna from pack top-left, tall silhouette.
	acc.cylinder(Vector3(-0.150, 1.660, -0.290), 0.0032, 0.42, C_POLYMER, spec,
		Vector3(-0.10, 0, 0.07), 6, 0.0012)
	acc.cylinder(Vector3(-0.143, 1.465, -0.278), 0.012, 0.045, C_POLYMER, spec,
		Vector3(-0.10, 0, 0.07), 8)
	# Shoulder strap tails from pack top to vest front (connects kit).
	for side in [-1.0, 1.0]:
		acc.strap(Vector3(side * 0.125, 1.475, -0.190),
			Vector3(side * 0.128, 1.520, -0.060), 0.055, 0.014,
			C_OLIVE_DARK, spec, Vector3.RIGHT)
	return acc.build()

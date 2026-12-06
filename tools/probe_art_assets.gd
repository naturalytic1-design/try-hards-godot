## Art probe — verifies every sourced model imports, loads and renders.
## Usage (from the repo root):
##   xvfb-run -a --server-args="-screen 0 1920x1080x24" \
##     ~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 \
##     --path . -s tools/probe_art_assets.gd
## Prints per model: ResourceLoader.exists, load ok, mesh count, triangle
## count, AABB (size + min), whether each surface material has a texture.
## Writes out/art-<name>.png renders (one per model) for eyeballing.
## A SceneTree script, not a GUT test.
extends SceneTree

const MODELS := {
	"rifle": "res://assets/weapons/rifle-quaternius-zombie.glb",
	"pistol": "res://assets/weapons/pistol-kenney.glb",
	"crate": "res://assets/props/kenney-platformer-kit/crate-strong.glb",
	"barrel": "res://assets/props/kenney-survival-kit/barrel.glb",
	"barrier": "res://assets/props/kenney-city-kit-roads/construction-barrier.glb",
	"tower": "res://assets/props/kenney-pirate-kit/tower-complete-small.glb",
}

var _root3d: Node3D
var _camera: Camera3D


func _init() -> void:
	_root3d = Node3D.new()
	root.add_child(_root3d)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.55, 0.85)
	sky_mat.sky_horizon_color = Color(0.75, 0.82, 0.9)
	sky_mat.ground_bottom_color = Color(0.4, 0.38, 0.32)
	sky_mat.ground_horizon_color = Color(0.75, 0.78, 0.8)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	_root3d.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	sun.light_energy = 1.0
	_root3d.add_child(sun)
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.72, 0.7, 0.62)
	var ground := MeshInstance3D.new()
	var gbox := BoxMesh.new()
	gbox.size = Vector3(60.0, 1.0, 60.0)
	ground.mesh = gbox
	ground.material_override = ground_mat
	ground.position = Vector3(0.0, -0.5, 0.0)
	_root3d.add_child(ground)
	_camera = Camera3D.new()
	_camera.fov = 60.0
	_camera.near = 0.05
	_camera.current = true
	_root3d.add_child(_camera)
	call_deferred("_run")


func _mesh_tris(mesh: Mesh) -> int:
	var total := 0
	for s in range(mesh.get_surface_count()):
		var arr: Array = mesh.surface_get_arrays(s)
		if arr.is_empty():
			continue
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var vtx: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if idx != null and not idx.is_empty():
			total += idx.size() / 3
		elif vtx != null and not vtx.is_empty():
			total += vtx.size() / 3
	return total


func _inspect(name: String, path: String) -> Dictionary:
	var exists: bool = ResourceLoader.exists(path)
	var packed: PackedScene = null
	if exists:
		packed = load(path) as PackedScene
	var inst: Node = null
	if packed != null:
		inst = packed.instantiate()
	var meshes: Array[MeshInstance3D] = []
	var tris := 0
	var textured := 0
	var untextured := 0
	if inst != null:
		_root3d.add_child(inst)
		for mi in _find_meshes(inst):
			meshes.append(mi)
			if mi.mesh != null:
				tris += _mesh_tris(mi.mesh)
			for s in range(mi.get_surface_override_material_count()):
				var mat := mi.get_surface_override_material(s)
				if mat == null and mi.mesh != null and s < mi.mesh.get_surface_count():
					mat = mi.mesh.surface_get_material(s)
				if mat is StandardMaterial3D:
					if (mat as StandardMaterial3D).albedo_texture != null:
						textured += 1
					else:
						untextured += 1
	var aabb := AABB()
	if inst != null and not meshes.is_empty():
		var first := true
		for mi in meshes:
			# AABB in the instance's local space: mesh AABB transformed by
			# the mesh node's transform relative to the instance root.
			var xf: Transform3D = inst.get_transform().affine_inverse() * mi.get_global_transform()
			var ma: AABB = xf * mi.mesh.get_aabb() if mi.mesh != null else AABB()
			if first:
				aabb = ma
				first = false
			else:
				aabb = aabb.merge(ma)
	print("[art-probe] %s path=%s exists=%s loaded=%s meshes=%d tris=%d textured_surfaces=%d flat_surfaces=%d aabb_size=%s aabb_min=%s" % [
		name, path, str(exists), str(packed != null), meshes.size(), tris,
		textured, untextured, str(aabb.size), str(aabb.position)])
	return {"name": name, "inst": inst, "aabb": aabb}


func _find_meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for c in node.get_children():
		out.append_array(_find_meshes(c))
	return out


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _run() -> void:
	await _frames(5)
	for name in MODELS:
		var info: Dictionary = _inspect(name, MODELS[name])
		var inst: Node = info["inst"]
		var aabb: AABB = info["aabb"]
		if inst != null and aabb.size.length() > 0.01:
			# Frame the model: camera back and up, looking at its centre.
			var centre: Vector3 = aabb.get_center()
			var radius: float = maxf(maxf(aabb.size.x, aabb.size.y), aabb.size.z)
			_camera.position = centre + Vector3(radius * 0.9, radius * 0.7, radius * 1.6)
			_camera.look_at(centre, Vector3.UP)
			await _frames(3)
			var img: Image = root.get_texture().get_image()
			var path := "res://out/art-%s.png" % name
			img.save_png(path)
			print("[art-probe] saved ", path, " ", img.get_width(), "x", img.get_height())
		if inst != null:
			inst.queue_free()
			await _frames(2)
	print("[art-probe] done")
	quit()

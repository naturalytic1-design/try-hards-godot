# STEP 1 probe: import the SMG hands-base GLB headless via GLTFDocument and
# print skeleton bones, animation names, node scales, textures, and any track
# whose bone/property path fails to resolve.
# Run: godot --headless --path . -s res://tools/probe_smg_import.gd
extends SceneTree

var unresolved := 0
var checked := 0


func _init() -> void:
	var path := "res://assets/viewmodel/smg-hands-base.glb"
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file(path, state)
	print("STEP1 import err: ", err)
	if err != OK:
		print("STEP1 RESULT: FAIL import error ", err)
		quit(1)
		return
	var scene: Node = doc.generate_scene(state)
	print("STEP1 root: ", scene.name, " type=", scene.get_class())
	_print_tree(scene, 0)
	# Skeletons
	var skels: Array = []
	_collect(scene, "Skeleton3D", skels)
	print("STEP1 skeletons: ", skels.size())
	for s in skels:
		var sk: Skeleton3D = s
		print("SKELETON ", sk.name, " bones=", sk.get_bone_count())
		for i in sk.get_bone_count():
			print("  bone[%d] %s parent=%d" % [i, sk.get_bone_name(i), sk.get_bone_parent(i)])
	# Meshes + materials + textures
	var meshes: Array = []
	_collect(scene, "MeshInstance3D", meshes)
	for m in meshes:
		var mi: MeshInstance3D = m
		var mesh: Mesh = mi.mesh
		var surf := 0
		var tris := 0
		if mesh != null:
			surf = mesh.get_surface_count()
			for si in surf:
				var arrays: Array = mesh.surface_get_arrays(si)
				if arrays.size() > Mesh.ARRAY_INDEX:
					var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
					tris += idx.size() / 3
				elif arrays.size() > Mesh.ARRAY_VERTEX:
					var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					tris += v.size() / 3
		print("MESH %s surfaces=%d tris~%d scale=%s" % [mi.name, surf, tris, str(mi.scale)])
		if mesh != null:
			for si in surf:
				var mat: Material = mesh.surface_get_material(si)
				if mat is StandardMaterial3D:
					var sm: StandardMaterial3D = mat
					var tex: Texture2D = sm.albedo_texture
					if tex != null:
						print("  surface %d mat=%s albedo_tex=%dx%d" % [si, sm.resource_name, tex.get_width(), tex.get_height()])
					else:
						print("  surface %d mat=%s no albedo texture" % [si, sm.resource_name])
	# Animation players
	var players: Array = []
	_collect(scene, "AnimationPlayer", players)
	print("STEP1 anim players: ", players.size())
	for p in players:
		var ap: AnimationPlayer = p
		print("ANIMPLAYER ", ap.name, " anims=", ap.get_animation_list())
		for anim_name in ap.get_animation_list():
			var a: Animation = ap.get_animation(anim_name)
			print("  ANIM %s len=%.3f fps? tracks=%d" % [anim_name, a.length, a.get_track_count()])
			for t in a.get_track_count():
				checked += 1
				var tp: NodePath = a.track_get_path(t)
				if not _track_resolves(scene, tp):
					unresolved += 1
					print("  UNRESOLVED track %d type=%d path=%s" % [t, a.track_get_type(t), str(tp)])
	print("STEP1 tracks checked=%d unresolved=%d" % [checked, unresolved])
	if unresolved == 0:
		print("STEP1 RESULT: PASS all tracks resolve")
	else:
		print("STEP1 RESULT: FAIL %d unresolved tracks" % unresolved)
	quit(0)


func _print_tree(n: Node, depth: int) -> void:
	var pad := ""
	for i in depth:
		pad += "  "
	var extra := ""
	if n is Node3D:
		extra = " pos=%s rot=%s scale=%s" % [str((n as Node3D).position), str((n as Node3D).rotation), str((n as Node3D).scale)]
	print("%s%s (%s)%s" % [pad, n.name, n.get_class(), extra])
	for c in n.get_children():
		_print_tree(c, depth + 1)


func _collect(n: Node, cls: String, out: Array) -> void:
	if n.get_class() == cls:
		out.append(n)
	for c in n.get_children():
		_collect(c, cls, out)


func _track_resolves(root: Node, tp: NodePath) -> bool:
	var names: String = tp.get_concatenated_names()
	if names == "":
		return false
	var node: Node = root.get_node_or_null(NodePath(names))
	if node == null:
		return false
	if tp.get_subname_count() == 0:
		return true
	var sub: String = tp.get_subname(0)
	if node is Skeleton3D:
		return (node as Skeleton3D).find_bone(sub) != -1
	# Non-skeleton property track: check the property exists.
	for prop in node.get_property_list():
		if String(prop.name) == sub:
			return true
	return false

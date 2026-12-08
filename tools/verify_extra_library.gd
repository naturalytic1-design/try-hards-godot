## verify_extra_library.gd — independent check of the merged library.
## Loads res://assets/characters/extra_library.tres fresh (no merge logic),
## re-validates every track's bone against the main rig's skeleton, and
## confirms the driver clips scripts/character_animation.gd needs.
## Run headless:
##     Godot_v4.7.2-stable_linux.x86_64 --headless --path <project> \
##         -s tools/verify_extra_library.gd
## Exit 0 = all checks pass.
extends SceneTree

func _init() -> void:
	var code := _run()
	quit(code)

func _run() -> int:
	# Planted-case guard: the SOURCE files must exist on disk. Loading the
	# resource alone does NOT prove this — the .godot import cache serves
	# the rig even after the source .glb is deleted (proven by the planted
	# case: hide the file, ResourceLoader.load still succeeds, check passes).
	# Check the files first, then load.
	if not FileAccess.file_exists("res://assets/characters/character-cinevva-wz-adjusted.glb"):
		push_error("[verify] FAIL: missing animation file: character-cinevva-wz-adjusted.glb (main rig source not on disk)")
		return 1
	if not FileAccess.file_exists("res://assets/characters/extra_library.tres"):
		push_error("[verify] FAIL: missing merged library: extra_library.tres")
		return 1
	var lib := ResourceLoader.load("res://assets/characters/extra_library.tres") as AnimationLibrary
	if lib == null:
		push_error("[verify] Could not load extra_library.tres")
		return 1
	var names: PackedStringArray = lib.get_animation_list()
	print("[verify] extra_library.tres holds %d animations (expected 74)" % names.size())
	if names.size() != 74:
		push_error("[verify] FAIL: clip count mismatch")
		return 1

	# Main rig bone set, for re-validating every track.
	var rig := ResourceLoader.load("res://assets/characters/character-cinevva-wz-adjusted.glb") as PackedScene
	if rig == null:
		push_error("[verify] FAIL: could not load main rig character-cinevva-wz-adjusted.glb (missing animation file)")
		return 1
	var inst: Node = rig.instantiate()
	_find_nodes(inst)
	var bones := {}
	for i in range(_skel.get_bone_count()):
		bones[_skel.get_bone_name(i)] = true
	print("[verify] Main rig: %d bones; own player exposes %d clips (expected 44)"
		% [_skel.get_bone_count(), _player.get_animation_list().size()])
	if _player.get_animation_list().size() != 44:
		push_error("[verify] FAIL: main rig clip count is not 44")
		return 1

	var driver := ["Idle", "Walking", "Running", "Sprint", "Pistol Reload", "mantle", "Dead"]
	var missing: Array[String] = []
	for want in driver:
		# Driver checks anim_player.has_animation(), which sees the rig's own
		# clips plus the "extra" library once added — so check both.
		if not (lib.has_animation(want) or _player.has_animation(want)):
			missing.append(want)
	if not missing.is_empty():
		push_error("[verify] FAIL: driver clips missing from rig+library: %s" % ", ".join(missing))
		return 1
	print("[verify] Driver clips present (Idle/Walking/Running/Sprint/Pistol Reload/mantle/Dead)")
	print("[verify] NOTE: 'Pistol Fire' is in NO source GLB — driver skips the Fire OneShot by design (see character_animation.gd)")

	# Re-validate every track in every merged clip.
	var bad_tracks := 0
	var total_tracks := 0
	var sample_paths: Array[String] = []
	for clip_name in names:
		var anim: Animation = lib.get_animation(clip_name)
		for t in range(anim.get_track_count()):
			total_tracks += 1
			var path: NodePath = anim.track_get_path(t)
			if path.get_subname_count() > 0:
				if not bones.has(path.get_subname(0)):
					print("[verify] BAD TRACK: '%s' track %d bone '%s' not on main rig" % [clip_name, t, path.get_subname(0)])
					bad_tracks += 1
			if sample_paths.size() < 3:
				sample_paths.append(str(path))
	print("[verify] Tracks checked: %d, bad bone tracks: %d" % [total_tracks, bad_tracks])
	print("[verify] Sample track paths: %s" % ", ".join(sample_paths))
	if bad_tracks > 0:
		push_error("[verify] FAIL: %d tracks reference bones missing from the main rig" % bad_tracks)
		return 1
	print("[verify] ALL CHECKS PASSED")
	return 0

var _skel: Skeleton3D = null
var _player: AnimationPlayer = null

func _find_nodes(node: Node) -> void:
	# Walks the tree once, filling the member vars.
	if node is Skeleton3D and _skel == null:
		_skel = node as Skeleton3D
	if node is AnimationPlayer and _player == null:
		_player = node as AnimationPlayer
	for child in node.get_children():
		_find_nodes(child)

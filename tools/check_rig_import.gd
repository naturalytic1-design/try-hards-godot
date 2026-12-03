extends SceneTree
## Rig import check: every animation file the game needs must exist and
## load, and every driver clip must resolve on the rig or the extra
## library. Prints a NAMED error per missing/unloadable file and exits
## non-zero on any failure. Used by tools/planted_case.sh.
##
## NOTE: the headless editor import (`--editor --quit`) is SILENT when a
## source GLB is missing — it reuses the cached .scn and logs nothing
## naming the file (proven by the planted case 2026-12-03). So the editor
## import is NOT the import check; this loader check is.

const RIG_PATH := "res://assets/characters/character-cinevva-wz-adjusted.glb"
const EXTRA_LIBRARY_PATH := "res://assets/characters/extra_library.tres"
const SOURCE_GLBS: Array[String] = [
	"res://assets/characters/character-cinevva-wz-adjusted.glb",
	"res://assets/characters/character-mixamo-full16.glb",
	"res://assets/characters/character-dive.glb",
	"res://assets/characters/character-mantle.glb",
	"res://assets/characters/character-mantle-med.glb",
	"res://assets/characters/character-transitions.glb",
	"res://assets/characters/character-ads-diagonals.glb",
	"res://assets/characters/character-weapon-clips.glb",
]
# Clips the animation driver needs (must resolve on the rig or the library).
const DRIVER_CLIPS: Array[String] = [
	"Idle", "Walking", "Running", "Sprint", "Pistol Reload", "mantle", "Dead",
]

var _done := false

func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var failures := 0

	for path in SOURCE_GLBS:
		if not FileAccess.file_exists(path):
			push_error("[ImportCheck] MISSING animation file: %s" % path)
			failures += 1
			continue
		var res: Resource = load(path)
		if res == null:
			push_error("[ImportCheck] FAILED to load: %s" % path)
			failures += 1

	# Driver clips: union of the rig's own AnimationPlayer list and the
	# extra library's list.
	var available: Dictionary = {}
	var rig_scene: PackedScene = load(RIG_PATH) as PackedScene
	if rig_scene == null:
		push_error("[ImportCheck] FAILED to load rig scene: %s" % RIG_PATH)
		failures += 1
	else:
		var rig_inst: Node = rig_scene.instantiate()
		var players: Array[Node] = rig_inst.find_children("*", "AnimationPlayer", true, false)
		for p in players:
			for a in (p as AnimationPlayer).get_animation_list():
				available[a] = true
		rig_inst.queue_free()
	var lib: AnimationLibrary = load(EXTRA_LIBRARY_PATH) as AnimationLibrary
	if lib == null:
		push_error("[ImportCheck] FAILED to load extra library: %s" % EXTRA_LIBRARY_PATH)
		failures += 1
	else:
		for a in lib.get_animation_list():
			available[a] = true
	for clip in DRIVER_CLIPS:
		if not available.has(clip):
			push_error("[ImportCheck] driver clip does not resolve anywhere: %s" % clip)
			failures += 1

	if failures > 0:
		print("[ImportCheck] FAIL: %d problem(s)" % failures)
		quit(1)
	else:
		print("[ImportCheck] PASS: all %d animation files load, all %d driver clips resolve" % [SOURCE_GLBS.size(), DRIVER_CLIPS.size()])
		quit(0)
	return true

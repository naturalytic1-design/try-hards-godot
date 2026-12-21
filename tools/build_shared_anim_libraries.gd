## Pack the loose UAL AnimationLibrary .res files into the two
## shared containers (mech-animlib, 2026-12-20). Run headless:
##   godot --headless --path . -s tools/build_shared_anim_libraries.gd
##
## Sources are the individual builder outputs (build_ual_library,
## retarget_*, author_*, build_fresh_jump_library, bake_derived_libs
## intermediates, build_blendspace_library's bs8 harvest). A prefix
## whose loose source is absent is carried
## over from the existing container, so re-running after rebuilding
## ONE library (e.g. fresh) folds just that one in. "wz" pre-merges
## wz_authored's six clips, exactly the merge CharacterAnimation
## used to redo (with a duplicate()) on every spawn.
##
## After saving, both containers are reloaded cache-free and every
## clip is compared against its source (length, loop mode, track
## count, per-track path/type/key count and a hash of all key
## times/values). Any mismatch exits 1 and the loose sources must
## NOT be deleted. On success, delete the loose sources listed in
## the printout (weapon_library.res and the wz_fullbody bank stay).
extends SceneTree

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

const SHARED_SOURCES := {
	"extra": "res://assets/characters/ual_library.res",
	"rifle": "res://assets/characters/rifle_library_ual.res",
	"kevin": "res://assets/characters/kevin_library_ual.res",
	"shooter": "res://assets/characters/basic_shooter_library_ual.res",
	"cinevva": "res://assets/characters/cinevva_library_ual.res",
	"authored": "res://assets/characters/authored_library_ual.res",
	"wz": "res://assets/characters/wz_library_ual.res",
	"wzfull": "res://assets/characters/wz_fullbody_wired_ual.res",
	"fresh": "res://assets/characters/fresh_jump_library_ual.res",
	# bs8 fold-in (triage-close-bs8, 2026-12-21): the BlendSpace
	# harvest landed loose after the consolidation and was never
	# folded in. build_blendspace_library.gd now writes the "bs8"
	# prefix straight into the shared container; this loose path
	# stays so a regenerated loose harvest can still be packed
	# (absent loose source = carried over, never dropped).
	"bs8": "res://assets/characters/blendspace_library_ual.res",
}
const WZ_AUTHORED_SOURCE := "res://assets/characters/wz_authored_library_ual.res"
const WZ_AUTHORED_CLIPS: Array[String] = [
	"WZ_Sprint_Enter", "WZ_Sprint_Stop", "WZ_Sprint_Stop_Left",
	"WZ_Sprint_Stop_Right", "WZ_Run_Pivot_Left", "WZ_Run_Pivot_Right",
]
const DERIVED_SOURCES := {
	"wzfix|1": "res://assets/characters/derived/wzfix_1.res",
	"wzfullfix|1": "res://assets/characters/derived/wzfullfix_1.res",
	"rigfix|1": "res://assets/characters/derived/rigfix_1.res",
	"jumpfix|1": "res://assets/characters/derived/jumpfix_1.res",
	"aimfix": "res://assets/characters/derived/aimfix.res",
	"slidefix|1|extra/Slide_Start|extra/Slide|extra/Slide_Exit":
		"res://assets/characters/derived/slidefix_1_extra_Slide_Start_extra_Slide_extra_Slide_Exit.res",
	# bs8fix fold-in (triage-close-bs8, 2026-12-21): grip-fixed bs8
	# copies, keyed by the CharacterAnimation cache key. The loose
	# bs8fix_1.res was never runtime-loaded (startup re-solved the
	# grip fix every run); folded in, _derived_lib("bs8fix|1") hits
	# the baked container like every other fix lib.
	"bs8fix|1": "res://assets/characters/derived/bs8fix_1.res",
}


func _clip_fingerprint(anim: Animation) -> String:
	var parts: Array[String] = [
		"len=%.6f" % anim.length, "loop=%d" % anim.loop_mode,
		"tracks=%d" % anim.get_track_count(),
	]
	for t in anim.get_track_count():
		var keys: Array[String] = []
		for k in anim.track_get_key_count(t):
			keys.append("%.5f:%s" % [anim.track_get_key_time(t, k),
				str(anim.track_get_key_value(t, k))])
		parts.append("%s|%d|%s" % [str(anim.track_get_path(t)),
			anim.track_get_type(t), ",".join(keys)])
	return str("\n".join(parts).hash())


func _deep_copy(lib: AnimationLibrary) -> AnimationLibrary:
	# Deep-duplicate so the container embeds the clips instead of
	# referencing the loose source files by path.
	var copy := lib.duplicate(true) as AnimationLibrary
	copy.resource_path = ""
	for clip_name in copy.get_animation_list():
		copy.get_animation(clip_name).resource_path = ""
	return copy


func _load_loose(path: String) -> AnimationLibrary:
	if not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path, "",
		ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary


func _existing(path: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var container := ResourceLoader.load(path, "",
		ResourceLoader.CACHE_MODE_IGNORE) as SharedAnimLibraries
	return container.libraries if container != null else {}


## Build one container. Returns [container, expected] where
## expected maps key -> {clip: fingerprint} from the sources.
func _pack(sources: Dictionary, existing: Dictionary,
		is_shared: bool) -> Array:
	var container := SharedAnimLibraries.new()
	var expected := {}
	for key in sources.keys():
		var lib := _load_loose(sources[key])
		var origin := "loose"
		if lib == null and existing.has(key):
			lib = existing[key]
			origin = "carried-over"
		if lib == null:
			push_error("[pack] no source for %s (%s)" % [key, sources[key]])
			return [null, {}]
		var packed := _deep_copy(lib)
		if is_shared and key == "wz":
			var authored := _load_loose(WZ_AUTHORED_SOURCE)
			if authored != null:
				for clip_name in WZ_AUTHORED_CLIPS:
					if not authored.has_animation(clip_name):
						push_error("[pack] wz_authored missing %s" % clip_name)
						return [null, {}]
					if packed.has_animation(clip_name):
						packed.remove_animation(clip_name)
					var clip := authored.get_animation(clip_name).duplicate(true) as Animation
					clip.resource_path = ""
					packed.add_animation(clip_name, clip)
				origin += "+wz_authored"
		container.libraries[key] = packed
		var clips := {}
		for clip_name in packed.get_animation_list():
			clips[clip_name] = _clip_fingerprint(packed.get_animation(clip_name))
		expected[key] = clips
		print("[pack] %s clips=%d (%s)" % [key, clips.size(), origin])
	return [container, expected]


func _verify(path: String, expected: Dictionary) -> bool:
	var container := ResourceLoader.load(path, "",
		ResourceLoader.CACHE_MODE_IGNORE) as SharedAnimLibraries
	if container == null:
		push_error("[pack] reload failed: %s" % path)
		return false
	var ok := true
	for key in expected.keys():
		var lib := container.libraries.get(key, null) as AnimationLibrary
		if lib == null:
			push_error("[pack] %s missing key %s after reload" % [path, key])
			ok = false
			continue
		if lib.get_animation_list().size() != expected[key].size():
			push_error("[pack] %s/%s clip count %d != %d" % [path, key,
				lib.get_animation_list().size(), expected[key].size()])
			ok = false
		for clip_name in expected[key].keys():
			if not lib.has_animation(clip_name):
				push_error("[pack] %s/%s lost clip %s" % [path, key, clip_name])
				ok = false
			elif _clip_fingerprint(lib.get_animation(clip_name)) != expected[key][clip_name]:
				push_error("[pack] %s/%s clip %s content differs" % [path, key, clip_name])
				ok = false
	return ok


func _init() -> void:
	var shared := _pack(SHARED_SOURCES, _existing(SharedAnimLibraries.SHARED_PATH), true)
	var derived := _pack(DERIVED_SOURCES, _existing(SharedAnimLibraries.DERIVED_PATH), false)
	if shared[0] == null or derived[0] == null:
		quit(1)
		return
	for pair in [[shared[0], SharedAnimLibraries.SHARED_PATH, shared[1]],
			[derived[0], SharedAnimLibraries.DERIVED_PATH, derived[1]]]:
		var err := ResourceSaver.save(pair[0], pair[1])
		if err != OK:
			push_error("[pack] save %s err=%s" % [pair[1], err])
			quit(1)
			return
		if not _verify(pair[1], pair[2]):
			quit(1)
			return
		var total := 0
		for key in pair[2].keys():
			total += pair[2][key].size()
		print("[pack] %s OK: %d libraries, %d clips, no clip loss" % [
			pair[1], pair[2].size(), total])
	print("[pack] loose sources safe to delete (keep weapon_library.res + wz_fullbody_library_ual.res):")
	for path in SHARED_SOURCES.values():
		print("  ", path)
	print("  ", WZ_AUTHORED_SOURCE)
	for path in DERIVED_SOURCES.values():
		print("  ", path)
	quit(0)

## SharedAnimLibraries — consolidated AnimationLibrary containers
## (mech-animlib, 2026-12-20).
##
## Before: 18 loose .res libraries under assets/characters/ (10 UAL
## runtime, 6 baked derived, weapon_library on the SmartRig
## skeleton, wz_fullbody bank). The runtime prefixes are load-
## bearing — clip names collide across libraries with different
## content (cinevva crouch_* vs rigfix recentered crouch_*,
## wz/WZ_Sprint_Stop vs wzfix grip-fixed WZ_Sprint_Stop, jumpfix
## vs rigfix JumpStartFixed at different lengths) — so a flat
## union library would silently lose clips. Instead each prefix
## keeps its own AnimationLibrary, stored as a named sub-resource
## of ONE shared container file and attached under the exact same
## prefix as before; blend wiring sees identical "prefix/clip"
## paths.
##
## Two containers, matching the resource_packs preload discipline:
## - SHARED_PATH (essential): extra/rifle/kevin/shooter/cinevva/
##   authored/wz (wz_authored's 6 clips pre-merged in, exactly the
##   merge _attach_wz_library used to do per spawn)/wzfull/fresh/
##   bs8 (BlendSpace 8-dir harvest, folded in 2026-12-21 — it had
##   landed loose as blendspace_library_ual.res after the first
##   consolidation and was loaded by its own path).
## - DERIVED_PATH (lazy on low RAM): the baked grip-pose fix libs,
##   keyed by their CharacterAnimation cache keys (incl. bs8fix|1,
##   folded in 2026-12-21; its loose bs8fix_1.res was never loaded,
##   so startup re-solved the bs8 grip fix every run).
## weapon_library.res (different skeleton, viewmodel arms) and
## wz_fullbody_library_ual.res (86-clip bank, not runtime-loaded)
## stay separate files on purpose.
##
## Rebuild with tools/build_shared_anim_libraries.gd after running
## any individual library builder; guarded by
## test/test_shared_anim_libraries.gd (no-clip-loss manifest).
class_name SharedAnimLibraries
extends Resource

const SHARED_PATH := "res://assets/characters/shared_ual_libraries.res"
const DERIVED_PATH := "res://assets/characters/derived/derived_shared_libraries.res"

## prefix (shared) or cache key (derived) -> AnimationLibrary.
@export var libraries: Dictionary = {}

static var _shared_cache: SharedAnimLibraries = null
static var _derived_cache: SharedAnimLibraries = null


static func _container(path: String) -> SharedAnimLibraries:
	if path == SHARED_PATH and _shared_cache != null:
		return _shared_cache
	if path == DERIVED_PATH and _derived_cache != null:
		return _derived_cache
	if not ResourceLoader.exists(path):
		return null
	var container := ResourceLoader.load(path) as SharedAnimLibraries
	if container == null:
		push_warning("[TryHards] SharedAnimLibraries: failed to load %s" % path)
		return null
	if path == SHARED_PATH:
		_shared_cache = container
	else:
		_derived_cache = container
	return container


## The shared AnimationLibrary for a runtime prefix ("extra",
## "rifle", ...), or null if the container/prefix is missing.
## The same resource instance is returned to every caller —
## playback never mutates an Animation, and builders that need a
## mutable copy duplicate the clip first (existing pattern).
static func shared_library(prefix: String) -> AnimationLibrary:
	var container := _container(SHARED_PATH)
	if container == null:
		return null
	return container.libraries.get(prefix, null) as AnimationLibrary


## The baked derived library for a CharacterAnimation cache key
## ("wzfix|1", "aimfix", ...), or null (caller falls back to the
## runtime CCD solve, same as a missing baked file before).
static func derived_library(key: String) -> AnimationLibrary:
	var container := _container(DERIVED_PATH)
	if container == null:
		return null
	return container.libraries.get(key, null) as AnimationLibrary


static func shared_prefixes() -> Array:
	var container := _container(SHARED_PATH)
	return container.libraries.keys() if container != null else []


static func derived_keys() -> Array:
	var container := _container(DERIVED_PATH)
	return container.libraries.keys() if container != null else []

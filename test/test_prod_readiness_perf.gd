extends GutTest
## Prod-readiness / perf guards (Worker 6/6, 2026-12-21).
##
## 1. Lobby version string went stale (hardcoded "v0.2.1" while the
##    APK shipped 0.3.1). The label now reads
##    application/config/version; this gate keeps project.godot and
##    the Android export preset version/name in lockstep, so a
##    version bump in one place fails loudly instead of drifting.
## 2. Banked/tool-only asset sources (~43 MB: WZ full-body bank,
##    fresh-* clip sources baked into shared_ual_libraries.res,
##    pose/kenney sources) must stay export-excluded, and no runtime
##    script may load() them (that would break only in the APK).
## 3. Low-RAM boot must not warm all 15 gun GLBs (~38 MB source);
##    the viewmodel/TPS loaders load per gun on equip/spawn.
## 4. Preload-cache release policy: <=4 GB releases, >4 GB pins,
##    unknown RAM never degrades blind.

const ResourcePacks := preload("res://scripts/resource_packs.gd")

const BANKED_EXCLUDES := [
	"assets/characters/WZ_Fullbody_Movement_Expansion.glb",
	"assets/characters/wz_fullbody_library_ual.res",
	"assets/characters/character-ual-wz-animations.glb",
	"assets/characters/fresh-*.glb",
	"assets/viewmodel/fpv-arms-poses.glb",
	"assets/weapons/pistol-kenney.glb",
]
const BANKED_BASENAMES := [
	"WZ_Fullbody_Movement_Expansion.glb",
	"wz_fullbody_library_ual.res",
	"character-ual-wz-animations.glb",
	"fpv-arms-poses.glb",
	"pistol-kenney.glb",
]


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	assert_not_null(f, "readable: " + path)
	return f.get_as_text() if f != null else ""


func test_version_single_source() -> void:
	var cfg_version := String(ProjectSettings.get_setting(
		"application/config/version", ""))
	assert_ne(cfg_version, "", "application/config/version is set")
	var presets := _read("res://export_presets.cfg")
	var m := RegEx.create_from_string('version/name="([^"]+)"').search(presets)
	assert_not_null(m, "export preset has version/name")
	if m != null:
		assert_eq(cfg_version, m.get_string(1),
			"project version == export version/name (bump both)")
	var menu := _read("res://scripts/menu_controller.gd")
	assert_true(menu.contains("application/config/version"),
		"lobby label reads project version")
	var hard := RegEx.create_from_string('"v[0-9]+\\.[0-9]+\\.[0-9]+"').search(menu)
	assert_null(hard, "no hardcoded version string in menu_controller")


func test_banked_sources_export_excluded_and_not_runtime_loaded() -> void:
	var presets := _read("res://export_presets.cfg")
	for entry in BANKED_EXCLUDES:
		assert_true(presets.contains(entry),
			"export-excluded: " + entry)
	# No runtime script may load a banked source: it would work in
	# the editor and fail only inside the exported APK.
	var dir := DirAccess.open("res://scripts")
	assert_not_null(dir)
	var checked := 0
	for name in dir.get_files():
		if not name.ends_with(".gd"):
			continue
		checked += 1
		for line in _read("res://scripts/" + name).split("\n"):
			if not (line.contains("load(") or line.contains("preload(")):
				continue
			for base in BANKED_BASENAMES:
				assert_false(line.contains(base),
					"%s must not load banked %s" % [name, base])
			assert_false(line.contains("fresh-"),
				"%s must not load fresh-* clip sources" % name)
	assert_gt(checked, 50, "scanned the runtime scripts")


func test_low_ram_boot_skips_weapon_glbs() -> void:
	var gb := 1073741824
	var low := ResourcePacks.preload_paths(2 * gb)
	var normal := ResourcePacks.preload_paths(8 * gb)
	for p in low:
		assert_false(p.contains("assets/weapons/"),
			"low-RAM boot does not warm gun GLB: " + p)
	assert_true(normal.size() > low.size(),
		"normal RAM still preloads the guns")
	assert_true("res://main.tscn" in low,
		"low-RAM boot still preloads core")


func test_preload_cache_release_policy() -> void:
	var gb := 1073741824
	assert_true(ResourcePacks.should_release_preload_cache(2 * gb),
		"2 GB releases preload cache")
	assert_true(ResourcePacks.should_release_preload_cache(4 * gb),
		"4 GB (2019 floor) releases preload cache")
	assert_false(ResourcePacks.should_release_preload_cache(6 * gb),
		"6 GB pins preload cache (no swap hitches)")
	assert_false(ResourcePacks.should_release_preload_cache(0),
		"unknown RAM never degrades blind")

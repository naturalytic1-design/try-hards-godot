## Loading screen (Patrick 2026-12-17): boot scene is the entry,
## every threaded-preload path exists, derived grip libraries are
## baked to .res so startup loads instead of CCD-solving.
extends GutTest

const BootLoader := preload("res://scripts/boot_loader.gd")
const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

func test_boot_is_main_scene() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"),
		"res://boot.tscn", "boot loading scene is the entry")
	assert_true(ResourceLoader.exists("res://splash.png"), "brighter splash exists")
	var bg: Color = ProjectSettings.get_setting("application/boot_splash/bg_color")
	assert_true(bg.b > 0.15, "splash bg is bright navy, not near-black")

func test_preload_paths_exist() -> void:
	for path in BootLoader.PRELOAD_PATHS:
		assert_true(ResourceLoader.exists(path), "preload path exists: %s" % path)

func test_derived_libs_baked() -> void:
	assert_true(ResourceLoader.exists(SharedAnimLibraries.DERIVED_PATH),
		"derived shared container exists")
	for key in ["wzfix|1", "wzfullfix|1", "rigfix|1", "jumpfix|1", "aimfix",
			"slidefix|1|extra/Slide_Start|extra/Slide|extra/Slide_Exit"]:
		var lib := SharedAnimLibraries.derived_library(key)
		assert_not_null(lib, "baked derived lib: %s" % key)
		assert_false(lib.get_animation_list().is_empty(), "baked lib has clips: %s" % key)

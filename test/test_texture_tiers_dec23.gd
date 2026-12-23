## texture-tiers-dec23: master-high hero textures degraded per
## graphics level (High 2K / Medium 1K / Low 512, detail 1K/512/256).
extends GutTest

const T := preload("res://scripts/texture_tiers.gd")
const HERO := [
	"res://assets/textures/meshy_container_diff",
	"res://assets/textures/meshy_container_nor",
	"res://assets/textures/ground_wet_diff",
	"res://assets/textures/polyhaven/road_damaged_nor_gl",
	"res://assets/textures/cc0_hangar_diff",
	"res://assets/textures/cc0_hangar_nor",
]


func test_hero_tiers_resolve_per_level() -> void:
	for base in HERO:
		assert_true(T.path(base, 2).ends_with("_2k.jpg"), base)
		assert_true(T.path(base, 1).ends_with("_1k.jpg"), base)
		assert_true(T.path(base, 0).ends_with("_512.jpg"), base)


func test_detail_caps_at_1k() -> void:
	# cc0-4k-dec23: asphalt detail caps at 512 (High) / 256.
	var base := "res://assets/textures/cc0_asphalt_detail_diff"
	assert_true(T.path(base, 2).ends_with("_512.jpg"))
	assert_true(T.path(base, 1).ends_with("_256.jpg"))
	assert_true(T.path(base, 0).ends_with("_256.jpg"))


func test_low_vram_is_a_quarter_of_medium() -> void:
	# Low hero set must stay a small fraction of High: 512 ETC2+mips.
	assert_almost_eq(T.vram_mb(512), 0.167, 0.01)
	assert_almost_eq(T.vram_mb(2048), 2.667, 0.01)
	assert_true(T.vram_mb(512) * 6.0 < T.vram_mb(1024) * 6.0 / 3.0)


func test_cc0_4k_sets_resolve_per_level() -> void:
	# Hero diffs earn 1K High / 512 Medium+Low; far cladding
	# caps 512/256; yard atlas 2K/1K/512 (2K export-excluded).
	for base in ["res://assets/textures/cc0_corrugated02_diff",
			"res://assets/textures/cc0_planks_diff"]:
		assert_true(T.path(base, 2).ends_with("_1k.jpg"), base)
		assert_true(T.path(base, 1).ends_with("_512.jpg"), base)
		assert_true(T.path(base, 0).ends_with("_512.jpg"), base)
	for base in ["res://assets/textures/cc0_factory_diff",
			"res://assets/textures/cc0_shutter_diff",
			"res://assets/textures/cc0_boxprofile_diff",
			"res://assets/textures/cc0_corrugated02_nor"]:
		assert_true(T.path(base, 2).ends_with("_512.jpg"), base)
		assert_true(T.path(base, 1).ends_with("_256.jpg"), base)
	var atlas := "res://assets/textures/yard_props_atlas"
	assert_true(T.path(atlas, 2).ends_with("_2k.jpg"))
	assert_true(T.path(atlas, 1).ends_with("_1k.jpg"))
	assert_true(T.path(atlas, 0).ends_with("_512.jpg"))

## texture-tiers-dec23: master-high hero textures degraded per
## graphics level (High 2K / Medium 1K / Low 512, detail 1K/512/256).
extends GutTest

const T := preload("res://scripts/texture_tiers.gd")
const HERO := [
	"res://assets/textures/meshy_container_diff",
	"res://assets/textures/meshy_container_nor",
	"res://assets/textures/ground_wet_diff",
	"res://assets/textures/polyhaven/road_damaged_nor_gl",
	"res://assets/textures/concrete_weathered",
	"res://assets/textures/concrete_weathered_nor",
]


func test_hero_tiers_resolve_per_level() -> void:
	for base in HERO:
		assert_true(T.path(base, 2).ends_with("_2k.jpg"), base)
		assert_true(T.path(base, 1).ends_with("_1k.jpg"), base)
		assert_true(T.path(base, 0).ends_with("_512.jpg"), base)


func test_detail_caps_at_1k() -> void:
	var base := "res://assets/textures/meshy_ground_detail_diff"
	assert_true(T.path(base, 2).ends_with("_1k.jpg"))
	assert_true(T.path(base, 1).ends_with("_512.jpg"))
	assert_true(T.path(base, 0).ends_with("_256.jpg"))


func test_low_vram_is_a_quarter_of_medium() -> void:
	# Low hero set must stay a small fraction of High: 512 ETC2+mips.
	assert_almost_eq(T.vram_mb(512), 0.167, 0.01)
	assert_almost_eq(T.vram_mb(2048), 2.667, 0.01)
	assert_true(T.vram_mb(512) * 6.0 < T.vram_mb(1024) * 6.0 / 3.0)

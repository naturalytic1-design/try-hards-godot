extends GutTest
## Mobile texture-compression gate (opt-renderer-texture, 2026-12-21).
##
## Floor is a low-end 2019 phone on the Compatibility renderer
## (gl_compatibility, OpenGL ES 3.0 — see test_launch_renderer.gd).
## GLES3 guarantees ETC2, so every 3D texture must import VRAM-compressed
## (compress/mode=2) with ETC2/ASTC generation enabled; lossless
## (mode=0) uploads full RGBA — 4x the VRAM and bandwidth.
## 2D/UI textures stay lossless on purpose (crisp alpha, tiny).
## Palette/atlas prop textures (assets/props) also stay lossless:
## ETC2 block artifacts bleed across palette cells and they are small.

const VRAM_CATEGORIES := [
	"res://assets/weapons",
	"res://assets/viewmodel",
	"res://assets/characters",
	"res://assets/textures",
	"res://assets/sky",
]
const TEXTURE_EXTS := ["png", "jpg", "jpeg", "webp", "exr"]


func _import_files_under(dir_path: String, out: Array) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var full := dir_path + "/" + entry
		if dir.current_is_dir():
			_import_files_under(full, out)
		elif entry.ends_with(".import"):
			var src_ext := entry.trim_suffix(".import").get_extension().to_lower()
			if TEXTURE_EXTS.has(src_ext):
				out.append(full)
		entry = dir.get_next()
	dir.list_dir_end()


func test_etc2_astc_import_enabled() -> void:
	assert_true(
		bool(ProjectSettings.get_setting(
			"rendering/textures/vram_compression/import_etc2_astc")),
		"import_etc2_astc must stay on or mode=2 textures have no ETC2 variant for Android")


func test_3d_textures_import_vram_compressed() -> void:
	var checked := 0
	for category in VRAM_CATEGORIES:
		var files: Array = []
		_import_files_under(category, files)
		for path in files:
			if path.ends_with("warm_film_lut.png.import"):
				continue # colour LUT strip: lossless, no mips by design
			var text := FileAccess.get_file_as_string(path)
			checked += 1
			assert_true(text.contains("compress/mode=2"),
				"%s must be VRAM-compressed (compress/mode=2), not lossless RGBA" % path)
			assert_true(text.contains("mipmaps/generate=true"),
				"%s is a 3D texture and must generate mipmaps" % path)
	assert_gt(checked, 60, "expected the full 3D texture set to be audited")


## Import size caps (texture-caps-dec21). One cap per texture ships
## in the APK; the graphics tiers then sample down from it via
## FeelAdaptiveQuality.TEXTURE_MIPMAP_BIAS (lod-sharpen-dec23:
## world Low +0.5, Med 0, High -0.25; viewmodel bias 0, so FPV
## caps are the on-screen caps). Caps exist so a future 2048 source
## cannot silently quadruple a gun's VRAM: size_limit=0 (uncapped)
## is a failure in every capped category.
##   FPV albedo/normal 1024 (screen-filling, bake-first detail)
##   FPV roughness/AO   512 (low-frequency data, black guns)
##   character         1024 (2048 sources; Low tier samples 512)
##   world/props/iron  512 (bias halves again on Low)
##   sky EXR           1024
##   loading_bg        1280 ETC2 (was 1600x900 lossless, no mips)
const CAP_CATEGORIES := {
	"res://assets/weapons": 1024,
	"res://assets/viewmodel": 1024,
	"res://assets/characters": 1024,
	"res://assets/textures": 512,
	"res://assets/props": 512,
	"res://assets/iron-rift/models": 512,
	"res://assets/sky": 1024,
}


func _size_limit_of(import_text: String) -> int:
	for line in import_text.split("\n"):
		if line.begins_with("process/size_limit="):
			return int(line.trim_prefix("process/size_limit="))
	return -1


func test_texture_import_caps() -> void:
	var checked := 0
	for category in CAP_CATEGORIES:
		var files: Array = []
		_import_files_under(category, files)
		for path in files:
			var cap: int = CAP_CATEGORIES[category]
			if path.contains("bake_rough") or path.contains("_AO-"):
				cap = 512
			if path.ends_with("signage_atlas.png.import"):
				# 15 signs in ONE atlas (map-visual-dec21): 512 total
				# would leave ~128-256px per sign and mush the text.
				# Capped at 1024, ETC2+mips; world mip bias still
				# halves it on Low. Merge-coherence exception.
				cap = 1024
			if path.contains("ground_asphalt_diff_1k"):
				# Arena ground albedo (ground-dec22 contrast
				# derivative): same screen-filling rationale as
				# road_damaged below. 1024 ETC2+mips, world mip
				# bias halves it on Low. Audit aaa-perf-lod-pool:
				# this exception was missing, failing the cap test
				# on main c0d0dd4.
				cap = 1024
			if path.contains("container_atlas_1k") \
					or path.contains("container_atlas_nor_1k") \
					or path.contains("meshy_container_diff_1k") \
					or path.contains("meshy_container_nor_1k") \
					or path.contains("ground_wet_diff_1k") \
					or path.contains("yard_props_atlas_1k"):
				# lod-sharpen-dec23 audit: container/ground/props
				# atlases fill the screen at eye height like the
				# road_damaged exception below — 1024 ETC2+mips is
				# the close-sharp read Patrick asked for; far cost
				# is mip selection, not VRAM residency per pixel.
				# These exceptions were missing, failing the cap
				# test on main 79087a9.
				cap = 1024
			if path.contains("cc0_") and path.contains("_1k"):
				# cc0-4k-dec23 hero diffs (corrugated/planks/
				# hangar) at 1024 like the container/ground
				# exceptions above; far sets cap at 512.
				cap = 1024
			if (path.contains("cc0_hangar") and path.contains("_2k")) \
					or path.contains("yard_props_atlas_2k"):
				# Desktop-High tier only: export_presets excludes
				# *_2k.jpg from the APK, phones resolve 1K/512.
				cap = 2048
			if path.ends_with("warm_film_lut.png.import"):
				continue # LUT strip, uncapped lossless by design
			if path.contains("road_damaged_diff_1k") \
					or path.contains("road_damaged_nor_gl_1k"):
				# Arena ground fills half the screen at eye height
				# (visual3 asset pivot): 512 over a 3.6 m tile is
				# mush where the player looks most. Diff+normal at
				# 1024 ETC2+mips (~2.0 MB, rough/detail stay 512);
				# world mip bias halves it on Low.
				cap = 1024
			var limit := _size_limit_of(FileAccess.get_file_as_string(path))
			checked += 1
			assert_true(limit > 0 and limit <= cap,
				"%s size_limit=%d must be capped at <= %d (0 = uncapped)" % [path, limit, cap])
	assert_gt(checked, 100, "expected the full capped texture set to be audited")
	var bg := FileAccess.get_file_as_string("res://assets/ui/loading_bg.jpg.import")
	assert_true(bg.contains("compress/mode=2"),
		"loading_bg is a full-screen photo: ETC2, not lossless RGB8")
	assert_eq(_size_limit_of(bg), 1280, "loading_bg capped at 1280")


func test_no_dds_sources() -> void:
	# DDS carries desktop BC formats only; it cannot become ETC2 and
	# would break the mobile texture path. Keep sources PNG/JPG/WebP.
	for category in VRAM_CATEGORIES:
		var files: Array = []
		_import_files_under(category, files)
		for path in files:
			assert_false(path.to_lower().contains(".dds"),
				"DDS source %s must be converted to PNG/JPG/WebP" % path)


## Full-tree audit (aaa-perf-lod-pool, 2026-12-22): every texture
## .import under res://assets is either VRAM-compressed (mode=2:
## 126 files, 66.8 MB of source) or a documented lossless class —
## UI icons (100, 0.2 MB, crisp alpha) or palette/atlas prop
## textures (5, ETC2 bleed across palette cells). No large texture
## may sit lossless: the biggest lossless source is 19 KB.
func test_full_tree_no_large_lossless_textures() -> void:
	var files: Array = []
	_import_files_under("res://assets", files)
	var vram := 0
	var lossless := 0
	for path in files:
		var text := FileAccess.get_file_as_string(path)
		if text.contains("compress/mode=2"):
			vram += 1
			assert_true(text.contains("mipmaps/generate=true"),
				"%s VRAM-compressed must generate mipmaps" % path)
		else:
			lossless += 1
			assert_true(path.contains("/ui/") or path.contains("/props/")
					or path.ends_with("warm_film_lut.png.import"),
				"%s lossless outside UI/palette/LUT classes" % path)
	print("[AAA-PERF] texture imports vram=%d lossless=%d" % [vram, lossless])
	assert_gte(vram, 120, "3D texture set stays VRAM-compressed")

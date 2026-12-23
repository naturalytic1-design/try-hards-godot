## TextureTiers — master-high textures degraded per device tier
## (texture-tiers-dec23, Patrick: "make assets in 4k then degrade
## to 1k on low end for crispier quality").
##
## Masters (Meshy 2K, Poly Haven 4K/2K CC0) stay OUT of the APK;
## tools/make_texture_tiers.py bakes High 2K / Medium 1K / Low 512
## variants (ground detail 1K/512/256, its crop caps there) and
## this resolves the variant for the live graphics level at arena
## build. A low-end phone (auto-detected Low, or player-chosen)
## never loads the 2K set into VRAM; High gets the crisp master
## downscale. Adaptive mid-match step-downs still ride mipmap
## bias (FeelAdaptiveQuality) — textures are not swapped live,
## that would hitch; the level at load is the contract.
## Anisotropy/mips: every variant imports ETC2 + full mip chain;
## material filter is anisotropic Medium+, linear Low
## (GraphicsAAA.apply_level), bias [0.5, 0, -0.25].
class_name TextureTiers
extends RefCounted

const TARGET_SIZE := [512, 1024, 2048] # Low/Medium/High
const SIZES := [2048, 1024, 512, 256]
const TAGS := {2048: "2k", 1024: "1k", 512: "512", 256: "256"}


## Resolve "res://assets/textures/meshy_container_diff" (no size
## tag, no extension) to the best variant at or under the level's
## target size; falls back to the smallest shipped variant.
## level < 0 uses the live graphics level (Medium until applied,
## so an unconfigured boot is never the 2K set).
static func path(base: String, level: int = -1) -> String:
	var l := FeelAdaptiveQuality.current_level if level < 0 else level
	l = clampi(l, 0, 2)
	var existing: Array[int] = []
	for s in SIZES:
		if ResourceLoader.exists("%s_%s.jpg" % [base, TAGS[s]]):
			existing.append(s)
	if existing.is_empty():
		return ""
	# Scale from the largest shipped variant, so a set capped at
	# 1K (ground detail) still degrades Medium->512, Low->256
	# instead of serving 1K to every tier.
	var target: int = mini(TARGET_SIZE[l], existing[0] >> (2 - l))
	for s in existing:
		if s <= target:
			return "%s_%s.jpg" % [base, TAGS[s]]
	return "%s_%s.jpg" % [base, TAGS[existing[-1]]]


## VRAM estimate (ETC2 RGB 4bpp + mip chain) for a square size,
## for budget tests/reporting. 2K = 2.67MB, 1K = 0.67, 512 = 0.17.
static func vram_mb(size: int) -> float:
	return float(size * size) * 0.5 * 4.0 / 3.0 / 1048576.0

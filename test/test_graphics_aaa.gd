extends SceneTree
## GraphicsAAA: ACES/fog/glow/SSAO tiers, PBR triplanar materials.
const G := preload("res://scripts/graphics_aaa.gd")
var fails := 0
func check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS ", msg)
	else:
		fails += 1
		print("FAIL ", msg)
func _init() -> void:
	var we := G.make_world_environment()
	var e := we.environment
	check(e.tonemap_mode == Environment.TONE_MAPPER_ACES, "ACES tonemapping")
	check(e.fog_enabled and e.fog_sun_scatter > 0.0, "fog + sun scatter")
	check(e.adjustment_enabled and e.adjustment_contrast > 1.0, "grade")
	check(e.sky.sky_material is PanoramaSkyMaterial, "real HDRI panorama sky, not flat procedural")
	check((e.sky.sky_material as PanoramaSkyMaterial).panorama != null, "sky HDRI texture loaded")
	G.apply_level(0)
	check(not e.ssao_enabled and not e.glow_enabled, "Low: SSAO/glow off")
	G.apply_level(1)
	check(not e.ssao_enabled and not e.glow_enabled, "Medium: SSAO/glow off (High only)")
	G.apply_level(2)
	check(e.ssao_enabled and e.glow_enabled, "High: SSAO/glow on")
	var cover := G.cover_material()
	check(cover.uv1_triplanar and cover.normal_enabled and cover.roughness_texture != null, "cover PBR triplanar+normal+roughness")
	check(cover.roughness > 0.5 and cover.metallic < 0.3, "cover not glossy neon")
	check(G.strip_material().emission_energy_multiplier < 1.0, "emissive tamed")
	var sun := DirectionalLight3D.new()
	G.apply_sun(sun)
	check(sun.light_energy > 1.8 and sun.shadow_blur > 0.0, "sun ACES-tuned")
	print("graphics_aaa fails=", fails)
	quit(fails)

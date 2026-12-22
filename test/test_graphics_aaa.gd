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
	# Post defaults are the Low tier; fog/grade arrive at Medium+.
	check(e.fog_sun_scatter > 0.0 and e.fog_sky_affect < 0.2, "fog sun scatter, shader owns horizon")
	check(e.adjustment_contrast > 1.00 and e.adjustment_contrast < 1.06, "vibrancy-dec22 punchy filmic grade (Patrick: too dull; harsh was 1.07)")
	# visual3-sky: graded panorama shader, never a void sky.
	var sky_mat := e.sky.sky_material as ShaderMaterial
	check(sky_mat != null and sky_mat.shader != null, "sky grade shader material")
	check(sky_mat.get_shader_parameter("pano") != null, "sky HDRI texture loaded")
	check(float(sky_mat.get_shader_parameter("use_pano")) == 1.0, "panorama path active when texture loads")
	var sun_dir: Vector3 = sky_mat.get_shader_parameter("sun_dir")
	check(absf(sun_dir.length() - 1.0) < 0.01 and sun_dir.y > 0.5, "sky sun glow on baked-shadow sun dir")
	G.apply_level(0)
	check(not e.ssao_enabled and not e.glow_enabled, "Low: SSAO/glow off")
	G.apply_level(1)
	check(not e.ssao_enabled and not e.glow_enabled, "Medium: SSAO/glow off (High only)")
	check(e.fog_enabled and e.adjustment_enabled, "Medium: fog + grade on")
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

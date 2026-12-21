class_name GraphicsAAA
extends RefCounted
## Realistic-look graphics layer for the Compatibility renderer
## (Patrick 2026-12-17: "real AAA but optimized", Godot specifically).
##
## How AAA mobile actually does it, mapped to what Compatibility has:
## - PBR materials (albedo/normal/ORM, triplanar world-scale UV so
##   detail density is constant) instead of flat colours.
## - One baked sun (shadowless directional; footprints/AO baked in
##   add_static_gi) + sky ambient (image-based fill) +
##   ReflectionProbe (baked once) instead of dynamic GI. SDFGI /
##   VoxelGI / SSR / volumetric fog do not exist in Compatibility;
##   LightmapGI rendering works but baking needs RenderingDevice
##   hardware and UV2 on every map mesh — until the Shipment-style
##   map lands, baked-AO contact-shadow decals + SSAO carry the
##   grounding that GI would.
## - ACES tonemapping + exposure/contrast/saturation grade, depth+
##   height fog with sun scatter (aerial perspective), simplified
##   glow for emissive/sun only.
## - Cost control: SSAO/glow High only, fog/grade Medium+, shadow
##   atlases capped by FeelAdaptiveQuality, visibility-range LOD on
##   map meshes, ETC2/ASTC VRAM texture compression + mipmaps
##   (project setting + .import), anisotropic filtering capped.
##   MSAA stays OFF at every tier (black-screen lesson, Godot
##   #126228 on Mali) and FXAA/SMAA do not exist in Compatibility,
##   so tiered world render scale carries the fill trade alone
##   (see FeelAdaptiveQuality.SCREEN_AA_LEVELS).
static var _env: Environment
static var _probe: ReflectionProbe
## PBR materials whose normal/roughness maps tier with graphics
## level (fragment cost: triplanar = 3 samples per map per pixel).
static var _pbr_registry: Array = []

## Low-HP desaturation (Phase 4): amount 0 = normal grade
## (saturation 1.10), 1 = near-grey (0.30). TouchUI drives it
## from health; environment adjustment is free on Compatibility.
static var _low_hp_amount := 0.0
## Player brightness (settings, 0.7-1.3): tonemap exposure, so it
## works on Low too and costs no post pass. Stored statically so a
## value loaded before the world exists is honoured at creation.
static var _brightness := 1.0
static func set_brightness(value: float) -> void:
	_brightness = clampf(value, 0.7, 1.3)
	if _env != null:
		_env.tonemap_exposure = _brightness
static func brightness() -> float:
	return _brightness
static func set_low_hp_desaturation(amount: float) -> void:
	_low_hp_amount = clampf(amount, 0.0, 1.0)
	if _env != null:
		_env.adjustment_saturation = lerpf(1.10, 0.30, _low_hp_amount)

static func low_hp_desaturation() -> float:
	return _low_hp_amount

static func register_pbr_material(mat: StandardMaterial3D) -> void:
	for e in _pbr_registry:
		if e["mat"] == mat:
			return
	_pbr_registry.append({"mat": mat, "normal": mat.normal_texture,
		"rough": mat.roughness_texture})

# Real CC0 PBR sets (Poly Haven 512 px derivatives): photographic
# albedo/normal/roughness per surface — the generated flat maps
# read cartoonish (Patrick 2026-12-17).
const TEX_DIR := "res://assets/textures/polyhaven/"
## Real photographed sky (Patrick 2026-12-17: procedural sky was
## "trash" — flat pale gradient, no clouds/sun). Poly Haven
## "Kloofendal 48d Partly Cloudy (Pure Sky)", CC0, 1K (smallest
## option, data-sensitive; converted HDR->EXR for Godot import,
## VRAM HDR-compressed to ~683 KB in the pack). Pure-sky variant:
## clouds + sun disk + horizon haze, no ground/trees to clash
## with the map. Credit in CREDITS.md.
const SKY_HDRI := "res://assets/sky/kloofendal_puresky_1k.exr"

static func make_world_environment() -> WorldEnvironment:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC
	sky.radiance_size = Sky.RADIANCE_SIZE_128 # cheap IBL, no per-frame cost
	if ResourceLoader.exists(SKY_HDRI):
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = load(SKY_HDRI) as Texture2D
		# HDR sky through ACES: >1 keeps blue saturated and the sun
		# disk hot enough for the glow pass, without washing clouds.
		pano.energy_multiplier = 1.35
		sky.sky_material = pano
	else:
		# Fallback only if the HDRI is missing from the pack.
		var m := ProceduralSkyMaterial.new()
		m.sky_top_color = Color(0.10, 0.28, 0.58)
		m.sky_horizon_color = Color(0.76, 0.82, 0.88)
		m.sky_curve = 0.09
		m.sky_energy_multiplier = 1.15
		m.ground_bottom_color = Color(0.16, 0.14, 0.12)
		m.ground_horizon_color = Color(0.62, 0.58, 0.50)
		m.ground_curve = 0.06
		m.sun_angle_max = 8.0
		m.sun_curve = 0.08
		sky.sky_material = m
	e.sky = sky
	# Yaw so the photographed sun sits near the DirectionalLight
	# azimuth (arena sun yaw -35 deg): shadows and sky agree.
	e.sky_rotation = Vector3(0.0, deg_to_rad(12.0), 0.0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 1.05
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Film grade: ACES rolls highlights off like a camera instead of
	# clipping to white/blue the way Linear did.
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = _brightness
	e.tonemap_white = 5.0
	e.adjustment_enabled = false # Medium+ via apply_level
	e.adjustment_brightness = 1.02
	e.adjustment_contrast = 1.09
	e.adjustment_saturation = 1.10
	# Aerial perspective: distance desaturates toward warm haze.
	# Post defaults are the LOW tier: apply_level (called from
	# _stage_menu) owns the tiers, and the staged boot renders the
	# arena behind the loading screen before that — Low/Medium must
	# not pay High post for those frames.
	e.fog_enabled = false # Medium+ via apply_level
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = Color(0.74, 0.78, 0.84)
	e.fog_light_energy = 1.0
	e.fog_sun_scatter = 0.28
	e.fog_density = 0.006
	e.fog_depth_begin = 30.0
	e.fog_depth_end = 110.0
	e.fog_sky_affect = 0.12 # HDRI horizon already hazed; don't wash it
	e.fog_height = 1.2
	e.fog_height_density = 0.012
	# Simplified Compatibility glow: emissive strips/sun bloom only.
	e.glow_enabled = false # High only via apply_level
	e.glow_intensity = 0.35
	e.glow_bloom = 0.06
	e.glow_hdr_threshold = 1.05
	# SSAO exists in Compatibility (4.7); tier-gated in apply_level.
	e.ssao_enabled = false # High only via apply_level
	e.ssao_radius = 1.1
	e.ssao_intensity = 1.35
	e.ssao_power = 1.4
	e.ssao_detail = 0.6
	e.ssao_horizon = 0.06
	e.ssao_sharpness = 0.92
	e.ssao_light_affect = 0.25
	_env = e
	we.environment = e
	return we

## Tier the post stack: Low drops fog/grade/SSAO/glow; Medium adds
## fog+grade; High adds SSAO+glow. Called by
## FeelAdaptiveQuality.apply_level so adaptive steps move post too.
static func apply_level(level: int) -> void:
	var l := clampi(level, 0, 2)
	# Material maps: Low albedo-only triplanar (3 samples/px),
	# Medium +normal (6), High +roughness map (9). Anisotropy
	# only on High (bandwidth on tile GPUs).
	for e in _pbr_registry:
		var mat: StandardMaterial3D = e["mat"]
		if mat == null:
			continue
		mat.normal_enabled = l >= 1 and e["normal"] != null
		if l >= 1 and e["normal"] != null:
			mat.normal_texture = e["normal"]
		mat.roughness_texture = e["rough"] if l >= 2 else null
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC \
			if l >= 2 else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if _probe != null and is_instance_valid(_probe):
		_probe.visible = l >= 1 # probe specular sampling off on Low
	if _env == null:
		return
	# Post: SSAO + glow are full-screen multi-pass — High only now
	# (Medium was paying both at 0.75 scale on a 2019 GPU).
	_env.ssao_enabled = l >= 2
	_env.glow_enabled = l >= 2
	_env.fog_enabled = l >= 1 # depth+height fog per-pixel; map is 56 m
	_env.adjustment_enabled = l >= 1
	_env.tonemap_exposure = _brightness # player brightness survives tier steps
	if l == 0:
		# Baked-ambient substitute: flat sky-bounce colour instead
		# of sky radiance sampling + reflections every pixel.
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_env.ambient_light_color = Color(0.62, 0.70, 0.84)
		_env.ambient_light_energy = 1.28 # baked-sun brightness match
		_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	else:
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		# SkyFill directional is off below High; its bounce is
		# baked into a stronger ambient so shadow sides don't
		# crush to black (verified in bench captures).
		_env.ambient_light_energy = 1.30 if l >= 2 else 1.88 # baked-sun brightness match
		_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

static func _tex(path: String) -> Texture2D:
	var t := load(path) as Texture2D
	if t != null:
		return t
	# Source tree before editor import: raw image fallback.
	# Exported packs always take the imported ETC2/ASTC path above.
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null:
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _pbr(set_name: String, tint: Color, roughness: float,
		metallic: float, uv_scale: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	var alb := TEX_DIR + set_name + "_diff_512.jpg"
	if ResourceLoader.exists(alb):
		mat.albedo_texture = _tex(alb)
	var nor := TEX_DIR + set_name + "_nor_gl_512.jpg"
	if ResourceLoader.exists(nor):
		mat.normal_enabled = true
		mat.normal_texture = _tex(nor)
		mat.normal_scale = 0.65
	var rgh := TEX_DIR + set_name + "_rough_512.jpg"
	if ResourceLoader.exists(rgh):
		mat.roughness_texture = _tex(rgh)
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.roughness = roughness
	mat.metallic = metallic
	mat.metallic_specular = 0.42
	# Triplanar world-space UV: constant texel density on any mesh,
	# no stretched casual look, one material for the whole map.
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * uv_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	register_pbr_material(mat)
	return mat

static var _ground_mat: StandardMaterial3D
static var _cover_mat: StandardMaterial3D
static var _strip_mat: StandardMaterial3D

static func ground_material() -> StandardMaterial3D:
	if _ground_mat == null:
		_ground_mat = _pbr("asphalt", Color(0.62, 0.60, 0.58), 0.94, 0.0, 0.16)
	return _ground_mat

static func cover_material() -> StandardMaterial3D:
	if _cover_mat == null:
		# Weathered painted steel/concrete, desaturated blue-grey —
		# replaces glossy neon blue (metallic .367/rough .057).
		_cover_mat = _pbr("container", Color(0.85, 0.90, 0.95), 0.68, 0.08, 0.22)
	return _cover_mat

static func strip_material() -> StandardMaterial3D:
	if _strip_mat == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.40, 0.18, 0.07)
		mat.roughness = 0.4
		mat.metallic = 0.1
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.32, 0.08)
		mat.emission_energy_multiplier = 0.12 # was 10: clipped white
		_strip_mat = mat
	return _strip_mat

## Restyle the loaded map visual: PBR ground/cover, tamed emissive,
## visibility-range LOD. Ground = largest flat mesh by AABB area.
static func apply_arena_materials(scene: Node3D) -> void:
	var meshes: Array[MeshInstance3D] = []
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		meshes.append(node as MeshInstance3D)
	var ground: MeshInstance3D = null
	var best := 0.0
	for mi in meshes:
		if mi.mesh == null:
			continue
		var aabb := mi.get_aabb()
		var area := aabb.size.x * aabb.size.z
		if aabb.size.y < 1.2 and area > best:
			best = area
			ground = mi
	for mi in meshes:
		if mi.mesh == null:
			continue
		mi.visibility_range_end = 95.0
		mi.visibility_range_end_margin = 8.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		for surf in mi.mesh.get_surface_count():
			var old := mi.mesh.surface_get_material(surf) as StandardMaterial3D
			if old != null and old.emission_enabled:
				mi.set_surface_override_material(surf, strip_material())
			elif mi == ground:
				mi.set_surface_override_material(surf, ground_material())
			else:
				mi.set_surface_override_material(surf, cover_material())

## Sun tuned for ACES: stronger warm key, soft-ish shadow edge,
## normal bias against acne without peter-panning.
static func apply_sun(sun: DirectionalLight3D) -> void:
	sun.light_color = Color(1.0, 0.90, 0.78)
	sun.light_energy = 2.55 # +0.25: baked sun (no shadow-map lift) matched to old brightness
	sun.light_angular_distance = 0.35 # tighter sun disk
	# BAKED SUN (Patrick 2026-12-20): no dynamic shadow map on
	# any tier — footprints/AO baked in add_static_gi, blob
	# shadows ground characters. Diffuse sun shading stays.
	sun.shadow_enabled = false
	sun.directional_shadow_blend_splits = false
	sun.directional_shadow_max_distance = 65.0
	sun.directional_shadow_split_1 = 0.12
	sun.directional_shadow_split_2 = 0.32
	sun.directional_shadow_split_3 = 0.62
	sun.directional_shadow_fade_start = 0.85
	sun.directional_shadow_pancake_size = 12.0

## Baked-once reflection probe + baked-AO contact shadows + cover
## occluders: the static-GI substitutes Compatibility can afford.
static func add_static_gi(root: Node3D, blocks: Array) -> void:
	var probe := ReflectionProbe.new()
	probe.name = "ArenaReflectionProbe"
	probe.position = Vector3(0.0, 4.0, 0.0)
	probe.size = Vector3(64.0, 14.0, 44.0)
	probe.origin_offset = Vector3.ZERO
	probe.intensity = 0.92
	probe.max_distance = 80.0
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.box_projection = true
	probe.enable_shadows = false
	root.add_child(probe)
	_probe = probe
	# BAKED LIGHTING (Patrick 2026-12-19): LightmapGI baking needs
	# RenderingDevice hardware + UV2 on every map mesh, so static
	# sun shadows + contact AO are baked into ONE merged unshaded mesh (1 draw call,
	# replaces ~40 transparent AO quads + their overdraw, and the
	# ArrayOccluders whose CPU raster cost bought nothing once the
	# static map merged into per-material draws). Shadow footprint =
	# convex hull of the block rect and the rect projected along the
	# sun direction by its top height. This is what lets Low turn
	# dynamic shadows fully off and still read grounded.
	var ao_mat := StandardMaterial3D.new()
	ao_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ao_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ao_mat.vertex_color_use_as_albedo = true
	ao_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(ao_mat)
	# Sun travel direction on XZ (sun yaw -35, pitch -42 in arena).
	var sun_xz := Vector2(0.574, -0.819).normalized()
	var shadow_len_per_m := 1.0 / tan(deg_to_rad(42.0))
	for b in blocks:
		var c: Vector3 = b["c"]
		var s: Vector3 = b["s"]
		var pos := Vector3(c.x, 0.0, -c.y)
		var size := Vector3(s.x, s.z, s.y)
		var rot := deg_to_rad(float(b.get("rot", 0.0)))
		var top_y: float = c.z + 2.2 + size.y * 0.5
		var corners: Array[Vector2] = []
		for lx in [-0.5, 0.5]:
			for lz in [-0.5, 0.5]:
				var local := Vector2(lx * size.x, lz * size.z)
				var world := Vector2(
					pos.x + local.x * cos(rot) + local.y * sin(rot),
					pos.z - local.x * sin(rot) + local.y * cos(rot))
				corners.append(world)
		# Baked sun shadow (all blocks incl. overhead stacks).
		var off := sun_xz * top_y * shadow_len_per_m
		var hull_pts: Array[Vector2] = []
		for p in corners:
			hull_pts.append(p)
			hull_pts.append(p + off)
		# Penumbra: wider, fainter hull under the core so the
		# baked edge reads soft like the old blurred shadow map
		# instead of a hard decal stamp.
		var pen_pts: Array[Vector2] = []
		for p in corners:
			var grow_dir := (p - Vector2(pos.x, pos.z)).normalized()
			pen_pts.append(p + grow_dir * 0.45)
			pen_pts.append(p + grow_dir * 0.45 + off * 1.12)
		_baked_poly(st, _convex_hull(pen_pts), 0.018, 0.10)
		_baked_poly(st, _convex_hull(hull_pts), 0.020, 0.24)
		# Contact AO only where the block meets the ground.
		if b.get("kind", "") == "solid":
			var ao_pts: Array[Vector2] = []
			var grow := Vector2(0.55, 0.55)
			for lx in [-0.5, 0.5]:
				for lz in [-0.5, 0.5]:
					var local := Vector2(lx * (size.x + grow.x * 2.0),
						lz * (size.z + grow.y * 2.0))
					ao_pts.append(Vector2(
						pos.x + local.x * cos(rot) + local.y * sin(rot),
						pos.z - local.x * sin(rot) + local.y * cos(rot)))
			# Order corners as a quad (lx/lz loop gives bowtie order).
			_baked_poly(st, [ao_pts[0], ao_pts[1], ao_pts[3], ao_pts[2]], 0.015, 0.30)
	var baked := MeshInstance3D.new()
	baked.name = "BakedLighting"
	baked.mesh = st.commit()
	baked.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(baked)

static func _baked_poly(st: SurfaceTool, pts: Array, y: float, alpha: float) -> void:
	if pts.size() < 3:
		return
	# Ensure CCW in XZ viewed from above (+Y normal): signed area.
	var area := 0.0
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		area += a.x * b.y - b.x * a.y
	var ordered: Array = pts.duplicate()
	if area > 0.0:
		ordered.reverse()
	for i in range(1, ordered.size() - 1):
		for p in [ordered[0], ordered[i], ordered[i + 1]]:
			var v: Vector2 = p
			st.set_normal(Vector3.UP)
			st.set_color(Color(0, 0, 0, alpha))
			st.add_vertex(Vector3(v.x, y, v.y))

static func _convex_hull(points: Array[Vector2]) -> Array:
	var pts: Array[Vector2] = points.duplicate()
	pts.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.x < b.x or (a.x == b.x and a.y < b.y))
	var uniq: Array[Vector2] = []
	for p in pts:
		if uniq.is_empty() or uniq[uniq.size() - 1] != p:
			uniq.append(p)
	if uniq.size() < 3:
		return uniq
	var cross := func(o: Vector2, a: Vector2, b: Vector2) -> float:
		return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
	var lower: Array[Vector2] = []
	for p in uniq:
		while lower.size() >= 2 and cross.call(lower[lower.size() - 2], lower[lower.size() - 1], p) <= 0.0:
			lower.pop_back()
		lower.append(p)
	var upper: Array[Vector2] = []
	for i in range(uniq.size() - 1, -1, -1):
		var p := uniq[i]
		while upper.size() >= 2 and cross.call(upper[upper.size() - 2], upper[upper.size() - 1], p) <= 0.0:
			upper.pop_back()
		upper.append(p)
	lower.pop_back()
	upper.pop_back()
	lower.append_array(upper)
	return lower

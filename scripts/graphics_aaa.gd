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
## Baked-once probes (arena + optional interior, e.g. Dry Dock
## hall): tier-hidden together on Low. See
## docs/aaa-renderer-decision.md for the renderer/probe evidence.
static var _probes: Array = []
## PBR materials whose normal/roughness maps tier with graphics
## level (fragment cost: triplanar = 3 samples per map per pixel).
static var _pbr_registry: Array = []

## Warm late-afternoon grade (visual2-light, 2026-12-21): the
## reference is hazy, muted and warm-keyed, not saturated noon
## blue. One baseline constant so the normal grade and the
## low-HP ramp can never drift apart again.
const BASE_SATURATION := 0.84 # grade-dec22: muted filmic, cartoon saturation was main tell
## Low-HP desaturation (Phase 4): amount 0 = normal grade
## (BASE_SATURATION), 1 = near-grey (0.30). TouchUI drives it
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
		_env.adjustment_saturation = lerpf(BASE_SATURATION, 0.30, _low_hp_amount)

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
## Sky grade shader (visual3-sky): softens/warms the panorama,
## melts it into fog-coloured horizon haze, paints the sun glow
## on the baked-shadow sun direction. See the shader header.
const SKY_SHADER := "res://shaders/late_afternoon_sky.gdshader"
## Toward-sun direction of the arena sun (yaw -35, pitch -42 in
## arena_neon; the same sun add_static_gi bakes footprints from:
## shadow travel XZ (0.574, -0.819) normalised). The sky glow,
## the directional key and the baked shadows all agree.
const SUN_DIR := Vector3(-0.426, 0.669, 0.609)

static var _sky_pano_cache: Texture2D
static var _sky_pano_tried := false

## The photographed panorama, imported texture first (exported
## packs and any tree that ran --import: ETC2/ASTC HDR, ~683 KB).
## If that load returns null the import cache is missing, so
## decode the raw source EXR instead — same photo, uncompressed,
## capture-worktree only cost. Cached: make_world_environment
## can run more than once per session and the EXR decode is the
## expensive part. Null only if both paths fail.
static func _sky_panorama() -> Texture2D:
	if _sky_pano_tried:
		return _sky_pano_cache
	_sky_pano_tried = true
	if ResourceLoader.exists(SKY_HDRI):
		_sky_pano_cache = load(SKY_HDRI) as Texture2D
	if _sky_pano_cache == null:
		var img := Image.load_from_file(
			ProjectSettings.globalize_path(SKY_HDRI))
		if img != null and not img.is_empty():
			img.generate_mipmaps() # shader samples textureLod
			_sky_pano_cache = ImageTexture.create_from_image(img)
			push_warning("[GraphicsAAA] sky import cache missing; "
				+ "using raw EXR panorama (run --import for the "
				+ "compressed texture)")
	if _sky_pano_cache == null:
		push_warning("[GraphicsAAA] sky panorama FAILED to load; "
			+ "gradient-only sky (use_pano=0) — renders from this "
			+ "tree do not show the real sky")
	return _sky_pano_cache

static func make_world_environment() -> WorldEnvironment:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC
	sky.radiance_size = Sky.RADIANCE_SIZE_128 # cheap IBL, no per-frame cost
	# Load first, null-check the RESULT: ResourceLoader.exists()
	# passes on the source .exr even when the imported cache is
	# missing (fresh capture worktree — .godot/ is gitignored,
	# so every new worktree starts without it), and a null
	# panorama renders a void/flat-gradient sky — that was the
	# Dry Dock dark-void capture, then the flat-gradient one
	# (gs-sky-dec22: fresh worktree, test fails=2 on the pano
	# checks, probe sky had zero clouds). _sky_panorama falls
	# back to the raw source EXR so a missing import cache can
	# never silently downgrade the sky again; the shader's
	# gradient (use_pano = 0) is now last resort only, and it
	# warns loudly instead of passing as a real render.
	var pano_tex := _sky_panorama()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load(SKY_SHADER) as Shader
	sky_mat.set_shader_parameter("use_pano", 1.0 if pano_tex != null else 0.0)
	if pano_tex != null:
		sky_mat.set_shader_parameter("pano", pano_tex)
	sky_mat.set_shader_parameter("sun_dir", SUN_DIR)
	sky.sky_material = sky_mat
	e.sky = sky
	# No sky_rotation: panorama yaw lives in the shader
	# (pano_yaw), so the photographed sun, the painted glow and
	# the baked shadows stay locked together.
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# shade-dec22 hemisphere fake, measured: sky-source ambient
	# is BLACK on vertical faces in Compatibility here (Medium
	# shade sides rendered RGB 0,0,0 with fill off; contribution
	# 1.0 = black, 0.0 = ambient colour works). So the old
	# ambient_light_energy was a no-op and shade was SkyFill-
	# only on High, black on Medium. Contribution 0.55 blends
	# 45% warm ground-bounce colour under the sky term (0.30
	# measured too flat/warm: shade sat 0.23->0.14): shade
	# reads bounced daylight, not blue void. Energy stays near
	# grade-dec22's lowered fill (flat ambient reads cartoon);
	# the directional SkyFill re-aim carries most of the lift.
	e.ambient_light_color = Color(0.72, 0.67, 0.58)
	e.ambient_light_sky_contribution = 0.55
	e.ambient_light_energy = 1.12
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Film grade: ACES rolls highlights off like a camera instead of
	# clipping to white/blue the way Linear did.
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = _brightness
	e.tonemap_white = 4.0 # grade-dec22: earlier highlight rolloff
	e.adjustment_enabled = true # grade-dec22: adjustment is free in Compatibility, Low gets grade too
	e.adjustment_brightness = 0.99
	e.adjustment_contrast = 1.12 # grade-dec22 filmic contrast
	e.adjustment_saturation = BASE_SATURATION
	# Aerial perspective: distance desaturates toward warm haze.
	# Post defaults are the LOW tier: apply_level (called from
	# _stage_menu) owns the tiers, and the staged boot renders the
	# arena behind the loading screen before that — Low/Medium must
	# not pay High post for those frames.
	e.fog_enabled = true # grade-dec22: aerial perspective all tiers (depth fog cheap, 56m map)
	e.fog_mode = Environment.FOG_MODE_DEPTH
	# Warm haze, not blue-grey: this colour is also what washes
	# the sky toward a pale warm horizon (sky_affect), which is
	# most of the reference's late-afternoon feel.
	# Matched to the sky shader's horizon haze so distant
	# geometry fades into the same colour the sky melts to.
	e.fog_light_color = Color(0.72, 0.68, 0.61) # grade-dec22 greyer haze, less beige cartoon
	e.fog_light_energy = 0.95
	e.fog_sun_scatter = 0.45
	e.fog_density = 0.009
	e.fog_depth_begin = 16.0 # grade-dec22: haze starts inside map, depth cue
	e.fog_depth_end = 85.0
	e.fog_sky_affect = 0.08 # shader owns the horizon melt now; fog washing the sky too double-flattened it
	e.fog_height = 1.2
	e.fog_height_density = 0.010
	# Simplified Compatibility glow: emissive strips/sun bloom only.
	e.glow_enabled = false # High only via apply_level
	e.glow_intensity = 0.25
	e.glow_bloom = 0.03
	e.glow_hdr_threshold = 1.20 # sun/emissive only, not white clouds
	# SSAO exists in Compatibility (4.7); tier-gated in apply_level.
	e.ssao_enabled = false # High only via apply_level
	e.ssao_radius = 1.6
	e.ssao_intensity = 2.10 # grade-dec22 stronger baked-feel AO
	e.ssao_power = 1.9
	e.ssao_detail = 0.8
	e.ssao_horizon = 0.08
	e.ssao_sharpness = 0.85
	e.ssao_light_affect = 0.15 # occlusion also bites on sunlit bases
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
	for p in _probes:
		if p != null and is_instance_valid(p):
			(p as ReflectionProbe).visible = l >= 1 # probe sampling off on Low
	if _env == null:
		return
	# Post: SSAO + glow are full-screen multi-pass — High only now
	# (Medium was paying both at 0.75 scale on a 2019 GPU).
	_env.ssao_enabled = l >= 2
	_env.glow_enabled = l >= 2
	_env.fog_enabled = true # grade-dec22 all tiers
	_env.adjustment_enabled = true # grade-dec22 all tiers, free
	_env.tonemap_exposure = _brightness # player brightness survives tier steps
	if l == 0:
		# Baked-ambient substitute: flat sky-bounce colour instead
		# of sky radiance sampling + reflections every pixel.
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		# Warm-grey bounce to match the graded sky/fog; the old
		# blue 0.62/0.70/0.84 at 1.28 washed Low flat lavender.
		# shade-dec22: Low has no SkyFill and no probe, flat
		# colour ambient is the only shade lift. Measured at
		# (0.64,0.60,0.53)@0.95 shade was val 0.10 (near-black,
		# contrast crush). Neutral colour (warm flat ambient is
		# the only shade light on Low, warm = blue identity
		# erased, measured sat 0.06) at product ~0.89: shade
		# readable on the 2019-phone tier, sun side runs bright
		# — readability over modelling here.
		_env.ambient_light_color = Color(0.60, 0.60, 0.59)
		_env.ambient_light_sky_contribution = 0.0
		_env.ambient_light_energy = 1.48
		_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	else:
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		# SkyFill directional runs Medium+High (off on Low).
		# shade-dec22: warm bounce blend restored after a Low
		# step (Low overwrites ambient colour/contribution).
		# Medium keeps SkyFill now (feel_adaptive_quality) and
		# gets a touch more ambient than High (no SSAO there).
		_env.ambient_light_color = Color(0.72, 0.67, 0.58)
		_env.ambient_light_sky_contribution = 0.55
		_env.ambient_light_energy = 1.12 if l >= 2 else 1.20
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
	sun.light_color = Color(1.0, 0.85, 0.68) # late-afternoon warm key
	sun.light_energy = 2.95 # grade-dec22 stronger key vs lower fill = modelling # stronger key now ambient no longer washes the scene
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

## Baked-once reflection probes + baked-AO contact shadows: the
## static-GI substitutes Compatibility can afford. `interior` is
## an optional second probe volume ({pos, size, intensity}) for a
## roofed space (Dry Dock hall): the arena probe captures sky, so
## interior metal/ambient read outdoor-blue and the hall lit like
## the apron (before-hall capture, docs/aaa-renderer-decision.md).
## The interior probe captures the hall itself once; box
## projection keeps reflections local, and its smaller volume wins
## the blend inside. Same UPDATE_ONCE cost class as the arena
## probe, tier-hidden on Low with it. It does NOT stop diffuse
## sun leaking through the roof — that is the vertex bake's job
## (baked_vertex_tint below); probe = ambient/reflection colour.
static func add_static_gi(root: Node3D, blocks: Array,
		interior: Dictionary = {}) -> void:
	_probes.clear()
	var probe := ReflectionProbe.new()
	probe.name = "ArenaReflectionProbe"
	probe.position = Vector3(0.0, 4.0, 0.0)
	probe.size = Vector3(64.0, 14.0, 44.0)
	probe.origin_offset = Vector3.ZERO
	probe.intensity = 0.65 # sky reflections were blue-washing container sides
	probe.max_distance = 80.0
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.box_projection = true
	probe.enable_shadows = false
	root.add_child(probe)
	_probes.append(probe)
	if not interior.is_empty():
		var inner := ReflectionProbe.new()
		inner.name = "InteriorReflectionProbe"
		inner.position = interior.get("pos", Vector3.ZERO)
		inner.size = interior.get("size", Vector3(10, 4, 10))
		inner.origin_offset = Vector3.ZERO
		inner.intensity = float(interior.get("intensity", 1.0))
		inner.max_distance = 40.0
		inner.update_mode = ReflectionProbe.UPDATE_ONCE
		inner.box_projection = true
		inner.enable_shadows = false
		root.add_child(inner)
		_probes.append(inner)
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
	# Cull off + draw after ground paint: in the light1 capture
	# NO baked footprint was visible inside the arena at any
	# alpha — the hull winding faces away from above, so back-
	# face culling ate the whole grounding layer. One flat
	# merged mesh; double-sided costs nothing measurable.
	ao_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ao_mat.render_priority = 1 # darken paint lines too, not under them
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
		# visual3: TRUE vertex-alpha penumbra. The old stack of
		# 4 flat-alpha stepped polygons read as chevron slabs in
		# the redo4 centre_lane frame no matter how small each
		# step was. Now: one core fill + two concentric offset
		# rings whose shared vertices carry matching alphas, so
		# alpha interpolates continuously to zero at the outer
		# edge — no band exists to see. Per-vertex alpha also
		# fades toward the shadow tip (penumbra widens with
		# distance from the caster, reference long shadows).
		# Same single merged mesh / 1 draw; ~3x the tris of the
		# stepped version on a mesh that was ~2k tris total.
		var hull := _convex_hull(hull_pts)
		# depth-dec22: core down, penumbra in — the wide soft hull
		# read as a fog blob and the base seam (below) now carries
		# the grounding, so the cast shadow can be a shadow again.
		var core_a := 0.46
		var hull_alphas: Array[float] = []
		for p in hull:
			var t: float = clampf((p - Vector2(pos.x, pos.z)).dot(sun_xz)
				/ maxf(off.length(), 0.001), 0.0, 1.0)
			hull_alphas.append(core_a * (1.0 - 0.40 * t))
		var pen_w := clampf(0.42 + top_y * 0.13, 0.58, 1.02) # depth-dec22 tighter edge
		var mid := _offset_poly(hull, pen_w * 0.38)
		var outer := _offset_poly(hull, pen_w)
		var mid_alphas: Array[float] = []
		var zero_alphas: Array[float] = []
		for a in hull_alphas:
			mid_alphas.append(a * 0.42)
			zero_alphas.append(0.0)
		_baked_ring(st, hull, mid, 0.019, hull_alphas, mid_alphas)
		_baked_ring(st, mid, outer, 0.018, mid_alphas, zero_alphas)
		_baked_fill(st, hull, 0.020, hull_alphas, core_a * 0.94)
		# Contact AO only where the block meets the ground.
		if b.get("kind", "") == "solid":
			# Same continuous-ring treatment: tight dark seam at
			# the base fading to nothing ~1 m out, replacing the
			# 3 stepped contact slabs.
			# depth-dec22: tight dark seam at the wall line fading
			# by 0.68 m (was a 0.44 wash to 1.05 m stacked under the
			# hull + ground wash = triple blob, boxes still floated
			# because nothing was darkest AT the contact line).
			# Alpha is directional: the sun-opposite side of the
			# seam is darkest, the sun side keeps a lit sliver.
			var rings: Array = []
			for grow in [0.03, 0.24, 0.68]:
				var rect: Array[Vector2] = []
				for lx in [-0.5, 0.5]:
					for lz in [-0.5, 0.5]:
						var local := Vector2(lx * (size.x + grow * 2.0),
							lz * (size.z + grow * 2.0))
						rect.append(Vector2(
							pos.x + local.x * cos(rot) + local.y * sin(rot),
							pos.z - local.x * sin(rot) + local.y * cos(rot)))
				# Order corners as a quad (lx/lz loop gives bowtie).
				rings.append([rect[0], rect[1], rect[3], rect[2]])
			var seam_a: Array[float] = []
			var mid_a: Array[float] = []
			for p in rings[0]:
				var dir: Vector2 = (p - Vector2(pos.x, pos.z)).normalized()
				var side := 0.80 + 0.42 * maxf(dir.dot(sun_xz), 0.0)
				seam_a.append(minf(0.66 * side, 0.74))
				mid_a.append(0.34 * side)
			_baked_ring(st, rings[0], rings[1], 0.021, seam_a, mid_a)
			_baked_ring(st, rings[1], rings[2], 0.021,
				mid_a, [0.0, 0.0, 0.0, 0.0])
			_baked_fill(st, rings[0], 0.021, seam_a, 0.66)
	var baked := MeshInstance3D.new()
	baked.name = "BakedLighting"
	baked.mesh = st.commit()
	baked.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(baked)

static func _baked_vert(st: SurfaceTool, p: Vector2, y: float, alpha: float) -> void:
	st.set_normal(Vector3.UP)
	st.set_color(Color(0.03, 0.02, 0.015, alpha)) # warm near-black, not void black
	st.add_vertex(Vector3(p.x, y, p.y))

## Fan fill with per-vertex alpha (centroid alpha given) so the
## core can fade toward the shadow tip without a visible edge.
static func _baked_fill(st: SurfaceTool, pts: Array, y: float,
		alphas: Array, centre_alpha: float) -> void:
	if pts.size() < 3:
		return
	var centre := Vector2.ZERO
	for p in pts:
		centre += p
	centre /= float(pts.size())
	for i in pts.size():
		var j := (i + 1) % pts.size()
		_baked_vert(st, centre, y, centre_alpha)
		_baked_vert(st, pts[i], y, alphas[i])
		_baked_vert(st, pts[j], y, alphas[j])

## Quad-strip ring between two same-count, same-order polygons
## with per-vertex alpha on both loops — the continuous
## penumbra/contact falloff. Shared-edge alphas match the
## neighbouring ring/fill exactly, so no step can appear.
static func _baked_ring(st: SurfaceTool, inner: Array, outer: Array,
		y: float, inner_alphas: Array, outer_alphas: Array) -> void:
	if inner.size() < 3 or inner.size() != outer.size():
		return
	for i in inner.size():
		var j := (i + 1) % inner.size()
		_baked_vert(st, inner[i], y, inner_alphas[i])
		_baked_vert(st, outer[i], y, outer_alphas[i])
		_baked_vert(st, outer[j], y, outer_alphas[j])
		_baked_vert(st, inner[i], y, inner_alphas[i])
		_baked_vert(st, outer[j], y, outer_alphas[j])
		_baked_vert(st, inner[j], y, inner_alphas[j])

## Miter offset of a convex polygon (shadow hull) by `dist`,
## preserving vertex count/order so rings correspond 1:1.
static func _offset_poly(pts: Array, dist: float) -> Array:
	var n := pts.size()
	var area := 0.0
	for i in n:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	var side := 1.0 if area > 0.0 else -1.0 # CCW: outward is right of edge
	var normals: Array[Vector2] = []
	for i in n:
		var e: Vector2 = pts[(i + 1) % n] - pts[i]
		normals.append(Vector2(e.y, -e.x).normalized() * side)
	var out: Array = []
	for i in n:
		var dir := (normals[(i + n - 1) % n] + normals[i]).normalized()
		var miter := dist / maxf(dir.dot(normals[i]), 0.4)
		out.append(pts[i] + dir * miter)
	return out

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

## --- Layout-aware baked vertex AO/GI tint (2026-12-22) ------------
## LightmapGI is not feasible on these maps today (no UV2 anywhere:
## triplanar world-UV PBR on merged procedural/CC0 meshes, and the
## bake itself needs a RenderingDevice renderer — see
## docs/aaa-renderer-decision.md). This is the same idea at vertex
## resolution, multiplied into the tint-bake vertex colours during
## ArenaNeon._merge_static: zero extra draws, zero per-frame cost,
## works on Low where SSAO/probes are off.
##
## What it adds over the existing bakes (ground footprint/contact
## mesh above, container-local base AO, ground variation grid):
## - OVERHEAD occlusion: verts under a roof/awning/tunnel-roof/
##   stacked load lose sky+sun — the Dry Dock hall and tunnel
##   interior stop lighting like the open apron. Vertex colour is
##   albedo, so it scales the shadowless sun term too.
## - NEIGHBOUR occlusion: vertical faces near a taller block lose
##   sky on that side (wall bases in alleys, container sides in
##   stacks, hall walls behind cover).
## - Warm bounce tint where occlusion is high: occluded light is
##   ground bounce, not sky, so it warms as it darkens.
## Ground verts take the overhead term only (the footprint mesh
## already owns cast shadows/contact on the floor; doubling it
## read as fog blobs in depth-dec22).

const BAKE_CELL := 3.0
const BAKE_REACH := 3.0 # neighbour-occlusion range, metres
const BAKE_MAX_OCC := 0.62 # readability floor: cover stays visible

## Spatial hash of layout occluders. `layout` entries are ArenaNeon
## layout dicts ({pos, size, rot}); returns {Vector2i cell: Array of
## precomputed occluder dicts}. Build-time only.
static func make_occluder_grid(layout: Array) -> Dictionary:
	var grid: Dictionary = {}
	for b in layout:
		var pos: Vector3 = b["pos"]
		var size: Vector3 = b["size"]
		var rot := deg_to_rad(float(b.get("rot", 0.0)))
		var occ := {
			"cx": pos.x, "cz": pos.z,
			"hx": size.x * 0.5, "hz": size.z * 0.5,
			"top": pos.y + size.y * 0.5,
			"bottom": pos.y - size.y * 0.5,
			"cos": cos(rot), "sin": sin(rot),
		}
		# World AABB half extents of the rotated footprint.
		var ahx: float = absf(occ["hx"] * occ["cos"]) \
			+ absf(occ["hz"] * occ["sin"])
		var ahz: float = absf(occ["hx"] * occ["sin"]) \
			+ absf(occ["hz"] * occ["cos"])
		occ["ahx"] = ahx
		occ["ahz"] = ahz
		var x0 := int(floor((pos.x - ahx - BAKE_REACH) / BAKE_CELL))
		var x1 := int(floor((pos.x + ahx + BAKE_REACH) / BAKE_CELL))
		var z0 := int(floor((pos.z - ahz - BAKE_REACH) / BAKE_CELL))
		var z1 := int(floor((pos.z + ahz + BAKE_REACH) / BAKE_CELL))
		for cx in range(x0, x1 + 1):
			for cz in range(z0, z1 + 1):
				var key := Vector2i(cx, cz)
				if not grid.has(key):
					grid[key] = []
				grid[key].append(occ)
	return grid

## Baked AO/GI multiplier for one merged-static vertex.
## `overhead_only` for ground verts. Returns white where nothing
## occludes (backdrop/skyline verts: grid lookup misses).
static func baked_vertex_tint(pos: Vector3, normal: Vector3,
		grid: Dictionary, overhead_only: bool = false) -> Color:
	if pos.y > 7.5:
		return Color.WHITE # above every layout occluder (skyline)
	var key := Vector2i(int(floor(pos.x / BAKE_CELL)),
		int(floor(pos.z / BAKE_CELL)))
	var occs: Array = grid.get(key, [])
	if occs.is_empty():
		return Color.WHITE
	var occ_total := 0.0
	var up_facing := normal.y > 0.7
	for o in occs:
		var dx: float = pos.x - o["cx"]
		var dz: float = pos.z - o["cz"]
		if absf(dx) > o["ahx"] + BAKE_REACH \
				or absf(dz) > o["ahz"] + BAKE_REACH:
			continue
		# Into the block's local XZ (rot is rotation.y degrees;
		# Godot Y-rotation maps local +X toward -Z for +rot).
		var lx: float = dx * o["cos"] - dz * o["sin"]
		var lz: float = dx * o["sin"] + dz * o["cos"]
		var ex: float = maxf(absf(lx) - o["hx"], 0.0)
		var ez: float = maxf(absf(lz) - o["hz"], 0.0)
		var dist := sqrt(ex * ex + ez * ez)
		# Own block: surface verts sit on/inside its footprint
		# within its height band. A roof over the vertex has the
		# vertex BELOW its band, so it still occludes.
		if dist < 0.02 and pos.y >= o["bottom"] - 0.06 \
				and pos.y <= o["top"] + 0.06:
			continue
		if o["bottom"] > pos.y + 0.25 and dist < 1.2:
			# Overhead: roof/awning/tunnel/load above. Strength
			# grows with clearance (deeper interior = darker)
			# and fades past the roof edge so doorways gradient.
			var depth := clampf((o["bottom"] - pos.y) / 2.5, 0.35, 1.0)
			occ_total += 0.55 * depth * (1.0 - dist / 1.2)
		elif not overhead_only and not up_facing \
				and o["top"] > pos.y + 0.3 and dist > 0.02 \
				and dist < BAKE_REACH:
			# Neighbour: taller block beside a vertical face.
			# Facing term: only the side turned toward it loses sky.
			var to_block := Vector2(-dx, -dz)
			var facing := 0.0
			if to_block.length() > 0.001:
				facing = clampf(Vector2(normal.x, normal.z).normalized()
					.dot(to_block.normalized()), 0.0, 1.0)
			var fall := 1.0 - dist / BAKE_REACH
			var height := clampf((o["top"] - pos.y) / 2.6, 0.0, 1.0)
			occ_total += 0.34 * fall * fall * height * facing
		if occ_total >= BAKE_MAX_OCC:
			break
	occ_total = clampf(occ_total, 0.0, BAKE_MAX_OCC)
	if occ_total <= 0.001:
		return Color.WHITE
	var f := 1.0 - occ_total
	# Occluded light is warm ground bounce, not cool sky.
	return Color(f * lerpf(1.0, 1.07, occ_total),
		f * lerpf(1.0, 0.99, occ_total),
		f * lerpf(1.0, 0.90, occ_total))

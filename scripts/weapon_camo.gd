## WeaponCamo — unlockable weapon finishes (BO6 wave 3, 2026-12-21).
##
## Patrick's rules baked in: the default gun stays matte black like
## CoD (pattern 0 = the exact pre-camo material, nothing replaced),
## camos are dark finishes/accents over that black base, no yellow
## anywhere (the "gold" slot is a deep brushed bronze, never flat
## yellow-gold), clean-room procedural patterns only — no textures,
## no copied camo art. The shader lives in
## shaders/viewmodel_fov.gdshader (shared FPV/TPV: fov <= 1 disables
## the viewmodel FOV separation for third-person guns).
##
## Unlocks ride the existing meta: per-weapon level from
## TryHardsProgress (weapon XP is earned from kills/matches, so the
## track is kills-driven without a second counter). Each gun unlocks
## its own camos — levelling the AK does not dress the MP5.
## Selection persists per weapon kind in the Loadout (LoadoutStore).
##
## Apply path: apply_to_meshes() sets camo uniforms on surfaces that
## already carry our shader (FPV viewmodel mats) and swaps in a
## shader material elsewhere (AK74U rig, TPV merged guns), caching
## the original override so matte restores it exactly. Surfaces that
## are not gun finish — arms/skin/gloves, optic glass/lens — are
## never touched (material-name filter).
class_name WeaponCamo
extends RefCounted

const SHADER_PATH := "res://shaders/viewmodel_fov.gdshader"
const DEFAULT_ID := "matte"

## Catalog in unlock order. Colours are linear-ish dark finishes;
## `swatch` is the loadout-UI chip colour (display only).
const CAMOS: Array[Dictionary] = [
	{"id": "matte", "name": "MATTE BLACK", "unlock_level": 1,
		"pattern": 0, "swatch": Color(0.08, 0.09, 0.10),
		"desc": "Stock CoD black finish"},
	{"id": "carbon", "name": "CARBON WEAVE", "unlock_level": 3,
		"pattern": 1, "scale": 72.0, "strength": 0.92,
		"base": Color(0.035, 0.038, 0.046), "accent": Color(0.16, 0.17, 0.20),
		"accent2": Color(0.16, 0.17, 0.20),
		"roughness": 0.34, "metallic": 0.55, "emissive": 0.0,
		"swatch": Color(0.10, 0.11, 0.13), "desc": "Gloss carbon-fibre weave"},
	{"id": "desert", "name": "DESERT DUST", "unlock_level": 5,
		"pattern": 2, "scale": 11.0, "strength": 0.90,
		"base": Color(0.16, 0.12, 0.07), "accent": Color(0.30, 0.23, 0.14),
		"accent2": Color(0.10, 0.09, 0.07),
		"roughness": 0.82, "metallic": 0.05, "emissive": 0.0,
		"swatch": Color(0.30, 0.23, 0.14), "desc": "Dark tan blotch, worn matte"},
	{"id": "arctic", "name": "ARCTIC GREY", "unlock_level": 8,
		"pattern": 3, "scale": 11.0, "strength": 0.90,
		"base": Color(0.13, 0.15, 0.17), "accent": Color(0.38, 0.42, 0.46),
		"accent2": Color(0.07, 0.08, 0.09),
		"roughness": 0.72, "metallic": 0.08, "emissive": 0.0,
		"swatch": Color(0.38, 0.42, 0.46), "desc": "Muted grey-white blotch"},
	{"id": "crimson", "name": "CRIMSON STREAK", "unlock_level": 12,
		"pattern": 4, "scale": 13.0, "strength": 0.92,
		"base": Color(0.040, 0.038, 0.044), "accent": Color(0.38, 0.04, 0.06),
		"accent2": Color(0.62, 0.08, 0.11),
		"roughness": 0.46, "metallic": 0.35, "emissive": 0.55,
		"emissive_color": Color(0.85, 0.10, 0.14),
		"swatch": Color(0.48, 0.06, 0.09), "desc": "Black with blood-red streaks"},
	{"id": "bronze", "name": "DEEP BRONZE", "unlock_level": 16,
		"pattern": 5, "scale": 16.0, "strength": 0.92,
		"base": Color(0.14, 0.075, 0.035), "accent": Color(0.42, 0.24, 0.11),
		"accent2": Color(0.58, 0.36, 0.17),
		"roughness": 0.38, "metallic": 0.85, "emissive": 0.0,
		"swatch": Color(0.36, 0.21, 0.09), "desc": "Brushed bronze metal (no yellow)"},
	{"id": "mastery", "name": "OBSIDIAN MASTERY", "unlock_level": 20,
		"pattern": 6, "scale": 15.0, "strength": 0.94,
		"base": Color(0.022, 0.026, 0.034), "accent": Color(0.07, 0.09, 0.12),
		"accent2": Color(0.02, 0.30, 0.38),
		"roughness": 0.30, "metallic": 0.65, "emissive": 0.85,
		"emissive_color": Color(0.0, 0.78, 0.90),
		"swatch": Color(0.0, 0.45, 0.55), "desc": "Animated cyan veins in black stone"},
]

## Material-name fragments that are never gun finish.
const SKIP_NAME_PARTS: Array[String] = [
	"body", "skin", "arm", "hand", "glove", "sleeve", "glass",
	"lens", "optic_dot", "sight_dot", "reticle",
]

static var _shader: Shader
## instance_id -> {surface: original override Material or null}
static var _originals: Dictionary = {}

static func catalog() -> Array[Dictionary]:
	return CAMOS

static func by_id(camo_id: String) -> Dictionary:
	for c in CAMOS:
		if String(c["id"]) == camo_id:
			return c
	return CAMOS[0]

static func is_valid_id(camo_id: String) -> bool:
	for c in CAMOS:
		if String(c["id"]) == camo_id:
			return true
	return false

static func unlock_level(camo_id: String) -> int:
	return int(by_id(camo_id)["unlock_level"])

static func is_unlocked_for_level(weapon_level: int, camo_id: String) -> bool:
	return weapon_level >= unlock_level(camo_id)

## Camo ids whose unlock level sits in (level_before, level_after] —
## the match-end screen announces these (TryHardsProgress).
static func newly_unlocked(level_before: int, level_after: int) -> Array[String]:
	var out: Array[String] = []
	for c in CAMOS:
		var lvl := int(c["unlock_level"])
		if lvl > 1 and lvl > level_before and lvl <= level_after:
			out.append(String(c["id"]))
	return out

static func next_locked(weapon_level: int) -> Dictionary:
	for c in CAMOS:
		if int(c["unlock_level"]) > weapon_level:
			return c
	return {}

static func _vec3(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)

static func _get_shader() -> Shader:
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	return _shader

static func _is_finish_surface(mat_name: String) -> bool:
	var lower := mat_name.to_lower()
	for part in SKIP_NAME_PARTS:
		if part in lower:
			return false
	return true

## Write one camo's uniforms onto a shader material of ours.
static func set_uniforms(mat: ShaderMaterial, camo_id: String) -> void:
	var c := by_id(camo_id)
	mat.set_shader_parameter("camo_pattern", int(c.get("pattern", 0)))
	if int(c.get("pattern", 0)) == 0:
		return
	# vec3 uniforms take Vector3, not Color (Color logs engine errors).
	mat.set_shader_parameter("camo_base", _vec3(c["base"]))
	mat.set_shader_parameter("camo_accent", _vec3(c["accent"]))
	mat.set_shader_parameter("camo_accent2", _vec3(c["accent2"]))
	mat.set_shader_parameter("camo_emissive_color",
		_vec3(c.get("emissive_color", Color(0.0, 0.78, 0.90))))
	mat.set_shader_parameter("camo_scale", float(c.get("scale", 14.0)))
	mat.set_shader_parameter("camo_strength", float(c.get("strength", 0.88)))
	mat.set_shader_parameter("camo_roughness", float(c.get("roughness", -1.0)))
	mat.set_shader_parameter("camo_metallic", float(c.get("metallic", -1.0)))
	mat.set_shader_parameter("camo_emissive", float(c.get("emissive", 0.0)))

## Apply a camo to every finish surface of the given meshes.
## vm_fov > 1 marks viewmodel surfaces (FOV separation kept); TPV
## passes 0. Matte restores cached originals / pattern 0 exactly.
## Returns how many surfaces carry the camo afterwards.
static func apply_to_meshes(meshes: Array, camo_id: String,
		vm_fov: float = 0.0) -> int:
	var shader := _get_shader()
	if shader == null:
		push_warning("[WeaponCamo] shader missing: " + SHADER_PATH)
		return 0
	var pattern := int(by_id(camo_id).get("pattern", 0))
	var applied := 0
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for surf in mi.mesh.get_surface_count():
			var override_mat := mi.get_surface_override_material(surf)
			var base_mat: Material = override_mat
			if base_mat == null:
				base_mat = mi.mesh.surface_get_material(surf)
			# Already our shader (FPV mats): just retune uniforms.
			if override_mat is ShaderMaterial \
					and (override_mat as ShaderMaterial).shader == shader:
				# Matte on a surface we swapped in: restore the
				# cached original. FPV mats were shader from birth
				# (nothing cached) — pattern 0 is their matte.
				var cached_key := mi.get_instance_id()
				if pattern == 0 and _originals.has(cached_key) \
						and (_originals[cached_key] as Dictionary).has(surf):
					mi.set_surface_override_material(surf,
						(_originals[cached_key] as Dictionary)[surf])
					continue
				set_uniforms(override_mat as ShaderMaterial, camo_id)
				if pattern > 0:
					applied += 1
				continue
			var mat_name := ""
			if base_mat != null:
				mat_name = base_mat.resource_name
			if not _is_finish_surface(mat_name):
				continue
			var key := mi.get_instance_id()
			if pattern == 0:
				# Restore the exact pre-camo override (may be null).
				if _originals.has(key) \
						and (_originals[key] as Dictionary).has(surf):
					mi.set_surface_override_material(surf,
						(_originals[key] as Dictionary)[surf])
				continue
			if not _originals.has(key):
				_originals[key] = {}
			if not (_originals[key] as Dictionary).has(surf):
				(_originals[key] as Dictionary)[surf] = override_mat
			var shmat := ShaderMaterial.new()
			shmat.shader = shader
			shmat.set_shader_parameter("fov", vm_fov)
			shmat.set_shader_parameter("depth_scale", 0.5)
			var sm := base_mat as StandardMaterial3D
			if sm != null:
				shmat.set_shader_parameter("albedo_color", sm.albedo_color)
				if sm.albedo_texture != null:
					shmat.set_shader_parameter("albedo_texture", sm.albedo_texture)
				shmat.set_shader_parameter("roughness", sm.roughness)
				shmat.set_shader_parameter("metallic", sm.metallic)
			set_uniforms(shmat, camo_id)
			mi.set_surface_override_material(surf, shmat)
			applied += 1
	return applied

## Every MeshInstance3D under a root (inclusive), for TPV/AK74U use.
static func meshes_under(root: Node) -> Array:
	var out: Array = []
	if root == null:
		return out
	if root is MeshInstance3D:
		out.append(root)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		out.append(mi)
	return out

static func apply_to_root(root: Node, camo_id: String,
		vm_fov: float = 0.0) -> int:
	return apply_to_meshes(meshes_under(root), camo_id, vm_fov)

## WorldModel — ENGINE-SPEC §6: the full-body third-person
## representation enemies see, separate from the first-person
## viewmodel. One per character (local player, bots, remote players),
## built over the existing CharacterAnimation rig + AnimationTree:
##
## - Modular slots (head, hair_helmet, torso, vest, legs, gloves,
##   boots, backpack) on the shared UAL skeleton. The mannequin is
##   one skinned mesh, so body slot meshes are split from it by
##   dominant bone weight; hair_helmet/vest/backpack wear the
##   code-built OperatorGear kit (FAST helmet, plate carrier,
##   assault pack — no CC0 part in repo, Iron Rift banked), skinned
##   to the same skeleton with vertex-colour part palette. A sourced
##   part drops in via slot_mesh_paths. The default outfit wears a
##   sourced CC0 full body (OutfitData.body_mesh_path, 7.6k tris,
##   A-pose bind on the same UAL skeleton) instead of slots+gear:
##   one draw for bots/remotes, OwnLegs subset for the owner view.
## - Weapon on the right-hand bone (CharacterAnimation's rifle prop
##   BoneAttachment3D) positioned by the Grip marker; Muzzle marker
##   is the flash/tracer origin for remote/bot fire.
## - Own-player visibility: layer 1, cast_shadow SHADOWS_ONLY — you
##   see your shadow, not your body. Legs+boots duplicates on the
##   own-legs layer show only in slide/mantle/prone (§5).
## - Hitboxes child (§6 zones on the hitbox layer, bone-following).
## - Heading yaw: the OWNER's body node never rotates (look yaws
##   the view rig; CharacterAnimation.drive() yaws the mesh node
##   to the camera heading), and this node is the mesh's sibling
##   under that unrotated body — so the owner WorldModel syncs
##   its yaw to the mesh node every frame (sync_heading_yaw),
##   keeping its frame and the Hitboxes node's frame on the
##   camera heading instead of stuck facing world -Z. Bots and
##   remotes never sync: their body node carries the heading
##   (bot fold / snapshot yaw), so a WorldModel yaw there would
##   double it.
## - Distance LOD: past 18 m the AnimationTree ticks at 30 Hz, past
##   32 m at 15 Hz with small slots hidden (low-detail) and hitbox
##   refresh gated to the anim tick. Thresholds are sized for the
##   played map (ArenaNeon 46x22 m, diagonal ~51 m): the old §6
##   80/150 m tiers could NEVER engage there, so every bot posed at
##   full rate across the whole arena. At 18 m a 1.8 m operator is
##   ~1/10 of screen height on a phone — 30 Hz pose steps are
##   sub-pixel; at 32 m (cross-map) 15 Hz + hidden gloves/boots is
##   likewise invisible. The owner (own body/hands) never LODs.
##   Monotonic reading of §6's "30 Hz, then 15 Hz". Tier changes
##   carry hysteresis (enter mid >18 m / far >32 m, leave only
##   below 16 m / 29 m) so a bot hovering at a threshold cannot
##   thrash pose rate or pop gloves/boots every LOD check.
## - LOS helper: raycasts to head/chest/feet (Step 5 bots consume).
## - Snapshot drive: replicated state feeds the same AnimationTree
##   (pitch aim-offset, lean, stance, weapon, outfit).
class_name WorldModel
extends Node3D

const OperatorGear := preload("res://scripts/operator_gear.gd")

const OWN_LEGS_LAYER_BIT := 1 << 2 # render layer 3: own camera only
const LOD_MID_DISTANCE := 18.0 # enter mid (30 Hz) past 18 m
const LOD_FAR_DISTANCE := 32.0 # enter far (15 Hz) past 32 m
const LOD_MID_EXIT := 16.0 # leave mid only below 16 m (hysteresis)
const LOD_FAR_EXIT := 29.0 # leave far only below 29 m
const ANIM_RATE_MID_HZ := 30.0
const ANIM_RATE_FAR_HZ := 15.0
## Slots hidden in the far low-detail tier (head/torso/legs stay).
const FAR_HIDDEN_SLOTS: Array[String] = ["gloves", "boots", "hair_helmet", "backpack"]
## TPV rim/fresnel readability (WZ feel pass 2026-12-21): built-in
## BaseMaterial3D rim on the character materials ONLY (merged bot/
## remote body + outfit slots incl. own-legs). No custom shader,
## no extra pass/draw/geometry/texture; Compatibility-safe.
## Probe (dark olive capsule, Compatibility): rim 0.35 lifted the
## shadow-side edge luminance 37 -> ~68 with centre +5; 0.6 gave
## edge 89 (too strong). FPV viewmodel/lobby rim LIGHTS untouched.
const TPV_RIM_AMOUNT := 0.35
const TPV_RIM_TINT := 0.5

static func _apply_tpv_rim(mat: StandardMaterial3D) -> void:
	mat.rim_enabled = true
	mat.rim = TPV_RIM_AMOUNT
	mat.rim_tint = TPV_RIM_TINT

var character_anim: CharacterAnimation = null
var owner_body: Node = null
var _damage_target: Node = null # combat (owner gun sync source)
var is_owner := false
var hitboxes: Hitboxes = null
var outfit_id := ""
var weapon_id := ""

var _slot_meshes: Dictionary = {} # slot -> MeshInstance3D (split mesh)
var _slot_part_nodes: Array[Node] = [] # outfit mesh-scene instances
var _body_part: Node = null # sourced full-body outfit scene instance
var _body_meshes: Array[MeshInstance3D] = [] # its visible body meshes
var _body_own_legs: MeshInstance3D = null # its OwnLegs subset mesh
var _body_outfit_id := ""
var _own_legs_on := false
var _own_legs: Array[MeshInstance3D] = []
var _original_meshes: Array[MeshInstance3D] = []
var _lod_tier := 0 # 0 full, 1 mid (30 Hz), 2 far (15 Hz + low detail)
var _anim_accum := 0.0
var _anim_ticks := 0
var _stance: int = PlayerSnapshot.Stance.STAND
var _setup_done := false
var _blob_shadow: MeshInstance3D # grounding on every tier (sun baked, no dynamic shadows)
var _merged_body: MeshInstance3D # bots/remotes: 1 draw instead of 5 slot draws
var _hitbox_accum := 0.0

## Split-mesh cache: source mesh RID -> {slot: ArrayMesh}. Bots spawn
## from one template rig; the split runs once per source mesh.
static var _split_cache: Dictionary = {}
## Live bot count (spawner sets it): LOD budgets tighten as the
## lobby fills — 20 bots at full rate is the lag Patrick reported
## (Low + few bots = 50 fps, many bots = slideshow).
static var bot_count := 4
static var _merged_body_cache: Dictionary = {} # outfit+mesh -> [full, decimated] ArrayMesh
static var _material_cache: Dictionary = {}

## Bone name -> outfit slot. Everything not listed is torso
## (spines, clavicles, upper/lower arms = sleeves).
static func slot_for_bone(bone_name: String) -> String:
	if bone_name == "Head" or bone_name.begins_with("neck") \
			or bone_name.contains("Head"):
		return "head"
	if bone_name.begins_with("hand") or bone_name.begins_with("index") \
			or bone_name.begins_with("middle") or bone_name.begins_with("ring") \
			or bone_name.begins_with("pinky") or bone_name.begins_with("thumb") \
			or bone_name.contains("Hand"):
		return "gloves"
	if bone_name.begins_with("foot") or bone_name.begins_with("ball") \
			or bone_name.contains("Foot") or bone_name.contains("Toe"):
		return "boots"
	if bone_name == "pelvis" or bone_name.begins_with("thigh") \
			or bone_name.begins_with("calf") or bone_name.contains("UpLeg") \
			or bone_name.contains("Leg"):
		return "legs"
	return "torso"

func setup(p_character_anim: CharacterAnimation, p_owner_body: Node,
		damage_target: Node, p_is_owner: bool = false) -> void:
	if _setup_done:
		return
	_setup_done = true
	character_anim = p_character_anim
	owner_body = p_owner_body
	_damage_target = damage_target
	is_owner = p_is_owner
	if character_anim == null or character_anim.skeleton == null:
		push_error("[TryHards] WorldModel: no character rig — body missing")
		return
	_build_slots()
	if not is_owner:
		_build_merged_body()
	# Blob shadow: baked-lighting partner for Low tier where the
	# sun casts nothing — one unshaded quad per body, toggled by
	# refresh_perf_quality. Owner included (own shadow read).
	_blob_shadow = MeshInstance3D.new()
	_blob_shadow.name = "BlobShadow"
	var blob_plane := PlaneMesh.new()
	blob_plane.size = Vector2(1.0, 0.82) # shadow-ref-dec23 soft ellipse, ref-like
	var blob_mat := StandardMaterial3D.new()
	blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Radial falloff texture: the old flat-alpha plane read as a
	# hard dark square under every character, nothing like the
	# reference soft contact shadow. Shared, generated once.
	blob_mat.albedo_texture = _blob_texture()
	blob_mat.albedo_color = Color(0.065, 0.080, 0.100, 0.42)
	blob_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	blob_plane.material = blob_mat
	_blob_shadow.mesh = blob_plane
	_blob_shadow.position.y = 0.03
	_blob_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blob_shadow.visible = false
	add_child(_blob_shadow)
	hitboxes = Hitboxes.new()
	hitboxes.name = "Hitboxes"
	add_child(hitboxes)
	hitboxes.setup(character_anim.skeleton, owner_body, damage_target)
	if is_owner:
		_apply_owner_visibility()
	apply_outfit_by_id("default")

static var _blob_tex: ImageTexture
static func _blob_texture() -> ImageTexture:
	if _blob_tex != null:
		return _blob_tex
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := Vector2((float(x) / size - 0.5) * 2.0,
				(float(y) / size - 0.5) * 2.0).length()
			var a := clampf(1.0 - smoothstep(0.35, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	_blob_tex = ImageTexture.create_from_image(img)
	return _blob_tex

# --- Modular slots ----------------------------------------------------

func _build_slots() -> void:
	var skeleton := character_anim.skeleton
	for node in character_anim.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		# Only the skinned body mesh splits; the rifle/slung props are
		# unskinned BoneAttachment children and stay as they are.
		if mi.skin == null or mi.mesh == null:
			continue
		_original_meshes.append(mi)
		var split := _split_mesh(mi)
		if split.is_empty():
			push_warning("[TryHards] WorldModel: slot split failed — body mesh kept whole")
			continue
		for slot in split:
			var slot_mi := MeshInstance3D.new()
			slot_mi.name = "Slot_" + String(slot)
			slot_mi.mesh = split[slot]
			slot_mi.skin = mi.skin
			slot_mi.skeleton = mi.skeleton
			slot_mi.layers = 1
			mi.get_parent().add_child(slot_mi)
			_slot_meshes[slot] = slot_mi
		mi.visible = false
	_build_gear_slots()
	# Own-legs duplicates (legs + boots) on the own-legs layer.
	if is_owner:
		for slot in ["legs", "boots"]:
			var src: MeshInstance3D = _slot_meshes.get(slot, null)
			if src == null:
				continue
			var dup := MeshInstance3D.new()
			dup.name = "OwnLegs_" + slot
			dup.mesh = src.mesh
			dup.skin = src.skin
			dup.skeleton = src.skeleton
			dup.layers = OWN_LEGS_LAYER_BIT
			dup.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dup.visible = false
			src.get_parent().add_child(dup)
			_own_legs.append(dup)

## OperatorGear kit as slot meshes on the mannequin's skin/parent,
## so outfit materials, LOD hiding, owner shadow-only and the bot
## merged body all treat gear exactly like body slots.
func _build_gear_slots() -> void:
	if _original_meshes.is_empty():
		return
	var src := _original_meshes[0]
	var bind_index: Dictionary = {}
	for i in src.skin.get_bind_count():
		bind_index[src.skin.get_bind_name(i)] = i
	var gear := OperatorGear.build_slot_meshes(bind_index)
	for slot in gear:
		var slot_mi := MeshInstance3D.new()
		slot_mi.name = "Slot_" + String(slot)
		slot_mi.mesh = gear[slot]
		slot_mi.skin = src.skin
		slot_mi.skeleton = src.skeleton
		slot_mi.layers = 1
		src.get_parent().add_child(slot_mi)
		_slot_meshes[slot] = slot_mi

## Total code-built gear triangles on this body (kit budget proof).
func gear_tri_count() -> int:
	var tris := 0
	for slot in OutfitData.GEAR_SLOTS:
		tris += slot_tri_count(slot)
	return tris

## Split one skinned mesh into per-slot ArrayMeshes by dominant bone.
static func _split_mesh(mi: MeshInstance3D) -> Dictionary:
	var cache_key := mi.mesh.get_rid()
	if _split_cache.has(cache_key):
		return _split_cache[cache_key]
	var result: Dictionary = {}
	var mesh := mi.mesh as ArrayMesh
	if mesh == null or mi.skin == null:
		return result
	# Bind index -> slot, from the skin's bind names.
	var bind_slots: Array[String] = []
	for i in mi.skin.get_bind_count():
		bind_slots.append(slot_for_bone(mi.skin.get_bind_name(i)))
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		if verts.is_empty() or bones.is_empty():
			continue
		if indices.is_empty():
			indices = PackedInt32Array()
			for i in verts.size():
				indices.append(i)
		# Dominant slot per vertex.
		var vert_slot: Array[String] = []
		vert_slot.resize(verts.size())
		for v in verts.size():
			var best_bone := 0
			var best_weight := -1.0
			for k in 4:
				var w := weights[v * 4 + k]
				if w > best_weight:
					best_weight = w
					best_bone = bones[v * 4 + k]
			vert_slot[v] = bind_slots[best_bone] if best_bone < bind_slots.size() else "torso"
		# Triangles grouped by majority slot.
		var slot_tris: Dictionary = {}
		for t in range(0, indices.size() - 2, 3):
			var a := indices[t]
			var b := indices[t + 1]
			var c := indices[t + 2]
			var slot := vert_slot[a]
			if vert_slot[b] == vert_slot[c]:
				slot = vert_slot[b]
			if not slot_tris.has(slot):
				slot_tris[slot] = []
			(slot_tris[slot] as Array).append_array([a, b, c])
		for slot in slot_tris:
			var surface_arrays := _remap_surface(arrays, slot_tris[slot])
			if not result.has(slot):
				result[slot] = ArrayMesh.new()
			var slot_mesh := result[slot] as ArrayMesh
			slot_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface_arrays)
			slot_mesh.surface_set_material(slot_mesh.get_surface_count() - 1,
				mesh.surface_get_material(surface))
	_split_cache[cache_key] = result
	return result

## Copy the vertices a triangle list uses into fresh surface arrays.
static func _remap_surface(arrays: Array, tris: Array) -> Array:
	var remap: Dictionary = {}
	var order: Array[int] = []
	for idx in tris:
		if not remap.has(idx):
			remap[idx] = order.size()
			order.append(idx)
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	for kind in Mesh.ARRAY_MAX:
		if kind == Mesh.ARRAY_INDEX:
			var new_indices := PackedInt32Array()
			for idx in tris:
				new_indices.append(remap[idx])
			out[kind] = new_indices
			continue
		var src: Variant = arrays[kind]
		if src == null:
			continue
		var per_vertex := 4 if kind in [Mesh.ARRAY_TANGENT, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS] else 1
		if src is PackedVector3Array:
			var dst := PackedVector3Array()
			for v in order:
				dst.append(src[v])
			out[kind] = dst
		elif src is PackedVector2Array:
			var dst := PackedVector2Array()
			for v in order:
				dst.append(src[v])
			out[kind] = dst
		elif src is PackedColorArray:
			var dst := PackedColorArray()
			for v in order:
				dst.append(src[v])
			out[kind] = dst
		elif src is PackedFloat32Array:
			var dst := PackedFloat32Array()
			for v in order:
				for k in per_vertex:
					dst.append(src[v * per_vertex + k])
			out[kind] = dst
		elif src is PackedInt32Array:
			var dst := PackedInt32Array()
			for v in order:
				for k in per_vertex:
					dst.append(src[v * per_vertex + k])
			out[kind] = dst
		elif src is PackedByteArray:
			var dst := PackedByteArray()
			for v in order:
				for k in per_vertex:
					dst.append(src[v * per_vertex + k])
			out[kind] = dst
	return out

func merged_body() -> MeshInstance3D:
	return _merged_body

func slot_mesh(slot: String) -> MeshInstance3D:
	return _slot_meshes.get(slot, null)

## Slots that have real geometry on this body right now.
func geometry_slots() -> Array[String]:
	var out: Array[String] = []
	for slot in OutfitData.SLOTS:
		if _slot_meshes.has(slot):
			out.append(slot)
	return out

func slot_tri_count(slot: String) -> int:
	var mi: MeshInstance3D = _slot_meshes.get(slot, null)
	if mi == null or mi.mesh == null:
		return 0
	var tris := 0
	for s in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(s)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		tris += indices.size() / 3
	return tris

## Merge the 5 slot meshes into ONE skinned mesh with vertex
## colours (slot materials are flat colours, so the look is
## identical). 20 bots: ~100 slot draws -> 20. Owner/lobby keep
## slots (own-legs duplicates + shadow-only need them separate).
func _build_merged_body() -> void:
	if _slot_meshes.is_empty() or character_anim == null:
		return
	_merged_body = MeshInstance3D.new()
	_merged_body.name = "MergedBody"
	_merged_body.layers = 1
	var first: MeshInstance3D = _slot_meshes.values()[0]
	_merged_body.skin = first.skin
	_merged_body.skeleton = first.skeleton
	first.get_parent().add_child(_merged_body)

func _refresh_merged_body(outfit: OutfitData) -> void:
	if _merged_body == null:
		return
	# Outfit slot-mesh scenes (sourced parts) need the slot path.
	for slot in OutfitData.SLOTS:
		if not outfit.mesh_path_for(slot).is_empty():
			_merged_body.visible = false
			return
	var first: MeshInstance3D = _slot_meshes.values()[0]
	var key := outfit.outfit_id + "|" + str(first.mesh.get_rid())
	var pair: Array = _merged_body_cache.get(key, [])
	var mesh: ArrayMesh = pair[0] if pair.size() == 2 else null
	if mesh == null:
		# Two surfaces: body slots (flat outfit colour per slot) and
		# gear slots (baked part palette x outfit tint), so gear gets
		# its fabric-UV material + lower roughness. Bots: 2 draws
		# instead of 8 slot draws.
		var groups := {"body": _empty_surface(), "gear": _empty_surface()}
		for slot in _slot_meshes:
			var mi: MeshInstance3D = _slot_meshes[slot]
			if mi.mesh == null:
				continue
			var is_gear := OutfitData.GEAR_SLOTS.has(slot)
			var g: Dictionary = groups["gear" if is_gear else "body"]
			var g_verts: PackedVector3Array = g["verts"]
			var g_normals: PackedVector3Array = g["normals"]
			var g_uvs: PackedVector2Array = g["uvs"]
			var g_colors: PackedColorArray = g["colors"]
			var g_bones: PackedInt32Array = g["bones"]
			var g_weights: PackedFloat32Array = g["weights"]
			var g_indices: PackedInt32Array = g["indices"]
			var tint: Color = outfit.color_for(slot) if outfit.has_color(slot) else Color.WHITE
			for surf in mi.mesh.get_surface_count():
				var arrays := mi.mesh.surface_get_arrays(surf)
				var base: int = g_verts.size()
				g_verts.append_array(arrays[Mesh.ARRAY_VERTEX])
				if arrays[Mesh.ARRAY_NORMAL] != null:
					g_normals.append_array(arrays[Mesh.ARRAY_NORMAL])
				if arrays[Mesh.ARRAY_TEX_UV] != null:
					g_uvs.append_array(arrays[Mesh.ARRAY_TEX_UV])
				if arrays[Mesh.ARRAY_BONES] != null:
					g_bones.append_array(arrays[Mesh.ARRAY_BONES])
				if arrays[Mesh.ARRAY_WEIGHTS] != null:
					g_weights.append_array(arrays[Mesh.ARRAY_WEIGHTS])
				var src_colors: Variant = arrays[Mesh.ARRAY_COLOR]
				for i in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
					var baked: Color = src_colors[i] if src_colors != null and i < src_colors.size() else Color.WHITE
					g_colors.append(baked * tint)
				var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				if idx.is_empty():
					for i in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
						g_indices.append(base + i)
				else:
					for i in idx:
						g_indices.append(base + i)
			g["verts"] = g_verts
			g["normals"] = g_normals
			g["uvs"] = g_uvs
			g["colors"] = g_colors
			g["bones"] = g_bones
			g["weights"] = g_weights
			g["indices"] = g_indices
		mesh = ArrayMesh.new()
		var dec := ArrayMesh.new()
		var body_mat := OperatorGear.body_material(Color.WHITE, outfit.roughness, true)
		body_mat.vertex_color_use_as_albedo = true
		var gear_mat := OperatorGear.gear_material(Color.WHITE, 0.62)
		var total_tris := 0
		var dec_tris := 0
		for group_name in ["body", "gear"]:
			var g: Dictionary = groups[group_name]
			if (g["verts"] as PackedVector3Array).is_empty():
				continue
			var surf_idx := mesh.get_surface_count()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _surface_arrays(g))
			mesh.surface_set_material(surf_idx, body_mat if group_name == "body" else gear_mat)
			total_tris += (g["indices"] as PackedInt32Array).size() / 3
			# Decimated twin for mid/far tiers: full kit x 20 bots is
			# the many-bots vertex cost Patrick reported as slideshow.
			var dec_surf := _decimate_skinned(g["verts"], g["normals"], g["uvs"],
				g["colors"], g["bones"], g["weights"], g["indices"], 0.04)
			var dec_idx := dec.get_surface_count()
			dec.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
				dec_surf.surface_get_arrays(0))
			dec.surface_set_material(dec_idx, body_mat if group_name == "body" else gear_mat)
			dec_tris += (dec_surf.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		_merged_body_cache[key] = [mesh, dec]
		print("[MergedBody] %s tris=%d decimated=%d surfaces=%d" % [outfit.outfit_id,
			total_tris, dec_tris, mesh.get_surface_count()])
	_merged_body.set_meta("mesh_pair", _merged_body_cache[key])
	_merged_body.mesh = mesh
	_merged_body.visible = true
	_apply_merged_tier_mesh()
	for slot in _slot_meshes:
		(_slot_meshes[slot] as MeshInstance3D).visible = false

static func _empty_surface() -> Dictionary:
	return {"verts": PackedVector3Array(), "normals": PackedVector3Array(),
		"uvs": PackedVector2Array(), "colors": PackedColorArray(),
		"bones": PackedInt32Array(), "weights": PackedFloat32Array(),
		"indices": PackedInt32Array()}

static func _surface_arrays(g: Dictionary) -> Array:
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = g["verts"]
	out[Mesh.ARRAY_NORMAL] = g["normals"]
	out[Mesh.ARRAY_TEX_UV] = g["uvs"]
	out[Mesh.ARRAY_COLOR] = g["colors"]
	out[Mesh.ARRAY_BONES] = g["bones"]
	out[Mesh.ARRAY_WEIGHTS] = g["weights"]
	out[Mesh.ARRAY_INDEX] = g["indices"]
	return out

# --- Outfits ----------------------------------------------------------

## Outfit data cache: id -> OutfitData, resolved once per id
## instead of an ItemDB call / resource load on every apply.
static var _outfit_cache: Dictionary = {}
## Perf probe counter: outfit applies that did real work
## (same-id re-applies are deduped and do not count).
static var perf_outfit_applies := 0
var _outfit_applied_id := ""

## Weapon camo passthrough (BO6 wave 3): main dresses the local
## player's TPS gun from the loadout; bots never call this.
func set_weapon_camo(camo_id: String) -> void:
	if character_anim != null:
		character_anim.set_tps_camo(camo_id)


func apply_outfit_by_id(p_outfit_id: String) -> void:
	if p_outfit_id == _outfit_applied_id:
		return # already wearing it; spawn path re-applies 2-3x
	var outfit: OutfitData = _outfit_cache.get(p_outfit_id, null)
	if outfit == null:
		if is_inside_tree() and get_node_or_null("/root/ItemDB") != null:
			outfit = get_node("/root/ItemDB").call("outfit", p_outfit_id) as OutfitData
		if outfit == null:
			# Headless tests without the autoload: load data directly.
			var path := "res://resources/outfits/" + p_outfit_id + ".tres"
			if ResourceLoader.exists(path):
				outfit = load(path) as OutfitData
		if outfit != null:
			_outfit_cache[p_outfit_id] = outfit
	if outfit != null:
		apply_outfit(outfit)

## Apply an outfit: per-slot material, plus any sourced slot mesh
## scene (skinned to the same skeleton). Identical call in lobby
## preview, in-match and kill-cam (§6).
func apply_outfit(outfit: OutfitData) -> void:
	if outfit == null:
		return
	if outfit.outfit_id == _outfit_applied_id:
		return # dedupe: identical re-apply is pure overhead
	_outfit_applied_id = outfit.outfit_id
	perf_outfit_applies += 1
	outfit_id = outfit.outfit_id
	for node in _slot_part_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_slot_part_nodes.clear()
	if not outfit.body_mesh_path.is_empty():
		_apply_body_outfit(outfit)
		return
	if _body_part != null and is_instance_valid(_body_part):
		_body_part.visible = false
	for slot in OutfitData.SLOTS:
		var mi: MeshInstance3D = _slot_meshes.get(slot, null)
		var mesh_path := outfit.mesh_path_for(slot)
		if not mesh_path.is_empty() and ResourceLoader.exists(mesh_path):
			var scene := load(mesh_path) as PackedScene
			if scene != null and character_anim != null:
				var part: Node = scene.instantiate()
				part.name = "OutfitPart_" + slot
				character_anim.skeleton.add_child(part)
				for sub in part.find_children("*", "MeshInstance3D", true, false):
					var sub_mi := sub as MeshInstance3D
					if sub_mi.skin != null:
						sub_mi.skeleton = sub_mi.get_path_to(character_anim.skeleton)
					sub_mi.layers = 1
					if is_owner:
						sub_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				_slot_part_nodes.append(part)
				if mi != null:
					mi.visible = false
				continue
		if mi == null:
			continue
		mi.visible = not (_lod_tier == 2 and FAR_HIDDEN_SLOTS.has(slot))
		if outfit.has_color(slot):
			mi.material_override = _slot_material(outfit, slot)
		else:
			mi.material_override = null
	_refresh_merged_body(outfit)
	# Own-legs duplicates wear the legs/boots materials too.
	for dup in _own_legs:
		var slot := dup.name.trim_prefix("OwnLegs_")
		dup.material_override = _slot_material(outfit, slot) if outfit.has_color(slot) else null

## Sourced full-body outfit: hide split slots, gear kit and merged
## body; show the body scene's skinned meshes rebound to the main UAL
## skeleton (its Skin carries the A-pose bind). Bots/remotes pay one
## draw; the owner gets shadow-only body + OwnLegs on the legs layer.
func _apply_body_outfit(outfit: OutfitData) -> void:
	if character_anim == null or character_anim.skeleton == null:
		return
	if _body_part == null or not is_instance_valid(_body_part) \
			or _body_outfit_id != outfit.outfit_id:
		if _body_part != null and is_instance_valid(_body_part):
			_body_part.queue_free()
		_body_meshes.clear()
		_body_own_legs = null
		_body_part = _instantiate_body(outfit.body_mesh_path)
		if _body_part == null:
			push_warning("[TryHards] WorldModel: body scene failed: " + outfit.body_mesh_path)
			return
		_body_part.name = "OutfitBody"
		character_anim.skeleton.add_child(_body_part)
		_body_outfit_id = outfit.outfit_id
		var gen_skel: Skeleton3D = null
		for sub in _body_part.find_children("*", "Skeleton3D", true, false):
			gen_skel = sub as Skeleton3D
		for sub in _body_part.find_children("*", "MeshInstance3D", true, false):
			var mi := sub as MeshInstance3D
			if mi.skin != null:
				if gen_skel != null:
					for i in mini(mi.skin.get_bind_count(), gen_skel.get_bone_count()):
						if mi.skin.get_bind_name(i).is_empty():
							mi.skin.set_bind_name(i, gen_skel.get_bone_name(i))
				mi.skeleton = mi.get_path_to(character_anim.skeleton)
			var src_mat := mi.mesh.surface_get_material(0) if mi.mesh != null \
					and mi.mesh.get_surface_count() > 0 else null
			if src_mat is StandardMaterial3D:
				var mat := (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				# Textured body: tint is the albedo. Flat-colour parts
				# (backpack, accent tab): tint multiplies their colour.
				mat.albedo_color = outfit.body_tint if mat.albedo_texture != null \
						else mat.albedo_color * outfit.body_tint
				mat.roughness = outfit.roughness
				_apply_tpv_rim(mat)
				mi.material_override = mat
			if mi.name == "OwnLegs":
				_body_own_legs = mi
				mi.layers = OWN_LEGS_LAYER_BIT
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visible = is_owner and _own_legs_on
			else:
				_body_meshes.append(mi)
				mi.layers = 1
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
						if is_owner else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				mi.visible = true
	_body_part.visible = true
	for slot in _slot_meshes:
		(_slot_meshes[slot] as MeshInstance3D).visible = false
	if _merged_body != null:
		_merged_body.visible = false
	for dup in _own_legs:
		dup.visible = false
	if _body_own_legs != null:
		_body_own_legs.visible = is_owner and _own_legs_on

## Load a body scene: imported PackedScene normally; GLTFDocument
## fallback so a freshly sourced GLB renders before editor import.
static func _instantiate_body(path: String) -> Node:
	# Only load() when the editor-imported scene exists; loading an
	# unimported GLB logs resource errors (and fails GUT error checks).
	var imported := "res://.godot/imported/" + path.get_file() + "-" \
			+ path.md5_text() + ".scn"
	if FileAccess.file_exists(imported):
		var scene := load(path) as PackedScene
		if scene != null:
			return scene.instantiate()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(path), state) != OK:
		return null
	return doc.generate_scene(state)

## Sourced body visible (default outfit) vs slot/merged body.
func body_visible() -> bool:
	return _body_part != null and is_instance_valid(_body_part) and _body_part.visible

## Sourced body triangles (TPV budget proof; OwnLegs subset excluded).
func body_tri_count() -> int:
	var tris := 0
	for mi in _body_meshes:
		if mi.mesh == null:
			continue
		for surf in mi.mesh.get_surface_count():
			var idx: PackedInt32Array = mi.mesh.surface_get_arrays(surf)[Mesh.ARRAY_INDEX]
			tris += idx.size() / 3
	return tris

static func _slot_material(outfit: OutfitData, slot: String) -> Material:
	var key := outfit.outfit_id + "/" + slot
	if _material_cache.has(key):
		return _material_cache[key]
	var mat: StandardMaterial3D
	if OutfitData.GEAR_SLOTS.has(slot):
		# Vertex-colour part palette x outfit tint, fabric weave.
		mat = OperatorGear.gear_material(outfit.color_for(slot), 0.62)
	else:
		# Uniform fabric weave on cloth slots; skin stays plain.
		mat = OperatorGear.body_material(outfit.color_for(slot),
			outfit.roughness, slot != "head")
	_material_cache[key] = mat
	return mat

# --- Heading yaw (owner only) -----------------------------------------

## Yaw this node (and with it the Hitboxes frame) to the mesh
## node's heading. Owner only: drive() sets the mesh yaw to
## camera-yaw minus body-yaw, and mesh and WorldModel are
## siblings under the same body, so copying the local yaw puts
## this frame on the camera heading exactly. Bots/remotes are
## body-relative already and must not copy it (double heading).
## Yaw only — the mesh node's banking roll is not copied.
##
## The capsules are children of this node but snapped to
## skeleton-global bone poses by Hitboxes.update_now(); rotating
## the parent would carry them on top of that snap (double
## heading) until the next refresh, so re-snap in the same call:
## no physics tick ever sees carried boxes. Runs from _process
## (priority 0, before the hitboxes' own 110 refresh) and is a
## no-op when the heading has not moved.
func sync_heading_yaw() -> void:
	if not is_owner or character_anim == null:
		return
	var target: float = character_anim.rotation.y
	if absf(wrapf(target - rotation.y, -PI, PI)) < 0.0001:
		return
	rotation.y = target
	if hitboxes != null:
		hitboxes.update_now()

# --- Own-player visibility --------------------------------------------

func _apply_owner_visibility() -> void:
	# Shadow-only: the owner sees their shadow, never the body (§6).
	# Applies to slot meshes and every prop mesh on the rig.
	if character_anim == null:
		return
	for node in character_anim.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if _own_legs.has(mi) or mi == _body_own_legs:
			continue
		mi.layers = 1
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

## §5 legs: visible only while sliding, mantling or prone.
func set_own_legs_visible(on: bool) -> void:
	_own_legs_on = on
	if body_visible():
		if _body_own_legs != null:
			_body_own_legs.visible = on
		return
	for dup in _own_legs:
		dup.visible = on

func own_legs_visible() -> bool:
	if body_visible() and _body_own_legs != null:
		return _body_own_legs.visible
	return not _own_legs.is_empty() and _own_legs[0].visible

# --- Weapon / markers ---------------------------------------------------

func set_weapon_id(p_weapon_id: String) -> void:
	if p_weapon_id == weapon_id and p_weapon_id != "":
		return
	weapon_id = p_weapon_id
	# Per-weapon TPS model: this gun's own mesh (CAR-15/AK/D9/1911)
	# seated on its measured grip, markers + left-hand IK target
	# moved to its hardpoints (TpsWeaponHold). Bots call this on
	# spawn/swap, remotes via snapshot, owner via _process sync.
	if character_anim != null and p_weapon_id != "":
		character_anim.set_tps_weapon(p_weapon_id)
		if is_owner:
			_apply_owner_visibility() # new model meshes: shadow-only

func grip_marker() -> Marker3D:
	return character_anim.grip_marker() if character_anim != null else null

func muzzle_marker() -> Marker3D:
	return character_anim.muzzle_marker() if character_anim != null else null

func muzzle_global_position() -> Vector3:
	var marker := muzzle_marker()
	if marker != null:
		return marker.global_position
	return global_position + Vector3.UP * 1.4

# --- Snapshot drive / stance --------------------------------------------

## Drive the AnimationTree + hitbox stance from replicated state.
## Position/yaw are the caller's (interpolation); this is pose only.
func drive_from_snapshot(snap: PlayerSnapshot, turn_rate: float = 0.0) -> void:
	if character_anim == null or snap == null:
		return
	character_anim.drive_remote(snap.speed, snap.movement_state, snap.ads,
		snap.move_dir, snap.pitch, snap.lean, snap.ladder_dir, turn_rate)
	set_stance(snap.stance)
	if snap.weapon_id != "" and snap.weapon_id != weapon_id:
		set_weapon_id(snap.weapon_id)
	if snap.outfit_id != "" and snap.outfit_id != outfit_id:
		apply_outfit_by_id(snap.outfit_id)
	if hitboxes != null:
		hitboxes.set_active(snap.alive)

## Guarded (snapshot drive + bot brain call this per tick; the
## Hitboxes guard is the second line, this avoids even the call).
func set_stance(stance: int) -> void:
	if stance == _stance:
		return
	_stance = stance
	if hitboxes != null:
		hitboxes.set_stance(stance)

func stance() -> int:
	return _stance

# --- LOS (§6 visibility rules) ------------------------------------------

## Head / chest / feet world points for LOS raycasts.
func los_points() -> Dictionary:
	var points := {}
	if character_anim == null or character_anim.skeleton == null:
		var base := (owner_body as Node3D).global_position if owner_body is Node3D else global_position
		return {"head": base + Vector3.UP * 1.62, "chest": base + Vector3.UP * 1.3,
			"feet": base + Vector3.UP * 0.1}
	var skeleton := character_anim.skeleton
	points["head"] = _bone_global(skeleton, "Head", Vector3.UP * 0.1)
	points["chest"] = _bone_global(skeleton, "spine_03", Vector3.ZERO)
	var foot_l := _bone_global(skeleton, "foot_l", Vector3.ZERO)
	var foot_r := _bone_global(skeleton, "foot_r", Vector3.ZERO)
	points["feet"] = (foot_l + foot_r) * 0.5 + Vector3.UP * 0.05
	return points

var _bone_idx_cache: Dictionary = {} # bone name -> index (per skeleton)
var _bone_idx_skeleton: Skeleton3D = null

func _bone_global(skeleton: Skeleton3D, bone_name: String, offset: Vector3) -> Vector3:
	# find_bone is a name search over the whole skeleton; LOS asks
	# for the same 4 bones every perception sweep / fire tick, so
	# resolve each name once per skeleton and cache the index.
	if _bone_idx_skeleton != skeleton:
		_bone_idx_skeleton = skeleton
		_bone_idx_cache.clear()
	var idx: int = _bone_idx_cache.get(bone_name, -2)
	if idx == -2:
		idx = skeleton.find_bone(bone_name)
		_bone_idx_cache[bone_name] = idx
	if idx < 0:
		return global_position
	var pose := skeleton.global_transform * skeleton.get_bone_global_pose(idx)
	return pose.origin + offset

## One LOS point ("head"/"chest"/"feet") without building the
## whole dictionary — the chest fire gate asks 60x/s per bot.
func los_point(key: String) -> Vector3:
	if character_anim == null or character_anim.skeleton == null:
		var base := (owner_body as Node3D).global_position if owner_body is Node3D else global_position
		match key:
			"head":
				return base + Vector3.UP * 1.62
			"feet":
				return base + Vector3.UP * 0.1
			_:
				return base + Vector3.UP * 1.3
	var skeleton := character_anim.skeleton
	match key:
		"head":
			return _bone_global(skeleton, "Head", Vector3.UP * 0.1)
		"feet":
			var foot_l := _bone_global(skeleton, "foot_l", Vector3.ZERO)
			var foot_r := _bone_global(skeleton, "foot_r", Vector3.ZERO)
			return (foot_l + foot_r) * 0.5 + Vector3.UP * 0.05
		_:
			return _bone_global(skeleton, "spine_03", Vector3.ZERO)

## Perf probe counter: every LOS raycast this class fires. Tests
## read deltas to prove the early-outs below actually save rays;
## one integer increment per ray is the whole runtime cost.
static var perf_ray_count := 0
var _los_query: PhysicsRayQueryParameters3D = null # reused per ray
var _los_exclude: Array[RID] = []

func _los_ray(space: PhysicsDirectSpaceState3D, from: Vector3,
		target: Vector3, exclude: Array) -> bool:
	perf_ray_count += 1
	# Reused query + exclude array: perception/fire-gate rays run
	# hundreds of times a second at 20 bots; create() per ray was
	# pure allocation churn. intersect_ray reads both synchronously.
	if _los_query == null:
		_los_query = PhysicsRayQueryParameters3D.create(from, target)
		_los_query.collision_mask = 1 # world only
	_los_query.from = from
	_los_query.to = target
	_los_exclude.clear()
	for rid in exclude:
		_los_exclude.append(rid)
	_los_query.exclude = _los_exclude
	var hit := space.intersect_ray(_los_query)
	return hit.is_empty() \
		or from.distance_to(hit["position"]) >= from.distance_to(target) - 0.3

## Which body points are visible from `from` (world-layer raycasts;
## hitboxes and body capsules do not block sight). Step 5 bots use
## any==true as "sees the player" with their recognition delay.
func line_of_sight(space: PhysicsDirectSpaceState3D, from: Vector3,
		exclude: Array = []) -> Dictionary:
	var result := {"head": false, "chest": false, "feet": false, "any": false}
	if space == null:
		return result
	var points := los_points()
	for key in ["head", "chest", "feet"]:
		var visible := _los_ray(space, from, points[key], exclude)
		result[key] = visible
		if visible:
			result["any"] = true
	return result

## Bot-perception LOS: only {any, chest} are consumed, so ray the
## chest FIRST — visible chest settles both answers in ONE ray
## (the open-ground common case) instead of always paying three.
## Head/feet are rayed only when the chest is blocked, where the
## any-point answer is still undecided. Identical {any, chest} to
## line_of_sight() in every case.
func los_any_chest(space: PhysicsDirectSpaceState3D, from: Vector3,
		exclude: Array = []) -> Dictionary:
	if space == null:
		return {"any": false, "chest": false}
	if _los_ray(space, from, los_point("chest"), exclude):
		return {"any": true, "chest": true}
	var any_visible := _los_ray(space, from, los_point("head"), exclude) \
		or _los_ray(space, from, los_point("feet"), exclude)
	return {"any": any_visible, "chest": false}

## Single chest ray — the bots' per-tick fire gate. One ray, not
## the three-point set: the gate never read head/feet.
func chest_visible(space: PhysicsDirectSpaceState3D, from: Vector3,
		exclude: Array = []) -> bool:
	if space == null:
		return false
	return _los_ray(space, from, los_point("chest"), exclude)

# --- Distance LOD / animation rate ---------------------------------------

var _lod_checked := false
var _lod_offscreen := false # tier forced to far by frustum cull

func _process(delta: float) -> void:
	if is_owner:
		sync_heading_yaw() # frame follows mesh/camera (see header)
		# Own TPS gun follows combat's current gun (swap changes
		# the shadow/legs model; combat owns the swap itself).
		if _damage_target != null and _damage_target.has_method("current_gun"):
			var gun: Variant = _damage_target.call("current_gun")
			if gun != null and String(gun.gun_id) != weapon_id:
				set_weapon_id(String(gun.gun_id))
		return # own body/hands: full rate, always
	# Distance re-check staggered: tier changes are not frame-
	# critical, so each character re-measures every 6th process
	# frame on its own phase instead of every character measuring
	# every frame. tick_animation still runs every frame (it only
	# accumulates until the tier step is due).
	if not _lod_checked \
			or (Engine.get_process_frames() + int(get_instance_id() % 6)) % 6 == 0:
		_lod_checked = true
		var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
		if camera != null and owner_body is Node3D:
			var body_pos := (owner_body as Node3D).global_position
			update_lod(camera.global_position.distance_to(body_pos),
				_sphere_on_screen(camera, body_pos + Vector3.UP * 0.9, 1.2))
	tick_animation(delta)

## Set the LOD tier from camera distance. Returns the tier.
## The owner never LODs (own body/shadow/legs at full rate).
## LOD distances for the live level + bot count. Low or a full
## lobby pulls tiers in hard: most of a 56 m map is "far" then,
## which is the point — pose rate is the per-bot CPU cost.
static func lod_distances() -> Vector2: # (mid, far)
	var level := FeelAdaptiveQuality.current_level
	if level == 0 or bot_count > 12:
		return Vector2(7.0, 14.0)
	if level == 1 or bot_count > 8:
		return Vector2(12.0, 22.0)
	return Vector2(LOD_MID_DISTANCE, LOD_FAR_DISTANCE)

## Frustum sphere test with margin: a bot whose centre is just off
## the edge but whose limbs/gun/shadow are on screen still counts.
static func _sphere_on_screen(camera: Camera3D, centre: Vector3, radius: float) -> bool:
	for plane in camera.get_frustum():
		if plane.distance_to(centre) < -radius:
			return false
	return true

func update_lod(distance_m: float, on_screen: bool = true) -> int:
	if is_owner:
		return 0
	var dists := lod_distances()
	# Off-screen update culling: a bot behind the camera / outside the
	# frustum drops to the far pose rate (15 Hz) whatever its distance
	# — at 20 bots most of the lobby is off-screen most of the time.
	# Mesh/shadow/hitboxes stay live (far-tier contract), so a shadow
	# cast into view or a shot at the unseen body still behaves.
	if not on_screen:
		_lod_offscreen = true
		if _lod_tier == 2:
			return 2
		return _apply_lod_tier(2)
	if _lod_offscreen:
		# Re-entering view: recompute from distance alone, no hysteresis
		# (hysteresis would pin a close bot at far rate after the turn).
		_lod_offscreen = false
		var fresh := 2 if distance_m > dists.y else (1 if distance_m > dists.x else 0)
		if fresh == _lod_tier:
			refresh_perf_quality() # drop off-screen shadow/gun exemption
			return fresh
		return _apply_lod_tier(fresh)
	# Hysteresis: the exit threshold sits 2-3 m inside the entry
	# threshold, so distance noise / a bot strafing across the
	# line holds its tier instead of toggling pose rate (and, at
	# far, slot visibility) on every staggered LOD check.
	var tier := _lod_tier
	if distance_m > dists.y:
		tier = 2
	elif tier == 2 and distance_m >= dists.y - 3.0:
		tier = 2
	elif distance_m > dists.x:
		tier = 1
	elif tier >= 1 and distance_m >= dists.x - 2.0:
		tier = 1
	else:
		tier = 0
	if tier == _lod_tier:
		return tier
	return _apply_lod_tier(tier)

func _apply_lod_tier(tier: int) -> int:
	_lod_tier = tier
	refresh_perf_quality()
	_anim_accum = 0.0
	if character_anim != null and character_anim.anim_tree != null:
		# AnimationMixer callback_mode_process: 1 = Idle, 2 = Manual
		# (named constants are not exposed to GDScript in 4.7).
		character_anim.anim_tree.callback_mode_process = 1 if tier == 0 else 2
	# Slot visibility only when slots are the visible body
	# (merged bots keep slots hidden at every tier).
	if _merged_body == null or not _merged_body.visible:
		for slot in FAR_HIDDEN_SLOTS:
			var mi: MeshInstance3D = _slot_meshes.get(slot, null)
			if mi != null:
				mi.visible = tier < 2
	# Hitboxes follow the pose, so in reduced tiers they refresh
	# on the anim tick (tick_animation) instead of every frame —
	# 11 capsule transform writes + broadphase updates per
	# character per frame saved, and hitbox stays glued to the
	# visible (equally ticked) pose: shots hit what you see.
	if hitboxes != null:
		# Capsule writes + broadphase per bot per frame is real
		# CPU at 20 bots; tick_animation refreshes at pose rate.
		hitboxes.set_process(false)
		hitboxes.update_now()
	return tier

func lod_tier() -> int:
	return _lod_tier

## Apply the live graphics level's per-tier costs: TPS hand-IK
## quality (full close, reduced mid, off far — profile table in
## FeelAdaptiveQuality) and far-tier shadow casting (a 32 m+ body
## shadow is sub-pixel but still pays every shadow cascade).
## Called on tier change and by main on every settings apply, so a
## mid-match level step reaches bodies already in the world. The
## owner never LODs: full IK, shadow-only body untouched.
## Close = full body, mid/far = decimated twin.
func _apply_merged_tier_mesh() -> void:
	if _merged_body == null or not _merged_body.has_meta("mesh_pair"):
		return
	var pair: Array = _merged_body.get_meta("mesh_pair")
	_merged_body.mesh = pair[0] if _lod_tier == 0 else pair[1]

static func _decimate_skinned(verts: PackedVector3Array, normals: PackedVector3Array,
		uvs: PackedVector2Array, colors: PackedColorArray,
		bones: PackedInt32Array, weights: PackedFloat32Array,
		indices: PackedInt32Array, cell: float) -> ArrayMesh:
	var remap: Dictionary = {}
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var ouv := PackedVector2Array()
	var oc := PackedColorArray()
	var ob := PackedInt32Array()
	var ow := PackedFloat32Array()
	var mapped := PackedInt32Array()
	mapped.resize(verts.size())
	for i in verts.size():
		# Colour in the key: outfit slot boundaries never weld.
		var key := [Vector3i((verts[i] / cell).round()), colors[i].to_rgba32()]
		var id: int = remap.get(key, -1)
		if id < 0:
			id = ov.size()
			remap[key] = id
			ov.append(verts[i])
			on.append(normals[i] if i < normals.size() else Vector3.UP)
			ouv.append(uvs[i] if i < uvs.size() else Vector2.ZERO)
			oc.append(colors[i])
			for k in 4:
				ob.append(bones[i * 4 + k] if i * 4 + k < bones.size() else 0)
				ow.append(weights[i * 4 + k] if i * 4 + k < weights.size() else 0.0)
		mapped[i] = id
	var oi := PackedInt32Array()
	for t in range(0, indices.size() - 2, 3):
		var a := mapped[indices[t]]
		var b := mapped[indices[t + 1]]
		var c := mapped[indices[t + 2]]
		if a == b or b == c or a == c:
			continue
		oi.append_array([a, b, c])
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = ov
	out[Mesh.ARRAY_NORMAL] = on
	out[Mesh.ARRAY_TEX_UV] = ouv
	out[Mesh.ARRAY_COLOR] = oc
	out[Mesh.ARRAY_BONES] = ob
	out[Mesh.ARRAY_WEIGHTS] = ow
	out[Mesh.ARRAY_INDEX] = oi
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return mesh

func refresh_perf_quality() -> void:
	if _blob_shadow != null:
		_blob_shadow.visible = true # baked sun: blob grounds every tier
	if character_anim != null:
		character_anim.perf_lod_tier = _lod_tier
		if character_anim.hand_ik_driver != null:
			# Low: hand IK only close-up and reduced; the authored
			# hold pose carries the rest.
			var q := 2 if is_owner else FeelAdaptiveQuality.ik_quality_for(
				FeelAdaptiveQuality.current_level, _lod_tier)
			if FeelAdaptiveQuality.current_level == 0 and not is_owner:
				q = 1 if _lod_tier == 0 else 0
			character_anim.hand_ik_driver.set_quality(q)
		if character_anim.foot_ik_driver != null:
			character_anim.foot_ik_driver.set_quality(
				2 if is_owner else (0 if _lod_tier > 0 or FeelAdaptiveQuality.current_level == 0 else 1))
	_apply_merged_tier_mesh()
	# Off-screen-forced far tier keeps shadow casting + TPS gun: the
	# body is unseen but its sun shadow may fall inside the frustum.
	# Distance-far tier still drops both (sub-pixel at range).
	var shadow_tier := 0 if _lod_offscreen else _lod_tier
	if character_anim != null:
		character_anim.set_tps_gun_visible(shadow_tier < 2)
	if _merged_body != null:
		_merged_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
			if shadow_tier < 2 and FeelAdaptiveQuality.current_level >= 1 \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not is_owner:
		var cast := GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
			if shadow_tier < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for mi in _body_meshes:
			if mi.cast_shadow != cast:
				mi.cast_shadow = cast
		for slot in _slot_meshes:
			var mi: MeshInstance3D = _slot_meshes[slot]
			if mi != null and mi.cast_shadow != cast:
				mi.cast_shadow = cast

## Current animation tick rate (0 = every frame / full rate).
func anim_rate_hz() -> float:
	var level := FeelAdaptiveQuality.current_level
	match _lod_tier:
		1:
			return 20.0 if level == 0 else ANIM_RATE_MID_HZ
		2:
			return 10.0 if level == 0 else ANIM_RATE_FAR_HZ
		_:
			return 0.0

func anim_ticks() -> int:
	return _anim_ticks

## Advance the gated AnimationTree. Full tier: the tree runs itself
## (IDLE callback) and this only counts. Reduced tiers: manual
## advance at the tier rate, accumulating real delta so pose speed
## stays correct at 30/15 Hz.
func tick_animation(delta: float) -> void:
	if _lod_tier == 0:
		_anim_ticks += 1
		# Close bots: hitboxes at 20 Hz (Low) / 30 Hz (Med) /
		# every frame (High) instead of always every frame.
		if hitboxes != null and FeelAdaptiveQuality.current_level < 2:
			_hitbox_accum += delta
			var step := 1.0 / 20.0 if FeelAdaptiveQuality.current_level == 0 else 1.0 / 30.0
			if _hitbox_accum >= step:
				_hitbox_accum = 0.0
				hitboxes.update_now()
		elif hitboxes != null:
			hitboxes.update_now()
		return
	_anim_accum += delta
	var step := 1.0 / anim_rate_hz()
	if _anim_accum >= step:
		var advance_by := _anim_accum
		_anim_accum = 0.0
		_anim_ticks += 1
		if character_anim != null and character_anim.anim_tree != null:
			character_anim.anim_tree.advance(advance_by)
			character_anim.pump_modifiers()
		if hitboxes != null:
			hitboxes.update_now()

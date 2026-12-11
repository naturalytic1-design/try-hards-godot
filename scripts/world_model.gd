## WorldModel — ENGINE-SPEC §6: the full-body third-person
## representation enemies see, separate from the first-person
## viewmodel. One per character (local player, bots, remote players),
## built over the existing CharacterAnimation rig + AnimationTree:
##
## - Modular slots (head, hair_helmet, torso, legs, gloves, boots,
##   backpack) on the shared UAL skeleton. The mannequin is one
##   skinned mesh, so the slot meshes are split from it by dominant
##   bone weight — real geometry, same skin, outfit materials per
##   slot. hair_helmet/backpack have no clean-licence geometry in
##   the repo yet: data slots only, empty, never placeholder meshes
##   (see OutfitData). A sourced part drops in via slot_mesh_paths.
## - Weapon on the right-hand bone (CharacterAnimation's rifle prop
##   BoneAttachment3D) positioned by the Grip marker; Muzzle marker
##   is the flash/tracer origin for remote/bot fire.
## - Own-player visibility: layer 1, cast_shadow SHADOWS_ONLY — you
##   see your shadow, not your body. Legs+boots duplicates on the
##   own-legs layer show only in slide/mantle/prone (§5).
## - Hitboxes child (§6 zones on the hitbox layer, bone-following).
## - Distance LOD: past 80 m the AnimationTree ticks at 30 Hz, past
##   150 m at 15 Hz with small slots hidden (low-detail). Monotonic
##   reading of §6's "30 Hz, then 15 Hz" — nearer is never slower.
## - LOS helper: raycasts to head/chest/feet (Step 5 bots consume).
## - Snapshot drive: replicated state feeds the same AnimationTree
##   (pitch aim-offset, lean, stance, weapon, outfit).
class_name WorldModel
extends Node3D

const OWN_LEGS_LAYER_BIT := 1 << 2 # render layer 3: own camera only
const LOD_MID_DISTANCE := 80.0
const LOD_FAR_DISTANCE := 150.0
const ANIM_RATE_MID_HZ := 30.0
const ANIM_RATE_FAR_HZ := 15.0
## Slots hidden in the far low-detail tier (head/torso/legs stay).
const FAR_HIDDEN_SLOTS: Array[String] = ["gloves", "boots", "hair_helmet", "backpack"]

var character_anim: CharacterAnimation = null
var owner_body: Node = null
var is_owner := false
var hitboxes: Hitboxes = null
var outfit_id := ""
var weapon_id := ""

var _slot_meshes: Dictionary = {} # slot -> MeshInstance3D (split mesh)
var _slot_part_nodes: Array[Node] = [] # outfit mesh-scene instances
var _own_legs: Array[MeshInstance3D] = []
var _original_meshes: Array[MeshInstance3D] = []
var _lod_tier := 0 # 0 full, 1 mid (30 Hz), 2 far (15 Hz + low detail)
var _anim_accum := 0.0
var _anim_ticks := 0
var _stance: int = PlayerSnapshot.Stance.STAND
var _setup_done := false

## Split-mesh cache: source mesh RID -> {slot: ArrayMesh}. Bots spawn
## from one template rig; the split runs once per source mesh.
static var _split_cache: Dictionary = {}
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
	is_owner = p_is_owner
	if character_anim == null or character_anim.skeleton == null:
		push_error("[TryHards] WorldModel: no character rig — body missing")
		return
	_build_slots()
	hitboxes = Hitboxes.new()
	hitboxes.name = "Hitboxes"
	add_child(hitboxes)
	hitboxes.setup(character_anim.skeleton, owner_body, damage_target)
	if is_owner:
		_apply_owner_visibility()
	apply_outfit_by_id("default")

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

# --- Outfits ----------------------------------------------------------

func apply_outfit_by_id(p_outfit_id: String) -> void:
	var outfit: OutfitData = null
	if is_inside_tree() and get_node_or_null("/root/ItemDB") != null:
		outfit = get_node("/root/ItemDB").call("outfit", p_outfit_id) as OutfitData
	if outfit == null:
		# Headless tests without the autoload: load the data directly.
		var path := "res://resources/outfits/" + p_outfit_id + ".tres"
		if ResourceLoader.exists(path):
			outfit = load(path) as OutfitData
	if outfit != null:
		apply_outfit(outfit)

## Apply an outfit: per-slot material, plus any sourced slot mesh
## scene (skinned to the same skeleton). Identical call in lobby
## preview, in-match and kill-cam (§6).
func apply_outfit(outfit: OutfitData) -> void:
	if outfit == null:
		return
	outfit_id = outfit.outfit_id
	for node in _slot_part_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_slot_part_nodes.clear()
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
	# Own-legs duplicates wear the legs/boots materials too.
	for dup in _own_legs:
		var slot := dup.name.trim_prefix("OwnLegs_")
		dup.material_override = _slot_material(outfit, slot) if outfit.has_color(slot) else null

static func _slot_material(outfit: OutfitData, slot: String) -> Material:
	var key := outfit.outfit_id + "/" + slot
	if _material_cache.has(key):
		return _material_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = outfit.color_for(slot)
	mat.roughness = outfit.roughness
	_material_cache[key] = mat
	return mat

# --- Own-player visibility --------------------------------------------

func _apply_owner_visibility() -> void:
	# Shadow-only: the owner sees their shadow, never the body (§6).
	# Applies to slot meshes and every prop mesh on the rig.
	if character_anim == null:
		return
	for node in character_anim.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if _own_legs.has(mi):
			continue
		mi.layers = 1
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

## §5 legs: visible only while sliding, mantling or prone.
func set_own_legs_visible(on: bool) -> void:
	for dup in _own_legs:
		dup.visible = on

func own_legs_visible() -> bool:
	return not _own_legs.is_empty() and _own_legs[0].visible

# --- Weapon / markers ---------------------------------------------------

func set_weapon_id(p_weapon_id: String) -> void:
	weapon_id = p_weapon_id
	# Per-gun world models are GunData.model_scene data; empty today
	# (shared rifle prop for every gun — Step 3 state, no fake swap).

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
func drive_from_snapshot(snap: PlayerSnapshot) -> void:
	if character_anim == null or snap == null:
		return
	character_anim.drive_remote(snap.speed, snap.movement_state, snap.ads,
		snap.move_dir, snap.pitch, snap.lean, snap.ladder_dir)
	set_stance(snap.stance)
	if snap.weapon_id != "" and snap.weapon_id != weapon_id:
		set_weapon_id(snap.weapon_id)
	if snap.outfit_id != "" and snap.outfit_id != outfit_id:
		apply_outfit_by_id(snap.outfit_id)
	if hitboxes != null:
		hitboxes.set_active(snap.alive)

func set_stance(stance: int) -> void:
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

func _bone_global(skeleton: Skeleton3D, bone_name: String, offset: Vector3) -> Vector3:
	var idx := skeleton.find_bone(bone_name)
	if idx < 0:
		return global_position
	var pose := skeleton.global_transform * skeleton.get_bone_global_pose(idx)
	return pose.origin + offset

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
		var target: Vector3 = points[key]
		var query := PhysicsRayQueryParameters3D.create(from, target)
		query.collision_mask = 1 # world only
		var ex: Array[RID] = []
		for rid in exclude:
			ex.append(rid)
		query.exclude = ex
		var hit := space.intersect_ray(query)
		var visible := hit.is_empty() \
			or from.distance_to(hit["position"]) >= from.distance_to(target) - 0.3
		result[key] = visible
		if visible:
			result["any"] = true
	return result

# --- Distance LOD / animation rate ---------------------------------------

func _process(delta: float) -> void:
	if is_owner:
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null and owner_body is Node3D:
		update_lod(camera.global_position.distance_to((owner_body as Node3D).global_position))
	tick_animation(delta)

## Set the LOD tier from camera distance. Returns the tier.
func update_lod(distance_m: float) -> int:
	var tier := 0
	if distance_m > LOD_FAR_DISTANCE:
		tier = 2
	elif distance_m > LOD_MID_DISTANCE:
		tier = 1
	if tier == _lod_tier:
		return tier
	_lod_tier = tier
	_anim_accum = 0.0
	if character_anim != null and character_anim.anim_tree != null:
		# AnimationMixer callback_mode_process: 1 = Idle, 2 = Manual
		# (named constants are not exposed to GDScript in 4.7).
		character_anim.anim_tree.callback_mode_process = 1 if tier == 0 else 2
	for slot in FAR_HIDDEN_SLOTS:
		var mi: MeshInstance3D = _slot_meshes.get(slot, null)
		if mi != null:
			mi.visible = tier < 2
	return tier

func lod_tier() -> int:
	return _lod_tier

## Current animation tick rate (0 = every frame / full rate).
func anim_rate_hz() -> float:
	match _lod_tier:
		1:
			return ANIM_RATE_MID_HZ
		2:
			return ANIM_RATE_FAR_HZ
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

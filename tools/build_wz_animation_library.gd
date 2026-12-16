## Builds a Godot AnimationLibrary from the six WZ-authored clips embedded in
## character-ual-wz-animations.glb and retargets their paths onto the project's
## main 65-bone UAL Skeleton3D.
##
## Copy the GLB to res://assets/characters/ and this script to res://tools/.
## Run:
## Godot_v4.7.2 --headless --path <project> -s tools/build_wz_animation_library.gd
##
## The GLB is parsed directly (JSON + binary chunks) instead of going
## through the editor import: Godot's scene importer strips immutable
## tracks by default, which drops the constant scale/translation
## tracks and breaks the 195-track (65 bones x T/R/S) contract, and
## the headless import queue can stall on unrelated .blend assets.
## Bone-local key values in the GLB are identical to the imported
## ones (verified against character-ual-standard.glb), so the built
## library matches an import with remove_immutable_tracks=false
## (the setting committed in the GLB's .import file).
extends SceneTree

const SOURCE_PATH := "res://assets/characters/character-ual-wz-animations.glb"
const TARGET_RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const OUTPUT_PATH := "res://assets/characters/wz_authored_library_ual.res"
const EXPECTED_BONES := 65
const PREFIX := "WZ_"

var exit_code := 0

func _init() -> void:
    _run()
    quit(exit_code)

func _run() -> void:
    var target_root := _instantiate_scene(TARGET_RIG_PATH)
    if target_root == null:
        exit_code = 1
        return
    var target_player := _find_animation_player(target_root)
    var target_skeleton := _find_skeleton(target_root)
    if target_player == null or target_skeleton == null:
        push_error("[WZ] Missing target AnimationPlayer or Skeleton3D")
        exit_code = 1
        return
    if target_skeleton.get_bone_count() != EXPECTED_BONES:
        push_error("[WZ] Expected %d UAL bones, found %d" % [EXPECTED_BONES, target_skeleton.get_bone_count()])
        exit_code = 1
        return
    var target_root_node: Node = target_player.get_node(target_player.root_node)
    var skeleton_path := String(target_root_node.get_path_to(target_skeleton))

    var glb := _parse_glb(SOURCE_PATH)
    if glb.is_empty():
        exit_code = 1
        target_root.free()
        return
    var json: Dictionary = glb["json"]
    var bin: PackedByteArray = glb["bin"]
    var nodes: Array = json.get("nodes", [])
    var library := AnimationLibrary.new()
    var found := 0

    for anim_def in json.get("animations", []):
        var clip_name := String(anim_def.get("name", ""))
        if not clip_name.begins_with(PREFIX):
            continue
        var animation := Animation.new()
        animation.loop_mode = Animation.LOOP_NONE
        var length := 0.0
        var bones_seen := {}
        for channel in anim_def.get("channels", []):
            var target: Dictionary = channel.get("target", {})
            var node_index := int(target.get("node", -1))
            var path_kind := String(target.get("path", ""))
            if node_index < 0 or node_index >= nodes.size():
                push_error("[WZ] Bad node index in %s" % clip_name)
                exit_code = 1
                continue
            var bone_name := String(nodes[node_index].get("name", ""))
            if target_skeleton.find_bone(bone_name) < 0:
                push_error("[WZ] Bone not found on target rig: %s in %s" % [bone_name, clip_name])
                exit_code = 1
                continue
            var sampler: Dictionary = anim_def["samplers"][int(channel["sampler"])]
            var times := _read_accessor(json, bin, int(sampler["input"]))
            var values := _read_accessor(json, bin, int(sampler["output"]))
            if times.is_empty() or values.size() != times.size():
                push_error("[WZ] Sampler size mismatch in %s/%s" % [clip_name, bone_name])
                exit_code = 1
                continue
            var track_type := -1
            match path_kind:
                "translation":
                    track_type = Animation.TYPE_POSITION_3D
                "rotation":
                    track_type = Animation.TYPE_ROTATION_3D
                "scale":
                    track_type = Animation.TYPE_SCALE_3D
                _:
                    push_error("[WZ] Unsupported path %s in %s" % [path_kind, clip_name])
                    exit_code = 1
                    continue
            var track := animation.add_track(track_type)
            animation.track_set_path(track, NodePath(skeleton_path + ":" + bone_name))
            animation.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
            for k in range(times.size()):
                var time := float(times[k][0])
                length = maxf(length, time)
                var v: Array = values[k]
                match track_type:
                    Animation.TYPE_POSITION_3D, Animation.TYPE_SCALE_3D:
                        animation.track_insert_key(track, time,
                            Vector3(float(v[0]), float(v[1]), float(v[2])))
                    Animation.TYPE_ROTATION_3D:
                        animation.track_insert_key(track, time,
                            Quaternion(float(v[0]), float(v[1]), float(v[2]), float(v[3])).normalized())
            bones_seen[bone_name] = int(bones_seen.get(bone_name, 0)) + 1
        animation.length = length
        if animation.get_track_count() != EXPECTED_BONES * 3 or bones_seen.size() != EXPECTED_BONES:
            push_error("[WZ] %s has %d tracks on %d bones, expected %d on %d" % [
                clip_name, animation.get_track_count(), bones_seen.size(),
                EXPECTED_BONES * 3, EXPECTED_BONES])
            exit_code = 1
            continue
        for bone_name in bones_seen:
            if int(bones_seen[bone_name]) != 3:
                push_error("[WZ] %s bone %s has %d tracks, expected T/R/S" % [
                    clip_name, bone_name, int(bones_seen[bone_name])])
                exit_code = 1
        if exit_code != 0:
            continue
        var add_error := library.add_animation(clip_name, animation)
        if add_error != OK:
            push_error("[WZ] Failed to add %s: %s" % [clip_name, error_string(add_error)])
            exit_code = 1
            continue
        found += 1
        print("[WZ] Added %s | %.3fs | %d tracks" % [clip_name, animation.length, animation.get_track_count()])

    if found != 6:
        push_error("[WZ] Expected 6 authored clips, built %d" % found)
        exit_code = 1
    if exit_code == 0:
        var save_error := ResourceSaver.save(library, OUTPUT_PATH)
        if save_error != OK:
            push_error("[WZ] Could not save library: %s" % error_string(save_error))
            exit_code = 1
        else:
            print("[WZ] Saved %s (%d clips)" % [OUTPUT_PATH, found])
    target_root.free()

## Minimal GLB reader: header + JSON chunk + BIN chunk.
func _parse_glb(path: String) -> Dictionary:
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        push_error("[WZ] Missing source: %s" % path)
        return {}
    var data := file.get_buffer(file.get_length())
    if data.size() < 20 or data.decode_u32(0) != 0x46546C67: # "glTF"
        push_error("[WZ] Not a GLB: %s" % path)
        return {}
    var json := {}
    var bin := PackedByteArray()
    var offset := 12
    while offset + 8 <= data.size():
        var chunk_length := int(data.decode_u32(offset))
        var chunk_type := data.decode_u32(offset + 4)
        var chunk := data.slice(offset + 8, offset + 8 + chunk_length)
        if chunk_type == 0x4E4F534A: # "JSON"
            var parsed: Variant = JSON.parse_string(chunk.get_string_from_utf8())
            if parsed is Dictionary:
                json = parsed
        elif chunk_type == 0x004E4942: # "BIN\0"
            bin = chunk
        offset += 8 + chunk_length
    if json.is_empty() or bin.is_empty():
        push_error("[WZ] GLB missing JSON or BIN chunk: %s" % path)
        return {}
    return {"json": json, "bin": bin}

## Read a float accessor as an Array of component Arrays.
func _read_accessor(json: Dictionary, bin: PackedByteArray, index: int) -> Array:
    var accessor: Dictionary = json["accessors"][index]
    if int(accessor.get("componentType", 0)) != 5126: # FLOAT
        push_error("[WZ] Non-float accessor %d" % index)
        return []
    var components := 1
    match String(accessor.get("type", "SCALAR")):
        "VEC2":
            components = 2
        "VEC3":
            components = 3
        "VEC4":
            components = 4
    var view: Dictionary = json["bufferViews"][int(accessor["bufferView"])]
    var start := int(view.get("byteOffset", 0)) + int(accessor.get("byteOffset", 0))
    var stride := int(view.get("byteStride", 4 * components))
    var out: Array = []
    for i in range(int(accessor["count"])):
        var comps: Array = []
        for c in range(components):
            comps.append(bin.decode_float(start + i * stride + 4 * c))
        out.append(comps)
    return out

func _instantiate_scene(path: String) -> Node:
    if ResourceLoader.exists(path):
        var packed := ResourceLoader.load(path) as PackedScene
        if packed != null:
            return packed.instantiate()
    push_error("[WZ] Could not load PackedScene: %s" % path)
    return null

func _find_animation_player(node: Node) -> AnimationPlayer:
    if node is AnimationPlayer:
        return node as AnimationPlayer
    for child in node.get_children():
        var found := _find_animation_player(child)
        if found != null:
            return found
    return null

func _find_skeleton(node: Node) -> Skeleton3D:
    if node is Skeleton3D:
        return node as Skeleton3D
    for child in node.get_children():
        var found := _find_skeleton(child)
        if found != null:
            return found
    return null

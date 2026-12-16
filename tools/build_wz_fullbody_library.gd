## Build a namespaced WZ full-body AnimationLibrary for the existing UAL 65-bone rig.
## Run after copying the supplied GLB to res://assets/characters/ (parsed
## directly; no editor import needed — see _merge_expanded_glb):
## godot --headless --path . -s tools/build_wz_fullbody_library.gd
## Output: res://assets/characters/wz_fullbody_library_ual.res
## This does not edit character_animation.gd or replace any current library.
extends SceneTree

const WZ_GLB := "res://assets/characters/WZ_Fullbody_Movement_Expansion.glb"
const UAL_GLB := "res://assets/characters/character-ual-standard.glb"
const OUT_LIB := "res://assets/characters/wz_fullbody_library_ual.res"
const OUT_REPORT := "res://docs/wz-fullbody-library-build.md"
const OUT_WIRED := "res://assets/characters/wz_fullbody_wired_ual.res"
# Clips that passed visual QA and are wired in CharacterAnimation
# (run diagonals fill the manifest gap; sprint-forward diagonals
# are omni-sprint, NOT tactical sprint which stays forward-only;
# slide cancel on fast slide exit). The full 86-clip library is
# the bank; only this trimmed set loads at runtime.
const WIRED_CLIPS := ["WZ_Run_Diagonal_Fwd_Left", "WZ_Run_Diagonal_Fwd_Right",
	"WZ_Run_Diagonal_Back_Left", "WZ_Run_Diagonal_Back_Right",
	"WZ_Sprint_Diagonal_Fwd_Left", "WZ_Sprint_Diagonal_Fwd_Right",
	"WZ_Slide_Cancel"]

# Existing resources are already retargeted to the exact UAL skeleton by the
# supplied project. Only those UAL-targeted resources are merged here.
const ALIASES := [
	# Dedicated backward and rifle locomotion / strafe sources.
	["basic_shooter_library_ual.res", "bs_walk_back", "WZ_Walk_Backward"],
	["basic_shooter_library_ual.res", "bs_run_back", "WZ_Run_Backward"],
	["basic_shooter_library_ual.res", "bs_strafe_left", "WZ_Walk_Left_Source"],
	["basic_shooter_library_ual.res", "bs_strafe_right", "WZ_Walk_Right_Source"],
	["basic_shooter_library_ual.res", "bs_strafe_run_left", "WZ_Run_Left_Source"],
	["basic_shooter_library_ual.res", "bs_strafe_run_right", "WZ_Run_Right_Source"],
	["basic_shooter_library_ual.res", "bs_rifle_run", "WZ_Rifle_Run_Forward"],
	["basic_shooter_library_ual.res", "bs_jump", "WZ_Rifle_Jump"],

	# Authored Cinevva 8-way crouch, entry/exit and jump phases.
	["cinevva_library_ual.res", "crouch_enter", "WZ_Crouch_Enter"],
	["cinevva_library_ual.res", "crouch_exit", "WZ_Crouch_Exit"],
	["cinevva_library_ual.res", "crouch_fwd", "WZ_Crouch_Forward"],
	["cinevva_library_ual.res", "crouch_back", "WZ_Crouch_Backward"],
	["cinevva_library_ual.res", "crouch_left", "WZ_Crouch_Left"],
	["cinevva_library_ual.res", "crouch_right", "WZ_Crouch_Right"],
	["cinevva_library_ual.res", "crouch_fwd_left", "WZ_Crouch_Diagonal_Forward_Left"],
	["cinevva_library_ual.res", "crouch_fwd_right", "WZ_Crouch_Diagonal_Forward_Right"],
	["cinevva_library_ual.res", "crouch_back_left", "WZ_Crouch_Diagonal_Back_Left"],
	["cinevva_library_ual.res", "crouch_back_right", "WZ_Crouch_Diagonal_Back_Right"],
	["cinevva_library_ual.res", "jump_start", "WZ_Cinevva_Jump_Start"],
	["cinevva_library_ual.res", "jump_land", "WZ_Cinevva_Jump_Land"],
	["cinevva_library_ual.res", "sprint_enter", "WZ_Cinevva_Sprint_Enter"],

	# Authored four-way prone crawl and additional sprint-stop references.
	["authored_library_ual.res", "prone_crawl_forward", "WZ_Prone_Crawl_Forward"],
	["authored_library_ual.res", "prone_crawl_backward", "WZ_Prone_Crawl_Backward"],
	["authored_library_ual.res", "prone_crawl_left", "WZ_Prone_Crawl_Left"],
	["authored_library_ual.res", "prone_crawl_right", "WZ_Prone_Crawl_Right"],
	["authored_library_ual.res", "sprint_stop", "WZ_Authored_Sprint_Stop"],
	["authored_library_ual.res", "sprint_stop_left", "WZ_Authored_Sprint_Stop_Left"],
	["authored_library_ual.res", "sprint_stop_right", "WZ_Authored_Sprint_Stop_Right"],

	# Alternate rifle locomotion sources.
	["kevin_library_ual.res", "kevin_run_forward", "WZ_Alt_Rifle_Run_Forward"],
	["kevin_library_ual.res", "kevin_run_left", "WZ_Alt_Rifle_Run_Left"],
	["kevin_library_ual.res", "kevin_run_right", "WZ_Alt_Rifle_Run_Right"],
	["kevin_library_ual.res", "kevin_walk_left", "WZ_Alt_Rifle_Walk_Left"],
	["kevin_library_ual.res", "kevin_walk_right", "WZ_Alt_Rifle_Walk_Right"],

	# Existing retargeted traversal and weapon locomotion sources.
	["rifle_library_ual.res", "dive", "WZ_Dive_Forward"],
	["rifle_library_ual.res", "tac_sprint", "WZ_Tactical_Sprint_Forward"],
	["rifle_library_ual.res", "ladder_up", "WZ_Ladder_Up"],
	["rifle_library_ual.res", "ladder_down", "WZ_Ladder_Down"],
	["rifle_library_ual.res", "ladder_idle", "WZ_Ladder_Idle"],
	["rifle_library_ual.res", "rifle_ads_walk", "WZ_ADS_Walk"],
	["rifle_library_ual.res", "rifle_ads_strafe", "WZ_ADS_Strafe"],

	# Standard UAL2 traversal/lying clips from the already merged UAL library.
	["ual_library.res", "ClimbUp_1m", "WZ_Mantle_Climb_1m"],
	["ual_library.res", "LayToIdle", "WZ_Lying_Get_Up_Source"],
]

var _errors := 0
var _merged_glb := 0
var _merged_aliases := 0
var _missing_aliases: Array[String] = []
var _dropped_tracks := 0
var _rewritten_tracks := 0
var _target_bones: Dictionary = {}
var _target_skeleton_path := NodePath()
var _report_lines: Array[String] = []

func _init() -> void:
	_run()
	quit(1 if _errors > 0 else 0)

func _run() -> void:
	_report_lines.append("# WZ full-body library build report")
	_report_lines.append("")
	_report_lines.append("Generated by `tools/build_wz_fullbody_library.gd`.")
	_report_lines.append("")
	var target_packed := _load_scene(UAL_GLB)
	if target_packed == null:
		return
	var target_root := target_packed.instantiate()
	var target_player := _find_animation_player(target_root)
	var target_skeleton := _find_skeleton(target_root)
	if target_player == null or target_skeleton == null:
		push_error("[WZBuild] UAL target GLB must contain AnimationPlayer and Skeleton3D")
		_errors += 1
		target_root.free()
		return
	for i in range(target_skeleton.get_bone_count()):
		_target_bones[target_skeleton.get_bone_name(i)] = true
	var player_root := target_player.get_node_or_null(target_player.root_node)
	if player_root == null:
		push_error("[WZBuild] Could not resolve target AnimationPlayer.root_node")
		_errors += 1
		target_root.free()
		return
	_target_skeleton_path = player_root.get_path_to(target_skeleton)
	print("[WZBuild] UAL target skeleton: %d bones, track root %s" % [target_skeleton.get_bone_count(), str(_target_skeleton_path)])
	if target_skeleton.get_bone_count() != 65:
		push_error("[WZBuild] Expected 65-bone UAL rig, found %d" % target_skeleton.get_bone_count())
		_errors += 1

	var merged := AnimationLibrary.new()
	_merge_expanded_glb(merged)
	_merge_existing_aliases(merged)
	var wired := AnimationLibrary.new()
	for clip_name in WIRED_CLIPS:
		if merged.has_animation(clip_name):
			wired.add_animation(clip_name, merged.get_animation(clip_name))
		else:
			push_error("[WZBuild] Wired clip missing: %s" % clip_name)
			_errors += 1
	var wired_err := ResourceSaver.save(wired, OUT_WIRED)
	if wired_err != OK:
		push_error("[WZBuild] Could not save %s (error %d)" % [OUT_WIRED, wired_err])
		_errors += 1
	else:
		print("[WZBuild] Saved %s (%d wired clips)" % [OUT_WIRED, wired.get_animation_list().size()])
	var save_err := ResourceSaver.save(merged, OUT_LIB)
	if save_err != OK:
		push_error("[WZBuild] Could not save %s (error %d)" % [OUT_LIB, save_err])
		_errors += 1
	else:
		print("[WZBuild] Saved %s (%d WZ clips)" % [OUT_LIB, merged.get_animation_list().size()])

	_report_lines.append("## Summary")
	_report_lines.append("")
	_report_lines.append("- 65-bone target rig: %s" % ("PASS" if target_skeleton.get_bone_count() == 65 else "FAIL"))
	_report_lines.append("- New GLB clips merged: %d" % _merged_glb)
	_report_lines.append("- Existing retargeted clips aliased: %d" % _merged_aliases)
	_report_lines.append("- Rewritten bone tracks: %d" % _rewritten_tracks)
	_report_lines.append("- Dropped incompatible tracks: %d" % _dropped_tracks)
	_report_lines.append("- Missing source aliases: %d" % _missing_aliases.size())
	_report_lines.append("- Build errors: %d" % _errors)
	_report_lines.append("")
	_report_lines.append("## Missing source aliases")
	_report_lines.append("")
	if _missing_aliases.is_empty():
		_report_lines.append("None.")
	else:
		for item in _missing_aliases:
			_report_lines.append("- " + item)
	_report_lines.append("")
	_report_lines.append("## Clip names")
	_report_lines.append("")
	for clip in merged.get_animation_list():
		var a := merged.get_animation(clip)
		_report_lines.append("- `%s` | %.3fs | %d tracks | %s" % [str(clip), a.length, a.get_track_count(), _loop_label(a)])
	_report_lines.append("")
	_report_lines.append("A successful build validates resource loading and track-to-bone names. It does NOT prove visual quality, foot planting, weapon grip, or state-machine integration; those require in-engine preview and gameplay tests.")
	_write_report()
	target_root.free()

func _merge_expanded_glb(merged: AnimationLibrary) -> void:
	# Direct GLB parse (same rationale as build_wz_animation_library.gd):
	# editor import strips immutable tracks (195 -> ~57) and the
	# headless import queue can stall on unrelated .blend assets.
	# Bone-local keys in the GLB match the imported ones.
	var glb := _parse_glb(WZ_GLB)
	if glb.is_empty():
		_errors += 1
		return
	var json: Dictionary = glb["json"]
	var bin: PackedByteArray = glb["bin"]
	var nodes: Array = json.get("nodes", [])
	var added := 0
	for anim_def in json.get("animations", []):
		var clip_name := String(anim_def.get("name", ""))
		if not clip_name.begins_with("WZ_"):
			continue
		var anim := Animation.new()
		var length := 0.0
		var bones_seen := {}
		for channel in anim_def.get("channels", []):
			var target: Dictionary = channel.get("target", {})
			var node_index := int(target.get("node", -1))
			if node_index < 0 or node_index >= nodes.size():
				_errors += 1
				continue
			var bone := String(nodes[node_index].get("name", ""))
			if not _target_bones.has(bone):
				push_error("[WZBuild] Bone not on target rig: %s in %s" % [bone, clip_name])
				_errors += 1
				continue
			var sampler: Dictionary = anim_def["samplers"][int(channel["sampler"])]
			var times := _read_accessor(json, bin, int(sampler["input"]))
			var values := _read_accessor(json, bin, int(sampler["output"]))
			if times.is_empty() or values.size() != times.size():
				_errors += 1
				continue
			var track_type := -1
			match String(target.get("path", "")):
				"translation":
					track_type = Animation.TYPE_POSITION_3D
				"rotation":
					track_type = Animation.TYPE_ROTATION_3D
				"scale":
					track_type = Animation.TYPE_SCALE_3D
				_:
					_errors += 1
					continue
			var track := anim.add_track(track_type)
			anim.track_set_path(track, NodePath(str(_target_skeleton_path) + ":" + bone))
			anim.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
			_rewritten_tracks += 1
			for k in range(times.size()):
				var time := float(times[k][0])
				length = maxf(length, time)
				var v: Array = values[k]
				if track_type == Animation.TYPE_ROTATION_3D:
					anim.track_insert_key(track, time,
						Quaternion(float(v[0]), float(v[1]), float(v[2]), float(v[3])).normalized())
				else:
					anim.track_insert_key(track, time,
						Vector3(float(v[0]), float(v[1]), float(v[2])))
			bones_seen[bone] = int(bones_seen.get(bone, 0)) + 1
		anim.length = length
		if anim.get_track_count() != 195 or bones_seen.size() != 65:
			push_error("[WZBuild] %s has %d tracks on %d bones; expected 195 on 65" % [
				clip_name, anim.get_track_count(), bones_seen.size()])
			_errors += 1
			continue
		_set_wz_loop_mode(anim, clip_name)
		if merged.has_animation(clip_name):
			push_error("[WZBuild] Duplicate generated clip name: %s" % clip_name)
			_errors += 1
			continue
		if merged.add_animation(clip_name, anim) == OK:
			added += 1
		else:
			_errors += 1
	_merged_glb = added
	print("[WZBuild] Added %d generated GLB clips" % added)

func _parse_glb(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("[WZBuild] Missing source: %s" % path)
		return {}
	var data := file.get_buffer(file.get_length())
	if data.size() < 20 or data.decode_u32(0) != 0x46546C67:
		push_error("[WZBuild] Not a GLB: %s" % path)
		return {}
	var json := {}
	var bin := PackedByteArray()
	var offset := 12
	while offset + 8 <= data.size():
		var chunk_length := int(data.decode_u32(offset))
		var chunk_type := data.decode_u32(offset + 4)
		var chunk := data.slice(offset + 8, offset + 8 + chunk_length)
		if chunk_type == 0x4E4F534A:
			var parsed: Variant = JSON.parse_string(chunk.get_string_from_utf8())
			if parsed is Dictionary:
				json = parsed
		elif chunk_type == 0x004E4942:
			bin = chunk
		offset += 8 + chunk_length
	if json.is_empty() or bin.is_empty():
		push_error("[WZBuild] GLB missing JSON or BIN chunk: %s" % path)
		return {}
	return {"json": json, "bin": bin}

func _read_accessor(json: Dictionary, bin: PackedByteArray, index: int) -> Array:
	var accessor: Dictionary = json["accessors"][index]
	if int(accessor.get("componentType", 0)) != 5126:
		push_error("[WZBuild] Non-float accessor %d" % index)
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

func _merge_existing_aliases(merged: AnimationLibrary) -> void:
	var loaded: Dictionary = {}
	for row in ALIASES:
		var resource_name: String = row[0]
		var source_name: String = row[1]
		var destination_name: String = row[2]
		if not loaded.has(resource_name):
			var path := "res://assets/characters/" + resource_name
			if ResourceLoader.exists(path):
				loaded[resource_name] = ResourceLoader.load(path) as AnimationLibrary
			else:
				loaded[resource_name] = null
		var lib: AnimationLibrary = loaded[resource_name]
		if lib == null or not lib.has_animation(source_name):
			var missing := "%s :: %s -> %s" % [resource_name, source_name, destination_name]
			_missing_aliases.append(missing)
			push_warning("[WZBuild] MISSING source clip: " + missing)
			continue
		if merged.has_animation(destination_name):
			push_warning("[WZBuild] Destination already exists, alias skipped: %s" % destination_name)
			continue
		var copy := lib.get_animation(source_name).duplicate(true) as Animation
		var dropped := _rebase_and_validate(copy, destination_name)
		_dropped_tracks += dropped
		if copy.get_track_count() == 0:
			push_warning("[WZBuild] No valid tracks remain for %s; skipped" % destination_name)
			continue
		var err := merged.add_animation(destination_name, copy)
		if err == OK and merged.has_animation(destination_name):
			_merged_aliases += 1
		else:
			push_error("[WZBuild] Could not add alias %s (error %d)" % [destination_name, err])
			_errors += 1
	print("[WZBuild] Added %d aliases; %d source aliases missing" % [_merged_aliases, _missing_aliases.size()])

func _rebase_and_validate(anim: Animation, label: String) -> int:
	var dropped := 0
	for ti in range(anim.get_track_count() - 1, -1, -1):
		var path: NodePath = anim.track_get_path(ti)
		if path.get_subname_count() <= 0:
			continue
		var bone := str(path.get_subname(0))
		if not _target_bones.has(bone):
			anim.remove_track(ti)
			dropped += 1
			continue
		var desired := NodePath(str(_target_skeleton_path) + ":" + str(path.get_concatenated_subnames()))
		if str(path) != str(desired):
			anim.track_set_path(ti, desired)
			_rewritten_tracks += 1
	return dropped

func _set_wz_loop_mode(anim: Animation, clip_name: String) -> void:
	var looping := false
	if clip_name in ["WZ_Slide_Loop", "WZ_Jump_Air_Loop"]:
		looping = true
	elif clip_name.begins_with("WZ_Walk_") or clip_name.begins_with("WZ_Run_") or clip_name.begins_with("WZ_Sprint_"):
		looping = not (clip_name.contains("Enter") or clip_name.contains("Stop") or clip_name.contains("Pivot"))
	elif clip_name.begins_with("WZ_Slide_"):
		looping = not (clip_name.contains("Start") or clip_name.contains("Exit") or clip_name.contains("Cancel"))
	anim.loop_mode = Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE

func _loop_label(anim: Animation) -> String:
	return "loop" if anim.loop_mode != Animation.LOOP_NONE else "one-shot"

func _load_scene(path: String) -> PackedScene:
	if not ResourceLoader.exists(path):
		push_error("[WZBuild] Required scene not found: %s. Copy/import the asset first." % path)
		_errors += 1
		return null
	var packed := ResourceLoader.load(path) as PackedScene
	if packed == null:
		push_error("[WZBuild] Could not load PackedScene: %s" % path)
		_errors += 1
	return packed

func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root
	for child in root.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _write_report() -> void:
	var file := FileAccess.open(OUT_REPORT, FileAccess.WRITE)
	if file == null:
		push_warning("[WZBuild] Could not write build report: %s" % OUT_REPORT)
		return
	file.store_string("\n".join(_report_lines) + "\n")
	file.close()

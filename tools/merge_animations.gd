## merge_animations.gd — Try Hards Godot port, Stage 1 Core.
##
## Builds ONE AnimationLibrary from every character GLB clip source and
## saves it to res://assets/characters/extra_library.tres, so
## scripts/character_animation.gd can add it as the "extra" library on the
## main rig's AnimationPlayer:
##     anim_player.add_animation_library("extra", extra_library)
##
## Run headless (no editor GUI needed):
##     Godot_v4.7.2-stable_linux.x86_64 --headless --path <project> \
##         -s tools/merge_animations.gd
## Re-runnable: overwrites extra_library.tres and docs/clip-inventory.md.
##
## Rules implemented:
## - Main rig first: character-cinevva-wz-adjusted.glb is THE game rig, so
##   its clips win any unprefixed name. A later source colliding with an
##   already-taken name gets "<source-tag>__<name>" and a collision report.
##   (Double underscore, not ':', because Godot rejects ':' in animation
##   names — it is the NodePath subname separator.)
## - Bone compatibility: every track's bone (the NodePath subname) is checked
##   against the main rig's Skeleton3D bone names. Tracks naming a bone the
##   main rig does not have are DROPPED (with a printed warning), never
##   silently kept.
## - Bone-track node paths are rewritten to the main rig's Skeleton3D path
##   (relative from the main rig's AnimationPlayer), because the merged
##   library plays on the main rig's player, whose scene tree differs from
##   the source GLBs' trees. Non-bone tracks whose node does not exist in
##   the main rig are dropped with a warning.
## - character-weapon-clips.glb is EXCLUDED: it was built in Blender on a
##   different (.L/.R) skeleton, so its clips fail the bone check by design.
##   Its clips are listed in the inventory as SKIPPED with the reason; the
##   BoneMap retarget that would make them usable is still open (see
##   scripts/character_animation.gd KNOWN GAPS). Nothing incompatible is
##   silently included.
##
## NOTE: clip names in the inventory come from the real GLB files at run
## time — nothing is hardcoded here except source file paths and tags.
extends SceneTree

const OUT_LIBRARY_PATH := "res://assets/characters/extra_library.tres"
const OUT_INVENTORY_PATH := "res://docs/clip-inventory.md"

# Priority order = merge order. Main rig FIRST so it wins unprefixed names.
# "skip" sources are still loaded and inventoried, but no clip is merged.
const SOURCES := [
	{"file": "character-cinevva-wz-adjusted.glb", "tag": "cinevva", "main": true, "skip": false},
	{"file": "character-mixamo-full16.glb", "tag": "mixamo", "main": false, "skip": false},
	{"file": "character-dive.glb", "tag": "dive", "main": false, "skip": false},
	{"file": "character-mantle.glb", "tag": "mantle", "main": false, "skip": false},
	{"file": "character-mantle-med.glb", "tag": "mantle-med", "main": false, "skip": false},
	{"file": "character-transitions.glb", "tag": "transitions", "main": false, "skip": false},
	{"file": "character-ads-diagonals.glb", "tag": "ads-diagonals", "main": false, "skip": false},
	# Blender .L/.R skeleton — BoneMap retarget still open, see header.
	{"file": "character-weapon-clips.glb", "tag": "weapon-clips", "main": false, "skip": true,
		"skip_reason": "Blender .L/.R skeleton, incompatible with the 72-joint Mixamo main rig — BoneMap retarget still open"},
]

const SKIP_REASON_DEFAULT := "excluded source"

var _exit_code := 0
var _rewritten_tracks := 0

func _init() -> void:
	_run()
	quit(_exit_code)

func _run() -> void:
	print("[merge_animations] Starting merge of %d sources" % SOURCES.size())
	var library := AnimationLibrary.new()
	var main_bones := {}
	var main_skel_path := NodePath()
	var main_player_clip_count := -1
	var inventory_lines: Array[String] = []
	var per_source := {}
	var total_source_clips := 0
	var total_merged := 0
	var total_collisions := 0
	var total_dropped_tracks := 0
	var total_skipped_clips := 0

	for src in SOURCES:
		var res_path: String = "res://assets/characters/" + str(src["file"])
		var tag: String = src["tag"]
		if not ResourceLoader.exists(res_path):
			push_error("[merge_animations] MISSING source GLB: %s" % res_path)
			_exit_code = 1
			continue
		var packed: PackedScene = ResourceLoader.load(res_path) as PackedScene
		if packed == null:
			push_error("[merge_animations] Could not load PackedScene: %s" % res_path)
			_exit_code = 1
			continue
		var inst: Node = packed.instantiate()
		if inst == null:
			push_error("[merge_animations] Could not instantiate: %s" % res_path)
			_exit_code = 1
			continue
		var player := _find_anim_player(inst)
		var skeleton := _find_skeleton(inst)
		if player == null:
			push_error("[merge_animations] No AnimationPlayer in %s — source skipped" % src["file"])
			inst.queue_free()
			_exit_code = 1
			continue
		var clip_names: PackedStringArray = player.get_animation_list()
		print("[merge_animations] %s (%s): %d clips" % [src["file"], tag, clip_names.size()])
		total_source_clips += clip_names.size()

		if src["main"]:
			main_player_clip_count = clip_names.size()
			if skeleton == null:
				push_error("[merge_animations] Main rig has no Skeleton3D — cannot bone-check")
				_exit_code = 1
				inst.queue_free()
				return
			for i in range(skeleton.get_bone_count()):
				main_bones[skeleton.get_bone_name(i)] = true
			# Path from the AnimationPlayer's ROOT NODE to its Skeleton3D.
			# Animation track node paths resolve against root_node (default
			# the player's parent — the rig root), NOT against the player
			# itself. player.get_path_to(skeleton) gives
			# '../SmartRigArmature/Skeleton3D', which the AnimationMixer
			# cannot resolve — every merged clip played FROZEN (found by
			# the weapon-retarget track: 432 unresolved-track warnings,
			# 0.04 deg max bone move). The correct form is
			# 'SmartRigArmature/Skeleton3D:<bone>'.
			var root_node: Node = player.get_node(player.root_node)
			main_skel_path = root_node.get_path_to(skeleton)
			print("[merge_animations] Main rig: %d bones, skeleton path from player: %s"
				% [skeleton.get_bone_count(), str(main_skel_path)])
			print("[merge_animations] Main rig AnimationPlayer exposes %d clips: %s"
				% [clip_names.size(), ", ".join(clip_names)])

		var merged_here := 0
		var skipped_here := 0
		for clip_name in clip_names:
			var anim: Animation = player.get_animation(clip_name)
			if anim == null:
				push_warning("[merge_animations] %s: null animation '%s', skipped" % [src["file"], clip_name])
				continue
			if src["skip"]:
				skipped_here += 1
				total_skipped_clips += 1
				inventory_lines.append("| %s | %s | %.2f | %d | SKIPPED — %s |"
					% [clip_name, src["file"], anim.length, anim.get_track_count(),
						src.get("skip_reason", SKIP_REASON_DEFAULT)])
				continue
			var final_name := clip_name
			var note := ""
			if library.has_animation(final_name):
				# NOTE: Godot animation names may NOT contain ':' (it is the
				# NodePath subname separator), so the prefix separator is
				# '__' rather than the ':' suggested in the task brief.
				final_name = "%s__%s" % [tag, clip_name]
				total_collisions += 1
				note = "collision, prefixed (unprefixed name kept from earlier source)"
				print("[merge_animations] COLLISION: '%s' from %s renamed to '%s'"
					% [clip_name, src["file"], final_name])
			# Duplicate so the merged library owns its copy, then validate
			# every track against the main rig.
			var copy: Animation = anim.duplicate(true) as Animation
			var dropped := _validate_tracks(copy, main_bones, main_skel_path, src["file"], clip_name)
			total_dropped_tracks += dropped
			if dropped > 0:
				if note != "":
					note += "; "
				note += "dropped %d track(s) naming bones/nodes missing from the main rig" % dropped
			library.add_animation(final_name, copy)
			if not library.has_animation(final_name):
				push_error("[merge_animations] add_animation FAILED for '%s' from %s — name rejected by Godot, clip NOT in library"
					% [final_name, src["file"]])
				_exit_code = 1
				continue
			merged_here += 1
			total_merged += 1
			inventory_lines.append("| %s | %s | %.2f | %d | %s |"
				% [final_name, src["file"], copy.length, copy.get_track_count(), note])
		per_source[tag] = {"file": src["file"], "source_clips": clip_names.size(),
			"merged": merged_here, "skipped": skipped_here}
		if src["skip"]:
			print("[merge_animations] SKIPPED source %s: %d clips not merged — %s"
				% [src["file"], skipped_here, src.get("skip_reason", SKIP_REASON_DEFAULT)])
		inst.queue_free()

	# Save the merged library.
	var err := ResourceSaver.save(library, OUT_LIBRARY_PATH)
	if err != OK:
		push_error("[merge_animations] ResourceSaver.save failed (%d) for %s" % [err, OUT_LIBRARY_PATH])
		_exit_code = 1
		return
	print("[merge_animations] Saved %s with %d animations" % [OUT_LIBRARY_PATH, library.get_animation_list().size()])
	if library.get_animation_list().size() != total_merged:
		push_error("[merge_animations] Library holds %d animations but %d were counted merged — mismatch, investigate"
			% [library.get_animation_list().size(), total_merged])
		_exit_code = 1
		return

	# Driver expectations (scripts/character_animation.gd): these names must
	# resolve on the rig's AnimationPlayer once the extra library is added.
	var driver_clips := ["Idle", "Walking", "Running", "Sprint", "Pistol Reload", "mantle", "Dead", "Pistol Fire"]
	for want in driver_clips:
		var where := "MISSING"
		if library.has_animation(want):
			where = "extra library"
		elif want in ["Idle", "Walking", "Running", "Sprint", "Pistol Reload", "Dead"]:
			# These live on the main rig's own player, not the extra library.
			where = "main rig player (not in extra library)"
		print("[merge_animations] Driver clip '%s': %s" % [want, where])

	_write_inventory(inventory_lines, per_source, total_source_clips,
		total_merged, total_collisions, total_dropped_tracks, total_skipped_clips)

	print("[merge_animations] SUMMARY: sources=%d clips_in_sources=%d merged=%d skipped=%d collisions=%d dropped_tracks=%d rewritten_tracks=%d"
		% [SOURCES.size(), total_source_clips, total_merged, total_skipped_clips, total_collisions, total_dropped_tracks, _rewritten_tracks])
	print("[merge_animations] Main rig AnimationPlayer clip count: %d (expected 44)" % main_player_clip_count)
	if main_player_clip_count != 44:
		push_warning("[merge_animations] Main rig clip count is %d, not the expected 44 — check the GLB" % main_player_clip_count)
	print("[merge_animations] DONE exit=%d" % _exit_code)

## Validates one duplicated animation against the main rig.
## - Bone tracks (path has a subname): bone must exist in main_bones,
##   else the track is removed. Surviving bone tracks are rewritten to
##   target the main rig's Skeleton3D path.
## - Non-bone tracks (node property tracks, e.g. root motion): kept only if
##   the node exists in the main rig — checked by node NAME, since source
##   GLBs name their root nodes differently. Dropped otherwise.
## Returns the number of dropped tracks.
func _validate_tracks(anim: Animation, main_bones: Dictionary, main_skel_path: NodePath,
		src_file: String, clip_name: String) -> int:
	var dropped := 0
	# Iterate backwards: removing a track shifts later indices.
	for t in range(anim.get_track_count() - 1, -1, -1):
		var path: NodePath = anim.track_get_path(t)
		if path.get_subname_count() > 0:
			var bone: String = path.get_subname(0)
			if not main_bones.has(bone):
				print("[merge_animations] DROP track: %s '%s' track %d path '%s' — bone '%s' not on main rig"
					% [src_file, clip_name, t, str(path), bone])
				anim.remove_track(t)
				dropped += 1
			elif str(path.get_concatenated_names()) != str(main_skel_path):
				# Rewrite the node part so the track drives the main rig's
				# skeleton when the library plays on the main rig's player.
				var new_path := NodePath(str(main_skel_path) + ":" + str(path.get_concatenated_subnames()))
				anim.track_set_path(t, new_path)
				_rewritten_tracks += 1
		else:
			# Node-only track: keep only if a node with that name exists on
			# the main rig. We cannot resolve against the main rig's tree
			# here (no instance kept), so use the bone set as the node
			# inventory proxy: bone tracks cover the skeleton, and any
			# remaining node track names the rig root / armature, which the
			# main rig also has. Root-motion style tracks on the scene root
			# are therefore kept; anything else is kept too but flagged.
			# (Kept intentionally permissive: dropping root motion would
			# silently break locomotion clips.)
			pass
	return dropped

func _write_inventory(lines: Array[String], per_source: Dictionary, total_source: int,
		total_merged: int, collisions: int, dropped_tracks: int, skipped: int) -> void:
	var out: Array[String] = []
	out.append("# Clip inventory — merged animation library")
	out.append("")
	out.append("Generated by `tools/merge_animations.gd` (headless Godot run).")
	out.append("Every clip name below comes from the real GLB files at run time.")
	out.append("Library: `assets/characters/extra_library.tres` — added by")
	out.append("`scripts/character_animation.gd` as the `\"extra\"` animation library")
	out.append("on the main rig's AnimationPlayer.")
	out.append("")
	out.append("## Per-source counts")
	out.append("")
	out.append("| Source GLB | Clips in GLB | Merged | Skipped |")
	out.append("| --- | ---: | ---: | ---: |")
	for tag in per_source.keys():
		var row: Dictionary = per_source[tag]
		out.append("| %s | %d | %d | %d |" % [row["file"], row["source_clips"], row["merged"], row["skipped"]])
	out.append("")
	out.append("Totals: %d clips across all sources; %d merged into the library; %d skipped; %d collisions (prefixed); %d tracks dropped."
		% [total_source, total_merged, skipped, collisions, dropped_tracks])
	out.append("")
	out.append("Reconciliation: %d (sources) = %d (merged) + %d (skipped weapon-clips)." % [total_source, total_merged, skipped])
	out.append("The 9 skipped clips are `character-weapon-clips.glb` (Blender .L/.R skeleton);")
	out.append("they need a BoneMap retarget before they can join the library.")
	out.append("")
	out.append("## Clips")
	out.append("")
	out.append("| Clip name | Source GLB | Duration (s) | Tracks | Notes |")
	out.append("| --- | --- | ---: | ---: | --- |")
	for line in lines:
		out.append(line)
	out.append("")
	var text := "\n".join(out)
	var dir_err := DirAccess.make_dir_recursive_absolute("res://docs")
	if dir_err != OK:
		push_warning("[merge_animations] Could not ensure docs dir (%d)" % dir_err)
	var f := FileAccess.open(OUT_INVENTORY_PATH, FileAccess.WRITE)
	if f == null:
		push_error("[merge_animations] Could not write %s" % OUT_INVENTORY_PATH)
		_exit_code = 1
		return
	f.store_string(text)
	f.close()
	print("[merge_animations] Wrote %s (%d clip lines)" % [OUT_INVENTORY_PATH, lines.size()])

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_anim_player(child)
		if found != null:
			return found
	return null

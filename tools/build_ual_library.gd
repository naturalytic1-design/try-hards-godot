## build_ual_library.gd — BUILD 11 Stream B (UAL rig adoption).
##
## Builds ONE AnimationLibrary from the two UAL Standard GLBs and saves it
## to res://assets/characters/ual_library.tres, so
## scripts/character_animation.gd can add it as the "extra" library on the
## UAL rig's AnimationPlayer:
##     anim_player.add_animation_library("extra", ual_library)
##
## Run headless (no editor GUI needed):
##     Godot_v4.7.2-stable_linux.x86_64 --headless --path <project> \
##         -s tools/build_ual_library.gd
## Re-runnable: overwrites ual_library.tres and docs/ual-clip-inventory.md.
##
## Rules (same pattern as tools/merge_animations.gd):
## - UAL1 first: it is the main rig, so its clips win unprefixed names.
##   The only collision is A_TPose (in both GLBs) — UAL2's duplicate is
##   SKIPPED, not prefixed (a pose, not a gait; one copy is enough).
## - Bone compatibility: every track's bone is checked against the UAL
##   65-joint skeleton. Tracks naming a bone the rig does not have are
##   DROPPED with a warning, never silently kept. Both GLBs share the
##   identical joint names, so no drops are expected.
## - Bone-track node paths are rewritten to the main rig's Skeleton3D path
##   (relative from the main rig's AnimationPlayer root), because the
##   merged library plays on the main rig's player.
## - Clip names are the Godot-imported names (the importer strips "_Loop":
##   Walk_Loop -> Walk, Slide_Loop -> Slide, Crouch_Fwd_Loop ->
##   Crouch_Fwd). Nothing is hardcoded except source file paths.
## - Loop modes are left as imported (the GLB importer already marks the
##   loop clips loop=1); the tree's _loop_clip() also enforces looping
##   for blend-space clips at runtime.
extends SceneTree

const OUT_LIBRARY_PATH := "res://assets/characters/ual_library.tres"
const OUT_INVENTORY_PATH := "res://docs/ual-clip-inventory.md"

const SOURCES := [
	{"file": "character-ual-standard.glb", "tag": "ual1", "main": true},
	{"file": "character-ual2-standard.glb", "tag": "ual2", "main": false},
]

# Clips the UAL driver (scripts/character_animation.gd) must resolve.
const DRIVER_CLIPS := [
	"Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle", "Crouch_Fwd",
	"Jump", "Jump_Start", "Jump_Land", "Death01",
	"Slide", "Slide_Start", "Slide_Exit", "ClimbUp_1m", "LayToIdle",
	"Pistol_Aim_Neutral", "Pistol_Reload", "Pistol_Shoot",
]

var _exit_code := 0
var _rewritten_tracks := 0

func _init() -> void:
	_run()
	quit(_exit_code)

func _run() -> void:
	print("[build_ual_library] Starting merge of %d sources" % SOURCES.size())
	var library := AnimationLibrary.new()
	var main_bones := {}
	var main_skel_path := NodePath()
	var inventory_lines: Array[String] = []
	var per_source := {}
	var total_source_clips := 0
	var total_merged := 0
	var total_dropped_tracks := 0
	var total_skipped_dupes := 0

	for src in SOURCES:
		var res_path: String = "res://assets/characters/" + str(src["file"])
		var tag: String = src["tag"]
		if not ResourceLoader.exists(res_path):
			push_error("[build_ual_library] MISSING source GLB: %s" % res_path)
			_exit_code = 1
			continue
		var packed: PackedScene = ResourceLoader.load(res_path) as PackedScene
		if packed == null:
			push_error("[build_ual_library] Could not load PackedScene: %s" % res_path)
			_exit_code = 1
			continue
		var inst: Node = packed.instantiate()
		if inst == null:
			push_error("[build_ual_library] Could not instantiate: %s" % res_path)
			_exit_code = 1
			continue
		var player := _find_anim_player(inst)
		var skeleton := _find_skeleton(inst)
		if player == null:
			push_error("[build_ual_library] No AnimationPlayer in %s — source skipped" % src["file"])
			inst.queue_free()
			_exit_code = 1
			continue
		var clip_names: PackedStringArray = player.get_animation_list()
		print("[build_ual_library] %s (%s): %d clips" % [src["file"], tag, clip_names.size()])
		total_source_clips += clip_names.size()

		if src["main"]:
			if skeleton == null:
				push_error("[build_ual_library] Main rig has no Skeleton3D — cannot bone-check")
				_exit_code = 1
				inst.queue_free()
				return
			for i in range(skeleton.get_bone_count()):
				main_bones[skeleton.get_bone_name(i)] = true
			var root_node: Node = player.get_node(player.root_node)
			main_skel_path = root_node.get_path_to(skeleton)
			print("[build_ual_library] Main rig: %d bones, skeleton path from player: %s"
				% [skeleton.get_bone_count(), str(main_skel_path)])

		var merged_here := 0
		var skipped_here := 0
		for clip_name in clip_names:
			var anim: Animation = player.get_animation(clip_name)
			if anim == null:
				push_warning("[build_ual_library] %s: null animation '%s', skipped" % [src["file"], clip_name])
				continue
			if library.has_animation(clip_name):
				# Only known collision: A_TPose, in both GLBs. Skip the
				# duplicate — one copy of a pose is enough.
				print("[build_ual_library] DUPLICATE: '%s' from %s skipped (already in library from earlier source)" % [clip_name, src["file"]])
				skipped_here += 1
				total_skipped_dupes += 1
				inventory_lines.append("| %s | %s | %.2f | %d | SKIPPED — duplicate of earlier source |"
					% [clip_name, src["file"], anim.length, anim.get_track_count()])
				continue
			var copy: Animation = anim.duplicate(true) as Animation
			var dropped := _validate_tracks(copy, main_bones, main_skel_path, src["file"], clip_name)
			total_dropped_tracks += dropped
			var note := ""
			if dropped > 0:
				note = "dropped %d track(s) naming bones/nodes missing from the main rig" % dropped
			library.add_animation(clip_name, copy)
			if not library.has_animation(clip_name):
				push_error("[build_ual_library] add_animation FAILED for '%s' from %s — name rejected by Godot, clip NOT in library"
					% [clip_name, src["file"]])
				_exit_code = 1
				continue
			merged_here += 1
			total_merged += 1
			inventory_lines.append("| %s | %s | %.2f | %d | %s |"
				% [clip_name, src["file"], copy.length, copy.get_track_count(), note])
		per_source[tag] = {"file": src["file"], "source_clips": clip_names.size(),
			"merged": merged_here, "skipped": skipped_here}
		inst.queue_free()

	var err := ResourceSaver.save(library, OUT_LIBRARY_PATH)
	if err != OK:
		push_error("[build_ual_library] ResourceSaver.save failed (%d) for %s" % [err, OUT_LIBRARY_PATH])
		_exit_code = 1
		return
	print("[build_ual_library] Saved %s with %d animations" % [OUT_LIBRARY_PATH, library.get_animation_list().size()])
	if library.get_animation_list().size() != total_merged:
		push_error("[build_ual_library] Library holds %d animations but %d were counted merged — mismatch, investigate"
			% [library.get_animation_list().size(), total_merged])
		_exit_code = 1
		return

	for want in DRIVER_CLIPS:
		var where := "MISSING"
		if library.has_animation(want):
			where = "extra library"
		print("[build_ual_library] Driver clip '%s': %s" % [want, where])
		if where == "MISSING":
			push_error("[build_ual_library] Driver clip '%s' MISSING from the library" % want)
			_exit_code = 1

	_write_inventory(inventory_lines, per_source, total_source_clips,
		total_merged, total_dropped_tracks, total_skipped_dupes)

	print("[build_ual_library] SUMMARY: sources=%d clips_in_sources=%d merged=%d skipped_dupes=%d dropped_tracks=%d rewritten_tracks=%d"
		% [SOURCES.size(), total_source_clips, total_merged, total_skipped_dupes, total_dropped_tracks, _rewritten_tracks])
	print("[build_ual_library] DONE exit=%d" % _exit_code)

func _validate_tracks(anim: Animation, main_bones: Dictionary, main_skel_path: NodePath,
		src_file: String, clip_name: String) -> int:
	var dropped := 0
	for t in range(anim.get_track_count() - 1, -1, -1):
		var path: NodePath = anim.track_get_path(t)
		if path.get_subname_count() > 0:
			var bone: String = path.get_subname(0)
			if not main_bones.has(bone):
				print("[build_ual_library] DROP track: %s '%s' track %d path '%s' — bone '%s' not on main rig"
					% [src_file, clip_name, t, str(path), bone])
				anim.remove_track(t)
				dropped += 1
			elif str(path.get_concatenated_names()) != str(main_skel_path):
				var new_path := NodePath(str(main_skel_path) + ":" + str(path.get_concatenated_subnames()))
				anim.track_set_path(t, new_path)
				_rewritten_tracks += 1
	return dropped

func _write_inventory(lines: Array[String], per_source: Dictionary, total_source: int,
		total_merged: int, dropped_tracks: int, skipped_dupes: int) -> void:
	var out: Array[String] = []
	out.append("# UAL clip inventory — merged animation library")
	out.append("")
	out.append("Generated by `tools/build_ual_library.gd` (headless Godot run).")
	out.append("Every clip name below comes from the real GLB files at run time.")
	out.append("Library: `assets/characters/ual_library.tres` — added by")
	out.append("`scripts/character_animation.gd` as the `\"extra\"` animation library")
	out.append("on the UAL rig's AnimationPlayer.")
	out.append("")
	out.append("Clip names are the Godot-imported names (the importer strips")
	out.append("`_Loop`: `Walk_Loop` -> `Walk`, `Slide_Loop` -> `Slide`).")
	out.append("")
	out.append("## Per-source counts")
	out.append("")
	out.append("| Source GLB | Clips in GLB | Merged | Skipped |")
	out.append("| --- | ---: | ---: | ---: |")
	for tag in per_source.keys():
		var row: Dictionary = per_source[tag]
		out.append("| %s | %d | %d | %d |" % [row["file"], row["source_clips"], row["merged"], row["skipped"]])
	out.append("")
	out.append("Totals: %d clips across all sources; %d merged into the library; %d skipped (duplicate A_TPose); %d tracks dropped."
		% [total_source, total_merged, skipped_dupes, dropped_tracks])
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
		push_warning("[build_ual_library] Could not ensure docs dir (%d)" % dir_err)
	var f := FileAccess.open(OUT_INVENTORY_PATH, FileAccess.WRITE)
	if f == null:
		push_error("[build_ual_library] Could not write %s" % OUT_INVENTORY_PATH)
		_exit_code = 1
		return
	f.store_string(text)
	f.close()
	print("[build_ual_library] Wrote %s (%d clip lines)" % [OUT_INVENTORY_PATH, lines.size()])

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

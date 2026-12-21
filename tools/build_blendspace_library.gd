## Harvest key 8-direction samples into ONE consolidated, shared
## AnimationLibrary for the BlendSpace2D locomotion wiring
## (Worker 8/10 blend-space, 2026-12-20).
##
## Sources are READ ONLY — nothing is deleted or modified:
## - res://assets/characters/wz_fullbody_library_ual.res (the bank:
##   WZ 8-dir walk/run/sprint/slide generated clips + crouch aliases;
##   stays a loose file on purpose, not runtime-loaded)
## - shared container prefix "fresh" (fresh sprint/tac/crouch/slide/
##   sustain, Patrick-approved Blender keys)
## - shared container prefix "extra" (Crouch_Idle centre)
## - character-ual-standard.glb skeleton rest pose (lean delta base)
## (fresh/UAL loose .res sources were deleted in the mech-animlib
## consolidation; this builder pointed at them until the bs8 fold-in,
## triage-close-bs8 2026-12-21.)
##
## Output: the "bs8" prefix of the shared container
## (assets/characters/shared_ual_libraries.res, attached as "bs8"
## by CharacterAnimation) + docs/blendspace-harvest.md (manifest).
## Regenerating bs8 makes the baked derived "bs8fix|1" grip-fix
## copies stale, so this builder drops that key from the derived
## container: runtime re-solves bs8fix from the new bs8 (fallback
## by design) until tools/bake_derived_libs.gd re-bakes it.
##
## Run: godot --headless --path . -s tools/build_blendspace_library.gd
## Then: godot --headless --path . -s tools/bake_derived_libs.gd
extends SceneTree

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

const BANK_PATH := "res://assets/characters/wz_fullbody_library_ual.res"
const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const OUT_DOC := "res://docs/blendspace-harvest.md"

# [family, source library, source clip, loop] — sample keeps its
# source name in the consolidated library (traceable, no renames).
const SAMPLES := [
	# Walk 8-dir (WZ generated; backward is the banked BS alias).
	["walk", "bank", "WZ_Walk_Forward", true],
	["walk", "bank", "WZ_Walk_Diagonal_Fwd_Left", true],
	["walk", "bank", "WZ_Walk_Diagonal_Fwd_Right", true],
	["walk", "bank", "WZ_Walk_Left", true],
	["walk", "bank", "WZ_Walk_Right", true],
	["walk", "bank", "WZ_Walk_Diagonal_Back_Left", true],
	["walk", "bank", "WZ_Walk_Diagonal_Back_Right", true],
	["walk", "bank", "WZ_Walk_Backward", true],
	# Run 8-dir.
	["run", "bank", "WZ_Run_Forward", true],
	["run", "bank", "WZ_Run_Diagonal_Fwd_Left", true],
	["run", "bank", "WZ_Run_Diagonal_Fwd_Right", true],
	["run", "bank", "WZ_Run_Left", true],
	["run", "bank", "WZ_Run_Right", true],
	["run", "bank", "WZ_Run_Diagonal_Back_Left", true],
	["run", "bank", "WZ_Run_Diagonal_Back_Right", true],
	["run", "bank", "WZ_Run_Backward", true],
	# Sprint 8-dir. Backward + back diagonals are HARVESTED samples
	# only: omni-sprint wires the forward hemisphere + L/R; tactical
	# sprint stays forward-only and there are no backward-sprint
	# blend points (test_wz_fullbody invariant).
	["sprint", "bank", "WZ_Sprint_Forward", true],
	["sprint", "bank", "WZ_Sprint_Diagonal_Fwd_Left", true],
	["sprint", "bank", "WZ_Sprint_Diagonal_Fwd_Right", true],
	["sprint", "bank", "WZ_Sprint_Left", true],
	["sprint", "bank", "WZ_Sprint_Right", true],
	["sprint", "bank", "WZ_Sprint_Diagonal_Back_Left", true],
	["sprint", "bank", "WZ_Sprint_Diagonal_Back_Right", true],
	["sprint", "bank", "WZ_Sprint_Backward", true],
	# Crouch 8-dir + idle centre (banked Cinevva aliases; runtime
	# bs8fix copies recenter pelvis XZ + grip-fix arms, rigfix-style).
	["crouch", "ual", "Crouch_Idle", true],
	["crouch", "bank", "WZ_Crouch_Forward", true],
	["crouch", "bank", "WZ_Crouch_Diagonal_Forward_Left", true],
	["crouch", "bank", "WZ_Crouch_Diagonal_Forward_Right", true],
	["crouch", "bank", "WZ_Crouch_Left", true],
	["crouch", "bank", "WZ_Crouch_Right", true],
	["crouch", "bank", "WZ_Crouch_Diagonal_Back_Left", true],
	["crouch", "bank", "WZ_Crouch_Diagonal_Back_Right", true],
	["crouch", "bank", "WZ_Crouch_Backward", true],
	# Slide 8-dir (WZ generated loops; fresh slide owns forward).
	["slide", "bank", "WZ_Slide_Loop", true],
	["slide", "bank", "WZ_Slide_Forward_Left", true],
	["slide", "bank", "WZ_Slide_Forward_Right", true],
	["slide", "bank", "WZ_Slide_Left", true],
	["slide", "bank", "WZ_Slide_Right", true],
	["slide", "bank", "WZ_Slide_Backward_Left", true],
	["slide", "bank", "WZ_Slide_Backward_Right", true],
	["slide", "bank", "WZ_Slide_Backward", true],
	# Fresh approved gaits (forward anchors of each blend space).
	["fresh", "fresh", "Sprint_Fresh", true],
	["fresh", "fresh", "TacSprint_Fresh", true],
	["fresh", "fresh", "Crouch_Fresh", true],
	["fresh", "fresh", "Slide_Fresh", false],
	["fresh", "fresh", "Slide_Sustain_Fresh", true],
]

# Additive lean (Add2): spine-chain roll deltas totalling 12 deg,
# the AdditiveDriver lean cap. Godot Add2 applies
# (clip rotation * rest^-1) over the base pose, so each key is
# rest_quat * roll_quat and the neutral clip is exact rest
# (measured zero-delta, tools probe 2026-12-20: head moved <3 mm).
const LEAN_BONES := ["spine_01", "spine_02", "spine_03", "neck_01", "Head"]
const LEAN_DEG := [3.5, 3.5, 3.0, 1.0, 1.0] # sums to 12.0


func _lean_clip(skel: Skeleton3D, sign: float) -> Animation:
	var anim := Animation.new()
	anim.length = 1.0
	anim.loop_mode = Animation.LOOP_LINEAR
	for i in range(LEAN_BONES.size()):
		var bone: String = LEAN_BONES[i]
		var rest_q: Quaternion = skel.get_bone_rest(
			skel.find_bone(bone)).basis.get_rotation_quaternion()
		# +Z roll = lean right (facing +Z, right side is -X; same
		# convention as AdditiveDriver.set_lean).
		var q := rest_q * Quaternion(Vector3(0, 0, 1),
			deg_to_rad(sign * float(LEAN_DEG[i])))
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, NodePath("Armature/Skeleton3D:" + bone))
		anim.rotation_track_insert_key(track, 0.0, q)
		anim.rotation_track_insert_key(track, 1.0, q)
	return anim


func _init() -> void:
	var libs := {
		"bank": load(BANK_PATH) as AnimationLibrary,
		"fresh": SharedAnimLibraries.shared_library("fresh"),
		"ual": SharedAnimLibraries.shared_library("extra"),
	}
	for key in libs:
		if libs[key] == null:
			push_error("blendspace harvest: source library failed: " + key)
			quit(1)
			return
	var rig: Node = (load(RIG_PATH) as PackedScene).instantiate()
	root.add_child(rig)
	var skel: Skeleton3D = rig.find_child("Skeleton3D", true, false)
	if skel == null:
		push_error("blendspace harvest: no Skeleton3D in rig")
		quit(1)
		return

	var out := AnimationLibrary.new()
	var rows: Array[String] = []
	var missing: Array[String] = []
	for spec in SAMPLES:
		var family: String = spec[0]
		var src: AnimationLibrary = libs[spec[1]]
		var clip_name: String = spec[2]
		if not src.has_animation(clip_name):
			missing.append(clip_name)
			continue
		# Duplicate: the bank/fresh/UAL resources stay untouched.
		var copy: Animation = src.get_animation(clip_name).duplicate()
		copy.loop_mode = Animation.LOOP_LINEAR if spec[3] \
			else Animation.LOOP_NONE
		out.add_animation(clip_name, copy)
		rows.append("| %s | %s | %s | %.3f | %d | %s |" % [
			family, clip_name, spec[1], copy.length,
			copy.get_track_count(),
			"loop" if spec[3] else "once"])
	for spec in [["lean_left", -1.0], ["lean_neutral", 0.0],
			["lean_right", 1.0]]:
		var clip := _lean_clip(skel, float(spec[1]))
		out.add_animation(spec[0], clip)
		rows.append("| lean | %s | authored (rest+roll) | %.3f | %d | loop |"
			% [spec[0], clip.length, clip.get_track_count()])

	if not missing.is_empty():
		push_error("blendspace harvest: missing samples: " + str(missing))
		quit(1)
		return
	if not _fold_into_shared(out):
		quit(1)
		return
	_drop_stale_bs8fix()

	var doc := "# BlendSpace harvest manifest\n\n"
	doc += "Generated by `tools/build_blendspace_library.gd`. "
	doc += "Sources are read-only (bank/fresh/UAL untouched, "
	doc += "nothing deleted); samples are duplicated into the one "
	doc += "shared container `assets/characters/shared_ual_libraries.res` "
	doc += "as prefix `bs8` (grip-fixed copies: derived `bs8fix|1`, "
	doc += "re-baked by `tools/bake_derived_libs.gd`).\n\n"
	doc += "| family | sample | source | length s | tracks | loop |\n"
	doc += "|---|---|---|---|---|---|\n"
	for row in rows:
		doc += row + "\n"
	doc += "\nWiring: walk diagonals + run diagonals in the main "
	doc += "Locomotion BlendSpace2D (x = strafe m/s, y = forward "
	doc += "m/s); sprint forward hemisphere + L/R in SprintLocomotion "
	doc += "(fresh Sprint_Fresh forward anchor; backward sprint "
	doc += "samples harvested, deliberately unwired); crouch 8-dir "
	doc += "in CrouchLocomotion (fresh Crouch_Fresh forward); slide "
	doc += "8-dir in SlideLocomotion (fresh Slide_Fresh forward/"
	doc += "centre); lean_left/neutral/right via BlendSpace1D -> "
	doc += "Add2 with per-bone spine-chain filters.\n"
	var f := FileAccess.open(OUT_DOC, FileAccess.WRITE)
	f.store_string(doc)
	f.close()
	print("blendspace harvest: %d samples -> shared container prefix bs8 (%s)"
		% [out.get_animation_list().size(), SharedAnimLibraries.SHARED_PATH])
	print("blendspace harvest: NEXT run tools/bake_derived_libs.gd "
		+ "to re-bake bs8fix|1 (runtime re-solves it until then)")
	quit()


## Fold the harvested library into the shared container as prefix
## "bs8", preserving every other prefix. Reloads cache-free and
## verifies bs8 clip count + that no other prefix was lost.
func _fold_into_shared(out: AnimationLibrary) -> bool:
	var container := ResourceLoader.load(SharedAnimLibraries.SHARED_PATH,
		"", ResourceLoader.CACHE_MODE_IGNORE) as SharedAnimLibraries
	if container == null:
		push_error("blendspace harvest: shared container failed to load")
		return false
	var before := {}
	for prefix in container.libraries.keys():
		before[prefix] = (container.libraries[prefix] as AnimationLibrary) \
			.get_animation_list().size()
	# Deep-duplicate so the container embeds the clips instead of
	# referencing the source libraries by path (pack-builder pattern).
	var packed := out.duplicate(true) as AnimationLibrary
	packed.resource_path = ""
	for clip_name in packed.get_animation_list():
		packed.get_animation(clip_name).resource_path = ""
	container.libraries["bs8"] = packed
	var err := ResourceSaver.save(container, SharedAnimLibraries.SHARED_PATH)
	if err != OK:
		push_error("blendspace harvest: container save failed %d" % err)
		return false
	var reloaded := ResourceLoader.load(SharedAnimLibraries.SHARED_PATH,
		"", ResourceLoader.CACHE_MODE_IGNORE) as SharedAnimLibraries
	if reloaded == null:
		push_error("blendspace harvest: container reload failed")
		return false
	var bs8 := reloaded.libraries.get("bs8", null) as AnimationLibrary
	if bs8 == null or bs8.get_animation_list().size() \
			!= out.get_animation_list().size():
		push_error("blendspace harvest: bs8 clip count mismatch after reload")
		return false
	for prefix in before.keys():
		if prefix == "bs8":
			continue
		var lib := reloaded.libraries.get(prefix, null) as AnimationLibrary
		if lib == null or lib.get_animation_list().size() != before[prefix]:
			push_error("blendspace harvest: prefix %s lost clips" % prefix)
			return false
	return true


## The baked bs8fix copies are a pure function of bs8: after a
## re-harvest they are stale, and _derived_lib() would keep serving
## them. Drop the key so runtime re-solves from the new bs8 until
## bake_derived_libs re-bakes it. No-op if already absent.
func _drop_stale_bs8fix() -> void:
	if not ResourceLoader.exists(SharedAnimLibraries.DERIVED_PATH):
		return
	var container := ResourceLoader.load(SharedAnimLibraries.DERIVED_PATH,
		"", ResourceLoader.CACHE_MODE_IGNORE) as SharedAnimLibraries
	if container == null or not container.libraries.has("bs8fix|1"):
		return
	container.libraries.erase("bs8fix|1")
	var err := ResourceSaver.save(container, SharedAnimLibraries.DERIVED_PATH)
	if err != OK:
		push_warning("blendspace harvest: could not drop stale bs8fix|1 "
			+ "(err %d) — delete it manually before baking" % err)
	else:
		print("blendspace harvest: dropped stale derived bs8fix|1 "
			+ "(re-bake with tools/bake_derived_libs.gd)")

## Shared AnimationLibrary containers (mech-animlib, 2026-12-20;
## bs8/bs8fix fold-in triage-close-bs8, 2026-12-21): no-clip-loss
## guard for the consolidation of the loose UAL runtime/derived
## .res libraries into shared_ual_libraries.res +
## derived/derived_shared_libraries.res. The manifest below is the
## pre-consolidation inventory (clip -> [length, tracks, loop] per
## runtime prefix / derived cache key; wz includes the six
## wz_authored clips pre-merged at pack time). Prefixes and clip
## names must stay identical — blend wiring addresses "prefix/clip".
## Regenerate the containers with
## tools/build_shared_anim_libraries.gd; if a clip legitimately
## changes, update this manifest in the same commit.
extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

const SHARED_MANIFEST := {
	"authored": {
		"prone_crawl_backward": [1.7000, 66, 1],
		"prone_crawl_forward": [1.6000, 66, 1],
		"prone_crawl_left": [1.8000, 66, 1],
		"prone_crawl_right": [1.8000, 66, 1],
		"sprint_stop": [0.9200, 66, 0],
		"sprint_stop_left": [0.9200, 66, 0],
		"sprint_stop_right": [0.9200, 66, 0],
	},
	"bs8": {
		"Crouch_Fresh": [0.8333, 50, 1],
		"Crouch_Idle": [2.9333, 56, 1],
		"Slide_Fresh": [0.6333, 51, 0],
		"Slide_Sustain_Fresh": [0.1000, 51, 1],
		"Sprint_Fresh": [0.5667, 50, 1],
		"TacSprint_Fresh": [0.5667, 50, 1],
		"WZ_Crouch_Backward": [2.0000, 53, 1],
		"WZ_Crouch_Diagonal_Back_Left": [2.0000, 53, 1],
		"WZ_Crouch_Diagonal_Back_Right": [2.0000, 53, 1],
		"WZ_Crouch_Diagonal_Forward_Left": [2.0000, 53, 1],
		"WZ_Crouch_Diagonal_Forward_Right": [2.0000, 53, 1],
		"WZ_Crouch_Forward": [2.0000, 53, 1],
		"WZ_Crouch_Left": [2.0000, 53, 1],
		"WZ_Crouch_Right": [2.0000, 53, 1],
		"WZ_Run_Backward": [0.5667, 53, 1],
		"WZ_Run_Diagonal_Back_Left": [0.9333, 195, 1],
		"WZ_Run_Diagonal_Back_Right": [0.9333, 195, 1],
		"WZ_Run_Diagonal_Fwd_Left": [0.9333, 195, 1],
		"WZ_Run_Diagonal_Fwd_Right": [0.9333, 195, 1],
		"WZ_Run_Forward": [0.9333, 195, 1],
		"WZ_Run_Left": [0.9333, 195, 1],
		"WZ_Run_Right": [0.9333, 195, 1],
		"WZ_Slide_Backward": [2.0000, 195, 1],
		"WZ_Slide_Backward_Left": [2.0000, 195, 1],
		"WZ_Slide_Backward_Right": [2.0000, 195, 1],
		"WZ_Slide_Forward_Left": [2.0000, 195, 1],
		"WZ_Slide_Forward_Right": [2.0000, 195, 1],
		"WZ_Slide_Left": [2.0000, 195, 1],
		"WZ_Slide_Loop": [2.0000, 195, 1],
		"WZ_Slide_Right": [2.0000, 195, 1],
		"WZ_Sprint_Backward": [0.6667, 195, 1],
		"WZ_Sprint_Diagonal_Back_Left": [0.6667, 195, 1],
		"WZ_Sprint_Diagonal_Back_Right": [0.6667, 195, 1],
		"WZ_Sprint_Diagonal_Fwd_Left": [0.6667, 195, 1],
		"WZ_Sprint_Diagonal_Fwd_Right": [0.6667, 195, 1],
		"WZ_Sprint_Forward": [0.6667, 195, 1],
		"WZ_Sprint_Left": [0.6667, 195, 1],
		"WZ_Sprint_Right": [0.6667, 195, 1],
		"WZ_Walk_Backward": [1.4333, 53, 1],
		"WZ_Walk_Diagonal_Back_Left": [1.3333, 195, 1],
		"WZ_Walk_Diagonal_Back_Right": [1.3333, 195, 1],
		"WZ_Walk_Diagonal_Fwd_Left": [1.3333, 195, 1],
		"WZ_Walk_Diagonal_Fwd_Right": [1.3333, 195, 1],
		"WZ_Walk_Forward": [1.3333, 195, 1],
		"WZ_Walk_Left": [1.3333, 195, 1],
		"WZ_Walk_Right": [1.3333, 195, 1],
		"lean_left": [1.0000, 5, 1],
		"lean_neutral": [1.0000, 5, 1],
		"lean_right": [1.0000, 5, 1],
	},
	"cinevva": {
		"crouch_back": [2.0000, 53, 1],
		"crouch_back_left": [2.0000, 53, 1],
		"crouch_back_right": [2.0000, 53, 1],
		"crouch_enter": [0.8333, 53, 0],
		"crouch_exit": [0.8333, 53, 0],
		"crouch_fwd": [2.0000, 53, 1],
		"crouch_fwd_left": [2.0000, 53, 1],
		"crouch_fwd_right": [2.0000, 53, 1],
		"crouch_left": [2.0000, 53, 1],
		"crouch_right": [2.0000, 53, 1],
		"jump_land": [1.2500, 53, 0],
		"jump_start": [1.3333, 53, 0],
		"sprint_enter": [0.8333, 53, 0],
	},
	"extra": {
		"A_TPose": [2.5000, 56, 0],
		"Chest_Open": [1.3667, 56, 0],
		"ClimbUp_1m": [0.6667, 56, 0],
		"Consume": [1.3333, 56, 0],
		"Crouch_Fwd": [2.0000, 56, 1],
		"Crouch_Idle": [2.9333, 56, 1],
		"Dance": [1.0000, 56, 1],
		"Death01": [2.4000, 56, 0],
		"Driving": [1.6667, 56, 1],
		"Farm_Harvest": [2.5000, 56, 0],
		"Farm_PlantSeed": [2.7667, 56, 0],
		"Farm_Watering": [3.8000, 56, 0],
		"Fixing_Kneeling": [5.2000, 56, 0],
		"Hit_Chest": [0.3333, 56, 0],
		"Hit_Head": [0.4333, 56, 0],
		"Hit_Knockback": [0.8333, 56, 0],
		"Idle": [2.5000, 56, 1],
		"Idle_FoldArms": [2.5000, 56, 1],
		"Idle_Lantern": [2.5000, 56, 1],
		"Idle_No": [2.5000, 56, 1],
		"Idle_Rail": [2.5000, 56, 1],
		"Idle_Rail_Call": [2.5000, 56, 0],
		"Idle_Shield": [2.5000, 56, 1],
		"Idle_Shield_Break": [1.0667, 56, 0],
		"Idle_Talking": [2.9333, 56, 1],
		"Idle_TalkingPhone": [2.9333, 56, 1],
		"Idle_Torch": [1.2667, 56, 1],
		"Interact": [2.0000, 56, 0],
		"Jog_Fwd": [0.9333, 56, 1],
		"Jump": [2.5000, 56, 1],
		"Jump_Land": [1.2667, 56, 0],
		"Jump_Start": [1.3333, 56, 0],
		"LayToIdle": [1.5333, 56, 0],
		"Melee_Hook": [0.4667, 56, 0],
		"Melee_Hook_Rec": [0.6000, 56, 0],
		"NinjaJump_Idle": [2.0000, 56, 1],
		"NinjaJump_Land": [1.2667, 56, 0],
		"NinjaJump_Start": [0.9667, 56, 0],
		"OverhandThrow": [1.3333, 56, 0],
		"PickUp_Table": [0.8333, 56, 0],
		"Pistol_Aim_Down": [0.1667, 56, 0],
		"Pistol_Aim_Neutral": [0.1667, 56, 0],
		"Pistol_Aim_Up": [0.1667, 56, 0],
		"Pistol_Idle": [1.6667, 56, 1],
		"Pistol_Reload": [1.6667, 56, 0],
		"Pistol_Shoot": [0.6333, 56, 0],
		"Punch_Cross": [1.0000, 56, 0],
		"Punch_Jab": [0.8667, 56, 0],
		"Push": [2.6667, 56, 1],
		"Roll": [1.4667, 56, 0],
		"Shield_Dash": [1.1000, 56, 0],
		"Shield_OneShot": [0.8333, 56, 0],
		"Sitting_Enter": [1.3000, 56, 0],
		"Sitting_Exit": [1.0333, 56, 0],
		"Sitting_Idle": [1.6667, 56, 1],
		"Sitting_Talking": [2.9333, 56, 1],
		"Slide": [2.0000, 56, 1],
		"Slide_Exit": [0.5000, 56, 0],
		"Slide_Start": [0.8333, 56, 0],
		"Spell_Simple_Enter": [0.5333, 56, 0],
		"Spell_Simple_Exit": [0.4333, 56, 0],
		"Spell_Simple_Idle": [2.1000, 56, 1],
		"Spell_Simple_Shoot": [0.5000, 56, 0],
		"Sprint": [0.6667, 56, 1],
		"Swim_Fwd": [1.3333, 56, 1],
		"Swim_Idle": [3.3333, 56, 1],
		"Sword_Attack": [1.5333, 56, 0],
		"Sword_Block": [1.2333, 56, 0],
		"Sword_Dash": [1.5667, 56, 0],
		"Sword_Heavy_Combo": [4.3333, 56, 0],
		"Sword_Idle": [1.6667, 56, 0],
		"Sword_Regular_A": [0.4333, 56, 0],
		"Sword_Regular_A_Rec": [0.9667, 56, 0],
		"Sword_Regular_B": [0.5333, 56, 0],
		"Sword_Regular_B_Rec": [1.0333, 56, 0],
		"Sword_Regular_C": [2.0000, 56, 0],
		"Sword_Regular_Combo": [3.0000, 56, 0],
		"TreeChopping": [0.9667, 56, 1],
		"Walk": [1.3333, 56, 1],
		"Walk_Carry": [2.0000, 56, 1],
		"Walk_Formal": [1.3333, 56, 1],
		"Yes": [2.5000, 56, 0],
		"Zombie_Idle": [1.3333, 56, 1],
		"Zombie_Scratch": [1.8000, 56, 0],
		"Zombie_Walk_Fwd": [1.3333, 56, 1],
		"strafe_left": [1.0667, 53, 1],
		"strafe_right": [1.0667, 53, 1],
	},
	"fresh": {
		"BunnyHop_Sideways": [0.4583, 46, 0],
		"Crouch_Fresh": [0.8333, 50, 1],
		"Dive_Fresh": [0.8000, 54, 0],
		"Idle_Fresh": [2.4333, 50, 1],
		"Jump_InPlace": [0.7917, 48, 0],
		"Jump_Running": [0.6667, 50, 0],
		"Mantle_Fresh": [0.6667, 54, 0],
		"Prone_Crawl_Fresh": [1.6333, 50, 1],
		"Prone_Idle_Fresh": [2.0333, 50, 1],
		"Slide_Fresh": [0.6333, 52, 0],
		"Slide_Recover_Fresh": [0.1666, 52, 0],
		"Slide_Sustain_Fresh": [0.1000, 52, 1], # 51->52 in slide iterate, manifest missed it
		"Sprint_Fresh": [0.5667, 50, 1],
		"TacSprint_Fresh": [0.5667, 50, 1],
	},
	"kevin": {
		"kevin_military_idle": [2.3600, 52, 1],
		"kevin_rifle_aim": [2.3600, 52, 1],
		"kevin_rifle_reload": [1.7200, 52, 0],
		"kevin_rifle_shoot": [0.8400, 52, 0],
		"kevin_run_forward": [0.6400, 53, 1],
		"kevin_run_left": [0.6400, 53, 1],
		"kevin_run_right": [0.6400, 53, 1],
		"kevin_walk_left": [0.8400, 53, 1],
		"kevin_walk_right": [0.8400, 53, 1],
	},
	"rifle": {
		"dive": [1.0417, 48, 0],
		"grenade_throw": [2.0000, 23, 0],
		"knife_swing": [2.0000, 22, 0],
		"ladder_down": [1.2500, 53, 1],
		"ladder_idle": [2.9167, 53, 1],
		"ladder_up": [1.2500, 53, 1],
		"rifle_ads_idle": [2.0000, 53, 1],
		"rifle_ads_strafe": [2.0000, 53, 1],
		"rifle_ads_walk": [2.0000, 53, 1],
		"rifle_hipfire": [2.0000, 52, 0],
		"rifle_reload": [2.0000, 22, 0],
		"rifle_swap": [2.0000, 23, 0],
		"tac_sprint": [2.0000, 23, 1],
	},
	"shooter": {
		"bs_aim_idle": [3.1000, 53, 1],
		"bs_fire": [0.3000, 53, 0],
		"bs_hit_reaction": [0.4667, 53, 0],
		"bs_jump": [0.6333, 53, 0],
		"bs_reload": [3.3333, 53, 0],
		"bs_rifle_run": [0.7333, 53, 1],
		"bs_run_back": [0.5667, 53, 1],
		"bs_strafe_left": [1.0000, 53, 1],
		"bs_strafe_right": [1.0000, 53, 1],
		"bs_strafe_run_left": [0.7000, 53, 1],
		"bs_strafe_run_right": [0.7000, 53, 1],
		"bs_toss_grenade": [3.2333, 53, 0],
		"bs_turn_left": [0.9333, 53, 0],
		"bs_turn_right45": [1.0333, 53, 0],
		"bs_walk": [1.4000, 53, 1],
		"bs_walk_back": [1.4333, 53, 1],
	},
	"wz": {
		"WZ_Run_Pivot_Left": [0.4333, 195, 0],
		"WZ_Run_Pivot_Right": [0.4333, 195, 0],
		"WZ_Sprint_Enter": [0.6000, 195, 0],
		"WZ_Sprint_Stop": [0.5200, 195, 0],
		"WZ_Sprint_Stop_Left": [0.5200, 195, 0],
		"WZ_Sprint_Stop_Right": [0.5200, 195, 0],
		"ads_diagonal_back_left": [1.2000, 66, 1],
		"ads_diagonal_back_right": [1.2000, 66, 1],
		"ads_diagonal_forward_left": [1.2000, 66, 1],
		"ads_diagonal_forward_right": [1.2000, 66, 1],
		"dive_recover": [0.7800, 66, 0],
		"jump_land_heavy": [0.5800, 66, 0],
		"jump_land_light": [0.3400, 66, 0],
		"pivot_left_180": [0.6200, 66, 0],
		"pivot_left_90": [0.4200, 66, 0],
		"pivot_right_180": [0.6200, 66, 0],
		"pivot_right_90": [0.4200, 66, 0],
		"sprint_stop_180": [0.6200, 66, 0],
		"tactical_sprint_loop": [0.7333, 66, 1],
		"walk_to_sprint": [0.4600, 66, 0],
	},
	"wzfull": {
		"WZ_Run_Diagonal_Back_Left": [0.9333, 195, 1],
		"WZ_Run_Diagonal_Back_Right": [0.9333, 195, 1],
		"WZ_Run_Diagonal_Fwd_Left": [0.9333, 195, 1],
		"WZ_Run_Diagonal_Fwd_Right": [0.9333, 195, 1],
		"WZ_Slide_Cancel": [0.3600, 195, 0],
		"WZ_Sprint_Diagonal_Fwd_Left": [0.6667, 195, 1],
		"WZ_Sprint_Diagonal_Fwd_Right": [0.6667, 195, 1],
	},
}

const DERIVED_MANIFEST := {
	"aimfix": {
		"AimFixed": [0.1667, 57, 1],
		"FireFixed": [0.6333, 57, 0],
	},
	"bs8fix|1": {
		"WZ_Crouch_Backward": [2.0000, 53, 1],
		"WZ_Crouch_Diagonal_Back_Left": [2.0000, 53, 1],
		"WZ_Crouch_Diagonal_Back_Right": [2.0000, 53, 1],
		"WZ_Crouch_Diagonal_Forward_Left": [2.0000, 53, 1],
		"WZ_Crouch_Diagonal_Forward_Right": [2.0000, 53, 1],
		"WZ_Crouch_Forward": [2.0000, 53, 1],
		"WZ_Crouch_Left": [2.0000, 53, 1],
		"WZ_Crouch_Right": [2.0000, 53, 1],
		"WZ_Slide_Backward": [2.0000, 195, 1],
		"WZ_Slide_Backward_Left": [2.0000, 195, 1],
		"WZ_Slide_Backward_Right": [2.0000, 195, 1],
		"WZ_Slide_Forward_Left": [2.0000, 195, 1],
		"WZ_Slide_Forward_Right": [2.0000, 195, 1],
		"WZ_Slide_Left": [2.0000, 195, 1],
		"WZ_Slide_Loop": [2.0000, 195, 1],
		"WZ_Slide_Right": [2.0000, 195, 1],
		"WZ_Sprint_Diagonal_Fwd_Left": [0.6667, 195, 1],
		"WZ_Sprint_Diagonal_Fwd_Right": [0.6667, 195, 1],
		"WZ_Sprint_Left": [0.6667, 195, 1],
		"WZ_Sprint_Right": [0.6667, 195, 1],
		"WZ_Walk_Diagonal_Back_Left": [1.3333, 195, 1],
		"WZ_Walk_Diagonal_Back_Right": [1.3333, 195, 1],
		"WZ_Walk_Diagonal_Fwd_Left": [1.3333, 195, 1],
		"WZ_Walk_Diagonal_Fwd_Right": [1.3333, 195, 1],
	},
	"jumpfix|1": {
		"JumpFixed": [2.5000, 57, 0],
		"JumpLandFixed": [1.2667, 57, 0],
		"JumpStartFixed": [1.3333, 57, 0],
	},
	"rigfix|1": {
		"JumpLandFixed": [1.2500, 53, 0],
		"JumpStartFixed": [0.6333, 53, 0],
		"ProneEntry": [0.9000, 66, 0],
		"ProneExit": [0.9000, 66, 0],
		"ProneHold": [1.0000, 66, 1],
		"crouch_back": [2.0000, 53, 1],
		"crouch_back_left": [2.0000, 53, 1],
		"crouch_back_right": [2.0000, 53, 1],
		"crouch_fwd": [2.0000, 53, 1],
		"crouch_fwd_left": [2.0000, 53, 1],
		"crouch_fwd_right": [2.0000, 53, 1],
		"crouch_left": [2.0000, 53, 1],
		"crouch_right": [2.0000, 53, 1],
	},
	"slidefix|1|extra/Slide_Start|extra/Slide|extra/Slide_Exit": {
		"SlideExitFixed": [0.5000, 56, 0],
		"SlideHoldFixed": [2.0000, 56, 1],
		"SlideStartFixed": [0.8333, 56, 0],
	},
	"wzfix|1": {
		"WZ_Run_Pivot_Left": [0.4333, 195, 0],
		"WZ_Run_Pivot_Right": [0.4333, 195, 0],
		"WZ_Sprint_Enter": [0.6000, 195, 0],
		"WZ_Sprint_Stop": [0.5200, 195, 0],
		"WZ_Sprint_Stop_Left": [0.5200, 195, 0],
		"WZ_Sprint_Stop_Right": [0.5200, 195, 0],
	},
	"wzfullfix|1": {
		"WZ_Run_Diagonal_Back_Left": [0.9333, 195, 1],
		"WZ_Run_Diagonal_Back_Right": [0.9333, 195, 1],
		"WZ_Run_Diagonal_Fwd_Left": [0.9333, 195, 1],
		"WZ_Run_Diagonal_Fwd_Right": [0.9333, 195, 1],
		"WZ_Slide_Cancel": [0.3600, 195, 0],
		"WZ_Sprint_Diagonal_Fwd_Left": [0.6667, 195, 1],
		"WZ_Sprint_Diagonal_Fwd_Right": [0.6667, 195, 1],
	},
}

func _check_manifest(manifest: Dictionary, is_shared: bool) -> void:
	var total := 0
	for key in manifest.keys():
		var lib: AnimationLibrary = SharedAnimLibraries.shared_library(key) \
			if is_shared else SharedAnimLibraries.derived_library(key)
		assert_not_null(lib, "library present: %s" % key)
		if lib == null:
			continue
		assert_eq(lib.get_animation_list().size(), manifest[key].size(),
			"clip count: %s" % key)
		for clip_name in manifest[key].keys():
			total += 1
			assert_true(lib.has_animation(clip_name),
				"clip present: %s/%s" % [key, clip_name])
			if not lib.has_animation(clip_name):
				continue
			var anim := lib.get_animation(clip_name)
			var want: Array = manifest[key][clip_name]
			assert_almost_eq(anim.length, want[0], 0.001,
				"length: %s/%s" % [key, clip_name])
			assert_eq(anim.get_track_count(), want[1],
				"tracks: %s/%s" % [key, clip_name])
			assert_eq(anim.loop_mode, want[2],
				"loop: %s/%s" % [key, clip_name])
	assert_gt(total, 0)

func test_shared_container_no_clip_loss() -> void:
	assert_true(ResourceLoader.exists(SharedAnimLibraries.SHARED_PATH))
	var prefixes := SharedAnimLibraries.shared_prefixes()
	prefixes.sort()
	var want := SHARED_MANIFEST.keys()
	want.sort()
	assert_eq(prefixes, want, "shared prefixes unchanged")
	_check_manifest(SHARED_MANIFEST, true)

func test_derived_container_no_clip_loss() -> void:
	assert_true(ResourceLoader.exists(SharedAnimLibraries.DERIVED_PATH))
	var keys := SharedAnimLibraries.derived_keys()
	keys.sort()
	var want := DERIVED_MANIFEST.keys()
	want.sort()
	assert_eq(keys, want, "derived keys unchanged")
	_check_manifest(DERIVED_MANIFEST, false)

func test_shared_library_is_one_shared_instance() -> void:
	# Every player/tree attaches the SAME resource (no per-spawn
	# duplicate of the old wz merge).
	assert_same(SharedAnimLibraries.shared_library("wz"),
		SharedAnimLibraries.shared_library("wz"))
	assert_same(SharedAnimLibraries.shared_library("extra"),
		SharedAnimLibraries.shared_library("extra"))

func test_separate_libraries_stay_separate() -> void:
	# weapon_library is SmartRig-skeleton (viewmodel arms) and the
	# wz_fullbody bank is not runtime-loaded: both stay loose files.
	assert_true(ResourceLoader.exists(
		"res://assets/characters/weapon_library.res"))
	assert_true(ResourceLoader.exists(
		"res://assets/characters/wz_fullbody_library_ual.res"))
	# bs8/bs8fix folded into the containers (2026-12-21): the loose
	# files must stay gone, or runtime/builders drift back to them.
	assert_false(ResourceLoader.exists(
		"res://assets/characters/blendspace_library_ual.res"),
		"loose bs8 library folded into shared container")
	assert_false(ResourceLoader.exists(
		"res://assets/characters/derived/bs8fix_1.res"),
		"loose bs8fix library folded into derived container")
